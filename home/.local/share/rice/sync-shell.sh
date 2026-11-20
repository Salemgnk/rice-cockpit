#!/bin/sh
# Superpose l'écran de verrouillage « Pochette » au paquet d'interface de Plasma.
#
# Tout le paquet est repris par liens vers les fichiers du système (il suit donc
# les mises à jour de Plasma) ; seul lockscreen/LockScreen.qml est remplacé.
# Relancé à chaque ouverture de session pour rester à jour.
#
# Pour tout retirer :  sync-shell.sh --remove
SYS=/usr/share/plasma/shells/org.kde.plasma.desktop
DST="$HOME/.local/share/plasma/shells/org.kde.plasma.desktop"
OURS="$HOME/.local/share/rice/lockscreen"

if [ "$1" = "--remove" ]; then
    [ -d "$DST" ] && find "$DST" -depth -delete
    echo "Écran de verrouillage Pochette retiré."
    exit 0
fi

[ -d "$SYS/contents/lockscreen" ] || { echo "Paquet Plasma introuvable, rien n'est fait." >&2; exit 1; }
[ -f "$OURS/LockScreen.qml" ] && [ -f "$OURS/PochetteUi.qml" ] || { echo "Fichiers Pochette manquants, rien n'est fait." >&2; exit 1; }

mkdir -p "$DST/contents/lockscreen"
ln -sfn "$SYS/metadata.json" "$DST/metadata.json"
for f in "$SYS"/contents/*; do
    n=$(basename "$f")
    [ "$n" = lockscreen ] || ln -sfn "$f" "$DST/contents/$n"
done
for f in "$SYS"/contents/lockscreen/*; do
    n=$(basename "$f")
    [ "$n" = LockScreen.qml ] || ln -sfn "$f" "$DST/contents/lockscreen/$n"
done
# Vraies copies : Plasma refuse un fichier principal qui est un lien sortant du paquet.
for n in LockScreen.qml PochetteUi.qml; do
    rm -f "$DST/contents/lockscreen/$n"
    cp "$OURS/$n" "$DST/contents/lockscreen/$n"
done
# Facultatif : les paroles du morceau. Sans ce fichier, l'écran fonctionne pareil.
for n in Paroles.qml Intrusion.qml; do
    rm -f "$DST/contents/lockscreen/$n"
    [ -f "$OURS/$n" ] && cp "$OURS/$n" "$DST/contents/lockscreen/$n"
done
# Liens devenus orphelins après une mise à jour de Plasma
find "$DST" -xtype l -delete
