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
BACKGROUND_TINT = 0.07   # part de l'accent mêlée au fond du terminal (0 = fond inchangé)


def mix(a, b, t):
    return "#%02x%02x%02x" % tuple(round(a[i] * (1 - t) + b[i] * t) for i in range(3))


def main():
    color = sys.argv[1] if len(sys.argv) > 1 else ""
    if not re.fullmatch(r"#[0-9a-fA-F]{6}", color):
        print("couleur attendue : #rrggbb", file=sys.stderr)
        return 1
    rgb = tuple(int(color[i:i + 2], 16) for i in (1, 3, 5))

    subprocess.run(["plasma-apply-colorscheme", "--accent-color", color],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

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
background            {mix(INK, rgb, BACKGROUND_TINT)}
tab_bar_background    {mix(INK, rgb, BACKGROUND_TINT)}
""")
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
