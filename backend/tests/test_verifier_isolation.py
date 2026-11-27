"""Regression checks for the native verifier trust boundary."""
import json
import socket
import struct
import time
from types import SimpleNamespace

import pytest

from bmt_backend.verifier import GodotVerifier, VerificationError, VerifierUnavailable
from bmt_backend.verifier_channel import MAX_REQUEST_BYTES, handle, receive, send


def test_supervised_verifier_receives_no_workload_credentials(monkeypatch):
    from bmt_backend import service_worker
    monkeypatch.setenv("BMT_DATABASE_URL", "private-database-credential")
    monkeypatch.setenv("GOOGLE_APPLICATION_CREDENTIALS", "/private/adc.json")
    monkeypatch.setenv("BMT_DEV_AUTH_KEY", "private-test-key")
    captured = {}
    def spawn(command, **kwargs):
        captured.update(kwargs)
        return object()
    monkeypatch.setattr(service_worker.subprocess, "Popen", spawn)
    service_worker._spawn("verifier", ["python", "-m", "bmt_backend.verifier_channel"])
    assert captured["env"] == {"HOME": "/tmp/bmt", "LANG": "C.UTF-8"}


def test_shipping_verifier_cannot_fall_back_to_an_engine(tmp_path, monkeypatch):
    client = GodotVerifier(SimpleNamespace(game_project=tmp_path, godot_bin="unused",
        verifier_timeout_seconds=1, environment="production", workload_role="worker"))
    assert client.socket_path == "/run/bmt-verifier/engine.sock"
    monkeypatch.setattr(client, "socket_path", str(tmp_path / "absent"))
    monkeypatch.setattr(client, "_run_process", lambda *a, **k: pytest.fail("Started local engine"))
    with pytest.raises(VerifierUnavailable):
        client.validate_track({})


@pytest.mark.parametrize("job,status", [
    ({"operation": "manifest"}, "ok"),
    ({"operation": "service"}, "invalid"),
    ({"operation": "track", "document": {}}, "invalid"),
])
def test_channel_dispatches_only_fixed_jobs(job, status):
    def invoke(payload):
        assert payload["operation"] == "track"
        raise VerificationError("Track rejected")

    server, client = socket.socketpair()
    with server, client:
        send(client, json.dumps(job).encode(), 1)
        handle(server, SimpleNamespace(_invoke=invoke, manifest=lambda: {"tick_rate": 120}))
        response = receive(client, 1024, time.monotonic() + 1)
    assert response["status"] == status


def test_oversized_frame_is_rejected_before_body_read():
    server, client = socket.socketpair()
    with server, client:
        client.sendall(struct.pack("!I", MAX_REQUEST_BYTES + 1))
        with pytest.raises(ValueError, match="size"):
            receive(server, MAX_REQUEST_BYTES, time.monotonic() + 1)
