"""A failed or cancelled upload must leave capacity for the next request."""
import asyncio
import gzip
from contextlib import suppress
from dataclasses import replace

import pytest
from fastapi import FastAPI

from bmt_backend.middleware import RequestBoundary


@pytest.mark.parametrize("failure", ["disconnect", "gzip", "json", "endpoint", "cancel"])
def test_upload_capacity_recovers_after_failure(auth_app, failure):
    app = FastAPI()

    @app.post("/v1/publications")
    async def submit(body: dict):
        if body.get("fail"):
            raise ValueError("fixture endpoint failure")
        return {"accepted": True}

    boundary = RequestBoundary(
        app, replace(auth_app.state.settings, upload_concurrency=1), auth_app.state.session_factory
    )

    async def exercise():
        scope = {
            "type": "http", "http_version": "1.1", "method": "POST", "scheme": "http",
            "path": "/v1/publications", "raw_path": b"/v1/publications", "query_string": b"",
            "root_path": "", "client": ("192.0.2.50", 1234), "server": ("test", 80), "app": app,
            "headers": [(b"content-type", b"application/json")],
        }
        response = []
        waiting = asyncio.Event()
        if failure in ("disconnect", "cancel"):
            messages = [{"type": "http.request", "body": b"{", "more_body": True}]
        else:
            body = b'{"fail":true}' if failure == "endpoint" else b"{"
            if failure == "gzip":
                body = gzip.compress(b"{}")[:-4]
                scope["headers"].append((b"content-encoding", b"gzip"))
            messages = [{"type": "http.request", "body": body, "more_body": False}]

        async def receive():
            if messages:
                return messages.pop(0)
            waiting.set()
            if failure == "cancel":
                await asyncio.Event().wait()
            return {"type": "http.disconnect"}

        async def send(message):
            response.append(message)

        if failure == "cancel":
            task = asyncio.create_task(boundary(scope, receive, send))
            await asyncio.wait_for(waiting.wait(), timeout=2)
            task.cancel()
            with suppress(asyncio.CancelledError):
                await task
        elif failure == "endpoint":
            with pytest.raises(ValueError):
                await boundary(scope, receive, send)
        else:
            await boundary(scope, receive, send)
        if failure in ("gzip", "json", "endpoint"):
            assert response[0]["status"] == (500 if failure == "endpoint" else 400)
        else:
            assert response == []

        response.clear()
        scope["state"] = {}
        scope["headers"] = [(b"content-type", b"application/json")]
        messages.append({"type": "http.request", "body": b"{}", "more_body": False})
        await boundary(scope, receive, send)
        assert response[0]["status"] == 200
        assert b'"accepted":true' in response[-1]["body"]

    asyncio.run(exercise())
