"""Fail-closed adapter to the pinned canonical Godot simulation.

Untrusted JSON is data only. Every verification starts a fresh simulation and
checkpoint session. A bounded process caches only immutable compiled tracks.
"""

from __future__ import annotations

import atexit
import copy
import json
import math
import re
import subprocess
import sys
import tempfile
import threading
import time
import uuid
from collections import OrderedDict
from pathlib import Path
from typing import Any

REPLAY_SCHEMA = "bmt-replay-v1"
MAX_FRAMES = 216_000  # 30 minutes at the canonical 120 Hz.
MAX_TRACK_BYTES = 1_048_576
MAX_REQUEST_BYTES = 8 * 1024 * 1024
MAX_JSON_NODES = MAX_FRAMES * 5 + MAX_TRACK_BYTES + 1024
_ENGINE_SLOT = threading.BoundedSemaphore(1)


class VerificationError(ValueError):
    """The submitted track or replay is invalid, or did not finish legally."""


class VerifierUnavailable(RuntimeError):
    """The trusted verifier could not execute; never publish a result."""


class VerifierStopping(VerifierUnavailable):
    """Cooperative shutdown leaves the owning durable job recoverable."""


def _json_bytes(value: Any, limit: int) -> bytes:
    # Bound nesting before the encoder/engine encounters malicious recursion.
    pending = [iter((value,))]
    nodes = 1
    while pending:
        for item in pending[-1]:
            if len(pending) > 13:
                raise VerificationError("JSON structure exceeds verification bounds")
            if type(item) in (dict, list):
                nodes += len(item)
                if nodes > MAX_JSON_NODES:
                    raise VerificationError("JSON structure exceeds verification bounds")
                if type(item) is dict and any(type(k) is not str or len(k) > 80 for k in item):
                    raise VerificationError("Invalid JSON field name")
                pending.append(iter(item.values() if type(item) is dict else item))
                break
            if type(item) is float:
                if not math.isfinite(item):
                    raise VerificationError("Numbers must be finite")
            elif type(item) not in (str, int, bool, type(None)):
                raise VerificationError("Only JSON data is accepted")
        else:
            pending.pop()
    try:
        encoded = json.dumps(value, ensure_ascii=False, allow_nan=False, separators=(",", ":")).encode(
            "utf-8"
        )
    except (ValueError, OverflowError, RecursionError, UnicodeError) as exc:
        raise VerificationError("Invalid JSON data") from exc
    if len(encoded) > limit:
        raise VerificationError("JSON exceeds verification byte limit")
    return encoded


def validate_replay(replay: dict) -> None:
    if type(replay) is dict and replay.get("schema") == "bmt-packed-input-v1":
        from .path_wire import motion_bytes
        from .replay_wire import control_bytes
        from .trajectory_verifier import validate_envelope
        control_bytes(replay)
        if (type(replay.get("race_proof")) is not dict or type(replay.get("ghost", {})) is not dict
                or ("rewinds" in replay) != (replay["replay_schema"] == "bmt-replay-v2")
                or ("rewinds" in replay and not replay["rewinds"])):
            raise VerificationError("Malformed ranked evidence")
        motion_bytes(replay["race_proof"])
        validate_envelope({"schema":"bmt-trajectory-v1", "input_count":replay["frame_count"],
                           "race_proof":replay["race_proof"], "rewinds":replay.get("rewinds", [])})
        return
    if type(replay) is dict and replay.get("schema") == "bmt-trajectory-v1":
        from .trajectory_verifier import validate_envelope
        validate_envelope(replay)
        return
    proof = None
    if type(replay) is dict and "race_proof" in replay:
        proof = replay["race_proof"]
        if proof is None:
            raise VerificationError("Malformed race movement proof")
        if "ghost" in replay:
            if type(replay["ghost"]) is not dict:
                raise VerificationError("Malformed presentation ghost")
        replay = {key: value for key, value in replay.items() if key not in ("race_proof", "ghost")}
    if type(replay) is not dict or not (
        (set(replay) == {"schema", "frames"} and replay.get("schema") == REPLAY_SCHEMA)
        or (set(replay) == {"schema", "frames", "rewinds"} and replay.get("schema") == "bmt-replay-v2")
    ):
        raise VerificationError("Unsupported replay envelope")
    frames = replay["frames"]
    if type(frames) is not list or not 1 <= len(frames) <= MAX_FRAMES:
        raise VerificationError("Replay needs 1 to 216000 canonical input frames")
    for frame_index, frame in enumerate(frames):
        if type(frame) is not list or len(frame) not in (3, 4, 5) or any(type(value) is not int for value in frame):
            raise VerificationError("Each replay frame needs three to five quantized integers")
        if not -127 <= frame[0] <= 127 or not 0 <= frame[1] <= 255 or not 0 <= frame[2] <= 255 or (len(frame) >= 4 and not 0 <= frame[3] <= 255):
            raise VerificationError("Replay input outside quantized range")

        if len(frame) == 5 and (frame_index != 0 or frame[4] not in (1, 2)):
            raise VerificationError("Invalid launch marker")

    if proof is not None:
        validate_race_proof(proof, len(frames))

    events = replay.get("rewinds", [])
    if type(events) is not list or len(events) > 3 or (replay["schema"] == "bmt-replay-v2" and not events):
        raise VerificationError("Replay must contain one to three rewinds")
    offset, tick = 0, 0
    receipts = set()
    for event in events:
        if type(event) is not dict or set(event) != {"receipt_id", "input_offset", "from_tick", "to_tick"}:
            raise VerificationError("Malformed rewind")
        receipt = event["receipt_id"]
        if type(receipt) is not str or len(receipt) != 36 or receipt in receipts:
            raise VerificationError("Invalid or duplicate resume receipt")
        receipts.add(receipt)
        if any(type(event[k]) is not int for k in ("input_offset", "from_tick", "to_tick")):
            raise VerificationError("Rewind ticks must be integers")
        if not offset < event["input_offset"] < len(frames):
            raise VerificationError("Rewind input offsets must increase within replay")
        if event["from_tick"] != tick + event["input_offset"] - offset:
            raise VerificationError("Rewind timeline mismatch")
        if event["to_tick"] < 0 or not 1 <= event["from_tick"] - event["to_tick"] <= 1200:
            raise VerificationError("Rewind exceeds 10 seconds")
        offset, tick = event["input_offset"], event["to_tick"]


class GodotVerifier:
    def __init__(self, settings: Any):
        self.binary = str(settings.godot_bin)
        self.project = Path(settings.game_project).resolve()
        self.timeout = float(settings.verifier_timeout_seconds)
        self._versions: dict | None = None
        self._manifest_lock = threading.Lock()
        self._engine_checked = False
        production = getattr(settings, "environment", None) == "production"
        self.sandbox = production or getattr(settings, "verifier_sandbox", False) or bool(getattr(settings, "verifier_socket", ""))
        self.socket_path = getattr(settings, "verifier_socket", "")
        if self.sandbox and getattr(settings, "workload_role", "") in ("api", "worker", "admin"):
            self.socket_path = self.socket_path or "/run/bmt-verifier/engine.sock"
        self.persistent = getattr(settings, "persistent_verifier", False) and not self.sandbox
        self.recycle_jobs = getattr(settings, "verifier_recycle_jobs", 100)
        self._service = None
        self._directory = None
        self._log = None
        self._jobs = 0
        self.engine_pid = None
        self.idle_seconds = float(getattr(settings, "verifier_idle_seconds", 30))
        self._last_engine_use = time.monotonic()
        self._stop = threading.Event()
        self._geometry_cache = OrderedDict()
        self._geometry_lock = threading.Lock()
        atexit.register(self.close)

    def request_stop(self):
        self._stop.set()

    def retire_idle(self):
        """Release only an idle owned engine; retain the immutable build manifest.

        The same admission slot guards invocation and retirement. A concurrent
        long request can therefore never be terminated by the idle timer.
        """
        if self.idle_seconds <= 0 or self._service is None:
            return False
        if not _ENGINE_SLOT.acquire(blocking=False):
            return False
        try:
            if self._service is None or time.monotonic() - self._last_engine_use < self.idle_seconds:
                return False
            self.close()
            return True
        finally:
            _ENGINE_SLOT.release()

    def _check_stopping(self):
        if self._stop.is_set():
            raise VerifierStopping("Canonical verifier is stopping")

    @staticmethod
    def _kill_process(process):
        if process.poll() is None:
            if __import__("os").name == "nt":
                try:
                    result = subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"],
                        capture_output=True, timeout=2, check=False)
                    if result.returncode and process.poll() is None:
                        process.kill()
                except (OSError, subprocess.TimeoutExpired):
                    if process.poll() is None:
                        process.kill()
            else:
                process.kill()
        process.wait(timeout=10)

    def _run_process(self, command, *, timeout, **options):
        self._check_stopping()
        with subprocess.Popen(command, **options) as process:
            deadline = time.monotonic() + timeout
            try:
                while True:
                    self._check_stopping()
                    remaining = deadline - time.monotonic()
                    if remaining <= 0:
                        raise subprocess.TimeoutExpired(command, timeout)
                    try:
                        stdout, stderr = process.communicate(timeout=min(0.1, remaining))
                        return subprocess.CompletedProcess(command, process.returncode, stdout, stderr)
                    except subprocess.TimeoutExpired:
                        pass
            except BaseException:
                self._kill_process(process)
                raise

    def close(self):
        if self._service is not None:
            if self._service.poll() is None:
                (Path(self._directory.name) / "stop").touch()
                try:
                    self._service.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    self._kill_process(self._service)
            self._service = None
            self.engine_pid = None
        if self._log is not None:
            self._log.close()
            self._log = None
        if self._directory is not None:
            self._directory.cleanup()
            self._directory = None

    def _invoke_service(self, payload):
        self._check_stopping()
        request = _json_bytes(payload, MAX_REQUEST_BYTES)
        self._check_engine()
        try:
            if self._service is None or self._service.poll() is not None or self._jobs >= self.recycle_jobs:
                self.close()
                self._directory = tempfile.TemporaryDirectory(prefix="bmt-verifier-service-")
                folder = Path(self._directory.name)
                self._log = (folder / "engine.log").open("wb")
                self._service = subprocess.Popen([self.binary, "--headless", "--path", str(self.project),
                    "--script", "res://backend/runner.gd", "--", f"--service={folder}"],
                    stdin=subprocess.DEVNULL, stdout=self._log, stderr=subprocess.STDOUT)
                self._jobs = 0
            folder = Path(self._directory.name)
            output = folder / "output.json"
            output.unlink(missing_ok=True)
            token = uuid.uuid4().hex
            (folder / "input.json").write_bytes(request)
            pending = folder / "ready.pending"
            pending.write_text(token, encoding="ascii")
            pending.replace(folder / "ready")
            deadline = time.monotonic() + self.timeout
            while not output.is_file():
                self._check_stopping()
                if self._service.poll() is not None or time.monotonic() >= deadline:
                    raise VerifierUnavailable("Persistent verifier exited or timed out")
                if (folder / "engine.log").stat().st_size > 65536:
                    raise VerifierUnavailable("Verifier exceeded diagnostic output limit")
                time.sleep(0.01)
            self._jobs += 1
            diagnostics = (folder / "engine.log").read_text(encoding="utf8", errors="replace")
            if re.search(r"SCRIPT ERROR:|(?:^|\s)ERROR:|Parse Error:", diagnostics, re.IGNORECASE):
                raise VerifierUnavailable("Canonical verifier reported an engine error")
            result_limit = MAX_REQUEST_BYTES if payload.get("operation") in ("diagnostic_replay", "diagnostic_creator_test") else MAX_TRACK_BYTES + 4096
            if output.stat().st_size > result_limit:
                raise VerifierUnavailable("Canonical verifier exceeded result limit")
            response = json.loads(output.read_text(encoding="utf8"))
            if type(response) is not dict or response.get("job_token") != token or type(response.get("ok")) is not bool:
                raise VerifierUnavailable("Invalid persistent verifier response")
            self.engine_pid = response.get("engine_pid") if type(response.get("engine_pid")) is int else None
            if not response["ok"]:
                raise VerificationError(str(response.get("error", "Verification rejected"))[:500])
            if type(response.get("result")) is not dict:
                raise VerifierUnavailable("Canonical verifier failed closed")
            return response["result"]
        except VerificationError:
            raise
        except Exception as exc:
            self.close()
            if isinstance(exc, VerifierUnavailable):
                raise
            raise VerifierUnavailable("Canonical verification could not complete") from exc

    def engine_command(self, mode, directory, timeout, native):
        if not self.sandbox:
            return native
        if sys.platform != "linux":
            raise VerifierUnavailable("Isolated Godot requires Linux")
        return [sys.executable, "-I", str(Path(__file__).with_name("verifier_sandbox.py")),
                mode, str(directory), str(min(600, math.ceil(timeout)))]

    def engine_diagnostics(self, text):
        if self.sandbox:
            # Headless startup probes the desktop and writable font caches.
            expected = {'ERROR: Cannot create pipe from command: "xdg-user-dir" "DESKTOP" 2>/dev/null.',
                        'Fontconfig error: No writable cache directories'}
            text = "\n".join(line for line in text.splitlines() if line not in expected)
        return re.search(r"SCRIPT ERROR:|(?:^|\s)ERROR:|Parse Error:", text, re.IGNORECASE)

    def _check_engine(self) -> None:
        self._check_stopping()
        if self._engine_checked:
            return
        try:
            pinned = (self.project.parent / "godot-version.txt").read_text(encoding="utf-8-sig").strip()
            with tempfile.TemporaryDirectory(prefix="bmt-version-") as folder:
                command = self.engine_command("version", folder, 10, [self.binary, "--version"])
                result = self._run_process(command, stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE, timeout=10, env={} if self.sandbox else None)
        except (OSError, subprocess.SubprocessError) as exc:
            raise VerifierUnavailable("Pinned Godot verifier is unavailable") from exc
        if result.returncode != 0 or result.stdout.decode("utf-8", "replace").strip() != pinned:
            raise VerifierUnavailable("Godot executable does not match godot-version.txt")
        self._engine_checked = True

    def _invoke(self, payload: dict) -> dict:
        self._check_stopping()
        # Shared by all adapter instances within one API/worker process. Reject
        # overload immediately rather than accumulating costly engine children.
        if not _ENGINE_SLOT.acquire(blocking=False):
            raise VerifierUnavailable("Canonical verifier is busy; retry later")
        try:
            return self._invoke_locked(payload)
        finally:
            self._last_engine_use = time.monotonic()
            _ENGINE_SLOT.release()

    def _invoke_locked(self, payload: dict) -> dict:
        if self.socket_path:
            from .verifier_channel import exchange
            return exchange(self.socket_path, payload, self.timeout, self._check_stopping)
        if self.persistent:
            return self._invoke_service(payload)
        request = _json_bytes(payload, MAX_REQUEST_BYTES)
        self._check_engine()
        with tempfile.TemporaryDirectory(prefix="bmt-verify-") as folder:
            directory = Path(folder)
            input_path, output_path = directory / "input.json", directory / "output.json"
            input_path.write_bytes(request)
            command = [
                self.binary,
                "--headless",
                "--path",
                str(self.project),
                "--script",
                "res://backend/runner.gd",
                "--",
                f"--input={input_path}",
                f"--output={output_path}",
            ]
            try:
                with (directory / "engine.log").open("wb") as log:
                    process = self._run_process(
                        self.engine_command("verify", directory, self.timeout, command),
                        env={} if self.sandbox else None,
                        stdin=subprocess.DEVNULL,
                        stdout=log,
                        stderr=subprocess.STDOUT,
                        timeout=self.timeout,
                    )
                log_path = directory / "engine.log"
                if log_path.stat().st_size > 65536:
                    raise VerifierUnavailable("Verifier exceeded diagnostic output limit")
                diagnostics = log_path.read_text(encoding="utf-8", errors="replace")
                if self.engine_diagnostics(diagnostics):
                    raise VerifierUnavailable("Canonical verifier reported an engine error")
                result_limit = MAX_REQUEST_BYTES if payload.get("operation") in ("diagnostic_replay", "diagnostic_creator_test") else MAX_TRACK_BYTES + 4096
                if not output_path.is_file() or output_path.stat().st_size > result_limit:
                    raise VerifierUnavailable("Canonical verifier returned no bounded result")
                response = json.loads(output_path.read_text(encoding="utf-8"))
            except (OSError, subprocess.SubprocessError, ValueError) as exc:
                raise VerifierUnavailable("Canonical verification could not complete") from exc
            if type(response) is not dict or type(response.get("ok")) is not bool:
                raise VerifierUnavailable("Invalid canonical verifier response")
            if process.returncode == 2 and response["ok"] is False:
                raise VerificationError(str(response.get("error", "Verification rejected"))[:500])
            if (
                process.returncode != 0
                or response["ok"] is not True
                or type(response.get("result")) is not dict
            ):
                raise VerifierUnavailable("Canonical verifier failed closed")
            return response["result"]

    def manifest(self) -> dict:
        with self._manifest_lock:
            if self._versions is None:
                versions = self._invoke({"operation": "manifest"})
                if self.socket_path and versions.get("engine_version") != (
                    self.project.parent / "godot-version.txt").read_text(encoding="utf-8-sig").strip():
                    raise VerifierUnavailable("Sidecar Godot version mismatch")
                self._versions = versions
        return copy.deepcopy(self._versions)

    def validate_track(self, document: dict) -> dict:
        if type(document) is not dict:
            raise VerificationError("Track must be a JSON object")
        _json_bytes(document, MAX_TRACK_BYTES)
        return self._invoke({"operation": "track", "document": document})

    def prepare_track(self, document: dict) -> tuple[dict, dict]:
        """Normalize and validate an owner-approved legacy local track atomically."""
        if type(document) is not dict:
            raise VerificationError("Track must be a JSON object")
        _json_bytes(document, MAX_TRACK_BYTES)
        result = self._invoke({"operation": "prepare_track", "document": document})
        normalized, manifest = result.get("document"), result.get("manifest")
        if type(normalized) is not dict or type(manifest) is not dict:
            raise VerifierUnavailable("Canonical verifier returned no prepared track")
        _json_bytes(normalized, MAX_TRACK_BYTES)
        return normalized, manifest

    def verify_run(self, document: dict | None, replay: dict, vehicle_id: str, *, creator_test: bool = False, capture_ghost: bool = True, geometry: dict | None = None, daily_laps: bool = False, ranked_screen: bool = False) -> dict:
        """Use the server-selected check on the ticket's pinned track."""
        from .trajectory_verifier import check, duration, validate_envelope
        self._check_stopping()
        has_inputs = type(replay) is dict and replay.get("schema") in ("bmt-replay-v1", "bmt-replay-v2", "bmt-packed-input-v1")
        if has_inputs and not ranked_screen and (not creator_test or not replay.get("race_proof")):
            return self._simulate(document, replay, vehicle_id, creator_test=creator_test, capture_ghost=capture_ghost, daily_laps=daily_laps)
        if not creator_test and not (ranked_screen and has_inputs):
            raise VerificationError("Ranked racing requires recorded driving inputs")
        if type(replay) is not dict or not replay.get("race_proof"):
            raise VerificationError("Race trajectory is required; update the client")
        if replay.get("schema") == "bmt-trajectory-v1":
            validate_envelope(replay)
        if geometry is None:
            geometry = self.race_geometry(document)
        if vehicle_id not in geometry["maximum_speed"]:
            raise VerificationError("Unsupported vehicle")
        started = time.perf_counter_ns()
        result = check(geometry,replay["race_proof"],duration(replay),vehicle_id,creator_test=creator_test,
                       daily_laps=daily_laps,ranked_motion=ranked_screen)
        result["verification_compute_ms"] = (time.perf_counter_ns()-started)/1_000_000
        if ranked_screen:
            result["verification_method"] = "trajectory-ranked-v1"
        from .path_wire import presentation_ghost
        result["ghost"] = presentation_ghost(replay) if ranked_screen and capture_ghost else {}
        return result

    def race_geometry(self, document: dict) -> dict:
        key = __import__("hashlib").sha256(_json_bytes(document, MAX_TRACK_BYTES)).hexdigest()
        with self._geometry_lock:
            if key in self._geometry_cache:
                self._geometry_cache.move_to_end(key)
                return self._geometry_cache[key]
            result = self._invoke({"operation":"race_geometry","document":document})
            if (type(result.get("gates")) is not list or not result["gates"]
                    or type(result.get("manifest")) is not dict):
                raise VerifierUnavailable("Invalid track verification geometry")
            self._geometry_cache[key] = result
            while len(self._geometry_cache) > 128:
                self._geometry_cache.popitem(last=False)
            return result

    def verify_canonical_diagnostic(self, document: dict, replay: dict, vehicle_id: str, *, creator_test: bool = False, capture_ghost: bool = True) -> dict:
        return self._simulate(document, replay, vehicle_id, creator_test=creator_test, capture_ghost=capture_ghost)

    def _simulate(self, document, replay, vehicle_id, *, creator_test=False, capture_ghost=True, daily_laps=False):
        """Run the pinned physics with server-owned spawn, geometry and race rules."""
        if type(document) is not dict:
            raise VerificationError("Track must be a JSON object")
        _json_bytes(document, MAX_TRACK_BYTES)
        if replay.get("schema") == "bmt-packed-input-v1":
            from .replay_wire import unpack_replay
            replay = unpack_replay(replay)
        validate_replay(replay)
        if type(vehicle_id) is not str or vehicle_id not in self.manifest()["vehicles"]:
            raise VerificationError("Unsupported vehicle")
        result = self._invoke(
            {"operation": "diagnostic_creator_test" if creator_test else "diagnostic_replay", "document": document,
             "replay": {key: value for key, value in replay.items() if key not in ("race_proof", "ghost")},
             "daily_laps": daily_laps, "vehicle_id": vehicle_id, "capture_ghost":capture_ghost}
        )
        ticks, laps, milliseconds = result.get("time_ticks"), result.get("lap_ticks"), result.get("time_ms")
        if (
            type(ticks) is not int
            or ticks != len(replay["frames"]) - sum(e["from_tick"] - e["to_tick"] for e in replay.get("rewinds", []))
            or type(milliseconds) is not int
            or milliseconds <= 0
            or type(laps) is not list
            or (not 2 <= len(laps) <= 10 if daily_laps else len(laps) != (1 if creator_test else 5))
            or any(type(tick) is not int or tick <= 0 for tick in laps)
            or sum(laps) != ticks
        ):
            raise VerifierUnavailable("Canonical result failed timing invariants")
        if not creator_test and capture_ghost:
            validate_ghost(result.get("ghost"), ticks)
        return result


def finite_number(value):
    # JSON integers are unbounded. math.isfinite converts them to a float and
    # can raise OverflowError before a malformed sample reaches its bounds.
    if type(value) is int:
        return -sys.float_info.max <= value <= sys.float_info.max
    return type(value) is float and math.isfinite(value)


def validate_race_proof(proof, frames):
    from .path_wire import MOTION_SCHEMA, motion_bytes
    if type(proof) is dict and proof.get("schema") == MOTION_SCHEMA:
        motion_bytes(proof)
        return
    if (type(proof) is not dict or set(proof) not in ({"schema", "samples"}, {"schema", "samples", "incidents"})
            or proof.get("schema") != "bmt-race-proof-v1" or type(proof["samples"]) is not list
            or not 2 <= len(proof["samples"]) <= MAX_FRAMES // 6 + 12):
        raise VerificationError("Malformed race movement proof")
    previous = -1
    for sample in proof["samples"]:
        if (type(sample) is not list or len(sample) != 8
                or any(not finite_number(value) for value in sample)
                or type(sample[0]) is not int or not previous < sample[0] <= frames
                or type(sample[6]) is not int or sample[6] not in (0, 1)
                or not 0 <= sample[7] <= 32
                or any(abs(value) > 100000 for value in sample[1:6])):
            raise VerificationError("Malformed race movement sample")
        previous = sample[0]
    if proof["samples"][0][0] != 0:
        raise VerificationError("Movement proof must begin at the race start")


def validate_ghost(recording, race_ticks):
    """Derived presentation only; retain strict 20 Hz, duration and finite bounds."""
    if type(recording) is not dict or set(recording) != {"ticks", "poses"}:
        raise VerifierUnavailable("Canonical ghost is missing")
    duration, poses = recording["ticks"], recording["poses"]
    if (not finite_number(duration) or not 0 < duration <= race_ticks
            or type(poses) is not list or not 2 <= len(poses) <= MAX_FRAMES // 6 + 7):
        raise VerifierUnavailable("Canonical ghost exceeds recording bounds")
    previous = -1
    for pose in poses:
        if (type(pose) is not list or len(pose) != 7
                or any(not finite_number(value) for value in pose)
                or any(abs(value) > 100000 for value in pose[1:])
                or not previous < pose[0] <= duration):
            raise VerifierUnavailable("Canonical ghost has malformed samples")
        previous = pose[0]
    if poses[0][0] != 0 or poses[-1][0] != duration:
        raise VerifierUnavailable("Canonical ghost endpoints do not match the race")
