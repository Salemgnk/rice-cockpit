/*
 Sélecteur de fenêtres (Alt+Tab) du rice « cockpit ».

 Construit sur le sélecteur « thumbnail_grid » de KWin (GPL-2.0-or-later,
 Chris Holland, Nate Graham) : même structure, habillage refait.
 Ce fichier tourne dans KWin lui-même : rien d'autre que du QML simple ici
 (pas d'effet graphique, pas de lecture de fichier, pas de minuteur).
 L'accent vient du jeu de couleurs de Plasma, que la barre règle à chaque morceau.
*/
import QtQuick
import org.kde.plasma.core as PlasmaCore
import org.kde.kwin as KWin
import org.kde.kirigami as Kirigami

KWin.TabBoxSwitcher {
    id: tabBox

    readonly property color ink: "#15121b"
    readonly property color cream: "#fff8ef"
    readonly property color accent: Kirigami.Theme.highlightColor
    readonly property string mono: "JetBrains Mono"

    // KWin ne donne aux sélecteurs que le titre, l'icône, le bureau et l'état de la fenêtre :
    // la ligne d'étiquette affiche donc le bureau (« BUR 2 »).
    function deskLabel(name) {
        const n = String(name || "").match(/(\d+)\s*$/);
        return n ? "BUR " + n[1] : String(name || "").toUpperCase();
    }

    Instantiator {
        active: tabBox.visible
        delegate: PlasmaCore.Dialog {
            location: PlasmaCore.Types.Floating
            visible: true
            backgroundHints: PlasmaCore.Dialog.NoBackground
            flags: Qt.Popup | Qt.X11BypassWindowManagerHint
            x: tabBox.screenGeometry.x + tabBox.screenGeometry.width * 0.5 - frame.width * 0.5
            y: tabBox.screenGeometry.y + tabBox.screenGeometry.height * 0.5 - frame.height * 0.5

            mainItem: FocusScope {
                id: frame
                focus: true

                readonly property int pad: 18
                readonly property int headerH: 28
                readonly property real screenFactor: tabBox.screenGeometry.width / Math.max(1, tabBox.screenGeometry.height)
                readonly property int maxWidth: tabBox.screenGeometry.width * 0.9 - pad * 2
                readonly property int maxHeight: tabBox.screenGeometry.height * 0.75 - pad * 2 - headerH
                readonly property int columns: Math.max(1, Math.min(grid.count, Math.floor(maxWidth / grid.cellWidth)))
                readonly property int rows: Math.max(1, Math.ceil(grid.count / columns))

                width: Math.min(Math.max(grid.cellWidth * columns, 320), maxWidth) + pad * 2
                height: Math.min(grid.cellHeight * rows, maxHeight) + pad * 2 + headerH

                // --- Fond : encre presque opaque, liseré crème ---
                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0.082, 0.071, 0.106, 0.94)
                    border.width: 1
                    border.color: Qt.rgba(1, 0.97, 0.94, 0.12)
                }
                // --- Équerres de viseur aux quatre coins du cadre ---
                Repeater {
                    model: 4
                    Item {
                        required property int index
                        readonly property bool atRight: index % 2 === 1
                        readonly property bool atBottom: index >= 2
                        x: atRight ? frame.width - width : 0
                        y: atBottom ? frame.height - height : 0
                        width: 14
                        height: 14
                        Rectangle {
                            x: parent.atRight ? parent.width - width : 0
                            y: parent.atBottom ? parent.height - height : 0
                            width: parent.width
                            height: 2
                            color: tabBox.accent
                        }
                        Rectangle {
                            x: parent.atRight ? parent.width - width : 0
                            y: parent.atBottom ? parent.height - height : 0
                            width: 2
                            height: parent.height
                            color: tabBox.accent
                        }
                    }
                }

                // --- Bandeau ---
                Text {
                    x: frame.pad
                    y: frame.pad - 4
                    text: "COMMUTATION // FENÊTRES"
                    color: tabBox.cream
                    opacity: 0.55
                    font.family: tabBox.mono
                    font.pixelSize: 10
                    font.letterSpacing: 1.6
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: frame.pad
                    y: frame.pad - 4
                    text: grid.count > 0 ? String(grid.currentIndex + 1).padStart(2, "0") + " / " + String(grid.count).padStart(2, "0") : "00 / 00"
                    color: tabBox.accent
                    font.family: tabBox.mono
                    font.pixelSize: 10
                    font.letterSpacing: 1.6
                }

                GridView {
                    id: grid
                    x: frame.pad
                    y: frame.pad + frame.headerH
                    width: frame.width - frame.pad * 2
                    height: frame.height - frame.pad * 2 - frame.headerH
                    clip: true
                    focus: true
                    model: tabBox.model
                    currentIndex: tabBox.currentIndex
                    keyNavigationWraps: true
                    highlightMoveDuration: 0
                    boundsBehavior: Flickable.StopAtBounds

                    readonly property int thumbW: 240
                    readonly property int thumbH: Math.round(thumbW / frame.screenFactor)
                    cellWidth: thumbW + 20
                    cellHeight: thumbH + 62

                    delegate: MouseArea {
                        id: cell
                        width: grid.cellWidth
                        height: grid.cellHeight
                        hoverEnabled: true
                        readonly property bool current: GridView.isCurrentItem
                        onClicked: tabBox.model.activate(index)

                        Item {
                            id: shot
                            x: 10
                            y: 6
                            width: grid.thumbW
                            height: grid.thumbH

                            Rectangle {
                                anchors.fill: parent
                                color: Qt.rgba(1, 0.97, 0.94, 0.04)
                            }
                            KWin.WindowThumbnail {
                                anchors.fill: parent
                                anchors.margins: 3
                                wId: windowId
                                opacity: minimized ? 0.45 : 1
                            }
                            // Cadre : accent plein sur la fenêtre choisie, filet discret sinon.
                            Rectangle {
                                anchors.fill: parent
                                color: "transparent"
                                border.width: cell.current ? 2 : 1
                                border.color: cell.current ? tabBox.accent : Qt.rgba(1, 0.97, 0.94, cell.containsMouse ? 0.35 : 0.14)
                            }
                        }
                        Text {
                            x: 10
                            anchors.top: shot.bottom
                            anchors.topMargin: 8
                            width: grid.thumbW
                            text: (cell.current ? "▸ " : "") + tabBox.deskLabel(model.desktopName) + (minimized ? "  · RÉDUITE" : "")
                            color: cell.current ? tabBox.accent : tabBox.cream
                            opacity: cell.current ? 1 : 0.6
                            elide: Text.ElideRight
                            font.family: tabBox.mono
                            font.pixelSize: 10
                            font.letterSpacing: 1.4
                        }
                        Text {
                            x: 10
                            anchors.top: shot.bottom
                            anchors.topMargin: 24
                            width: grid.thumbW
                            text: model.caption
                            textFormat: Text.PlainText
                            color: tabBox.cream
                            opacity: cell.current ? 0.95 : 0.55
                            elide: Text.ElideRight
                            font.family: tabBox.mono
                            font.pixelSize: 11
                        }
                    }

                    onCurrentIndexChanged: tabBox.currentIndex = grid.currentIndex
                }

                Text {
                    anchors.centerIn: grid
                    visible: grid.count === 0
                    text: "AUCUNE FENÊTRE"
                    color: tabBox.cream
                    opacity: 0.55
                    font.family: tabBox.mono
                    font.pixelSize: 11
                    font.letterSpacing: 1.6
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Left)
                        grid.moveCurrentIndexLeft();
                    else if (event.key === Qt.Key_Right)
                        grid.moveCurrentIndexRight();
                    else if (event.key === Qt.Key_Up)
                        grid.moveCurrentIndexUp();
                    else if (event.key === Qt.Key_Down)
                        grid.moveCurrentIndexDown();
                    else
                        return;
                    grid.currentIndexChanged(grid.currentIndex);
                }
            }

            onSceneGraphError: () => {}
        }
    }
}
