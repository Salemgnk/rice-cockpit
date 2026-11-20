// Alerte d'intrusion de l'écran de verrouillage : après plusieurs mots de passe refusés de suite,
// l'écran clignote en rouge, affiche « UNAUTHORIZED ACCESS » et une alarme retentit.
//
// Purement visuel et sonore : la vérification du mot de passe n'est pas touchée.
// Chargé à part par PochetteUi.qml : si ce fichier ou le module audio pose problème,
// l'alerte ne s'affiche simplement pas et l'écran de verrouillage fonctionne comme avant.
import QtCore
import QtQuick
import QtMultimedia

Item {
    id: alarm

    // Donnés par PochetteUi.qml
    property real u: 1
    property string mono: "JetBrains Mono"
    property int failures: 0            // refus consécutifs

    // Réglages
    readonly property int threshold: 3          // refus avant l'alerte
    readonly property int duration: 9000        // ms d'alerte à chaque nouveau refus
    readonly property color red: "#ff3b4e"
    readonly property string soundDir: StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/.local/share/rice/lockscreen/sons/"

    property bool active: false
    onFailuresChanged: {
        if (failures >= threshold) {
            active = true;
            stopTimer.restart();
            siren.play();
            voiceDelay.restart();
        } else if (failures === 0) {
            active = false;
        }
    }
    Timer {
        id: stopTimer
        interval: alarm.duration
        onTriggered: alarm.active = false
    }
    Timer {
        id: voiceDelay
        interval: 900
        onTriggered: voice.play()
    }
    SoundEffect {
        id: siren
        source: alarm.soundDir + "sirene.wav"
        volume: 0.8
    }
    SoundEffect {
        id: voice
        source: alarm.soundDir + "intruder-alert.wav"
        volume: 1.0
    }

    visible: opacity > 0
    opacity: active ? 1 : 0
    Behavior on opacity {
        NumberAnimation {
            duration: 300
        }
    }

    // Voile rouge qui pulse sur tout l'écran.
    Rectangle {
        anchors.fill: parent
        color: alarm.red
        SequentialAnimation on opacity {
            running: alarm.active
            loops: Animation.Infinite
            NumberAnimation {
                from: 0.04
                to: 0.22
                duration: 420
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                from: 0.22
                to: 0.04
                duration: 420
                easing.type: Easing.InOutQuad
            }
        }
    }
    // Cadre rouge épais sur le pourtour.
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: Math.round(6 * alarm.u)
        border.color: alarm.red
    }

    // Bandeaux « UNAUTHORIZED ACCESS » en haut et en bas.
    Repeater {
        model: 2
        Rectangle {
            required property int index
            width: alarm.width
            height: Math.round(46 * alarm.u)
            y: index === 0 ? Math.round(alarm.height * 0.06) : alarm.height - height - Math.round(alarm.height * 0.06)
            color: Qt.rgba(1, 0.23, 0.31, 0.88)
            Text {
                anchors.centerIn: parent
                text: "⚠  UNAUTHORIZED ACCESS  ⚠  INTRUSION ATTEMPT " + String(alarm.failures).padStart(2, "0") + "  ⚠  UNAUTHORIZED ACCESS  ⚠"
                color: "#15121b"
                font.family: alarm.mono
                font.pixelSize: Math.round(18 * alarm.u)
                font.weight: Font.Bold
                font.letterSpacing: 4 * alarm.u
            }
        }
    }
}
