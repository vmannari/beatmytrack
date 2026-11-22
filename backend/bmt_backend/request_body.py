"""Bounded ASGI request-body decoding with independent wire/decoded accounting."""

import asyncio
import time
import zlib

from fastapi import HTTPException

DISCOVERY_BODY_STALL_SECONDS = 2.0
CONTROL_BODY_SECONDS = 5.0
CONTROL_BODY_STALL_SECONDS = 2.0


class BoundedBody:
    def __init__(self):
        self.wire_bytes = 0
        self.decoded_bytes = 0
        self.complete = False

    async def read(
        self,
        receive,
        *,
        encoding,
        limit,
        body_allowed,
        health,
        control,
        discovery,
        small_discovery,
        prefetched,
    ):
        inflater = zlib.decompressobj(16 + zlib.MAX_WBITS) if encoding == b"gzip" else None
        body = bytearray()
        self.wire_bytes = 0
        try:
            body_deadline = time.monotonic() + (
                CONTROL_BODY_SECONDS if control else 5 if small_discovery else 30
            )
            while True:
                remaining = max(0, body_deadline - time.monotonic())
                stall = (
                    CONTROL_BODY_STALL_SECONDS
                    if control
                    else DISCOVERY_BODY_STALL_SECONDS
                    if discovery
                    else remaining
                )
                if prefetched is not None:
                    message, prefetched = prefetched, None
                else:
                    message = await asyncio.wait_for(receive(), min(stall, remaining))
                if message["type"] == "http.disconnect":
                    return
                chunk = message.get("body", b"")
                if chunk and not body_allowed:
                    raise HTTPException(400, "REQUEST_BODY_NOT_ALLOWED")
                self.wire_bytes += len(chunk)
                if self.wire_bytes > limit:
                    raise HTTPException(413, "PAYLOAD_TOO_LARGE")
                if inflater is not None:
                    try:
                        chunk = inflater.decompress(chunk, limit - len(body) + 1)
                    except zlib.error:
                        raise HTTPException(400, "INVALID_GZIP")
                body.extend(chunk)
                if health and body:
                    raise HTTPException(400, "HEALTH_REQUEST_BODY_NOT_ALLOWED")
                if len(body) > limit:
                    raise HTTPException(413, "PAYLOAD_TOO_LARGE")
                if not message.get("more_body", False):
                    self.complete = True
                    break
        except (asyncio.TimeoutError, TimeoutError):
            raise HTTPException(408, "REQUEST_BODY_TIMEOUT")
        if inflater is not None and (not inflater.eof or inflater.unused_data or inflater.unconsumed_tail):
            raise HTTPException(400, "INVALID_GZIP")
        self.decoded_bytes = len(body)
        return body
