"""Bounded local transport between a credentialed workload and the native verifier."""
import json
import os
import socket
import struct
import time
from pathlib import Path
from types import SimpleNamespace

from .json_data import parse_json
from .verifier import (MAX_JSON_NODES, MAX_REQUEST_BYTES, GodotVerifier, VerificationError,
                       VerifierUnavailable, _json_bytes)

SOCKET_PATH = "/run/bmt-verifier/engine.sock"
OPERATIONS = {"manifest", "track", "prepare_track", "race_geometry", "diagnostic_replay",
              "diagnostic_creator_test"}


def receive(peer, limit, deadline, check=None):
    def read(count):
        data = bytearray()
        while len(data) < count:
            if check:
                check()
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError
            peer.settimeout(min(0.25, remaining))
            try:
                chunk = peer.recv(min(65536, count - len(data)))
            except socket.timeout:
                continue
            if not chunk:
                raise ConnectionError("Incomplete verifier frame")
            data.extend(chunk)
        return data

    size, = struct.unpack("!I", read(4))
    if not 0 < size <= limit:
        raise ValueError("Invalid verifier frame size")
    return parse_json(read(size), maximum_nodes=MAX_JSON_NODES + 16)


def send(peer, body, timeout):
    peer.settimeout(timeout)
    peer.sendall(struct.pack("!I", len(body)))
    peer.sendall(body)


def exchange(path, payload, timeout, check):
    if not hasattr(socket, "AF_UNIX"):
        raise VerifierUnavailable("Isolated verifier requires Unix sockets")
    body = _json_bytes(payload, MAX_REQUEST_BYTES)
    deadline = time.monotonic() + timeout
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as peer:
            startup_deadline = min(deadline, time.monotonic() + 5)
            while True:
                check()
                peer.settimeout(min(timeout, 2))
                try:
                    peer.connect(path)
                    break
                except (FileNotFoundError, ConnectionRefusedError):
                    if payload.get("operation") != "manifest" or time.monotonic() >= startup_deadline:
                        raise
                    time.sleep(0.1)
            send(peer, body, min(timeout, 5))
            response = receive(peer, MAX_REQUEST_BYTES + 256, deadline, check)
    except (OSError, ValueError, RecursionError) as exc:
        raise VerifierUnavailable("Cannot reach isolated verifier or read its result") from exc
    if isinstance(response, dict):
        if response.get("status") == "ok" and isinstance(response.get("result"), dict):
            return response["result"]
        if response.get("status") == "invalid":
            raise VerificationError(str(response.get("detail", "Verification rejected"))[:500])
    raise VerifierUnavailable("Isolated verifier unavailable")


def handle(peer, verifier):
    try:
        payload = receive(peer, MAX_REQUEST_BYTES, time.monotonic() + 5)
        if type(payload) is not dict or payload.get("operation") not in OPERATIONS:
            raise VerificationError("Unknown verifier operation")
        result = verifier.manifest() if payload["operation"] == "manifest" else verifier._invoke(payload)
        response = {"status": "ok", "result": result}
    except VerificationError as exc:
        response = {"status": "invalid", "detail": str(exc)[:500]}
    except (VerifierUnavailable, OSError, ValueError, TypeError, RecursionError):
        response = {"status": "unavailable"}
    body = json.dumps(response, separators=(",", ":"), ensure_ascii=False, allow_nan=False).encode()
    if len(body) > MAX_REQUEST_BYTES + 256:
        body = b'{"status":"unavailable"}'
    send(peer, body, 5)


def serve():
    import fcntl
    path = Path(SOCKET_PATH)
    verifier = GodotVerifier(SimpleNamespace(godot_bin="/usr/local/bin/godot",
        game_project="/opt/bmt/game", verifier_timeout_seconds=90, verifier_sandbox=True))
    # Refuse to advertise readiness unless the pinned engine runs inside both filters.
    verifier.manifest()
    with (path.parent / "broker.lock").open("a") as lock, socket.socket(socket.AF_UNIX) as listener:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        path.unlink(missing_ok=True)
        listener.bind(str(path))
        os.chmod(path, 0o660)
        listener.listen(2)
        while True:
            peer, _ = listener.accept()
            with peer:
                try:
                    handle(peer, verifier)
                except (OSError, ValueError, RecursionError):
                    continue


if __name__ == "__main__":
    serve()
