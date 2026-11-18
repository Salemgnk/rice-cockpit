#!/usr/bin/env python3
"""Historique du presse-papiers de KDE (Klipper) pour le lanceur.

clip.py list       -> JSON : [{"i": rang, "text": aperçu sur une ligne}, ...]
clip.py set RANG   -> remet l'entrée de ce rang dans le presse-papiers
"""
import json
import sys

import dbus


def main():
    k = dbus.Interface(dbus.SessionBus().get_object("org.kde.klipper", "/klipper"), "org.kde.klipper.klipper")
    if len(sys.argv) > 2 and sys.argv[1] == "set":
        text = str(k.getClipboardHistoryItem(dbus.Int32(int(sys.argv[2]))))
        if text:
            k.setClipboardContents(text)
        return
    out = []
    for i in range(40):
        text = str(k.getClipboardHistoryItem(dbus.Int32(i)))
        if not text:
            break
        flat = " ⏎ ".join(line.strip() for line in text.strip().splitlines() if line.strip())
        if flat:
            out.append({"i": i, "text": flat[:160]})
    print(json.dumps(out))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print("[]")
        print(f"clip: {e}", file=sys.stderr)
