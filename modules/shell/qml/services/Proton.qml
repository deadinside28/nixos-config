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
            customEnv: ""
        })
    property string envPath: ""
    property string dllLibraryDir: ""
    property var dllLibrary: []
    property var protons: []
    property var games: []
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
                            : "DLL добавлена в библиотеку";
                        if (opProc.kind === "import")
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
