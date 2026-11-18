#!/bin/sh
# Installe l'écran de connexion « cockpit » pour SDDM. À lancer avec sudo.
# Pour revenir en arrière :  sudo rm /etc/sddm.conf.d/zz-cockpit.conf
set -e
SRC="$(dirname "$(readlink -f "$0")")/sddm-cockpit"
[ "$(id -u)" = 0 ] || { echo "À lancer avec sudo." >&2; exit 1; }
[ -f "$SRC/Main.qml" ] || { echo "Thème introuvable dans $SRC" >&2; exit 1; }
install -d /usr/share/sddm/themes/cockpit /etc/sddm.conf.d
install -m 644 "$SRC/Main.qml" "$SRC/metadata.desktop" "$SRC/theme.conf" "$SRC/background.jpg" /usr/share/sddm/themes/cockpit/
# InputMethod vide : pas de clavier visuel imposé à l'écran de connexion.
printf '[Theme]\nCurrent=cockpit\n\n[General]\nInputMethod=\n' > /etc/sddm.conf.d/zz-cockpit.conf
echo "Écran de connexion cockpit installé. Il apparaîtra au prochain démarrage ou à la prochaine déconnexion."
