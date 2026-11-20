import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower

// Barre du haut — style cockpit : relevés en chasse fixe, équerres de viseur.
// Règle : la machine parle en chasse fixe, la musique en Fraunces.
// Lancer : quickshell -c bar -d      Arrêter : quickshell kill -c bar
ShellRoot {
    id: root

    // ---------- Réglages ----------
    readonly property int barHeight: 38
    // La barre occupe tout le haut de l'écran, collée aux bords, sans arrondi.
    // Pour une barre flottante : barGap 8, topGap 3, radius 5.
    readonly property int barGap: 0              // écart de la barre avec les bords gauche et droit
    readonly property int topGap: 0              // écart avec le haut de l'écran
    readonly property int radius: 0
    readonly property int gap: 8                 // écart des panneaux et des bulles avec les bords de l'écran
    readonly property int panelRadius: 7
    readonly property color ink: "#15121b"
    readonly property real inkOpacity: 0.78
    readonly property color cream: "#fff8ef"
    readonly property color muted: "#a89fb0"
    readonly property color baseAccent: "#f0b98d"
    // L'accent suit la pochette du morceau en cours (barre, panneaux, boîte à paroles).
    readonly property bool accentFollowsMusic: true
    // ... et tout le système avec : Plasma (sélections, boutons) et le terminal Kitty.
    readonly property bool systemAccentFollowsMusic: true
    // Accent affiché : celui de la pochette, ou le rouge du mode combat.
    property color musicAccent: baseAccent
    readonly property color accent: combatOn ? combatColor : musicAccent
    // Toute la barre porte la pochette du morceau, floutée (comme la boîte à paroles).
    readonly property bool coverBackdrop: true
    readonly property real scrim: 0.66            // voile sombre : plus haut = texte plus lisible
    readonly property string serif: "Fraunces"
    readonly property string sans: "JetBrains Mono"
    readonly property string glyphs: "JetBrainsMono Nerd Font"
    // Icônes de la zone de notification à ne pas afficher (la barre a déjà son réglage du son).
    readonly property var hiddenTray: ["KMix"]
    // Relevés repliés derrière le chevron « ‹ » à gauche du groupe de droite, pour une barre
    // plus légère. Au choix : "tray" (icônes des applications), "cpu", "vpn", "bt", "net",
    // "vol", "bat", "msg". Un relevé replié revient de lui-même quand il a quelque chose à
    // signaler (processeur chargé, VPN actif).
    readonly property var foldable: ["tray", "cpu", "vpn", "bt", "nav", "auto"]

    function glyph(code) {
        return String.fromCodePoint(code);
    }
    // Relevé de la barre : étiquette estompée + valeur.
    component Readout: Row {
        property string label
        property string value
        property color valueColor: root.cream
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: parent.label
            color: root.cream
            opacity: 0.5
            font.family: root.sans
            font.pixelSize: 10
            font.letterSpacing: 1.4
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: parent.value !== ""
            text: parent.value
            color: parent.valueColor
            font.family: root.sans
            font.pixelSize: 12
            font.weight: Font.Medium
        }
    }

    // Fond « pochette floutée » pour les panneaux et les bulles, assorti à la barre.
    component CoverFill: Item {
        id: fill
        property int corner: root.panelRadius
        property real veil: 0.72
        anchors.fill: parent
        visible: root.coverBackdrop && root.artUrl !== ""
        Image {
            id: fillImage
            anchors.fill: parent
            source: fill.visible ? root.artUrl : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 64
            sourceSize.height: 64
            asynchronous: true
            visible: false
        }
        Rectangle {
            id: fillMask
            anchors.fill: parent
            radius: fill.corner
            visible: false
            layer.enabled: true
        }
        MultiEffect {
            anchors.fill: parent
            source: fillImage
            visible: fillImage.status === Image.Ready
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1.0
            blurMax: 64
            maskEnabled: true
            maskSource: fillMask
        }
        Rectangle {
            anchors.fill: parent
            radius: fill.corner
            color: Qt.rgba(0.05, 0.04, 0.07, fill.veil)
        }
    }

    // Bandes obliques de signalisation, comme sur les bandeaux du démarrage et du verrouillage.
    component Hazard: Canvas {
        property color tint: root.accent
        onTintChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.reset();
            c.fillStyle = Qt.rgba(tint.r, tint.g, tint.b, 0.85);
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

    // Graduations d'instrument le long d'un bord : un trait tous les 12 px, un long tous les cinq.
    component Ticks: Canvas {
        property bool down: true        // true = traits partant du haut, false = du bas
        height: 6
        onWidthChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.reset();
            c.lineWidth = 1;
            for (let i = 0; i * 12 <= width; i++) {
                const long = i % 5 === 0;
                const h = long ? height : height / 2;
                c.strokeStyle = Qt.rgba(1, 0.97, 0.94, long ? 0.34 : 0.17);
                c.beginPath();
                c.moveTo(i * 12 + 0.5, down ? 0 : height);
                c.lineTo(i * 12 + 0.5, down ? h : height - h);
                c.stroke();
            }
        }
    }

    // Désignation affichée dans le bandeau de chaque panneau.
    readonly property var panelCodes: ({
            volume: "AUD-01  //  SON",
            calendar: "CAL-02  //  CALENDRIER",
            wifi: "NET-03  //  LIAISON",
            bluetooth: "BT-04  //  PÉRIPHÉRIQUES",
            battery: "NRJ-05  //  ÉNERGIE",
            notifications: "MSG-06  //  MESSAGES",
            system: "SYS-07  //  ÉTAT DU POSTE",
            launcher: "CMD-08  //  ENGAGEMENT",
            power: "ALIM-09  //  ARRÊT"
        })

    // Quatre équerres aux coins, comme le viseur de l'écran de verrouillage.
    component Brackets: Item {
        id: br
        property int arm: 9
        property real strength: 0.55
        property color tint: root.cream
        anchors.fill: parent
        Repeater {
            model: 4
            Item {
                required property int index
                readonly property bool atRight: index % 2 === 1
                readonly property bool atBottom: index >= 2
                x: atRight ? br.width - width : 0
                y: atBottom ? br.height - height : 0
                width: br.arm
                height: br.arm
                Rectangle {
                    x: parent.atRight ? parent.width - width : 0
                    y: parent.atBottom ? parent.height - height : 0
                    width: parent.width
                    height: 1
                    color: br.tint
                    opacity: br.strength
                }
                Rectangle {
                    x: parent.atRight ? parent.width - width : 0
                    y: parent.atBottom ? parent.height - height : 0
                    width: 1
                    height: parent.height
                    color: br.tint
                    opacity: br.strength
                }
            }
        }
    }

    function withAlpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    // ---------- Panneau déroulant ouvert : "", "volume", "calendar", "wifi", "battery", "bluetooth", "notifications", "launcher", "power" ou "system" ----------
    property string popup: ""
    property real popupCenter: 0        // abscisse du bouton qui l'a ouvert
    function toggle(name, item) {
        if (popup === name) {
            popup = "";
            return;
        }
        popupCenter = item.mapToItem(null, item.width / 2, 0).x;
        if (name === "calendar")
            viewMonth = new Date(clock.date.getFullYear(), clock.date.getMonth(), 1);
        if (name === "wifi")
            refreshWifi();
        if (name === "battery")
            brightnessQuery.running = true;
        popup = name;
    }
    onPopupChanged: {
        wifiAskFor = "";
        wifiMessage = "";
        if (popup !== "power")
            armed = "";
    }

    // Commande extérieure, pratique pour un raccourci clavier :
    //   quickshell ipc -c bar call bar open volume     (ou calendar)
    //   quickshell ipc -c bar call bar close
    IpcHandler {
        target: "bar"
        function open(name: string): void {
            if (name === "launcher") {
                root.openLauncher();
                return;
            }
            if (name === "power") {
                root.openPower("");
                return;
            }
            if (name === "system")
                root.popupCenter = win.width - 420;
            root.popupCenter = name === "calendar" ? win.width / 2 : win.width - 260;
            if (name === "wifi")
                root.refreshWifi();
            if (name === "battery")
                brightnessQuery.running = true;
            if (name === "calendar")
                root.viewMonth = new Date(clock.date.getFullYear(), clock.date.getMonth(), 1);
            root.popup = name;
        }
        function launcher(): void {
            if (root.popup === "launcher")
                root.popup = "";
            else
                root.openLauncher();
        }
        // Ouvre le lanceur avec un texte déjà saisi, par exemple « p » pour le presse-papiers.
        function search(text: string): void {
            root.openLauncher();
            launcherInput.text = text;
        }
        function close(): void {
            root.popup = "";
        }
        // Mode combat : bascule. minutes = durée (0 = durée par défaut).
        // Rejoue la carte du morceau en cours (pour la voir sans changer de morceau).
        function track(): void {
            trackCardAnim.restart();
        }
        function checklist(): void {
            root.checklist = !root.checklist;
        }
        function combat(minutes: int): string {
            if (root.combatOn)
                root.endCombat(false);
            else
                root.startCombat(minutes);
            return root.combatOn ? "ENGAGED " + root.combatLabel : "STAND DOWN";
        }
    }

    // ---------- Bureaux virtuels (KWin) ----------
    property int desktopCount: 1
    property int desktopCurrent: 1

    Process {
        id: desktopQuery
        command: ["sh", "-c", "qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.count; qdbus6 org.kde.KWin /KWin org.kde.KWin.currentDesktop"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim().split("\n");
                if (v.length >= 2) {
                    root.desktopCount = parseInt(v[0]) || 1;
                    root.desktopCurrent = parseInt(v[1]) || 1;
                }
            }
        }
    }
    // KWin prévient à chaque changement de bureau : on relit alors l'état.
    Process {
        command: ["dbus-monitor", "--session", "type='signal',interface='org.kde.KWin.VirtualDesktopManager'"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (line.includes("member="))
                    desktopQuery.running = true;
            }
        }
    }
    Process {
        id: desktopSwitch
    }
    function goToDesktop(n) {
        desktopSwitch.command = ["qdbus6", "org.kde.KWin", "/KWin", "org.kde.KWin.setCurrentDesktop", String(n)];
        desktopSwitch.running = true;
    }

    // ---------- Musique ----------
    readonly property var player: {
        let best = null;
        for (const p of Mpris.players.values) {
            if (!(p.dbusName || "").toLowerCase().includes("spotify"))
                continue;
            if (best === null || (p.isPlaying && !best.isPlaying))
                best = p;
        }
        return best;
    }

    // ---------- Accent tiré de la pochette ----------
    readonly property string artUrl: player ? (player.trackArtUrl || "") : ""
    onArtUrlChanged: accentTimer.restart()
    Timer {
        id: accentTimer
        interval: 700
        running: true
        onTriggered: {
            if (!root.accentFollowsMusic || accentProc.running)
                return;
            accentProc.url = root.artUrl;
            accentProc.command = ["python3", Quickshell.env("HOME") + "/.local/share/rice/accent.py", root.artUrl];
            accentProc.running = true;
        }
    }
    Process {
        id: accentProc
        property string url: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const c = text.trim();
                const next = /^#[0-9a-fA-F]{6}$/.test(c) ? c : String(root.baseAccent);
                if (String(root.musicAccent) !== next)
                    root.musicAccent = next;
                // Appliqué à chaque morceau, même si l'accent est le même : le fond du
                // terminal dépend aussi de la teinte d'ensemble de la pochette.
                // En mode combat, le système reste rouge jusqu'à la fin de la mission.
                if (root.systemAccentFollowsMusic && !systemAccent.running && !root.combatOn) {
                    // Plasma et Kitty (curseur, sélection, invite, fond teinté par la pochette)
                    systemAccent.command = ["python3", Quickshell.env("HOME") + "/.local/share/rice/apply-accent.py", next];
                    systemAccent.running = true;
                }
            }
        }
        // La pochette a changé pendant le calcul : on recommence pour la nouvelle.
        onExited: if (url !== root.artUrl) accentTimer.restart()
    }
    Process {
        id: systemAccent
    }

    // ---------- Son ----------
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var outputs: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    PwObjectTracker {
        objects: [root.sink].concat(root.outputs)
    }
    readonly property real volumeRaw: sink && sink.audio ? sink.audio.volume : 0
    readonly property int volume: Math.round(volumeRaw * 100)
    readonly property bool mutedOut: sink && sink.audio ? sink.audio.muted : false
    function setVolume(v) {
        if (sink && sink.audio)
            sink.audio.volume = Math.max(0, Math.min(1, v));
    }
    function toggleMute() {
        if (sink && sink.audio)
            sink.audio.muted = !sink.audio.muted;
    }

    // ---------- Batterie ----------
    readonly property var battery: UPower.displayDevice
    readonly property int batteryPct: battery ? Math.round(battery.percentage * 100) : 0
    readonly property bool charging: battery ? (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.FullyCharged) : false
    function duration(seconds) {
        const m = Math.round(seconds / 60);
        return Math.floor(m / 60) + " h " + String(m % 60).padStart(2, "0");
    }
    readonly property string batteryStatus: {
        if (!battery)
            return "";
        if (battery.state === UPowerDeviceState.FullyCharged)
            return "Branchée, pleine";
        if (battery.state === UPowerDeviceState.Charging)
            return battery.timeToFull > 0 ? "En charge · pleine dans " + duration(battery.timeToFull) : "En charge";
        if (battery.state === UPowerDeviceState.Discharging)
            return battery.timeToEmpty > 0 ? "Sur batterie · reste " + duration(battery.timeToEmpty) : "Sur batterie";
        return "Branchée";
    }

    // ---------- Relevés système ----------
    // sysmon.py écrit une ligne JSON toutes les deux secondes.
    property var sys: ({
            cpu: 0,
            cores: [],
            temp: null,
            load: 0,
            uptime: 0,
            memUsed: 0,
            memTotal: 1,
            swapUsed: 0,
            swapTotal: 0,
            diskUsed: 0,
            diskTotal: 1,
            rx: 0,
            tx: 0,
            top: []
        })
    property var cpuHistory: []         // les 60 derniers relevés du processeur (deux minutes)
    Process {
        command: ["python3", Quickshell.shellDir + "/sysmon.py"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    const d = JSON.parse(line);
                    root.sys = d;
                    root.cpuHistory = root.cpuHistory.concat([d.cpu]).slice(-60);
                } catch (e) {}
            }
        }
    }
    function gigas(bytes) {
        return (bytes / 1073741824).toFixed(1).replace(".", ",");
    }
    function rate(bytesPerSecond) {
        if (bytesPerSecond >= 1048576)
            return (bytesPerSecond / 1048576).toFixed(1).replace(".", ",") + " Mo/s";
        if (bytesPerSecond >= 1024)
            return Math.round(bytesPerSecond / 1024) + " ko/s";
        return Math.round(bytesPerSecond) + " o/s";
    }
    function uptimeText(seconds) {
        const d = Math.floor(seconds / 86400);
        const h = Math.floor(seconds % 86400 / 3600);
        const m = Math.floor(seconds % 3600 / 60);
        return (d > 0 ? d + " j " : "") + h + " h " + String(m).padStart(2, "0");
    }
    function heat(value, warn, alert) {
        return value >= alert ? Qt.color("#ff8fa3") : (value >= warn ? Qt.color("#f5c97b") : root.cream);
    }

    // ---------- Alimentation ----------
    // Les actions qui ferment la session demandent un second clic de confirmation.
    readonly property var powerActions: [
        {
            id: "lock",
            label: "Verrouiller",
            note: "écran de verrouillage",
            icon: "system-lock-screen",
            words: "verrouiller lock écran",
            confirm: false,
            cmd: ["loginctl", "lock-session"]
        },
        {
            id: "save",
            label: "Sauvegarder la session",
            note: "retenir les fenêtres ouvertes",
            icon: "document-save",
            words: "sauvegarder session save enregistrer",
            confirm: false,
            cmd: ["qdbus6", "org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown.saveSession"]
        },
        {
            id: "suspend",
            label: "Veille",
            note: "mise en veille",
            icon: "system-suspend",
            words: "veille suspend dormir sleep",
            confirm: false,
            cmd: ["systemctl", "suspend"]
        },
        {
            id: "hibernate",
            label: "Hiberner",
            note: "tout écrire sur le disque et éteindre",
            icon: "system-suspend-hibernate",
            words: "hiberner hibernation hibernate",
            confirm: false,
            cmd: ["systemctl", "hibernate"]
        },
        {
            id: "logout",
            label: "Déconnexion",
            note: "fermer la session",
            icon: "system-log-out",
            words: "déconnexion deconnexion logout quitter session",
            confirm: true,
            cmd: ["qdbus6", "org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown.logout"]
        },
        {
            id: "reboot",
            label: "Redémarrer",
            note: "redémarrer l'ordinateur",
            icon: "system-reboot",
            words: "redémarrer redemarrer reboot restart",
            confirm: true,
            cmd: ["qdbus6", "org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown.logoutAndReboot"]
        },
        {
            id: "shutdown",
            label: "Éteindre",
            note: "arrêter l'ordinateur",
            icon: "system-shutdown",
            words: "éteindre eteindre arrêter arreter shutdown poweroff stop",
            confirm: true,
            cmd: ["qdbus6", "org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown.logoutAndShutdown"]
        }
    ]
    property string armed: ""           // action en attente de confirmation
    Process {
        id: powerProc
    }
    function power(action) {
        if (action.confirm && armed !== action.id) {
            armed = action.id;
            return;
        }
        popup = "";
        powerProc.command = action.cmd;
        powerProc.running = true;
    }
    function openPower(armId) {
        popupCenter = win.width - 100;
        popup = "power";
        armed = armId || "";
    }

    // ---------- Lanceur ----------
    // Ouvrir : bouton APP de la barre, Meta, ou  quickshell ipc -c bar call bar launcher
    //
    // Applications par défaut. Un préfixe change de mode :
    //   f texte   fichiers (index Baloo)          p texte   presse-papiers (Klipper)
    //   w texte   recherche web                   > cmd     commande dans un terminal
    //   = calcul  ou directement une opération :  12*37   2^10   sqrt(2)
    property string query: ""
    property int selected: 0
    readonly property var apps: DesktopEntries.applications.values.filter(a => !a.noDisplay && a.name)

    readonly property string mode: {
        const q = query;
        if (/^f\s/i.test(q))
            return "files";
        if (/^p(\s|$)/i.test(q))
            return "clip";
        if (/^w\s/i.test(q))
            return "web";
        if (q.startsWith(">"))
            return "cmd";
        return "apps";
    }
    readonly property string term: mode === "apps" ? query.trim() : query.replace(/^(.\s*)/, "").trim()

    // Calcul : seuls chiffres, opérateurs et quelques fonctions sont acceptés avant évaluation.
    function calc(src) {
        const explicit = src.trim().startsWith("=");
        let e = src.trim().replace(/^=/, "").trim().toLowerCase();
        if (e === "")
            return null;
        e = e.replace(/,/g, ".").replace(/×/g, "*").replace(/÷/g, "/").replace(/\^/g, "**");
        if (!/^(?:[\d.\s+\-*\/%()]|pi|sqrt|sin|cos|tan|log|ln|abs|round|floor|ceil)+$/.test(e))
            return null;
        if (!explicit && !/[+\-*\/%]|sqrt|sin|cos|tan|log|ln|abs|round|floor|ceil/.test(e.replace(/^-/, "")))
            return null;
        e = e.replace(/\bpi\b/g, "Math.PI").replace(/\bln\b/g, "Math.log").replace(/\blog\b/g, "Math.log10").replace(/\b(sqrt|sin|cos|tan|abs|round|floor|ceil)\b/g, "Math.$1");
        try {
            const v = eval("(" + e + ")");
            if (typeof v !== "number" || !isFinite(v))
                return null;
            return String(parseFloat(v.toPrecision(12))).replace(".", ",");
        } catch (err) {
            return null;
        }
    }

    // Résultats venus d'un programme extérieur (fichiers, presse-papiers)
    property var asyncItems: []
    onQueryChanged: {
        if (mode === "files" || mode === "clip")
            asyncTimer.restart();
        else
            asyncItems = [];
    }
    Timer {
        id: asyncTimer
        interval: 220
        onTriggered: {
            if (root.mode === "files") {
                if (root.term.length < 2) {
                    root.asyncItems = [];
                    return;
                }
                if (fileSearch.running)
                    return;
                fileSearch.wanted = root.term;
                fileSearch.command = ["baloosearch6", "-l", "8", root.term];
                fileSearch.running = true;
            } else if (root.mode === "clip" && !clipQuery.running) {
                clipQuery.running = true;
            }
        }
    }
    Process {
        id: fileSearch
        property string wanted: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.mode !== "files")
                    return;
                const home = Quickshell.env("HOME");
                root.asyncItems = text.split("\n").filter(l => l.startsWith("/")).slice(0, 8).map(path => {
                    const i = path.lastIndexOf("/");
                    const dir = path.slice(0, i) || "/";
                    return {
                        kind: "file",
                        id: "file:" + path,
                        name: path.slice(i + 1),
                        genericName: dir.startsWith(home) ? "~" + dir.slice(home.length) : dir,
                        icon: /\.[A-Za-z0-9]{1,5}$/.test(path) ? "text-x-generic" : "folder",
                        path: path
                    };
                });
            }
        }
        // La saisie a changé pendant la recherche : on relance pour le nouveau texte.
        onExited: if (root.mode === "files" && wanted !== root.term) asyncTimer.restart()
    }
    property var clipAll: []
    Process {
        id: clipQuery
        command: ["python3", Quickshell.shellDir + "/clip.py", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.clipAll = JSON.parse(text.split("\n")[0]);
                } catch (e) {
                    root.clipAll = [];
                }
            }
        }
    }
    readonly property var clipItems: {
        const t = term.toLowerCase();
        return clipAll.filter(c => t === "" || c.text.toLowerCase().includes(t)).slice(0, 8).map(c => ({
                    kind: "clip",
                    id: "clip:" + c.i,
                    name: c.text,
                    genericName: "",
                    icon: "edit-paste",
                    index: c.i
                }));
    }

    readonly property var results: {
        if (mode === "files")
            return asyncItems;
        if (mode === "clip")
            return clipItems;
        if (mode === "web")
            return term === "" ? [] : [webItem(term)];
        if (mode === "cmd")
            return term === "" ? [] : [
                {
                    kind: "cmd",
                    id: "cmd",
                    name: term,
                    genericName: "exécuter dans un terminal",
                    icon: "utilities-terminal",
                    cmd: term
                }
            ];

        const q = query.trim().toLowerCase();
        const scored = [];
        for (const a of apps) {
            const name = a.name.toLowerCase();
            const used = usage.counts[a.id] || 0;
            let score = -1;
            if (q === "")
                score = used;                                   // sans recherche : les plus utilisées d'abord
            else if (name.startsWith(q))
                score = 300 + used;
            else if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q)))
                score = 200 + used;
            else if (name.includes(q))
                score = 100 + used;
            else if (((a.genericName || "") + " " + (a.comment || "") + " " + (a.keywords || []).join(" ")).toLowerCase().includes(q))
                score = 10 + used;
            if (score >= 0)
                scored.push({
                    app: a,
                    score: score
                });
        }
        if (q !== "") {
            for (const a of powerActions) {
                if (a.words.split(" ").some(w => w.startsWith(q)) || a.label.toLowerCase().includes(q))
                    scored.push({
                        app: {
                            kind: "power",
                            id: "power:" + a.id,
                            name: a.label,
                            genericName: "Système · " + a.note,
                            icon: a.icon,
                            power: a
                        },
                        score: 250
                    });
            }
        }
        scored.sort((x, y) => (y.score - x.score) || x.app.name.localeCompare(y.app.name));
        let list = scored.slice(0, 8).map(x => x.app);
        if (q !== "") {
            const value = calc(query);
            if (value !== null)
                list = [
                    {
                        kind: "calc",
                        id: "calc",
                        name: "= " + value,
                        genericName: "Entrée pour copier",
                        icon: "accessories-calculator",
                        value: value
                    }
                ].concat(list).slice(0, 8);
            // Toujours en dernier : la recherche web du texte saisi
            if (list.length < 8)
                list = list.concat([webItem(query.trim())]);
        }
        return list;
    }
    function webItem(text) {
        const isUrl = /^(https?:\/\/)?[\w-]+(\.[\w-]+)+(\/\S*)?$/.test(text);
        return {
            kind: "web",
            id: "web",
            name: isUrl ? text : "Chercher « " + text + " »",
            genericName: isUrl ? "ouvrir l'adresse" : "sur le web",
            icon: "internet-web-browser",
            url: isUrl ? (text.startsWith("http") ? text : "https://" + text) : "https://www.google.com/search?q=" + encodeURIComponent(text)
        };
    }
    onResultsChanged: selected = 0
    function openLauncher() {
        sfx("lanceur");
        query = "";
        selected = 0;
        popupCenter = win.width / 2;
        popup = "launcher";
    }
    // Lance un programme dans son propre groupe systemd. Sans cela il resterait rattaché au
    // service de la barre, et serait fermé à chaque relance de la barre.
    function detach(command) {
        Quickshell.execDetached(["systemd-run", "--user", "--scope", "--collect", "--quiet", "--slice=app.slice"].concat(command));
    }
    function launch(app) {
        if (!app)
            return;
        if (app.power) {
            // Une action système passe par le panneau d'alimentation, qui demande confirmation.
            if (app.power.confirm)
                openPower(app.power.id);
            else
                power(app.power);
            return;
        }
        popup = "";
        if (app.kind === "calc") {
            Quickshell.execDetached(["wl-copy", app.value]);
            return;
        }
        if (app.kind === "clip") {
            Quickshell.execDetached(["python3", Quickshell.shellDir + "/clip.py", "set", String(app.index)]);
            return;
        }
        if (app.kind === "file") {
            detach(["xdg-open", app.path]);
            return;
        }
        if (app.kind === "web") {
            detach(["xdg-open", app.url]);
            return;
        }
        if (app.kind === "cmd") {
            detach(["kitty", "--hold", "sh", "-c", app.cmd]);
            return;
        }
        const counts = Object.assign({}, usage.counts);
        counts[app.id] = (counts[app.id] || 0) + 1;
        usage.counts = counts;
        usageFile.writeAdapter();
        if (app.id)
            detach(["gtk-launch", app.id]);
        else
            app.execute();
    }
    FileView {
        id: usageFile
        path: Quickshell.statePath("launcher.json")
        blockLoading: true
        printErrors: false
        onLoadFailed: writeAdapter()
        JsonAdapter {
            id: usage
            property var counts: ({})
            property bool folded: true      // relevés secondaires repliés
            property bool navEnabled: true  // feux de navigation (teinte chaude le soir)
            property real combatEnd: 0      // fin du mode combat (ms), 0 = hors combat
            property bool combatPrevDnd: false
            property bool combatPrevLyricsHidden: false
        }
    }

    // ---------- Sons d'interface ----------
    // Petits bips de tableau de bord, fabriqués par sons_ui.py. Retirer un nom de la liste
    // coupe ce son ; vider la liste les coupe tous.
    readonly property var uiSounds: ["notif", "secteur", "alerte", "combat", "verrou", "lanceur", "piste"]
    readonly property real uiSoundVolume: 0.6
    // Ta voix après certains bips (fichiers dans voix/) : « Target acquired » au verrouillage,
    // « Welcome back, pilot » au déverrouillage, « Weapons hot » / « Mission complete » en combat.
    readonly property bool voiceLines: true
    function voiceLine(event, file) {
        if (!voiceLines || !uiSounds.includes(event))
            return;
        voiceLineTimer.file = file;
        voiceLineTimer.restart();
    }
    readonly property string uiSoundDir: Quickshell.env("HOME") + "/.cache/pochette/sons-ui"
    property bool uiSoundsReady: false
    Process {
        running: true
        command: ["python3", Quickshell.shellDir + "/sons_ui.py", root.uiSoundDir]
        onExited: root.uiSoundsReady = true
    }
    // event : nom de la liste uiSounds ; file : fichier dans uiSoundDir (sans .wav).
    function sfx(event, file) {
        if (uiSoundsReady && uiSounds.includes(event))
            Quickshell.execDetached(["pw-play", "--volume", String(uiSoundVolume), uiSoundDir + "/" + (file || event) + ".wav"]);
    }
    // Pas de son pour l'état trouvé au démarrage de la barre, seulement pour les changements.
    property bool soundArmed: false
    Timer {
        interval: 4000
        running: true
        onTriggered: root.soundArmed = true
    }
    readonly property bool onAC: !UPower.onBattery
    onOnACChanged: if (soundArmed) sfx("secteur", onAC ? "secteur-on" : "secteur-off")
    property bool lowWarned: false
    onBatteryPctChanged: {
        if (onAC || batteryPct > 20)
            lowWarned = false;
        else if (batteryPct <= 15 && !lowWarned && soundArmed) {
            lowWarned = true;
            sfx("alerte");
        }
    }
    // Verrouillage et déverrouillage de la session.
    property bool screenSaverSignal: false
    Process {
        command: ["dbus-monitor", "--session", "type='signal',interface='org.freedesktop.ScreenSaver',member='ActiveChanged'"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (line.includes("member=ActiveChanged")) {
                    root.screenSaverSignal = true;
                } else if (root.screenSaverSignal && line.includes("boolean")) {
                    root.screenSaverSignal = false;
                    const locked = line.includes("true");
                    root.sfx("verrou", locked ? "verrou" : "deverrou");
                    root.voiceLine("verrou", locked ? "target-acquired" : "welcome-back");
                }
            }
        }
    }

    // La voix part juste après le bip, comme à la radio.
    Timer {
        id: voiceLineTimer
        property string file: ""
        interval: 300
        onTriggered: Quickshell.execDetached(["pw-play", "--volume", "0.9", Quickshell.shellDir + "/voix/" + file + ".wav"])
    }

    // ---------- Mode combat ----------
    // Concentration : notifications coupées, boîte à paroles masquée, accent rouge partout,
    // compte à rebours à côté de l'horloge. Meta+C (enregistré par window_watch.py) ou
    // « quickshell ipc -c bar call bar combat 0 ».
    // Il survit à un redémarrage de la barre : la fin est enregistrée.
    readonly property int combatMinutes: 25
    readonly property color combatColor: "#ff4d5e"
    property double nowMs: Date.now()
    readonly property bool combatOn: usage.combatEnd > nowMs
    readonly property int combatLeft: Math.max(0, Math.ceil((usage.combatEnd - nowMs) / 1000))
    readonly property string combatLabel: Math.floor(combatLeft / 60) + ":" + String(combatLeft % 60).padStart(2, "0")
    Timer {
        interval: 1000
        repeat: true
        running: usage.combatEnd > 0
        onTriggered: {
            root.nowMs = Date.now();
            if (usage.combatEnd > 0 && usage.combatEnd <= root.nowMs)
                root.endCombat(true);
        }
    }
    function startCombat(minutes) {
        if (combatOn)
            return;
        usage.combatPrevDnd = doNotDisturb;
        lyricsState.running = true;          // retient si la boîte était déjà masquée, puis la masque
        doNotDisturb = true;
        usage.combatEnd = Date.now() + Math.max(1, minutes > 0 ? minutes : combatMinutes) * 60000;
        nowMs = Date.now();
        usageFile.writeAdapter();
        systemColor(combatColor);
        sfx("combat", "combat-on");
        voiceLine("combat", "weapons-hot");
    }
    function endCombat(finished) {
        if (usage.combatEnd === 0)
            return;
        usage.combatEnd = 0;
        nowMs = Date.now();
        doNotDisturb = usage.combatPrevDnd;
        if (!usage.combatPrevLyricsHidden)
            Quickshell.execDetached(["quickshell", "ipc", "-c", "lyrics", "call", "lyrics", "reveal"]);
        usageFile.writeAdapter();
        systemColor(musicAccent);
        sfx("combat", "combat-off");
        voiceLine("combat", "mission-complete");
        if (finished)
            Quickshell.execDetached(["notify-send", "-a", "Cockpit", "-i", "dialog-information", "MISSION COMPLETE", "Combat mode over. Stand down, pilot."]);
    }
    function systemColor(c) {
        if (!systemAccentFollowsMusic)
            return;
        Quickshell.execDetached(["python3", Quickshell.env("HOME") + "/.local/share/rice/apply-accent.py", String(c)]);
    }
    Process {
        id: lyricsState
        command: ["quickshell", "ipc", "-c", "lyrics", "call", "lyrics", "isHidden"]
        stdout: StdioCollector {
            onStreamFinished: {
                usage.combatPrevLyricsHidden = text.trim() === "true";
                usageFile.writeAdapter();
                Quickshell.execDetached(["quickshell", "ipc", "-c", "lyrics", "call", "lyrics", "hide"]);
            }
        }
    }

    // ---------- Visualiseur audio ----------
    // Petites barres qui dansent sur la musique, dans la pastille du morceau.
    // Un cava dédié (cava-barre.conf) ne tourne que pendant la lecture.
    readonly property bool showVisualizer: true
    readonly property int vizBars: 10
    property var vizLevels: []
    Process {
        id: vizProc
        command: ["cava", "-p", Quickshell.shellDir + "/cava-barre.conf"]
        running: root.showVisualizer && root.player !== null && root.player.isPlaying
        stdout: SplitParser {
            onRead: line => {
                const v = line.split(";").filter(x => x !== "").map(x => Math.min(1, (parseInt(x) || 0) / 100));
                if (v.length > 0)
                    root.vizLevels = v;
            }
        }
        onRunningChanged: if (!running) root.vizLevels = []
    }

    // ---------- Fenêtre active ----------
    // Les fenêtres n'ont plus de barre de titre : c'est la barre qui affiche la fenêtre active.
    // KWin ne la donne à personne sous Wayland ; window_watch.py la lui demande.
    readonly property bool showWindowTitle: true
    property string windowTitle: ""
    property string windowApp: ""
    Process {
        id: windowWatch
        command: ["python3", Quickshell.shellDir + "/window_watch.py"]
        running: root.showWindowTitle
        stdout: SplitParser {
            onRead: line => {
                try {
                    const w = JSON.parse(line);
                    if (w.action === "combat") {
                        if (root.combatOn)
                            root.endCombat(false);
                        else
                            root.startCombat(0);
                        return;
                    }
                    if (w.action === "checklist") {
                        root.checklist = !root.checklist;
                        return;
                    }
                    if (w.action === "lyrics") {
                        root.toggleLyrics();
                        return;
                    }
                    if (w.action === "autopilot") {
                        root.autopilot = !root.autopilot;
                        return;
                    }
                    root.windowTitle = w.title || "";
                    root.windowApp = w.app || "";
                } catch (e) {}
            }
        }
        // Relancé s'il s'arrête (KWin redémarré, par exemple).
        onExited: windowWatchRestart.restart()
    }
    Timer {
        id: windowWatchRestart
        interval: 3000
        onTriggered: windowWatch.running = root.showWindowTitle
    }
    // Nom court de l'application : « google-chrome » devient « CHROME », « org.kde.dolphin » « DOLPHIN ».
    function appLabel(app) {
        let a = (app || "").split(".").pop().replace(/^google-/, "").replace(/-bin$/, "");
        return a.toUpperCase();
    }

    // ---------- Relevés repliés ----------
    function shows(name) {
        return !usage.folded || !foldable.includes(name);
    }
    function toggleFold() {
        usage.folded = !usage.folded;
        usageFile.writeAdapter();
    }

    // ---------- Notifications ----------
    // La barre remplace le service de notifications de Plasma.
    property var popups: []             // notifications affichées en ce moment à l'écran
    property bool doNotDisturb: false   // true = plus de bulles, mais tout reste dans l'historique
    readonly property var history: server.trackedNotifications.values.slice().reverse()
    readonly property int popupSeconds: 6

    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: n => {
            n.tracked = true;
            n.closed.connect(() => root.hidePopup(n));
            if (!root.doNotDisturb || n.urgency === NotificationUrgency.Critical) {
                root.popups = [n].concat(root.popups).slice(0, 4);
                if (n.urgency === NotificationUrgency.Critical)
                    root.sfx("alerte");
                else
                    root.sfx("notif");
            }
        }
    }
    function hidePopup(n) {
        root.popups = root.popups.filter(x => x !== n);
    }
    function clearHistory() {
        for (const n of server.trackedNotifications.values.slice())
            n.dismiss();
    }
    function notifIcon(n) {
        if (n.image)
            return n.image;
        if (!n.appIcon)
            return "";
        if (n.appIcon.startsWith("/") || n.appIcon.includes("://"))
            return n.appIcon;
        return Quickshell.iconPath(n.appIcon, true);
    }

    // ---------- Luminosité de l'écran ----------
    property real brightness: -1        // 0 à 1 ; -1 = inconnue
    Process {
        id: brightnessQuery
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split(",");
                if (f.length >= 5 && parseInt(f[4]) > 0)
                    root.brightness = parseInt(f[2]) / parseInt(f[4]);
            }
        }
    }
    Process {
        id: brightnessSet
    }
    // Plancher à 1 % : la barre ne peut jamais éteindre complètement l'écran.
    function setBrightness(v) {
        const pct = Math.max(1, Math.min(100, Math.round(v * 100)));
        brightness = pct / 100;
        if (brightnessSet.running)
            return;
        brightnessSet.command = ["brightnessctl", "set", pct + "%"];
        brightnessSet.running = true;
    }

    // ---------- Bluetooth ----------
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btOn: btAdapter ? btAdapter.enabled : false
    readonly property var btDevices: Bluetooth.devices.values.filter(d => d.paired || d.connected).sort((a, b) => (b.connected - a.connected) || (a.name || "").localeCompare(b.name || ""))
    readonly property var btConnected: btDevices.filter(d => d.connected)

    // ---------- Wifi ----------
    property int wifiSignal: -1         // -1 = pas connecté
    property bool wifiOn: true
    property string wifiName: ""        // réseau auquel on est connecté
    property var wifiNetworks: []       // [{ssid, signal, secure, active, known}]
    property string wifiAskFor: ""      // réseau qui attend un mot de passe
    property string wifiMessage: ""

    function refreshWifi() {
        wifiQuery.running = true;
    }
    Process {
        id: wifiQuery
        command: ["sh", "-c", "nmcli radio wifi; echo ---; nmcli -t -f NAME,TYPE connection show | grep ':802-11-wireless$' | sed 's/:802-11-wireless$//'; echo ---; nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID dev wifi list 2>/dev/null"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("\n---\n");
                if (parts.length < 3)
                    return;
                root.wifiOn = parts[0].trim() === "enabled";
                const known = parts[1].split("\n");
                const best = {};
                for (const line of parts[2].split("\n")) {
                    const f = line.split(":");
                    if (f.length < 4)
                        continue;
                    const ssid = f.slice(3).join(":").replace(/\\:/g, ":");
                    if (ssid === "")
                        continue;
                    const net = {
                        ssid: ssid,
                        signal: parseInt(f[1]) || 0,
                        secure: f[2] !== "" && f[2] !== "--",
                        active: f[0] === "*",
                        known: known.includes(ssid)
                    };
                    if (!best[ssid] || net.active || (!best[ssid].active && net.signal > best[ssid].signal))
                        best[ssid] = net;
                }
                const list = Object.values(best).sort((a, b) => (b.active - a.active) || (b.signal - a.signal));
                root.wifiNetworks = list.slice(0, 7);
                const current = list.find(n => n.active);
                root.wifiSignal = current && root.wifiOn ? current.signal : -1;
                root.wifiName = current && root.wifiOn ? current.ssid : "";
            }
        }
    }
    Timer {
        interval: root.popup === "wifi" ? 8000 : 15000
        repeat: true
        running: true
        onTriggered: root.refreshWifi()
    }
    Process {
        id: wifiAction
        property string failed: ""
        stderr: StdioCollector {
            onStreamFinished: wifiAction.failed = text.trim()
        }
        onExited: code => {
            root.wifiMessage = code === 0 ? "" : "Connexion impossible. Vérifie le mot de passe.";
            root.refreshWifi();
        }
    }
    function wifiRun(args, message) {
        if (wifiAction.running)
            return;
        wifiMessage = message;
        wifiAction.command = ["nmcli"].concat(args);
        wifiAction.running = true;
    }
    function wifiConnect(net, password) {
        if (net.active)
            return;
        if (net.secure && !net.known && !password) {
            wifiAskFor = net.ssid;
            return;
        }
        wifiAskFor = "";
        const args = ["dev", "wifi", "connect", net.ssid];
        wifiRun(password ? args.concat(["password", password]) : args, "Connexion à " + net.ssid + "…");
    }
    function wifiToggle() {
        wifiRun(["radio", "wifi", wifiOn ? "off" : "on"], "");
    }

    // ---------- VPN (tunnel WireGuard vers le VPS) ----------
    readonly property string vpnName: "pc"   // nom de la connexion NetworkManager
    property bool vpnOn: false
    property bool vpnBusy: false

    function refreshVpn() {
        vpnQuery.running = true;
    }
    Process {
        id: vpnQuery
        command: ["nmcli", "-t", "-f", "NAME", "connection", "show", "--active"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.vpnOn = text.split("\n").includes(root.vpnName)
        }
    }
    Timer {
        interval: 10000
        repeat: true
        running: true
        onTriggered: root.refreshVpn()
    }
    Process {
        id: vpnAction
        onExited: {
            root.vpnBusy = false;
            root.refreshVpn();
        }
    }
    function vpnToggle() {
        if (vpnBusy)
            return;
        vpnBusy = true;
        vpnAction.command = ["nmcli", "connection", vpnOn ? "down" : "up", vpnName];
        vpnAction.running = true;
    }

    // ---------- Pilote automatique : empêche l'écran de s'éteindre et la veille ----------
    // Non retenu d'une session à l'autre : repart désactivé à chaque démarrage, par sécurité.
    property bool autopilot: false
    Process {
        // kde-inhibit tient l'inhibition tant que ce processus vit ; l'arrêt la relâche.
        command: ["kde-inhibit", "--power", "--screenSaver", "sleep", "infinity"]
        running: root.autopilot
    }

    // ---------- Capteurs : micro et caméra en cours d'utilisation ----------
    property bool micActive: false
    property bool camActive: false
    Process {
        id: sensorsProc
        command: ["python3", Quickshell.shellDir + "/sensors.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    root.micActive = d.mic === true;
                    root.camActive = d.cam === true;
                } catch (e) {}
            }
        }
    }
    Timer {
        interval: 3000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: if (!sensorsProc.running) sensorsProc.running = true
    }

    // ---------- Feux de navigation (teinte chaude le soir) ----------
    // KDE n'a pas de planification sans géolocalisation ici : la barre applique elle-même
    // la teinte via l'aperçu de l'éclairage nocturne (rafraîchi, car il s'estompe en ~13 s).
    // Demande l'éclairage nocturne actif et neutre (voir reglages.sh).
    readonly property int navWarmTemp: 4000     // K le soir (plus bas = plus chaud)
    readonly property int navStartHour: 19      // début de la teinte chaude
    readonly property int navEndHour: 7         // fin
    readonly property bool navWindow: {
        const h = clock.date.getHours();
        return navStartHour <= navEndHour ? (h >= navStartHour && h < navEndHour) : (h >= navStartHour || h < navEndHour);
    }
    readonly property bool navNight: usage.navEnabled && navWindow
    function navApply() {
        Quickshell.execDetached(["qdbus6", "org.kde.KWin", "/org/kde/KWin/NightLight", "org.kde.KWin.NightLight.preview", String(navWarmTemp)]);
    }
    Timer {
        interval: 9000
        repeat: true
        running: root.navNight
        triggeredOnStart: true   // applique dès l'entrée dans la fenêtre et au démarrage
        onTriggered: root.navApply()
    }
    function navToggle() {
        usage.navEnabled = !usage.navEnabled;
        usageFile.writeAdapter();
        if (navNight)
            navApply();
    }

    // ---------- Horloge et calendrier ----------
    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }
    property date viewMonth: new Date()
    function shiftMonth(delta) {
        viewMonth = new Date(viewMonth.getFullYear(), viewMonth.getMonth() + delta, 1);
    }
    // Les 42 cases du mois affiché, semaine commençant le lundi.
    function monthCells(first, today) {
        const offset = (first.getDay() + 6) % 7;
        const cells = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(first.getFullYear(), first.getMonth(), 1 - offset + i);
            cells.push({
                day: d.getDate(),
                inMonth: d.getMonth() === first.getMonth(),
                today: d.getFullYear() === today.getFullYear() && d.getMonth() === today.getMonth() && d.getDate() === today.getDate()
            });
        }
        return cells;
    }

    // ---------- « TRACK ACQUIRED » : carte du nouveau morceau ----------
    // Sous la pastille du morceau, quelques secondes : la carte glisse depuis la barre, des
    // équerres se resserrent sur la pochette comme un verrouillage de cible, puis elle repart.
    // Rien en mode combat, ni au démarrage, ni quand on fait défiler les morceaux.
    readonly property bool trackCard: true
    readonly property string trackKey: player ? (player.trackTitle || "") + "\n" + (player.trackArtist || "") : ""
    onTrackKeyChanged: {
        trackCardDelay.stop();
        if (trackCard && player && (player.trackTitle || "") !== "")
            trackCardDelay.restart();
    }
    Timer {
        id: trackCardDelay
        interval: 2000          // le morceau doit tenir deux secondes
        onTriggered: {
            if (root.soundArmed && !root.combatOn && root.player && root.player.isPlaying)
                trackCardAnim.restart();
        }
    }
    property real cardSlide: 0      // 0 = rentrée dans la barre, 1 = sortie
    property real cardLock: 0       // 0 = équerres écartées, 1 = verrouillées
    property real cardText: 0
    property bool cardShown: false
    SequentialAnimation {
        id: trackCardAnim
        ScriptAction {
            script: {
                root.cardSlide = 0;
                root.cardLock = 0;
                root.cardText = 0;
                root.cardShown = true;
            }
        }
        NumberAnimation {
            target: root
            property: "cardSlide"
            to: 1
            duration: 260
            easing.type: Easing.OutCubic
        }
        ScriptAction {
            script: root.sfx("piste", "acquis")
        }
        NumberAnimation {
            target: root
            property: "cardLock"
            to: 1
            duration: 420
            easing.type: Easing.OutBack
        }
        NumberAnimation {
            target: root
            property: "cardText"
            to: 1
            duration: 300
        }
        PauseAnimation {
            duration: 3200
        }
        NumberAnimation {
            target: root
            property: "cardSlide"
            to: 0
            duration: 280
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: root.cardShown = false
        }
    }
    PanelWindow {
        id: trackWin
        visible: root.cardShown
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "pochette-track"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: 0
        color: "transparent"
        anchors {
            top: true
            right: true
        }
        // Les bulles de notification occupent le coin droit : la carte se range à leur gauche.
        margins {
            top: 6
            right: root.popups.length > 0 ? 400 : 84
        }
        implicitWidth: 360
        implicitHeight: 112
        mask: Region {}         // laisse passer les clics

        Item {
            id: trackCardItem
            width: parent.width
            height: parent.height
            clip: true

            Item {
                width: parent.width
                height: parent.height
                y: -height * (1 - root.cardSlide)
                opacity: root.cardSlide

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0.082, 0.071, 0.106, 0.94)
                    border.width: 1
                    border.color: Qt.rgba(1, 0.97, 0.94, 0.1)
                }
                // Trait d'accent en haut, raccord avec la barre.
                Rectangle {
                    width: parent.width
                    height: 2
                    color: root.accent
                }

                // Pochette et viseur
                Item {
                    id: coverBox
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    width: 76
                    height: 76
                    Image {
                        anchors.fill: parent
                        anchors.margins: 4
                        source: root.artUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 160
                        sourceSize.height: 160
                    }
                    Repeater {
                        model: 4
                        Item {
                            required property int index
                            readonly property bool atRight: index % 2 === 1
                            readonly property bool atBottom: index >= 2
                            readonly property real spread: 18 * (1 - root.cardLock)
                            width: 14
                            height: 14
                            x: (atRight ? coverBox.width - width + spread : -spread)
                            y: (atBottom ? coverBox.height - height + spread : -spread)
                            opacity: 0.4 + 0.6 * root.cardLock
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
                    x: coverBox.x + coverBox.width + 18
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 16
                    spacing: 4
                    Text {
                        text: root.cardLock < 1 ? "TRACKING…" : "TRACK ACQUIRED"
                        color: root.accent
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        font.letterSpacing: 2
                    }
                    Text {
                        width: parent.width
                        text: root.player ? (root.player.trackTitle || "") : ""
                        color: root.cream
                        opacity: root.cardText
                        elide: Text.ElideRight
                        font.family: root.serif
                        font.italic: true
                        font.pixelSize: 20
                        font.variableAxes: ({
                                "wght": 560,
                                "opsz": 36,
                                "SOFT": 60
                            })
                    }
                    Text {
                        width: parent.width
                        text: root.player ? ((root.player.trackArtist || "") + (root.player.trackAlbum ? "  ·  " + root.player.trackAlbum : "")).toUpperCase() : ""
                        color: root.cream
                        opacity: 0.55 * root.cardText
                        elide: Text.ElideRight
                        font.family: root.sans
                        font.pixelSize: 10
                        font.letterSpacing: 1.4
                    }
                }
            }
        }
    }

    // Affiche ou masque la boîte à paroles (service séparé).
    function toggleLyrics() {
        Quickshell.execDetached(["quickshell", "ipc", "-c", "lyrics", "call", "lyrics", "toggle"]);
    }

    // ---------- Check-list des raccourcis (Meta+H) ----------
    property bool checklist: false
    readonly property var checklistGroups: [
        {
            title: "FENÊTRES",
            rows: [["Meta + glisser", "Déplacer la fenêtre"], ["Meta + clic droit glisser", "Redimensionner"], ["Meta + Q", "Fermer"], ["Meta + F", "Agrandir / restaurer"], ["Meta + M", "Réduire"], ["Alt + Tab", "Changer de fenêtre"], ["Meta + D", "Afficher le bureau"], ["Meta + W", "Vue d'ensemble"]]
        },
        {
            title: "BARRE & LANCEUR",
            rows: [["Meta  ou  Meta + X", "Lanceur"], ["Meta + C", "Mode combat"], ["Meta + Maj + W", "Pilote automatique (anti-veille)"], ["Molette sur VOL", "Volume"], ["Clic du milieu sur VOL", "Couper le son"], ["Clic sur ‹", "Déplier les relevés"], ["Meta + H", "Cette check-list"]]
        },
        {
            title: "TERMINAL KITTY",
            rows: [["Ctrl + Alt + T", "Ouvrir Kitty"], ["Ctrl + ( / )", "Diviser l'écran"], ["Ctrl + Maj + flèches", "Panneau voisin"], ["Ctrl + Maj + T / N", "Onglet / fenêtre"], ["Maj + flèches", "Onglet suiv. / préc."]]
        },
        {
            title: "BUREAUX",
            rows: [["Meta + F1 … F9", "Aller au bureau N"], ["Clic sur 1-9", "Aller au bureau (barre)"]]
        },
        {
            title: "MUSIQUE",
            rows: [["Meta + Maj + P", "Masquer / afficher les paroles"], ["Clic droit sur le morceau", "Masquer / afficher (barre)"], ["Clic du milieu sur la poignée", "Mode compact"], ["Molette sur la poignée", "Opacité de la boîte"], ["Molette sur ◀ ▶", "Caler les paroles"]]
        },
        {
            title: "SYSTÈME",
            rows: [["Meta + L", "Verrouiller la session"], ["Meta + T", "Éditeur de tuiles"]]
        }
    ]

    PanelWindow {
        id: checklistWin
        visible: root.checklist
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pochette-checklist"
        WlrLayershell.keyboardFocus: root.checklist ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        BackgroundEffect.blurRegion: Region {
            item: checklistCard
            radius: root.panelRadius
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: root.checklist = false
        }

        Item {
            anchors.fill: parent
            focus: root.checklist
            Keys.onEscapePressed: root.checklist = false

            Rectangle {
                id: checklistCard
                anchors.centerIn: parent
                width: Math.min(checklistGrid.implicitWidth + 72, parent.width - 48)
                height: checklistCol.height + 56
                radius: root.panelRadius
                color: root.withAlpha(root.ink, 0.93)
                border.width: 1
                border.color: Qt.rgba(1, 0.97, 0.94, 0.08)

                // Équerres de viseur aux quatre coins.
                Repeater {
                    model: 4
                    Item {
                        required property int index
                        readonly property bool atRight: index % 2 === 1
                        readonly property bool atBottom: index >= 2
                        x: atRight ? checklistCard.width - width : 0
                        y: atBottom ? checklistCard.height - height : 0
                        width: 16
                        height: 16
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
                    id: checklistCol
                    x: 28
                    y: 24
                    width: parent.width - 56
                    spacing: 18

                    Row {
                        width: parent.width
                        Text {
                            width: parent.width / 2
                            text: "CHECK-LIST // RACCOURCIS"
                            color: root.accent
                            font.family: root.sans
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            font.letterSpacing: 2.4
                        }
                        Text {
                            width: parent.width / 2
                            horizontalAlignment: Text.AlignRight
                            text: "ÉCHAP OU CLIC POUR FERMER"
                            color: root.cream
                            opacity: 0.45
                            font.family: root.sans
                            font.pixelSize: 10
                            font.letterSpacing: 1.6
                        }
                    }

                    Grid {
                        id: checklistGrid
                        columns: 3
                        rowSpacing: 22
                        columnSpacing: 30
                        Repeater {
                            model: root.checklistGroups
                            Column {
                                required property var modelData
                                width: 270
                                spacing: 7
                                Text {
                                    text: modelData.title
                                    color: root.accent
                                    opacity: 0.85
                                    font.family: root.sans
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1.8
                                    bottomPadding: 3
                                }
                                Repeater {
                                    model: modelData.rows
                                    Row {
                                        required property var modelData
                                        width: 270
                                        spacing: 10
                                        Text {
                                            width: 148
                                            text: modelData[0]
                                            color: root.cream
                                            wrapMode: Text.WordWrap
                                            font.family: root.sans
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                        }
                                        Text {
                                            width: parent.width - 158
                                            text: modelData[1]
                                            color: root.cream
                                            opacity: 0.55
                                            wrapMode: Text.WordWrap
                                            font.family: root.sans
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---------- Barre ----------
    PanelWindow {
        id: win

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "pochette-bar"
        color: "transparent"
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: root.barHeight + root.topGap
        exclusiveZone: root.barHeight + root.topGap

        BackgroundEffect.blurRegion: Region {
            item: bar
            radius: root.radius
        }

        Rectangle {
            id: bar
            x: root.barGap
            y: root.topGap
            width: parent.width - root.barGap * 2
            height: root.barHeight
            radius: root.radius
            color: root.withAlpha(root.ink, root.inkOpacity)
            border.width: 1
            border.color: Qt.rgba(1, 0.97, 0.94, 0.07)

            // --- Fond : la pochette floutée, en fondu d'un morceau à l'autre ---
            Item {
                id: backdrop
                anchors.fill: parent
                visible: root.coverBackdrop

                property bool useA: true
                readonly property string wanted: root.coverBackdrop ? root.artUrl : ""
                onWantedChanged: {
                    const hidden = useA ? coverA : coverB;
                    const target = useA ? coverB : coverA;
                    if (target.source.toString() === wanted)
                        useA = !useA;
                    else
                        target.source = wanted;
                }
                function loaded(layer) {
                    if (layer === (useA ? coverB : coverA) && layer.source.toString() === wanted)
                        useA = !useA;
                }

                Image {
                    id: coverA
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 64
                    sourceSize.height: 64
                    asynchronous: true
                    visible: false
                    onStatusChanged: if (status === Image.Ready || source.toString() === "") backdrop.loaded(coverA)
                }
                Image {
                    id: coverB
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 64
                    sourceSize.height: 64
                    asynchronous: true
                    visible: false
                    onStatusChanged: if (status === Image.Ready || source.toString() === "") backdrop.loaded(coverB)
                }
                Rectangle {
                    id: barMask
                    anchors.fill: parent
                    radius: root.radius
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
                        blurEnabled: true
                        blur: 1.0
                        blurMax: 64
                        saturation: 0.25
                        maskEnabled: true
                        maskSource: barMask
                        opacity: modelData.status === Image.Ready && modelData.source.toString() !== "" && (modelData === coverA) === backdrop.useA ? 1 : 0
                        Behavior on opacity {
                            NumberAnimation {
                                duration: 700
                                easing.type: Easing.InOutQuad
                            }
                        }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: root.radius
                    color: Qt.rgba(0.05, 0.04, 0.07, root.scrim)
                    opacity: root.artUrl !== "" ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation {
                            duration: 700
                        }
                    }
                }
            }

            Brackets {}

            // Bandes de signalisation aux deux extrémités, graduations le long du bord bas
            Hazard {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 9
            }
            Hazard {
                x: parent.width - width - 12
                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 9
            }
            Ticks {
                x: 52
                y: parent.height - height - 1
                width: parent.width - 104
                height: 5
                down: false
                opacity: 0.8
            }

            // ===== Gauche : bureaux, le bureau courant entre crochets =====
            Row {
                id: leftGroup
                anchors.left: parent.left
                anchors.leftMargin: 50
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Item {
                    id: appButton
                    anchors.verticalCenter: parent.verticalCenter
                    width: appLabel.width + 14
                    height: root.barHeight - 8
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: root.popup === "launcher" ? 0.12 : (appHover.containsMouse ? 0.07 : 0)
                    }
                    Text {
                        id: appLabel
                        anchors.centerIn: parent
                        text: "▸ APP"
                        color: root.popup === "launcher" || appHover.containsMouse ? root.accent : root.cream
                        opacity: root.popup === "launcher" || appHover.containsMouse ? 1 : 0.7
                        font.family: root.sans
                        font.pixelSize: 10
                        font.letterSpacing: 1.4
                    }
                    MouseArea {
                        id: appHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.popup === "launcher" ? root.popup = "" : root.openLauncher()
                    }
                }
                Item {
                    width: 10
                    height: 1
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "BUR"
                    color: root.cream
                    opacity: 0.5
                    font.family: root.sans
                    font.pixelSize: 10
                    font.letterSpacing: 1.4
                    rightPadding: 8
                }
                Repeater {
                    model: root.desktopCount
                    Item {
                        required property int index
                        readonly property bool current: index + 1 === root.desktopCurrent
                        width: num.width
                        height: root.barHeight
                        Text {
                            id: num
                            anchors.verticalCenter: parent.verticalCenter
                            text: parent.current ? "[" + (parent.index + 1) + "]" : " " + (parent.index + 1) + " "
                            color: parent.current ? root.accent : root.cream
                            opacity: parent.current ? 1 : (hover.containsMouse ? 0.95 : 0.45)
                            font.family: root.sans
                            font.pixelSize: 12
                            font.weight: parent.current ? Font.Bold : Font.Normal
                        }
                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.goToDesktop(parent.index + 1)
                        }
                    }
                }
            }

            // ===== Fenêtre active, entre les bureaux et l'horloge =====
            Row {
                id: windowLine
                visible: root.showWindowTitle && root.windowTitle !== "" && room >= 60
                anchors.left: leftGroup.right
                anchors.leftMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                // Jamais sur l'horloge : la place s'arrête 18 px avant elle.
                readonly property real room: clockButton.x - 18 - x
                Text {
                    id: windowAppText
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.appLabel(root.windowApp)
                    visible: text !== ""
                    color: root.accent
                    opacity: 0.85
                    font.family: root.sans
                    font.pixelSize: 10
                    font.letterSpacing: 1.4
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, Math.min(implicitWidth, windowLine.room - (windowAppText.visible ? windowAppText.width + windowLine.spacing : 0)))
                    text: root.windowTitle
                    color: root.cream
                    opacity: 0.7
                    font.family: root.sans
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }

            // ===== Centre : date et heure (clic = calendrier) =====
            Item {
                id: clockButton
                anchors.centerIn: parent
                width: clockRow.width + 24
                height: root.barHeight - 8

                Rectangle {
                    anchors.fill: parent
                    radius: 3
                    color: root.cream
                    opacity: root.popup === "calendar" ? 0.12 : (clockHover.containsMouse ? 0.07 : 0)
                }
                Row {
                    id: clockRow
                    anchors.centerIn: parent
                    spacing: 10
                    Text {
                        visible: root.combatOn
                        anchors.verticalCenter: parent.verticalCenter
                        text: "■ ENGAGED " + root.combatLabel
                        color: root.combatColor
                        font.family: root.sans
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.letterSpacing: 1.6
                        SequentialAnimation on opacity {
                            running: root.combatOn
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.45; duration: 900 }
                            NumberAnimation { to: 1; duration: 900 }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.locale("fr_FR").toString(clock.date, "ddd d MMM").toUpperCase().replace(/\./g, "")
                        color: root.cream
                        opacity: 0.55
                        font.family: root.sans
                        font.pixelSize: 10
                        font.letterSpacing: 1.6
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        Text {
                            id: hm
                            text: Qt.formatTime(clock.date, "HH:mm")
                            color: root.cream
                            font.family: root.sans
                            font.pixelSize: 15
                            font.weight: Font.Medium
                        }
                        Text {
                            anchors.baseline: hm.baseline
                            text: Qt.formatTime(clock.date, "ss")
                            color: root.accent
                            font.family: root.sans
                            font.pixelSize: 10
                        }
                    }
                }
                MouseArea {
                    id: clockHover
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.toggle("calendar", clockButton)
                }
            }

            // ===== Droite : zone de notification, wifi, son, batterie, musique =====
            Row {
                id: rightGroup
                anchors.right: parent.right
                anchors.rightMargin: 48
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                // Le groupe de droite ne doit jamais venir sur l'horloge, qui est au centre.
                // Tout y est de largeur fixe sauf le titre du morceau : c'est lui qui cède
                // la place quand un relevé ou une icône s'ajoute.
                readonly property real fixedWidth: {
                    let w = 0;
                    for (const c of children) {
                        if (c !== music && c.visible)
                            w += c.width + spacing;
                    }
                    return w;
                }
                readonly property real musicRoom: parent.width / 2 - clockButton.width / 2 - 14 - anchors.rightMargin - fixedWidth

                // --- Capteurs actifs : témoin micro / caméra ---
                Row {
                    visible: root.micActive || root.camActive
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    SequentialAnimation on opacity {
                        running: root.micActive || root.camActive
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.45; duration: 700 }
                        NumberAnimation { to: 1; duration: 700 }
                    }
                    Repeater {
                        model: [{ on: root.micActive, text: "MIC" }, { on: root.camActive, text: "CAM" }]
                        Row {
                            required property var modelData
                            visible: modelData.on
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: 6
                                radius: 3
                                color: "#ff5e6b"
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: parent.modelData.text
                                color: "#ff5e6b"
                                font.family: root.sans
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                font.letterSpacing: 1.4
                            }
                        }
                    }
                }

                // --- Pilote automatique : clic = activer/désactiver l'anti-veille ---
                Item {
                    id: autoButton
                    visible: root.shows("auto") || root.autopilot
                    anchors.verticalCenter: parent.verticalCenter
                    width: autoRow.width + 16
                    height: root.barHeight - 8
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: autoHover.containsMouse ? 0.07 : 0
                    }
                    Readout {
                        id: autoRow
                        anchors.centerIn: parent
                        label: "AUTO"
                        value: root.autopilot ? "ON" : "OFF"
                        valueColor: root.autopilot ? root.accent : root.muted
                    }
                    MouseArea {
                        id: autoHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.autopilot = !root.autopilot
                    }
                }

                // --- Zone de notification ---
                Row {
                    visible: root.shows("tray")
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 9
                    Repeater {
                        model: SystemTray.items
                        IconImage {
                            required property var modelData
                            visible: !root.hiddenTray.includes(modelData.id)
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 16
                            source: modelData.icon
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.LeftButton)
                                        modelData.activate();
                                    else
                                        modelData.secondaryActivate();
                                }
                            }
                        }
                    }
                }

                // --- Système : clic = tableau de bord ---
                Item {
                    id: sysButton
                    visible: root.shows("cpu") || root.sys.cpu >= 80 || root.popup === "system"
                    anchors.verticalCenter: parent.verticalCenter
                    width: sysRow.width + 16
                    height: root.barHeight - 8
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: root.popup === "system" ? 0.12 : (sysHover.containsMouse ? 0.07 : 0)
                    }
                    Readout {
                        id: sysRow
                        anchors.centerIn: parent
                        label: "CPU"
                        value: Math.round(root.sys.cpu) + "%"
                        valueColor: root.heat(root.sys.cpu, 70, 90)
                    }
                    MouseArea {
                        id: sysHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.toggle("system", sysButton)
                    }
                }

                // --- Notifications : clic = historique ---
                Item {
                    id: bellButton
                    visible: root.shows("msg") || root.popup === "notifications"
                    anchors.verticalCenter: parent.verticalCenter
                    width: bellRow.width + 16
                    height: root.barHeight - 8
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: root.popup === "notifications" ? 0.12 : (bellHover.containsMouse ? 0.07 : 0)
                    }
                    Readout {
                        id: bellRow
                        anchors.centerIn: parent
                        label: root.doNotDisturb ? "MSG OFF" : "MSG"
                        value: root.history.length > 0 ? String(root.history.length) : ""
                        valueColor: root.accent
                    }
                    MouseArea {
                        id: bellHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.MiddleButton)
                                root.doNotDisturb = !root.doNotDisturb;
                            else
                                root.toggle("notifications", bellButton);
                        }
                    }
                }

                // --- Wifi : clic = liste des réseaux ---
                Item {
                    id: wifiButton
                    visible: root.shows("net") || root.popup === "wifi"
                    anchors.verticalCenter: parent.verticalCenter
                    width: wifiRow.width + 16
                    height: root.barHeight - 8
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: root.popup === "wifi" ? 0.12 : (wifiHover.containsMouse ? 0.07 : 0)
                    }
                    Readout {
                        id: wifiRow
                        anchors.centerIn: parent
                        label: "NET"
                        value: root.wifiSignal < 0 ? "--" : root.wifiSignal + "%"
                        valueColor: root.wifiSignal < 0 ? root.muted : root.cream
                    }
                    MouseArea {
                        id: wifiHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.toggle("wifi", wifiButton)
                    }
                }

                // --- VPN : clic = couper ou relancer le tunnel vers le VPS ---
                Item {
                    id: vpnButton
                    visible: root.shows("vpn") || root.vpnOn || root.vpnBusy
                    anchors.verticalCenter: parent.verticalCenter
                    width: vpnRow.width + 16
                    height: root.barHeight - 8
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: vpnHover.containsMouse ? 0.07 : 0
                    }
                    Readout {
                        id: vpnRow
                        anchors.centerIn: parent
                        label: "VPN"
                        value: root.vpnBusy ? "..." : (root.vpnOn ? "ON" : "OFF")
                        valueColor: root.vpnBusy ? root.cream : (root.vpnOn ? root.accent : root.muted)
                    }
                    MouseArea {
                        id: vpnHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.vpnToggle()
                    }
                }

                // --- Feux de navigation : clic = activer/désactiver la teinte du soir ---
                Item {
                    id: navButton
                    visible: root.shows("nav") || root.navNight
                    anchors.verticalCenter: parent.verticalCenter
                    width: navRow.width + 16
                    height: root.barHeight - 8
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: navHover.containsMouse ? 0.07 : 0
                    }
                    Readout {
                        id: navRow
                        anchors.centerIn: parent
                        label: "NAV"
                        value: root.navNight ? "ON" : (usage.navEnabled ? "AUTO" : "OFF")
                        valueColor: root.navNight ? "#f5a35a" : root.muted
                    }
                    MouseArea {
                        id: navHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.navToggle()
                    }
                }

                // --- Bluetooth : clic = appareils ---
                Item {
                    id: btButton
                    visible: root.btAdapter !== null && (root.shows("bt") || root.popup === "bluetooth")
                    anchors.verticalCenter: parent.verticalCenter
                    width: btRow.width + 16
                    height: root.barHeight - 8
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: root.popup === "bluetooth" ? 0.12 : (btHover.containsMouse ? 0.07 : 0)
                    }
                    Readout {
                        id: btRow
                        anchors.centerIn: parent
                        label: "BT"
                        value: !root.btOn ? "OFF" : (root.btConnected.length > 0 ? String(root.btConnected.length) : "ON")
                        valueColor: root.btConnected.length > 0 ? root.accent : (root.btOn ? root.cream : root.muted)
                    }
                    MouseArea {
                        id: btHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.toggle("bluetooth", btButton)
                    }
                }

                // --- Son : clic = panneau de réglage, molette = volume ---
                Item {
                    id: volumeButton
                    visible: root.shows("vol") || root.popup === "volume"
                    anchors.verticalCenter: parent.verticalCenter
                    width: volumeRow.width + 16
                    height: root.barHeight - 8

                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: root.popup === "volume" ? 0.12 : (volumeHover.containsMouse ? 0.07 : 0)
                    }
                    Readout {
                        id: volumeRow
                        anchors.centerIn: parent
                        label: "VOL"
                        value: root.mutedOut ? "MUET" : String(root.volume)
                        valueColor: root.mutedOut ? root.muted : root.cream
                    }
                    MouseArea {
                        id: volumeHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.MiddleButton)
                                root.toggleMute();
                            else
                                root.toggle("volume", volumeButton);
                        }
                        onWheel: wheel => root.setVolume(root.volumeRaw + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
                    }
                }

                // --- Batterie : clic = détails et mode d'énergie ---
                Item {
                    id: batteryButton
                    visible: (root.battery && root.battery.isPresent) && (root.shows("bat") || root.popup === "battery")
                    anchors.verticalCenter: parent.verticalCenter
                    width: batteryRow.width + 16
                    height: root.barHeight - 8
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: root.popup === "battery" ? 0.12 : (batteryHover.containsMouse ? 0.07 : 0)
                    }
                    Readout {
                        id: batteryRow
                        anchors.centerIn: parent
                        label: "BAT"
                        value: root.batteryPct + (root.charging ? "+" : "")
                        valueColor: root.batteryPct <= 15 && !root.charging ? Qt.color("#ff8fa3") : root.cream
                    }
                    MouseArea {
                        id: batteryHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.toggle("battery", batteryButton)
                    }
                }

                // --- Musique : la pastille porte la pochette, comme la boîte à paroles ---
                Item {
                    id: music
                    // Sous 80 px il ne resterait que des points de suspension : on le retire.
                    visible: root.player !== null && (root.player.trackTitle || "") !== "" && rightGroup.musicRoom >= 80
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property int vizW: root.showVisualizer ? root.vizBars * 4 + 6 : 0
                    width: Math.max(0, Math.min(300 + vizW, label.implicitWidth + 30 + vizW, rightGroup.musicRoom))
                    height: root.barHeight - 10

                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: Qt.rgba(1, 0.97, 0.94, musicHover.containsMouse ? 0.14 : 0.07)
                    }
                    // Visualiseur : à plat et pâle quand la musique est en pause.
                    Row {
                        visible: root.showVisualizer
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        height: 14
                        spacing: 2
                        Repeater {
                            model: root.vizBars
                            Rectangle {
                                required property int index
                                readonly property real level: root.vizLevels.length > index ? root.vizLevels[index] : 0
                                anchors.bottom: parent.bottom
                                width: 2
                                height: Math.max(2, Math.round(14 * level))
                                color: root.accent
                                opacity: root.vizLevels.length > 0 ? 0.55 + 0.45 * level : 0.3
                            }
                        }
                    }
                    Text {
                        id: label
                        anchors.verticalCenter: parent.verticalCenter
                        x: 15 + music.vizW
                        width: Math.min(implicitWidth, Math.max(0, music.width - 30 - music.vizW))
                        text: root.player ? (root.player.trackTitle + (root.player.trackArtist ? "  —  " + root.player.trackArtist : "")) : ""
                        color: root.cream
                        opacity: root.player && root.player.isPlaying ? 1 : 0.6
                        font.family: root.serif
                        font.italic: true
                        font.pixelSize: 13
                        font.variableAxes: ({
                                "wght": 520,
                                "opsz": 24,
                                "SOFT": 60
                            })
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        id: musicHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        // Clic gauche : lecture/pause. Clic droit : masquer/afficher les paroles.
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                root.toggleLyrics();
                            else if (root.player && root.player.canTogglePlaying)
                                root.player.togglePlaying();
                        }
                    }
                }

                // --- Alimentation : verrouiller, veille, déconnexion, redémarrer, éteindre ---
                Item {
                    id: powerButton
                    anchors.verticalCenter: parent.verticalCenter
                    width: powerLabel.width + 16
                    height: root.barHeight - 8
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: root.popup === "power" ? 0.12 : (powerHover.containsMouse ? 0.07 : 0)
                    }
                    Text {
                        id: powerLabel
                        anchors.centerIn: parent
                        text: "PWR"
                        color: root.popup === "power" || powerHover.containsMouse ? root.accent : root.cream
                        opacity: root.popup === "power" || powerHover.containsMouse ? 1 : 0.6
                        font.family: root.sans
                        font.pixelSize: 10
                        font.letterSpacing: 1.4
                    }
                    MouseArea {
                        id: powerHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            if (root.popup === "power") {
                                root.popup = "";
                            } else {
                                root.popupCenter = powerButton.mapToItem(null, powerButton.width / 2, 0).x;
                                root.popup = "power";
                            }
                        }
                    }
                }

                // --- Chevron (au bord droit) : replie ou déplie les relevés secondaires ---
                Item {
                    visible: root.foldable.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: root.barHeight - 8
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: foldHover.containsMouse ? 0.07 : 0
                    }
                    Text {
                        anchors.centerIn: parent
                        text: usage.folded ? "‹" : "›"
                        color: foldHover.containsMouse ? root.accent : root.cream
                        opacity: foldHover.containsMouse ? 1 : 0.5
                        font.family: root.sans
                        font.pixelSize: 14
                    }
                    MouseArea {
                        id: foldHover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.toggleFold()
                    }
                }

            }
        }
    }

    // ---------- Panneaux déroulants ----------
    // Une fenêtre invisible couvre l'écran tant qu'un panneau est ouvert :
    // un clic à côté, ou Échap, le referme.
    PanelWindow {
        id: overlay

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pochette-popup"
        WlrLayershell.keyboardFocus: root.popup === "launcher" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        visible: root.popup !== ""
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        BackgroundEffect.blurRegion: Region {
            item: card
            radius: root.panelRadius
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: root.popup = ""
        }

        Rectangle {
            id: card
            readonly property real wanted: root.popupCenter - width / 2
            x: Math.max(root.gap, Math.min(overlay.width - width - root.gap, wanted))
            y: root.popup === "launcher" ? Math.round(overlay.height * 0.2) : root.topGap + root.barHeight + 8
            readonly property Item panel: root.popup === "calendar" ? calendar : root.popup === "wifi" ? wifiPanel : root.popup === "battery" ? batteryPanel : root.popup === "bluetooth" ? btPanel : root.popup === "notifications" ? notifPanel : root.popup === "launcher" ? launcherPanel : root.popup === "power" ? powerPanel : root.popup === "system" ? systemPanel : volumePanel
            width: root.popup === "launcher" ? 600 : root.popup === "power" ? 280 : root.popup === "system" ? 400 : root.popup === "notifications" ? 360 : (root.popup === "calendar" || root.popup === "battery" ? 300 : 320)
            height: panel.height + 58
            radius: root.panelRadius
            color: root.withAlpha(root.ink, 0.92)
            border.width: 1
            border.color: Qt.rgba(1, 0.97, 0.94, 0.07)
            focus: true
            Keys.onEscapePressed: root.popup = ""

            CoverFill {}

            Brackets {
                arm: 12
                tint: root.accent
                strength: 0.8
            }

            // Bandeau de désignation : bandes de signalisation, code du panneau, graduations
            Item {
                id: strip
                z: 1
                x: 18
                y: 12
                width: parent.width - 36
                height: 18
                Hazard {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 44
                    height: 8
                    tint: root.popup === "power" ? Qt.color("#ff8fa3") : root.accent
                }
                Text {
                    x: 54
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 54
                    elide: Text.ElideRight
                    text: root.panelCodes[root.popup] || ""
                    color: root.popup === "power" ? "#ff8fa3" : root.accent
                    font.family: root.sans
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.8
                }
                Ticks {
                    y: parent.height + 2
                    width: parent.width
                    height: 5
                }
            }

            // Un clic dans le panneau ne le referme pas.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            // ===== Panneau du son =====
            Column {
                id: volumePanel
                visible: root.popup === "volume"
                x: 18
                y: 40
                width: parent.width - 36
                spacing: 14

                Item {
                    width: parent.width
                    height: 34
                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        text: "SON"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        text: root.mutedOut ? "coupé" : root.volume + " %"
                        color: root.cream
                        opacity: root.mutedOut ? 0.6 : 1
                        font.family: root.sans
                        font.italic: root.mutedOut
                        font.pixelSize: 26
                    }
                }

                // Curseur de volume, avec le bouton pour couper le son.
                Row {
                    width: parent.width
                    spacing: 12

                    Item {
                        width: 26
                        height: 26
                        Rectangle {
                            anchors.fill: parent
                            radius: 3
                            color: root.cream
                            opacity: muteHover.containsMouse ? 0.16 : 0.08
                        }
                        Text {
                            anchors.centerIn: parent
                            text: root.glyph(root.mutedOut ? 0xF0581 : 0xF057E)
                            color: root.mutedOut ? root.muted : root.cream
                            font.family: root.glyphs
                            font.pixelSize: 15
                        }
                        MouseArea {
                            id: muteHover
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.toggleMute()
                        }
                    }

                    Item {
                        id: slider
                        width: parent.width - 38
                        height: 26
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 6
                            radius: 3
                            color: root.cream
                            opacity: 0.14
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width * Math.min(1, root.volumeRaw)
                            height: 6
                            radius: 3
                            color: root.mutedOut ? root.muted : root.accent
                        }
                        Rectangle {
                            x: parent.width * Math.min(1, root.volumeRaw) - width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14
                            height: 14
                            radius: 2
                            color: root.cream
                        }
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            function apply(mx) {
                                root.setVolume((mx - 6) / slider.width);
                            }
                            onPressed: mouse => apply(mouse.x)
                            onPositionChanged: mouse => {
                                if (pressed)
                                    apply(mouse.x);
                            }
                            onWheel: wheel => root.setVolume(root.volumeRaw + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
                        }
                    }
                }

                // Sorties audio : un clic choisit où le son part.
                Column {
                    width: parent.width
                    spacing: 2
                    visible: root.outputs.length > 0

                    Text {
                        text: "SORTIE"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                        bottomPadding: 6
                    }
                    Repeater {
                        model: root.outputs
                        Item {
                            required property var modelData
                            readonly property bool current: root.sink !== null && modelData.id === root.sink.id
                            width: parent.width
                            height: 30
                            Rectangle {
                                anchors.fill: parent
                                radius: 3
                                color: root.cream
                                opacity: parent.current ? 0.10 : (outHover.containsMouse ? 0.06 : 0)
                            }
                            Rectangle {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: 6
                                radius: 3
                                color: root.accent
                                visible: parent.current
                            }
                            Text {
                                x: 26
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 36
                                text: modelData.description || modelData.nickname || modelData.name
                                color: root.cream
                                opacity: parent.current ? 1 : 0.7
                                font.family: root.sans
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            MouseArea {
                                id: outHover
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: Pipewire.preferredDefaultAudioSink = modelData
                            }
                        }
                    }
                }
            }

            // ===== Panneau du wifi =====
            Column {
                id: wifiPanel
                visible: root.popup === "wifi"
                x: 18
                y: 40
                width: parent.width - 36
                spacing: 12

                Item {
                    width: parent.width
                    height: 34
                    Text {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        text: "WIFI"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                    }
                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        width: parent.width - 60
                        text: !root.wifiOn ? "éteint" : (root.wifiName || "pas connecté")
                        color: root.cream
                        opacity: root.wifiName ? 1 : 0.6
                        font.family: root.sans
                        font.italic: !root.wifiName
                        font.pixelSize: 19
                        elide: Text.ElideRight
                    }
                    // Interrupteur du wifi
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 42
                        height: 24
                        radius: 3
                        color: root.wifiOn ? root.accent : root.withAlpha(root.cream, 0.16)
                        Rectangle {
                            x: root.wifiOn ? parent.width - width - 3 : 3
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18
                            height: 18
                            radius: 3
                            color: root.wifiOn ? root.ink : root.cream
                            Behavior on x {
                                NumberAnimation {
                                    duration: 160
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.wifiToggle()
                        }
                    }
                }

                Column {
                    width: parent.width
                    spacing: 2
                    visible: root.wifiOn

                    Text {
                        visible: root.wifiNetworks.length === 0
                        text: "Recherche des réseaux…"
                        color: root.cream
                        opacity: 0.6
                        font.family: root.sans
                        font.pixelSize: 12
                        height: 30
                        verticalAlignment: Text.AlignVCenter
                    }

                    Repeater {
                        model: root.wifiNetworks
                        Column {
                            id: netItem
                            required property var modelData
                            readonly property bool asking: root.wifiAskFor === modelData.ssid
                            width: parent.width
                            spacing: 4

                            Item {
                                width: parent.width
                                height: 32
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 3
                                    color: root.cream
                                    opacity: netItem.modelData.active ? 0.10 : (netHover.containsMouse ? 0.06 : 0)
                                }
                                Rectangle {
                                    x: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6
                                    height: 6
                                    radius: 3
                                    color: root.accent
                                    visible: netItem.modelData.active
                                }
                                Text {
                                    x: 26
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 96
                                    text: netItem.modelData.ssid
                                    color: root.cream
                                    opacity: netItem.modelData.active ? 1 : 0.78
                                    font.family: root.sans
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                Text {
                                    anchors.right: bars.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: netItem.modelData.secure
                                    text: root.glyph(0xF033E)
                                    color: root.cream
                                    opacity: netItem.modelData.known ? 0.35 : 0.7
                                    font.family: root.glyphs
                                    font.pixelSize: 12
                                }
                                // Force du signal : quatre barres
                                Row {
                                    id: bars
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Repeater {
                                        model: 4
                                        Rectangle {
                                            required property int index
                                            anchors.bottom: parent.bottom
                                            width: 3
                                            height: 4 + index * 3
                                            radius: 1
                                            color: root.cream
                                            opacity: netItem.modelData.signal > index * 25 ? 0.9 : 0.2
                                        }
                                    }
                                }
                                MouseArea {
                                    id: netHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: root.wifiConnect(netItem.modelData, "")
                                }
                            }

                            // Mot de passe, demandé seulement pour un réseau jamais utilisé
                            Rectangle {
                                visible: netItem.asking
                                width: parent.width
                                height: 32
                                radius: 3
                                color: root.withAlpha(root.cream, 0.08)
                                border.width: 1
                                border.color: root.withAlpha(root.accent, 0.6)
                                TextInput {
                                    id: passwordInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    verticalAlignment: TextInput.AlignVCenter
                                    echoMode: TextInput.Password
                                    color: root.cream
                                    font.family: root.sans
                                    font.pixelSize: 12
                                    clip: true
                                    onVisibleChanged: if (visible) {
                                        text = "";
                                        forceActiveFocus();
                                    }
                                    onAccepted: root.wifiConnect(netItem.modelData, text)
                                    Keys.onEscapePressed: root.wifiAskFor = ""
                                    Text {
                                        visible: passwordInput.text === ""
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Mot de passe, puis Entrée"
                                        color: root.cream
                                        opacity: 0.45
                                        font: passwordInput.font
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: root.wifiMessage !== ""
                    width: parent.width
                    text: root.wifiMessage
                    color: root.wifiMessage.startsWith("Connexion impossible") ? "#ff8fa3" : root.cream
                    opacity: 0.85
                    font.family: root.sans
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                }
            }

            // ===== Panneau de la batterie =====
            Column {
                id: batteryPanel
                visible: root.popup === "battery"
                x: 18
                y: 40
                width: parent.width - 36
                spacing: 14

                Item {
                    width: parent.width
                    height: 34
                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        text: "BATTERIE"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        text: root.batteryPct + " %"
                        color: root.batteryPct <= 15 && !root.charging ? "#ff8fa3" : root.cream
                        font.family: root.sans
                        font.pixelSize: 26
                    }
                }

                // Jauge
                Item {
                    width: parent.width
                    height: 6
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: root.cream
                        opacity: 0.14
                    }
                    Rectangle {
                        width: parent.width * Math.min(1, root.batteryPct / 100)
                        height: parent.height
                        radius: 3
                        color: root.batteryPct <= 15 && !root.charging ? "#ff8fa3" : root.accent
                    }
                }

                Column {
                    width: parent.width
                    spacing: 4
                    Text {
                        text: root.batteryStatus
                        color: root.cream
                        font.family: root.sans
                        font.pixelSize: 12
                    }
                    Text {
                        visible: root.battery && Math.abs(root.battery.changeRate) > 0.05
                        text: root.battery ? "Puissance : " + Math.abs(root.battery.changeRate).toFixed(1).replace(".", ",") + " W" : ""
                        color: root.cream
                        opacity: 0.65
                        font.family: root.sans
                        font.pixelSize: 11
                    }
                    Text {
                        visible: root.battery && root.battery.healthSupported
                        text: root.battery ? "Santé de la batterie : " + Math.round(root.battery.healthPercentage) + " %" : ""
                        color: root.cream
                        opacity: 0.65
                        font.family: root.sans
                        font.pixelSize: 11
                    }
                }

                // Luminosité de l'écran
                Column {
                    width: parent.width
                    spacing: 6
                    visible: root.brightness >= 0
                    Text {
                        text: "LUMINOSITÉ"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                    }
                    Item {
                        id: brightSlider
                        width: parent.width
                        height: 22
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 6
                            radius: 3
                            color: root.cream
                            opacity: 0.14
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width * Math.max(0, Math.min(1, root.brightness))
                            height: 6
                            radius: 3
                            color: root.accent
                        }
                        Rectangle {
                            x: parent.width * Math.max(0, Math.min(1, root.brightness)) - width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14
                            height: 14
                            radius: 2
                            color: root.cream
                        }
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            onPressed: mouse => root.setBrightness((mouse.x - 6) / brightSlider.width)
                            onPositionChanged: mouse => {
                                if (pressed)
                                    root.setBrightness((mouse.x - 6) / brightSlider.width);
                            }
                            onWheel: wheel => root.setBrightness(root.brightness + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
                        }
                    }
                }

                // Mode d'énergie
                Column {
                    width: parent.width
                    spacing: 6
                    Text {
                        text: "MODE D'ÉNERGIE"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                    }
                    Rectangle {
                        width: parent.width
                        height: 32
                        radius: 3
                        color: root.withAlpha(root.cream, 0.08)
                        Row {
                            id: profileRow
                            readonly property var choices: [
                                {
                                    label: "Économie",
                                    value: PowerProfile.PowerSaver
                                },
                                {
                                    label: "Équilibré",
                                    value: PowerProfile.Balanced
                                }
                            ].concat(PowerProfiles.hasPerformanceProfile ? [
                                {
                                    label: "Performance",
                                    value: PowerProfile.Performance
                                }
                            ] : [])
                            anchors.fill: parent
                            anchors.margins: 3
                            Repeater {
                                model: profileRow.choices
                                Item {
                                    required property var modelData
                                    readonly property bool current: PowerProfiles.profile === modelData.value
                                    width: profileRow.width / profileRow.choices.length
                                    height: profileRow.height
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 3
                                        color: parent.current ? root.accent : root.cream
                                        opacity: parent.current ? 1 : (profileHover.containsMouse ? 0.08 : 0)
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        text: parent.modelData.label
                                        color: parent.current ? root.ink : root.cream
                                        opacity: parent.current ? 1 : 0.8
                                        font.family: root.sans
                                        font.pixelSize: 11
                                        font.weight: parent.current ? Font.DemiBold : Font.Normal
                                    }
                                    MouseArea {
                                        id: profileHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: PowerProfiles.profile = parent.modelData.value
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ===== Panneau du Bluetooth =====
            Column {
                id: btPanel
                visible: root.popup === "bluetooth"
                x: 18
                y: 40
                width: parent.width - 36
                spacing: 12

                Item {
                    width: parent.width
                    height: 34
                    Text {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        text: "BLUETOOTH"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                    }
                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        width: parent.width - 60
                        text: !root.btOn ? "éteint" : (root.btConnected.length > 0 ? root.btConnected[0].name : "aucun appareil")
                        color: root.cream
                        opacity: root.btConnected.length > 0 ? 1 : 0.6
                        font.family: root.sans
                        font.italic: root.btConnected.length === 0
                        font.pixelSize: 19
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 42
                        height: 24
                        radius: 3
                        color: root.btOn ? root.accent : root.withAlpha(root.cream, 0.16)
                        Rectangle {
                            x: root.btOn ? parent.width - width - 3 : 3
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18
                            height: 18
                            radius: 3
                            color: root.btOn ? root.ink : root.cream
                            Behavior on x {
                                NumberAnimation {
                                    duration: 160
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: if (root.btAdapter) root.btAdapter.enabled = !root.btAdapter.enabled
                        }
                    }
                }

                Column {
                    width: parent.width
                    spacing: 2
                    visible: root.btOn

                    Text {
                        visible: root.btDevices.length === 0
                        width: parent.width
                        text: "Aucun appareil associé. L'association d'un nouvel appareil se fait dans les Paramètres."
                        color: root.cream
                        opacity: 0.6
                        font.family: root.sans
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }

                    Repeater {
                        model: root.btDevices
                        Item {
                            id: btItem
                            required property var modelData
                            width: parent.width
                            height: 34
                            Rectangle {
                                anchors.fill: parent
                                radius: 3
                                color: root.cream
                                opacity: btItem.modelData.connected ? 0.10 : (btItemHover.containsMouse ? 0.06 : 0)
                            }
                            Rectangle {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: 6
                                radius: 3
                                color: root.accent
                                visible: btItem.modelData.connected
                            }
                            Text {
                                x: 26
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 110
                                text: btItem.modelData.name || btItem.modelData.deviceName
                                color: root.cream
                                opacity: btItem.modelData.connected ? 1 : 0.78
                                font.family: root.sans
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: btItem.modelData.state === BluetoothDeviceState.Connecting ? "connexion…" : btItem.modelData.state === BluetoothDeviceState.Disconnecting ? "déconnexion…" : (btItem.modelData.connected && btItem.modelData.batteryAvailable ? Math.round(btItem.modelData.battery * 100) + " %" : (btItem.modelData.connected ? "connecté" : ""))
                                color: root.cream
                                opacity: 0.6
                                font.family: root.sans
                                font.pixelSize: 11
                            }
                            MouseArea {
                                id: btItemHover
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    if (btItem.modelData.connected)
                                        btItem.modelData.disconnect();
                                    else
                                        btItem.modelData.connect();
                                }
                            }
                        }
                    }
                }
            }

            // ===== Historique des notifications =====
            Column {
                id: notifPanel
                visible: root.popup === "notifications"
                x: 18
                y: 40
                width: parent.width - 36
                spacing: 12

                Item {
                    width: parent.width
                    height: 34
                    Text {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        text: "NOTIFICATIONS"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                    }
                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        text: root.history.length === 0 ? "rien de neuf" : (root.history.length === 1 ? "une en attente" : root.history.length + " en attente")
                        color: root.cream
                        opacity: root.history.length > 0 ? 1 : 0.6
                        font.family: root.sans
                        font.italic: true
                        font.pixelSize: 19
                    }
                    Rectangle {
                        visible: root.history.length > 0
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: clearLabel.width + 22
                        height: 26
                        radius: 3
                        color: root.withAlpha(root.cream, clearHover.containsMouse ? 0.16 : 0.08)
                        Text {
                            id: clearLabel
                            anchors.centerIn: parent
                            text: "Tout effacer"
                            color: root.cream
                            font.family: root.sans
                            font.pixelSize: 11
                        }
                        MouseArea {
                            id: clearHover
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.clearHistory()
                        }
                    }
                }

                Column {
                    width: parent.width
                    spacing: 4
                    Repeater {
                        model: root.history.slice(0, 6)
                        Item {
                            id: histItem
                            required property var modelData
                            width: parent.width
                            height: histText.height + 16
                            Rectangle {
                                anchors.fill: parent
                                radius: 3
                                color: root.cream
                                opacity: histHover.containsMouse ? 0.10 : 0.05
                            }
                            Column {
                                id: histText
                                x: 12
                                y: 8
                                width: parent.width - 24
                                spacing: 2
                                Text {
                                    width: parent.width
                                    text: (histItem.modelData.appName || "").toUpperCase()
                                    color: root.cream
                                    opacity: 0.55
                                    font.family: root.sans
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 1.4
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width
                                    text: histItem.modelData.summary
                                    color: root.cream
                                    font.family: root.sans
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    visible: text !== ""
                                    width: parent.width
                                    text: histItem.modelData.body
                                    textFormat: Text.StyledText
                                    color: root.cream
                                    opacity: 0.7
                                    font.family: root.sans
                                    font.pixelSize: 11
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }
                            // Un clic retire la notification de l'historique.
                            MouseArea {
                                id: histHover
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: histItem.modelData.dismiss()
                            }
                        }
                    }
                    Text {
                        visible: root.history.length > 6
                        text: "et " + (root.history.length - 6) + " de plus"
                        color: root.cream
                        opacity: 0.55
                        font.family: root.sans
                        font.pixelSize: 11
                    }
                }

                // Ne pas déranger
                Item {
                    width: parent.width
                    height: 26
                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Ne pas déranger"
                        color: root.cream
                        opacity: 0.85
                        font.family: root.sans
                        font.pixelSize: 12
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 42
                        height: 24
                        radius: 3
                        color: root.doNotDisturb ? root.accent : root.withAlpha(root.cream, 0.16)
                        Rectangle {
                            x: root.doNotDisturb ? parent.width - width - 3 : 3
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18
                            height: 18
                            radius: 3
                            color: root.doNotDisturb ? root.ink : root.cream
                            Behavior on x {
                                NumberAnimation {
                                    duration: 160
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.doNotDisturb = !root.doNotDisturb
                        }
                    }
                }
            }

            // ===== Lanceur d'applications =====
            Column {
                id: launcherPanel
                visible: root.popup === "launcher"
                x: 18
                y: 40
                width: parent.width - 36
                spacing: 12
                onVisibleChanged: if (visible) {
                    launcherInput.text = "";
                    launcherInput.forceActiveFocus();
                }

                Item {
                    width: parent.width
                    height: 14
                    Text {
                        anchors.left: parent.left
                        text: "ENGAGER"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                    }
                    Text {
                        anchors.right: parent.right
                        text: root.mode === "files" ? "FICHIERS" : root.mode === "clip" ? "PRESSE-PAPIERS" : root.mode === "web" ? "WEB" : root.mode === "cmd" ? "COMMANDE" : (root.query.trim() === "" ? root.apps.length + " APPLICATIONS" : root.results.length + (root.results.length > 1 ? " RÉSULTATS" : " RÉSULTAT"))
                        color: root.cream
                        opacity: 0.45
                        font.family: root.sans
                        font.pixelSize: 10
                        font.letterSpacing: 1.4
                    }
                }

                // Ligne de saisie, façon invite de terminal
                Item {
                    width: parent.width
                    height: 34
                    Text {
                        id: launcherPrompt
                        anchors.verticalCenter: parent.verticalCenter
                        text: "▸"
                        color: root.accent
                        font.family: root.sans
                        font.pixelSize: 18
                    }
                    TextInput {
                        id: launcherInput
                        anchors.left: launcherPrompt.right
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.cream
                        selectionColor: root.accent
                        selectedTextColor: root.ink
                        font.family: root.sans
                        font.pixelSize: 18
                        clip: true
                        onTextChanged: root.query = text
                        onAccepted: root.launch(root.results[root.selected])
                        Keys.onEscapePressed: root.popup = ""
                        Keys.onDownPressed: root.selected = Math.min(root.results.length - 1, root.selected + 1)
                        Keys.onUpPressed: root.selected = Math.max(0, root.selected - 1)
                        Keys.onTabPressed: root.selected = (root.selected + 1) % Math.max(1, root.results.length)
                        Text {
                            visible: launcherInput.text === ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: "application, calcul, ou f / p / w / > …"
                            color: root.cream
                            opacity: 0.35
                            font: launcherInput.font
                        }
                    }
                }
                Rectangle {
                    width: parent.width
                    height: 1
                    color: root.cream
                    opacity: 0.25
                }

                Column {
                    width: parent.width
                    spacing: 2

                    Text {
                        visible: root.results.length === 0
                        height: 34
                        verticalAlignment: Text.AlignVCenter
                        text: root.mode === "files" ? (root.term.length < 2 ? "Tape au moins deux lettres du nom du fichier." : "Aucun fichier trouvé.") : root.mode === "clip" ? "Rien dans le presse-papiers." : root.mode === "web" ? "Tape ta recherche." : root.mode === "cmd" ? "Tape la commande à exécuter." : "Aucune application ne correspond."
                        color: root.cream
                        opacity: 0.6
                        font.family: root.sans
                        font.pixelSize: 12
                    }

                    Repeater {
                        model: root.results
                        Item {
                            id: appRow
                            required property var modelData
                            required property int index
                            readonly property bool current: index === root.selected
                            width: parent.width
                            height: 38
                            Rectangle {
                                anchors.fill: parent
                                radius: 3
                                color: root.cream
                                opacity: appRow.current ? 0.12 : 0
                            }
                            Rectangle {
                                visible: appRow.current
                                width: 2
                                height: parent.height - 12
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.accent
                            }
                            IconImage {
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                implicitSize: 22
                                source: Quickshell.iconPath(appRow.modelData.icon || "application-x-executable", "application-x-executable")
                            }
                            Text {
                                id: appName
                                x: 46
                                anchors.verticalCenter: parent.verticalCenter
                                text: appRow.modelData.name
                                color: root.cream
                                font.family: root.sans
                                font.pixelSize: 13
                                font.weight: appRow.current ? Font.DemiBold : Font.Normal
                            }
                            Text {
                                anchors.left: appName.right
                                anchors.leftMargin: 14
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: appRow.modelData.genericName || ""
                                color: root.cream
                                opacity: 0.4
                                font.family: root.sans
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignRight
                            }
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                onEntered: root.selected = appRow.index
                                onClicked: root.launch(appRow.modelData)
                            }
                        }
                    }
                }

                Text {
                    text: "f fichiers   p presse-papiers   w web   > commande   = calcul"
                    color: root.cream
                    opacity: 0.4
                    font.family: root.sans
                    font.pixelSize: 10
                    font.letterSpacing: 1.2
                }
            }

            // ===== Tableau de bord système =====
            component Gauge: Item {
                property string label
                property string value
                property real ratio: 0
                property color tint: root.accent
                width: parent.width
                height: 30
                Text {
                    anchors.left: parent.left
                    text: parent.label
                    color: root.cream
                    opacity: 0.62
                    font.family: root.sans
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.6
                }
                Text {
                    anchors.right: parent.right
                    text: parent.value
                    color: root.cream
                    font.family: root.sans
                    font.pixelSize: 11
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 4
                    color: root.cream
                    opacity: 0.14
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width * Math.max(0, Math.min(1, parent.ratio))
                    height: 4
                    color: parent.tint
                    Behavior on width {
                        NumberAnimation {
                            duration: 400
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            Column {
                id: systemPanel
                visible: root.popup === "system"
                x: 18
                y: 40
                width: parent.width - 36
                spacing: 14

                // En-tête : processeur en grand, charge et durée d'allumage
                Item {
                    width: parent.width
                    height: 40
                    Column {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        spacing: 3
                        Text {
                            text: "PROCESSEUR"
                            color: root.cream
                            opacity: 0.62
                            font.family: root.sans
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.6
                        }
                        Text {
                            text: "charge " + root.sys.load.toFixed(2).replace(".", ",") + "  ·  allumé " + root.uptimeText(root.sys.uptime)
                            color: root.cream
                            opacity: 0.5
                            font.family: root.sans
                            font.pixelSize: 10
                        }
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        spacing: 14
                        Text {
                            visible: root.sys.temp !== null
                            anchors.baseline: cpuBig.baseline
                            text: root.sys.temp + " °C"
                            color: root.heat(root.sys.temp || 0, 80, 92)
                            font.family: root.sans
                            font.pixelSize: 13
                        }
                        Text {
                            id: cpuBig
                            text: Math.round(root.sys.cpu) + " %"
                            color: root.heat(root.sys.cpu, 70, 90)
                            font.family: root.sans
                            font.pixelSize: 26
                        }
                    }
                }

                // Historique du processeur : deux minutes, une barre par relevé
                Item {
                    width: parent.width
                    height: 44
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: root.cream
                        opacity: 0.2
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        spacing: 2
                        Repeater {
                            model: root.cpuHistory
                            Rectangle {
                                required property var modelData
                                anchors.bottom: parent.bottom
                                width: (systemPanel.width - 59 * 2) / 60
                                height: Math.max(1, 43 * modelData / 100)
                                color: root.heat(modelData, 70, 90) === root.cream ? root.accent : root.heat(modelData, 70, 90)
                                opacity: 0.85
                            }
                        }
                    }
                }

                // Un trait par cœur
                Column {
                    width: parent.width
                    spacing: 5
                    Text {
                        text: root.sys.cores.length + " CŒURS"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                    }
                    Row {
                        id: coreRow
                        width: parent.width
                        height: 22
                        spacing: 3
                        Repeater {
                            model: root.sys.cores
                            Item {
                                required property var modelData
                                width: (coreRow.width - (root.sys.cores.length - 1) * 3) / Math.max(1, root.sys.cores.length)
                                height: coreRow.height
                                Rectangle {
                                    anchors.fill: parent
                                    color: root.cream
                                    opacity: 0.10
                                }
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: Math.max(1, parent.height * parent.modelData / 100)
                                    color: root.heat(parent.modelData, 70, 90) === root.cream ? root.accent : root.heat(parent.modelData, 70, 90)
                                    Behavior on height {
                                        NumberAnimation {
                                            duration: 400
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Gauge {
                    label: "MÉMOIRE"
                    value: root.gigas(root.sys.memUsed) + " / " + root.gigas(root.sys.memTotal) + " Go"
                    ratio: root.sys.memUsed / root.sys.memTotal
                    tint: ratio > 0.9 ? "#ff8fa3" : root.accent
                }
                Gauge {
                    visible: root.sys.swapTotal > 0
                    label: "ÉCHANGE"
                    value: root.gigas(root.sys.swapUsed) + " / " + root.gigas(root.sys.swapTotal) + " Go"
                    ratio: root.sys.swapTotal > 0 ? root.sys.swapUsed / root.sys.swapTotal : 0
                    tint: root.muted
                }
                Gauge {
                    label: "DISQUE"
                    value: root.gigas(root.sys.diskUsed) + " / " + root.gigas(root.sys.diskTotal) + " Go"
                    ratio: root.sys.diskUsed / root.sys.diskTotal
                    tint: ratio > 0.9 ? "#ff8fa3" : root.accent
                }

                // Réseau
                Item {
                    width: parent.width
                    height: 16
                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "RÉSEAU"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "↓ " + root.rate(root.sys.rx) + "    ↑ " + root.rate(root.sys.tx)
                        color: root.cream
                        font.family: root.sans
                        font.pixelSize: 11
                    }
                }

                // Processus les plus gourmands
                Column {
                    width: parent.width
                    spacing: 3
                    Text {
                        text: "PROCESSUS"
                        color: root.cream
                        opacity: 0.62
                        font.family: root.sans
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                        bottomPadding: 3
                    }
                    Repeater {
                        model: root.sys.top
                        Item {
                            id: procRow
                            required property var modelData
                            width: parent.width
                            height: 18
                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 150
                                text: procRow.modelData.name
                                color: root.cream
                                opacity: 0.9
                                font.family: root.sans
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 78
                                anchors.verticalCenter: parent.verticalCenter
                                text: procRow.modelData.cpu.toFixed(1).replace(".", ",") + " %"
                                color: root.heat(procRow.modelData.cpu, 80, 150)
                                font.family: root.sans
                                font.pixelSize: 11
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: procRow.modelData.mem >= 1073741824 ? root.gigas(procRow.modelData.mem) + " Go" : Math.round(procRow.modelData.mem / 1048576) + " Mo"
                                color: root.cream
                                opacity: 0.55
                                font.family: root.sans
                                font.pixelSize: 11
                            }
                        }
                    }
                    Text {
                        visible: root.sys.top.length === 0
                        text: "rien de notable"
                        color: root.cream
                        opacity: 0.5
                        font.family: root.sans
                        font.pixelSize: 11
                    }
                }
            }

            // ===== Alimentation =====
            Column {
                id: powerPanel
                visible: root.popup === "power"
                x: 18
                y: 40
                width: parent.width - 36
                spacing: 10

                Text {
                    text: "ALIMENTATION"
                    color: root.cream
                    opacity: 0.62
                    font.family: root.sans
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.6
                }
                Column {
                    width: parent.width
                    spacing: 2
                    Repeater {
                        model: root.powerActions
                        Item {
                            id: powerRow
                            required property var modelData
                            readonly property bool waiting: root.armed === modelData.id
                            width: parent.width
                            height: 36
                            Rectangle {
                                anchors.fill: parent
                                radius: 3
                                color: powerRow.waiting ? "#ff8fa3" : root.cream
                                opacity: powerRow.waiting ? 0.22 : (powerRowHover.containsMouse ? 0.10 : 0)
                            }
                            Rectangle {
                                visible: powerRow.waiting
                                width: 2
                                height: parent.height - 12
                                anchors.verticalCenter: parent.verticalCenter
                                color: "#ff8fa3"
                            }
                            Text {
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: powerRow.modelData.label
                                color: root.cream
                                font.family: root.sans
                                font.pixelSize: 13
                                font.weight: powerRow.waiting ? Font.DemiBold : Font.Normal
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: powerRow.waiting ? "CONFIRMER ?" : ""
                                color: "#ff8fa3"
                                font.family: root.sans
                                font.pixelSize: 10
                                font.letterSpacing: 1.4
                            }
                            MouseArea {
                                id: powerRowHover
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.power(powerRow.modelData)
                            }
                        }
                    }
                }
                Text {
                    width: parent.width
                    text: root.armed !== "" ? "Clique à nouveau pour confirmer." : "Déconnexion, redémarrage et arrêt demandent un second clic."
                    color: root.cream
                    opacity: 0.45
                    font.family: root.sans
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }
            }

            // ===== Calendrier =====
            Column {
                id: calendar
                visible: root.popup === "calendar"
                x: 18
                y: 40
                width: parent.width - 36
                spacing: 12

                Item {
                    width: parent.width
                    height: 30
                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.locale("fr_FR").toString(root.viewMonth, "MMMM yyyy")
                        color: root.cream
                        font.family: root.sans
                        font.italic: true
                        font.pixelSize: 20
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Repeater {
                            model: [-1, 1]
                            Item {
                                required property int modelData
                                width: 26
                                height: 26
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 3
                                    color: root.cream
                                    opacity: navHover.containsMouse ? 0.16 : 0.07
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: parent.modelData < 0 ? "‹" : "›"
                                    color: root.cream
                                    font.family: root.sans
                                    font.pixelSize: 16
                                }
                                MouseArea {
                                    id: navHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: root.shiftMonth(parent.modelData)
                                }
                            }
                        }
                    }
                }

                Grid {
                    columns: 7
                    width: parent.width
                    Repeater {
                        model: ["L", "M", "M", "J", "V", "S", "D"]
                        Text {
                            required property string modelData
                            width: calendar.width / 7
                            height: 22
                            text: modelData
                            color: root.cream
                            opacity: 0.5
                            horizontalAlignment: Text.AlignHCenter
                            font.family: root.sans
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.2
                        }
                    }
                    Repeater {
                        model: root.monthCells(root.viewMonth, clock.date)
                        Item {
                            required property var modelData
                            width: calendar.width / 7
                            height: 32
                            Rectangle {
                                anchors.centerIn: parent
                                width: 28
                                height: 28
                                radius: 3
                                color: root.accent
                                visible: parent.modelData.today
                            }
                            Text {
                                anchors.centerIn: parent
                                text: parent.modelData.day
                                color: parent.modelData.today ? root.ink : root.cream
                                opacity: parent.modelData.today ? 1 : (parent.modelData.inMonth ? 0.9 : 0.28)
                                font.family: root.sans
                                font.pixelSize: 12
                                font.weight: parent.modelData.today ? Font.Bold : Font.Normal
                            }
                        }
                    }
                }
            }
        }
    }

    // ---------- Bulles de notification ----------
    // En haut à droite, sous la barre. Seules les bulles reçoivent la souris.
    PanelWindow {
        id: bubbles

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "pochette-notifications"
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        visible: root.popups.length > 0
        anchors {
            top: true
            right: true
        }
        margins {
            top: root.topGap + root.barHeight + 8
            right: root.gap
        }
        implicitWidth: 380
        implicitHeight: Math.max(1, stack.height)

        mask: Region {
            item: stack
        }
        BackgroundEffect.blurRegion: Region {
            item: stack
            radius: root.panelRadius
        }

        Column {
            id: stack
            width: parent.width
            spacing: 8

            Repeater {
                model: root.popups
                Rectangle {
                    id: bubble
                    required property var modelData
                    readonly property bool critical: modelData.urgency === NotificationUrgency.Critical
                    readonly property string iconSource: root.notifIcon(modelData)

                    width: stack.width
                    height: inner.height + 28
                    radius: root.panelRadius
                    color: root.withAlpha(root.ink, 0.92)
                    border.width: 1
                    border.color: critical ? root.withAlpha(Qt.color("#ff8fa3"), 0.5) : Qt.rgba(1, 0.97, 0.94, 0.07)

                    CoverFill {}

                    Brackets {
                        arm: 11
                        tint: bubble.critical ? Qt.color("#ff8fa3") : root.accent
                        strength: 0.8
                    }

                    // Une notification urgente reste jusqu'à ce qu'on la ferme.
                    Timer {
                        running: !bubble.critical && !bubbleHover.containsMouse
                        interval: (bubble.modelData.expireTimeout > 0 ? Math.min(20, bubble.modelData.expireTimeout) : root.popupSeconds) * 1000
                        onTriggered: root.hidePopup(bubble.modelData)
                    }

                    // Clic gauche : masquer la bulle (elle reste dans l'historique).
                    // Clic droit : la supprimer.
                    MouseArea {
                        id: bubbleHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                bubble.modelData.dismiss();
                            else
                                root.hidePopup(bubble.modelData);
                        }
                    }

                    Row {
                        id: inner
                        x: 16
                        y: 14
                        width: parent.width - 32
                        spacing: 12

                        Image {
                            visible: bubble.iconSource !== ""
                            width: 36
                            height: 36
                            source: bubble.iconSource
                            sourceSize.width: 72
                            sourceSize.height: 72
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }

                        Column {
                            width: parent.width - (bubble.iconSource !== "" ? 48 : 0)
                            spacing: 3

                            Text {
                                width: parent.width
                                text: (bubble.critical ? "PRIORITAIRE  //  " : "MSG ENTRANT  //  ") + (bubble.modelData.appName || "").toUpperCase()
                                color: bubble.critical ? "#ff8fa3" : root.cream
                                opacity: bubble.critical ? 1 : 0.6
                                font.family: root.sans
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                font.letterSpacing: 1.5
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                text: bubble.modelData.summary
                                color: root.cream
                                font.family: root.sans
                                font.pixelSize: 16
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: text !== ""
                                width: parent.width
                                text: bubble.modelData.body
                                textFormat: Text.StyledText
                                color: root.cream
                                opacity: 0.78
                                font.family: root.sans
                                font.pixelSize: 12
                                wrapMode: Text.WordWrap
                                maximumLineCount: 4
                                elide: Text.ElideRight
                            }

                            // Boutons proposés par l'application
                            Flow {
                                visible: bubble.modelData.actions.length > 0
                                width: parent.width
                                spacing: 6
                                topPadding: 6
                                Repeater {
                                    model: bubble.modelData.actions
                                    Rectangle {
                                        id: actionButton
                                        required property var modelData
                                        visible: modelData.text !== ""
                                        width: actionLabel.width + 22
                                        height: 26
                                        radius: 3
                                        color: root.withAlpha(root.cream, actionHover.containsMouse ? 0.20 : 0.10)
                                        Text {
                                            id: actionLabel
                                            anchors.centerIn: parent
                                            text: actionButton.modelData.text
                                            color: root.cream
                                            font.family: root.sans
                                            font.pixelSize: 11
                                        }
                                        MouseArea {
                                            id: actionHover
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            onClicked: {
                                                actionButton.modelData.invoke();
                                                root.hidePopup(bubble.modelData);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
