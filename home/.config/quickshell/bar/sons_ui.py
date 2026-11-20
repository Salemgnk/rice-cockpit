#!/usr/bin/env python3
"""Fabrique les sons d'interface de la barre : de petits bips de tableau de bord.

Usage : sons_ui.py DOSSIER
Écrit un .wav par son dans DOSSIER. Un son déjà présent n'est refait que si sa recette a
changé (la recette fait partie du nom). Bibliothèque standard uniquement.
"""
import hashlib
import math
import os
import struct
import sys
import wave

RATE = 44100

# Chaque son : liste de notes (fréquence de départ, fréquence d'arrivée, durée en s,
# volume) ; fréquence 0 = silence. Un léger harmonique donne un timbre d'avionique.
SOUNDS = {
    # notification : deux notes montantes, brèves
    "notif": [(1175, 1175, 0.055, 0.5), (0, 0, 0.03, 0), (1568, 1568, 0.07, 0.5)],
    # chargeur branché : glissando montant puis petit point
    "secteur-on": [(620, 1240, 0.12, 0.45), (0, 0, 0.03, 0), (1660, 1660, 0.05, 0.4)],
    # chargeur débranché : l'inverse
    "secteur-off": [(1240, 620, 0.12, 0.45), (0, 0, 0.03, 0), (520, 520, 0.06, 0.4)],
    # batterie faible / notification urgente : trois impulsions, façon « master caution »
    "alerte": [(880, 880, 0.09, 0.6), (0, 0, 0.06, 0), (880, 880, 0.09, 0.6), (0, 0, 0.06, 0), (880, 880, 0.14, 0.6)],
    # mode combat engagé : arpège montant
    "combat-on": [(660, 660, 0.06, 0.5), (880, 880, 0.06, 0.5), (1320, 1320, 0.16, 0.55)],
    # mode combat terminé : arpège descendant
    "combat-off": [(1320, 1320, 0.06, 0.5), (880, 880, 0.06, 0.5), (660, 660, 0.16, 0.5)],
    # verrouillage : note grave et sourde
    "verrou": [(330, 220, 0.14, 0.6)],
    # déverrouillage : deux notes claires
    "deverrou": [(880, 880, 0.05, 0.45), (0, 0, 0.025, 0), (1760, 1760, 0.08, 0.45)],
    # morceau verrouillé : deux bips de recherche puis la note de verrouillage
    "acquis": [(1760, 1760, 0.035, 0.35), (0, 0, 0.05, 0), (1760, 1760, 0.035, 0.35), (0, 0, 0.05, 0), (2350, 2350, 0.14, 0.4)],
    # lanceur : simple tic
    "lanceur": [(2200, 2200, 0.016, 0.35)],
}


def render(notes):
    out = []
    for f0, f1, dur, vol in notes:
        n = int(RATE * dur)
        phase = 0.0
        for i in range(n):
            if not f0:
                out.append(0.0)
                continue
            f = f0 + (f1 - f0) * i / max(1, n - 1)
            phase += 2 * math.pi * f / RATE
            env = min(1.0, i / (RATE * 0.004), (n - i) / (RATE * 0.012))
            out.append(vol * env * (0.8 * math.sin(phase) + 0.2 * math.sin(2 * phase)))
    return out


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    for name, notes in SOUNDS.items():
        tag = hashlib.sha1(repr(notes).encode()).hexdigest()[:6]
        path = os.path.join(folder, f"{name}.wav")
        stamp = os.path.join(folder, f".{name}.{tag}")
        if os.path.exists(path) and os.path.exists(stamp):
            continue
        with wave.open(path + ".tmp", "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in render(notes)))
        os.replace(path + ".tmp", path)
        for old in os.listdir(folder):
            if old.startswith(f".{name}."):
                os.remove(os.path.join(folder, old))
        open(stamp, "w").close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
