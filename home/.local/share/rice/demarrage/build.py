#!/usr/bin/env python3
"""Fabrique les images de l'écran de démarrage (Plymouth) et du menu GRUB, style cockpit militaire.

À relancer après avoir changé un texte, une couleur ou la photo ci-dessous, puis réinstaller
avec  sudo ~/.local/share/rice/installer-demarrage.sh
Produit aussi deux aperçus (apercu-demarrage.png, apercu-grub.png).
"""
import os
import socket

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
PLY = os.path.join(HERE, "plymouth", "cockpit")
GRUB = os.path.join(HERE, "grub", "cockpit")
FONTS = "/usr/share/fonts/TTF/"

# Photo de fond (déjà repeinte aux tons Encre). Mettre None pour un fond uni.
PHOTO = os.path.expanduser("~/Pictures/wallpaper-encre/143099.jpg")
PHOTO_LIGHT = 0.34          # 0 = noir, 1 = photo telle quelle

INK = (13, 11, 18)
CREAM = (255, 248, 239)
ACCENT = (240, 185, 141)
MUTED = (168, 159, 176)
HOST = socket.gethostname().upper()
BANNER = "ACCÈS RESTREINT  //  PERSONNEL AUTORISÉ UNIQUEMENT"
W, H = 1920, 1080


def font(size, weight="Regular"):
    return ImageFont.truetype(FONTS + f"JetBrainsMono-{weight}.ttf", size)


def text_image(text, size, color, weight="Regular", spacing=0, alpha=255):
    f = font(size, weight)
    widths = [f.getlength(c) + spacing for c in text]
    asc, desc = f.getmetrics()
    im = Image.new("RGBA", (int(sum(widths)) + 2, asc + desc + 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    x = 0
    for c, cw in zip(text, widths):
        d.text((x, 0), c, font=f, fill=color + (alpha,))
        x += cw
    return im


def solid(w, h, color, alpha=255):
    return Image.new("RGBA", (w, h), color + (alpha,))


def brackets(w, h, arm, color, alpha, thick=2):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = color + (alpha,)
    for x0, y0, dx, dy in ((0, 0, 1, 1), (w - 1, 0, -1, 1), (0, h - 1, 1, -1), (w - 1, h - 1, -1, -1)):
        d.rectangle([min(x0, x0 + dx * arm), min(y0, y0 + dy * (thick - 1)), max(x0, x0 + dx * arm), max(y0, y0 + dy * (thick - 1))], fill=c)
        d.rectangle([min(x0, x0 + dx * (thick - 1)), min(y0, y0 + dy * arm), max(x0, x0 + dx * (thick - 1)), max(y0, y0 + dy * arm)], fill=c)
    return im


def hazard(w, h, color, alpha):
    """Bandes obliques de signalisation."""
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    step = h
    for x in range(-h, w + h, step * 2):
        d.polygon([(x, h), (x + h, 0), (x + h + step, 0), (x + step, h)], fill=color + (alpha,))
    return im


def backdrop(frame):
    """Fond commun aux deux écrans : photo assombrie, mire, bandeaux, graduations."""
    fx, fy, fw, fh = frame
    if PHOTO and os.path.exists(PHOTO):
        from PIL import ImageOps
        photo = ImageOps.fit(Image.open(PHOTO).convert("RGB"), (W, H), Image.LANCZOS)
        photo = photo.filter(ImageFilter.GaussianBlur(1.2))
        a = np.asarray(photo).astype(np.float32) * PHOTO_LIGHT
        yy, xx = np.mgrid[0:H, 0:W]
        d = np.sqrt(((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2) / np.sqrt(2)
        a *= (1 - 0.55 * np.clip(d, 0, 1) ** 1.8)[..., None]
        a = a * 0.86 + np.array(INK, dtype=np.float32) * 0.5
        bg = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).convert("RGBA")
    else:
        bg = Image.new("RGBA", (W, H), INK + (255,))

    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = W // 2, fy + fh // 2

    # Mire de visée derrière le viseur : deux cercles, une croix interrompue, des repères.
    for r, alpha in ((fh // 2 + 150, 34), (fh // 2 + 230, 20)):
        d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=CREAM + (alpha,), width=1)
    gap = fw // 2 + 40
    d.line([(60, cy), (cx - gap, cy)], fill=CREAM + (30,), width=1)
    d.line([(cx + gap, cy), (W - 60, cy)], fill=CREAM + (30,), width=1)
    d.line([(cx, 110), (cx, fy - 40)], fill=CREAM + (30,), width=1)
    d.line([(cx, fy + fh + 40), (cx, H - 110)], fill=CREAM + (30,), width=1)
    for i in range(1, 9):
        for sx in (-1, 1):
            x = cx + sx * (gap + i * 46)
            if 70 < x < W - 70:
                d.line([(x, cy - (7 if i % 4 == 0 else 4)), (x, cy + (7 if i % 4 == 0 else 4))], fill=CREAM + (70,), width=1)

    # Graduations le long du bord haut et du bord bas du viseur.
    for i in range(0, fw + 1, 20):
        long = i % 100 == 0
        d.line([(fx + i, fy - (10 if long else 5)), (fx + i, fy - 1)], fill=CREAM + (90 if long else 45,), width=1)
        d.line([(fx + i, fy + fh + 1), (fx + i, fy + fh + (10 if long else 5))], fill=CREAM + (90 if long else 45,), width=1)

    bg.alpha_composite(layer)

    # Bandeaux de classification, en haut et en bas, bordés de bandes de signalisation.
    for y in (34, H - 34 - 26):
        bg.alpha_composite(solid(W, 26, INK, 200), (0, y))
        bg.alpha_composite(solid(W, 1, ACCENT, 200), (0, y))
        bg.alpha_composite(solid(W, 1, ACCENT, 200), (0, y + 25))
        bg.alpha_composite(hazard(210, 14, ACCENT, 210), (40, y + 6))
        bg.alpha_composite(hazard(210, 14, ACCENT, 210), (W - 250, y + 6))
        t = text_image(BANNER, 12, ACCENT, "Medium", spacing=3)
        bg.alpha_composite(t, ((W - t.width) // 2, y + 5))

    # Références dans les marges, comme sur une planche technique.
    bg.alpha_composite(text_image(f"UNITÉ {HOST}", 11, MUTED, "Medium", spacing=2.5), (60, 84))
    bg.alpha_composite(text_image("POSTE DE COMMANDEMENT", 11, MUTED, spacing=2.5, alpha=170), (60, 104))
    t = text_image("RÉF  SYS-777-A", 11, MUTED, "Medium", spacing=2.5)
    bg.alpha_composite(t, (W - 60 - t.width, 84))
    t = text_image("NIVEAU  OPÉRATIONNEL", 11, MUTED, spacing=2.5, alpha=170)
    bg.alpha_composite(t, (W - 60 - t.width, 104))
    return bg


def dot_image():
    dot = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    ImageDraw.Draw(dot).ellipse([1, 1, 10, 10], fill=ACCENT + (255,))
    return dot


PLY_FRAME = ((W - 820) // 2, (H - 400) // 2 - 20, 820, 400)
GRUB_FRAME = ((W - 900) // 2, 330, 900, 460)


def build_plymouth():
    fx, fy, fw, fh = PLY_FRAME
    bg = backdrop(PLY_FRAME)
    # voile derrière le texte, pour qu'il reste lisible sur la photo
    bg.alpha_composite(solid(fw - 24, fh - 24, INK, 150), (fx + 12, fy + 12))
    bg.convert("RGB").save(os.path.join(PLY, "background.png"))
    brackets(fw, fh, 44, CREAM, 215, thick=3).save(os.path.join(PLY, "frame.png"))
    text_image("SÉQUENCE DE DÉMARRAGE", 22, CREAM, "Bold", spacing=5).save(os.path.join(PLY, "title.png"))
    text_image("ARRÊT DU SYSTÈME", 22, CREAM, "Bold", spacing=5).save(os.path.join(PLY, "title-off.png"))
    text_image(f"UNITÉ {HOST}  //  ARCH LINUX  //  MISE EN ŒUVRE", 13, MUTED, spacing=2.5).save(os.path.join(PLY, "sub.png"))
    text_image("JOURNAL DES SYSTÈMES", 11, ACCENT, "Medium", spacing=3).save(os.path.join(PLY, "label-log.png"))
    text_image("AUTHENTIFICATION REQUISE", 13, ACCENT, "Medium", spacing=3).save(os.path.join(PLY, "label-auth.png"))
    dot_image().save(os.path.join(PLY, "dot.png"))
    solid(8, 4, ACCENT).save(os.path.join(PLY, "bar.png"))
    solid(8, 4, CREAM, 45).save(os.path.join(PLY, "track.png"))
    solid(9, 20, CREAM).save(os.path.join(PLY, "bullet.png"))


def build_grub():
    fx, fy, fw, fh = GRUB_FRAME
    bg = backdrop(GRUB_FRAME)
    bg.alpha_composite(solid(fw - 24, fh - 24, INK, 165), (fx + 12, fy + 12))
    bg.alpha_composite(brackets(fw, fh, 44, CREAM, 215, thick=3), (fx, fy))
    bg.alpha_composite(dot_image(), (fx + 60, fy + 58))
    bg.alpha_composite(text_image("SÉLECTION DU SYSTÈME", 22, CREAM, "Bold", spacing=5), (fx + 84, fy + 48))
    bg.alpha_composite(text_image(f"UNITÉ {HOST}  //  CHOIX DE LA CIBLE", 13, MUTED, spacing=2.5), (fx + 84, fy + 86))
    bg.alpha_composite(solid(fw - 120, 1, CREAM, 60), (fx + 60, fy + 122))
    t = text_image("↑↓  CHOISIR      ENTRÉE  ENGAGER      E  MODIFIER      C  CONSOLE", 12, MUTED, spacing=1.5, alpha=220)
    bg.alpha_composite(t, ((W - t.width) // 2, fy + fh + 30))
    bg.convert("RGB").save(os.path.join(GRUB, "background.png"))
    solid(8, 8, CREAM, 34).save(os.path.join(GRUB, "select_c.png"))
    solid(4, 8, ACCENT).save(os.path.join(GRUB, "select_w.png"))
    solid(8, 8, CREAM, 34).save(os.path.join(GRUB, "select_e.png"))
    for part in ("n", "s", "ne", "nw", "se", "sw"):
        solid(4 if "w" in part else 8, 1, CREAM, 0).save(os.path.join(GRUB, f"select_{part}.png"))
    # Cadre du terminal de GRUB (les lignes « Loading Linux… » au lancement) : au lieu du
    # carré noir par défaut, un voile encre discret, avec un trait d'accent à gauche.
    solid(8, 8, INK, 150).save(os.path.join(GRUB, "terminal_box_c.png"))
    solid(4, 8, ACCENT).save(os.path.join(GRUB, "terminal_box_w.png"))
    solid(8, 8, INK, 150).save(os.path.join(GRUB, "terminal_box_e.png"))
    solid(8, 6, INK, 150).save(os.path.join(GRUB, "terminal_box_n.png"))
    solid(8, 6, INK, 150).save(os.path.join(GRUB, "terminal_box_s.png"))
    for part in ("ne", "se"):
        solid(8, 6, INK, 150).save(os.path.join(GRUB, f"terminal_box_{part}.png"))
    for part in ("nw", "sw"):
        solid(4, 6, ACCENT).save(os.path.join(GRUB, f"terminal_box_{part}.png"))


def previews():
    fx, fy, fw, fh = PLY_FRAME
    im = Image.open(os.path.join(PLY, "background.png")).convert("RGBA")
    im.alpha_composite(Image.open(os.path.join(PLY, "frame.png")), (fx, fy))
    im.alpha_composite(Image.open(os.path.join(PLY, "dot.png")), (fx + 60, fy + 58))
    im.alpha_composite(Image.open(os.path.join(PLY, "title.png")), (fx + 84, fy + 48))
    im.alpha_composite(Image.open(os.path.join(PLY, "sub.png")), (fx + 84, fy + 86))
    im.alpha_composite(Image.open(os.path.join(PLY, "label-log.png")), (fx + 60, fy + 132))
    lines = ["systemd-journald.service", "systemd-udevd.service", "dev-nvme1n1p3.device", "systemd-fsck-root.service", "NetworkManager.service", "bluetooth.service"]
    for i, l in enumerate(lines):
        last = i == len(lines) - 1
        im.alpha_composite(text_image(("[ >> ] " if last else "[ OK ] ") + l, 14, CREAM if last else MUTED), (fx + 60, fy + 158 + i * 24))
    track_w = fw - 120
    im.alpha_composite(solid(track_w, 4, CREAM, 45), (fx + 60, fy + 330))
    im.alpha_composite(solid(int(track_w * 0.62), 4, ACCENT), (fx + 60, fy + 330))
    im.alpha_composite(text_image("062 %", 14, CREAM, "Medium"), (fx + 60, fy + 346))
    t = text_image("T+00:04", 14, MUTED)
    im.alpha_composite(t, (fx + 60 + track_w - t.width, fy + 346))
    im.convert("RGB").save(os.path.join(HERE, "apercu-demarrage.png"))

    gx, gy, gw, gh = GRUB_FRAME
    g = Image.open(os.path.join(GRUB, "background.png")).convert("RGBA")
    items = ["Arch Linux", "Options avancées pour Arch Linux", "Windows Boot Manager", "UEFI Firmware Settings", "Arch Linux - secours"]
    for i, l in enumerate(items):
        y = gy + 150 + i * 44
        if i == 0:
            g.alpha_composite(solid(gw - 120, 36, CREAM, 34), (gx + 60, y))
            g.alpha_composite(solid(4, 36, ACCENT), (gx + 60, y))
        g.alpha_composite(text_image(l, 18, ACCENT if i == 0 else CREAM, "Medium" if i == 0 else "Regular"), (gx + 80, y + 6))
    g.alpha_composite(text_image("ENGAGEMENT AUTOMATIQUE DANS 5 S", 12, MUTED, spacing=2), (gx + 60, gy + gh - 50))
    g.convert("RGB").save(os.path.join(HERE, "apercu-grub.png"))


if __name__ == "__main__":
    build_plymouth()
    build_grub()
    previews()
    print("images fabriquées dans", HERE)
