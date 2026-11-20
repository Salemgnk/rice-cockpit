#!/usr/bin/env python3
"""Relevés du briefing de mission, une ligne JSON par relevé dès qu'il est prêt.

Les relevés rapides (batterie, disque, durée de fonctionnement) partent tout de suite ;
la météo et les mises à jour, qui passent par le réseau, arrivent ensuite.
Sortie : {"key": "...", "value": "...", "level": "ok|warn|alert"}
"""
import json
import os
import shutil
import subprocess
import sys
import threading
import urllib.request

lock = threading.Lock()


def emit(key, value, level="ok"):
    with lock:
        print(json.dumps({"key": key, "value": value, "level": level}, ensure_ascii=False), flush=True)


def battery():
    for name in sorted(os.listdir("/sys/class/power_supply")):
        base = os.path.join("/sys/class/power_supply", name)
        try:
            if open(os.path.join(base, "type")).read().strip() != "Battery":
                continue
            cap = int(open(os.path.join(base, "capacity")).read().strip())
            status = open(os.path.join(base, "status")).read().strip()
        except (OSError, ValueError):
            continue
        state = {"Charging": "EN CHARGE", "Full": "PLEINE", "Not charging": "SUR SECTEUR"}.get(status, "SUR BATTERIE")
        level = "alert" if cap <= 15 and status == "Discharging" else "warn" if cap <= 30 and status == "Discharging" else "ok"
        emit("bat", f"{cap} % · {state}", level)
        return
    emit("bat", "SECTEUR")


def disk():
    u = shutil.disk_usage(os.path.expanduser("~"))
    pct = round(u.used * 100 / u.total)
    emit("disk", f"{pct} % OCCUPÉ · {u.free // 2**30} GO LIBRES", "alert" if pct >= 95 else "warn" if pct >= 85 else "ok")


def weather():
    # wttr.in situe la machine d'après son adresse IP ; aucune autre donnée n'est envoyée.
    try:
        req = urllib.request.Request("https://wttr.in/?format=%t|%C&lang=fr", headers={"User-Agent": "curl/8"})
        with urllib.request.urlopen(req, timeout=8) as r:
            temp, sky = r.read().decode().strip().split("|", 1)
        emit("meteo", f"{temp.replace('+', '').replace('°C', ' °C')} · {sky.upper()}")
    except Exception:
        emit("meteo", "INDISPONIBLE", "warn")


def updates():
    try:
        out = subprocess.run(["checkupdates"], capture_output=True, text=True, timeout=25)
    except (OSError, subprocess.TimeoutExpired):
        emit("maj", "INDISPONIBLE", "warn")
        return
    if out.returncode == 2:
        emit("maj", "SYSTÈME À JOUR")
    elif out.returncode == 0:
        n = len([l for l in out.stdout.splitlines() if l.strip()])
        emit("maj", f"{n} PAQUET{'S' if n > 1 else ''} EN ATTENTE", "warn" if n >= 50 else "ok")
    else:
        emit("maj", "INDISPONIBLE", "warn")


def main():
    battery()
    disk()
    threads = [threading.Thread(target=f) for f in (weather, updates)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    emit("fin", "")
    return 0


if __name__ == "__main__":
    sys.exit(main())
