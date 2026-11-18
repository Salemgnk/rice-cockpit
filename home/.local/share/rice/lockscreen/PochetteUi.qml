// Affichage de l'écran de verrouillage « Pochette » : horloge géante dans un viseur
// de cockpit, relevés en chasse fixe, invite de mot de passe façon terminal.
// La vérification du mot de passe reste celle de KDE (objet « authenticator »).
import QtQuick
import QtQuick.Effects
import org.kde.plasma.private.mpris as Mpris
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator

Item {
    id: ui

    // ---------- Réglages ----------
    readonly property url backdrop: "file:///home/scorpi777/Pictures/wallpaper-encre/653869.jpg"
    readonly property color ink: "#0d0b12"
    readonly property color cream: "#fff8ef"
    readonly property color accent: "#f0b98d"
    readonly property color alert: "#ff8fa3"
    readonly property string mono: "JetBrains Mono"
    readonly property string serif: "Fraunces"
    readonly property real u: Math.max(0.6, Math.min(width / 1920, height / 1080))   // échelle

    // ---------- État ----------
    // "idle" = attend le mot de passe, "busy" = vérification, "denied" = refusé
    property string phase: "idle"
    property bool noPassword: false     // session déverrouillable sans mot de passe
    property date now: new Date()
    property int lockedFor: 0           // secondes depuis le verrouillage

    function two(n) {
        return String(n).padStart(2, "0");
    }
    function submit() {
        if (noPassword) {
            Qt.quit();
            return;
        }
        if (phase !== "idle" || input.text === "")
            return;
        phase = "busy";
        authenticator.respond(input.text);
    }
    function wake() {
        if (Window.window)
            Window.window.requestActivate();
        input.forceActiveFocus();
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: {
            ui.now = new Date();
            ui.lockedFor += 1;
        }
    }

    // ---------- Authentification ----------
    Connections {
        target: authenticator
        function onFailed(kind) {
            if (kind != 0)      // lecteur d'empreinte et autres méthodes sans saisie
                return;
            ui.phase = "denied";
            shake.start();
            retry.restart();
        }
        function onSucceeded() {
            if (authenticator.hadPrompt)
                Qt.quit();
            else
                ui.noPassword = true;
        }
        function onPromptForSecretChanged() {
            ui.wake();
        }
    }
    // KDE impose un délai après un échec ; on relance ensuite une nouvelle tentative.
    Timer {
        id: retry
        interval: 3000
        onTriggered: {
            input.text = "";
            ui.phase = "idle";
            authenticator.startAuthenticating();
            ui.wake();
        }
    }
    Connections {
        target: root
        function onClearPassword() {
            input.text = "";
        }
        function onViewVisibleChanged() {
            if (root.viewVisible) {
                authenticator.startAuthenticating();
                ui.wake();
            }
        }
    }
    Component.onCompleted: {
        authenticator.startAuthenticating();
        wake();
    }

    KeyboardIndicator.KeyState {
        id: capsLock
        key: Qt.Key_CapsLock
    }

    // Toute frappe ou tout clic ramène la saisie dans le champ du mot de passe.
    focus: true
    Keys.onPressed: event => ui.wake()
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPressed: ui.wake()
    }

    // ---------- Fond ----------
    Rectangle {
        anchors.fill: parent
        color: ui.ink
    }
    Image {
        id: photo
        anchors.fill: parent
        source: ui.backdrop
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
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

    // ---------- Relevés dans les coins ----------
    component Readout: Text {
        color: ui.cream
        opacity: 0.66
        font.family: ui.mono
        font.pixelSize: Math.round(13 * ui.u)
        font.letterSpacing: 1.4 * ui.u
    }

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
                text: "SESSION VERROUILLÉE"
                opacity: 0.9
            }
        }
        Readout {
            text: "UTILISATEUR  " + kscreenlocker_userName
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
        Readout {
            anchors.right: parent.right
            text: "VERROU  T+" + ui.two(Math.floor(ui.lockedFor / 3600)) + ":" + ui.two(Math.floor(ui.lockedFor / 60) % 60) + ":" + ui.two(ui.lockedFor % 60)
        }
    }

    Readout {
        x: 44 * ui.u
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40 * ui.u
        text: ui.noPassword ? "ENTRÉE  déverrouiller" : "ENTRÉE  valider     ÉCHAP  effacer"
        opacity: 0.5
    }

    // ---------- Centre : l'horloge dans son viseur ----------
    Item {
        id: reticle
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.24
        width: clockRow.width + 150 * ui.u
        height: clockRow.height + dateLine.height + 70 * ui.u

        // Quatre équerres, comme un viseur tête haute.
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

    // ---------- Musique en cours : la seule ligne en Fraunces ----------
    Repeater {
        model: Mpris.MultiplexerModel {}
        Text {
            required property var model
            visible: (model.track || "") !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            y: reticle.y + reticle.height + 34 * ui.u
            width: Math.min(implicitWidth, ui.width * 0.6)
            text: "♪  " + model.track + (model.artist ? "  —  " + model.artist : "")
            color: ui.cream
            opacity: 0.9
            font.family: ui.serif
            font.italic: true
            font.pixelSize: Math.round(22 * ui.u)
            elide: Text.ElideRight
        }
    }

    // ---------- Invite de mot de passe ----------
    Column {
        id: promptBlock
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: parent.height * 0.14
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

        Text {
            text: kscreenlocker_userName + "@verrou:~$ unlock"
            color: ui.cream
            opacity: 0.5
            font.family: ui.mono
            font.pixelSize: Math.round(15 * ui.u)
        }

        Item {
            width: parent.width
            height: Math.round(34 * ui.u)

            Text {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                text: ui.noPassword ? "aucun mot de passe requis" : "mot de passe :"
                color: ui.accent
                font.family: ui.mono
                font.pixelSize: Math.round(18 * ui.u)
            }

            // Un bloc par caractère saisi, puis le curseur.
            Row {
                anchors.left: label.right
                anchors.leftMargin: 14 * ui.u
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5 * ui.u
                visible: !ui.noPassword
                Repeater {
                    model: Math.min(input.length, 28)
                    Rectangle {
                        width: 9 * ui.u
                        height: 20 * ui.u
                        color: ui.phase === "denied" ? ui.alert : ui.cream
                        opacity: ui.phase === "busy" ? 0.45 : 0.92
                    }
                }
                Rectangle {
                    width: 9 * ui.u
                    height: 20 * ui.u
                    color: ui.accent
                    visible: ui.phase === "idle"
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

            // Champ réel, invisible : c'est lui qui reçoit la frappe.
            TextInput {
                id: input
                width: 1
                height: 1
                opacity: 0
                focus: true
                echoMode: TextInput.Password
                enabled: ui.phase === "idle"
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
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
            text: ui.phase === "denied" ? "ACCÈS REFUSÉ" : ui.phase === "busy" ? "VÉRIFICATION…" : capsLock.locked ? "VERROUILLAGE DES MAJUSCULES ACTIVÉ" : ui.noPassword ? "APPUIE SUR ENTRÉE" : "AUTHENTIFICATION REQUISE"
            color: ui.phase === "denied" ? ui.alert : capsLock.locked && ui.phase === "idle" ? ui.accent : ui.cream
            opacity: ui.phase === "denied" || capsLock.locked ? 1 : 0.55
            font.family: ui.mono
            font.pixelSize: Math.round(12 * ui.u)
            font.letterSpacing: 2.4 * ui.u
        }
    }

    // Entrée valide aussi quand la session n'a pas de mot de passe.
    Keys.onReturnPressed: ui.submit()
    Keys.onEnterPressed: ui.submit()
}
