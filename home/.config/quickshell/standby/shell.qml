// Écran de veille « cockpit » : apparaît après quelques minutes sans activité, disparaît
// au moindre mouvement. Balayage radar, horloge géante, pochette du morceau.
// Lancé par le service systemd pochette-standby ; à la main : quickshell -c standby
//
// Il respecte les inhibitions : il ne surgit pas pendant une vidéo plein écran ni quand
// le pilote automatique de la barre est actif.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris

ShellRoot {
    id: root

    // --- Réglages ---
    readonly property int idleSeconds: 300        // minutes * 60 avant la veille (300 = 5 min)
    readonly property real backgroundDim: 0.82      // assombrissement du fond (0 à 1)
    readonly property url photo: "file://" + Quickshell.env("HOME") + "/Pictures/wallpaper-encre/143099.jpg"

    readonly property color ink: "#15121b"
    readonly property color cream: "#fff8ef"
    property color accent: "#f0b98d"
    readonly property string mono: "JetBrains Mono"
    readonly property string serif: "Fraunces"

    FontLoader {
        id: fraunces
        source: Quickshell.env("HOME") + "/.config/quickshell/lyrics/fonts/Fraunces-Italic.ttf"
    }

    // Accent du morceau, comme le reste du bureau.
    FileView {
        path: Quickshell.env("HOME") + "/.cache/pochette/accent"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const c = text().trim();
            if (/^#[0-9a-fA-F]{6}$/.test(c))
                root.accent = c;
        }
    }

    // --- Inactivité ---
    // On n'écoute pas les inhibitions d'inactivité : beaucoup de lecteurs audio en posent une,
    // ce qui empêcherait la veille dès qu'on écoute de la musique. On garde quand même la veille
    // à l'écart des vidéos et du pilote automatique : eux posent une inhibition d'ÉNERGIE
    // (PowerManagement), qu'on vérifie avant d'afficher.
    property bool idle: false
    IdleMonitor {
        id: idleMon
        enabled: true
        timeout: root.idleSeconds
        respectInhibitors: false
        onIsIdleChanged: {
            if (isIdle)
                inhibitQuery.running = true;   // on décide après avoir lu l'inhibition d'énergie
            else
                root.idle = false;
        }
    }
    Process {
        id: inhibitQuery
        command: ["qdbus6", "org.freedesktop.PowerManagement", "/org/freedesktop/PowerManagement/Inhibit", "org.freedesktop.PowerManagement.Inhibit.HasInhibit"]
        stdout: StdioCollector {
            onStreamFinished: root.idle = idleMon.isIdle && text.trim() !== "true"
        }
    }

    // --- Morceau en cours ---
    readonly property var player: {
        for (const p of Mpris.players.values)
            if (p.isPlaying)
                return p;
        return null;
    }
    readonly property string title: player ? (player.trackTitle || "") : ""
    readonly property string artist: player ? (player.trackArtist || "") : ""
    readonly property string artUrl: player ? (player.trackArtUrl || "") : ""

    // --- Horloge ---
    property var now: new Date()
    Timer {
        interval: 1000
        repeat: true
        running: root.idle
        onTriggered: root.now = new Date()
    }
    function two(n) {
        return String(n).padStart(2, "0");
    }

    PanelWindow {
        id: win
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pochette-standby"
        // Prend le clavier quand il est visible : une touche réveille et le reste part au bureau.
        WlrLayershell.keyboardFocus: root.idle ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        visible: stage.opacity > 0
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // Échelle pour s'adapter à la résolution.
        readonly property real u: Math.max(0.6, Math.min(width / 1920, height / 1080))

        Item {
            id: stage
            anchors.fill: parent
            opacity: root.idle ? 1 : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: 700
                    easing.type: Easing.InOutQuad
                }
            }

            // --- Fond : avion assombri ---
            Rectangle {
                anchors.fill: parent
                color: root.ink
            }
            Image {
                anchors.fill: parent
                source: root.photo
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: 1 - root.backgroundDim
            }
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.55)
            }

            // --- Balayage radar ---
            Item {
                id: radar
                width: Math.min(parent.width, parent.height) * 0.62
                height: width
                anchors.centerIn: parent
                opacity: 0.5

                property real sweep: 0
                NumberAnimation on sweep {
                    running: root.idle
                    from: 0
                    to: 360
                    duration: 4000
                    loops: Animation.Infinite
                }

                Canvas {
                    id: grid
                    anchors.fill: parent
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        const cx = width / 2;
                        const cy = height / 2;
                        const rmax = Math.min(cx, cy) - 2;
                        ctx.strokeStyle = root.accent;
                        ctx.globalAlpha = 0.35;
                        ctx.lineWidth = 1;
                        for (let i = 1; i <= 4; i++) {
                            ctx.beginPath();
                            ctx.arc(cx, cy, rmax * i / 4, 0, 2 * Math.PI);
                            ctx.stroke();
                        }
                        ctx.beginPath();
                        ctx.moveTo(cx - rmax, cy);
                        ctx.lineTo(cx + rmax, cy);
                        ctx.moveTo(cx, cy - rmax);
                        ctx.lineTo(cx, cy + rmax);
                        ctx.stroke();
                    }
                }
                // Rayon qui tourne.
                Rectangle {
                    x: parent.width / 2
                    y: parent.height / 2 - height / 2
                    width: parent.width / 2 - 2
                    height: 2
                    transformOrigin: Item.Left
                    rotation: radar.sweep
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop {
                            position: 0
                            color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.0)
                        }
                        GradientStop {
                            position: 1
                            color: root.accent
                        }
                    }
                }
            }

            // --- Bandeaux ---
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 46 * win.u
                text: "VEILLE // STANDBY"
                color: root.accent
                opacity: 0.7
                font.family: root.mono
                font.pixelSize: Math.round(13 * win.u)
                font.letterSpacing: 4 * win.u
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 46 * win.u
                text: "APPUYEZ SUR UNE TOUCHE POUR REPRENDRE"
                color: root.cream
                opacity: 0.45
                font.family: root.mono
                font.pixelSize: Math.round(11 * win.u)
                font.letterSpacing: 2.4 * win.u
            }

            // --- Horloge géante ---
            Column {
                anchors.centerIn: parent
                spacing: 6 * win.u

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 14 * win.u
                    Text {
                        id: big
                        text: Qt.formatTime(root.now, "HH:mm")
                        color: root.cream
                        font.family: root.mono
                        font.weight: Font.ExtraLight
                        font.pixelSize: Math.round(200 * win.u)
                        font.letterSpacing: -6 * win.u
                    }
                    Text {
                        anchors.baseline: big.baseline
                        text: root.two(root.now.getSeconds())
                        color: root.accent
                        font.family: root.mono
                        font.weight: Font.Light
                        font.pixelSize: Math.round(48 * win.u)
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.locale("fr_FR").toString(root.now, "dddd d MMMM").toUpperCase().replace(/\./g, "")
                    color: root.cream
                    opacity: 0.75
                    font.family: root.mono
                    font.pixelSize: Math.round(16 * win.u)
                    font.letterSpacing: 5 * win.u
                }
            }

            // --- Pochette + titre, en bas (si un morceau joue) ---
            Row {
                visible: root.title !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 120 * win.u
                spacing: 18 * win.u

                Item {
                    width: 64 * win.u
                    height: 64 * win.u
                    anchors.verticalCenter: parent.verticalCenter
                    Image {
                        id: cover
                        anchors.fill: parent
                        anchors.margins: 3
                        source: root.artUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 128
                        sourceSize.height: 128
                    }
                    // Équerres de viseur.
                    Repeater {
                        model: 4
                        Item {
                            required property int index
                            readonly property bool atRight: index % 2 === 1
                            readonly property bool atBottom: index >= 2
                            x: atRight ? parent.width - width : 0
                            y: atBottom ? parent.height - height : 0
                            width: 11 * win.u
                            height: 11 * win.u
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
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4 * win.u
                    Text {
                        text: "♪  " + root.title
                        color: root.cream
                        font.family: fraunces.name || root.serif
                        font.italic: true
                        font.pixelSize: Math.round(22 * win.u)
                    }
                    Text {
                        visible: root.artist !== ""
                        text: root.artist.toUpperCase()
                        color: root.cream
                        opacity: 0.55
                        font.family: root.mono
                        font.pixelSize: Math.round(11 * win.u)
                        font.letterSpacing: 2 * win.u
                    }
                }
            }

            // Une touche réveille tout de suite (le mouvement souris aussi, via l'IdleMonitor).
            Item {
                anchors.fill: parent
                focus: root.idle
                Keys.onPressed: root.idle = false
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onPositionChanged: root.idle = false
                onPressed: root.idle = false
            }
        }
    }
}
