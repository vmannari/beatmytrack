"""Per-request ASGI response headers, error envelopes and byte accounting."""

import time
import uuid

from starlette.responses import JSONResponse


class RequestResponse:
    def __init__(self, scope, receive, send):
        self.scope, self.receive, self._send = scope, receive, send
        self.request_id = str(uuid.uuid4())
        scope.setdefault("state", {})["request_id"] = self.request_id
        self.status = 500
        self.response_started = False
        self.response_bytes = 0
        self.body_complete = False

    async def send(self, message):
        if message["type"] == "http.response.start":
            self.response_started = True
            self.status = message["status"]
            message["headers"] += [
                (b"x-request-id", self.request_id.encode()),
                (b"x-content-type-options", b"nosniff"),
            ]
            if not self.body_complete and self.scope.get("http_version") in ("1.0", "1.1"):
                # Rejections before draining a body must also release the
                # transport slot, even if the sender keeps its socket open.
                message["headers"].append((b"connection", b"close"))
            if not any(name.lower() == b"x-server-time" for name, _ in message["headers"]):
                message["headers"].append((b"x-server-time", str(int(time.time())).encode()))
            if not any(name.lower() == b"cache-control" for name, _ in message["headers"]):
                message["headers"].append((b"cache-control", b"no-store"))
            if self.status in (429, 503) and not any(
                name.lower() == b"retry-after" for name, _ in message["headers"]
            ):
                message["headers"].append((b"retry-after", b"60" if self.status == 429 else b"5"))
        elif message["type"] == "http.response.body":
            self.response_bytes += len(message.get("body", b""))
        await self._send(message)

    async def error(self, code, message, headers=None):
        return await JSONResponse(
            {"detail": message, "request_id": self.request_id}, status_code=code, headers=headers
        )(self.scope, self.receive, self.send)
