#!/usr/bin/env python3
"""Fait dire un texte par ElevenLabs (ta voix clonée), avec le filtre radio du briefing.

Usage : speak.py "texte"
Écrit sur la sortie standard le chemin du fichier .wav prêt à jouer, ou rien en cas d'échec
(pas de clé, pas de réseau...) : le briefing reste alors silencieux après le salut.

La clé d'API est lue dans ~/.config/pochette-secrets/elevenlabs.key, hors du dépôt.
Un texte déjà dit est rejoué depuis le cache, sans dépenser de crédits.
"""
import hashlib
import json
import os
import subprocess
import sys
import urllib.request

VOICE = "kZZBsZ67ogaWsVdsMVup"        # « Salem », la voix clonée
MODEL = "eleven_flash_v2_5"           # rapide et deux fois moins cher en crédits que v4
KEY_FILE = os.path.expanduser("~/.config/pochette-secrets/elevenlabs.key")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "pochette", "briefing")
KEEP = 12                             # fichiers gardés en cache
RADIO = "highpass=f=320,lowpass=f=3300,acompressor=threshold=-20dB:ratio=4:attack=5:release=80,volume=1.5,alimiter=limit=0.9"


def main():
    text = " ".join(sys.argv[1:]).strip()
    if not text:
        return 1
    os.makedirs(CACHE, exist_ok=True)
    out = os.path.join(CACHE, hashlib.sha1(f"{VOICE} {MODEL} {text}".encode()).hexdigest()[:16] + ".wav")
    if not os.path.exists(out):
        try:
            key = open(KEY_FILE).read().strip()
        except OSError:
            print("speak: pas de clé ElevenLabs", file=sys.stderr)
            return 1
        req = urllib.request.Request(
            f"https://api.elevenlabs.io/v1/text-to-speech/{VOICE}?output_format=mp3_44100_128",
            data=json.dumps({"text": text, "model_id": MODEL, "language_code": "fr"}).encode(),
            headers={"xi-api-key": key, "Content-Type": "application/json", "Accept": "audio/mpeg"},
        )
        try:
            with urllib.request.urlopen(req, timeout=15) as r:
                mp3 = r.read()
        except Exception as e:
            print(f"speak: {e}", file=sys.stderr)
            return 1
        tmp = out + ".mp3"
        with open(tmp, "wb") as f:
            f.write(mp3)
        done = subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", tmp, "-af", RADIO, "-ar", "44100", "-ac", "1", out + ".tmp.wav"])
        os.remove(tmp)
        if done.returncode != 0:
            return 1
        os.replace(out + ".tmp.wav", out)
    else:
        os.utime(out)
    # Ménage : seuls les derniers fichiers restent.
    files = sorted((os.path.join(CACHE, f) for f in os.listdir(CACHE) if f.endswith(".wav")), key=os.path.getmtime, reverse=True)
    for old in files[KEEP:]:
        try:
            os.remove(old)
        except OSError:
            pass
    print(out, flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
