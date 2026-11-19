#!/usr/bin/env python3
"""Récupère les paroles synchronisées (format LRC) d'un morceau sur LRCLIB.

Usage : fetch_lyrics.py TITRE ARTISTE [ALBUM] [DURÉE_EN_SECONDES]
Écrit le LRC sur la sortie standard. S'il n'existe que des paroles non synchronisées,
écrit la ligne « #plain » suivie du texte brut. N'écrit rien si rien n'a été trouvé.
Les résultats sont gardés dans ~/.cache/lyrics-box/.
"""
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://lrclib.net/api"
CACHE = os.path.join(
    os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "lyrics-box"
)
MISS_TTL = 24 * 3600  # on retente au bout d'un jour quand rien n'a été trouvé
KEEP = 180 * 24 * 3600  # des paroles pas relues depuis six mois sont effacées
TIMEOUT = 10
PLAIN = "#plain\n"  # en-tête des paroles sans horodatage


def http_json(path, params):
    url = f"{API}/{path}?{urllib.parse.urlencode(params)}"
    req = urllib.request.Request(url, headers={"User-Agent": "lyrics-box/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise


def clean_title(title):
    """Retire les suffixes du genre « - Remastered 2011 » ou « (feat. X) »."""
    t = re.sub(r"\s+-\s+.*$", "", title)
    t = re.sub(r"\s*[\(\[][^\)\]]*(feat|with|remaster|version|edit|live|mono|stereo)[^\)\]]*[\)\]]", "", t, flags=re.I)
    return t.strip() or title


def best_match(results, duration, field="syncedLyrics"):
    found = [r for r in results or [] if (r.get(field) or "").strip()]
    if not found:
        return None
    if duration > 0:
        found.sort(key=lambda r: abs((r.get("duration") or 0) - duration))
        if abs((found[0].get("duration") or 0) - duration) > 8:
            return None
    return found[0]


def lookup(title, artist, album, duration):
    plain = ""
    if duration > 0:
        params = {"track_name": title, "artist_name": artist, "duration": round(duration)}
        if album:
            params["album_name"] = album
        hit = http_json("get", params)
        if hit and hit.get("syncedLyrics"):
            return hit["syncedLyrics"]
        if hit:
            plain = (hit.get("plainLyrics") or "").strip()
    for t in dict.fromkeys([title, clean_title(title)]):
        results = http_json("search", {"track_name": t, "artist_name": artist})
        hit = best_match(results, duration)
        if hit:
            return hit["syncedLyrics"]
        if not plain:
            hit = best_match(results, duration, "plainLyrics")
            if hit:
                plain = hit["plainLyrics"].strip()
    # Faute de mieux : les paroles sans horodatage.
    return PLAIN + plain + "\n" if plain else ""


def prune():
    """Ménage du cache, au plus une fois par jour."""
    stamp = os.path.join(CACHE, ".menage")
    now = time.time()
    try:
        if now - os.path.getmtime(stamp) < 24 * 3600:
            return
    except OSError:
        pass
    for name in os.listdir(CACHE):
        if not name.endswith(".lrc"):
            continue
        path = os.path.join(CACHE, name)
        try:
            age = now - os.path.getmtime(path)
            # Recherche restée vide et périmée, ou paroles plus écoutées depuis longtemps.
            if age > KEEP or (os.path.getsize(path) == 0 and age > MISS_TTL):
                os.remove(path)
        except OSError:
            pass
    # Copies déposées pour l'écran de verrouillage : même durée de vie.
    lock = os.path.join(CACHE, "verrou")
    if os.path.isdir(lock):
        for name in os.listdir(lock):
            path = os.path.join(lock, name)
            try:
                if now - os.path.getmtime(path) > KEEP:
                    os.remove(path)
            except OSError:
                pass
    with open(stamp, "w"):
        pass


def main():
    args = sys.argv[1:] + [""] * 4
    title, artist, album = args[0].strip(), args[1].strip(), args[2].strip()
    try:
        duration = float(args[3] or 0)
    except ValueError:
        duration = 0.0
    if not title:
        return 0

    # La durée fait partie de la clé : la version studio et la version live d'un même
    # titre n'ont pas les mêmes paroles calées.
    key = hashlib.sha1(f"{title}\n{artist}\n{round(duration)}".lower().encode()).hexdigest()
    path = os.path.join(CACHE, key + ".lrc")
    if os.path.exists(path):
        size = os.path.getsize(path)
        if size > 0 or time.time() - os.path.getmtime(path) < MISS_TTL:
            if size > 0:
                os.utime(path)  # date de dernière écoute, pour le ménage
            with open(path, encoding="utf-8") as f:
                sys.stdout.write(f.read())
            return 0

    try:
        lrc = lookup(title, artist, album, duration)
    except Exception as e:  # réseau coupé, etc. : on ne met rien en cache
        print(f"lyrics-box: {e}", file=sys.stderr)
        return 1

    os.makedirs(CACHE, exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(lrc)
    sys.stdout.write(lrc)
    sys.stdout.flush()
    prune()
    return 0


if __name__ == "__main__":
    sys.exit(main())
