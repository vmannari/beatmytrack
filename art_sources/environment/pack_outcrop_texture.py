"""Pack Poly Haven Rock Face 03 (CC0) diffuse, AO and GL normal at 1K.

Run with the three JPGs as arguments in that order. Requires NumPy and Pillow.
https://polyhaven.com/a/rock_face_03 — Dario Barresi and Rico Cilliers.
"""
from pathlib import Path
import sys
import numpy as np
from PIL import Image

def rgb(path):
    with Image.open(path) as source:
        return np.asarray(source.convert("RGB"),dtype=np.float32)/255

def main(diffuse, ao, normal):
    color = rgb(diffuse)
    luminance = color @ [0.2126,0.7152,0.0722]
    # Preserve fine fissures and iron inclusions with the biome setting the
    # base hue. Median normalization keeps palettes stable across renderers.
    tone = luminance / np.median(luminance) * (0.60+0.40*rgb(ao)[:,:,0])
    detail = rgb(normal)
    packed = np.dstack((np.clip(tone*0.5,0,1),detail[:,:,:2]))
    dest = Path(__file__).resolve().parents[2] / "game/assets/textures/outcrop_minerals.png"
    Image.fromarray(np.rint(packed*255).astype(np.uint8)).save(dest,optimize=True)

if __name__ == "__main__":
    main(*sys.argv[1:])
