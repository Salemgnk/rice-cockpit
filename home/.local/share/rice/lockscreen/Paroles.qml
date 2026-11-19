// Paroles synchronisées du morceau en cours, pour l'écran de verrouillage.
//
// Ce fichier est chargé à part par PochetteUi.qml : s'il contient une erreur ou si le
// réseau ne répond pas, rien ne s'affiche ici et la saisie du mot de passe n'est pas touchée.
// Les paroles viennent de LRCLIB, comme pour la boîte à paroles du bureau.
import QtQuick
import org.kde.plasma.private.mpris as Mpris

Item {
    id: paroles

    // Donnés par PochetteUi.qml
    property real u: 1
    property color cream: "#fff8ef"
    property color accent: "#f0b98d"
    property string serif: "Fraunces"

    // Secondes ; positif = paroles en avance. Un casque Bluetooth joue le son avec
    // environ 0,2 s de retard, que l'écran de verrouillage ne sait pas mesurer.
    property real offset: 0.0

    height: column.height
    opacity: synced && playing ? 1 : 0
    Behavior on opacity {
        NumberAnimation {
            duration: 400
        }
    }

    // ---------- Lecteur ----------
    Mpris.Mpris2Model {
        id: mpris
    }
    readonly property var player: mpris.currentPlayer
    readonly property string title: player ? (player.track || "") : ""
    readonly property string artist: player ? (player.artist || "") : ""
    readonly property string album: player ? (player.album || "") : ""
    readonly property real duration: player && player.length > 0 ? player.length / 1e6 : 0
    readonly property bool playing: player ? player.playbackStatus === Mpris.PlaybackStatus.Playing : false
    readonly property string trackKey: title + "\n" + artist

    // ---------- Position ----------
    // Le lecteur ne donne sa position que sur demande : on la redemande toutes les deux
    // secondes et on la fait avancer nous-mêmes entre deux relevés.
    property real basePos: 0            // secondes, au dernier relevé
    property double baseTime: Date.now()
    property double clock: Date.now()
    readonly property real pos: {
        const rate = player && player.rate > 0 ? player.rate : 1;
        return basePos + (playing ? (clock - baseTime) / 1000 * rate : 0) + offset;
    }
    function relever() {
        basePos = player ? player.position / 1e6 : 0;
        baseTime = Date.now();
        clock = baseTime;
    }
    Connections {
        target: paroles.player
        ignoreUnknownSignals: true
        function onPositionChanged() {
            paroles.relever();
        }
        function onPlaybackStatusChanged() {
            paroles.player.updatePosition();
            paroles.relever();
        }
    }
    onPlayerChanged: {
        if (player)
            player.updatePosition();
        relever();
    }
    Timer {
        interval: 200
        repeat: true
        running: paroles.playing && paroles.synced
        onTriggered: paroles.clock = Date.now()
    }
    Timer {
        interval: 2000
        repeat: true
        running: paroles.playing
        onTriggered: paroles.player.updatePosition()
    }

    // ---------- Paroles ----------
    property var lines: []
    readonly property bool synced: lines.length > 0
    readonly property int index: {
        let i = -1;
        for (let k = 0; k < lines.length; k++) {
            if (lines[k].t <= pos)
                i = k;
            else
                break;
        }
        return i;
    }
    readonly property string currentLine: index >= 0 ? lines[index].text : "♪"
    readonly property string nextLine: index + 1 < lines.length ? lines[index + 1].text : ""

    function parseLrc(text) {
        const out = [];
        const stamp = /\[(\d+):(\d+(?:\.\d+)?)\]/g;
        for (const raw of text.split("\n")) {
            const times = [];
            let m;
            stamp.lastIndex = 0;
            while ((m = stamp.exec(raw)) !== null)
                times.push(parseInt(m[1]) * 60 + parseFloat(m[2]));
            if (times.length === 0)
                continue;
            const words = raw.replace(stamp, "").trim();
            for (const t of times)
                out.push({
                    t: t,
                    text: words || "♪"
                });
        }
        out.sort((a, b) => a.t - b.t);
        return out;
    }

    onTrackKeyChanged: {
        lines = [];
        debounce.restart();
    }
    // Les métadonnées arrivent en plusieurs morceaux : on attend qu'elles se posent.
    Timer {
        id: debounce
        interval: 600
        onTriggered: paroles.fetch()
    }

    function query(params) {
        const parts = [];
        for (const k in params)
            parts.push(k + "=" + encodeURIComponent(params[k]));
        return parts.join("&");
    }
    function get(url, key, done) {
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE || key !== paroles.trackKey)
                return;
            let data = null;
            if (xhr.status === 200) {
                try {
                    data = JSON.parse(xhr.responseText);
                } catch (e) {}
            }
            done(data);
        };
        xhr.open("GET", url);
        xhr.setRequestHeader("User-Agent", "lyrics-box/1.0");
        xhr.send();
    }
    function fetch() {
        if (!title)
            return;
        const key = trackKey;
        const wanted = duration;
        const exact = {
            track_name: title,
            artist_name: artist
        };
        if (album)
            exact.album_name = album;
        if (wanted > 0)
            exact.duration = Math.round(wanted);
        // D'abord la fiche exacte ; à défaut, la recherche, en gardant la durée la plus proche.
        get("https://lrclib.net/api/get?" + query(exact), key, hit => {
            if (hit && hit.syncedLyrics) {
                lines = parseLrc(hit.syncedLyrics);
                return;
            }
            get("https://lrclib.net/api/search?" + query({
                track_name: title,
                artist_name: artist
            }), key, results => {
                let best = null;
                for (const r of results || []) {
                    if (!r.syncedLyrics)
                        continue;
                    const gap = wanted > 0 ? Math.abs((r.duration || 0) - wanted) : 0;
                    if (gap <= 8 && (best === null || gap < best.gap))
                        best = {
                            gap: gap,
                            lrc: r.syncedLyrics
                        };
                }
                if (best)
                    lines = parseLrc(best.lrc);
            });
        });
    }

    // ---------- Affichage : la ligne chantée, puis la suivante en retrait ----------
    Column {
        id: column
        width: parent.width
        spacing: 6 * paroles.u

        Text {
            id: current
            width: parent.width
            text: paroles.currentLine
            color: paroles.cream
            horizontalAlignment: Text.AlignHCenter
            // Un vers long rétrécit pour tenir sur une ligne : la place est comptée entre
            // le viseur et l'invite de mot de passe.
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Math.round(17 * paroles.u)
            elide: Text.ElideRight
            font.family: paroles.serif
            font.italic: true
            font.pixelSize: Math.round(30 * paroles.u)
            // Fondu à chaque nouvelle ligne
            onTextChanged: appear.restart()
            NumberAnimation {
                id: appear
                target: current
                property: "opacity"
                from: 0.25
                to: 1
                duration: 350
                easing.type: Easing.OutCubic
            }
        }
        Text {
            width: parent.width
            text: paroles.nextLine
            color: paroles.cream
            opacity: 0.42
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            font.family: paroles.serif
            font.pixelSize: Math.round(17 * paroles.u)
        }
    }
}
