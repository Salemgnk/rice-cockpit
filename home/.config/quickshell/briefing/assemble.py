#!/usr/bin/env python3
"""Assemble des phrases enregistrées (voix/<jeu>/phrases/<nom>.wav) en un seul fichier.

Usage : assemble.py JEU NOM [NOM...]
Écrit le chemin du fichier obtenu sur la sortie standard. Ne dépense aucun crédit :
les phrases ont été enregistrées une fois pour toutes. Les noms inconnus sont ignorés.
"""
import hashlib
import os
import sys
import wave

GAP = 0.28  # secondes de silence entre deux phrases
HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "pochette", "briefing")


def main():
    if len(sys.argv) < 3:
        return 1
    voice, names = sys.argv[1], sys.argv[2:]
    files = [os.path.join(HERE, "voix", voice, "phrases", n + ".wav") for n in names]
    files = [f for f in files if os.path.isfile(f)]
    if not files:
        return 1
    os.makedirs(CACHE, exist_ok=True)
    out = os.path.join(CACHE, "rapport-" + hashlib.sha1(" ".join(files).encode()).hexdigest()[:12] + ".wav")
    if not os.path.exists(out):
        params, frames = None, []
        for f in files:
            with wave.open(f) as w:
                if params is None:
                    params = w.getparams()
                    silence = b"\0" * int(params.framerate * GAP) * params.sampwidth * params.nchannels
                elif (w.getframerate(), w.getsampwidth(), w.getnchannels()) != (params.framerate, params.sampwidth, params.nchannels):
                    continue
                if frames:
                    frames.append(silence)
                frames.append(w.readframes(w.getnframes()))
        with wave.open(out + ".tmp", "wb") as w:
            w.setparams(params)
            w.writeframes(b"".join(frames))
        os.replace(out + ".tmp", out)
    print(out, flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
