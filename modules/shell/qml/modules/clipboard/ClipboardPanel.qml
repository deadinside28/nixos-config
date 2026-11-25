// История буфера обмена (Super+V): поиск, клик — скопировать, ПКМ — удалить.
// Плавно выезжает из панели задач / рамки экрана (attachEdge).
import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets
import qs.services
import Pixel.MD3E

Overlay {
    id: root
    name: "clipboard"
    open: Ui.panel === "clipboard"
    focusTarget: search.input
    onDismissed: Ui.close()

    property string query: ""
    property int current: 0
    readonly property var items: Clip.entries.filter(e => e.text.toLowerCase().includes(query.toLowerCase()))

    onOpenChanged: if (open) {
        Clip.refresh();
        search.text = "";
        current = 0;
        search.forceFocus();
        Qt.callLater(() => search.forceFocus());
    }

    function pick(i) {
        if (i < items.length) {
            Clip.copy(items[i]);
            Ui.close();
        }
    }

    readonly property int edgeClearance: 48

    Card {
        width: 560
        height: Math.min(620, root.height - root.insetTop - root.insetBottom - root.edgeClearance * 2)
        attachEdge: Bar.edge
        shadow: false
        x: Bar.edge === "left"
            ? root.insetLeft
            : Bar.edge === "right"
            ? root.width - root.insetRight - width
            : root.insetLeft + (root.width - root.insetLeft - root.insetRight - width) / 2
        y: Bar.edge === "top"
            ? root.insetTop
            : Bar.edge === "bottom"
            ? root.height - root.insetBottom - height
            : Math.max(root.insetTop + root.edgeClearance, (root.height - height) / 2)
        opacity: Math.min(1, root.clampedProgress * 1.15)
        scale: 0.94 + 0.06 * root.clampedProgress
        transformOrigin: Bar.edge === "left" ? Item.Left : Bar.edge === "right" ? Item.Right : Bar.edge === "top" ? Item.Top : Item.Bottom
        color: Theme.panel

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: 20
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.bottomMargin: 0
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                TextField {
                    id: search
                    Layout.fillWidth: true
                    icon: "content_paste_search"
                    placeholder: "Поиск в буфере обмена"
                    fieldColor: Theme.panelTile
                    onTextChanged: {
                        root.query = text;
                        root.current = 0;
                    }
                    onAccepted: root.pick(root.current)
                    onEscapePressed: Ui.close()
                    input.Keys.onDownPressed: root.current = Math.min(root.items.length - 1, root.current + 1)
                    input.Keys.onUpPressed: root.current = Math.max(0, root.current - 1)
                }
                IconButton {
                    implicitWidth: 56
                    implicitHeight: 56
                    variant: "tonal"
                    icon: "delete_sweep"
                    onClicked: Clip.wipe()
                }
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                bottomMargin: 16
                spacing: 2
                model: root.items
                currentIndex: root.current
                onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: entry
                    required property var modelData
                    required property int index
                    width: list.width
                    height: 56
                    radius: Theme.radius.l
                    color: index === root.current ? Theme.secondaryContainer : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 8
                        spacing: 12
                        MIcon {
                            icon: entry.modelData.image ? "image" : "notes"
                            color: Theme.fgSurfaceVariant
                        }
                        MText {
                            Layout.fillWidth: true
                            text: entry.modelData.text.replace(/\s+/g, " ")
                            color: entry.index === root.current ? Theme.fgSecondaryContainer : Theme.fgSurface
                        }
                        IconButton {
                            icon: "close"
                            iconSize: 18
                            onClicked: Clip.remove(entry.modelData)
                        }
                    }
                    StateLayer {
                        anchors.rightMargin: 48
                        onClicked: root.pick(entry.index)
                        onContainsMouseChanged: if (containsMouse)
                            root.current = entry.index
                    }
                }
            }

            MText {
                visible: root.items.length === 0
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: 20
                text: "Пусто"
                color: Theme.fgSurfaceVariant
            }
        }
    }
}
