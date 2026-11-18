#!/usr/bin/env python3
"""Passe des images au ton « Encre » (ombres encre, lumières crème, touche abricot).

Usage : encre-wallpaper.py DOSSIER_SOURCE DOSSIER_SORTIE [LARGEUR HAUTEUR]
Les originaux ne sont pas modifiés.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageOps

STOPS = [  # (luminance 0-1, couleur)
    (0.00, (13, 11, 18)),
    (0.22, (33, 27, 43)),
    (0.50, (104, 88, 112)),
    (0.74, (226, 176, 140)),
    (1.00, (255, 248, 239)),
]
TINT = 0.78      # 0 = image d'origine, 1 = entièrement recolorée
VIGNETTE = 0.38  # assombrissement des bords
GRAIN = 5.0      # grain léger


def lut():
    xs = np.linspace(0, 1, 256)
    pos = [s[0] for s in STOPS]
    return np.stack([np.interp(xs, pos, [s[1][c] for s in STOPS]) for c in range(3)], axis=1)


def grade(path, out, size):
    im = ImageOps.exif_transpose(Image.open(path)).convert("RGB")
    im = ImageOps.fit(im, size, Image.LANCZOS, centering=(0.5, 0.45))
    a = np.asarray(im).astype(np.float32)
    lum = (0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2]) / 255
    lum = np.clip((lum - 0.03) / 0.94, 0, 1) ** 1.12
    toned = lut()[(lum * 255).astype(np.uint8)]
    res = a * (1 - TINT) + toned * TINT
    h, w = lum.shape
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.sqrt(((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2) / np.sqrt(2)
    res *= (1 - VIGNETTE * np.clip(d, 0, 1) ** 2.2)[..., None]
    res += np.random.default_rng(7).normal(0, GRAIN, (h, w, 1))
    Image.fromarray(np.clip(res, 0, 255).astype(np.uint8)).save(out, quality=93)


def main():
    src, dst = sys.argv[1], sys.argv[2]
    size = (int(sys.argv[3]), int(sys.argv[4])) if len(sys.argv) > 4 else (1920, 1080)
    os.makedirs(dst, exist_ok=True)
    done = 0
    for name in sorted(os.listdir(src)):
        if not name.lower().endswith((".jpg", ".jpeg", ".png", ".webp")):
            continue
        out = os.path.join(dst, os.path.splitext(name)[0] + ".jpg")
        try:
            grade(os.path.join(src, name), out, size)
            done += 1
        except Exception as e:
            print(f"ignoré {name}: {e}", file=sys.stderr)
    print(f"{done} images dans {dst}")


if __name__ == "__main__":
    main()
