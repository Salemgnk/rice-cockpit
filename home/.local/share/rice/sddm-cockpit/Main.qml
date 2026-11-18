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

    // ---------- Habillage militaire : mire de visée, graduations, bandeaux ----------
    // Groupe date-heure à la militaire : jour, heure, lettre du fuseau, mois, année (181205A NOV 26).
    function dtg(d) {
        const off = Math.round(-d.getTimezoneOffset() / 60);
        const letters = "ZABCDEFGHIKLM";
        const zone = off >= 0 ? letters[Math.min(off, 12)] : "NOPQRSTUVWXY"[Math.min(-off, 12) - 1];
        const months = ["JAN", "FEV", "MAR", "AVR", "MAI", "JUN", "JUL", "AOU", "SEP", "OCT", "NOV", "DEC"];
        return ui.two(d.getDate()) + ui.two(d.getHours()) + ui.two(d.getMinutes()) + zone + " " + months[d.getMonth()] + " " + ui.two(d.getFullYear() % 100);
    }

    Canvas {
        id: sight
        anchors.fill: parent
        onPaint: {
            const c = getContext("2d");
            c.reset();
            const u = ui.u;
            const cx = reticle.x + reticle.width / 2;
            const cy = reticle.y + reticle.height / 2;
            c.lineWidth = 1;
            // deux cercles de visée
            for (const [extra, alpha] of [[150, 0.14], [240, 0.08]]) {
                c.strokeStyle = Qt.rgba(1, 0.97, 0.94, alpha);
                c.beginPath();
                c.arc(cx, cy, reticle.height / 2 + extra * u, 0, 2 * Math.PI);
                c.stroke();
            }
            // croix interrompue par le viseur, avec des repères de distance
            const gap = reticle.width / 2 + 40 * u;
            c.strokeStyle = Qt.rgba(1, 0.97, 0.94, 0.12);
            c.beginPath();
            c.moveTo(60 * u, cy);
            c.lineTo(cx - gap, cy);
            c.moveTo(cx + gap, cy);
            c.lineTo(width - 60 * u, cy);
            c.moveTo(cx, 110 * u);
            c.lineTo(cx, reticle.y - 40 * u);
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
            for (let x = 0; x <= reticle.width; x += 20 * u) {
                const long = Math.round(x / (20 * u)) % 5 === 0;
                c.strokeStyle = Qt.rgba(1, 0.97, 0.94, long ? 0.36 : 0.18);
                c.beginPath();
                c.moveTo(reticle.x + x, reticle.y - (long ? 10 : 5) * u);
                c.lineTo(reticle.x + x, reticle.y - 1);
                c.moveTo(reticle.x + x, reticle.y + reticle.height + 1);
                c.lineTo(reticle.x + x, reticle.y + reticle.height + (long ? 10 : 5) * u);
                c.stroke();
            }
        }
        Connections {
            target: reticle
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
        height: Math.round(26 * ui.u)
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0.05, 0.04, 0.07, 0.78)
        }
        Rectangle {
            width: parent.width
            height: 1
            color: ui.accent
            opacity: 0.8
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: ui.accent
            opacity: 0.8
        }
        Text {
            anchors.centerIn: parent
            text: "ACCÈS RESTREINT  //  PERSONNEL AUTORISÉ UNIQUEMENT"
            color: ui.accent
            font.family: ui.mono
            font.weight: Font.Medium
            font.pixelSize: Math.round(12 * ui.u)
            font.letterSpacing: 3 * ui.u
        }
        Repeater {
            model: 2
            Canvas {
                required property int index
                x: index === 0 ? 40 * ui.u : parent.width - width - 40 * ui.u
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(210 * ui.u)
                height: Math.round(14 * ui.u)
                onPaint: {
                    const c = getContext("2d");
                    c.reset();
                    c.fillStyle = Qt.rgba(ui.accent.r, ui.accent.g, ui.accent.b, 0.85);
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
        y: Math.round(34 * ui.u)
    }
    Banner {
        y: parent.height - height - Math.round(34 * ui.u)
    }

    // ---------- Relevés ----------
    Column {
        x: 60 * ui.u
        y: 80 * ui.u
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
            text: "UNITÉ  " + sddm.hostName.toUpperCase()
        }
        Readout {
            text: "POSTE DE COMMANDEMENT"
            opacity: 0.45
        }
    }

    Column {
        anchors.right: parent.right
        anchors.rightMargin: 60 * ui.u
        y: 80 * ui.u
        spacing: 6 * ui.u
        Readout {
            anchors.right: parent.right
            text: ui.dtg(ui.now)
            opacity: 0.9
        }
        Action {
            anchors.right: parent.right
            text: "SESSION  " + ui.sessionName.toUpperCase() + "  ▸"
            onTriggered: ui.nextSession()
        }
    }

    Readout {
        x: 60 * ui.u
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 80 * ui.u
        text: "ENTRÉE  valider     TAB  changer de champ"
        opacity: 0.5
    }
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 60 * ui.u
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 80 * ui.u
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
                width: 44 * ui.u
                height: 44 * ui.u
                Rectangle {
                    x: parent.atRight ? parent.width - width : 0
                    y: parent.atBottom ? parent.height - height : 0
                    width: parent.width
                    height: Math.max(2, 2.5 * ui.u)
                    color: ui.cream
                    opacity: 0.85
                }
                Rectangle {
                    x: parent.atRight ? parent.width - width : 0
                    y: parent.atBottom ? parent.height - height : 0
                    width: Math.max(2, 2.5 * ui.u)
                    height: parent.height
                    color: ui.cream
                    opacity: 0.85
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
