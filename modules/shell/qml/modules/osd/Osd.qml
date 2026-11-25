// Индикатор громкости (и яркости) при изменении — плавно вырастает из
// рамки экрана или панели задач по центру экрана с фокусом, сливаясь с
// рамкой вогнутыми скруглениями (attachEdge).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.widgets
import qs.services
import Pixel.MD3E

// Элемент окна-хоста экрана (modules/frame/ScreenHost.qml), а не своё
// окно: мышь не ловит, размывается в одном проходе с рамкой.
Item {
    id: root

    property string kind: "volume"
    property bool shown: false
    property bool ready: false

    readonly property string screenName: Ui.focusedScreen || (Quickshell.screens[0]?.name ?? "")
    readonly property bool visibleNow: shown || pill.opacity > 0.001
    readonly property bool takesInput: false
    // для хоста: виден ли (в том числе пока гаснет)
    readonly property bool hostShown: visibleNow
    readonly property bool atTop: Bar.edge === "top"
    readonly property bool hasEdgeFrame: Bar.frameOn(screenName) || (Bar.shownOn(screenName) && (Bar.edge === "top" || Bar.edge === "bottom"))
    readonly property string edge: hasEdgeFrame ? (atTop ? "top" : "bottom") : ""

    parent: visibleNow ? Hosts.items[screenName] ?? null : null
    visible: visibleNow
    z: 3
    width: 340
    height: 60
    x: Bar.inset(screenName, "left") + ((parent?.width ?? 0) - Bar.inset(screenName, "left") - Bar.inset(screenName, "right") - width) / 2
    y: atTop
        ? Bar.inset(screenName, "top") + (hasEdgeFrame ? 0 : 20)
        : (parent?.height ?? 0) - Bar.inset(screenName, "bottom") - (hasEdgeFrame ? 0 : 20) - height
    Component.onCompleted: Hosts.addFloater(root)
    Component.onDestruction: Hosts.removeFloater(root)

    function show(k) {
        if (!ready || Ui.locked || Ui.panel === "quicksettings")
            return;
        kind = k;
        shown = true;
        hide.restart();
    }

    Timer {
        id: hide
        interval: 1500
        onTriggered: root.shown = false
    }
    // не показывать OSD на значениях, пришедших при старте
    Timer {
        running: true
        interval: 1500
        onTriggered: root.ready = true
    }

    // Смена устройства вывода (подключились наушники) меняет громкость и
    // mute сама по себе — это не повод показывать индикатор
    Timer {
        id: sinkSwitch
        interval: 600
    }
    Connections {
        target: Audio
        function onSinkChanged() {
            sinkSwitch.restart();
        }
        function onVolumeChanged() {
            if (!sinkSwitch.running)
                root.show("volume");
        }
        function onMutedChanged() {
            if (!sinkSwitch.running)
                root.show("volume");
        }
    }
    Connections {
        target: Brightness
        function onChangedByUser() {
            root.show("brightness");
        }
    }

    Card {
        id: pill
        anchors.fill: parent
        attachEdge: root.edge
        filletRadius: 16
        radius: 26
        shadow: !root.hasEdgeFrame
        color: Theme.panel
        opacity: root.shown ? 1 : 0
        scale: root.shown ? 1 : 0.94
        transformOrigin: root.atTop ? Item.Top : Item.Bottom
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.anim.normal
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.anim.normal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.anim.expressiveDefaultEffects
            }
        }

        readonly property real value: root.kind === "volume" ? Audio.volume : Brightness.value

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 20
            anchors.rightMargin: 24
            spacing: 16
            MIcon {
                icon: root.kind === "volume" ? Audio.icon : "brightness_6"
                fill: 1
                color: Theme.primary
            }
            Rectangle {
                Layout.fillWidth: true
                height: 8
                radius: 4
                color: Theme.panelTile
                Rectangle {
                    height: parent.height
                    radius: 4
                    width: parent.width * Math.min(1, pill.value)
                    color: root.kind === "volume" && Audio.muted ? Theme.outline : Theme.primary
                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.anim.fast
                        }
                    }
                }
            }
            MText {
                Layout.preferredWidth: 36
                horizontalAlignment: Text.AlignRight
                text: Math.round(pill.value * 100)
                size: Theme.type.labelL
                weight: Theme.strongWeight
            }
        }
    }
}
