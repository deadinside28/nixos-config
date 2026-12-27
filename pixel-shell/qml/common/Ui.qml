pragma Singleton

// Что сейчас открыто. Одна точка правды для панелей, чтобы открытие одной
// закрывало другие и чтобы IPC и кнопки на панели задач дёргали одно и то же.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Singleton {
    id: root

    // "" | launcher | quicksettings | power | clipboard | overview
    property string panel: ""
    // Экран, на котором открыта панель (имя выхода). Пусто — экран с фокусом.
    property string panelScreen: ""

    property bool locked: false
    // Композитор подтвердил блокировку (WlSessionLock.secure, ставит Lock.qml):
    // только тогда экран действительно закрыт и можно засыпать
    property bool lockSecure: false
    property bool caffeine: false
    property bool recording: false
    // Идёт ли запись экрана (gpu-screen-recorder запускает pixel-record)
    Process {
        id: recCheck
        command: ["pidof", "gpu-screen-recorder"]
        onExited: code => root.recording = code === 0
    }
    // Идёт ли запись — сообщает pixel-record (pixel-shell record started/
    // stopped); здесь — только проверка при запуске оболочки, без опроса
    Component.onCompleted: recCheck.running = true

    // Окно «Настройки» и открытый в нём раздел
    property bool settingsOpen: false
    property string settingsPage: "network"
    property bool updateWindowOpen: false // окно с прогрессом обновления и логом
    property bool storeOpen: false // «Магазин» (modules/store)
    property bool notesOpen: false // «Заметки» (modules/notes)
    property bool calendarOpen: false // «Календарь» (modules/calendar)
    property bool taskManagerOpen: false // «Диспетчер задач» (modules/taskmanager)
    property bool protonOpen: false // «Proton» (modules/proton)

    // Раздел «Настроек»; «Магазин» запускается отдельным процессом (pixel-app)
    function goSettings(page) {
        if (page === "store")
            Quickshell.execDetached(["pixel-app", "store", "open"]);
        else if (page === "taskmanager")
            taskManagerOpen = true;
        else if (page)
            settingsPage = page;
    }
    function openSettings(page) {
        if (page === "store") {
            Quickshell.execDetached(["pixel-app", "store", "open"]);
            close();
            return;
        }
        if (page === "taskmanager") {
            taskManagerOpen = true;
            close();
            return;
        }
        if (page)
            settingsPage = page;
        settingsOpen = true;
        close();
    }

    readonly property string focusedScreen: Hyprland.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "")
    readonly property string activeScreen: panelScreen || focusedScreen

    // Экран запоминается в момент открытия: панель не должна уезжать за
    // фокусом, пока открыта.
    function toggle(name, screen) {
        if (panel === name) {
            close();
            return;
        }
        // Клик по кнопке на панели задач сперва снимает захват фокуса
        // (панель закрывается), а потом доходит до кнопки — не открываем снова.
        if (panel === "" && lastClosed === name && Date.now() - lastClosedAt < 350)
            return;
        open(name, screen);
    }
    // Активное всплывающее меню панели задач (трей / AppMenu / Updates) — всегда только одно
    property var activePopup: null
    property real popupOpenedAt: 0
    function claimPopup(p) {
        const prev = activePopup;
        activePopup = p;
        if (p)
            popupOpenedAt = Date.now();
        if (prev && prev !== p) {
            if (typeof prev.close === "function")
                prev.close();
            else
                prev.visible = false;
        }
    }
    function releasePopup(p) {
        if (activePopup === p)
            activePopup = null;
    }

    // Если переключили воркспейс с клавиатуры, пока открыто контекстное меню — закрываем его
    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() {
            if (root.activePopup && Date.now() - root.popupOpenedAt > 150)
                root.claimPopup(null);
        }
    }

    function open(name, screen) {
        claimPopup(null);
        panelScreen = screen || (panel !== "" && panelScreen ? panelScreen : focusedScreen);
        panel = name;
    }
    property string lastClosed: ""
    property real lastClosedAt: 0
    function close() {
        if (panel !== "") {
            lastClosed = panel;
            lastClosedAt = Date.now();
        }
        panel = "";
    }
}
