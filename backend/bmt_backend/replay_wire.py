"""Lossless versioned transport for every 120 Hz input, launch marker and rewind."""
import base64
import binascii

from fastapi import HTTPException

MAX_FRAMES = 216000


def unpack_replay(value, *, keep_motion_controls=False):
    if value.get("schema") == "bmt-trajectory-v1":
        from .path_wire import unpack_path
        if type(value.get("race_proof")) is dict:
            return {**value, "race_proof": unpack_path(value["race_proof"])}
        return value
    if value.get("schema") != "bmt-packed-input-v1":
        return value
    from .path_wire import MOTION_SCHEMA
    if (keep_motion_controls and type(value.get("race_proof")) is dict
            and value["race_proof"].get("schema") == MOTION_SCHEMA):
        return value  # validate_replay checks the packed channels at admission.
    from .verifier import VerificationError
    try:
        raw = control_bytes(value)
    except VerificationError:
        raise HTTPException(422, "INVALID_PACKED_REPLAY") from None
    frames = []
    for offset in range(0, len(raw), 6):
        width, steer, throttle, brake, handbrake, launch = raw[offset:offset+6]
        frames.append([steer-127, throttle, brake, handbrake, launch][:width])
    replay = {"schema": value["replay_schema"], "frames": frames}
    for key in ("rewinds", "race_proof", "ghost"):
        if key in value:
            replay[key] = value[key]
    return replay


def control_bytes(value):
    from .verifier import VerificationError
    count, controls = value.get("frame_count"), value.get("controls")
    if (set(value) - {"schema", "replay_schema", "frame_count", "controls", "rewinds", "race_proof", "ghost"}
            or type(count) is not int or not 1 <= count <= MAX_FRAMES
            or type(controls) is not str or len(controls) != count * 8
            or value.get("replay_schema") not in ("bmt-replay-v1", "bmt-replay-v2")):
        raise VerificationError("INVALID_PACKED_REPLAY")
    try:
        raw = base64.b64decode(controls, validate=True)
    except (binascii.Error, ValueError):
        raise VerificationError("INVALID_PACKED_REPLAY") from None
    if len(raw) != count * 6:
        raise VerificationError("INVALID_PACKED_REPLAY")
    widths, handbrakes = raw[0::6], raw[4::6]
    if (widths[0] not in (3, 4, 5) or widths[1:].strip(b"\x03\x04")
            or 255 in raw[1::6] or raw[11::6].strip(b"\0")
            or (raw[5] not in (1, 2) if widths[0] == 5 else raw[5] != 0)
            or (handbrakes.strip(b"\0") and any(w == 3 and h for w, h in zip(widths, handbrakes)))):
        raise VerificationError("INVALID_PACKED_REPLAY")
    return raw
