"""Bake an original seamless 512 px cut-straw albedo for the local hay sculpt."""
from math import cos, sin
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw


def bake():
    side = 512
    rng = Random(91572)
    image = Image.new("RGB", (side, side), (190, 179, 145))
    brush = ImageDraw.Draw(image)
    for _ in range(7500):
        x, y = rng.uniform(0, side), rng.uniform(0, side)
        angle = rng.gauss(0, 0.32) + 0.21 * sin(y * 6.283 / side)
        length, width = rng.uniform(4, 63), rng.uniform(0.6, 2.8)
        dx, dy = length * cos(angle), length * sin(angle)
        bend = rng.uniform(-3.5, 3.5)
        value = rng.randint(154, 253)
        tone = (value, max(0, value - 4), max(0, value - rng.randint(9, 32)))
        for ox in (-side, 0, side):
            for oy in (-side, 0, side):
                a, b = x + ox, y + oy
                brush.polygon([(a, b), (a+dx*0.56, b+dy*0.56+bend-width),
                               (a+dx, b+dy), (a+dx*0.50, b+dy*0.50+bend)], fill=tone)
    path = Path(__file__).resolve().parents[2] / "game/assets/textures/pressed_straw.png"
    image.save(path, optimize=True)


if __name__ == "__main__":
    bake()
