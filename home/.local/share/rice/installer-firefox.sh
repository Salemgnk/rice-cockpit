#!/bin/sh
# Installe le style cockpit dans un profil Firefox. Firefox doit être fermé.
# Usage : installer-firefox.sh [nom_du_dossier_de_profil]   (défaut : le profil default-release)
#         installer-firefox.sh --remove [profil]            pour tout retirer
BASE="$HOME/.config/mozilla/firefox"
SRC="$(dirname "$(readlink -f "$0")")/firefox"
REMOVE=0; [ "$1" = "--remove" ] && { REMOVE=1; shift; }
PROFILE="${1:-$(ls "$BASE" | grep '\.default-release$' | head -1)}"
DIR="$BASE/$PROFILE"
[ -d "$DIR" ] || { echo "Profil introuvable : $DIR" >&2; exit 1; }
pgrep -x firefox >/dev/null && { echo "Ferme Firefox d'abord." >&2; exit 1; }
if [ "$REMOVE" = 1 ]; then
    rm -f "$DIR/chrome/userChrome.css" "$DIR/chrome/userContent.css"
    [ -f "$DIR/user.js" ] && grep -q "rice « cockpit »" "$DIR/user.js" && rm -f "$DIR/user.js"
    echo "Style cockpit retiré de $PROFILE."
    exit 0
fi
mkdir -p "$DIR/chrome"
cp "$SRC/userChrome.css" "$SRC/userContent.css" "$DIR/chrome/"
# Variante propre au profil, si elle existe (firefox/variant-<nom>.css, nom = ce qui suit le point).
VARIANT="$SRC/variant-${PROFILE##*.}.css"
[ -f "$VARIANT" ] && cat "$VARIANT" >> "$DIR/chrome/userChrome.css" && echo "Variante $(basename "$VARIANT") ajoutée."
if [ -f "$DIR/user.js" ] && ! grep -q "rice « cockpit »" "$DIR/user.js"; then
    echo "Un user.js existe déjà dans $PROFILE : je n'y touche pas." >&2
    echo "Ajoute-y à la main :  user_pref(\"toolkit.legacyUserProfileCustomizations.stylesheets\", true);" >&2
else
    cp "$SRC/user.js" "$DIR/user.js"
fi
echo "Style cockpit installé dans $PROFILE."
