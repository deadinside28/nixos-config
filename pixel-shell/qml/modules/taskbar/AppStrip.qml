// Приложения на панели задач.
// Если включено Settings.data.taskbarCurrentWorkspaceOnly (по умолчанию — да),
// показываются только окна, открытые на текущем активном воркспейсе
// (а если открыта только одна панель на всю систему — на активных воркспейсах
// мониторов). Закреплённые приложения без окон можно тоже скрыть или оставить
// в «Настройки → Рабочий стол и окна».
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.services

Item {
    id: root
    required property var bar

    implicitWidth: bar.vertical ? 48 : row.implicitWidth
    implicitHeight: bar.vertical ? row.implicitHeight : 48

    readonly property var toplevels: ToplevelManager.toplevels.values
    readonly property var hyprToplevels: Hyprland.toplevels.values

    // Какие воркспейсы сейчас активны на экранах
    readonly property var activeWsIds: {
        const _ = Hyprland.focusedWorkspace?.id;
        const mons = Hyprland.monitors.values;
        // Если на другом мониторе панель выключена, его активный стол тоже можно учитывать
        // либо показывать строго активный стол текущего экрана / сфокусированного монитора.
        const barScreens = Quickshell.screens.filter(s => Bar.shownOn(s.name));
        const singleBar = barScreens.length <= 1 && Quickshell.screens.length > 1;
        if (singleBar && Settings.data.taskbarAllMonitorsWorkspaces) {
            return mons.map(m => m.activeWorkspace?.id ?? -1).filter(id => id > 0);
        }
        const ws = Hypr.activeWorkspaceFor(bar.modelData.name);
        return ws && ws.id > 0 ? [ws.id] : [];
    }

    // Принадлежит ли ToplevelManager-окно одному из активных воркспейсов
    function isOnActiveWorkspace(tl) {
        if (!Settings.data.taskbarCurrentWorkspaceOnly)
            return true;
        if (activeWsIds.length === 0)
            return true;
        // Ищем соответствие в Hyprland.toplevels по wayland-объекту или совпадению класса/заголовка
        for (const h of hyprToplevels) {
            if (h.wayland === tl) {
                const wsName = h.workspace?.name ?? h.lastIpcObject?.workspace?.name ?? "";
                if (wsName === "special:minimized")
                    return true;
                const wsId = h.workspace?.id ?? h.lastIpcObject?.workspace?.id ?? -1;
                return activeWsIds.includes(wsId);
            }
        }
        for (const h of hyprToplevels) {
            const cls = h.lastIpcObject?.class ?? h.wayland?.appId ?? "";
            if (cls === tl.appId && (h.title === tl.title || h.lastIpcObject?.title === tl.title)) {
                const wsName = h.workspace?.name ?? h.lastIpcObject?.workspace?.name ?? "";
                if (wsName === "special:minimized")
                    return true;
                const wsId = h.workspace?.id ?? h.lastIpcObject?.workspace?.id ?? -1;
                return activeWsIds.includes(wsId);
            }
        }
        return false;
    }

    readonly property var items: {
        if (Apps.all.length === 0)
            return [];
        const _ = activeWsIds;
        const __ = hyprToplevels.length;
        const onlyCurrent = Settings.data.taskbarCurrentWorkspaceOnly;
        const showPinned = !onlyCurrent || Settings.data.taskbarShowPinned;
        const result = [];
        const seen = {};
        const keyFor = t => {
            const e = (t.appId === "pixel-shell" || t.appId === "pixel-files") ? Apps.forWindow(t.appId, t.title) : Apps.forWindow(t.appId);
            return e ? e.id : "window:" + t.appId;
        };
        const groups = {};
        for (const t of toplevels) {
            if (!isOnActiveWorkspace(t))
                continue;
            const k = keyFor(t);
            (groups[k] = groups[k] ?? []).push(t);
        }
        if (showPinned) {
            for (const id of Settings.data.pinnedApps) {
                const e = Apps.byId(id);
                if (!e || seen[e.id])
                    continue;
                seen[e.id] = true;
                result.push({
                    key: e.id,
                    entry: e,
                    pinned: true,
                    windows: groups[e.id] ?? []
                });
            }
        }
        for (const k of Object.keys(groups)) {
            if (seen[k])
                continue;
            seen[k] = true;
            const e = k.startsWith("window:") ? null : Apps.byId(k);
            result.push({
                key: k,
                entry: e,
                pinned: Settings.data.pinnedApps.includes(k),
                windows: groups[k],
                appId: groups[k][0].appId
            });
        }
        return result;
    }

    GridLayout {
        id: row
        anchors.centerIn: parent
        flow: root.bar.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
        rowSpacing: 4
        columnSpacing: 4

        Repeater {
            model: ScriptModel {
                values: root.items
                objectProp: "key"
            }

            AppButton {
                required property var modelData
                item: modelData
                bar: root.bar
            }
        }
    }
}
