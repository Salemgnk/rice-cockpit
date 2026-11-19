#!/usr/bin/env python3
"""Applique une couleur d'accent partout où le système sait la suivre.

Usage : apply-accent.py '#rrggbb'
- Plasma : sélections, boutons, surbrillances.
- Kitty : curseur, sélection, onglet actif, liens, marqueur de l'invite, et un fond
  très légèrement teinté. Toutes les fenêtres Kitty ouvertes se mettent à jour.
- Cava : le dégradé de l'égaliseur.
- Vesktop (Discord) : pochette floutée en fond et accent, par sa feuille de style personnelle.
"""
import base64
import os
import re
import signal
import subprocess
import sys

INK = (0x15, 0x12, 0x1b)
# Fond du terminal : il prend la teinte d'ensemble de la pochette, comme la barre du haut
# (qui montre la pochette floutée sous un voile sombre).
WINDOW_OUTLINE = True    # le contour de la fenêtre active prend l'accent (effet « coins arrondis » de KWin)
VESKTOP = True           # habiller Vesktop (Discord) avec la pochette et l'accent
VESKTOP_PANELS = 0.62    # opacité des panneaux de Discord sur la pochette (1 = pochette invisible)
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


def shade(rgb, t):
    """t > 0 éclaircit, t < 0 assombrit."""
    if t >= 0:
        return "#%02x%02x%02x" % tuple(round(v + (255 - v) * t) for v in rgb)
    return "#%02x%02x%02x" % tuple(round(v * (1 + t)) for v in rgb)


def vesktop(rgb):
    """Écrit la feuille de style personnelle de Vesktop, qu'il recharge à chaud.

    Elle s'appuie sur le thème « midnight » de refact0r (licence MIT), tenu à jour avec
    Discord, dont on ne règle que les variables : couleurs Encre, accent du morceau,
    pochette floutée en image de fond. Les autres thèmes doivent être désactivés dans
    Vesktop (Paramètres > Thèmes), sinon ils repeignent les panneaux par-dessus.
    """
    path = os.path.expanduser("~/.config/vesktop/settings/quickCss.css")
    if not VESKTOP or not os.path.isdir(os.path.dirname(path)):
        return
    try:
        with open(os.path.expanduser("~/.cache/pochette/fond-petit.jpg"), "rb") as f:
            image = "data:image/jpeg;base64," + base64.b64encode(f.read()).decode()
    except OSError:
        image = ""
    a = VESKTOP_PANELS if image else 1.0
    css = f"""/* Écrit automatiquement à chaque morceau par apply-accent.py — ne pas modifier à la main.
   Réglages : VESKTOP et VESKTOP_PANELS en tête de ~/.local/share/rice/apply-accent.py */
@import url('https://refact0r.github.io/midnight-discord/build/midnight.css');

body {{
    --font: '';
    --code-font: 'JetBrains Mono';
    font-weight: 400;
    --gap: 8px;
    --divider-thickness: 3px;
    --border-thickness: 1px;
    --animations: on;
    --list-item-transition: 0.2s ease;
    --dms-icon-svg-transition: 0.4s ease;
    --border-hover-transition: 0.2s ease;
    --top-bar-height: var(--gap);
    --top-bar-button-position: titlebar;
    --top-bar-title-position: off;
    --subtle-top-bar-title: off;
    --custom-window-controls: off;
    --custom-dms-icon: off;
    --custom-dms-background: off;
    --background-image: {"on" if image else "off"};
    --background-image-url: url('{image}');
    --transparency-tweaks: on;
    --remove-bg-layer: off;
    --panel-blur: off;
    --blur-amount: 12px;
    --bg-floating: rgba(27, 23, 34, 0.96);
    --custom-chatbar: separated;
    --chatbar-height: 56px;
    --small-user-panel: on;
}}

:root {{
    --colors: on;
    --text-0: #15121b;
    --text-1: #fff8ef;
    --text-2: #f1e8e4;
    --text-3: #d9d0dd;
    --text-4: #a89fb0;
    --text-5: #746b7e;
    --bg-1: rgba(58, 49, 71, {a});
    --bg-2: rgba(42, 35, 52, {a});
    --bg-3: rgba(27, 23, 34, {a});
    --bg-4: rgba(21, 18, 27, {a});
    --hover: rgba(255, 248, 239, 0.06);
    --active: rgba(255, 248, 239, 0.11);
    --active-2: rgba(255, 248, 239, 0.16);
    --message-hover: rgba(0, 0, 0, 0.12);
    --accent-1: {shade(rgb, 0.12)};
    --accent-2: {shade(rgb, 0)};
    --accent-3: {shade(rgb, -0.10)};
    --accent-4: {shade(rgb, -0.18)};
    --accent-5: {shade(rgb, -0.26)};
    --accent-new: var(--accent-2);
    --mention: linear-gradient(to right, color-mix(in hsl, var(--accent-2), transparent 88%) 40%, transparent);
    --mention-hover: linear-gradient(to right, color-mix(in hsl, var(--accent-2), transparent 94%) 40%, transparent);
    --reply: linear-gradient(to right, color-mix(in hsl, var(--text-3), transparent 90%) 40%, transparent);
    --reply-hover: linear-gradient(to right, color-mix(in hsl, var(--text-3), transparent 95%) 40%, transparent);
    --online: #9fd8a8;
    --dnd: #ff8fa3;
    --idle: #f5c97b;
    --streaming: #c9a4e0;
    --offline: var(--text-4);
    --border-light: var(--hover);
    --border: var(--active);
    --border-hover: var(--active);
    --button-border: rgba(255, 255, 255, 0.1);
}}
"""
    # Écrit sur place (pas de renommage) : Vesktop surveille ce fichier précis.
    with open(path, "w", encoding="utf-8") as f:
        f.write(css)


def window_outline(rgb):
    """Contour de la fenêtre active : sans barre de titre, c'est lui qui la désigne."""
    if not WINDOW_OUTLINE:
        return
    try:
        subprocess.run(["kwriteconfig6", "--file", "kwinrc", "--group", "Round-Corners",
                        "--key", "OutlineColor", "%d,%d,%d" % rgb], timeout=5)
        subprocess.run(["qdbus6", "org.kde.KWin", "/Effects", "reconfigureEffect", "kwin4_effect_shapecorners"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
    except (OSError, subprocess.SubprocessError):
        pass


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
    vesktop(rgb)
    window_outline(rgb)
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
