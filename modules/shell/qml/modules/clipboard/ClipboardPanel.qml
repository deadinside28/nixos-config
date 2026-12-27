// История буфера обмена (Super+V): поиск, превью изображений, клик — скопировать, ПКМ — удалить.
// Плавно выезжает из панели задач / рамки экрана (attachEdge).
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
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
    readonly property var items: Clip.entries.filter(e => {
        const q = query.trim().toLowerCase();
        if (!q)
            return true;
        return e.displayText.toLowerCase().includes(q) || e.text.toLowerCase().includes(q);
    })

    onOpenChanged: if (open) {
        Clip.refresh();
        search.text = "";
        current = 0;
        search.forceFocus();
        Qt.callLater(() => search.forceFocus());
    }

    function pick(i) {
        if (i >= 0 && i < items.length) {
            Clip.copy(items[i]);
            Ui.close();
        }
    }

    readonly property int edgeClearance: 48

    Card {
        width: 560
        height: Math.min(680, root.height - root.insetTop - root.insetBottom - root.edgeClearance * 2)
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
                spacing: 6
                model: root.items
                currentIndex: root.current
                onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool isImg: modelData.image
                    readonly property string thumbPath: isImg ? (Clip.thumbs[modelData.id] ?? "") : ""
                    readonly property bool selected: index === root.current

                    width: list.width
                    height: isImg ? 148 : 52
                    radius: Theme.radius.l
                    color: selected
                        ? (isImg ? Theme.alpha(Theme.primary, 0.18) : Theme.secondaryContainer)
                        : (isImg ? Theme.panelCard : "transparent")
                    border.width: isImg && selected ? 2 : 0
                    border.color: Theme.primary

                    // Текстовая (или не-картиночная) запись
                    RowLayout {
                        visible: !entry.isImg
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 8
                        spacing: 12
                        MIcon {
                            icon: entry.modelData.binary ? "attach_file" : "notes"
                            color: entry.selected ? Theme.fgSecondaryContainer : Theme.fgSurfaceVariant
                        }
                        MText {
                            Layout.fillWidth: true
                            text: entry.modelData.displayText
                            color: entry.selected ? Theme.fgSecondaryContainer : Theme.fgSurface
                            elide: Text.ElideRight
                        }
                        IconButton {
                            icon: "close"
                            iconSize: 18
                            onClicked: Clip.remove(entry.modelData)
                        }
                    }

                    // Превью изображения
                    Item {
                        visible: entry.isImg
                        anchors.fill: parent
                        anchors.margins: 4

                        ClippingRectangle {
                            anchors.fill: parent
                            radius: Theme.radius.l - 2
                            color: Theme.surfaceContainerHighest

                            Image {
                                id: preview
                                anchors.fill: parent
                                source: entry.thumbPath !== "" ? "file://" + entry.thumbPath : ""
                                fillMode: Image.PreserveAspectCrop
                                sourceSize.width: 520
                                asynchronous: true
                                cache: false
                            }

                            // Заглушка на время декодирования
                            ColumnLayout {
                                anchors.centerIn: parent
                                visible: preview.status !== Image.Ready
                                spacing: 4
                                MIcon {
                                    Layout.alignment: Qt.AlignHCenter
                                    icon: "image"
                                    size: 28
                                    color: Theme.fgSurfaceVariant
                                }
                                MText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: entry.modelData.meta
                                    size: Theme.type.bodyS
                                    color: Theme.fgSurfaceVariant
                                }
                            }

                            // Таблетка с форматом, разрешением и размером
                            Rectangle {
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                anchors.margins: 8
                                implicitHeight: 24
                                implicitWidth: metaRow.implicitWidth + 16
                                radius: 12
                                color: Theme.alpha(Theme.scrim, 0.65)
                                RowLayout {
                                    id: metaRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    MIcon {
                                        icon: "image"
                                        size: 13
                                        color: "white"
                                    }
                                    MText {
                                        text: entry.modelData.meta
                                        size: Theme.type.labelS
                                        weight: Theme.strongWeight
                                        color: "white"
                                    }
                                }
                            }
                        }
                    }

                    // Кнопка удаления поверх превью (выше общего StateLayer)
                    StateLayer {
                        anchors.rightMargin: entry.isImg ? 0 : 48
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: event => {
                            if (event.button === Qt.RightButton) {
                                Clip.remove(entry.modelData);
                                return;
                            }
                            root.pick(entry.index);
                        }
                        onContainsMouseChanged: if (containsMouse)
                            root.current = entry.index
                    }

                    Rectangle {
                        visible: entry.isImg
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        width: 30
                        height: 30
                        radius: 15
                        color: Theme.alpha(Theme.scrim, 0.62)
                        z: 2
                        MIcon {
                            anchors.centerIn: parent
                            icon: "close"
                            size: 16
                            color: "white"
                        }
                        StateLayer {
                            color: "white"
                            onClicked: Clip.remove(entry.modelData)
                        }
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
