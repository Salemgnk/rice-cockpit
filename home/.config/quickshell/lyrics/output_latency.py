#!/usr/bin/env python3
"""Écrit la latence (en secondes) de la sortie audio par défaut, telle que PipeWire la connaît.

Un casque Bluetooth joue le son avec un retard d'environ 0,2 s : sans compensation,
les paroles paraissent en avance. Écrit 0 si la latence est inconnue.
"""
import json
import re
import subprocess
import sys


def main():
    try:
        dump = json.loads(subprocess.run(["pw-dump"], capture_output=True, text=True, timeout=5).stdout)
    except Exception:
        print(0)
        return
    # Si aucun lecteur n'envoie de son à cet ordinateur (musique jouée sur un autre
    # appareil via Spotify Connect, par exemple), il n'y a aucun retard local à compenser.
    playing_here = False
    for o in dump:
        info = o.get("info") if isinstance(o.get("info"), dict) else {}
        p = info.get("props", {}) or {}
        if p.get("media.class") == "Stream/Output/Audio" and info.get("state") == "running":
            playing_here = True
    if not playing_here:
        print(0)
        return
    default = ""
    for o in dump:
        for m in o.get("metadata", []) or []:
            if m.get("key") == "default.audio.sink":
                v = m.get("value")
                default = v.get("name", "") if isinstance(v, dict) else ""
    node = None
    for o in dump:
        p = o.get("info", {}).get("props", {}) if isinstance(o.get("info"), dict) else {}
        if p.get("media.class") == "Audio/Sink" and (p.get("node.name") == default or (not default and node is None)):
            node = o["id"]
    if node is None:
        print(0)
        return
    try:
        out = subprocess.run(["pw-cli", "enum-params", str(node), "Latency"], capture_output=True, text=True, timeout=5).stdout
    except Exception:
        print(0)
        return
    best = 0
    for blk in out.split("Object: size")[1:]:
        m = re.search(r"Latency:maxNs \(\d+\), flags \d+\s+Long (\d+)", blk)
        if m:
            best = max(best, int(m.group(1)))
    # Au-delà d'une seconde, la valeur n'est pas crédible : on l'ignore.
    print(round(best / 1e9, 3) if best < 1_000_000_000 else 0)


if __name__ == "__main__":
    main()
