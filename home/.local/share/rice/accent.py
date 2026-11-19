#!/usr/bin/env python3
"""Tire une couleur d'accent de la pochette d'un morceau.

Usage : accent.py URL_DE_LA_POCHETTE
Écrit « #rrggbb » sur la sortie standard et dans ~/.cache/pochette/accent,
ou rien si la pochette est en noir et blanc (l'accent par défaut s'applique alors).
Écrit aussi la couleur moyenne de la pochette dans ~/.cache/pochette/fond.
"""
import colorsys
import hashlib
import os
import sys
import urllib.request

import numpy as np
from PIL import Image

CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "pochette")


def fetch(url):
    if url.startswith("file://"):
        return url[7:]
    if url.startswith("/"):
        return url
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, hashlib.sha1(url.encode()).hexdigest() + ".img")
    if not os.path.exists(path):
        req = urllib.request.Request(url, headers={"User-Agent": "pochette/1.0"})
        with urllib.request.urlopen(req, timeout=10) as r, open(path, "wb") as f:
            f.write(r.read())
    return path


def accent(path):
    a = np.asarray(Image.open(path).convert("RGB").resize((32, 32))).reshape(-1, 3) / 255.0
    mx, mn = a.max(1), a.min(1)
    light = (mx + mn) / 2
    d = mx - mn
    sat = np.where(d > 0, d / (1 - np.abs(2 * light - 1) + 1e-9), 0)
    r, g, b = a[:, 0], a[:, 1], a[:, 2]
    hue = np.zeros(len(a))
    m = d > 0
    hr = m & (mx == r)
    hg = m & (mx == g) & ~hr
    hb = m & ~hr & ~hg
    hue[hr] = ((g - b)[hr] / d[hr]) % 6
    hue[hg] = (b - r)[hg] / d[hg] + 2
    hue[hb] = (r - g)[hb] / d[hb] + 4
    hue *= 60
    keep = (sat >= 0.18) & (light >= 0.12) & (light <= 0.92)
    if keep.sum() < 20:
        return None  # pochette en noir et blanc
    w = sat * (1 - np.abs(light - 0.5)) * keep
    bins = (hue // 15).astype(int) % 24
    weight = np.bincount(bins, weights=w, minlength=24)
    best = int(weight.argmax())
    s = float(np.clip((sat * w)[bins == best].sum() / max(weight[best], 1e-9), 0.5, 0.78))
    rgb = colorsys.hls_to_rgb((best * 15 + 7.5) / 360, 0.74, s)
    return "#%02x%02x%02x" % tuple(round(c * 255) for c in rgb)


def tone(path):
    """Teinte d'ensemble de la pochette : sa couleur moyenne, celle qu'on voit une fois floutée."""
    a = np.asarray(Image.open(path).convert("RGB").resize((32, 32))).reshape(-1, 3)
    return "#%02x%02x%02x" % tuple(int(round(c)) for c in a.mean(0))


def main():
    url = sys.argv[1] if len(sys.argv) > 1 else ""
    color = ""
    fond = ""
    if url:
        try:
            path = fetch(url)
            color = accent(path) or ""
            fond = tone(path)
        except Exception as e:
            print(f"accent: {e}", file=sys.stderr)
    os.makedirs(CACHE, exist_ok=True)
    # Lu par apply-accent.py pour teinter le fond du terminal comme la barre.
    with open(os.path.join(CACHE, "fond"), "w") as f:
        f.write(fond + "\n")
    with open(os.path.join(CACHE, "accent"), "w") as f:
        f.write(color + "\n")
    print(color)


if __name__ == "__main__":
    main()
