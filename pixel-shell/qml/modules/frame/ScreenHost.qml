// Окно-хост экрана — одно постоянное полноэкранное окно на монитор, как
// ContentWindow в Caelestia. В нём:
//  • единый контур рамки экрана и подложки панели задач со скруглёнными
//    внутренними углами (одна деталь и один проход размытия Hyprland —
//    без линии раздела между докбаром и меню и без пустых ячеек 8px по краям);
//  • все выдвижные панели (widgets/Overlay.qml) и уведомления — элементы этого окна;
//  • перехват клика на других мониторах, пока открыта панель.
//
// Всегда живёт в слое Top (а сама панель задач Taskbar.qml со значками — в слое
// Overlay строго поверх него), поэтому ScreenHost никогда не перекрывает
// и не размывает иконки докбара — в том числе когда открыто окно ввода пароля Polkit.
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import Pixel.MD3E

Scope {
    id: root
    required property ShellScreen modelData
    readonly property int w: Settings.data.frameWidth
    readonly property int r: Settings.data.frameRadius
    readonly property color color: Theme.frame
    readonly property bool hasBar: Bar.shownOn(modelData.name)
    readonly property bool hasFrame: Bar.frameOn(name)
    // Сколько места у каждой стороны занято: панелью или рамкой
    function inset(side) {
        return Bar.inset(modelData.name, side);
    }

    readonly property string name: modelData.name
    // панели на этом экране (открыты или закрываются)
    readonly property var panels: Hosts.shownOn(name)
    readonly property bool active: panels.length > 0
    // панель открыта на другом мониторе — клик здесь её закрывает
    readonly property bool catching: Ui.panel !== "" && Ui.activeScreen !== name
    // открыто контекстное меню докбара/трея — клик мимо закрывает его на любом мониторе
    readonly property bool catchingPopup: Ui.activePopup !== null
    readonly property var keyPanel: panels.find(p => p.open && p.grabKeyboard) ?? null
    readonly property var floating: Hosts.floatersOn(name)
    readonly property var inputFloater: floating.find(f => f.takesInput) ?? null

    PanelWindow {
        id: win
        screen: root.modelData
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        // ввод — только когда есть что показать или что закрыть; при одних
        // уведомлениях — только в их области
        mask: root.active || root.catching || root.catchingPopup ? null : root.inputFloater ? floaterRegion : emptyRegion
        Region {
            id: emptyRegion
        }
        Region {
            id: floaterRegion
            item: root.inputFloater
        }
        // Всегда остаётся в слое Top (под Taskbar.qml, который в слое Overlay):
        // даже при открытии диалога Polkit (exclusiveFocus) слой не поднимается
        // в Overlay поверх панели задач, поэтому докбар никогда не размывается.
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "pixel-shell:host"
        WlrLayershell.keyboardFocus: !root.keyPanel ? WlrKeyboardFocus.None : root.keyPanel.exclusiveFocus ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

        // Фокус клавиатуры открытой панели; клик мимо окон оболочки её закрывает
        HyprlandFocusGrab {
            active: root.keyPanel !== null && !root.keyPanel.exclusiveFocus
            windows: [win]
            onCleared: if (root.keyPanel)
                root.keyPanel.dismissed()
        }

        // клик мимо панели или контекстного меню докбара/трея на любом мониторе
        MouseArea {
            anchors.fill: parent
            visible: (root.catching || root.catchingPopup) && !root.active
            acceptedButtons: Qt.AllButtons
            onPressed: {
                if (root.catchingPopup)
                    Ui.claimPopup(null);
                if (root.catching)
                    Ui.close();
            }
            onWheel: {
                if (root.catchingPopup)
                    Ui.claimPopup(null);
                if (root.catching)
                    Ui.close();
            }
        }

        // сюда встают панели (Overlay) и всплывающие уведомления / OSD
        Item {
            id: panelLayer
            anchors.fill: parent
            z: 1
            Component.onCompleted: Hosts.register(root.name, panelLayer)
            Component.onDestruction: Hosts.unregister(root.name, panelLayer)
        }

        // Если рамка экрана выключена, но панель задач на этом мониторе есть —
        // рисуем её полупрозрачную подложку здесь же (в одном окне с менюшками,
        // чтобы между докбаром и меню не было линии раздела от двух разных блюров).
        Rectangle {
            visible: !root.hasFrame && root.hasBar
            color: Theme.panel
            x: Bar.edge === "right" ? win.width - Bar.size : 0
            y: Bar.edge === "bottom" ? win.height - Bar.size : 0
            width: Bar.vertical ? Bar.size : win.width
            height: Bar.vertical ? win.height : Bar.size
        }

        // Единая деталь: рамка экрана + вся подложка панели задач (от 0 до
        // win.height без пустых ячеек 8px сверху/снизу) со скруглёнными углами.
        // Без layer.enabled, чтобы не держать полноэкранный FBO на каждом мониторе в VRAM.
        Shape {
            visible: root.hasFrame
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: root.color
                strokeWidth: -1
                fillRule: ShapePath.OddEvenFill
                // снаружи — весь экран целиком, включая всю полосу панели задач
                PathRectangle {
                    x: 0
                    y: 0
                    width: win.width
                    height: win.height
                }
                // внутри — скруглённое «окно» рабочего стола
                PathRectangle {
                    x: root.inset("left")
                    y: root.inset("top")
                    width: win.width - root.inset("left") - root.inset("right")
                    height: win.height - root.inset("top") - root.inset("bottom")
                    radius: root.r
                }
            }
        }
    }
    // Окна не заходят под рамку: место резервирует Hyprland (reserved в
    // правиле монитора, services/HyprConf.qml monitorsLua)
}
