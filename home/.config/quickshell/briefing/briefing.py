#!/usr/bin/env python3
"""Relevés du briefing de mission, une ligne JSON par relevé dès qu'il est prêt.

Les relevés rapides (batterie, disque, durée de fonctionnement) partent tout de suite ;
la météo et les mises à jour, qui passent par le réseau, arrivent ensuite.
Sortie : {"key": "...", "value": "...", "level": "ok|warn|alert", "say": "..."}
« say » est la même information en phrase, pour l'annonce vocale (vide = rien à dire).
« clip » est la phrase enregistrée correspondante (voix/<jeu>/phrases/<clip>.wav), vide = aucune.
"""
import json
import os
import shutil
import subprocess
import sys
import threading
import urllib.request

lock = threading.Lock()


def emit(key, value, level="ok", say="", clip=""):
    with lock:
        print(json.dumps({"key": key, "value": value, "level": level, "say": say, "clip": clip}, ensure_ascii=False), flush=True)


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
        spoken = {"EN CHARGE": "en charge", "PLEINE": "pleine", "SUR SECTEUR": "sur secteur"}.get(state, "sur batterie")
        clip = ("bat_charge" if status == "Charging" else "bat_pleine" if status == "Full"
                else "bat_critique" if level == "alert" else "bat_faible" if level == "warn" else "bat_ok")
        emit("bat", f"{cap} % · {state}", level, f"Batterie à {cap} pour cent, {spoken}.", clip)
        return
    emit("bat", "SECTEUR")


def disk():
    u = shutil.disk_usage(os.path.expanduser("~"))
    pct = round(u.used * 100 / u.total)
    level = "alert" if pct >= 95 else "warn" if pct >= 85 else "ok"
    # Le disque n'est annoncé à voix haute que s'il commence à être plein.
    emit("disk", f"{pct} % OCCUPÉ · {u.free // 2**30} GO LIBRES", level,
         f"Attention, disque rempli à {pct} pour cent." if level != "ok" else "",
         "disque_plein" if level != "ok" else "")


def weather():
    # wttr.in situe la machine d'après son adresse IP ; aucune autre donnée n'est envoyée.
    try:
        req = urllib.request.Request("https://wttr.in/?format=%t|%C&lang=fr", headers={"User-Agent": "curl/8"})
        with urllib.request.urlopen(req, timeout=8) as r:
            temp, sky = r.read().decode().strip().split("|", 1)
        deg = temp.replace("+", "").replace("°C", "").strip()
        low = sky.lower()
        try:
            t = int(deg)
        except ValueError:
            t = 20
        clip = ("meteo_pluie" if any(w in low for w in ("pluie", "averse", "orage", "bruine", "neige"))
                else "meteo_chaud" if t >= 30 else "meteo_froid" if t <= 8
                else "meteo_clair" if any(w in low for w in ("ensoleillé", "dégagé", "clair")) else "")
        emit("meteo", f"{deg} °C · {sky.upper()}", "ok", f"Météo : {deg} degrés, {low}.", clip)
    except Exception:
        emit("meteo", "INDISPONIBLE", "warn")


def updates():
    try:
        out = subprocess.run(["checkupdates"], capture_output=True, text=True, timeout=25)
    except (OSError, subprocess.TimeoutExpired):
        emit("maj", "INDISPONIBLE", "warn")
        return
    if out.returncode == 2:
        emit("maj", "SYSTÈME À JOUR", "ok", "Système à jour.", "maj_ok")
    elif out.returncode == 0:
        n = len([l for l in out.stdout.splitlines() if l.strip()])
        emit("maj", f"{n} PAQUET{'S' if n > 1 else ''} EN ATTENTE", "warn" if n >= 50 else "ok",
             f"{n} mise{'s' if n > 1 else ''} à jour en attente.", "maj_beaucoup" if n >= 50 else "maj_quelques")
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
