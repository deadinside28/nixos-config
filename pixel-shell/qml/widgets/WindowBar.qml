// Компактная плавающая MD3E-панель кнопок окна в правом верхнем углу:
// появляется поверх контента только когда монитор этого окна в плавающем режиме,
// не съедает место отдельной полосой сверху.
// Поддерживает перетаскивание (за ручку или верхний край окна), двойной клик
// (развернуть), СКМ (свернуть), закрепление поверх всех окон (pin),
// сворачивание, разворот и закрытие. Все действия адресуются строго этому окну.
import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import qs.common
import qs.services
import Pixel.MD3E

Item {
    id: root
    required property var window
    property string icon: ""
    property bool forceShow: false
    property bool pinned: false

    // Определяем режим именно того монитора, на котором находится это окно
    readonly property int monitorWorkspace: {
        const sName = root.window?.screen?.name ?? "";
        if (sName) {
            const mon = Hyprland.monitors.values.find(m => m.name === sName);
            if (mon?.activeWorkspace?.id > 0)
                return mon.activeWorkspace.id;
        }
        return WindowModes.activeWorkspace;
    }
    readonly property bool shown: forceShow || WindowModes.modeOf(WindowModes.effectivePreset(monitorWorkspace)) === "floating"
    readonly property real pillWidth: pill.width

    // Адрес именно этого окна в Hyprland, чтобы кнопки никогда не били по чужому окну
    function windowAddr() {
        const t = root.window?.title ?? "";
        const h = Hyprland.toplevels.values.find(x => {
            const cls = x.lastIpcObject?.class ?? x.wayland?.appId ?? "";
            return cls.startsWith("pixel-") && (x.title === t || x.lastIpcObject?.title === t);
        });
        if (!h?.address)
            return "";
        return String(h.address).startsWith("0x") ? h.address : ("0x" + h.address);
    }
    function focusSelf() {
        const addr = windowAddr();
        if (addr)
            Hyprland.dispatch(`hl.dsp.focus({ window = "address:${addr}" })`);
    }
    function minimizeSelf() {
        const addr = windowAddr();
        if (addr)
            Hyprland.dispatch(`hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = "address:${addr}" })`);
        else
            Hyprland.dispatch('hl.dsp.window.move({ workspace = "special:minimized", follow = false })');
    }
    function toggleMaximizeSelf() {
        focusSelf();
        Hyprland.dispatch('hl.dsp.window.fullscreen({ mode = 1 })');
    }
    function togglePinSelf() {
        focusSelf();
        root.pinned = !root.pinned;
        Hyprland.dispatch("hl.dsp.window.pin()");
    }

    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    // Высота 0 — не сдвигает контент вниз отдельной полосой шапки
    height: 0
    z: 100
    clip: false

    // Невидимая полоска перетаскивания вдоль самого верхнего края окна (14px — в пределах отступа)
    MouseArea {
        visible: root.shown
        anchors.left: parent.left
        anchors.right: pill.left
        anchors.top: parent.top
        height: 14
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onPressed: event => {
            if (event.button === Qt.MiddleButton) {
                root.minimizeSelf();
                return;
            }
            if (root.window && typeof root.window.startSystemMove === "function")
                root.window.startSystemMove();
        }
        onDoubleClicked: event => {
            if (event.button === Qt.LeftButton)
                root.toggleMaximizeSelf();
        }
    }

    // Плавающая MD3E-капсула с кнопками в правом верхнем углу
    Rectangle {
        id: pill
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 10
        anchors.rightMargin: 12
        width: btnRow.implicitWidth + 8
        height: 30
        radius: height / 2
        color: Theme.alpha(Theme.surfaceContainerHigh, 0.9)
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.45)

        visible: root.shown || opacity > 0.01
        opacity: root.shown ? 1 : 0
        scale: root.shown ? 1 : 0.9
        transformOrigin: Item.TopRight

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.anim.fast
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.anim.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.anim.expressiveFastSpatial
            }
        }

        // Перетаскивание за саму капсулу
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onPressed: event => {
                if (event.button === Qt.MiddleButton) {
                    root.minimizeSelf();
                    return;
                }
                if (root.window && typeof root.window.startSystemMove === "function")
                    root.window.startSystemMove();
            }
            onDoubleClicked: event => {
                if (event.button === Qt.LeftButton)
                    root.toggleMaximizeSelf();
            }
        }

        RowLayout {
            id: btnRow
            anchors.centerIn: parent
            spacing: 2

            // Ручка перетаскивания
            Item {
                implicitWidth: 20
                implicitHeight: 24
                MIcon {
                    anchors.centerIn: parent
                    icon: "drag_indicator"
                    size: 15
                    color: Theme.alpha(Theme.fgSurfaceVariant, 0.7)
                }
            }

            // Поверх всех окон (Pin)
            Rectangle {
                implicitWidth: 24
                implicitHeight: 24
                radius: 12
                color: root.pinned ? Theme.primaryContainer : pinState.containsMouse ? Theme.secondaryContainer : "transparent"
                MIcon {
                    anchors.centerIn: parent
                    icon: "keep"
                    size: 14
                    fill: root.pinned ? 1 : 0
                    color: root.pinned ? Theme.fgPrimaryContainer : pinState.containsMouse ? Theme.fgSecondaryContainer : Theme.fgSurfaceVariant
                }
                StateLayer {
                    id: pinState
                    onClicked: root.togglePinSelf()
                }
            }

            // Свернуть (Minimize)
            Rectangle {
                implicitWidth: 24
                implicitHeight: 24
                radius: 12
                color: minState.containsMouse ? Theme.secondaryContainer : "transparent"
                MIcon {
                    anchors.centerIn: parent
                    icon: "remove"
                    size: 15
                    color: minState.containsMouse ? Theme.fgSecondaryContainer : Theme.fgSurfaceVariant
                }
                StateLayer {
                    id: minState
                    onClicked: root.minimizeSelf()
                }
            }

            // Развернуть / восстановить (Maximize)
            Rectangle {
                implicitWidth: 24
                implicitHeight: 24
                radius: 12
                color: maxState.containsMouse ? Theme.secondaryContainer : "transparent"
                MIcon {
                    anchors.centerIn: parent
                    icon: "open_in_full"
                    size: 13
                    color: maxState.containsMouse ? Theme.fgSecondaryContainer : Theme.fgSurfaceVariant
                }
                StateLayer {
                    id: maxState
                    onClicked: root.toggleMaximizeSelf()
                }
            }

            // Закрыть
            Rectangle {
                implicitWidth: 24
                implicitHeight: 24
                radius: 12
                color: closeState.containsMouse ? Theme.errorContainer : "transparent"
                MIcon {
                    anchors.centerIn: parent
                    icon: "close"
                    size: 15
                    color: closeState.containsMouse ? Theme.fgErrorContainer : Theme.fgSurfaceVariant
                }
                StateLayer {
                    id: closeState
                    onClicked: if (root.window)
                        root.window.visible = false
                }
            }
        }
    }
}
