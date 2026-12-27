// Воркспейсы экрана — «точки страниц», как на Android:
//  • если панель задач скрыта на первом мониторе (или включён показ всех
//    мониторов), показываются воркспейсы обоих мониторов с аккуратным
//    разделителем между мониторами;
//  • активный воркспейс каждого монитора раскрывается в вытянутую «таблетку»
//    (яркая основная — монитор в фокусе, тональная — активный стол второго
//    монитора), занятые столы — заметные точки, пустые — приглушённые.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.services
import Pixel.MD3E

Rectangle {
    id: root
    property string screenName
    property bool shown: true
    property bool vertical: false

    // Если панель показана не на всех мониторах (например, только на 2-м),
    // или включён показ всех мониторов в настройках — выводим столы всех мониторов
    readonly property bool showAllMonitors: {
        const barScreens = Quickshell.screens.filter(s => Bar.shownOn(s.name));
        return Settings.data.taskbarAllMonitorsWorkspaces || (barScreens.length < Quickshell.screens.length);
    }

    readonly property var list: showAllMonitors ? Hypr.allWorkspaces() : Hypr.workspacesFor(screenName)
    readonly property int focusedWsId: Hyprland.focusedWorkspace?.id ?? -1
    readonly property var activeWsIds: Hyprland.monitors.values.map(m => m.activeWorkspace?.id ?? -1)

    // Строим список элементов с разделителями между мониторами
    readonly property var entries: {
        const _ = focusedWsId;
        const __ = activeWsIds;
        const out = [];
        let lastMon = "";
        for (const ws of list) {
            const monName = ws.monitor?.name ?? "";
            if (showAllMonitors && lastMon !== "" && monName !== "" && monName !== lastMon) {
                out.push({
                    isSep: true,
                    id: -1,
                    ws: null
                });
            }
            if (monName !== "")
                lastMon = monName;
            out.push({
                isSep: false,
                id: ws.id,
                ws: ws
            });
        }
        return out;
    }

    implicitHeight: vertical ? row.implicitHeight + 20 : 32
    implicitWidth: vertical ? 32 : row.implicitWidth + 20
    radius: Math.min(width, height) / 2
    color: Theme.alpha(Theme.surfaceContainerHighest, 0.7)
    visible: shown && list.length > 1

    GridLayout {
        id: row
        anchors.centerIn: parent
        flow: root.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
        rowSpacing: 6
        columnSpacing: 6

        Repeater {
            model: root.entries

            Item {
                id: slot
                required property var modelData
                readonly property bool isSep: modelData.isSep
                readonly property var ws: modelData.ws
                readonly property bool focused: !isSep && ws.id === root.focusedWsId
                readonly property bool activeOnMonitor: !isSep && root.activeWsIds.includes(ws.id)
                readonly property bool occupied: !isSep && ((ws.toplevels?.values?.length ?? 0) > 0)

                property real len: isSep ? 12 : (focused ? 24 : activeOnMonitor ? 16 : 8)
                implicitWidth: isSep ? (root.vertical ? 14 : 1) : (root.vertical ? 8 : len)
                implicitHeight: isSep ? (root.vertical ? 1 : 14) : (root.vertical ? len : 8)
                Layout.alignment: Qt.AlignCenter

                Behavior on len {
                    NumberAnimation {
                        duration: Theme.anim.normal
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.anim.expressiveSpatial
                    }
                }

                // Разделитель между мониторами (например, между 1–5 и 6–9)
                Rectangle {
                    visible: slot.isSep
                    anchors.centerIn: parent
                    width: root.vertical ? 14 : 1.5
                    height: root.vertical ? 1.5 : 14
                    radius: 1
                    color: Theme.alpha(Theme.outlineVariant, 0.7)
                }

                // Точка / таблетка воркспейса
                Rectangle {
                    id: dot
                    visible: !slot.isSep
                    anchors.fill: parent
                    radius: 4
                    color: slot.focused
                        ? Theme.primary
                        : slot.activeOnMonitor
                        ? Theme.alpha(Theme.primary, 0.68)
                        : Theme.alpha(Theme.fgSurfaceVariant, slot.occupied ? 0.75 : 0.28)

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.anim.fast
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -5
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (slot.ws)
                            Hypr.focusWorkspace(slot.ws.id)
                    }
                }
            }
        }
    }

    WheelHandler {
        onWheel: event => {
            const wsList = root.list;
            const curId = root.focusedWsId > 0 ? root.focusedWsId : (Hypr.activeWorkspaceFor(root.screenName)?.id ?? -1);
            const i = wsList.findIndex(w => w.id === curId);
            const next = wsList[Math.max(0, Math.min(wsList.length - 1, i + (event.angleDelta.y > 0 ? -1 : 1)))];
            if (next)
                Hypr.focusWorkspace(next.id);
        }
    }
}
