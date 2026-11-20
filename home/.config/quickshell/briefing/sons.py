#!/usr/bin/env python3
"""Fabrique les petits sons du briefing (bip radio, tic de ligne), une seule fois.

Usage : sons.py DOSSIER — écrit bip.wav, tic.wav et fin.wav s'ils n'existent pas.
Bibliothèque standard uniquement.
"""
import math
import os
import struct
import sys
import wave

RATE = 44100


def tone(parts, volume):
    """parts : liste de (fréquence en Hz, durée en s) ; fréquence 0 = silence."""
    samples = []
    for freq, dur in parts:
        n = int(RATE * dur)
        for i in range(n):
            # Attaque et chute de 4 ms pour éviter les clics.
            env = min(1.0, i / (RATE * 0.004), (n - i) / (RATE * 0.004))
            samples.append(volume * env * math.sin(2 * math.pi * freq * i / RATE) if freq else 0.0)
    return samples


def write(path, samples):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    sounds = {
        "bip.wav": tone([(1320, 0.07), (0, 0.06), (1760, 0.09)], 0.22),   # ouverture radio
        "tic.wav": tone([(2400, 0.018)], 0.10),                           # une ligne s'affiche
        "fin.wav": tone([(1760, 0.07), (0, 0.05), (1320, 0.11)], 0.20),   # fin du briefing
    }
    for name, samples in sounds.items():
        path = os.path.join(out, name)
        if not os.path.exists(path):
            write(path, samples)
    return 0


if __name__ == "__main__":
    sys.exit(main())
