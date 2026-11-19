import QtQuick

// Tous les réglages de la boîte à paroles.
// Quickshell recharge la boîte dès que ce fichier est enregistré.
QtObject {
    // --- Lecteurs suivis ---
    // La boîte ne réagit qu'aux lecteurs dont le nom contient un de ces mots.
    // Liste vide = n'importe quel lecteur (navigateur, mpv, ...).
    property var players: ["spotify"]

    // --- Emplacement de départ ---
    // Sert tant que la boîte n'a pas été déplacée à la souris (poignée en haut à droite).
    // Molette sur la poignée : opacité de la boîte.
    // Pour revenir à cet emplacement : double-clic sur la poignée.
    // Clic du milieu sur la poignée : mode compact (la ligne chantée seule).
    // "bottom-right", "bottom-left", "top-right", "top-left", "bottom", "top"
    property string position: "bottom-right"
    property int marginX: 24
    property int marginY: 24

    // --- Taille ---
    property int boxWidth: 470
    property int paddingX: 22
    property int paddingY: 16
    property int radius: 5
    property int lineSpacing: 4

    // --- Fond : la pochette du morceau, floutée ---
    property bool coverBackdrop: true
    property real coverBlur: 1.0            // 0 = pochette nette, 1 = flou maximal
    property real coverSaturation: 0.25     // > 0 = couleurs plus vives
    property real scrimTop: 0.36            // voile sombre en haut de la boîte (0 à 1)
    property real scrimBottom: 0.62         // voile sombre en bas : plus haut = texte plus lisible
    property int coverFade: 700             // ms du fondu entre deux pochettes
    // Fond utilisé quand il n'y a pas de pochette (ou si coverBackdrop est false).
    property color background: "#1e1e2e"
    property real backgroundOpacity: 0.80
    property bool blur: true                // flou de ce qui se trouve derrière la boîte
    property color edge: "#ffffff"          // liseré sur le bord
    property real edgeOpacity: 0.07
    // Équerres de viseur aux quatre coins, comme sur la barre et le verrouillage.
    property bool brackets: true
    property color bracketColor: "#f0b98d"
    // Les équerres prennent la couleur tirée de la pochette (demande le paquet python-pillow).
    property bool bracketFollowsMusic: true
    property int bracketSize: 11

    // --- Texte ---
    // Vide = Fraunces, la police livrée dans le dossier fonts/.
    property string lyricFont: ""
    property color currentText: "#fff8ef"   // ligne en cours
    property color otherText: "#fff8ef"     // lignes précédente et suivante
    property real otherOpacity: 0.50
    property int currentSize: 24
    property int otherSize: 14
    property int maxCurrentLines: 3         // la ligne chantée passe à la ligne au lieu d'être coupée (nombre de lignes maximum)
    property bool currentItalic: true
    property int currentWeight: 560         // 100 (fin) à 900 (très gras)
    property int otherWeight: 400
    property int alignment: Text.AlignLeft  // AlignLeft, AlignHCenter, AlignRight

    // --- Bandeau « titre · artiste » au-dessus des paroles ---
    property bool showHeader: true
    property string headerFont: "JetBrains Mono"   // vide = police du système
    property int headerSize: 10
    property real headerSpacing: 1.4        // espacement des lettres
    property real headerOpacity: 0.62

    // --- Barre de progression ---
    property bool showProgress: false
    property color progress: "#fff8ef"
    property int progressHeight: 2

    // --- Opacité et commandes ---
    // Deux réglages séparés : le fond et le texte.
    // Opacité de départ du fond (0 = invisible, 1 = plein). La molette sur la poignée
    // la change à la volée, et la valeur choisie est retenue.
    property real backgroundLevel: 1.0
    // Opacité du texte, indépendante du fond.
    property real textOpacity: 1.0
    // Ombre sous le texte quand le fond passe sous 70 %, pour qu'il reste lisible.
    property bool textShadow: true
    // Précédent / lecture-pause / suivant, à gauche de la poignée.
    property bool showControls: true

    // --- Comportement ---
    property real offset: 0.0               // secondes ; positif = paroles en avance
    // Pour un seul morceau mal calé : molette sur les commandes de lecture (0,1 s par cran),
    // clic droit pour remettre à zéro. Le réglage est retenu morceau par morceau.
    // Retranche automatiquement le retard de la sortie audio (un casque Bluetooth joue
    // le son environ 0,2 s après). La valeur est relue toutes les dix secondes.
    property bool compensateOutputLatency: true
    // Quand un morceau n'a que des paroles sans horodatage, les afficher quand même,
    // réparties sur sa durée. C'est approximatif : le bandeau l'annonce par « ≈ NON CALÉ ».
    property bool plainLyrics: true
    property real plainStart: 0.06          // part du morceau avant la première ligne (0 à 1)
    property real plainEnd: 0.95            // part du morceau où la dernière ligne se termine
    // Dépose les paroles du morceau en cours dans ~/.cache/lyrics-box/verrou/, où l'écran
    // de verrouillage vient les lire (il n'a pas accès au réseau).
    property bool lockScreenExport: true
    property int hideDelay: 4000            // ms avant de disparaître une fois en pause
    property int noLyricsDelay: 6000        // ms d'affichage du titre quand il n'y a pas de paroles (0 = toujours)
    property int scrollDuration: 420        // ms du glissement entre deux lignes
    property bool clickThrough: true        // les clics traversent la boîte (sauf la poignée)
    property string gapText: "♪"            // affiché pendant les passages sans paroles
}
