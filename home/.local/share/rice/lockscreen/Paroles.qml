// Paroles synchronisées du morceau en cours, pour l'écran de verrouillage.
//
// Ce fichier est chargé à part par PochetteUi.qml : s'il contient une erreur ou si le
// réseau ne répond pas, rien ne s'affiche ici et la saisie du mot de passe n'est pas touchée.
// Les paroles sont celles de la boîte à paroles du bureau, qui les dépose dans un fichier.
import QtCore
import QtQuick
import Qt.labs.folderlistmodel
import org.kde.plasma.private.mpris as Mpris

Item {
    id: paroles

    // Donnés par PochetteUi.qml
    property real u: 1
    property color cream: "#fff8ef"
    property color accent: "#f0b98d"
    property string serif: "Fraunces"

    // Secondes ; positif = paroles en avance. Donné par la boîte à paroles avec les
    // paroles : il réunit le calage du morceau et le retard du casque.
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

    // L'écran de verrouillage n'a pas accès au réseau. C'est la boîte à paroles du bureau,
    // qui tourne toujours derrière, qui dépose les paroles de chaque morceau dans
    // ~/.cache/lyrics-box/verrou/<md5 de « titre\nartiste »>-<date>.qml.
    // On surveille ce dossier et on charge le dépôt le plus récent du morceau en cours.
    // Chaque dépôt a un nom neuf, car le moteur QML ne relit jamais un fichier déjà vu.
    FolderListModel {
        id: files
        folder: StandardPaths.writableLocation(StandardPaths.GenericCacheLocation) + "/lyrics-box/verrou"
        nameFilters: [paroles.title ? Qt.md5(paroles.trackKey) + "-*.qml" : "aucun-morceau"]
        showDirs: false
        sortField: FolderListModel.Name
        sortReversed: true      // le nom finit par la date : le plus récent en premier
        onCountChanged: paroles.pick()
        onStatusChanged: paroles.pick()
    }
    function pick() {
        const url = files.status === FolderListModel.Ready && files.count > 0 ? String(files.get(0, "fileUrl")) : "";
        if (String(source.source) === url)
            return;
        if (url === "")
            lines = [];
        source.source = url;
    }
    onTrackKeyChanged: {
        lines = [];
        offset = 0;
        pick();
    }
    // Filet : le dossier peut ne pas exister encore, ou un changement passer inaperçu.
    Timer {
        interval: 2000
        repeat: true
        running: paroles.playing
        onTriggered: paroles.pick()
    }
    Loader {
        id: source
        onStatusChanged: {
            if (status === Loader.Ready) {
                paroles.lines = item.lines || [];
                paroles.offset = item.offset || 0;
                console.log("verrouillage : paroles chargées,", paroles.lines.length, "lignes");
            } else if (status === Loader.Error) {
                paroles.lines = [];
            }
        }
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
