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
    readonly property url backdrop: "file:///home/scorpi777/Pictures/wallpaper-encre/143099.jpg"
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
    property bool lost: false           // la dernière vérification n'a jamais reçu de réponse
    property bool resent: false         // le mot de passe a déjà été renvoyé une fois
    // La vérification de KDE (PAM) n'est ouverte qu'à la première frappe ou au premier clic, comme sur l'écran
    // d'origine. L'ouvrir dès le verrouillage la laissait en attente pendant la veille : KDE l'interrompt au
    // réveil, ce que le système compte comme un mot de passe faux (trois de suite = compte bloqué dix minutes).
    property bool engaged: false        // une vérification a été ouverte pour cette saisie
    property bool prompted: false       // KDE attend le mot de passe
    property bool queued: false         // (inutilisé désormais)
    property bool pending: false        // on a validé, on attend que KDE demande le mot de passe
    property double tick: Date.now()
    // Ce que le système dit pendant la vérification (compte bloqué après trop d'échecs, etc.)
    property bool blocked: false
    property int blockFails: 0
    property int blockMinutes: -1
    property string notice: ""
    readonly property string statusText: {
        if (blocked)
            return "COMPTE BLOQUÉ" + (blockFails > 0 ? " APRÈS " + blockFails + " ÉCHECS" : "")
                + (blockMinutes > 0 ? " — ENCORE " + blockMinutes + " MIN" : blockMinutes === 0 ? " — MOINS D'UNE MINUTE" : "")
                + (phase === "busy" ? "" : " · LE MOT DE PASSE SERA REFUSÉ D'ICI LÀ");
        if (phase === "denied")
            return "ACCÈS REFUSÉ" + (notice ? " — " + notice : "");
        if (phase === "busy")
            return "VÉRIFICATION…";
        if (lost)
            return "PAS DE RÉPONSE — RETAPE TON MOT DE PASSE";
        if (notice)
            return notice;
        if (capsLock.locked)
            return "VERROUILLAGE DES MAJUSCULES ACTIVÉ";
        return noPassword ? "APPUIE SUR ENTRÉE" : "AUTHENTIFICATION REQUISE";
    }
    // Messages du système : « The account is locked due to 3 failed logins. » puis « (9 minutes left to unlock) »,
    // en anglais ou en français selon la machine. On en tire les nombres ; tout autre message est affiché tel quel.
    function note(message) {
        const msg = (message || "").trim();
        if (msg === "")
            return;
        const minutes = msg.match(/(\d+)\s*minute/i);
        const count = msg.match(/(\d+)/);
        if (minutes) {
            blockMinutes = parseInt(minutes[1]);
            blocked = true;
        } else if (/lock|verrou|bloqu/i.test(msg)) {
            blockFails = count ? parseInt(count[1]) : 0;
            if (blockMinutes < 0)
                blockMinutes = -1;
            blocked = true;
        } else {
            notice = msg.toUpperCase();
        }
    }
    function forget() {
        blocked = false;
        blockFails = 0;
        blockMinutes = -1;
        notice = "";
    }
    property bool noPassword: false     // session déverrouillable sans mot de passe
    property int failures: 0            // mots de passe refusés de suite (alerte d'intrusion)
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
        lost = false;
        if (prompted) {
            send();
        } else {                // KDE n'attend pas encore : on ouvre la vérification, et on ne répondra
            pending = true;     // QUE lorsqu'il demandera le mot de passe (onPromptForSecretChanged).
            authenticator.startAuthenticating();
        }
    }
    function send() {
        pending = false;
        prompted = false;      // la question est consommée : on ne répondra pas deux fois
        authenticator.respond(input.text);
        watchdog.restart();    // seulement pour débloquer l'affichage, jamais pour renvoyer
    }
    // On n'ouvre plus la vérification à l'avance : laissée en attente pendant la veille, KDE
    // l'interrompt au réveil et le système la compte comme un mot de passe faux. On ouvre
    // seulement au moment de valider.
    function engage() {}
    // Revient à la saisie, quoi qu'il arrive : on ne reste jamais coincé sur « VÉRIFICATION… ».
    function reset(wasLost) {
        watchdog.stop();
        input.text = "";
        lost = wasLost;
        pending = false;
        prompted = false;
        phase = "idle";
        wake();                // on ne rouvre pas : la prochaine saisie ouvrira la vérification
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
            // Saut d'horloge = sortie de veille : KDE a pu interrompre la vérification, on ne suppose plus rien.
            const t = Date.now();
            if (t - ui.tick > 5000) {
                // Sortie de veille : KDE a interrompu toute vérification en cours.
                ui.prompted = false;
                if (ui.phase === "busy")
                    ui.reset(false);
            }
            ui.tick = t;
        }
    }

    // ---------- Authentification ----------
    Connections {
        target: authenticator
        function onFailed(kind) {
            if (kind != 0)      // lecteur d'empreinte et autres méthodes sans saisie
                return;
            watchdog.stop();
            ui.prompted = false;
            // Un échec qui n'est pas la réponse à une saisie (veille interrompue, etc.) :
            // on l'ignore, on ne l'affiche pas comme « ACCÈS REFUSÉ » et on ne le compte pas.
            if (ui.phase !== "busy") {
                ui.pending = false;
                return;
            }
            ui.pending = false;
            ui.failures += 1;   // pour l'alerte d'intrusion : seulement de vrais refus
            ui.phase = "denied";
            shake.start();
            retry.restart();
        }
        function onSucceeded() {
            watchdog.stop();
            if (authenticator.hadPrompt)
                Qt.quit();
            else
                ui.noPassword = true;
        }
        function onInfoMessageChanged() {
            ui.note(authenticator.infoMessage);
        }
        function onErrorMessageChanged() {
            ui.note(authenticator.errorMessage);
        }
        function onPromptForSecretChanged() {
            ui.prompted = true;
            if (ui.phase === "busy" && ui.pending)
                ui.send();
            ui.wake();
        }
    }
    // Garde-fou : après une sortie de veille, il arrive que KDE n'attende plus de réponse et que le mot de passe
    // parte dans le vide (ni succès ni refus). Sans réponse au bout de 5 s, on relance la vérification et on
    // renvoie le mot de passe une fois ; si rien ne revient encore, on rend la main pour une nouvelle saisie.
    // Si aucune réponse (ni succès ni refus) n'arrive, on rend la main pour une nouvelle saisie.
    // On ne renvoie JAMAIS le mot de passe tout seul : c'est ce renvoi à l'aveugle qui faisait
    // compter de faux échecs et bloquait le compte dix minutes.
    Timer {
        id: watchdog
        interval: 10000
        onTriggered: if (ui.phase === "busy") ui.reset(true)
    }
    // KDE impose un délai après un échec ; on relance ensuite une nouvelle tentative.
    Timer {
        id: retry
        interval: 3000
        onTriggered: {
            input.text = "";
            ui.phase = "idle";
            ui.forget();        // la prochaine saisie ouvrira une nouvelle vérification
            ui.wake();
        }
    }
    Connections {
        target: root
        function onClearPassword() {
            input.text = "";
        }
        function onViewVisibleChanged() {
            if (root.viewVisible)
                ui.wake();
        }
    }
    Component.onCompleted: {
        wake();
    }

    KeyboardIndicator.KeyState {
        id: capsLock
        key: Qt.Key_CapsLock
    }

    // Toute frappe ou tout clic ramène la saisie dans le champ du mot de passe.
    focus: true
    Keys.onPressed: event => { ui.engage(); ui.wake(); }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPressed: { ui.engage(); ui.wake(); }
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

    // ---------- Habillage militaire : mire de visée, graduations, bandeaux ----------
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

    // ---------- Relevés dans les coins ----------
    component Readout: Text {
        color: ui.cream
        opacity: 0.66
        font.family: ui.mono
        font.pixelSize: Math.round(13 * ui.u)
        font.letterSpacing: 1.4 * ui.u
    }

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
                text: "SESSION VERROUILLÉE"
                opacity: 0.9
            }
        }
        Readout {
            text: "OPÉRATEUR  " + kscreenlocker_userName.toUpperCase()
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
            text: Qt.locale("fr_FR").toString(ui.now, "ddd d MMM yyyy").toUpperCase().replace(/\./g, "")
            opacity: 0.9
        }
        Readout {
            anchors.right: parent.right
            text: "VERROU  T+" + ui.two(Math.floor(ui.lockedFor / 3600)) + ":" + ui.two(Math.floor(ui.lockedFor / 60) % 60) + ":" + ui.two(ui.lockedFor % 60)
        }
    }

    Readout {
        x: 60 * ui.u
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 80 * ui.u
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

    // ---------- Paroles du morceau, sous son titre ----------
    // Chargées à part : une erreur dans Paroles.qml laisse cet emplacement vide, sans
    // toucher au reste de l'écran.
    Loader {
        anchors.horizontalCenter: parent.horizontalCenter
        y: reticle.y + reticle.height + 78 * ui.u
        width: ui.width * 0.6
        source: "Paroles.qml"
        onLoaded: {
            item.u = Qt.binding(() => ui.u);
            item.cream = Qt.binding(() => ui.cream);
            item.accent = Qt.binding(() => ui.accent);
            item.serif = Qt.binding(() => ui.serif);
        }
        onStatusChanged: {
            if (status === Loader.Error)
                console.warn("verrouillage : Paroles.qml n'a pas pu être chargé, l'écran s'en passe");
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
                onTextEdited: { ui.lost = false; ui.engage(); }
            }
        }

        Rectangle {
            width: parent.width
            height: Math.max(1, 1.5 * ui.u)
            color: ui.phase === "denied" ? ui.alert : ui.cream
            opacity: ui.phase === "denied" ? 0.9 : 0.4
        }

        Text {
            text: ui.statusText
            color: ui.phase === "denied" || ui.blocked ? ui.alert : (capsLock.locked || ui.lost || ui.notice) && ui.phase === "idle" ? ui.accent : ui.cream
            opacity: ui.phase === "denied" || ui.blocked || capsLock.locked || ui.lost || ui.notice ? 1 : 0.55
            width: parent.width
            wrapMode: Text.WordWrap
            font.family: ui.mono
            font.pixelSize: Math.round(12 * ui.u)
            font.letterSpacing: 2.4 * ui.u
        }
    }

    // Échap pendant une vérification qui traîne : retour immédiat à la saisie (le champ, désactivé, ne reçoit rien).
    Keys.onEscapePressed: {
        if (ui.phase === "busy")
            ui.reset(false);
    }
    // ---------- Alerte d'intrusion, par-dessus tout ----------
    // Chargée à part, comme les paroles : une erreur dans Intrusion.qml (ou un module audio
    // absent) la désactive simplement, sans toucher à la saisie du mot de passe.
    Loader {
        anchors.fill: parent
        z: 50
        source: "Intrusion.qml"
        onLoaded: {
            item.u = Qt.binding(() => ui.u);
            item.mono = Qt.binding(() => ui.mono);
            item.failures = Qt.binding(() => ui.failures);
        }
        onStatusChanged: {
            if (status === Loader.Error)
                console.warn("verrouillage : Intrusion.qml n'a pas pu être chargé, l'écran s'en passe");
        }
    }

    // Entrée valide aussi quand la session n'a pas de mot de passe.
    Keys.onReturnPressed: ui.submit()
    Keys.onEnterPressed: ui.submit()
}
