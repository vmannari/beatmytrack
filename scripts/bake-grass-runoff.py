"""Generate the original Grass biome runoff albedo. Requires development NumPy."""

from pathlib import Path
import struct
import zlib

import numpy as np


SIZE = 512
SEED = 27181
BASE_RGB = np.array([143, 126, 100])
COLOR_VARIATION = 1.0
STONE_COUNT = 1100
OUTPUT = Path(__file__).resolve().parents[1] / "game/assets/textures/grass_runoff_v1.png"


def periodic_noise(rng, x, y, period):
    grid = rng.random((period, period))
    px, py = x * period, y * period
    ix, iy = np.floor(px).astype(int), np.floor(py).astype(int)
    fx, fy = px - ix, py - iy
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    x0, x1 = ix % period, (ix + 1) % period
    y0, y1 = iy % period, (iy + 1) % period
    top = grid[y0, x0] * (1 - fx) + grid[y0, x1] * fx
    bottom = grid[y1, x0] * (1 - fx) + grid[y1, x1] * fx
    return top * (1 - fy) + bottom * fy - 0.5


def bake():
    rng = np.random.default_rng(SEED)
    row, column = np.mgrid[:SIZE, :SIZE]
    x, y = (column + 0.5) / SIZE, (row + 0.5) / SIZE
    broad = periodic_noise(rng, x, y, 6)
    warp = periodic_noise(rng, x, y, 7)
    patches = periodic_noise(rng, x + broad * 0.045, y + warp * 0.045, 27)
    grain = periodic_noise(rng, x, y, 228)

    # Dusty patches change warmth slightly as well as value.
    color = BASE_RGB + COLOR_VARIATION * (
        broad[..., None] * [16, 14, 10]
        + patches[..., None] * [17, 16, 15]
        + grain[..., None] * [14, 13, 12]
    )
    offsets = np.arange(-2, 3)
    dx, dy = np.meshgrid(offsets, offsets)
    for center_x, center_y in rng.integers(SIZE, size=(STONE_COUNT, 2)):
        angle = rng.uniform(0.0, np.pi)
        radius = rng.uniform(0.65, 1.48)
        u = dx * np.cos(angle) + dy * np.sin(angle)
        v = -dx * np.sin(angle) + dy * np.cos(angle)
        distance = np.hypot(u, v * 1.32)
        alpha = np.clip(radius + 0.4 - distance, 0.0, 1.0)
        tint = rng.uniform(-28.0, 20.0)
        color[(center_y + dy) % SIZE, (center_x + dx) % SIZE] += (
            alpha[..., None] * (tint + 2.0 * (dx - dy))[..., None] * [0.97, 1.0, 1.08]
        )

    return np.rint(np.clip(color, 0, 255)).astype(np.uint8)


def png_chunk(kind, data):
    return struct.pack("!I", len(data)) + kind + data + struct.pack("!I", zlib.crc32(kind + data))


if __name__ == "__main__":
    pixels = bake()
    raw = b"".join(b"\0" + row.tobytes() for row in pixels)
    header = struct.pack("!2I5B", SIZE, SIZE, 8, 2, 0, 0, 0)
    OUTPUT.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + png_chunk(b"IHDR", header)
        + png_chunk(b"IDAT", zlib.compress(raw, 9))
        + png_chunk(b"IEND", b"")
    )
    print(f"{OUTPUT.name}: {OUTPUT.stat().st_size:,} bytes")
