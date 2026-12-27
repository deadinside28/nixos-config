pragma Singleton

// Помощники Hyprland: воркспейсы экрана, переключение, окна.
import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
    id: root

    function workspacesFor(screenName) {
        return Hyprland.workspaces.values.filter(ws => ws.id > 0 && ws.monitor?.name === screenName).sort((a, b) => a.id - b.id);
    }
    // Все обычные воркспейсы (1..N) со всех мониторов, отсортированные по номеру
    function allWorkspaces() {
        return Hyprland.workspaces.values.filter(ws => ws.id > 0).sort((a, b) => a.id - b.id);
    }
    function activeWorkspaceFor(screenName) {
        return Hyprland.monitors.values.find(m => m.name === screenName)?.activeWorkspace ?? null;
    }
    function isWorkspaceActive(wsId) {
        return Hyprland.monitors.values.some(m => m.activeWorkspace?.id === wsId);
    }
    function isWorkspaceFocused(wsId) {
        return (Hyprland.focusedWorkspace?.id ?? -1) === wsId;
    }
    function focusWorkspace(id) {
        Hyprland.dispatch(`hl.dsp.focus({ workspace = ${id} })`);
    }
    function normAddr(address) {
        const a = String(address ?? "");
        return a.startsWith("0x") ? a : ("0x" + a);
    }
    function focusWindow(address) {
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${normAddr(address)}" })`);
    }
    function closeWindow(address) {
        Hyprland.dispatch(`hl.dsp.window.close({ window = "address:${normAddr(address)}" })`);
    }
    function exit() {
        Hyprland.dispatch("hl.dsp.exit()");
    }
    function dpms(on) {
        Hyprland.dispatch(`hl.dsp.dpms({ action = "${on ? "on" : "off"}" })`);
    }
}
