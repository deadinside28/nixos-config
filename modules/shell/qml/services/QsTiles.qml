pragma Singleton

// Каталог плиток быстрых настроек. Какие из них показывать и в каком
// порядке — Settings.data.qsTiles («Настройки → Быстрые настройки»).
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

Singleton {
    id: root

    // Режимы планировщика sched-ext (scx-loader D-Bus: 0=Auto, 1=Gaming, 2=PowerSave, 3=LowLatency)
    readonly property var scxModes: [
        { id: 0, label: "Авто", icon: "memory" },
        { id: 1, label: "Игры", icon: "sports_esports" },
        { id: 3, label: "Мин. задержка", icon: "bolt" },
        { id: 2, label: "Экономия", icon: "eco" }
    ]
    property int scxModeIdx: 0
    Process {
        id: scxQuery
        running: Nix.scx
        command: [
            "gdbus", "call", "--system",
            "--dest", "org.scx.Loader",
            "--object-path", "/org/scx/Loader",
            "--method", "org.freedesktop.DBus.Properties.Get",
            "org.scx.Loader", "SchedulerMode"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/uint32\s+(\d+)/);
                if (!m)
                    return;
                const modeId = parseInt(m[1]);
                const idx = root.scxModes.findIndex(x => x.id === modeId);
                if (idx >= 0)
                    root.scxModeIdx = idx;
            }
        }
    }
    function cycleScxMode() {
        scxModeIdx = (scxModeIdx + 1) % scxModes.length;
        const m = scxModes[scxModeIdx];
        Quickshell.execDetached([
            "gdbus", "call", "--system",
            "--dest", "org.scx.Loader",
            "--object-path", "/org/scx/Loader",
            "--method", "org.scx.Loader.SwitchScheduler",
            "scx_bpfland", String(m.id)
        ]);
    }

    readonly property var all: [
        {
            id: "internet",
            label: "Интернет",
            icon: () => Net.icon,
            sub: () => Net.label,
            active: () => Net.online || Net.wifiEnabled,
            toggle: () => Net.hasWifi && Net.setWifi(!Net.wifiEnabled),
            details: () => Ui.openSettings("network")
        },
        {
            id: "bluetooth",
            label: "Bluetooth",
            icon: () => Bt.icon,
            sub: () => Bt.label,
            active: () => Bt.enabled,
            toggle: () => Bt.setEnabled(!Bt.enabled),
            details: () => Ui.openSettings("bluetooth")
        },
        {
            id: "quickshare",
            label: "Quick Share",
            available: () => QuickShare.enabled,
            icon: () => QuickShare.visibility === "hidden" ? "share_off" : "share",
            sub: () => QuickShare.visibilityLabel,
            active: () => QuickShare.available && QuickShare.visibility !== "hidden",
            toggle: () => QuickShare.toggleVisible(),
            details: () => Ui.openSettings("quickshare")
        },
        {
            id: "dnd",
            label: "Не беспокоить",
            icon: () => Notifs.effectiveDnd ? "do_not_disturb_on" : "do_not_disturb_off",
            sub: () => Settings.data.dnd ? "Включено" : (Notifs.fullscreenActive && Settings.data.dndFullscreen) ? "Авто (игра)" : "Выключено",
            active: () => Notifs.effectiveDnd,
            toggle: () => Settings.data.dnd = !Settings.data.dnd
        },
        {
            id: "scx",
            label: "Планировщик",
            available: () => Nix.scx,
            icon: () => root.scxModes[root.scxModeIdx].icon,
            sub: () => root.scxModes[root.scxModeIdx].label,
            active: () => root.scxModeIdx !== 0,
            toggle: () => root.cycleScxMode()
        },
        {
            id: "night",
            label: "Ночной режим",
            icon: () => "nightlight",
            sub: () => Settings.data.nightLight ? Settings.data.nightTemp + " K" : "Выключен",
            active: () => Settings.data.nightLight,
            toggle: () => NightLight.toggle()
        },
        {
            id: "dark",
            label: "Тёмная тема",
            icon: () => "contrast",
            sub: () => Settings.data.darkMode ? "Включена" : "Выключена",
            active: () => Settings.data.darkMode,
            toggle: () => Settings.data.darkMode = !Settings.data.darkMode
        },
        {
            id: "mic",
            label: "Микрофон",
            icon: () => Audio.micMuted ? "mic_off" : "mic",
            sub: () => Audio.micMuted ? "Выключен" : Math.round(Audio.micVolume * 100) + "%",
            active: () => !Audio.micMuted && Audio.source !== null,
            toggle: () => Audio.toggleMicMute()
        },
        {
            id: "caffeine",
            label: "Без сна",
            icon: () => "coffee",
            sub: () => Ui.caffeine ? "Экран не гаснет" : "Выключено",
            active: () => Ui.caffeine,
            toggle: () => Ui.caffeine = !Ui.caffeine
        },
        {
            id: "record",
            label: "Запись экрана",
            icon: () => Ui.recording ? "stop_circle" : "screen_record",
            sub: () => Ui.recording ? "Нажми, чтобы остановить" : ({
                        screen: "Весь экран",
                        area: "Область",
                        window: "Окно"
                    })[Settings.data.recArea],
            active: () => Ui.recording,
            // идёт запись — остановить, иначе — выбрать, что записывать
            toggle: () => {
                if (Ui.recording) {
                    Quickshell.execDetached(["pixel-record"]);
                    Ui.close();
                } else
                    Ui.open("record");
            }
        },
        {
            id: "screenshot",
            label: "Скриншот",
            icon: () => "screenshot_region",
            sub: () => "Область",
            active: () => false,
            toggle: () => {
                Ui.close();
                Quickshell.execDetached(["sh", "-c", "sleep 0.4; pixel-screenshot area"]);
            }
        },
        {
            id: "lens",
            label: "Обвести и найти",
            icon: () => "frame_inspect",
            sub: () => "Поиск по экрану",
            active: () => false,
            toggle: () => {
                Ui.close();
                Quickshell.execDetached(["sh", "-c", "sleep 0.4; pixel-shell lens search"]);
            }
        },
        {
            id: "translate",
            label: "Перевод экрана",
            icon: () => "translate",
            sub: () => Lens.active && Lens.mode === "live" ? "В реальном времени" : "Перевести всё",
            active: () => Lens.active && Lens.mode === "live",
            toggle: () => {
                Ui.close();
                if (Lens.active)
                    Lens.stop();
                else
                    Quickshell.execDetached(["sh", "-c", "sleep 0.4; pixel-shell lens translate"]);
            }
        },
        {
            id: "clipboard",
            label: "Буфер обмена",
            icon: () => "content_paste",
            sub: () => "История",
            active: () => false,
            toggle: () => Ui.open("clipboard")
        },
        {
            id: "layout",
            label: "Раскладка",
            icon: () => "keyboard",
            sub: () => Keyboard.layoutName || "—",
            active: () => false,
            toggle: () => Keyboard.next()
        },
        {
            id: "windowmode",
            label: "Окна",
            icon: () => WindowModes.presetInfo(WindowModes.effectivePreset(WindowModes.activeWorkspace)).icon,
            sub: () => WindowModes.presetInfo(WindowModes.effectivePreset(WindowModes.activeWorkspace)).label,
            active: () => WindowModes.workspacePreset(WindowModes.activeWorkspace) !== "",
            toggle: () => WindowModes.cycleActive(),
            details: () => Ui.openSettings("windows")
        },
        {
            id: "wallpaper",
            label: "Живые обои",
            icon: () => "animated_images",
            sub: () => WallpaperEngine.active ? "Включены" : "Выключены",
            active: () => WallpaperEngine.active,
            toggle: () => {
                Wallpapers.target = "";
                Wallpapers.apply(WallpaperEngine.active ? {
                    type: "image",
                    image: Settings.data.wallpaper
                } : {
                    type: "engine",
                    engine: Settings.data.engineWallpaper,
                    preview: Settings.data.enginePreview
                });
            }
        },
        {
            id: "overview",
            label: "Обзор",
            icon: () => "overview",
            sub: () => "Все окна",
            active: () => false,
            toggle: () => Ui.open("overview")
        },
        {
            id: "settings",
            label: "Настройки",
            icon: () => "settings",
            sub: () => "Все параметры",
            active: () => false,
            toggle: () => Ui.openSettings("")
        }
    ]

    // available() — плитка имеет смысл только при включённой функции
    function byId(id) {
        return all.find(t => t.id === id && (!t.available || t.available())) ?? null;
    }
}
