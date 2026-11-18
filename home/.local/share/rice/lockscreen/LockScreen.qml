// Écran de verrouillage « Pochette ».
// Charge l'affichage maison ; s'il ne se charge pas, retombe sur celui de Plasma.
import QtQuick

Item {
    id: root

    // Propriétés et signaux attendus par le programme de verrouillage de KDE.
    property bool debug: false
    property string notification
    signal clearPassword()
    signal notificationRepeated()
    property bool viewVisible: false

    LayoutMirroring.enabled: Application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true
    implicitWidth: 800
    implicitHeight: 600

    Loader {
        id: ui
        anchors.fill: parent
        source: "PochetteUi.qml"
        onStatusChanged: {
            if (status === Loader.Error && source.toString().indexOf("PochetteUi") >= 0) {
                console.warn("Pochette: affichage maison en erreur, retour à l'écran de Plasma");
                source = "LockScreenUi.qml";
            }
        }
    }
}
