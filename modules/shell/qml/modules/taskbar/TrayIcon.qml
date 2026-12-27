// Один значок трея: ЛКМ — открыть, СКМ — второе действие, ПКМ — MD3E-меню.
// Своё меню на QsMenuOpener вместо системного PlatformMenu (it.display):
//   1. оформлено в стиле Pixel.MD3E (скругления, цвета, шрифт, StateLayer);
//   2. обходит segfault в Quickshell 0.3.2 (PlatformMenuEntry::~PlatformMenuEntry)
//      при закрытии приложения из его собственного меню трея.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.common
import qs.widgets
import Pixel.MD3E

Rectangle {
    id: root
    required property var item
    required property var bar
    // окно, относительно которого открывать меню (панель или всплывашка)
    property var menuWindow: bar
    // В списке скрытых значков — строкой с названием приложения
    property bool labeled: false
    readonly property string label: item.tooltipTitle || item.title || item.id

    implicitWidth: labeled ? Math.max(200, labelText.implicitWidth + 64) : 34
    implicitHeight: labeled ? 44 : 34
    radius: labeled ? Theme.radius.m : height / 2
    color: trayMenu.openRequested ? Theme.secondaryContainer : "transparent"

    MText {
        id: labelText
        visible: root.labeled
        anchors.left: parent.left
        anchors.leftMargin: 48
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        elide: Text.ElideRight
    }

    IconImage {
        anchors.centerIn: root.labeled ? undefined : parent
        anchors.left: root.labeled ? parent.left : undefined
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        implicitSize: 20
        source: {
            // Telegram и прочие отдают путь вида name?path=…
            const i = root.item.icon;
            if (i.includes("?path=")) {
                const [name, path] = i.split("?path=");
                return `file://${path}/${name.slice(name.lastIndexOf("/") + 1)}`;
            }
            return i;
        }
    }

    StateLayer {
        id: iconState
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: event => {
            const it = root.item;
            if (event.button === Qt.LeftButton && !it.onlyMenu) {
                Ui.claimPopup(null);
                it.activate();
            } else if (event.button === Qt.MiddleButton) {
                Ui.claimPopup(null);
                it.secondaryActivate();
            } else if (it.hasMenu && it.menu) {
                if (trayMenu.openRequested)
                    trayMenu.close();
                else
                    trayMenu.open();
            }
        }
        onWheel: event => root.item.scroll(event.angleDelta.y, false)
    }

    // --- MD3E контекстное меню трея (QsMenuOpener) ---------------------------
    PopupWindow {
        id: trayMenu
        anchor.window: root.menuWindow
        anchor.item: root
        anchor.edges: Bar.popupEdge
        anchor.gravity: Bar.popupEdge
        anchor.margins.top: Bar.edge === "bottom" ? -8 : 0
        anchor.margins.bottom: Bar.edge === "top" ? -8 : 0
        anchor.margins.left: Bar.edge === "right" ? -8 : 0
        anchor.margins.right: Bar.edge === "left" ? -8 : 0
        implicitWidth: 260
        implicitHeight: Math.min(540, Math.max(48, menuCol.implicitHeight + 16))
        color: "transparent"
        property bool openRequested: false
        // Показываем PopupWindow только когда D-Bus уже отдал пункты меню —
        // без дёргания и перерисовки размера на лету
        visible: openRequested && opener.children.values.length > 0

        // Стек подменю для навигации «Назад»
        property var stack: []
        readonly property var currentHandle: stack.length > 0 ? stack[stack.length - 1] : (root.item?.menu ?? null)

        function open() {
            if (!root.labeled)
                Ui.claimPopup(trayMenu);
            stack = [];
            openRequested = true;
        }
        function close() {
            openRequested = false;
            stack = [];
            Ui.releasePopup(trayMenu);
        }
        Component.onDestruction: Ui.releasePopup(trayMenu)

        Connections {
            target: root.menuWindow
            enabled: root.labeled
            function onVisibleChanged() {
                if (!root.menuWindow.visible && trayMenu.openRequested)
                    trayMenu.close();
            }
        }

        Connections {
            target: Ui
            function onActivePopupChanged() {
                if (Ui.activePopup !== trayMenu && !(root.labeled && Ui.activePopup === root.menuWindow) && trayMenu.openRequested)
                    trayMenu.close();
            }
        }

        // Предзагружаем меню по наведению мыши, чтобы при ПКМ открывалось мгновенно (0 мс)
        QsMenuOpener {
            id: opener
            menu: (trayMenu.openRequested || iconState.containsMouse) ? trayMenu.currentHandle : null
        }

        Rectangle {
            anchors.fill: parent
            focus: trayMenu.visible
            Keys.onEscapePressed: trayMenu.close()
            radius: Theme.radius.l
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.6)
            clip: true

            Flickable {
                anchors.fill: parent
                anchors.margins: 8
                contentWidth: width
                contentHeight: menuCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: menuCol
                    width: parent.width
                    spacing: 2

                    // Кнопка «Назад» внутри подменю
                    Rectangle {
                        visible: trayMenu.stack.length > 0
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: Theme.radius.s
                        color: "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10
                            MIcon {
                                icon: "arrow_back"
                                size: 18
                                color: Theme.primary
                            }
                            MText {
                                Layout.fillWidth: true
                                text: "Назад"
                                size: Theme.type.bodyM
                                weight: Theme.strongWeight
                                color: Theme.primary
                            }
                        }
                        StateLayer {
                            onClicked: trayMenu.stack = trayMenu.stack.slice(0, -1)
                        }
                    }

                    Repeater {
                        model: opener.children
                        Item {
                            id: entryWrap
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: modelData.isSeparator ? 9 : 38
                            implicitWidth: modelData.isSeparator ? 180 : entryRow.implicitWidth + 24

                            Rectangle {
                                visible: entryWrap.modelData.isSeparator
                                anchors.centerIn: parent
                                width: parent.width - 16
                                height: 1
                                color: Theme.alpha(Theme.outlineVariant, 0.6)
                            }

                            Rectangle {
                                visible: !entryWrap.modelData.isSeparator
                                anchors.fill: parent
                                radius: Theme.radius.s
                                color: "transparent"
                                opacity: entryWrap.modelData.enabled ? 1 : 0.42

                                RowLayout {
                                    id: entryRow
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    IconImage {
                                        visible: entryWrap.modelData.icon !== ""
                                        implicitSize: 18
                                        source: entryWrap.modelData.icon
                                    }
                                    MIcon {
                                        visible: entryWrap.modelData.icon === "" && entryWrap.modelData.checkState === Qt.Checked
                                        icon: "check"
                                        size: 18
                                        color: Theme.primary
                                    }
                                    MText {
                                        Layout.fillWidth: true
                                        text: entryWrap.modelData.text
                                        size: Theme.type.bodyM
                                        color: Theme.fgSurface
                                        elide: Text.ElideRight
                                    }
                                    MIcon {
                                        visible: entryWrap.modelData.hasChildren
                                        icon: "chevron_right"
                                        size: 18
                                        color: Theme.fgSurfaceVariant
                                    }
                                }

                                StateLayer {
                                    disabled: !entryWrap.modelData.enabled
                                    onClicked: {
                                        const e = entryWrap.modelData;
                                        if (e.hasChildren) {
                                            trayMenu.stack = [...trayMenu.stack, e];
                                        } else {
                                            trayMenu.close();
                                            if (root.labeled)
                                                Ui.claimPopup(null);
                                            e.triggered();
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
