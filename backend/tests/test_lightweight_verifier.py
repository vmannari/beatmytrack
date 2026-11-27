import copy
import json
import subprocess
from pathlib import Path
from types import SimpleNamespace

import pytest
from sqlalchemy import select
from test_test_drivers import auth, bot_login, fleet
from test_test_drivers import drivers as drivers_fixture
from test_verifier import race_fixture as race_fixture_source
from test_verifier import real_verifier as real_verifier_source

from bmt_backend.background_work import BackgroundControl, BackgroundYielded
from bmt_backend.replay_wire import unpack_replay
from bmt_backend.track_models import Run
from bmt_backend.verifier import GodotVerifier, VerificationError, validate_replay
from bmt_backend.worker import process_one

drivers = drivers_fixture
race_fixture = race_fixture_source
real_verifier = real_verifier_source

@pytest.fixture(scope="module")
def proof(real_verifier, tmp_path_factory):
    import shutil
    folder = tmp_path_factory.mktemp("lightweight-proof")
    output = folder / "proof.json"
    root = Path(__file__).resolve().parents[2]
    project = folder / "game"
    shutil.copytree(real_verifier.project, project)
    for path in (project, *project.rglob("*")):
        path.chmod(path.stat().st_mode | 0o200)
    (project / "tests").mkdir(exist_ok=True)
    shutil.copyfile(root / "game/tests/test_lightweight_verifier.gd", project / "tests/test_lightweight_verifier.gd")
    command = [real_verifier.binary, "--headless", "--path", str(project), "--script",
        "res://tests/test_lightweight_verifier.gd", "--", f"--fixture={root / 'backend/tests/fixtures/verified_oval.json'}",
        f"--proof-output={output}"]
    result = subprocess.run(command, capture_output=True, timeout=90, check=False)
    assert result.returncode == 0, (result.stdout + result.stderr).decode(errors="replace")
    return json.loads(output.read_text())


@pytest.fixture(scope="module")
def creator_proof(real_verifier, tmp_path_factory):
    import shutil
    folder = tmp_path_factory.mktemp("creator-proof")
    project = folder / "game"
    shutil.copytree(real_verifier.project, project)
    for path in (project, *project.rglob("*")):
        path.chmod(path.stat().st_mode | 0o200)
    script = project / "backend/record_creator_fixture.gd"
    script.write_text('''extends "res://backend/runner.gd"
func run() -> void:
 var fixture_path: String = ""
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--fixture="): fixture_path = arg.trim_prefix("--fixture=")
  if arg.begins_with("--output="): output_path = arg.trim_prefix("--output=")
 var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fixture_path))
 var track: NativeTrack = TrackCompiler.compile(fixture.document)
 track.spawn = Vector2(fixture.document.start_line.position[0],fixture.document.start_line.position[1])
 track.spawn_heading = PI*0.5-deg_to_rad(float(fixture.document.start_line.heading))
 var sim := VehicleSimulation.new(VehicleCatalog.config("compact"))
 sim.reset(track.spawn,track.spawn_heading)
 var session := TrackSession.new(120,1)
 var trace = preload("res://backend/race_proof.gd").new()
 trace.capture(sim.state,session,true)
 var driver := RouteDriver.new()
 for tick: int in range(24000):
  var frame: DriveFrame = driver.sample(sim.state,track,sim.config)
  var before: Vector2 = sim.state.position
  var layer: int = int(sim.state.track_elevated)
  sim.step(frame,track)
  session.advance(track,before,sim.state.position,sim.state.route_index,sim.state.track_elevated,layer)
  trace.capture(sim.state,session)
  if session.finished: break
 if not session.finished: respond({},"Creator fixture did not finish"); return
 respond({"schema":"bmt-trajectory-v1","input_count":session.elapsed_ticks,"race_proof":trace.recording(session)})
''')
    output = folder / "creator.json"
    root = Path(__file__).resolve().parents[2]
    result = subprocess.run([real_verifier.binary, "--headless", "--path", str(project), "--script",
        "res://backend/record_creator_fixture.gd", "--", f"--fixture={root / 'backend/tests/fixtures/verified_oval.json'}",
        f"--output={output}"], capture_output=True, timeout=90, check=False)
    assert result.returncode == 0, (result.stdout + result.stderr).decode(errors="replace")
    response = json.loads(output.read_text())
    assert response["ok"], response
    return response["result"]


@pytest.mark.godot
def test_trajectory_acceptance_rejects_bad_movement_without_simulation(real_verifier, race_fixture, proof):
    verifier = GodotVerifier(SimpleNamespace(godot_bin=real_verifier.binary,
        game_project=real_verifier.project, verifier_timeout_seconds=90, persistent_verifier=True))
    try:
        replay = {"schema":"bmt-trajectory-v1","input_count":race_fixture["time_ticks"],"race_proof":proof}
        from bmt_backend.trajectory_verifier import check, duration
        geometry = verifier.race_geometry(race_fixture["document"])

        def check_path(packet):
            return check(geometry, packet["race_proof"], duration(packet), "compact")

        baseline = check_path(replay)
        assert baseline["verification_method"] == "trajectory-v1"
        assert baseline["time_ticks"] == race_fixture["time_ticks"]
        assert baseline["lap_ticks"] == [2634, 2532, 2531, 2530, 2530]
        wrong_velocity = {**proof, "samples": [list(row) for row in proof["samples"]]}
        for row in wrong_velocity["samples"][100:110]:
            row[4:6] = [0.0, 0.0]
        with pytest.raises(VerificationError, match="velocity"):
            check(geometry, wrong_velocity, race_fixture["time_ticks"], "compact", ranked_motion=True)
        import base64
        import zlib
        surface = geometry["motion_surface"]
        x, y = proof["samples"][120][1:3]
        index = (int((geometry["extent"][1]-y)/surface["cell"])*surface["width"]
                 + int((x+geometry["extent"][0])/surface["cell"]))
        mask = bytearray((surface["width"]*surface["height"]+7)//8)
        mask[index >> 3] |= 1 << (index & 7)
        blocked = {**surface, "solid":base64.b64encode(zlib.compress(mask)).decode()}
        with pytest.raises(VerificationError, match="solid obstacle"):
            check({**geometry, "motion_surface":blocked}, proof, race_fixture["time_ticks"], "compact", ranked_motion=True)
        elevated = {**proof, "samples":[list(row) for row in proof["samples"]]}
        elevated["samples"][120][6] = 1
        bridge = {**surface, "flat":False, "spans":[[x+100, y+100, 1, 0, 8, 4]]}
        with pytest.raises(VerificationError, match="outside the bridge deck"):
            check({**geometry, "motion_surface":bridge}, elevated, race_fixture["time_ticks"], "compact", ranked_motion=True)
        assert baseline["manifest"] == race_fixture["release_manifest"]
        def forbidden_engine(*_args, **_kwargs):
            raise AssertionError("Race acceptance must not execute the engine")
        verifier._invoke = forbidden_engine
        path = {"schema":"bmt-race-path-v1","samples":[[row[0],row[1],row[2],row[6]] for row in proof["samples"]]}
        compact = {**replay,"race_proof":path}
        assert check_path(compact)["lap_ticks"] == baseline["lap_ticks"]
        rewind = {**compact,"input_count":12757+1200,"rewinds":[{"receipt_id":"00000000-0000-0000-0000-000000000001","input_offset":3600,"from_tick":3600,"to_tick":2400}]}
        assert check_path(rewind)["time_ticks"] == 12757
        reversed_path = {**compact,"race_proof":{"schema":path["schema"],"samples":list(reversed(path["samples"]))}}
        with pytest.raises(VerificationError):
            check_path(reversed_path)
        altered = copy.deepcopy(replay)
        altered["race_proof"]["samples"][1][1] += 40
        with pytest.raises(VerificationError,match="jumps"):
            check_path(altered)
        incomplete = copy.deepcopy(replay)
        incomplete["input_count"] -= 1
        with pytest.raises(VerificationError):
            check_path(incomplete)
        with pytest.raises(VerificationError, match="driving inputs"):
            verifier.verify_run(race_fixture["document"], replay, "compact")
    finally:
        verifier.close()


@pytest.mark.parametrize("bad", [None, {}, {"schema": "bmt-race-proof-v1", "samples": []},
    {"schema": "bmt-race-proof-v1", "samples": [[0, 0, 0, 0, 0, 0, True, 0], [6, 0, 0, 0, 0, 0, 0, 0]]},
    {"schema": "bmt-race-proof-v1", "samples": [[0, 0, 0, 0, 0, 0, 0, 0], [6, float("nan"), 0, 0, 0, 0, 0, 0]]}])
def test_malformed_proof_fails_closed(bad):
    with pytest.raises(VerificationError):
        validate_replay({"schema": "bmt-replay-v1", "frames": [[0, 0, 0]] * 6, "race_proof": bad})


def test_packed_transport_preserves_evidence_and_pending_poll_budget():
    import base64

    from bmt_backend.runs import pending_poll_ms
    from bmt_backend.track_models import now
    evidence = {"schema": "bmt-race-proof-v1", "samples": [[0, 0., 0., 0., 0., 0., 0, 0.], [6, 0., 0., 0., 0., 0., 0, 0.]]}
    wire = {"schema": "bmt-packed-input-v1", "replay_schema": "bmt-replay-v1", "frame_count": 6,
        "controls": base64.b64encode(bytes([3, 127, 0, 0, 0, 0]) * 6).decode(), "race_proof": evidence}
    replay = unpack_replay(wire)
    validate_replay(replay)
    assert replay["race_proof"] == evidence and len(replay["frames"]) == 6
    run = SimpleNamespace(status="queued", created_at=now())
    assert pending_poll_ms(run) == 1000
    run.created_at -= 11
    assert pending_poll_ms(run) == 2500
    run.status = "verified"
    assert pending_poll_ms(run) == 0


@pytest.mark.godot
def test_real_http_worker_accepts_light_proof_and_retries_same_evidence(auth_app, auth_client, sign_in, real_verifier, race_fixture, proof, creator_proof):
    import uuid
    verifier = GodotVerifier(SimpleNamespace(godot_bin=real_verifier.binary,
        game_project=real_verifier.project, verifier_timeout_seconds=90, persistent_verifier=True))
    auth_app.state.verifier = verifier
    methods = []
    original = verifier.verify_run
    def observed(*args, **kwargs):
        result = original(*args, **kwargs)
        methods.append(result.get("verification_method", "canonical-replay"))
        return result
    verifier.verify_run = observed
    try:
        login = sign_in("Light proof driver")
        headers = {"Authorization": "Bearer " + login["access_token"]}
        def write(path, body, key=None):
            return auth_client.post("/v1" + path, json=body,
                headers={**headers, "Idempotency-Key": key or str(uuid.uuid4())})
        from bmt_backend.community import TERMS_VERSION
        from bmt_backend.publications import CONTRACT_FIELDS
        assert write("/community/terms", {"version": TERMS_VERSION, "accepted": True}).status_code == 200
        document = {**race_fixture["document"], "name": "Light proof oval", "creator": login["player"]["display_name"]}
        manifest = verifier.validate_track(document)
        contract = {field: manifest[field] for field in CONTRACT_FIELDS if field != "config_hash"}
        contract["config_hash"] = manifest["vehicles"]["compact"]["config_hash"]
        track = write("/publications", {"name": document["name"], "document": document,
            "vehicle_id": "compact", "contract": contract, "replay": creator_proof})
        assert track.status_code == 202, track.text
        assert process_one(auth_app)
        publication = auth_client.get("/v1/me/publications/" + track.json()["publication_id"], headers=headers).json()
        assert publication["state"] == "published", publication
        ticket = write("/run-tickets", {"version_id": publication["receipt"]["version_id"], "vehicle_id": "compact"})
        assert ticket.status_code == 201, ticket.text
        wire = {"schema":"bmt-trajectory-v1","input_count":race_fixture["time_ticks"],"race_proof":proof}
        rejected = write("/runs", {"ticket_id":ticket.json()["ticket_id"], "replay":wire})
        assert rejected.status_code == 422 and rejected.json()["detail"] == "RANKED_INPUTS_REQUIRED"
        input_only = {"ticket_id": ticket.json()["ticket_id"], "replay": race_fixture["replay"]}
        assert write("/runs", input_only).json()["detail"] == "RANKED_TRAJECTORY_REQUIRED"
        from bmt_backend.path_wire import MOTION, MOTION_SCHEMA
        import base64
        packed = {"schema": MOTION_SCHEMA, "count": len(proof["samples"]),
                  "data": base64.b64encode(b"".join(MOTION.pack(r[0],r[1],r[2],r[4],r[5],r[6])
                                                    for r in proof["samples"])).decode()}
        ghost = {"schema":"bmt-motion-ghost-v1","ticks":race_fixture["time_ticks"],
                 "poses":[s[3] for s in proof["samples"]]}
        ghost["poses"][10] = [0.5,proof["samples"][10][3],0.02,0.01]
        last = proof["samples"][-1]
        ghost["poses"][-1] = [last[0],last[1],last[2],0,last[3],0,0]
        raw = bytearray()
        for frame in race_fixture["replay"]["frames"]:
            steer, throttle, brake, handbrake, launch = (frame+[0,0])[:5]
            raw.extend((len(frame),steer+127,throttle,brake,handbrake,launch))
        body = {"ticket_id": ticket.json()["ticket_id"], "replay": {
            "schema":"bmt-packed-input-v1", "replay_schema":"bmt-replay-v1", "frame_count":race_fixture["time_ticks"],
            "controls":base64.b64encode(raw).decode(), "race_proof":packed, "ghost":ghost}}
        key = str(uuid.uuid4())
        submitted = write("/runs", body, key)
        assert submitted.status_code == 202, submitted.text
        run_id = submitted.json()["run_id"]
        assert write("/runs", body, key).json()["run_id"] == run_id
        assert process_one(auth_app)
        assert methods == ["trajectory-v1", "trajectory-ranked-v1"]
        result = auth_client.get("/v1/runs/" + run_id, headers=headers).json()
        assert result["status"] == "verified" and result["time_ticks"] == 12757
        assert result["lap_ticks"] == [2634, 2532, 2531, 2530, 2530]
        assert write("/runs", body, key).json()["run_id"] == run_id
        with auth_app.state.session_factory() as session:
            run = session.get(Run, run_id)
            assert auth_app.state.blobs.get_json(run.replay_hash) == body["replay"]
            assert run.verification_method == "trajectory-ranked-v1"
            assert run.ghost_hash
            poses = auth_app.state.blobs.get_json(run.ghost_hash)["poses"]
            assert poses[10][3:] == ghost["poses"][10] and poses[-1] == ghost["poses"][-1]
        # The next new driver crosses the track-wide threshold. The light job
        # cannot publish a score until the second job has replayed its inputs.
        from bmt_backend.track_models import TrackVersion, PersonalBest
        with auth_app.state.session_factory() as session:
            session.get(TrackVersion, publication["receipt"]["version_id"]).verified_finishers = 1000
            session.commit()
        login = sign_in("Qualifying driver")
        headers = {"Authorization": "Bearer " + login["access_token"]}
        assert write("/community/terms", {"version": TERMS_VERSION, "accepted": True}).status_code == 200
        issued = write("/run-tickets", {"version_id": publication["receipt"]["version_id"], "vehicle_id":"compact"})
        body["ticket_id"] = issued.json()["ticket_id"]
        response = write("/runs", body)
        assert response.status_code == 202, response.text
        pending_id = response.json()["run_id"]
        assert process_one(auth_app)
        with auth_app.state.session_factory() as session:
            pending = session.get(Run, pending_id)
            assert pending.status == "queued" and pending.verification_method == "replay-pending"
            assert session.get(PersonalBest, (pending.board_id,pending.player_id)) is None
        assert process_one(auth_app)
        with auth_app.state.session_factory() as session:
            pending = session.get(Run, pending_id)
            assert pending.status == "verified" and pending.verification_method == "canonical-replay"
            assert session.get(Run, run_id).verification_method == "trajectory-ranked-v1"
        assert methods[-2:] == ["trajectory-ranked-v1", "canonical-replay"]
        login = sign_in("Unconfirmed qualifying result")
        headers = {"Authorization": "Bearer " + login["access_token"]}
        assert write("/community/terms", {"version": TERMS_VERSION, "accepted": True}).status_code == 200
        issued = write("/run-tickets", {"version_id": publication["receipt"]["version_id"], "vehicle_id":"compact"})
        body["ticket_id"] = issued.json()["ticket_id"]
        body["replay"]["controls"] = base64.b64encode(bytes([3,127,0,0,0,0])*race_fixture["time_ticks"]).decode()
        queued = write("/runs", body)
        assert queued.status_code == 202, queued.text
        assert process_one(auth_app) and process_one(auth_app)
        with auth_app.state.session_factory() as session:
            rejected = session.get(Run, queued.json()["run_id"])
            assert rejected.status == "rejected" and rejected.failure_code == "invalid_replay"
            assert session.get(PersonalBest, (rejected.board_id,rejected.player_id)) is None
    finally:
        verifier.close()


def test_player_run_preempts_background_and_bypasses_older_artificial_jobs(drivers):
    population = fleet(drivers, count=1)
    bot = bot_login(drivers, population["profiles"][0])
    with drivers.factory() as session:
        from bmt_backend.track_models import TrackVersion
        version = session.scalar(select(TrackVersion.id).where(TrackVersion.state == "published"))
    def submit(login, artificial):
        ticket = drivers.client.post("/v1/run-tickets", json={"version_id": version, "vehicle_id": "compact",
            "test_population": artificial}, headers=auth(login)).json()
        response = drivers.client.post("/v1/runs", json={"ticket_id": ticket["ticket_id"],
            "replay": {"schema": "bmt-replay-v1", "frames": [[0, 255, 0]] * 20}}, headers=auth(login))
        assert response.status_code == 202, response.text
        return response.json()["run_id"]
    bot_run = submit(bot, True)
    control = BackgroundControl(drivers.app)
    assert not control.is_set()  # Artificial backlog never interrupts generation.
    human_run = submit(drivers.login, False)
    control.next_check = 0
    with pytest.raises(BackgroundYielded):
        control.is_set()
    assert process_one(drivers.app)
    with drivers.factory() as session:
        assert session.get(Run, human_run).status == "verified"
        assert session.get(Run, bot_run).status == "queued"
    assert process_one(drivers.app)
    control.next_check = 0
    assert not control.is_set()
