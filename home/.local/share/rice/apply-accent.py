#!/usr/bin/env python3
"""Applique une couleur d'accent partout où le système sait la suivre.

Usage : apply-accent.py '#rrggbb'
- Plasma : sélections, boutons, surbrillances.
- Kitty : curseur, sélection, onglet actif, liens, marqueur de l'invite, et un fond
  très légèrement teinté. Toutes les fenêtres Kitty ouvertes se mettent à jour.
- Cava : le dégradé de l'égaliseur.
"""
import os
import re
import signal
import subprocess
import sys

INK = (0x15, 0x12, 0x1b)
# Fond du terminal : il prend la teinte d'ensemble de la pochette, comme la barre du haut
# (qui montre la pochette floutée sous un voile sombre).
COVER_IMAGE = True       # la pochette floutée en image de fond du terminal, comme dans la barre
COVER_BACKGROUND = True  # False = fond Encre à peine teinté par l'accent, comme avant
COVER_STRENGTH = 0.32    # part de la pochette dans le fond (0 = fond Encre, 1 = pochette pure)
COVER_MAX_LIGHT = 0.14   # clarté maximale du fond, pour que le texte reste lisible (0 à 1)
BACKGROUND_TINT = 0.07   # sans pochette : part de l'accent mêlée au fond (0 = fond inchangé)


def mix(a, b, t):
    return "#%02x%02x%02x" % tuple(round(a[i] * (1 - t) + b[i] * t) for i in range(3))


def cover_background():
    """Fond tiré de la pochette en cours, ou None s'il n'y en a pas."""
    if not COVER_BACKGROUND:
        return None
    try:
        text = open(os.path.expanduser("~/.cache/pochette/fond")).read().strip()
    except OSError:
        return None
    if not re.fullmatch(r"#[0-9a-fA-F]{6}", text):
        return None
    cover = tuple(int(text[i:i + 2], 16) for i in (1, 3, 5))
    c = [INK[i] * (1 - COVER_STRENGTH) + cover[i] * COVER_STRENGTH for i in range(3)]
    # Une pochette claire donnerait un fond trop lumineux : on l'assombrit sans changer sa teinte.
    light = (0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]) / 255
    if light > COVER_MAX_LIGHT:
        c = [v * COVER_MAX_LIGHT / light for v in c]
    return tuple(round(v) for v in c)


def cover_image():
    """Lignes de configuration Kitty pour l'image de fond (pochette floutée par accent.py)."""
    path = ""
    if COVER_IMAGE:
        try:
            path = open(os.path.expanduser("~/.cache/pochette/fond-image")).read().strip()
        except OSError:
            pass
    if not path or not os.path.isfile(path):
        return "background_image none\n"
    return (f"background_image {path}\n"
            "background_image_layout cscaled\n"
            "background_image_linear yes\n"
            "background_tint 0.0\n")


def lighten(rgb, t):
    return "#%02x%02x%02x" % tuple(round(v + (255 - v) * t) for v in rgb)


def main():
    color = sys.argv[1] if len(sys.argv) > 1 else ""
    if not re.fullmatch(r"#[0-9a-fA-F]{6}", color):
        print("couleur attendue : #rrggbb", file=sys.stderr)
        return 1
    rgb = tuple(int(color[i:i + 2], 16) for i in (1, 3, 5))

    # Plasma n'est sollicité que si l'accent a vraiment changé.
    last = os.path.expanduser("~/.cache/pochette/accent-plasma")
    try:
        same = open(last).read().strip().lower() == color.lower()
    except OSError:
        same = False
    if not same:
        subprocess.run(["plasma-apply-colorscheme", "--accent-color", color],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            with open(last, "w") as f:
                f.write(color + "\n")
        except OSError:
            pass

    back = cover_background()
    if back is None:
        back = tuple(round(INK[i] * (1 - BACKGROUND_TINT) + rgb[i] * BACKGROUND_TINT) for i in range(3))
    background = "#%02x%02x%02x" % back
    conf = os.path.expanduser("~/.config/kitty/kitty-themes/accent.conf")
    if os.path.isdir(os.path.dirname(conf)):
        with open(conf, "w") as f:
            f.write(f"""# Écrit automatiquement à chaque morceau par apply-accent.py — ne pas modifier à la main.
cursor                {color}
selection_background  {color}
url_color             {color}
active_border_color   {color}
active_tab_background {color}
# Emplacement de palette réservé à l'accent : l'invite du terminal s'en sert.
color222              {color}
background            {background}
tab_bar_background    {background}
# Les éléments discrets suivent le fond, pour rester visibles sur lui.
inactive_tab_background {lighten(back, 0.08)}
inactive_border_color   {lighten(back, 0.14)}
color0                {lighten(back, 0.08)}
color8                {lighten(back, 0.34)}
{cover_image()}""")
        # SIGUSR1 : Kitty relit sa configuration dans toutes ses fenêtres.
        out = subprocess.run(["pgrep", "-x", "kitty"], capture_output=True, text=True).stdout.split()
        for pid in out:
            try:
                os.kill(int(pid), signal.SIGUSR1)
            except OSError:
                pass
    # Cava : dégradé de l'encre à la couleur du morceau, puis au crème.
    cava = os.path.expanduser("~/.config/cava/config")
    if os.path.isfile(cava):
        cream = (0xff, 0xf8, 0xef)
        stops = [mix(INK, rgb, 0.18), mix(INK, rgb, 0.40), mix(INK, rgb, 0.62), mix(INK, rgb, 0.82),
                 color, mix(rgb, cream, 0.35), mix(rgb, cream, 0.68), "#fff8ef"]
        text = open(cava).read()
        for i, c in enumerate(stops, 1):
            text = re.sub(r"^gradient_color_%d\s*=.*$" % i, "gradient_color_%d = '%s'" % (i, c), text, flags=re.M)
        with open(cava, "w") as f:
            f.write(text)
        # SIGUSR2 : Cava relit ses couleurs sans s'arrêter.
        subprocess.run(["pkill", "-USR2", "-x", "cava"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return 0


if __name__ == "__main__":
    sys.exit(main())
