#!/usr/bin/env python3
"""Dépose les paroles du morceau en cours là où l'écran de verrouillage peut les lire.

Usage : lock_export.py CLÉ DÉCALAGE LIGNES_JSON

L'écran de verrouillage de KDE n'a pas accès au réseau et ne lit pas de fichier de
données ; il sait en revanche charger un fichier QML. On lui écrit donc les paroles sous
cette forme, dans ~/.cache/lyrics-box/verrou/CLÉ-DATE.qml (CLÉ = md5 de « titre\\nartiste »).

Chaque dépôt porte un nouveau nom : le moteur QML ne relit jamais un fichier qu'il a déjà
vu, même modifié, même absent la première fois.
"""
import json
import os
import re
import sys
import tempfile
import time

DEST = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "lyrics-box", "verrou")


def main():
    key, offset, raw = sys.argv[1], float(sys.argv[2]), sys.argv[3]
    if not re.fullmatch(r"[0-9a-f]{32}", key):
        return 1
    lines = [{"t": float(x["t"]), "text": str(x["text"])} for x in json.loads(raw)]
    # JSON est du JavaScript valable, à deux séparateurs de ligne près.
    body = json.dumps(lines, ensure_ascii=False).replace("\u2028", "\\u2028").replace("\u2029", "\\u2029")
    qml = "import QtQml\n\nQtObject {\n    readonly property real offset: %.3f\n    readonly property var lines: %s\n}\n" % (offset, body)
    os.makedirs(DEST, exist_ok=True)
    # Écriture puis renommage : l'écran de verrouillage ne lit jamais un fichier à moitié écrit.
    fd, tmp = tempfile.mkstemp(dir=DEST, suffix=".tmp")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(qml)
    name = "%s-%013d.qml" % (key, int(time.time() * 1000))
    os.replace(tmp, os.path.join(DEST, name))
    # Les dépôts précédents de ce morceau ne servent plus.
    for old in os.listdir(DEST):
        if old.startswith(key) and old.endswith(".qml") and old != name:
            try:
                os.remove(os.path.join(DEST, old))
            except OSError:
                pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
