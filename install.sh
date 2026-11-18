#!/bin/sh
# Installe le rice sur cette machine (dépôt -> système), puis applique les réglages.
# Les fichiers existants sont d'abord copiés dans ~/.local/share/rice-backup-<date>/.
set -e
cd "$(dirname "$(readlink -f "$0")")"
BACKUP="$HOME/.local/share/rice-backup-$(date +%F-%H%M)"
grep -vE '^\s*(#|$)' fichiers.txt | while read -r p; do
    [ -e "home/$p" ] || continue
    if [ -e "$HOME/$p" ]; then
        mkdir -p "$BACKUP/$(dirname "$p")"
        cp -a "$HOME/$p" "$BACKUP/$p"
    fi
    mkdir -p "$HOME/$(dirname "$p")"
    if [ -d "home/$p" ]; then
        mkdir -p "$HOME/$p"
        cp -a "home/$p/." "$HOME/$p/"
    else
        cp -a "home/$p" "$HOME/$p"
    fi
done
echo "Fichiers installés. Sauvegarde de l'existant : $BACKUP"
./reglages.sh
