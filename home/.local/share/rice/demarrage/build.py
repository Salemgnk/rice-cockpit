#!/usr/bin/env python3
"""Fabrique les images de l'écran de démarrage (Plymouth) et du menu GRUB, style cockpit.

À relancer après avoir changé un texte ou une couleur ci-dessous. Produit aussi deux
aperçus (apercu-demarrage.png, apercu-grub.png) pour voir le résultat sans redémarrer.
"""
import os
import socket

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PLY = os.path.join(HERE, "plymouth", "cockpit")
GRUB = os.path.join(HERE, "grub", "cockpit")
FONTS = "/usr/share/fonts/TTF/"

INK = (13, 11, 18)
CREAM = (255, 248, 239)
ACCENT = (240, 185, 141)
MUTED = (168, 159, 176)
HOST = socket.gethostname().upper()


def font(size, weight="Regular"):
    return ImageFont.truetype(FONTS + f"JetBrainsMono-{weight}.ttf", size)


def text_image(text, size, color, weight="Regular", spacing=0, alpha=255):
    f = font(size, weight)
    widths = [f.getlength(c) + spacing for c in text]
    w = int(sum(widths)) + 2
    asc, desc = f.getmetrics()
    im = Image.new("RGBA", (w, asc + desc + 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    x = 0
    for c, cw in zip(text, widths):
        d.text((x, 0), c, font=f, fill=color + (alpha,))
        x += cw
    return im


def brackets(w, h, arm, color, alpha, thick=2):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = color + (alpha,)
    for x0, y0, dx, dy in ((0, 0, 1, 1), (w - 1, 0, -1, 1), (0, h - 1, 1, -1), (w - 1, h - 1, -1, -1)):
        d.rectangle([min(x0, x0 + dx * arm), min(y0, y0 + dy * (thick - 1)), max(x0, x0 + dx * arm), max(y0, y0 + dy * (thick - 1))], fill=c)
        d.rectangle([min(x0, x0 + dx * (thick - 1)), min(y0, y0 + dy * arm), max(x0, x0 + dx * (thick - 1)), max(y0, y0 + dy * arm)], fill=c)
    return im


def solid(w, h, color, alpha=255):
    return Image.new("RGBA", (w, h), color + (alpha,))


def build_plymouth():
    brackets(820, 400, 36, CREAM, 150).save(os.path.join(PLY, "frame.png"))
    text_image("SÉQUENCE DE DÉMARRAGE", 22, CREAM, "Medium", spacing=5).save(os.path.join(PLY, "title.png"))
    text_image(f"POSTE {HOST}  //  ARCH LINUX", 13, MUTED, spacing=2.5).save(os.path.join(PLY, "sub.png"))
    text_image("JOURNAL", 11, MUTED, "Medium", spacing=3).save(os.path.join(PLY, "label-log.png"))
    text_image("ARRÊT DU SYSTÈME", 22, CREAM, "Medium", spacing=5).save(os.path.join(PLY, "title-off.png"))
    text_image("AUTHENTIFICATION REQUISE", 13, ACCENT, "Medium", spacing=3).save(os.path.join(PLY, "label-auth.png"))
    dot = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    ImageDraw.Draw(dot).ellipse([1, 1, 10, 10], fill=ACCENT + (255,))
    dot.save(os.path.join(PLY, "dot.png"))
    solid(8, 3, ACCENT).save(os.path.join(PLY, "bar.png"))
    solid(8, 3, CREAM, 40).save(os.path.join(PLY, "track.png"))
    solid(9, 20, CREAM).save(os.path.join(PLY, "bullet.png"))


def build_grub():
    W, H = 1920, 1080
    bg = Image.new("RGBA", (W, H), INK + (255,))
    # viseur autour du menu
    fw, fh = 900, 460
    fx, fy = (W - fw) // 2, 330
    bg.alpha_composite(brackets(fw, fh, 36, CREAM, 150), (fx, fy))
    dot = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    ImageDraw.Draw(dot).ellipse([1, 1, 10, 10], fill=ACCENT + (255,))
    title = text_image("SÉLECTION DU SYSTÈME", 22, CREAM, "Medium", spacing=5)
    bg.alpha_composite(dot, (fx + 60, fy + 58))
    bg.alpha_composite(title, (fx + 84, fy + 48))
    bg.alpha_composite(text_image(f"POSTE {HOST}", 13, MUTED, spacing=2.5), (fx + 84, fy + 86))
    bg.alpha_composite(solid(fw - 120, 1, CREAM, 50), (fx + 60, fy + 122))
    bg.alpha_composite(text_image("↑↓  CHOISIR      ENTRÉE  DÉMARRER      E  MODIFIER      C  CONSOLE", 12, MUTED, spacing=1.5, alpha=200), (60, H - 70))
    bg.convert("RGB").save(os.path.join(GRUB, "background.png"))
    # ligne sélectionnée : voile crème + trait d'accent à gauche
    solid(8, 8, CREAM, 30).save(os.path.join(GRUB, "select_c.png"))
    solid(3, 8, ACCENT).save(os.path.join(GRUB, "select_w.png"))
    solid(8, 8, CREAM, 30).save(os.path.join(GRUB, "select_e.png"))
    for part in ("n", "s", "ne", "nw", "se", "sw"):
        solid(3 if "w" in part else 8, 1, CREAM, 0).save(os.path.join(GRUB, f"select_{part}.png"))
    return fx, fy, fw, fh


def previews(geo):
    # --- aperçu du démarrage, à mi-parcours ---
    W, H = 1920, 1080
    im = Image.new("RGBA", (W, H), INK + (255,))
    fr = Image.open(os.path.join(PLY, "frame.png"))
    fx, fy = (W - fr.width) // 2, (H - fr.height) // 2 - 20
    im.alpha_composite(fr, (fx, fy))
    im.alpha_composite(Image.open(os.path.join(PLY, "dot.png")), (fx + 60, fy + 58))
    im.alpha_composite(Image.open(os.path.join(PLY, "title.png")), (fx + 84, fy + 48))
    im.alpha_composite(Image.open(os.path.join(PLY, "sub.png")), (fx + 84, fy + 86))
    im.alpha_composite(Image.open(os.path.join(PLY, "label-log.png")), (fx + 60, fy + 132))
    lines = ["systemd-journald.service", "systemd-udevd.service", "dev-nvme1n1p3.device", "systemd-fsck-root.service", "NetworkManager.service", "bluetooth.service"]
    for i, l in enumerate(lines):
        last = i == len(lines) - 1
        im.alpha_composite(text_image(("[ .. ] " if last else "[ OK ] ") + l, 14, CREAM if last else MUTED), (fx + 60, fy + 158 + i * 24))
    track_w = fr.width - 120
    im.alpha_composite(solid(track_w, 3, CREAM, 40), (fx + 60, fy + 330))
    im.alpha_composite(solid(int(track_w * 0.62), 3, ACCENT), (fx + 60, fy + 330))
    im.alpha_composite(text_image("062 %", 14, CREAM, "Medium"), (fx + 60, fy + 346))
    t = text_image("T+00:04", 14, MUTED)
    im.alpha_composite(t, (fx + 60 + track_w - t.width, fy + 346))
    im.convert("RGB").save(os.path.join(HERE, "apercu-demarrage.png"))
    # --- aperçu du menu GRUB ---
    gx, gy, gw, gh = geo
    g = Image.open(os.path.join(GRUB, "background.png")).convert("RGBA")
    items = ["Arch Linux", "Options avancées pour Arch Linux", "UEFI Firmware Settings"]
    for i, l in enumerate(items):
        y = gy + 150 + i * 44
        if i == 0:
            g.alpha_composite(solid(gw - 120, 36, CREAM, 30), (gx + 60, y))
            g.alpha_composite(solid(3, 36, ACCENT), (gx + 60, y))
        g.alpha_composite(text_image(l, 18, ACCENT if i == 0 else CREAM, "Medium" if i == 0 else "Regular"), (gx + 80, y + 6))
    g.alpha_composite(text_image("DÉMARRAGE AUTOMATIQUE DANS 5 S", 12, MUTED, spacing=2), (gx + 60, gy + gh - 60))
    g.convert("RGB").save(os.path.join(HERE, "apercu-grub.png"))


if __name__ == "__main__":
    build_plymouth()
    geo = build_grub()
    previews(geo)
    print("images fabriquées dans", HERE)
