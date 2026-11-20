import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

ShellRoot {
    id: root

    Config { id: cfg }

    FontLoader { id: fraunces; source: "fonts/Fraunces.ttf" }
    FontLoader { id: frauncesItalic; source: "fonts/Fraunces-Italic.ttf" }
    readonly property string lyricFamily: cfg.lyricFont || fraunces.name
    readonly property string headerFamily: cfg.headerFont || Qt.application.font.family

    // ---------- Lecteur suivi ----------
    readonly property var player: {
        let best = null;
        for (const p of Mpris.players.values) {
            const name = (p.dbusName || "").toLowerCase();
            if (cfg.players.length > 0 && !cfg.players.some(n => name.includes(n)))
                continue;
            if (best === null || (p.isPlaying && !best.isPlaying))
                best = p;
        }
        return best;
    }

    readonly property string title: player ? (player.trackTitle || "") : ""
    readonly property string artist: player ? (player.trackArtist || "") : ""
    readonly property string artUrl: player ? (player.trackArtUrl || "") : ""
    readonly property string trackKey: title + "\n" + artist
    readonly property bool playing: player ? player.isPlaying : false

    // ---------- Paroles ----------
    // lines[0] est une ligne d'attente affichée avant la première parole.
    property var lines: []
    property bool synced: false
    // Paroles sans horodatage : réparties sur la durée du morceau, donc approximatives.
    property bool plain: false
    property string rawPlain: ""
    readonly property bool timed: synced || plain
    readonly property real trackLength: player && player.length > 0 ? player.length : 0
    onTrackLengthChanged: {
        if (rawPlain !== "")
            buildPlain();
    }

    // Répartit le texte brut entre plainStart et plainEnd, chaque ligne recevant un temps
    // proportionnel à sa longueur.
    function buildPlain() {
        const rows = rawPlain.split("\n").map(s => s.trim()).filter(s => s !== "");
        if (rows.length === 0 || trackLength <= 0) {
            plain = false;
            lines = title ? [intro()] : [];
            return;
        }
        const start = trackLength * cfg.plainStart;
        const span = trackLength * Math.max(0.1, cfg.plainEnd - cfg.plainStart);
        const weights = rows.map(r => r.length + 12);
        const total = weights.reduce((a, b) => a + b, 0);
        const out = [];
        let acc = 0;
        for (let i = 0; i < rows.length; i++) {
            out.push({
                t: start + span * acc / total,
                text: rows[i]
            });
            acc += weights[i];
        }
        plain = true;
        lines = [intro()].concat(out);
    }

    // Retard de la sortie audio (casque Bluetooth, etc.), retranché pour rester calé sur ce qu'on entend.
    property real outputLatency: 0
    Process {
        id: latencyQuery
        command: ["python3", Quickshell.shellDir + "/output_latency.py"]
        running: cfg.compensateOutputLatency
        stdout: StdioCollector {
            onStreamFinished: root.outputLatency = parseFloat(text) || 0
        }
    }
    // Le retard est remesuré quand il a une raison de changer : la lecture démarre ou la
    // sortie audio change (casque branché ou débranché). Un relevé par minute sert de filet.
    Timer {
        id: latencySoon
        interval: 1500      // le temps que le flux audio soit établi
        onTriggered: latencyQuery.running = true
    }
    Timer {
        interval: 60000
        repeat: true
        running: cfg.compensateOutputLatency && root.playing
        onTriggered: latencyQuery.running = true
    }
    Connections {
        target: Pipewire
        enabled: cfg.compensateOutputLatency
        function onDefaultAudioSinkChanged() {
            latencySoon.restart();
        }
    }
    readonly property real pos: player ? player.position + cfg.offset + trackOffset - (cfg.compensateOutputLatency ? outputLatency : 0) : 0
    readonly property int index: {
        let i = 0;
        for (let k = 1; k < lines.length; k++) {
            if (lines[k].t <= pos)
                i = k;
            else
                break;
        }
        return i;
    }

    function intro() {
        return {
            t: -1,
            text: cfg.gapText
        };
    }

    function parseLrc(text) {
        const out = [];
        const stamp = /\[(\d+):(\d+(?:\.\d+)?)\]/g;
        for (const raw of text.split("\n")) {
            const times = [];
            let m;
            stamp.lastIndex = 0;
            while ((m = stamp.exec(raw)) !== null)
                times.push(parseInt(m[1]) * 60 + parseFloat(m[2]));
            if (times.length === 0)
                continue;
            const words = raw.replace(stamp, "").trim();
            for (const t of times)
                out.push({
                    t: t,
                    text: words || cfg.gapText
                });
        }
        out.sort((a, b) => a.t - b.t);
        return out;
    }

    onTrackKeyChanged: {
        lines = title ? [intro()] : [];
        synced = false;
        plain = false;
        rawPlain = "";
        titleExpired = false;
        titleTimer.restart();
        debounce.restart();
    }

    // Les métadonnées arrivent en plusieurs morceaux : on attend qu'elles se posent.
    Timer {
        id: debounce
        interval: 400
        onTriggered: root.fetch()
    }

    function fetch() {
        if (!title || fetcher.running)
            return;
        fetcher.key = trackKey;
        fetcher.command = ["python3", Quickshell.shellDir + "/fetch_lyrics.py", title, artist, player.trackAlbum || "", String(player.length > 0 ? player.length : 0)];
        fetcher.running = true;
    }

    Process {
        id: fetcher
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (fetcher.key !== root.trackKey)
                    return;
                if (text.startsWith("#plain\n")) {
                    root.synced = false;
                    if (cfg.plainLyrics) {
                        root.rawPlain = text.slice(7);
                        root.buildPlain();
                    }
                    return;
                }
                const parsed = root.parseLrc(text);
                root.synced = parsed.length > 0;
                root.lines = [root.intro()].concat(parsed);
                root.exportLock();
            }
        }
        onExited: {
            // Le morceau a changé pendant la recherche : on relance pour le nouveau.
            if (key !== root.trackKey)
                debounce.restart();
        }
    }

    // La position MPRIS ne se met pas à jour seule : il faut la redemander.
    // Plutôt que de le faire dix fois par seconde, on vise l'instant exact où la ligne
    // suivante commence. Un relevé de contrôle toutes les 500 ms rattrape un saut dans
    // le morceau que le lecteur n'aurait pas annoncé.
    Timer {
        id: tick
        onTriggered: {
            if (root.player)
                root.player.positionChanged();
            root.arm();
        }
    }
    function arm() {
        if (!playing || !player) {
            tick.stop();
            return;
        }
        let wait = cfg.showProgress ? 250 : 500;
        if (index + 1 < lines.length) {
            const rate = player.rate > 0 ? player.rate : 1;
            const untilNext = (lines[index + 1].t - pos) / rate * 1000;
            if (untilNext > 0)
                wait = Math.min(wait, untilNext + 4);
        }
        tick.interval = Math.max(16, wait);
        tick.restart();
    }
    onLinesChanged: arm()
    onPosChanged: arm()

    // ---------- Apparition / disparition ----------
    property bool shown: false
    // Sans paroles synchronisées, le titre s'affiche un moment puis la boîte s'efface.
    property bool titleExpired: false
    readonly property bool boxVisible: shown && !saved.hidden && lines.length > 0 && (timed || !titleExpired || cfg.noLyricsDelay <= 0)

    onPlayingChanged: {
        arm();
        if (playing && cfg.compensateOutputLatency)
            latencySoon.restart();
        if (playing) {
            hideTimer.stop();
            shown = true;
            titleExpired = false;
            titleTimer.restart();
        } else {
            hideTimer.restart();
        }
    }
    Component.onCompleted: {
        shown = playing;
        titleTimer.restart();
        computeAccent();
        arm();
    }
    Timer {
        id: hideTimer
        interval: cfg.hideDelay
        onTriggered: root.shown = false
    }
    Timer {
        id: titleTimer
        interval: Math.max(1, cfg.noLyricsDelay)
        onTriggered: root.titleExpired = true
    }

    // ---------- Emplacement mémorisé ----------
    FileView {
        id: stateFile
        path: Quickshell.statePath("position.json")
        blockLoading: true
        printErrors: false
        onLoadFailed: writeAdapter()
        JsonAdapter {
            id: saved
            property real x: -1
            property real y: -1
            property real opacity: -1   // -1 = valeur de Config.qml
            property bool compact: false    // une seule ligne : celle qui est chantée
            property bool hidden: false     // boîte masquée à la demande
        }
    }

    // Opacité de la boîte : réglage de Config.qml, ou valeur choisie à la molette.
    readonly property real level: Math.max(0, Math.min(1, saved.opacity >= 0 ? saved.opacity : cfg.backgroundLevel))
    function nudgeOpacity(delta) {
        saved.opacity = Math.max(0, Math.min(1, Math.round((level + delta) * 20) / 20));
        stateFile.writeAdapter();
    }
    // Couleur d'accent du morceau, tirée de la pochette par accent.py.
    property string accentText: ""
    Process {
        id: accentQuery
        property string url: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (accentQuery.url === root.artUrl)
                    root.accentText = text.trim();
            }
        }
        // La pochette a changé pendant le calcul : on relance pour la nouvelle.
        onExited: {
            if (url !== root.artUrl)
                root.computeAccent();
        }
    }
    function computeAccent() {
        if (!cfg.bracketFollowsMusic || accentQuery.running)
            return;
        accentQuery.url = artUrl;
        if (!artUrl) {
            accentText = "";
            return;
        }
        accentQuery.command = ["python3", Quickshell.shellDir + "/accent.py", artUrl];
        accentQuery.running = true;
    }
    onArtUrlChanged: computeAccent()

    // ---------- Copie pour l'écran de verrouillage ----------
    // L'écran de verrouillage n'a pas accès au réseau : la boîte lui dépose les paroles du
    // morceau en cours, avec le décalage complet (réglage général, calage du morceau,
    // retard du casque), pour qu'il soit calé pareil.
    function exportLock() {
        if (!cfg.lockScreenExport || !synced || !title)
            return;
        const shift = cfg.offset + trackOffset - (cfg.compensateOutputLatency ? outputLatency : 0);
        Quickshell.execDetached(["python3", Quickshell.shellDir + "/lock_export.py", Qt.md5(trackKey), shift.toFixed(3), JSON.stringify(lines.slice(1))]);
    }
    onTrackOffsetChanged: exportLock()
    onOutputLatencyChanged: exportLock()

    // ---------- Calage par morceau ----------
    // Certaines paroles sont mal calées à la source : la molette sur les commandes de
    // lecture les avance ou les retarde, et la valeur est retenue pour ce morceau seul.
    FileView {
        id: offsetFile
        path: Quickshell.statePath("offsets.json")
        blockLoading: true
        printErrors: false
        onLoadFailed: writeAdapter()
        JsonAdapter {
            id: tuned
            property var offsets: ({})
        }
    }
    readonly property real trackOffset: {
        const v = tuned.offsets ? tuned.offsets[trackKey] : undefined;
        return typeof v === "number" ? v : 0;
    }
    // Vrai un court instant après un réglage : le bandeau affiche alors la valeur.
    property bool offsetNote: false
    Timer {
        id: offsetNoteTimer
        interval: 1800
        onTriggered: root.offsetNote = false
    }
    function setOffset(value) {
        if (!title)
            return;
        const all = Object.assign({}, tuned.offsets || {});
        const v = Math.max(-10, Math.min(10, Math.round(value * 10) / 10));
        if (Math.abs(v) < 0.05)
            delete all[trackKey];
        else
            all[trackKey] = v;
        tuned.offsets = all;
        offsetFile.writeAdapter();
        offsetNote = true;
        offsetNoteTimer.restart();
    }
    function nudgeOffset(delta) {
        setOffset(trackOffset + delta);
    }
    // Le bandeau dit le résultat en clair, pas un signe : « plus tôt » ou « plus tard ».
    readonly property string offsetLabel: {
        if (trackOffset === 0)
            return "CALAGE À ZÉRO";
        return "PAROLES " + Math.abs(trackOffset).toFixed(1).replace(".", ",") + " S PLUS " + (trackOffset > 0 ? "TÔT" : "TARD");
    }
    // Un cran de molette vaut 120 ; un pavé tactile envoie beaucoup de petites valeurs,
    // qu'on additionne jusqu'à atteindre un cran.
    property real wheelAcc: 0
    function wheelOffset(dy) {
        if (dy === 0)
            return;
        if ((dy > 0) !== (wheelAcc > 0))
            wheelAcc = 0;
        wheelAcc += dy;
        while (Math.abs(wheelAcc) >= 120) {
            const up = wheelAcc > 0;
            nudgeOffset(up ? 0.1 : -0.1);
            wheelAcc += up ? -120 : 120;
        }
    }

    // ---------- Mode compact et masquage ----------
    readonly property bool compact: saved.compact
    // Largeur laissée aux commandes et à la poignée, en haut à droite.
    readonly property real reserve: cfg.showControls ? 104 : 24
    function setCompact(on) {
        saved.compact = on;
        stateFile.writeAdapter();
    }
    function setHidden(on) {
        saved.hidden = on;
        stateFile.writeAdapter();
    }

    // Pour lier la boîte à des raccourcis clavier :
    //   quickshell ipc -c lyrics call lyrics toggle | reveal | hide | compact | offset 0.1 | resetOffset
    IpcHandler {
        target: "lyrics"
        function toggle(): string {
            root.setHidden(!saved.hidden);
            return saved.hidden ? "masquée" : "affichée";
        }
        // « show » est pris par la ligne de commande de quickshell (ipc show) : d'où « reveal ».
        function reveal(): void {
            root.setHidden(false);
        }
        function hide(): void {
            root.setHidden(true);
        }
        function isHidden(): bool {
            return saved.hidden;
        }
        function compact(): string {
            root.setCompact(!saved.compact);
            return saved.compact ? "compact" : "complet";
        }
        function offset(delta: real): string {
            root.nudgeOffset(delta);
            return root.offsetLabel;
        }
        function resetOffset(): string {
            root.setOffset(0);
            return root.offsetLabel;
        }
    }

    readonly property color bracketTint: cfg.bracketFollowsMusic && /^#[0-9a-fA-F]{6}$/.test(accentText) ? accentText : cfg.bracketColor

    function glyph(code) {
        return String.fromCodePoint(code);
    }

    // ---------- Fenêtre ----------
    // La fenêtre couvre l'écran mais reste invisible et traversée par les clics ;
    // seule la boîte est dessinée, et seule sa poignée reçoit la souris.
    PanelWindow {
        id: win

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "lyrics-box"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        // Zone 0 : la fenêtre s'arrête aux barres de Plasma, sans rien réserver.
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 0
        color: "transparent"
        visible: box.opacity > 0

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // La zone qui reçoit la souris est donnée en coordonnées de fenêtre : elle suit
        // donc la boîte quand on la déplace (un simple renvoi à l'élément ne suivait pas).
        mask: Region {
            x: box.x + (cfg.clickThrough ? hot.x : 0)
            y: box.y + (cfg.clickThrough ? hot.y : 0)
            width: cfg.clickThrough ? hot.width : box.width
            height: cfg.clickThrough ? hot.height : box.height
        }

        BackgroundEffect.blurRegion: Region {
            item: cfg.blur && root.boxVisible && root.level > 0.5 ? box : null
            radius: cfg.radius
        }

        function defaultX() {
            if (cfg.position.includes("left"))
                return cfg.marginX;
            if (cfg.position.includes("right"))
                return width - box.width - cfg.marginX;
            return (width - box.width) / 2;
        }
        function defaultY() {
            return cfg.position.includes("top") ? cfg.marginY : height - box.height - cfg.marginY;
        }
        function place() {
            if (width <= 0 || height <= 0 || gripArea.active)
                return;
            const x = saved.x >= 0 ? saved.x : defaultX();
            const y = saved.y >= 0 ? saved.y : defaultY();
            box.x = Math.max(0, Math.min(width - box.width, x));
            box.y = Math.max(0, Math.min(height - box.height, y));
        }
        onWidthChanged: place()
        onHeightChanged: place()
        Component.onCompleted: place()

        Item {
            id: box
            width: cfg.boxWidth
            height: column.height + cfg.paddingY * 2
            opacity: root.boxVisible ? 1 : 0
            onHeightChanged: win.place()
            onWidthChanged: win.place()

            Behavior on opacity {
                NumberAnimation {
                    duration: 300
                }
            }

            // --- Fond de secours : couleur unie ---
            Rectangle {
                opacity: root.level
                anchors.fill: parent
                radius: cfg.radius
                color: Qt.rgba(cfg.background.r, cfg.background.g, cfg.background.b, cfg.backgroundOpacity)
            }

            // --- Fond : la pochette floutée, en fondu d'un morceau à l'autre ---
            Item {
                id: backdrop
                anchors.fill: parent
                visible: cfg.coverBackdrop
                opacity: root.level

                // Deux couches qui se relaient : la nouvelle pochette se charge
                // sur la couche cachée, puis les deux se croisent en fondu.
                property bool useA: true
                readonly property string wanted: cfg.coverBackdrop ? root.artUrl : ""
                onWantedChanged: {
                    const hidden = useA ? coverB : coverA;
                    if (hidden.source.toString() === wanted)
                        useA = !useA;
                    else
                        hidden.source = wanted;
                }
                function loaded(layer) {
                    if (layer === (useA ? coverB : coverA) && layer.source.toString() === wanted)
                        useA = !useA;
                }

                Image {
                    id: coverA
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 96
                    sourceSize.height: 96
                    asynchronous: true
                    visible: false
                    onStatusChanged: if (status === Image.Ready || source.toString() === "") backdrop.loaded(coverA)
                }
                Image {
                    id: coverB
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 96
                    sourceSize.height: 96
                    asynchronous: true
                    visible: false
                    onStatusChanged: if (status === Image.Ready || source.toString() === "") backdrop.loaded(coverB)
                }
                Rectangle {
                    id: roundMask
                    anchors.fill: parent
                    radius: cfg.radius
                    visible: false
                    layer.enabled: true
                }

                Repeater {
                    model: [coverA, coverB]
                    MultiEffect {
                        required property var modelData
                        anchors.fill: parent
                        source: modelData
                        autoPaddingEnabled: false
                        blurEnabled: cfg.coverBlur > 0
                        blur: cfg.coverBlur
                        blurMax: 64
                        saturation: cfg.coverSaturation
                        maskEnabled: true
                        maskSource: roundMask
                        opacity: modelData.status === Image.Ready && (modelData === coverA) === backdrop.useA ? 1 : 0
                        Behavior on opacity {
                            NumberAnimation {
                                duration: cfg.coverFade
                                easing.type: Easing.InOutQuad
                            }
                        }
                    }
                }

                // Voile sombre : garde le texte lisible quelle que soit la pochette.
                Rectangle {
                    anchors.fill: parent
                    radius: cfg.radius
                    gradient: Gradient {
                        GradientStop {
                            position: 0
                            color: Qt.rgba(0, 0, 0, cfg.scrimTop)
                        }
                        GradientStop {
                            position: 1
                            color: Qt.rgba(0, 0, 0, cfg.scrimBottom)
                        }
                    }
                }
            }

            // --- Liseré ---
            Rectangle {
                opacity: root.level
                anchors.fill: parent
                radius: cfg.radius
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(cfg.edge.r, cfg.edge.g, cfg.edge.b, cfg.edgeOpacity)
            }

            // --- Équerres ---
            Repeater {
                model: cfg.brackets ? 4 : 0
                Item {
                    required property int index
                    readonly property bool atRight: index % 2 === 1
                    readonly property bool atBottom: index >= 2
                    x: atRight ? box.width - width : 0
                    y: atBottom ? box.height - height : 0
                    width: cfg.bracketSize
                    height: cfg.bracketSize
                    Rectangle {
                        x: parent.atRight ? parent.width - width : 0
                        y: parent.atBottom ? parent.height - height : 0
                        width: parent.width
                        height: 1
                        color: root.bracketTint
                        opacity: 0.8
                    }
                    Rectangle {
                        x: parent.atRight ? parent.width - width : 0
                        y: parent.atBottom ? parent.height - height : 0
                        width: 1
                        height: parent.height
                        color: root.bracketTint
                        opacity: 0.8
                    }
                }
            }

            // --- Contenu ---
            Column {
                id: column
                x: cfg.paddingX
                y: cfg.paddingY
                width: box.width - cfg.paddingX * 2
                spacing: 9
                opacity: cfg.textOpacity

                // Quand le fond devient très transparent, une ombre garde le texte lisible.
                layer.enabled: cfg.textShadow && root.level < 0.7
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#000000"
                    shadowOpacity: 0.85
                    shadowBlur: 0.7
                    shadowVerticalOffset: 1
                    autoPaddingEnabled: true
                }

                // Bandeau : avec paroles « titre · artiste », sans paroles l'artiste seul.
                Text {
                    visible: cfg.showHeader && text !== "" && (!root.compact || root.offsetNote)
                    width: parent.width - root.reserve
                    text: root.offsetNote ? root.offsetLabel : ((root.plain ? "≈ non calé  ·  " : "") + (root.timed ? (root.artist ? root.title + "  ·  " + root.artist : root.title) : root.artist)).toUpperCase()
                    color: cfg.otherText
                    opacity: cfg.headerOpacity
                    font.family: root.headerFamily
                    font.pixelSize: cfg.headerSize
                    font.weight: Font.Medium
                    font.letterSpacing: cfg.headerSpacing
                    horizontalAlignment: cfg.alignment
                    elide: Text.ElideRight
                }

                // Sans paroles synchronisées : le titre, dans la voix de la ligne chantée.
                Text {
                    visible: !root.timed
                    width: parent.width - (root.compact ? root.reserve : 0)
                    text: root.title
                    color: cfg.currentText
                    font.family: root.lyricFamily
                    font.italic: cfg.currentItalic
                    font.pixelSize: cfg.currentSize
                    font.variableAxes: ({
                            "wght": cfg.currentWeight,
                            "opsz": 48,
                            "SOFT": 60
                        })
                    horizontalAlignment: cfg.alignment
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 13
                    elide: Text.ElideRight
                }

                // Mesure de la ligne chantée : même texte, même police, même largeur, jamais affiché.
                Text {
                    id: measure
                    visible: false
                    width: column.width - (root.compact ? root.reserve : 0)
                    text: root.lines.length > root.index && root.index >= 0 ? root.lines[root.index].text : ""
                    font.family: root.lyricFamily
                    font.italic: cfg.currentItalic
                    font.pixelSize: cfg.currentSize
                    font.variableAxes: ({
                            "wght": cfg.currentWeight,
                            "opsz": 48,
                            "SOFT": 60
                        })
                    wrapMode: Text.WordWrap
                    maximumLineCount: cfg.maxCurrentLines
                    elide: Text.ElideRight
                }

                ListView {
                    id: list
                    readonly property real otherH: cfg.otherSize * 1.4
                    readonly property real currentH: cfg.currentSize * 1.32

                    visible: root.timed
                    // En mode compact la ligne partage sa rangée avec les commandes.
                    width: parent.width - (root.compact ? root.reserve : 0)
                    // La ligne chantée peut tenir sur plusieurs lignes : la liste grandit avec elle.
                    // Sa hauteur est mesurée à part, sur un texte invisible : la liste ne dépend
                    // ainsi jamais de ses propres éléments (sinon elle se fige dans une boucle).
                    readonly property real activeH: Math.max(currentH, measure.implicitHeight)
                    height: root.compact ? activeH : otherH * 2 + activeH + cfg.lineSpacing * 2
                    clip: true
                    Behavior on height {
                        NumberAnimation {
                            duration: cfg.scrollDuration
                            easing.type: Easing.OutCubic
                        }
                    }
                    interactive: false
                    spacing: cfg.lineSpacing
                    model: root.lines
                    currentIndex: root.index
                    highlightRangeMode: ListView.StrictlyEnforceRange
                    preferredHighlightBegin: root.compact ? 0 : otherH + cfg.lineSpacing
                    preferredHighlightEnd: preferredHighlightBegin + activeH
                    highlightMoveDuration: cfg.scrollDuration
                    highlightFollowsCurrentItem: true

                    delegate: Text {
                        required property var modelData
                        required property int index
                        readonly property bool current: ListView.isCurrentItem
                        // 0 = ligne voisine, 1 = ligne chantée ; tout le reste en découle.
                        property real lit: current ? 1 : 0

                        width: list.width
                        // Ligne chantée : hauteur de son texte, sur autant de lignes que nécessaire.
                        height: current ? list.activeH : list.otherH
                        text: modelData.text
                        color: current ? cfg.currentText : cfg.otherText
                        opacity: root.compact ? lit : cfg.otherOpacity + (1 - cfg.otherOpacity) * lit
                        font.family: root.lyricFamily
                        font.italic: current && cfg.currentItalic
                        font.pixelSize: cfg.otherSize + (cfg.currentSize - cfg.otherSize) * lit
                        font.variableAxes: ({
                                "wght": cfg.otherWeight + (cfg.currentWeight - cfg.otherWeight) * lit,
                                "opsz": 48,
                                "SOFT": 60
                            })
                        horizontalAlignment: cfg.alignment
                        verticalAlignment: Text.AlignVCenter
                        // La ligne chantée passe à la ligne au lieu d'être coupée ;
                        // les deux voisines restent sur une ligne.
                        wrapMode: current ? Text.WordWrap : Text.NoWrap
                        maximumLineCount: current ? cfg.maxCurrentLines : 1
                        elide: Text.ElideRight

                        Behavior on lit {
                            NumberAnimation {
                                duration: cfg.scrollDuration
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }

            // --- Barre de progression ---
            Rectangle {
                visible: cfg.showProgress && root.player && root.player.length > 0
                x: cfg.paddingX
                y: box.height - height - 7
                height: cfg.progressHeight
                radius: height / 2
                width: (box.width - cfg.paddingX * 2) * Math.max(0, Math.min(1, root.player && root.player.length > 0 ? root.player.position / root.player.length : 0))
                color: cfg.progress
                opacity: 0.7
            }

            // --- Zone active : les commandes et la poignée, seuls endroits qui attrapent la souris ---
            Item {
                id: hot
                x: (cfg.showControls ? box.width - 8 - 22 - 4 - 70 : box.width - 8 - 22) - 6
                y: 2
                width: box.width - x
                height: 34
            }

            // --- Commandes de lecture ---
            Row {
                id: controls
                visible: cfg.showControls
                x: grip.x - width - 4
                y: grip.y
                spacing: 2

                Repeater {
                    model: [
                        {
                            code: 0xF04AE,
                            act: "previous"
                        },
                        {
                            code: root.playing ? 0xF03E4 : 0xF040A,
                            act: "toggle"
                        },
                        {
                            code: 0xF04AD,
                            act: "next"
                        }
                    ]
                    Item {
                        id: ctl
                        required property var modelData
                        width: 22
                        height: 22
                        Rectangle {
                            anchors.fill: parent
                            radius: 3
                            color: cfg.otherText
                            opacity: ctlArea.pressed ? 0.28 : (ctlArea.containsMouse ? 0.16 : 0)
                        }
                        Text {
                            anchors.centerIn: parent
                            text: root.glyph(ctl.modelData.code)
                            color: ctlArea.containsMouse ? root.bracketTint : cfg.otherText
                            opacity: ctlArea.containsMouse ? 1 : 0.6
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 15
                        }
                        MouseArea {
                            id: ctlArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            // Molette : avance ou retarde les paroles de ce morceau.
                            onWheel: wheel => root.wheelOffset(wheel.angleDelta.y)
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    root.setOffset(0);
                                    return;
                                }
                                if (!root.player)
                                    return;
                                if (ctl.modelData.act === "previous" && root.player.canGoPrevious)
                                    root.player.previous();
                                else if (ctl.modelData.act === "next" && root.player.canGoNext)
                                    root.player.next();
                                else if (ctl.modelData.act === "toggle" && root.player.canTogglePlaying)
                                    root.player.togglePlaying();
                            }
                        }
                    }
                }
            }

            // --- Poignée : glisser pour déplacer, molette pour l'opacité, double-clic pour replacer ---
            Item {
                id: grip
                x: box.width - width - 8
                y: 8
                width: 22
                height: 22

                Grid {
                    anchors.centerIn: parent
                    columns: 2
                    spacing: 3
                    opacity: gripArea.containsMouse || gripArea.pressed ? 0.95 : 0.30
                    Repeater {
                        model: 6
                        Rectangle {
                            width: 3
                            height: 3
                            radius: 1.5
                            color: cfg.otherText
                        }
                    }
                    Behavior on opacity {
                        NumberAnimation {
                            duration: 150
                        }
                    }
                }

                MouseArea {
                    id: gripArea
                    readonly property bool active: drag.active
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.SizeAllCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    // Clic du milieu : une seule ligne, ou les trois.
                    onClicked: mouse => {
                        if (mouse.button === Qt.MiddleButton)
                            root.setCompact(!saved.compact);
                    }
                    drag.target: box
                    drag.minimumX: 0
                    drag.minimumY: 0
                    drag.maximumX: win.width - box.width
                    drag.maximumY: win.height - box.height
                    drag.threshold: 2
                    onWheel: wheel => root.nudgeOpacity(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
                    onReleased: {
                        saved.x = box.x;
                        saved.y = box.y;
                        stateFile.writeAdapter();
                    }
                    onDoubleClicked: mouse => {
                        if (mouse.button !== Qt.LeftButton)
                            return;
                        saved.x = -1;
                        saved.y = -1;
                        stateFile.writeAdapter();
                        win.place();
                    }
                }
            }
        }
    }
}
