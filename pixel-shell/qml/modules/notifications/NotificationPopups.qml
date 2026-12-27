// Всплывающие уведомления: плавно вырастают прямо из рамки экрана (или
// панели задач) за счёт вогнутых скруглений (attachEdge) и матового стекла,
// образуя с рамкой единую деталь. Наведение мыши ставит таймер на паузу.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services
import Pixel.MD3E

// Элемент окна-хоста экрана (modules/frame/ScreenHost.qml), а не своё
// окно: хост пропускает мышь только в область карточек и размывает их
// в одном проходе вместе с рамкой экрана.
Item {
    id: root

    // Монитор и угол — «Настройки → Уведомления»
    readonly property string screenName: Settings.data.notifScreen === "focused" ? Ui.focusedScreen : Settings.data.notifScreen === "primary" ? (Quickshell.screens[0]?.name ?? "") : Settings.data.notifScreen
    readonly property string pos: Settings.data.notifPosition !== "auto" ? Settings.data.notifPosition : (Bar.edge === "top" ? "top-" : "bottom-") + (Bar.edge === "left" ? "left" : "right")
    readonly property bool atTop: pos.startsWith("top")
    readonly property bool showUpdate: !SystemConfig.popupHidden && !SystemConfig.cardDismissed && !Ui.updateWindowOpen
    readonly property bool hostShown: (Notifs.popups.length > 0 || showUpdate) && !Ui.locked && Ui.panel === ""
    readonly property bool takesInput: true
    // экран, которого нет (монитор отключили), — первый
    readonly property string hostScreen: Hosts.items[screenName] ? screenName : (Quickshell.screens[0]?.name ?? "")
    readonly property bool hasEdgeFrame: Bar.frameOn(hostScreen) || (Bar.shownOn(hostScreen) && ((atTop && Bar.edge === "top") || (!atTop && Bar.edge === "bottom")))
    readonly property string edge: hasEdgeFrame ? (atTop ? "top" : "bottom") : ""
    readonly property int edgeClearance: 36

    parent: hostShown ? Hosts.items[hostScreen] ?? null : null
    visible: hostShown
    z: 2
    width: 408
    height: popupShell.height

    // Вплотную к верхней или нижней рамке экрана (или панели задач),
    // с отступом от углов монитора, чтобы вогнутые «ушки» (18px) ложились на ровную рамку
    x: pos === "top"
        ? ((parent?.width ?? 0) - width) / 2
        : pos.endsWith("left")
        ? Bar.inset(hostScreen, "left") + (hasEdgeFrame ? edgeClearance : 12)
        : (parent?.width ?? 0) - Bar.inset(hostScreen, "right") - (hasEdgeFrame ? edgeClearance : 12) - width
    y: atTop
        ? Bar.inset(hostScreen, "top") + (hasEdgeFrame ? 0 : 12)
        : (parent?.height ?? 0) - Bar.inset(hostScreen, "bottom") - (hasEdgeFrame ? 0 : 12) - height

    Component.onCompleted: Hosts.addFloater(root)
    Component.onDestruction: Hosts.removeFloater(root)

    readonly property int itemCount: Notifs.popups.length + (showUpdate ? 1 : 0)

    Card {
        id: popupShell
        width: parent.width
        height: Math.max(1, column.implicitHeight + (root.itemCount > 1 ? 20 : 12))
        attachEdge: root.edge
        filletRadius: 18
        radius: Theme.radius.xl
        shadow: !root.hasEdgeFrame
        color: Theme.panel

        ColumnLayout {
            id: column
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.itemCount > 1 ? 10 : 6
            spacing: 8

            // Прогресс обновления системы — у края экрана, над обычными
            UpdateCard {
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                visible: root.showUpdate && root.atTop
                cardColor: root.itemCount > 1 ? Theme.panelCard : "transparent"
            }

            Repeater {
                model: ScriptModel {
                    // новые — ближе к краю экрана
                    values: root.atTop ? Notifs.popups : Notifs.popups.slice().reverse()
                }

                NotificationCard {
                    id: card
                    required property var modelData
                    Layout.fillWidth: true
                    notification: modelData
                    popup: true
                    // Если уведомление одно — оно само образует карточку, сливающуюся
                    // с рамкой; если несколько — лежат полупрозрачными плитками внутри
                    cardColor: root.itemCount > 1 ? Theme.panelCard : "transparent"
                    onClosed: Notifs.dismiss(modelData)

                    opacity: 0
                    scale: 0.94
                    Component.onCompleted: {
                        opacity = 1;
                        scale = 1;
                    }
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.anim.normal
                        }
                    }
                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.anim.normal
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.anim.expressiveSpatial
                        }
                    }

                    HoverHandler {
                        id: hover
                    }
                    Timer {
                        interval: Notifs.timeout(card.modelData)
                        running: interval > 0 && !hover.hovered
                        onTriggered: Notifs.dismissPopup(card.modelData)
                    }
                }
            }

            UpdateCard {
                Layout.fillWidth: true
                visible: root.showUpdate && !root.atTop
                cardColor: root.itemCount > 1 ? Theme.panelCard : "transparent"
            }
        }
    }
}
