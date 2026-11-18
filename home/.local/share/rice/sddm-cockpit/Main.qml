// Écran de connexion « cockpit » pour SDDM, jumeau de l'écran de verrouillage.
import QtQuick
import QtQuick.Effects

Item {
    id: ui
    width: 1920
    height: 1080

    readonly property color ink: "#0d0b12"
    readonly property color cream: "#fff8ef"
    readonly property color accent: "#f0b98d"
    readonly property color alert: "#ff8fa3"
    readonly property string mono: "JetBrains Mono"
    readonly property real u: Math.max(0.6, Math.min(width / 1920, height / 1080))

    // "idle" = attend la saisie, "busy" = connexion en cours, "denied" = refusé
    property string phase: "idle"
    property date now: new Date()
    property int sessionIndex: sessionModel.lastIndex
    property string sessionName: ""
    readonly property string user: userInput.text

    function two(n) {
        return String(n).padStart(2, "0");
    }
    function submit() {
        if (phase === "busy" || user === "")
            return;
        phase = "busy";
        sddm.login(user, password.text, sessionIndex);
    }
    function nextSession() {
        if (sessionModel.rowCount() > 0)
            sessionIndex = (sessionIndex + 1) % sessionModel.rowCount();
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: ui.now = new Date()
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            ui.phase = "denied";
            password.text = "";
            shake.start();
            back.restart();
            password.forceActiveFocus();
        }
        function onLoginSucceeded() {
            ui.phase = "busy";
        }
    }
    Timer {
        id: back
        interval: 2500
        onTriggered: ui.phase = "idle"
    }

    // Nom de la session choisie (Plasma, etc.)
    Repeater {
        model: sessionModel
        Item {
            required property int index
            required property string name
            visible: false
            Component.onCompleted: if (index === ui.sessionIndex) ui.sessionName = name
            Connections {
                target: ui
                function onSessionIndexChanged() {
                    if (index === ui.sessionIndex)
                        ui.sessionName = name;
                }
            }
        }
    }

    // ---------- Fond ----------
    Rectangle {
        anchors.fill: parent
        color: ui.ink
    }
    Image {
        id: photo
        anchors.fill: parent
        source: config.background || "background.jpg"
        fillMode: Image.PreserveAspectCrop
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: photo
        visible: photo.status === Image.Ready
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 0.45
        blurMax: 48
        brightness: -0.12
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.rgba(0.05, 0.04, 0.07, 0.62)
            }
            GradientStop {
                position: 0.5
                color: Qt.rgba(0.05, 0.04, 0.07, 0.40)
            }
            GradientStop {
                position: 1
                color: Qt.rgba(0.05, 0.04, 0.07, 0.72)
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        onPressed: (ui.user === "" ? userInput : password).forceActiveFocus()
    }

    component Readout: Text {
        color: ui.cream
        opacity: 0.66
        font.family: ui.mono
        font.pixelSize: Math.round(13 * ui.u)
        font.letterSpacing: 1.4 * ui.u
    }
    component Action: Readout {
        id: action
        signal triggered()
        opacity: actionArea.containsMouse ? 1 : 0.55
        color: actionArea.containsMouse ? ui.accent : ui.cream
        MouseArea {
            id: actionArea
            anchors.fill: parent
            anchors.margins: -8
            hoverEnabled: true
            onClicked: action.triggered()
        }
    }

    // ---------- Relevés ----------
    Column {
        x: 44 * ui.u
        y: 40 * ui.u
        spacing: 6 * ui.u
        Row {
            spacing: 10 * ui.u
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 8 * ui.u
                height: width
                radius: width / 2
                color: ui.phase === "denied" ? ui.alert : ui.accent
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    NumberAnimation {
                        to: 0.25
                        duration: 900
                    }
                    NumberAnimation {
                        to: 1
                        duration: 900
                    }
                }
            }
            Readout {
                text: "SYSTÈME PRÊT"
                opacity: 0.9
            }
        }
        Readout {
            text: "MACHINE  " + sddm.hostName
        }
    }

    Column {
        anchors.right: parent.right
        anchors.rightMargin: 44 * ui.u
        y: 40 * ui.u
        spacing: 6 * ui.u
        Readout {
            anchors.right: parent.right
            text: Qt.formatDate(ui.now, "yyyy-MM-dd")
            opacity: 0.9
        }
        Action {
            anchors.right: parent.right
            text: "SESSION  " + ui.sessionName.toUpperCase() + "  ▸"
            onTriggered: ui.nextSession()
        }
    }

    Readout {
        x: 44 * ui.u
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40 * ui.u
        text: "ENTRÉE  valider     TAB  changer de champ"
        opacity: 0.5
    }
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 44 * ui.u
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40 * ui.u
        spacing: 34 * ui.u
        Action {
            visible: sddm.canSuspend
            text: "VEILLE"
            onTriggered: sddm.suspend()
        }
        Action {
            visible: sddm.canReboot
            text: "REDÉMARRER"
            onTriggered: sddm.reboot()
        }
        Action {
            visible: sddm.canPowerOff
            text: "ÉTEINDRE"
            onTriggered: sddm.powerOff()
        }
    }

    // ---------- Horloge dans son viseur ----------
    Item {
        id: reticle
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.24
        width: clockRow.width + 150 * ui.u
        height: clockRow.height + dateLine.height + 70 * ui.u

        Repeater {
            model: 4
            Item {
                required property int index
                readonly property bool atRight: index % 2 === 1
                readonly property bool atBottom: index >= 2
                x: atRight ? reticle.width - width : 0
                y: atBottom ? reticle.height - height : 0
                width: 34 * ui.u
                height: 34 * ui.u
                Rectangle {
                    x: parent.atRight ? parent.width - width : 0
                    y: parent.atBottom ? parent.height - height : 0
                    width: parent.width
                    height: Math.max(1, 1.5 * ui.u)
                    color: ui.cream
                    opacity: 0.55
                }
                Rectangle {
                    x: parent.atRight ? parent.width - width : 0
                    y: parent.atBottom ? parent.height - height : 0
                    width: Math.max(1, 1.5 * ui.u)
                    height: parent.height
                    color: ui.cream
                    opacity: 0.55
                }
            }
        }

        Row {
            id: clockRow
            anchors.horizontalCenter: parent.horizontalCenter
            y: 22 * ui.u
            spacing: 14 * ui.u
            Text {
                id: bigClock
                text: Qt.formatTime(ui.now, "HH:mm")
                color: ui.cream
                font.family: ui.mono
                font.weight: Font.ExtraLight
                font.pixelSize: Math.round(230 * ui.u)
                font.letterSpacing: -6 * ui.u
            }
            Text {
                anchors.baseline: bigClock.baseline
                text: ui.two(ui.now.getSeconds())
                color: ui.accent
                font.family: ui.mono
                font.weight: Font.Light
                font.pixelSize: Math.round(54 * ui.u)
            }
        }
        Text {
            id: dateLine
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: clockRow.bottom
            anchors.topMargin: -8 * ui.u
            text: Qt.locale("fr_FR").toString(ui.now, "dddd d MMMM yyyy").toUpperCase()
            color: ui.cream
            opacity: 0.8
            font.family: ui.mono
            font.pixelSize: Math.round(17 * ui.u)
            font.letterSpacing: 5 * ui.u
        }
    }

    // ---------- Invite de connexion ----------
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: parent.height * 0.13
        width: Math.round(560 * ui.u)
        spacing: 10 * ui.u

        transform: Translate {
            id: shift
        }
        SequentialAnimation {
            id: shake
            NumberAnimation {
                target: shift
                property: "x"
                to: -14
                duration: 50
            }
            NumberAnimation {
                target: shift
                property: "x"
                to: 14
                duration: 90
            }
            NumberAnimation {
                target: shift
                property: "x"
                to: -8
                duration: 80
            }
            NumberAnimation {
                target: shift
                property: "x"
                to: 0
                duration: 70
            }
        }

        // Ligne 1 : l'utilisateur (modifiable, Tab pour passer au mot de passe)
        Item {
            width: parent.width
            height: Math.round(30 * ui.u)
            Text {
                id: userLabel
                anchors.verticalCenter: parent.verticalCenter
                text: "utilisateur  :"
                color: ui.cream
                opacity: 0.55
                font.family: ui.mono
                font.pixelSize: Math.round(18 * ui.u)
            }
            TextInput {
                id: userInput
                anchors.left: userLabel.right
                anchors.leftMargin: 14 * ui.u
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: userModel.lastUser
                color: ui.cream
                selectionColor: ui.accent
                selectedTextColor: ui.ink
                font.family: ui.mono
                font.pixelSize: Math.round(18 * ui.u)
                clip: true
                KeyNavigation.tab: password
                KeyNavigation.backtab: password
                onAccepted: password.forceActiveFocus()
            }
        }

        // Ligne 2 : le mot de passe, un bloc par caractère
        Item {
            width: parent.width
            height: Math.round(34 * ui.u)
            Text {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                text: "mot de passe :"
                color: ui.accent
                font.family: ui.mono
                font.pixelSize: Math.round(18 * ui.u)
            }
            Row {
                anchors.left: label.right
                anchors.leftMargin: 14 * ui.u
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5 * ui.u
                Repeater {
                    model: Math.min(password.length, 28)
                    Rectangle {
                        width: 9 * ui.u
                        height: 20 * ui.u
                        color: ui.cream
                        opacity: ui.phase === "busy" ? 0.45 : 0.92
                    }
                }
                Rectangle {
                    width: 9 * ui.u
                    height: 20 * ui.u
                    color: ui.accent
                    visible: password.activeFocus && ui.phase !== "busy"
                    SequentialAnimation on opacity {
                        loops: Animation.Infinite
                        NumberAnimation {
                            to: 0
                            duration: 0
                        }
                        PauseAnimation {
                            duration: 520
                        }
                        NumberAnimation {
                            to: 1
                            duration: 0
                        }
                        PauseAnimation {
                            duration: 520
                        }
                    }
                }
            }
            TextInput {
                id: password
                width: 1
                height: 1
                opacity: 0
                focus: true
                echoMode: TextInput.Password
                KeyNavigation.tab: userInput
                KeyNavigation.backtab: userInput
                onAccepted: ui.submit()
                Keys.onEscapePressed: text = ""
            }
        }

        Rectangle {
            width: parent.width
            height: Math.max(1, 1.5 * ui.u)
            color: ui.phase === "denied" ? ui.alert : ui.cream
            opacity: ui.phase === "denied" ? 0.9 : 0.4
        }

        Text {
            text: ui.phase === "denied" ? "ACCÈS REFUSÉ" : ui.phase === "busy" ? "OUVERTURE DE LA SESSION…" : keyboard.capsLock ? "VERROUILLAGE DES MAJUSCULES ACTIVÉ" : "AUTHENTIFICATION REQUISE"
            color: ui.phase === "denied" ? ui.alert : keyboard.capsLock && ui.phase === "idle" ? ui.accent : ui.cream
            opacity: ui.phase === "denied" || keyboard.capsLock ? 1 : 0.55
            font.family: ui.mono
            font.pixelSize: Math.round(12 * ui.u)
            font.letterSpacing: 2.4 * ui.u
        }
    }

    Component.onCompleted: (userModel.lastUser === "" ? userInput : password).forceActiveFocus()
}
