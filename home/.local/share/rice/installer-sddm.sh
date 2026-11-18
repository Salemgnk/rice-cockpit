#!/bin/sh
# Installe l'écran de connexion « cockpit » pour SDDM. À lancer avec sudo.
# Pour revenir en arrière :  sudo rm /etc/sddm.conf.d/zz-cockpit.conf
#   et, pour retrouver le clavier visuel :  sudo cp /etc/sddm.conf.avant-cockpit /etc/sddm.conf
set -e
SRC="$(dirname "$(readlink -f "$0")")/sddm-cockpit"
[ "$(id -u)" = 0 ] || { echo "À lancer avec sudo." >&2; exit 1; }
[ -f "$SRC/Main.qml" ] || { echo "Thème introuvable dans $SRC" >&2; exit 1; }
install -d /usr/share/sddm/themes/cockpit /etc/sddm.conf.d
install -m 644 "$SRC/Main.qml" "$SRC/metadata.desktop" "$SRC/theme.conf" "$SRC/background.jpg" /usr/share/sddm/themes/cockpit/
# InputMethod vide : pas de clavier visuel imposé à l'écran de connexion.
printf '[Theme]\nCurrent=cockpit\n\n[General]\nInputMethod=\n' > /etc/sddm.conf.d/zz-cockpit.conf
# /etc/sddm.conf passe APRÈS les fichiers de sddm.conf.d : s'il impose un clavier visuel,
# le réglage ci-dessus ne suffit pas. On le vide là aussi, en gardant une copie de l'original.
if [ -f /etc/sddm.conf ] && grep -qE '^InputMethod=.+' /etc/sddm.conf; then
    [ -f /etc/sddm.conf.avant-cockpit ] || cp -a /etc/sddm.conf /etc/sddm.conf.avant-cockpit
    sed -i -E 's/^InputMethod=.*/InputMethod=/' /etc/sddm.conf
    echo "Clavier visuel désactivé dans /etc/sddm.conf (original : /etc/sddm.conf.avant-cockpit)."
fi
echo "Écran de connexion cockpit installé. Il apparaîtra au prochain démarrage ou à la prochaine déconnexion."
