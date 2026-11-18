#!/bin/sh
# Installe l'écran de démarrage « cockpit » : menu GRUB et animation Plymouth.
#
#   sudo installer-demarrage.sh            installe
#   sudo installer-demarrage.sh --remove   remet le démarrage d'avant
#   sudo installer-demarrage.sh --sans-secours   retire l'entrée de secours du menu,
#                                                une fois qu'un démarrage a réussi
#
# Sécurités :
#   - les fichiers modifiés et l'image de démarrage actuelle sont sauvegardés avant tout ;
#   - une entrée « secours » est ajoutée au menu GRUB : elle démarre avec l'ancienne image,
#     sans l'animation, si la nouvelle posait problème ;
#   - si la fabrication de la nouvelle image échoue, tout est remis en place tout seul.
set -e
[ "$(id -u)" = 0 ] || { echo "À lancer avec sudo." >&2; exit 1; }

SRC="$(dirname "$(readlink -f "$0")")/demarrage"
BK=/var/backups/rice-demarrage
OLD_IMG=/boot/initramfs-linux-avant-cockpit.img
RESCUE=/etc/grub.d/41_rice_secours

restore() {
    echo "Remise en place du démarrage d'avant…"
    [ -f "$BK/mkinitcpio.conf" ] && cp -a "$BK/mkinitcpio.conf" /etc/mkinitcpio.conf
    [ -f "$BK/grub" ] && cp -a "$BK/grub" /etc/default/grub
    if [ -f "$BK/plymouthd.conf" ]; then cp -a "$BK/plymouthd.conf" /etc/plymouth/plymouthd.conf; else rm -f /etc/plymouth/plymouthd.conf; fi
    [ -f "$OLD_IMG" ] && cp -a "$OLD_IMG" /boot/initramfs-linux.img
    rm -f "$RESCUE"
    grub-mkconfig -o /boot/grub/grub.cfg >/dev/null 2>&1 || true
}

if [ "$1" = "--sans-secours" ]; then
    rm -f "$RESCUE" "$OLD_IMG"
    grub-mkconfig -o /boot/grub/grub.cfg
    echo "Entrée de secours retirée."
    exit 0
fi

if [ "$1" = "--remove" ]; then
    [ -d "$BK" ] || { echo "Aucune sauvegarde dans $BK : rien à remettre." >&2; exit 1; }
    restore
    mkinitcpio -P
    rm -f "$OLD_IMG"
    echo "Démarrage d'avant rétabli."
    exit 0
fi

for f in plymouth/cockpit/cockpit.script plymouth/cockpit/cockpit.plymouth grub/cockpit/theme.txt grub/cockpit/background.png; do
    [ -f "$SRC/$f" ] || { echo "Fichier manquant : $SRC/$f" >&2; exit 1; }
done

# --- 1. Sauvegardes (une seule fois : on garde toujours l'état d'origine) ---
if [ ! -d "$BK" ]; then
    mkdir -p "$BK"
    cp -a /etc/mkinitcpio.conf "$BK/mkinitcpio.conf"
    cp -a /etc/default/grub "$BK/grub"
    cp -a /boot/grub/grub.cfg "$BK/grub.cfg"
    [ -f /etc/plymouth/plymouthd.conf ] && cp -a /etc/plymouth/plymouthd.conf "$BK/plymouthd.conf"
    cp -a /boot/initramfs-linux.img "$OLD_IMG"
    echo "Sauvegardes : $BK et $OLD_IMG"
fi

# À partir d'ici, toute erreur remet l'ancien démarrage en place.
trap 'echo "Erreur pendant l installation." >&2; restore; exit 1' EXIT
trap 'exit 1' INT TERM

# --- 2. Thèmes ---
install -d /usr/share/plymouth/themes/cockpit /usr/share/grub/themes/cockpit
install -m 644 "$SRC"/plymouth/cockpit/* /usr/share/plymouth/themes/cockpit/
install -m 644 "$SRC"/grub/cockpit/* /usr/share/grub/themes/cockpit/

# --- 3. Image de démarrage : ajout de Plymouth, juste après le pilote graphique ---
if ! grep -qE '^HOOKS=.*\bplymouth\b' /etc/mkinitcpio.conf; then
    if grep -qE '^HOOKS=.*\bkms\b' /etc/mkinitcpio.conf; then
        sed -i -E '/^HOOKS=/s/\bkms\b/kms plymouth/' /etc/mkinitcpio.conf
    else
        sed -i -E '/^HOOKS=/s/\bsystemd\b/systemd plymouth/' /etc/mkinitcpio.conf
    fi
fi
grep -qE '^HOOKS=.*\bplymouth\b' /etc/mkinitcpio.conf

# --- 4. GRUB : option « splash » et thème ---
if ! grep -qE '^GRUB_CMDLINE_LINUX_DEFAULT=.*\bsplash\b' /etc/default/grub; then
    sed -i -E '/^GRUB_CMDLINE_LINUX_DEFAULT=/s/"$/ splash"/' /etc/default/grub
fi
if grep -qE '^#?GRUB_THEME=' /etc/default/grub; then
    sed -i -E 's|^#?GRUB_THEME=.*|GRUB_THEME="/usr/share/grub/themes/cockpit/theme.txt"|' /etc/default/grub
else
    echo 'GRUB_THEME="/usr/share/grub/themes/cockpit/theme.txt"' >> /etc/default/grub
fi

# --- 5. Entrée de secours : ancien démarrage, sans animation ---
UUID=$(findmnt -no UUID /)
[ -n "$UUID" ]
cat > "$RESCUE" <<SECOURS
#!/bin/sh
exec tail -n +3 \$0
menuentry 'Arch Linux - secours (ancien demarrage, sans animation)' {
    search --no-floppy --fs-uuid --set=root $UUID
    linux /boot/vmlinuz-linux root=UUID=$UUID rw loglevel=3
    initrd /boot/initramfs-linux-avant-cockpit.img
}
SECOURS
chmod +x "$RESCUE"

# --- 6. Fabrication ---
plymouth-set-default-theme cockpit
mkinitcpio -P
[ -s /boot/initramfs-linux.img ]
lsinitcpio /boot/initramfs-linux.img | grep -q 'plymouth/themes/cockpit/cockpit.script'
grub-mkconfig -o /boot/grub/grub.cfg
grep -q 'secours' /boot/grub/grub.cfg

trap - EXIT
cat <<'FIN'

Écran de démarrage cockpit installé. Il apparaîtra au prochain redémarrage.

Si le démarrage reste bloqué ou affiche un écran noir :
  - redémarre, et dans le menu choisis « Arch Linux - secours » ;
  - puis lance :  sudo ~/.local/share/rice/installer-demarrage.sh --remove

Quand un démarrage a bien fonctionné, tu peux retirer l'entrée de secours :
  sudo ~/.local/share/rice/installer-demarrage.sh --sans-secours
(à faire avant la prochaine mise à jour du noyau : l'entrée de secours ne lui survivrait pas)
FIN
