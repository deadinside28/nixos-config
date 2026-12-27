pragma Singleton

// Сервис «Pixel Proton»: глобальные флаги Proton, сканер Steam-игр и подмена DLL.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

Singleton {
    id: root

    property var flags: ({
            wayland: false,
            hdr: false,
            ntsync: true,
            nvapi: true,
            dlssPreset: "off",
            fsr4Upgrade: false,
            optiscaler: false,
            mangohud: true,
            gamemode: false,
            protonLog: false,
            disableBineMods: false,
            bineConfigDir: "",
            customEnv: ""
        })
    property string envPath: ""
    property string dllLibraryDir: ""
    property var dllLibrary: []
    property var protons: []
    property var games: []
    property var bine: ({
            profilesDir: "",
            layers: [],
            upscalerPlugin: "",
            profiles: []
        })
    property bool scanning: scanProc.running
    property string statusText: ""
    property string errorText: ""

    function refresh() {
        stateProc.running = false;
        stateProc.running = true;
    }

    function scanGames() {
        scanProc.running = false;
        scanProc.running = true;
    }

    function setFlag(key, value) {
        const next = Object.assign({}, flags);
        next[key] = value;
        flags = next;
        saveTimer.restart();
    }

    function saveNow() {
        saveProc.running = false;
        saveProc.command = [Nix.proton, "save-flags", JSON.stringify(flags)];
        saveProc.running = true;
    }

    function swapDll(targetPath, sourcePath) {
        errorText = "";
        statusText = "Подмена DLL…";
        opProc.running = false;
        opProc.kind = "swap";
        opProc.command = [Nix.proton, "swap-dll", targetPath, sourcePath];
        opProc.running = true;
    }

    function restoreDll(targetPath) {
        errorText = "";
        statusText = "Восстановление оригинала…";
        opProc.running = false;
        opProc.kind = "restore";
        opProc.command = [Nix.proton, "restore-dll", targetPath];
        opProc.running = true;
    }

    function importDll(sourcePath) {
        errorText = "";
        statusText = "Добавление в библиотеку…";
        opProc.running = false;
        opProc.kind = "import";
        opProc.command = [Nix.proton, "import-dll", sourcePath];
        opProc.running = true;
    }

    function saveBineProfile(profile) {
        errorText = "";
        statusText = "Сохранение профиля bine…";
        opProc.running = false;
        opProc.kind = "bine-save";
        opProc.command = [Nix.proton, "bine-save-profile", JSON.stringify(profile)];
        opProc.running = true;
    }

    function toggleBineProfile(file, enabled) {
        errorText = "";
        opProc.running = false;
        opProc.kind = "bine-toggle";
        opProc.command = [Nix.proton, "bine-toggle-profile", String(file), enabled ? "1" : "0"];
        opProc.running = true;
    }

    function deleteBineProfile(file) {
        errorText = "";
        opProc.running = false;
        opProc.kind = "bine-delete";
        opProc.command = [Nix.proton, "bine-delete-profile", String(file)];
        opProc.running = true;
    }

    Timer {
        id: saveTimer
        interval: 250
        onTriggered: root.saveNow()
    }

    Process {
        id: stateProc
        command: [Nix.proton, "state"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (d.flags)
                        root.flags = d.flags;
                    root.envPath = d.envPath ?? "";
                    root.dllLibraryDir = d.dllLibraryDir ?? "";
                    root.dllLibrary = d.dllLibrary ?? [];
                    root.protons = d.protons ?? [];
                    if (d.bine)
                        root.bine = d.bine;
                } catch (e) {}
            }
        }
    }

    Process {
        id: saveProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.ok)
                        root.statusText = "Применено сразу (" + r.count + " перем. · " + (r.syncedProtons ?? 0) + " сборок Proton) — Steam перезапускать не нужно";
                } catch (e) {}
            }
        }
    }

    Process {
        id: scanProc
        command: [Nix.proton, "scan-games"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.games = JSON.parse(text);
                } catch (e) {
                    root.games = [];
                }
            }
        }
    }

    Process {
        id: opProc
        property string kind: ""
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.ok) {
                        root.errorText = "";
                        root.statusText = opProc.kind === "swap"
                            ? "DLL заменена (оригинал сохранён в .pixel-bak)"
                            : opProc.kind === "restore"
                            ? "Оригинальная DLL восстановлена"
                            : opProc.kind === "bine-save"
                            ? "Профиль bine сохранён (" + (r.file ?? "") + ")"
                            : opProc.kind === "bine-toggle"
                            ? (r.enabled ? "Профиль bine включён" : "Профиль bine отключён")
                            : opProc.kind === "bine-delete"
                            ? "Профиль bine удалён"
                            : "DLL добавлена в библиотеку";
                        if (opProc.kind === "import" || opProc.kind.startsWith("bine-"))
                            root.refresh();
                        else
                            root.scanGames();
                    } else {
                        root.errorText = r.error ?? "Ошибка операции";
                        root.statusText = "";
                    }
                } catch (e) {
                    root.errorText = "Не удалось выполнить операцию";
                }
            }
        }
    }
}
