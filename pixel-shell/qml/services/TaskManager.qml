pragma Singleton

// Служба «Диспетчера задач» и раздела «Настройки → Службы»:
//   • получает живую телеметрию от pixel-taskman (ЦП, ОЗУ, ГПУ с 4 движками:
//     3D, Копирование, Видеодекодер, Видеокодер, VRAM, Диски, Сеть, Процессы);
//   • хранит историю за 60 секунд для плавных графиков MD3E;
//   • управляет процессами (SIGTERM, SIGKILL, SIGSTOP/SIGCONT, nice/приоритет);
//   • управляет автозагрузкой (~/.config/autostart/*.desktop);
//   • получает список служб systemd с русскими описаниями и логами journalctl.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

Singleton {
    id: root

    readonly property int historyLength: 60
    property real updateInterval: 1.0

    property var cpu: ({
        model: "Процессор",
        physicalCores: 1,
        logicalCores: 1,
        maxGhz: 0,
        curGhz: 0,
        percent: 0,
        cores: [],
        processes: 0,
        threads: 0,
        handles: 0,
        uptimeSec: 0
    })

    property var memory: ({
        total: 0,
        used: 0,
        available: 0,
        free: 0,
        cached: 0,
        buffers: 0,
        shared: 0,
        dirty: 0,
        swapTotal: 0,
        swapUsed: 0,
        percent: 0
    })

    property var gpu: ({
        available: false,
        name: "Не обнаружено",
        driver: "",
        pci: "",
        util3d: 0,
        utilCopy: 0,
        utilEncode: 0,
        utilDecode: 0,
        utilTotal: 0,
        vramUsed: 0,
        vramTotal: 0,
        gttUsed: 0,
        gttTotal: 0,
        tempC: 0,
        clockMhz: 0,
        memClockMhz: 0,
        powerW: 0,
        fanPercent: 0
    })

    property var disks: []
    property var network: []
    property var processes: []

    // История 60 точек (0..100)
    property var cpuHistory: []
    property var coresHistory: []
    property var memHistory: []
    property var gpu3dHistory: []
    property var gpuCopyHistory: []
    property var gpuDecodeHistory: []
    property var gpuEncodeHistory: []
    property var gpuVramHistory: []
    property var diskHistory: ({})
    property var netHistory: ({})

    // Автозагрузка и службы
    property var autostart: []
    property bool autostartLoading: false

    property var services: []
    property bool servicesLoading: false
    property string serviceLogsUnit: ""
    property string serviceLogsScope: "system"
    property string serviceLogsText: ""
    property bool serviceLogsLoading: false

    function pushSample(arr, val) {
        const next = (arr || []).slice();
        next.push(Number(val) || 0);
        while (next.length > root.historyLength)
            next.shift();
        while (next.length < root.historyLength)
            next.unshift(0);
        return next;
    }

    function applySnapshot(data) {
        if (!data)
            return;

        if (data.cpu) {
            root.cpu = data.cpu;
            root.cpuHistory = pushSample(root.cpuHistory, data.cpu.percent);
            const cores = data.cpu.cores || [];
            const prevCores = (root.coresHistory || []).slice();
            const nextCores = [];
            for (let i = 0; i < cores.length; i++) {
                nextCores.push(pushSample(prevCores[i] || [], cores[i]));
            }
            root.coresHistory = nextCores;
        }

        if (data.memory) {
            root.memory = data.memory;
            root.memHistory = pushSample(root.memHistory, data.memory.percent);
        }

        if (data.gpu) {
            root.gpu = data.gpu;
            root.gpu3dHistory = pushSample(root.gpu3dHistory, data.gpu.util3d);
            root.gpuCopyHistory = pushSample(root.gpuCopyHistory, data.gpu.utilCopy);
            root.gpuDecodeHistory = pushSample(root.gpuDecodeHistory, data.gpu.utilDecode);
            root.gpuEncodeHistory = pushSample(root.gpuEncodeHistory, data.gpu.utilEncode);
            const vramPct = data.gpu.vramTotal > 0 ? (data.gpu.vramUsed * 100.0 / data.gpu.vramTotal) : 0;
            root.gpuVramHistory = pushSample(root.gpuVramHistory, vramPct);
        }

        if (data.disks) {
            root.disks = data.disks;
            const dh = Object.assign({}, root.diskHistory);
            for (const d of data.disks) {
                const prev = dh[d.name] || { active: [], read: [], write: [] };
                dh[d.name] = {
                    active: pushSample(prev.active, d.activePercent),
                    read: pushSample(prev.read, (d.readBps || 0) / (1024 * 1024)),
                    write: pushSample(prev.write, (d.writeBps || 0) / (1024 * 1024))
                };
            }
            root.diskHistory = dh;
        }

        const nets = data.network || data.networks;
        if (nets) {
            root.network = nets;
            const nh = Object.assign({}, root.netHistory);
            for (const n of nets) {
                const prev = nh[n.name] || { rx: [], tx: [] };
                nh[n.name] = {
                    rx: pushSample(prev.rx, (n.rxBps || 0) / 1024),
                    tx: pushSample(prev.tx, (n.txBps || 0) / 1024)
                };
            }
            root.netHistory = nh;
        }

        if (data.processes) {
            root.processes = data.processes;
        }
    }

    // Потоковый процесс мониторинга (работает, пока открыт Диспетчер задач)
    Process {
        id: monitorProc
        running: Ui.taskManagerOpen
        command: [Nix.taskman, "monitor", String(root.updateInterval)]
        stdout: SplitParser {
            onRead: line => {
                const s = line.trim();
                if (!s)
                    return;
                try {
                    root.applySnapshot(JSON.parse(s));
                } catch (e) {}
            }
        }
    }

    // Однократный снимок по запросу
    Process {
        id: onceProc
        command: [Nix.taskman, "once"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.applySnapshot(JSON.parse(text));
                } catch (e) {}
            }
        }
    }

    function refreshOnce() {
        if (!onceProc.running)
            onceProc.running = true;
    }

    // --- Управление процессами --------------------------------------------
    Process {
        id: procActionRunner
        property var args: []
        command: [Nix.taskman, ...args]
        onExited: root.refreshOnce()
    }

    function endTask(pid, force) {
        if (!pid)
            return;
        procActionRunner.args = [force ? "kill-force" : "kill", String(pid)];
        procActionRunner.running = false;
        procActionRunner.running = true;
    }

    function togglePause(pid, isStopped) {
        if (!pid)
            return;
        procActionRunner.args = [isStopped ? "resume" : "stop", String(pid)];
        procActionRunner.running = false;
        procActionRunner.running = true;
    }

    function setPriority(pid, niceVal) {
        if (!pid)
            return;
        procActionRunner.args = ["renice", String(pid), String(niceVal)];
        procActionRunner.running = false;
        procActionRunner.running = true;
    }

    function openProcessLocation(proc) {
        if (!proc || !proc.exe)
            return;
        const idx = proc.exe.lastIndexOf("/");
        const dir = idx > 0 ? proc.exe.slice(0, idx) : "/";
        Files.open(dir);
    }

    // --- Автозагрузка -----------------------------------------------------
    Process {
        id: autostartProc
        command: [Nix.taskman, "autostart"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.autostartLoading = false;
                try {
                    root.autostart = JSON.parse(text);
                } catch (e) {
                    root.autostart = [];
                }
            }
        }
    }

    function refreshAutostart() {
        root.autostartLoading = true;
        autostartProc.running = false;
        autostartProc.running = true;
    }

    Process {
        id: autostartMutProc
        property var args: []
        command: [Nix.taskman, ...args]
        onExited: root.refreshAutostart()
    }

    function toggleAutostart(file, enabled) {
        autostartMutProc.args = ["autostart-toggle", String(file), enabled ? "true" : "false"];
        autostartMutProc.running = false;
        autostartMutProc.running = true;
    }

    function removeAutostart(file) {
        autostartMutProc.args = ["autostart-remove", String(file)];
        autostartMutProc.running = false;
        autostartMutProc.running = true;
    }

    function addAutostart(name, execCmd, icon, comment) {
        autostartMutProc.args = ["autostart-add", String(name), String(execCmd), String(icon || "application-x-executable"), String(comment || "")];
        autostartMutProc.running = false;
        autostartMutProc.running = true;
    }

    // --- Службы systemd ---------------------------------------------------
    Process {
        id: servicesProc
        command: [Nix.taskman, "services"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.servicesLoading = false;
                try {
                    root.services = JSON.parse(text);
                } catch (e) {
                    root.services = [];
                }
            }
        }
    }

    function refreshServices() {
        root.servicesLoading = true;
        servicesProc.running = false;
        servicesProc.running = true;
    }

    Process {
        id: serviceActionProc
        property var args: []
        command: [Nix.taskman, ...args]
        onExited: root.refreshServices()
    }

    function controlService(unit, scope, action) {
        serviceActionProc.args = ["service-action", String(scope || "system"), String(action), String(unit)];
        serviceActionProc.running = false;
        serviceActionProc.running = true;
    }

    Process {
        id: serviceLogsProc
        property string scope: "system"
        property string unit: ""
        command: [Nix.taskman, "service-logs", scope, unit, "80"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.serviceLogsLoading = false;
                try {
                    const o = JSON.parse(text);
                    root.serviceLogsText = o.logs || "Журнал пуст";
                } catch (e) {
                    root.serviceLogsText = text || "Не удалось прочитать журнал";
                }
            }
        }
    }

    function loadServiceLogs(unit, scope) {
        if (root.serviceLogsUnit === unit && root.serviceLogsScope === scope && root.serviceLogsText !== "") {
            root.serviceLogsUnit = "";
            root.serviceLogsText = "";
            return;
        }
        root.serviceLogsUnit = unit;
        root.serviceLogsScope = scope || "system";
        root.serviceLogsText = "";
        root.serviceLogsLoading = true;
        serviceLogsProc.scope = root.serviceLogsScope;
        serviceLogsProc.unit = unit;
        serviceLogsProc.running = false;
        serviceLogsProc.running = true;
    }

    // --- Форматирование ---------------------------------------------------
    function formatBytes(b) {
        const bytes = Number(b) || 0;
        if (bytes <= 0)
            return "0 Б";
        const units = ["Б", "КБ", "МБ", "ГБ", "ТБ"];
        let i = 0;
        let val = bytes;
        while (val >= 1024 && i < units.length - 1) {
            val /= 1024;
            i++;
        }
        return (val >= 100 || i === 0 ? val.toFixed(0) : val >= 10 ? val.toFixed(1) : val.toFixed(2)) + " " + units[i];
    }

    function formatRate(bps) {
        const val = Number(bps) || 0;
        if (val <= 0)
            return "0 КБ/с";
        if (val < 1024)
            return val.toFixed(0) + " Б/с";
        if (val < 1024 * 1024)
            return (val / 1024).toFixed(1) + " КБ/с";
        if (val < 1024 * 1024 * 1024)
            return (val / (1024 * 1024)).toFixed(1) + " МБ/с";
        return (val / (1024 * 1024 * 1024)).toFixed(2) + " ГБ/с";
    }

    function formatUptime(sec) {
        const s = Math.max(0, Math.floor(Number(sec) || 0));
        const d = Math.floor(s / 86400);
        const h = Math.floor((s % 86400) / 3600);
        const m = Math.floor((s % 3600) / 60);
        const r = s % 60;
        const pad = n => (n < 10 ? "0" + n : String(n));
        return (d > 0 ? d + " дн. " : "") + pad(h) + ":" + pad(m) + ":" + pad(r);
    }
}
