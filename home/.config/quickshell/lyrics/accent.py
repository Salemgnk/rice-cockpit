#!/usr/bin/env python3
"""Tire une couleur d'accent de la pochette d'un morceau.

Usage : accent.py URL_OU_CHEMIN_DE_LA_POCHETTE
Écrit « #rrggbb » sur la sortie standard, ou rien si la pochette est en noir et blanc,
introuvable, ou si Pillow n'est pas installé (la couleur de Config.qml s'applique alors).
"""
import colorsys
import io
import sys
import urllib.request


def load(url):
    from PIL import Image

    if url.startswith("file://"):
        url = url[7:]
    if url.startswith("/"):
        return Image.open(url)
    req = urllib.request.Request(url, headers={"User-Agent": "lyrics-box/1.0"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return Image.open(io.BytesIO(r.read()))


def accent(image):
    """Teinte dominante parmi les pixels colorés, ramenée à une clarté et une saturation fixes."""
    weight = [0.0] * 24      # poids de chaque tranche de 15° du cercle des teintes
    sat_sum = [0.0] * 24
    kept = 0
    for r, g, b in image.convert("RGB").resize((32, 32)).getdata():
        r, g, b = r / 255, g / 255, b / 255
        mx, mn = max(r, g, b), min(r, g, b)
        d = mx - mn
        if d <= 0:
            continue
        light = (mx + mn) / 2
        sat = d / (1 - abs(2 * light - 1) + 1e-9)
        # Ni gris, ni presque noir, ni presque blanc.
        if sat < 0.18 or light < 0.12 or light > 0.92:
            continue
        if mx == r:
            hue = ((g - b) / d) % 6
        elif mx == g:
            hue = (b - r) / d + 2
        else:
            hue = (r - g) / d + 4
        kept += 1
        w = sat * (1 - abs(light - 0.5))
        k = int(hue * 60 // 15) % 24
        weight[k] += w
        sat_sum[k] += sat * w
    if kept < 20:
        return ""
    best = max(range(24), key=lambda k: weight[k])
    s = min(0.78, max(0.5, sat_sum[best] / max(weight[best], 1e-9)))
    rgb = colorsys.hls_to_rgb((best * 15 + 7.5) / 360, 0.74, s)
    return "#%02x%02x%02x" % tuple(round(c * 255) for c in rgb)


def main():
    url = sys.argv[1] if len(sys.argv) > 1 else ""
    if not url:
        return
    try:
        print(accent(load(url)))
    except Exception as e:
        print(f"lyrics-box: accent: {e}", file=sys.stderr)


if __name__ == "__main__":
    main()
