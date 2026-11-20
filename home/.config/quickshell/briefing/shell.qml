import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris

// Briefing de mission : quelques secondes de relevés en style cockpit à l'ouverture de session.
// Lancé par ~/.config/autostart/pochette-briefing.desktop ; à la main : quickshell -c briefing
// Un clic n'importe où le ferme. Il se ferme seul une fois les relevés affichés.
ShellRoot {
    id: root

    // ---------- Réglages ----------
    readonly property bool sound: Quickshell.env("BRIEFING_MUET") !== "1"
    // Annonce vocale (« Systèmes en ligne. Bonjour, pilote. »), enregistrée une fois avec
    // ElevenLabs et passée dans un filtre radio ; fichiers dans voix/.
    readonly property bool voice: true
    // Jeu de voix, un dossier de voix/ : "salem-en" (ta voix, en anglais), "salem" (ta voix, en
    // français) ou "info-ia" (présentateur).
    readonly property string voiceSet: "salem-en"
    readonly property int lineInterval: 380      // ms entre deux lignes
    readonly property int holdAfter: 4200        // ms d'affichage une fois tout arrivé
    readonly property int maxDuration: 32000     // ms au plus, même si le réseau traîne
    // Rapport parlé avec ta voix (ElevenLabs, via speak.py) après le salut. Il demande la clé
    // dans ~/.config/pochette-secrets/elevenlabs.key ; sans elle, le briefing reste silencieux.
    readonly property bool spokenReport: false   // coupé : chaque rapport coûte des crédits
    // Rapport gratuit : des phrases enregistrées une fois avec ta voix (voix/<jeu>/phrases/),
    // choisies selon la situation et mises bout à bout par assemble.py.
    readonly property bool phraseReport: true
    readonly property url photo: "file://" + Quickshell.env("HOME") + "/Pictures/wallpaper-encre/143099.jpg"

    readonly property color ink: "#15121b"
    readonly property color cream: "#fff8ef"
    readonly property color muted: "#a89fb0"
    readonly property color alert: "#ff8fa3"
    readonly property color warn: "#f5c97b"
    property color accent: "#f0b98d"
    readonly property string mono: "JetBrains Mono"

    // Accent du morceau en cours, comme le reste du bureau.
    FileView {
        path: Quickshell.env("HOME") + "/.cache/pochette/accent"
        printErrors: false
        onLoaded: {
            const c = text().trim();
            if (/^#[0-9a-fA-F]{6}$/.test(c))
                root.accent = c;
        }
    }

    // ---------- Relevés ----------
    readonly property var player: {
        for (const p of Mpris.players.values)
            if (p.isPlaying)
                return p;
        return null;
    }
    property var values: ({
            sys: {
                value: "EN LIGNE",
                level: "ok"
            }
        })
    property bool dataDone: false
    Process {
        running: true
        command: ["python3", Quickshell.shellDir + "/briefing.py"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const d = JSON.parse(line);
                    if (d.key === "fin") {
                        root.dataDone = true;
                        return;
                    }
                    const v = Object.assign({}, root.values);
                    v[d.key] = {
                        value: d.value,
                        level: d.level,
                        say: d.say || "",
                        clip: d.clip || ""
                    };
                    root.values = v;
                } catch (e) {}
            }
        }
        onExited: root.dataDone = true
    }

    readonly property var rows: [
        {
            key: "sys",
            label: "SYSTÈMES"
        },
        {
            key: "bat",
            label: "BATTERIE"
        },
        {
            key: "disk",
            label: "DISQUE"
        },
        {
            key: "meteo",
            label: "MÉTÉO"
        },
        {
            key: "maj",
            label: "MISES À JOUR"
        },
        {
            key: "music",
            label: "MUSIQUE"
        }
    ]
    function rowValue(key) {
        if (key === "music")
            return player ? {
                value: (player.trackTitle || "").toUpperCase() + (player.trackArtist ? " · " + player.trackArtist.toUpperCase() : ""),
                level: "ok"
            } : {
                value: "EN ATTENTE",
                level: "ok"
            };
        return values[key] || null;
    }

    readonly property string voiceFile: {
        const h = new Date().getHours();
        return Quickshell.shellDir + "/voix/" + root.voiceSet + "/" + (h < 5 ? "bonne-nuit" : h < 12 ? "bonjour" : h < 18 ? "apres-midi" : "bonsoir") + ".wav";
    }
    readonly property string greeting: {
        const h = new Date().getHours();
        return h < 5 ? "BONNE NUIT, PILOTE." : h < 12 ? "BONJOUR, PILOTE." : h < 18 ? "BON APRÈS-MIDI, PILOTE." : "BONSOIR, PILOTE.";
    }

    // ---------- Déroulé ----------
    property int shown: 0          // lignes affichées
    property bool closing: false
    readonly property bool allShown: shown >= rows.length
    Timer {
        interval: root.lineInterval
        repeat: true
        running: !root.allShown && !root.closing
        onTriggered: {
            root.shown += 1;
            root.play("tic");
        }
    }
    Timer {
        interval: root.holdAfter
        // On attend aussi la fin du rapport parlé, s'il y en a un.
        running: root.allShown && root.dataDone && !root.closing && !root.reportPending && !reportPlayer.running
        onTriggered: root.close()
    }
    Timer {
        interval: root.maxDuration
        running: true
        onTriggered: root.close()
    }
    // ---------- Rapport parlé ----------
    // Le texte est composé une fois tous les relevés arrivés, puis ElevenLabs le dit avec ta voix.
    property bool reportPending: false
    property string reportFile: ""
    property bool greetingDone: false
    Timer {
        id: greetingEnd
        interval: 2900            // durée du salut, avant de passer au rapport
        onTriggered: {
            root.greetingDone = true;
            root.playReport();
        }
    }
    function reportText() {
        const parts = ["Rapport."];
        for (const k of ["bat", "meteo", "maj", "disk"])
            if (values[k] && values[k].say)
                parts.push(values[k].say);
        if (player && player.trackTitle)
            parts.push("En écoute : " + player.trackTitle + (player.trackArtist ? ", de " + player.trackArtist : "") + ".");
        parts.push("Bon vol.");
        return parts.join(" ");
    }
    function reportClips() {
        const clips = ["rapport"];
        let alarm = false;
        for (const k of ["bat", "meteo", "maj", "disk"]) {
            const v = values[k];
            if (v && v.clip) {
                clips.push(v.clip);
                if (v.level !== "ok")
                    alarm = true;
            }
        }
        if (player)
            clips.push("musique");
        clips.push(alarm ? "fin" : "fin_vert");
        return clips;
    }
    onDataDoneChanged: {
        if (!dataDone || !sound || !voice || closing)
            return;
        if (spokenReport)
            speaker.command = ["python3", Quickshell.shellDir + "/speak.py", reportText()];
        else if (phraseReport)
            speaker.command = ["python3", Quickshell.shellDir + "/assemble.py", voiceSet].concat(reportClips());
        else
            return;
        reportPending = true;
        speaker.running = true;
    }
    Process {
        id: speaker
        stdout: StdioCollector {
            onStreamFinished: root.reportFile = text.trim()
        }
        onExited: {
            root.reportPending = false;
            root.playReport();
        }
    }
    function playReport() {
        if (reportFile === "" || !greetingDone || reportPlayer.running || closing || reportPlayed)
            return;
        reportPlayed = true;
        reportPlayer.command = ["pw-play", reportFile];
        reportPlayer.running = true;
    }
    property bool reportPlayed: false
    Process {
        id: reportPlayer
    }

    function close() {
        if (closing)
            return;
        closing = true;
        reportPlayer.running = false;   // un clic coupe aussi la voix
        play("fin");
        quitTimer.start();
    }
    Timer {
        id: quitTimer
        interval: 700
        onTriggered: Qt.quit()
    }

    // ---------- Sons ----------
    readonly property string soundDir: Quickshell.env("HOME") + "/.cache/pochette/sons"
    property bool soundsReady: false
    Process {
        running: root.sound
        command: ["python3", Quickshell.shellDir + "/sons.py", root.soundDir]
        onExited: {
            root.soundsReady = true;
            root.play("bip");
            voiceTimer.start();
        }
    }
    // La voix arrive juste après le bip d'ouverture, comme à la radio.
    Timer {
        id: voiceTimer
        onRunningChanged: if (!running) greetingEnd.start()
        interval: 420
        onTriggered: {
            if (root.sound && root.voice && !root.closing)
                Quickshell.execDetached(["pw-play", root.voiceFile]);
        }
    }
    function play(name) {
        if (sound && soundsReady)
            Quickshell.execDetached(["pw-play", soundDir + "/" + name + ".wav"]);
    }

    // ---------- Écran ----------
    PanelWindow {
        id: win
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pochette-briefing"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        Item {
            id: stage
            anchors.fill: parent
            opacity: 0
            Component.onCompleted: opacity = 1
            states: State {
                when: root.closing
                PropertyChanges {
                    target: stage
                    opacity: 0
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: 600
                    easing.type: Easing.InOutQuad
                }
            }

            Rectangle {
                anchors.fill: parent
                color: root.ink
            }
            Image {
                anchors.fill: parent
                source: root.photo
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: 0.32
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop {
                        position: 0
                        color: Qt.rgba(0.08, 0.07, 0.11, 0.55)
                    }
                    GradientStop {
                        position: 1
                        color: Qt.rgba(0.08, 0.07, 0.11, 0.9)
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }

            // --- Bandeaux haut et bas ---
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 34
                text: "▲  ACCÈS RESTREINT // SESSION OUVERTE  ▲"
                color: root.accent
                opacity: 0.75
                font.family: root.mono
                font.pixelSize: 12
                font.letterSpacing: 3
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 34
                text: root.allShown && root.dataDone ? "PRÊT AU DÉCOLLAGE · CLIC POUR FERMER" : "ACQUISITION DES RELEVÉS…"
                color: root.cream
                opacity: 0.5
                font.family: root.mono
                font.pixelSize: 11
                font.letterSpacing: 2.4
            }

            // --- Cadre central ---
            Item {
                id: panel
                anchors.centerIn: parent
                width: 680
                height: column.height + 72

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0.08, 0.07, 0.11, 0.72)
                    border.width: 1
                    border.color: Qt.rgba(1, 0.97, 0.94, 0.1)
                }
                Repeater {
                    model: 4
                    Item {
                        required property int index
                        readonly property bool atRight: index % 2 === 1
                        readonly property bool atBottom: index >= 2
                        x: atRight ? panel.width - width : 0
                        y: atBottom ? panel.height - height : 0
                        width: 22
                        height: 22
                        Rectangle {
                            x: parent.atRight ? parent.width - width : 0
                            y: parent.atBottom ? parent.height - height : 0
                            width: parent.width
                            height: 2
                            color: root.accent
                        }
                        Rectangle {
                            x: parent.atRight ? parent.width - width : 0
                            y: parent.atBottom ? parent.height - height : 0
                            width: 2
                            height: parent.height
                            color: root.accent
                        }
                    }
                }

                Column {
                    id: column
                    x: 40
                    y: 36
                    width: panel.width - 80
                    spacing: 10

                    Row {
                        width: parent.width
                        Text {
                            width: parent.width / 2
                            text: "BRIEFING DE MISSION"
                            color: root.accent
                            font.family: root.mono
                            font.pixelSize: 12
                            font.letterSpacing: 2.4
                        }
                        Text {
                            width: parent.width / 2
                            horizontalAlignment: Text.AlignRight
                            text: Qt.locale("fr_FR").toString(new Date(), "ddd d MMM").toUpperCase().replace(/\./g, "") + " · " + Qt.formatTime(new Date(), "HH:mm")
                            color: root.cream
                            opacity: 0.6
                            font.family: root.mono
                            font.pixelSize: 12
                            font.letterSpacing: 2.4
                        }
                    }
                    Item {
                        width: 1
                        height: 6
                    }
                    Text {
                        id: hello
                        text: root.greeting.substring(0, typed)
                        property int typed: 0
                        color: root.cream
                        font.family: root.mono
                        font.pixelSize: 34
                        font.weight: Font.Light
                        font.letterSpacing: 1
                        Timer {
                            interval: 45
                            repeat: true
                            running: hello.typed < root.greeting.length
                            onTriggered: hello.typed += 1
                        }
                    }
                    Item {
                        width: 1
                        height: 10
                    }

                    Repeater {
                        model: root.rows
                        Row {
                            id: line
                            required property var modelData
                            required property int index
                            readonly property var reading: root.rowValue(modelData.key)
                            visible: index < root.shown
                            width: column.width
                            spacing: 0
                            Text {
                                id: lbl
                                text: line.modelData.label + " "
                                color: root.cream
                                opacity: 0.6
                                font.family: root.mono
                                font.pixelSize: 14
                                font.letterSpacing: 1.6
                            }
                            // Points de conduite jusqu'à la valeur.
                            Text {
                                width: Math.max(0, line.width - lbl.width - val.width)
                                clip: true
                                text: ".".repeat(80)
                                color: root.muted
                                opacity: 0.35
                                font.family: root.mono
                                font.pixelSize: 14
                            }
                            Text {
                                id: val
                                text: " " + (line.reading ? line.reading.value : (blink.on ? "▮" : " "))
                                color: !line.reading ? root.accent : line.reading.level === "alert" ? root.alert : line.reading.level === "warn" ? root.warn : root.cream
                                font.family: root.mono
                                font.pixelSize: 14
                                font.letterSpacing: 1.2
                                font.weight: Font.Medium
                            }
                        }
                    }
                }
            }
        }
    }

    // Curseur clignotant des valeurs qui arrivent encore.
    QtObject {
        id: blink
        property bool on: true
    }
    Timer {
        interval: 420
        repeat: true
        running: !root.dataDone
        onTriggered: blink.on = !blink.on
    }
}
