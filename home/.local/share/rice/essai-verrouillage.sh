#!/bin/sh
# Essai de l'écran de verrouillage, sans verrouiller la session.
# La fenêtre se ferme quand le bon mot de passe est saisi, ou seule au bout de 90 secondes.
exec timeout 90 /usr/lib/kscreenlocker_greet --testing
