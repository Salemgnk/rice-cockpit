#!/usr/bin/env python3
"""Dit si le micro ou la caméra est en cours d'utilisation.

Sortie : une ligne JSON {"mic": bool, "cam": bool}.
- Micro : un flux d'entrée audio en cours (PipeWire, état « running »).
- Caméra : un processus a ouvert un périphérique /dev/video*.
Bibliothèque standard uniquement ; aucun accès réseau.
"""
import glob
import json
import os
import subprocess
import sys


def mic():
    try:
        data = json.loads(subprocess.run(["pw-dump"], capture_output=True, text=True, timeout=5).stdout)
    except Exception:
        return False
    for obj in data:
        info = obj.get("info") if isinstance(obj.get("info"), dict) else {}
        props = info.get("props") or {}
        if props.get("media.class") == "Stream/Input/Audio" and info.get("state") == "running":
            return True
    return False


def cam():
    # Un périphérique vidéo ouvert par un processus : lien /proc/<pid>/fd/* -> /dev/video*
    for fd in glob.glob("/proc/[0-9]*/fd/*"):
        try:
            if os.readlink(fd).startswith("/dev/video"):
                return True
        except OSError:
            continue
    return False


def main():
    print(json.dumps({"mic": mic(), "cam": cam()}), flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
