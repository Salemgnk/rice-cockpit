#!/bin/sh
# Applique les réglages du rice qui ne sont pas de simples fichiers.
# Sans risque à relancer : chaque commande pose une valeur, rien n'est supprimé.
set -e

# --- Couleurs, style, icônes, curseur ---
plasma-apply-colorscheme Encre || true
plasma-apply-desktoptheme default || true
plasma-apply-cursortheme catppuccin-mocha-peach-cursors || true
kwriteconfig6 --file kdeglobals --group KDE --key widgetStyle Breeze
/usr/lib/plasma-changeicons Papirus-Dark || true
qdbus6 org.kde.GtkConfig /GtkConfig org.kde.GtkConfig.setGtkTheme Breeze || true

# --- Fenêtres : décoration Breeze sans bordure, coins arrondis de 7 px avec liseré crème ---
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.breeze
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme Breeze
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSize None
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSizeAuto false
kwriteconfig6 --file breezerc --group Common --key OutlineIntensity OutlineOff
kwriteconfig6 --file breezerc --group Common --key ShadowSize ShadowLarge
# Demande le paquet AUR kwin-effect-rounded-corners
r() { kwriteconfig6 --file kwinrc --group Round-Corners --key "$1" "$2"; }
r Size 7; r InactiveCornerRadius 7
r OutlineThickness 2; r InactiveOutlineThickness 1
r OutlineColor 255,248,239; r InactiveOutlineColor 255,248,239
r ActiveOutlineUseCustom true; r ActiveOutlineUsePalette false; r ActiveOutlineAlpha 235
r InactiveOutlineUseCustom true; r InactiveOutlineUsePalette false; r InactiveOutlineAlpha 24
r SecondOutlineThickness 0; r InactiveSecondOutlineThickness 0
r OuterOutlineThickness 0; r InactiveOuterOutlineThickness 0
kwriteconfig6 --file kwinrc --group Plugins --key kwin4_effect_shapecornersEnabled true
# Sélecteur de fenêtres (Alt+Tab) cockpit, dans .local/share/kwin/tabbox/cockpit
kwriteconfig6 --file kwinrc --group TabBox --key LayoutName cockpit
# Feux de navigation : l'éclairage nocturne de KDE, laissé actif mais neutre (6500 K),
# sert de moteur ; la barre applique elle-même la teinte chaude du soir (voir shell.qml).
kwriteconfig6 --file kwinrc --group NightColor --key Active true
kwriteconfig6 --file kwinrc --group NightColor --key Mode Constant
kwriteconfig6 --file kwinrc --group NightColor --key DayTemperature 6500
kwriteconfig6 --file kwinrc --group NightColor --key NightTemperature 6500

# --- Dialogue de fichiers : chemin cliquable et dossiers dépliables ---
kwriteconfig6 --file kdeglobals --group 'KFileDialog Settings' --key 'Breadcrumb Navigation' true
kwriteconfig6 --file kdeglobals --group 'KFileDialog Settings' --key 'Allow Expansion' true

# --- Terminal par défaut, écran de chargement, fond de l'écran de verrouillage ---
kwriteconfig6 --file kdeglobals --group General --key TerminalApplication kitty
kwriteconfig6 --file kdeglobals --group General --key TerminalService kitty.desktop
kwriteconfig6 --file ksplashrc --group KSplash --key Theme local.cockpit.splash
kwriteconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin org.kde.image
kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image "file://$HOME/Pictures/wallpaper-encre/653869.jpg"

# --- Invite du terminal ---
[ -f "$HOME/.zshrc" ] && sed -i 's/^ZSH_THEME=.*/ZSH_THEME="cockpit"/' "$HOME/.zshrc"

# --- Écran de verrouillage, services, fenêtres ---
"$HOME/.local/share/rice/sync-shell.sh"
systemctl --user daemon-reload
systemctl --user enable --now pochette-bar.service pochette-lyrics.service pochette-standby.service
qdbus6 org.kde.KWin /KWin reconfigure || true

cat <<'FIN'

Réglages appliqués. Restent à faire à la main :
  - fonds d'écran :  python3 ~/.local/share/rice/encre-wallpaper.py ~/Pictures/wallpaper ~/Pictures/wallpaper-encre
  - écran de connexion :  sudo ~/.local/share/rice/installer-sddm.sh
  - Firefox (fermé) :  ~/.local/share/rice/installer-firefox.sh
  - Spotify :  spicetify config current_theme pochette color_scheme encre && spicetify backup apply
  - raccourcis Meta et Meta+X du lanceur, panneau du bas et zone de notification : voir le README
FIN
