// Écran de chargement « cockpit », affiché entre le mot de passe et le bureau.
// Plasma fait avancer « stage » de 1 à 6 pendant le démarrage de la session.
import QtQuick

Rectangle {
    id: root
    color: "#0d0b12"

    property int stage

    readonly property color cream: "#fff8ef"
    readonly property color accent: "#f0b98d"
    readonly property string mono: "JetBrains Mono"
    readonly property real u: Math.max(0.6, Math.min(width / 1920, height / 1080))
    // Étapes réelles du démarrage de la session Plasma.
    readonly property var steps: ["réglages du système", "gestionnaire de session", "gestionnaire de fenêtres", "bureau", "services"]

    // ---------- Fond : la même photo que le démarrage et le verrouillage, assombrie ----------
    Image {
        anchors.fill: parent
        source: "file://" + Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "").replace(/\/\.local\/.*$/, "") + "/Pictures/wallpaper-encre/143099.jpg"
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        opacity: 0.42
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.rgba(0.05, 0.04, 0.07, 0.55)
            }
            GradientStop {
                position: 0.5
                color: Qt.rgba(0.05, 0.04, 0.07, 0.25)
            }
            GradientStop {
                position: 1
                color: Qt.rgba(0.05, 0.04, 0.07, 0.65)
            }
        }
    }

    // ---------- Habillage militaire : mire de visée, graduations, bandeaux ----------
    Canvas {
        id: sight
        anchors.fill: parent
        onPaint: {
            const c = getContext("2d");
            c.reset();
            const u = root.u;
            const cx = frame.x + frame.width / 2;
            const cy = frame.y + frame.height / 2;
            c.lineWidth = 1;
            // deux cercles de visée
            for (const [extra, alpha] of [[150, 0.14], [240, 0.08]]) {
                c.strokeStyle = Qt.rgba(1, 0.97, 0.94, alpha);
                c.beginPath();
                c.arc(cx, cy, frame.height / 2 + extra * u, 0, 2 * Math.PI);
                c.stroke();
            }
            // croix interrompue par le viseur, avec des repères de distance
            const gap = frame.width / 2 + 40 * u;
            c.strokeStyle = Qt.rgba(1, 0.97, 0.94, 0.12);
            c.beginPath();
            c.moveTo(60 * u, cy);
            c.lineTo(cx - gap, cy);
            c.moveTo(cx + gap, cy);
            c.lineTo(width - 60 * u, cy);
            c.moveTo(cx, 110 * u);
            c.lineTo(cx, frame.y - 40 * u);
            c.stroke();
            c.strokeStyle = Qt.rgba(1, 0.97, 0.94, 0.28);
            c.beginPath();
            for (let i = 1; i <= 8; i++) {
                const h = (i % 4 === 0 ? 7 : 4) * u;
                for (const side of [-1, 1]) {
                    const x = cx + side * (gap + i * 46 * u);
                    if (x > 70 * u && x < width - 70 * u) {
                        c.moveTo(x, cy - h);
                        c.lineTo(x, cy + h);
                    }
                }
            }
            c.stroke();
            // graduations le long du bord haut et du bord bas du viseur
            for (let x = 0; x <= frame.width; x += 20 * u) {
                const long = Math.round(x / (20 * u)) % 5 === 0;
                c.strokeStyle = Qt.rgba(1, 0.97, 0.94, long ? 0.36 : 0.18);
                c.beginPath();
                c.moveTo(frame.x + x, frame.y - (long ? 10 : 5) * u);
                c.lineTo(frame.x + x, frame.y - 1);
                c.moveTo(frame.x + x, frame.y + frame.height + 1);
                c.lineTo(frame.x + x, frame.y + frame.height + (long ? 10 : 5) * u);
                c.stroke();
            }
        }
        Connections {
            target: frame
            function onWidthChanged() { sight.requestPaint(); }
            function onHeightChanged() { sight.requestPaint(); }
            function onXChanged() { sight.requestPaint(); }
            function onYChanged() { sight.requestPaint(); }
        }
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
    }

    // Bandeau de classification, bordé de bandes obliques de signalisation.
    component Banner: Item {
        width: parent.width
        height: Math.round(26 * root.u)
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0.05, 0.04, 0.07, 0.78)
        }
        Rectangle {
            width: parent.width
            height: 1
            color: root.accent
            opacity: 0.8
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: root.accent
            opacity: 0.8
        }
        Text {
            anchors.centerIn: parent
            text: "ACCÈS RESTREINT  //  PERSONNEL AUTORISÉ UNIQUEMENT"
            color: root.accent
            font.family: root.mono
            font.weight: Font.Medium
            font.pixelSize: Math.round(12 * root.u)
            font.letterSpacing: 3 * root.u
        }
        Repeater {
            model: 2
            Canvas {
                required property int index
                x: index === 0 ? 40 * root.u : parent.width - width - 40 * root.u
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(210 * root.u)
                height: Math.round(14 * root.u)
                onPaint: {
                    const c = getContext("2d");
                    c.reset();
                    c.fillStyle = Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.85);
                    for (let x = -height; x < width + height; x += height * 2) {
                        c.beginPath();
                        c.moveTo(x, height);
                        c.lineTo(x + height, 0);
                        c.lineTo(x + height * 2, 0);
                        c.lineTo(x + height, height);
                        c.closePath();
                        c.fill();
                    }
                }
            }
        }
    }
    Banner {
        y: Math.round(34 * root.u)
    }
    Banner {
        y: parent.height - height - Math.round(34 * root.u)
    }

    Item {
        id: frame
        anchors.centerIn: parent
        width: 620 * root.u
        height: 300 * root.u

        Rectangle {
            anchors.fill: parent
            anchors.margins: 12 * root.u
            color: Qt.rgba(0.05, 0.04, 0.07, 0.6)
        }

        // Équerres de viseur
        Repeater {
            model: 4
            Item {
                required property int index
                readonly property bool atRight: index % 2 === 1
                readonly property bool atBottom: index >= 2
                x: atRight ? frame.width - width : 0
                y: atBottom ? frame.height - height : 0
                width: 44 * root.u
                height: 44 * root.u
                Rectangle {
                    x: parent.atRight ? parent.width - width : 0
                    y: parent.atBottom ? parent.height - height : 0
                    width: parent.width
                    height: Math.max(2, 2.5 * root.u)
                    color: root.cream
                    opacity: 0.85
                }
                Rectangle {
                    x: parent.atRight ? parent.width - width : 0
                    y: parent.atBottom ? parent.height - height : 0
                    width: Math.max(2, 2.5 * root.u)
                    height: parent.height
                    color: root.cream
                    opacity: 0.85
                }
            }
        }

        Column {
            anchors.centerIn: parent
            width: parent.width - 120 * root.u
            spacing: 14 * root.u

            Row {
                spacing: 10 * root.u
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8 * root.u
                    height: width
                    radius: width / 2
                    color: root.accent
                    SequentialAnimation on opacity {
                        loops: Animation.Infinite
                        NumberAnimation {
                            to: 0.25
                            duration: 700
                        }
                        NumberAnimation {
                            to: 1
                            duration: 700
                        }
                    }
                }
                Text {
                    text: root.stage >= 6 ? "POSTE OPÉRATIONNEL" : "OUVERTURE DE LA SESSION"
                    color: root.cream
                    opacity: 0.9
                    font.family: root.mono
                    font.pixelSize: Math.round(15 * root.u)
                    font.letterSpacing: 3 * root.u
                }
            }

            Column {
                width: parent.width
                spacing: 5 * root.u
                Repeater {
                    model: root.steps
                    Row {
                        required property string modelData
                        required property int index
                        readonly property bool done: root.stage > index + 1
                        readonly property bool running: root.stage === index + 1
                        spacing: 12 * root.u
                        opacity: done ? 0.75 : (running ? 1 : 0.22)
                        Behavior on opacity {
                            NumberAnimation {
                                duration: 200
                            }
                        }
                        Text {
                            text: parent.done ? "[ OK ]" : (parent.running ? "[ .. ]" : "[    ]")
                            color: parent.done || parent.running ? root.accent : root.cream
                            font.family: root.mono
                            font.pixelSize: Math.round(14 * root.u)
                        }
                        Text {
                            text: parent.modelData
                            color: root.cream
                            font.family: root.mono
                            font.pixelSize: Math.round(14 * root.u)
                        }
                    }
                }
            }

            // Barre d'avancement
            Item {
                width: parent.width
                height: 3 * root.u
                Rectangle {
                    anchors.fill: parent
                    color: root.cream
                    opacity: 0.16
                }
                Rectangle {
                    height: parent.height
                    width: parent.width * Math.min(1, Math.max(0, root.stage) / 6)
                    color: root.accent
                    Behavior on width {
                        NumberAnimation {
                            duration: 350
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }
    }
}
