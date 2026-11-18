#!/bin/sh
# Recopie dans le dépôt l'état actuel des fichiers du rice (système -> dépôt).
# À lancer après une modification, avant de commiter.
set -e
cd "$(dirname "$(readlink -f "$0")")"
grep -vE '^\s*(#|$)' fichiers.txt | while read -r p; do
    src="$HOME/$p"
    [ -e "$src" ] || { echo "absent, ignoré : $p" >&2; continue; }
    rm -rf "home/$p"
    mkdir -p "home/$(dirname "$p")"
    cp -a "$src" "home/$p"
done
# Fichiers générés ou propres à la machine, jamais versionnés
find home -name '__pycache__' -type d -prune -exec rm -rf {} +
echo "Dépôt mis à jour depuis le système."
