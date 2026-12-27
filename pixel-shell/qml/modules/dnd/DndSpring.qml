// DnD Spring — «пружинящие» воркспейсы для перетаскивания файлов.
//
// По краям экрана лежат тонкие (2px) прозрачные layer-поверхности.
// Когда над ними тащат файл, они это видят и:
//   - верхняя полоска разворачивается в ряд воркспейсов этого монитора;
//     задержишь файл над воркспейсом ~полсекунды — он откроется, а файл
//     останется «в руке»;
//   - левая и правая полоски прокручивают ленту scrolling-layout, пока
//     файл держат у края.

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.widgets
import qs.services
import Pixel.MD3E

Item {
    id: root

    readonly property int springDelay: 350
    readonly property int springSlop: 6
    readonly property int edgeFirstDelay: 180
    readonly property int edgeRepeat: 300
    readonly property real edgeStartFraction: 0.33
    readonly property real edgeAccel: 1.35

    readonly property var dragKeys: ["text/uri-list", "text/plain", "application/x-qabstractitemmodeldatalist"]

    function scrollTape(dir, px) {
        const arg = (dir === "left" ? "+" : "-") + px;
        Hyprland.dispatch(`hl.dsp.layout("move ${arg}")`);
    }

    function workspacesFor(screenName) {
        const all = Hyprland.workspaces?.values ?? [];
        return all.filter(ws => ws.id > 0 && ws.monitor?.name === screenName).sort((a, b) => a.id - b.id);
    }

    function refuse(drop) {
        drop.accepted = false;
    }

    // Создаём 6 краевых layer-окон только когда открыто хотя бы одно окно «Файлов»
    // (в отдельном процессе pixel-files), чтобы в простое они не держали 6 swapchain в VRAM.
    readonly property bool filesOpen: Hyprland.toplevels.values.some(t => {
        const cls = t.lastIpcObject?.class ?? t.wayland?.appId ?? "";
        return cls === "pixel-files" || (cls === "pixel-shell" && /^Файлы — /.test(t.title ?? ""));
    })
    Variants {
        model: root.filesOpen ? Quickshell.screens : []

        Scope {
            id: perScreen
            required property ShellScreen modelData
            readonly property string screenName: modelData.name

            function frameInset(side) {
                return 0;
            }

            // ─── Верх: ряд воркспейсов ───────────────────────────────
            PanelWindow {
                id: topStrip
                screen: perScreen.modelData

                property bool expanded: false
                property var wsList: []
                readonly property int inset: perScreen.frameInset("top")

                anchors {
                    top: true
                    left: true
                    right: true
                }
                exclusionMode: inset > 0 ? ExclusionMode.Ignore : ExclusionMode.Normal
                exclusiveZone: 0
                implicitHeight: inset + (expanded ? 88 : 2)
                color: "transparent"

                WlrLayershell.layer: expanded ? WlrLayer.Overlay : WlrLayer.Top
                WlrLayershell.namespace: "pixel-shell:dnd-spring"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                function expand() {
                    collapseTimer.stop();
                    if (expanded)
                        return;
                    wsList = root.workspacesFor(perScreen.screenName);
                    expanded = true;
                }

                Timer {
                    id: collapseTimer
                    interval: 300
                    onTriggered: topStrip.expanded = false
                }

                DropArea {
                    anchors.fill: parent
                    keys: root.dragKeys
                    onEntered: drag => {
                        drag.accept(Qt.CopyAction);
                        topStrip.expand();
                    }
                    onExited: collapseTimer.restart()
                    onDropped: drop => {
                        root.refuse(drop);
                        topStrip.expanded = false;
                    }
                }

                Rectangle {
                    visible: topStrip.expanded
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: topStrip.inset + 12
                    width: row.implicitWidth + 16
                    height: 64
                    radius: 20
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.alpha(Theme.primary, 0.3)

                    Row {
                        id: row
                        anchors.centerIn: parent
                        spacing: 8

                        Repeater {
                            model: topStrip.wsList

                            Rectangle {
                                id: chip
                                required property var modelData
                                readonly property bool current: modelData.active
                                property bool hovered: false

                                width: 72
                                height: 48
                                radius: 14
                                clip: true
                                color: current ? Theme.primaryContainer : Theme.surfaceContainer
                                border.width: current ? 2 : 0
                                border.color: Theme.primary

                                // Заполнение слева направо (без тяжёлого MultiEffect FBO)
                                Rectangle {
                                    id: progress
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: 0
                                    color: Theme.primary
                                    radius: chip.radius
                                }

                                NumberAnimation {
                                    id: fill
                                    target: progress
                                    property: "width"
                                    from: 0
                                    to: chip.width
                                    duration: root.springDelay
                                    easing.type: Easing.InOutQuad
                                }

                                onCurrentChanged: {
                                    if (current)
                                        disarm();
                                }

                                property point anchorPos: Qt.point(0, 0)

                                function arm(x, y) {
                                    anchorPos = Qt.point(x, y);
                                    if (current)
                                        return;
                                    springTimer.restart();
                                    fill.restart();
                                }

                                function disarm() {
                                    springTimer.stop();
                                    fill.stop();
                                    progress.width = 0;
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: {
                                        const n = chip.modelData.name;
                                        return (n && n !== String(chip.modelData.id)) ? n : chip.modelData.id;
                                    }
                                    color: progress.width > chip.width / 2 ? Theme.fgPrimary : Theme.fgSurface
                                    font.pixelSize: 16
                                    font.weight: Theme.strongWeight
                                }

                                Timer {
                                    id: springTimer
                                    interval: root.springDelay
                                    onTriggered: Hypr.focusWorkspace(chip.modelData.id)
                                }

                                DropArea {
                                    anchors.fill: parent
                                    keys: root.dragKeys
                                    onEntered: drag => {
                                        drag.accept(Qt.CopyAction);
                                        topStrip.expand();
                                        chip.hovered = true;
                                        chip.arm(drag.x, drag.y);
                                    }
                                    onPositionChanged: drag => {
                                        const dx = drag.x - chip.anchorPos.x;
                                        const dy = drag.y - chip.anchorPos.y;
                                        if (Math.hypot(dx, dy) > root.springSlop)
                                            chip.arm(drag.x, drag.y);
                                    }
                                    onExited: {
                                        chip.hovered = false;
                                        chip.disarm();
                                    }
                                    onDropped: drop => {
                                        root.refuse(drop);
                                        chip.hovered = false;
                                        chip.disarm();
                                        topStrip.expanded = false;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ─── Бока: прокрутка ленты ───────────────────────────────
            Variants {
                model: ["left", "right"]

                PanelWindow {
                    id: edge
                    required property string modelData
                    readonly property string side: modelData
                    property bool active: false
                    readonly property int inset: perScreen.frameInset(side)

                    screen: perScreen.modelData
                    anchors {
                        top: true
                        bottom: true
                        left: side === "left"
                        right: side === "right"
                    }
                    exclusionMode: inset > 0 ? ExclusionMode.Ignore : ExclusionMode.Normal
                    exclusiveZone: 0
                    implicitWidth: inset + (active ? 56 : 2)
                    color: "transparent"

                    WlrLayershell.layer: active ? WlrLayer.Overlay : WlrLayer.Top
                    WlrLayershell.namespace: "pixel-shell:dnd-spring"
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                    property real stepFraction: root.edgeStartFraction

                    function activate() {
                        edgeCollapse.stop();
                        if (edge.active)
                            return;
                        edge.active = true;
                        edge.stepFraction = root.edgeStartFraction;
                        scrollTimer.interval = root.edgeFirstDelay;
                        scrollTimer.restart();
                    }

                    function deactivate() {
                        edge.active = false;
                        scrollTimer.stop();
                        edgeCollapse.stop();
                    }

                    Timer {
                        id: edgeCollapse
                        interval: 200
                        onTriggered: edge.deactivate()
                    }

                    Timer {
                        id: scrollTimer
                        interval: root.edgeFirstDelay
                        repeat: true
                        onTriggered: {
                            interval = root.edgeRepeat;
                            const step = Math.round(perScreen.modelData.width * edge.stepFraction);
                            edge.stepFraction = Math.min(1, edge.stepFraction * root.edgeAccel);
                            root.scrollTape(edge.side, step);
                            pulse.restart();
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: edge.active
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop {
                                position: 0
                                color: edge.side === "left" ? Theme.alpha(Theme.primary, 0.35) : "transparent"
                            }
                            GradientStop {
                                position: 1
                                color: edge.side === "left" ? "transparent" : Theme.alpha(Theme.primary, 0.35)
                            }
                        }
                    }

                    MIcon {
                        id: chevron
                        visible: edge.active
                        anchors.centerIn: parent
                        icon: edge.side === "left" ? "chevron_left" : "chevron_right"
                        size: 32
                        color: Theme.primary

                        transform: Translate {
                            id: nudge
                        }

                        SequentialAnimation {
                            id: pulse
                            NumberAnimation {
                                target: nudge
                                property: "x"
                                to: edge.side === "left" ? -8 : 8
                                duration: 120
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: nudge
                                property: "x"
                                to: 0
                                duration: 220
                                easing.type: Easing.OutBack
                            }
                        }
                    }

                    DropArea {
                        anchors.fill: parent
                        keys: root.dragKeys
                        onEntered: drag => {
                            drag.accept(Qt.CopyAction);
                            edge.activate();
                        }
                        onExited: edgeCollapse.restart()
                        onDropped: drop => {
                            root.refuse(drop);
                            edge.deactivate();
                        }
                    }
                }
            }
        }
    }
}
