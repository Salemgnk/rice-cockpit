# rice-cockpit

Le rice de ma machine : KDE Plasma 6 (Wayland) sur Arch, dans un style « cockpit ».

Deux règles tiennent l'ensemble :

- **La machine parle en chasse fixe, la musique en Fraunces.** Relevés, étiquettes et invites sont en JetBrains Mono, en capitales espacées (`VOL 78`, `BAT 100+`). Seul ce qui touche à la musique est en Fraunces italique.
- **Tout suit la pochette du morceau en cours.** Le fond de la barre, des panneaux et de la boîte à paroles est la pochette floutée ; une couleur d'accent en est tirée et appliquée à Plasma, au terminal et à l'égaliseur.

Palette de base : encre `#15121b`, crème `#fff8ef`, abricot `#f0b98d`. Équerres de viseur aux coins des conteneurs, angles nets.

## Ce qu'il y a dedans

| Pièce | Où | Rôle |
|---|---|---|
| Barre du haut | `.config/quickshell/bar` | Bureaux, fenêtre active (suivie par `window_watch.py`, un petit script KWin), horloge, relevés (notifications, réseau, feux de navigation `NAV`, Bluetooth, son, batterie), musique, alimentation. Elle remplace aussi le service de notifications de Plasma et contient le lanceur d'applications. |
| Boîte à paroles | `.config/quickshell/lyrics` | Paroles synchronisées de Spotify (LRCLIB), déplaçable, laisse passer les clics. Réglages dans `Config.qml`. |
| Écran de verrouillage | `.local/share/rice/lockscreen` | Horloge géante dans un viseur, invite de mot de passe façon terminal, paroles du morceau, alerte d'intrusion après trois refus (`Intrusion.qml` : voile rouge, sirène, « Intruder alert »). Installé par `sync-shell.sh`. |
| Écran de connexion | `.local/share/rice/sddm-cockpit` | Jumeau du verrouillage pour SDDM. Installé par `installer-sddm.sh` (sudo). |
| Écran de veille | `.config/quickshell/standby` | Après 5 min d'inactivité : balayage radar, horloge géante, pochette. Disparaît au moindre mouvement ; pas pendant une vidéo ni le pilote automatique. Service `pochette-standby`. |
| Écran de chargement | `.local/share/plasma/look-and-feel/local.cockpit.splash` | Étapes du démarrage de la session. |
| Sélecteur de fenêtres | `.local/share/kwin/tabbox/cockpit` | `Alt+Tab` : miniatures dans un cadre à équerres, accent du morceau. Tourne dans KWin. |
| Pilote automatique | `.config/quickshell/bar` | Bascule `AUTO` dans la barre : empêche l'écran de s'éteindre et la veille (`kde-inhibit`). Repart désactivé à chaque session. |
| Capteurs actifs | `.config/quickshell/bar/sensors.py` | Témoin `● MIC` / `● CAM` dans la barre quand le micro ou la caméra est utilisé (PipeWire + `/dev/video*`). |
| Carte « TRACK ACQUIRED » | `.config/quickshell/bar/shell.qml` | À chaque nouveau morceau (tenu 2 s), une carte glisse sous la barre : équerres qui se verrouillent sur la pochette, titre et artiste. Rejouer : `quickshell ipc -c bar call bar track`. |
| Sons d'interface | `.config/quickshell/bar/sons_ui.py` | Petits bips joués par la barre : notification, chargeur branché ou débranché, batterie faible, verrouillage, mode combat, lanceur. Liste `uiSounds` en tête de la barre pour en couper. |
| Briefing de mission | `.config/quickshell/briefing` | À l'ouverture de session : salut, batterie, disque, météo (wttr.in, d'après l'adresse IP), mises à jour, musique. Se ferme seul ou d'un clic. À la main : `quickshell -c briefing`. |
| Couleurs Plasma | `.local/share/color-schemes/Encre.colors` | Jeu de couleurs « Encre ». |
| Accent | `.local/share/rice/accent.py`, `apply-accent.py` | Tire une couleur de la pochette et l'applique à Plasma, Kitty et cava. |
| Fonds d'écran | `.local/share/rice/encre-wallpaper.py` | Repeint un dossier d'images aux tons Encre. Les images ne sont pas dans le dépôt. |
| Terminal | `.config/kitty`, `cockpit.zsh-theme` | Kitty avec les raccourcis de Konsole, invite sur deux lignes. |
| Spotify | `.config/spicetify/Themes/pochette` | Thème Spicetify : fond en pochette floutée, titres en chasse fixe. |
| Firefox | `.local/share/rice/firefox` | `userChrome.css` cockpit, avec une variante rouge marquée `HUNT` pour le profil de bug hunt. |
| btop, fastfetch | `.config/btop/themes/encre.theme`, `.config/fastfetch/config.jsonc` | Mêmes tons. |

## Installer

```sh
./install.sh
```

Le script copie les fichiers à leur place (l'existant est d'abord sauvegardé dans `~/.local/share/rice-backup-<date>/`), puis lance `reglages.sh`, qui applique les réglages de Plasma et de KWin, active les deux services et installe l'écran de verrouillage. Il affiche à la fin ce qui reste à faire à la main.

Dépendances : `quickshell`, `kitty`, `spicetify-cli`, `papirus-icon-theme`, `ttf-jetbrains-mono`, `ttf-jetbrains-mono-nerd`, `brightnessctl`, `python-pillow`, `python-numpy`, `python-dbus`, et depuis l'AUR `kwin-effect-rounded-corners`.

## Mettre le dépôt à jour

Les fichiers vivent à leur place dans le système ; le dépôt en est une copie.

```sh
./sync.sh        # système -> dépôt
git add -A && git commit -m "..." && git push
```

La liste des fichiers suivis est dans `fichiers.txt`.

## Ce que les scripts ne font pas

Ces réglages ont été faits à la main et dépendent de la machine :

- **Panneau du bas** : réduit à un dock (applications, zone de notification, « afficher le bureau »), centré, ajusté au contenu, masqué quand une fenêtre le recouvre. Le menu, l'horloge et le sélecteur de bureaux en ont été retirés.
- **Zone de notification de Plasma** : `org.kde.plasma.notifications` retiré de `extraItems` (c'est la barre qui affiche les notifications) ; volume, réseau, Bluetooth, batterie, luminosité et lecteur placés dans `hiddenItems`. Ne pas supprimer l'élément du volume : il porte les touches de volume.
- **Raccourcis du lanceur** : `Meta` et `Meta+X` sur `pochette-launcher.desktop`. Sous Wayland, les raccourcis vivent dans KWin : pour les changer sans se reconnecter, passer par `org.kde.KGlobalAccel.setForeignShortcutKeys` en D-Bus. `Meta` doit d'abord être retiré de l'action « activate application launcher » de `plasmashell`.
- **Règles de fenêtres** (`.config/kwinrulesrc`) : Firefox sur le bureau 1, Chrome sur le 2, Vesktop sur le 3, Spotify sur le 6. Une dernière règle retire la barre de titre de toutes les fenêtres ordinaires, façon Hyprland : la fenêtre active est désignée par un contour de 2 px à la couleur du morceau (déplacer : `Meta` + glisser ; redimensionner : `Meta` + glisser au clic droit ; fermer : `Meta+Q`). `Meta+Q` a été retiré du sélecteur d'activités de Plasma, `Meta+F` et `Meta+M` ajoutés à « agrandir » et « réduire ». Le fichier contient les identifiants des bureaux de cette machine.
- **Spotify** : `/opt/spotify` doit être inscriptible (`sudo chmod -R a+rwX /opt/spotify`), à refaire après chaque mise à jour du paquet, suivi de `spicetify backup apply`.

## Dépannage

| Symptôme | Geste |
|---|---|
| La barre ou la boîte a disparu | `systemctl --user restart pochette-bar pochette-lyrics` |
| Voir pourquoi | `quickshell log -c bar` ou `quickshell log -c lyrics` |
| Écran de verrouillage bloqué | `Ctrl+Alt+F3`, connexion en console, `loginctl unlock-session` |
| Retirer l'écran de verrouillage | `~/.local/share/rice/sync-shell.sh --remove` |
| `Alt+Tab` n'affiche plus rien | `kwriteconfig6 --file kwinrc --group TabBox --key LayoutName --delete` puis `qdbus6 org.kde.KWin /KWin reconfigure` |
| Retirer l'écran de connexion | `sudo rm /etc/sddm.conf.d/zz-cockpit.conf` |
| Bureau étrange après une mise à jour de Plasma | même commande que pour retirer l'écran de verrouillage : c'est le premier suspect |
| Les touches de volume n'agissent pas sur la musique | vérifier dans Spotify que la lecture se fait sur « Cet ordinateur » et non sur un autre appareil |

## Raccourcis

| Action | Touches |
|---|---|
| Check-list des raccourcis | `Meta + H` |
| Masquer / afficher la boîte à paroles | `Meta + Maj + P`, ou clic droit sur le morceau dans la barre |
| Pilote automatique (anti-veille) | `Meta + Maj + W`, ou clic sur `AUTO` dans la barre |
| Lanceur d'applications | `Meta` ou `Meta+X` |
| Mode combat (25 min, notifications coupées, paroles masquées, accent rouge) | `Meta+C`, rebasculer pour sortir (raccourci enregistré dans KWin par `window_watch.py`, actif tant que la barre tourne) |
| Fermer / agrandir / réduire la fenêtre | `Meta+Q` / `Meta+F` / `Meta+M` |
| Déplacer / redimensionner la fenêtre | `Meta` + glisser au clic gauche / droit |
| Kitty : diviser côte à côte / l'un sous l'autre | `Ctrl+(` / `Ctrl+)` |
| Kitty : passer d'un panneau à l'autre | `Ctrl+Maj+flèches` |
| Kitty : nouvel onglet / nouvelle fenêtre | `Ctrl+Maj+T` / `Ctrl+Maj+N` |
| Boîte à paroles : opacité du fond | molette sur la poignée |
| Barre : volume | molette sur `VOL`, clic du milieu pour couper |

Les polices Fraunces fournies avec la boîte à paroles sont sous licence OFL (voir `OFL.txt` à côté d'elles).
