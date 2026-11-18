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

    Item {
        id: frame
        anchors.centerIn: parent
        width: 620 * root.u
        height: 300 * root.u

        // Équerres de viseur
        Repeater {
            model: 4
            Item {
                required property int index
                readonly property bool atRight: index % 2 === 1
                readonly property bool atBottom: index >= 2
                x: atRight ? frame.width - width : 0
                y: atBottom ? frame.height - height : 0
                width: 34 * root.u
                height: 34 * root.u
                Rectangle {
                    x: parent.atRight ? parent.width - width : 0
                    y: parent.atBottom ? parent.height - height : 0
                    width: parent.width
                    height: Math.max(1, 1.5 * root.u)
                    color: root.cream
                    opacity: 0.55
                }
                Rectangle {
                    x: parent.atRight ? parent.width - width : 0
                    y: parent.atBottom ? parent.height - height : 0
                    width: Math.max(1, 1.5 * root.u)
                    height: parent.height
                    color: root.cream
                    opacity: 0.55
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
                    text: root.stage >= 6 ? "SYSTÈME PRÊT" : "OUVERTURE DE LA SESSION"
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
