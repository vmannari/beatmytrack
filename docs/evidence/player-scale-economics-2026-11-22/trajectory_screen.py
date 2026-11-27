"""Time a feasibility probe on the flat verified oval. This does not score races.

Generate both files with test_lightweight_verifier.gd using --fixture,
--proof-output and --geometry-output. Run this script with the proof and geometry
paths, in that order. The timed loop includes JSON decoding, gates, kinematic
measurements and ground raster reads. Car footprints and airborne motion are
outside this experiment.
"""
import argparse
import base64
import json
import math
import statistics
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "backend"))
from bmt_backend.path_wire import MOTION, MOTION_SCHEMA
from bmt_backend.trajectory_verifier import check, prepare_surface


def measure_trace(payload, track):
    proof = json.loads(payload)
    samples = proof["samples"]
    result = check(track["geometry"], proof, samples[-1][0], "compact")
    cell = track["cell_size"]
    width, height, cells = track["width"], track["height"], track["cells"]
    cx, cy = track["cx"], track["cy"]
    error = longitudinal = lateral = 0.0
    probes = off_road = solid = 0
    for old, new in zip(samples, samples[1:]):
        start, px, py, _, vx, vy, old_layer, old_height = old
        end, x, y, _, ux, uy, layer, jump_height = new
        if old_layer or layer or old_height or jump_height:
            raise ValueError("The flat-track probe requires a grounded trajectory")
        if not all(map(math.isfinite, (vx, vy, ux, uy))):
            raise ValueError("Nonfinite recorded velocity")
        dt = (end - start) / 120
        dx, dy = x - px, y - py
        error = max(error, math.hypot(dx - (ux + vx) * dt / 2, dy - (uy + vy) * dt / 2))
        ax, ay = (ux - vx) / dt, (uy - vy) / dt
        speed = math.hypot(vx, vy)
        if speed > 0.1:
            longitudinal = max(longitudinal, abs((ax * vx + ay * vy) / speed))
            lateral = max(lateral, abs((ay * vx - ax * vy) / speed))
        steps = max(1, math.ceil(math.hypot(dx, dy) / (cell * 0.5)))
        for j in range(1, steps + 1):
            fraction = j / steps
            col = math.floor((px + fraction * dx + cx) / cell)
            row = math.floor((cy - py - fraction * dy) / cell)
            material = cells[row * width + col] if 0 <= col < width and 0 <= row < height else 4
            probes += 1
            off_road += material not in (0, 2, 5)
            solid += material == 4
    return {"lap_ticks": result["lap_ticks"], "samples": len(samples), "probes": probes,
            "off_road_probes": off_road, "solid_probes": solid, "peak_position_error_m": error,
            "peak_longitudinal_mps2": longitudinal, "peak_lateral_mps2": lateral}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("proof", type=Path)
    parser.add_argument("geometry", type=Path)
    parser.add_argument("--ranked", action="store_true", help="Compare the ranked JSON and packed-motion paths")
    args = parser.parse_args()
    payload = args.proof.read_bytes()
    track = json.loads(args.geometry.read_bytes())
    if args.ranked:
        geometry = track["geometry"]
        surface = geometry["motion_surface"]
        surface["_collision"] = prepare_surface(surface)
        proof = json.loads(payload)
        rows = proof["samples"]
        motion = b"".join(MOTION.pack(r[0], r[1], r[2], r[4], r[5], r[6]) for r in rows)
        packed = {"schema": MOTION_SCHEMA, "count": len(rows), "data": base64.b64encode(motion).decode()}
        for sample_format in (proof, packed):
            body = json.dumps(sample_format, separators=(",", ":")).encode()
            times = []
            for iteration in range(105):
                start = time.perf_counter_ns()
                result = check(geometry, json.loads(body), rows[-1][0], "compact", ranked_motion=True)
                if iteration >= 5:
                    times.append((time.perf_counter_ns() - start) / 1_000_000)
            print(json.dumps({"schema": sample_format["schema"], "bytes": len(body),
                              "median_ms": statistics.median(times), "p95_ms": sorted(times)[94],
                              "lap_ticks": result["lap_ticks"]}))
        sys.exit(0)
    times = []
    for iteration in range(105):
        start = time.perf_counter_ns()
        result = measure_trace(payload, track)
        elapsed_ms = (time.perf_counter_ns() - start) / 1_000_000
        if iteration >= 5:
            times.append(elapsed_ms)
    print(json.dumps({**result, "median_ms": statistics.median(times), "p95_ms": sorted(times)[94]}, indent=2))
