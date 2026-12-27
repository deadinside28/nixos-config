// «Диспетчер задач» Pixel Shell в стиле Material 3 Expressive (уровня Windows 11 Task Manager):
//   1. «Процессы» — живая таблица с иконками, категориями (Приложения / Фоновые),
//      тепловой картой нагрузки (ЦП, ОЗУ, Диск, ГПУ, VRAM), сортировкой по возрастанию
//      и убыванию для каждой колонки, поиском, снятием задачи, паузой и приоритетом.
//   2. «Производительность» — графики в реальном времени:
//      • ЦП (общая загрузка или по каждому логическому ядру/потоку);
//      • Память (график + шкала состава ОЗУ и подкачки);
//      • ГПУ (4 отдельных движка как в Windows: 3D/Графика, Копирование,
//        Видеодекодер Video Decode, Видеокодер Video Encode + график VRAM,
//        температура, частоты и энергопотребление);
//      • Диски (активное время % и скорости чтения/записи по каждому накопителю);
//      • Сеть (скорость приёма/отправки по интерфейсам Ethernet и Wi-Fi).
//   3. «Автозагрузка» — управление приложениями при входе в систему, оценка
//      влияния на запуск, добавление и удаление элементов.
//   4. «Службы» — быстрый просмотр и управление службами systemd (также доступно
//      в «Настройки → Службы»).

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.widgets
import qs.services
import Pixel.MD3E

Scope {
    id: root

    LazyLoader {
        active: Ui.taskManagerOpen

        FloatingWindow {
            id: win
            title: "Диспетчер задач"
            implicitWidth: 1240
            implicitHeight: 800
            minimumSize: Qt.size(920, 600)
            color: Theme.surfaceContainer
            visible: true
            onVisibleChanged: if (!visible)
                Ui.taskManagerOpen = false

            // Компактная кнопка MD3E для таблиц, карточек и панелей действий
            component MiniButton: Rectangle {
                id: mb
                property string text: ""
                property string icon: ""
                property string variant: "tonal" // filled | tonal | outlined | text | danger
                property bool disabled: false
                signal clicked

                readonly property color fg: {
                    if (disabled)
                        return Theme.alpha(Theme.fgSurface, 0.38);
                    switch (variant) {
                    case "filled":
                        return Theme.fgPrimary;
                    case "tonal":
                        return Theme.fgSecondaryContainer;
                    case "danger":
                        return Theme.fgError;
                    default:
                        return Theme.primary;
                    }
                }

                implicitHeight: 34
                implicitWidth: mbRow.implicitWidth + (variant === "text" ? 18 : 26)
                radius: height / 2
                color: {
                    if (variant === "text" || variant === "outlined")
                        return "transparent";
                    if (disabled)
                        return Theme.alpha(Theme.fgSurface, 0.12);
                    switch (variant) {
                    case "filled":
                        return Theme.primary;
                    case "tonal":
                        return Theme.secondaryContainer;
                    case "danger":
                        return Theme.error;
                    }
                    return "transparent";
                }
                border.width: variant === "outlined" ? 1 : 0
                border.color: disabled ? Theme.alpha(Theme.outline, 0.38) : Theme.outline

                RowLayout {
                    id: mbRow
                    anchors.centerIn: parent
                    spacing: 6
                    MIcon {
                        visible: mb.icon !== ""
                        icon: mb.icon
                        size: 16
                        color: mb.fg
                    }
                    MText {
                        text: mb.text
                        color: mb.fg
                        size: Theme.type.labelM
                        weight: Theme.strongWeight
                    }
                }

                StateLayer {
                    color: mb.fg
                    disabled: mb.disabled
                    onClicked: mb.clicked()
                }
            }

            // Плавный график истории (Canvas) в стиле Material 3 Expressive
            component SparkGraph: Item {
                id: graph
                property var values: []
                property var secondaryValues: []
                property real maxValue: 100
                property bool autoScale: false
                property color lineColor: Theme.primary
                property color secondaryColor: Theme.tertiary
                property color gridColor: Theme.outlineVariant
                property bool showGrid: true
                property real fillAlpha: 0.22

                onValuesChanged: canvas.requestPaint()
                onSecondaryValuesChanged: canvas.requestPaint()
                onLineColorChanged: canvas.requestPaint()

                Canvas {
                    id: canvas
                    anchors.fill: parent

                    onPaint: {
                        const ctx = getContext("2d");
                        const w = width;
                        const h = height;
                        ctx.clearRect(0, 0, w, h);
                        if (w <= 2 || h <= 2)
                            return;

                        const arr = graph.values || [];
                        const arr2 = graph.secondaryValues || [];

                        let maxV = graph.maxValue > 0 ? graph.maxValue : 100;
                        if (graph.autoScale) {
                            let peak = 1;
                            for (let i = 0; i < arr.length; i++)
                                if (arr[i] > peak) peak = arr[i];
                            for (let i = 0; i < arr2.length; i++)
                                if (arr2[i] > peak) peak = arr2[i];
                            maxV = peak * 1.15;
                        }

                        // Сетка
                        if (graph.showGrid) {
                            ctx.strokeStyle = Qt.rgba(graph.gridColor.r, graph.gridColor.g, graph.gridColor.b, 0.28);
                            ctx.lineWidth = 1;
                            for (let r = 1; r <= 3; r++) {
                                const gy = Math.round((h * r) / 4) + 0.5;
                                ctx.beginPath();
                                ctx.moveTo(0, gy);
                                ctx.lineTo(w, gy);
                                ctx.stroke();
                            }
                            for (let c = 1; c <= 5; c++) {
                                const gx = Math.round((w * c) / 6) + 0.5;
                                ctx.beginPath();
                                ctx.moveTo(gx, 0);
                                ctx.lineTo(gx, h);
                                ctx.stroke();
                            }
                        }

                        function drawSeries(series, col, fill) {
                            if (!series || series.length < 2)
                                return;
                            const n = series.length;
                            const stepX = w / (n - 1);

                            ctx.beginPath();
                            for (let i = 0; i < n; i++) {
                                const v = Math.max(0, Math.min(maxV, Number(series[i]) || 0));
                                const x = i * stepX;
                                const y = h - 2 - (v / maxV) * (h - 4);
                                if (i === 0)
                                    ctx.moveTo(x, y);
                                else
                                    ctx.lineTo(x, y);
                            }

                            ctx.strokeStyle = col;
                            ctx.lineWidth = 2.2;
                            ctx.lineJoin = "round";
                            ctx.stroke();

                            if (fill > 0) {
                                ctx.lineTo(w, h);
                                ctx.lineTo(0, h);
                                ctx.closePath();
                                const grad = ctx.createLinearGradient(0, 0, 0, h);
                                grad.addColorStop(0, Qt.rgba(col.r, col.g, col.b, fill));
                                grad.addColorStop(1, Qt.rgba(col.r, col.g, col.b, 0.02));
                                ctx.fillStyle = grad;
                                ctx.fill();
                            }
                        }

                        if (arr2 && arr2.length >= 2)
                            drawSeries(arr2, graph.secondaryColor, graph.fillAlpha * 0.65);
                        drawSeries(arr, graph.lineColor, graph.fillAlpha);
                    }
                }
            }

            property string activeTab: "processes" // processes | performance | autostart | services
            property string procFilter: "all" // all | apps | background
            property string procQuery: ""
            property string sortField: "cpu" // name | cpu | memBytes | diskBps | gpuPercent | gpuMemBytes | pid
            property bool sortDesc: true
            property int selectedPid: 0

            // Для вкладки «Производительность»
            property string perfSection: "cpu" // cpu | memory | gpu | disk:<name> | net:<name>
            property bool cpuPerCoreView: false

            // Для вкладки «Автозагрузка»
            property bool addAutostartOpen: false

            // Для вкладки «Службы»
            property string svcFilter: "running"
            property string svcQuery: ""

            Component.onCompleted: {
                TaskManager.refreshOnce();
                TaskManager.refreshAutostart();
                TaskManager.refreshServices();
            }

            Shortcut {
                sequence: "Escape"
                onActivated: Ui.taskManagerOpen = false
            }
            Shortcut {
                sequence: "Delete"
                onActivated: {
                    if (win.activeTab === "processes" && win.selectedPid > 0)
                        TaskManager.endTask(win.selectedPid, false);
                }
            }

            function procVal(p, field) {
                if (!p)
                    return 0;
                if (field === "cpu")
                    return Number(p.cpu ?? 0);
                if (field === "memBytes")
                    return Number(p.memBytes ?? p.mem ?? 0);
                if (field === "diskBps")
                    return Number(p.diskBps ?? p.diskTotal ?? 0);
                if (field === "gpuPercent")
                    return Number(p.gpuPercent ?? p.gpu ?? 0);
                if (field === "gpuMemBytes")
                    return Number(p.gpuMemBytes ?? p.vram ?? 0);
                if (field === "pid")
                    return Number(p.pid ?? 0);
                return Number(p[field] ?? 0);
            }

            readonly property var sortedProcesses: {
                const q = win.procQuery.trim().toLowerCase();
                const list = (TaskManager.processes || []).filter(p => {
                    if (win.procFilter === "apps" && !p.isApp)
                        return false;
                    if (win.procFilter === "background" && p.isApp)
                        return false;
                    if (!q)
                        return true;
                    return (p.name || "").toLowerCase().includes(q)
                        || (p.cmdline || p.cmd || "").toLowerCase().includes(q)
                        || String(p.pid).includes(q);
                }).slice();

                const f = win.sortField;
                const dir = win.sortDesc ? -1 : 1;
                list.sort((a, b) => {
                    if (f === "name") {
                        const cmp = String(a.name || "").localeCompare(String(b.name || ""));
                        if (cmp !== 0)
                            return dir * cmp;
                        return (Number(b.pid) || 0) - (Number(a.pid) || 0);
                    }
                    const va = win.procVal(a, f);
                    const vb = win.procVal(b, f);
                    if (va !== vb)
                        return dir * (va - vb);
                    // При равенстве — стабильная вторичная сортировка по памяти, затем по имени
                    const ma = win.procVal(a, "memBytes");
                    const mb = win.procVal(b, "memBytes");
                    if (ma !== mb)
                        return dir * (ma - mb);
                    return String(a.name || "").localeCompare(String(b.name || ""));
                });
                return list;
            }

            readonly property var selectedProcess: {
                if (!win.selectedPid)
                    return null;
                return (TaskManager.processes || []).find(p => p.pid === win.selectedPid) || null;
            }

            function toggleSort(field) {
                if (win.sortField === field) {
                    win.sortDesc = !win.sortDesc;
                } else {
                    win.sortField = field;
                    win.sortDesc = field !== "name";
                }
            }

            function tabSubtitle(tabKey) {
                if (tabKey === "processes")
                    return (TaskManager.processes || []).length + " активных";
                if (tabKey === "performance")
                    return "ЦП " + (TaskManager.cpu.percent || 0).toFixed(0) + "% · ОЗУ " + (TaskManager.memory.percent || 0).toFixed(0) + "%";
                if (tabKey === "autostart")
                    return (TaskManager.autostart || []).filter(a => a.enabled).length + " включено";
                if (tabKey === "services")
                    return (TaskManager.services || []).filter(s => s.sub === "running").length + " работают";
                return "";
            }

            function columnSummary(field) {
                if (field === "cpu")
                    return (TaskManager.cpu.percent || 0).toFixed(0) + "%";
                if (field === "memBytes")
                    return (TaskManager.memory.percent || 0).toFixed(0) + "%";
                if (field === "gpuPercent")
                    return (TaskManager.gpu.utilTotal || 0).toFixed(0) + "%";
                return "";
            }

            function gpuEngineVal(engineKey) {
                if (engineKey === "3d")
                    return TaskManager.gpu.util3d || 0;
                if (engineKey === "copy")
                    return TaskManager.gpu.utilCopy || 0;
                if (engineKey === "decode")
                    return TaskManager.gpu.utilDecode || 0;
                if (engineKey === "encode")
                    return TaskManager.gpu.utilEncode || 0;
                return 0;
            }

            function gpuEngineHist(engineKey) {
                if (engineKey === "3d")
                    return TaskManager.gpu3dHistory || [];
                if (engineKey === "copy")
                    return TaskManager.gpuCopyHistory || [];
                if (engineKey === "decode")
                    return TaskManager.gpuDecodeHistory || [];
                if (engineKey === "encode")
                    return TaskManager.gpuEncodeHistory || [];
                return [];
            }

            WindowBar {
                id: winBar
                window: win
                icon: "monitoring"
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 12
                anchors.topMargin: winBar.height + 12
                spacing: 12

                // ===========================================================
                // ЛЕВАЯ НАВИГАЦИОННАЯ ПАНЕЛЬ (MD3E)
                // ===========================================================
                ColumnLayout {
                    Layout.preferredWidth: 240
                    Layout.maximumWidth: 240
                    Layout.fillHeight: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 8
                        Layout.topMargin: 10
                        Layout.bottomMargin: 6
                        spacing: 10

                        Rectangle {
                            width: 38
                            height: 38
                            radius: 19
                            color: Theme.primaryContainer
                            MIcon {
                                anchors.centerIn: parent
                                icon: "monitoring"
                                size: 22
                                fill: 1
                                color: Theme.fgPrimaryContainer
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 0
                            spacing: 0
                            MText {
                                Layout.fillWidth: true
                                text: "Диспетчер задач"
                                size: Theme.type.titleM
                                weight: Theme.strongWeight
                                elide: Text.ElideRight
                            }
                            MText {
                                Layout.fillWidth: true
                                text: "Мониторинг и ресурсы"
                                size: Theme.type.labelS
                                color: Theme.fgSurfaceVariant
                                elide: Text.ElideRight
                            }
                        }
                    }

                    Repeater {
                        model: [
                            { key: "processes", icon: "apps", title: "Процессы", accent: 0 },
                            { key: "performance", icon: "speed", title: "Производительность", accent: 1 },
                            { key: "autostart", icon: "rocket_launch", title: "Автозагрузка", accent: 2 },
                            { key: "services", icon: "dns", title: "Службы", accent: 4 }
                        ]

                        Rectangle {
                            id: navItem
                            required property var modelData
                            readonly property bool sel: win.activeTab === modelData.key
                            readonly property var accent: Theme.accents[modelData.accent % Theme.accents.length]

                            Layout.fillWidth: true
                            implicitHeight: 62
                            radius: 31
                            color: sel ? Theme.secondaryContainer : "transparent"

                            Behavior on color {
                                ColorAnimation { duration: Theme.anim.fast }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 14
                                spacing: 12

                                Rectangle {
                                    Layout.preferredWidth: 40
                                    Layout.preferredHeight: 40
                                    radius: 20
                                    color: navItem.accent.bg
                                    MIcon {
                                        anchors.centerIn: parent
                                        icon: navItem.modelData.icon
                                        size: 20
                                        fill: 1
                                        color: navItem.accent.fg
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 0
                                    spacing: 1
                                    MText {
                                        Layout.fillWidth: true
                                        text: navItem.modelData.title
                                        size: Theme.type.titleS
                                        weight: navItem.sel ? Theme.strongWeight : Font.Medium
                                        color: navItem.sel ? Theme.fgSecondaryContainer : Theme.fgSurface
                                        elide: Text.ElideRight
                                    }
                                    MText {
                                        Layout.fillWidth: true
                                        text: win.tabSubtitle(navItem.modelData.key)
                                        size: Theme.type.labelS
                                        color: navItem.sel ? Theme.fgSecondaryContainer : Theme.fgSurfaceVariant
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            StateLayer {
                                onClicked: {
                                    win.activeTab = navItem.modelData.key;
                                    if (navItem.modelData.key === "autostart")
                                        TaskManager.refreshAutostart();
                                    else if (navItem.modelData.key === "services")
                                        TaskManager.refreshServices();
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    // Краткая сводка ресурсов внизу боковой панели
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: quickStatsCol.implicitHeight + 24
                        radius: Theme.radius.l
                        color: Theme.surfaceContainerHigh

                        ColumnLayout {
                            id: quickStatsCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                MText { text: "ЦП"; size: Theme.type.labelM; color: Theme.fgSurfaceVariant }
                                Item { Layout.fillWidth: true }
                                MText { text: (TaskManager.cpu.percent || 0).toFixed(1) + "% · " + (TaskManager.cpu.curGhz || 0).toFixed(2) + " ГГц"; size: Theme.type.labelM; weight: Theme.strongWeight }
                            }
                            LinearProgress {
                                Layout.fillWidth: true
                                value: (TaskManager.cpu.percent || 0) / 100.0
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                MText { text: "Память"; size: Theme.type.labelM; color: Theme.fgSurfaceVariant }
                                Item { Layout.fillWidth: true }
                                MText { text: TaskManager.formatBytes(TaskManager.memory.used) + " / " + TaskManager.formatBytes(TaskManager.memory.total); size: Theme.type.labelM; weight: Theme.strongWeight }
                            }
                            LinearProgress {
                                Layout.fillWidth: true
                                value: (TaskManager.memory.percent || 0) / 100.0
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                visible: TaskManager.gpu.available
                                MText { text: "ГПУ (3D / Декодер)"; size: Theme.type.labelM; color: Theme.fgSurfaceVariant }
                                Item { Layout.fillWidth: true }
                                MText { text: (TaskManager.gpu.util3d || 0).toFixed(0) + "% / " + (TaskManager.gpu.utilDecode || 0).toFixed(0) + "%"; size: Theme.type.labelM; weight: Theme.strongWeight }
                            }
                            LinearProgress {
                                Layout.fillWidth: true
                                visible: TaskManager.gpu.available
                                value: (TaskManager.gpu.utilTotal || 0) / 100.0
                            }
                        }
                    }
                }

                // ===========================================================
                // ОСНОВНАЯ ОБЛАСТЬ СОДЕРЖИМОГО
                // ===========================================================
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radius.xl
                    color: Theme.dark ? Theme.surface : Theme.surfaceContainerLow
                    clip: true

                    // -------------------------------------------------------
                    // ВКЛАДКА 1: ПРОЦЕССЫ
                    // -------------------------------------------------------
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 12
                        visible: win.activeTab === "processes"

                        // Верхняя панель поиска и фильтрации
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.rightMargin: winBar.shown ? winBar.pillWidth + 8 : 0
                            spacing: 12

                            TextField {
                                id: procSearchField
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                icon: "search"
                                placeholder: "Поиск по имени процесса, команде или PID…"
                                fieldColor: Theme.surfaceContainerHigh
                                onTextChanged: win.procQuery = text
                            }

                            SegmentedButtons {
                                current: win.procFilter
                                options: [
                                    { value: "all", label: "Все" },
                                    { value: "apps", label: "Приложения" },
                                    { value: "background", label: "Фоновые" }
                                ]
                                onSelected: v => win.procFilter = v
                            }
                        }

                        // Шапка таблицы со сводными процентами и сортировкой по возрастанию/убыванию
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 46
                            radius: Theme.radius.m
                            color: Theme.surfaceContainerHigh

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 6

                                // Имя
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 0
                                    Layout.minimumWidth: 160
                                    Layout.fillHeight: true
                                    Layout.topMargin: 4
                                    Layout.bottomMargin: 4
                                    radius: Theme.radius.s
                                    color: win.sortField === "name" ? Theme.alpha(Theme.primary, 0.14) : "transparent"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        spacing: 4
                                        MText {
                                            text: "Имя процесса (" + win.sortedProcesses.length + ")"
                                            size: Theme.type.labelL
                                            weight: win.sortField === "name" ? Theme.strongWeight : Font.Medium
                                            color: win.sortField === "name" ? Theme.primary : Theme.fgSurfaceVariant
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                        MIcon {
                                            visible: win.sortField === "name"
                                            icon: win.sortDesc ? "arrow_downward" : "arrow_upward"
                                            size: 16
                                            color: Theme.primary
                                        }
                                    }
                                    StateLayer { onClicked: win.toggleSort("name") }
                                }

                                // Повторяющиеся числовые колонки
                                Repeater {
                                    model: [
                                        { field: "cpu", title: "ЦП", width: 84 },
                                        { field: "memBytes", title: "Память", width: 102 },
                                        { field: "diskBps", title: "Диск", width: 92 },
                                        { field: "gpuPercent", title: "ГПУ", width: 82 },
                                        { field: "gpuMemBytes", title: "VRAM", width: 88 },
                                        { field: "pid", title: "PID", width: 72 }
                                    ]

                                    Rectangle {
                                        id: colHdr
                                        required property var modelData
                                        readonly property bool isSorted: win.sortField === modelData.field
                                        readonly property string summaryText: win.columnSummary(modelData.field)
                                        Layout.preferredWidth: modelData.width
                                        Layout.maximumWidth: modelData.width
                                        Layout.fillHeight: true
                                        Layout.topMargin: 4
                                        Layout.bottomMargin: 4
                                        radius: Theme.radius.s
                                        color: isSorted ? Theme.alpha(Theme.primary, 0.14) : "transparent"

                                        ColumnLayout {
                                            anchors.centerIn: parent
                                            spacing: 0
                                            RowLayout {
                                                Layout.alignment: Qt.AlignHCenter
                                                spacing: 2
                                                MText {
                                                    text: colHdr.modelData.title
                                                    size: Theme.type.labelM
                                                    weight: colHdr.isSorted ? Theme.strongWeight : Font.Medium
                                                    color: colHdr.isSorted ? Theme.primary : Theme.fgSurfaceVariant
                                                }
                                                MIcon {
                                                    visible: colHdr.isSorted
                                                    icon: win.sortDesc ? "arrow_downward" : "arrow_upward"
                                                    size: 14
                                                    color: Theme.primary
                                                }
                                            }
                                            MText {
                                                visible: colHdr.summaryText !== ""
                                                Layout.alignment: Qt.AlignHCenter
                                                text: colHdr.summaryText
                                                size: Theme.type.labelS
                                                weight: Theme.strongWeight
                                                color: colHdr.isSorted ? Theme.primary : Theme.fgSurface
                                            }
                                        }

                                        StateLayer {
                                            onClicked: win.toggleSort(colHdr.modelData.field)
                                        }
                                    }
                                }
                            }
                        }

                        // Список процессов с тепловыми ячейками
                        ListView {
                            id: procList
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 3
                            boundsBehavior: Flickable.StopAtBounds
                            model: win.sortedProcesses

                            delegate: Rectangle {
                                id: row
                                required property var modelData
                                readonly property bool selected: win.selectedPid === modelData.pid
                                readonly property bool isStopped: modelData.state === "T"
                                readonly property real cpuVal: Number(modelData.cpu ?? 0)
                                readonly property real memVal: Number(modelData.memBytes ?? modelData.mem ?? 0)
                                readonly property real memPctVal: Number(modelData.memPercent ?? 0)
                                readonly property real diskVal: Number(modelData.diskBps ?? modelData.diskTotal ?? 0)
                                readonly property real gpuVal: Number(modelData.gpuPercent ?? modelData.gpu ?? 0)
                                readonly property real vramVal: Number(modelData.gpuMemBytes ?? modelData.vram ?? 0)

                                width: procList.width
                                height: 46
                                radius: Theme.radius.m
                                color: selected ? Theme.secondaryContainer : Theme.surfaceContainerLow

                                function heatColor(intensity) {
                                    const t = Math.max(0, Math.min(1, Number(intensity) || 0));
                                    if (t < 0.02)
                                        return "transparent";
                                    return Theme.alpha(Theme.primary, 0.10 + t * 0.38);
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 6

                                    // Значок + имя + статус/приложение
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        Layout.minimumWidth: 160
                                        spacing: 10

                                        AppIcon {
                                            size: 28
                                            icon: row.modelData.icon || "application-x-executable"
                                            styled: false
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 0
                                            spacing: 0
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6
                                                MText {
                                                    text: row.modelData.name || ""
                                                    size: Theme.type.bodyM
                                                    weight: row.modelData.isApp ? Theme.strongWeight : Font.Normal
                                                    color: row.selected ? Theme.fgSecondaryContainer : Theme.fgSurface
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                    Layout.preferredWidth: 0
                                                }
                                                Rectangle {
                                                    visible: !!row.modelData.isApp
                                                    implicitHeight: 18
                                                    implicitWidth: appBadge.implicitWidth + 12
                                                    radius: 9
                                                    color: Theme.primaryContainer
                                                    MText {
                                                        id: appBadge
                                                        anchors.centerIn: parent
                                                        text: "Окно"
                                                        size: Theme.type.labelS
                                                        color: Theme.fgPrimaryContainer
                                                    }
                                                }
                                                Rectangle {
                                                    visible: row.isStopped
                                                    implicitHeight: 18
                                                    implicitWidth: stopBadge.implicitWidth + 12
                                                    radius: 9
                                                    color: Theme.tertiaryContainer
                                                    MText {
                                                        id: stopBadge
                                                        anchors.centerIn: parent
                                                        text: "Пауза"
                                                        size: Theme.type.labelS
                                                        color: Theme.fgTertiaryContainer
                                                    }
                                                }
                                            }
                                            MText {
                                                Layout.fillWidth: true
                                                text: row.modelData.cmdline || row.modelData.cmd || row.modelData.exe || ""
                                                size: Theme.type.labelS
                                                color: Theme.fgSurfaceVariant
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    // ЦП %
                                    Rectangle {
                                        Layout.preferredWidth: 84
                                        Layout.maximumWidth: 84
                                        Layout.fillHeight: true
                                        Layout.topMargin: 4
                                        Layout.bottomMargin: 4
                                        radius: Theme.radius.s
                                        color: row.heatColor(row.cpuVal / 50.0)
                                        MText {
                                            anchors.centerIn: parent
                                            text: row.cpuVal.toFixed(1) + " %"
                                            font.family: Theme.monoFont
                                            size: Theme.type.labelM
                                            weight: row.cpuVal >= 5 ? Theme.strongWeight : Font.Normal
                                        }
                                    }

                                    // Память
                                    Rectangle {
                                        Layout.preferredWidth: 102
                                        Layout.maximumWidth: 102
                                        Layout.fillHeight: true
                                        Layout.topMargin: 4
                                        Layout.bottomMargin: 4
                                        radius: Theme.radius.s
                                        color: row.heatColor(row.memPctVal / 20.0)
                                        MText {
                                            anchors.centerIn: parent
                                            text: TaskManager.formatBytes(row.memVal)
                                            font.family: Theme.monoFont
                                            size: Theme.type.labelM
                                            weight: row.memPctVal >= 3 ? Theme.strongWeight : Font.Normal
                                        }
                                    }

                                    // Диск
                                    Rectangle {
                                        Layout.preferredWidth: 92
                                        Layout.maximumWidth: 92
                                        Layout.fillHeight: true
                                        Layout.topMargin: 4
                                        Layout.bottomMargin: 4
                                        radius: Theme.radius.s
                                        color: row.heatColor(row.diskVal / (20 * 1024 * 1024))
                                        MText {
                                            anchors.centerIn: parent
                                            text: TaskManager.formatRate(row.diskVal)
                                            font.family: Theme.monoFont
                                            size: Theme.type.labelS
                                        }
                                    }

                                    // ГПУ %
                                    Rectangle {
                                        Layout.preferredWidth: 82
                                        Layout.maximumWidth: 82
                                        Layout.fillHeight: true
                                        Layout.topMargin: 4
                                        Layout.bottomMargin: 4
                                        radius: Theme.radius.s
                                        color: row.heatColor(row.gpuVal / 50.0)
                                        MText {
                                            anchors.centerIn: parent
                                            text: row.gpuVal.toFixed(1) + " %"
                                            font.family: Theme.monoFont
                                            size: Theme.type.labelM
                                            weight: row.gpuVal >= 2 ? Theme.strongWeight : Font.Normal
                                        }
                                    }

                                    // VRAM
                                    Rectangle {
                                        Layout.preferredWidth: 88
                                        Layout.maximumWidth: 88
                                        Layout.fillHeight: true
                                        Layout.topMargin: 4
                                        Layout.bottomMargin: 4
                                        radius: Theme.radius.s
                                        color: row.heatColor(row.vramVal / (1024 * 1024 * 1024))
                                        MText {
                                            anchors.centerIn: parent
                                            text: row.vramVal > 0 ? TaskManager.formatBytes(row.vramVal) : "0 МБ"
                                            font.family: Theme.monoFont
                                            size: Theme.type.labelS
                                        }
                                    }

                                    // PID
                                    Item {
                                        Layout.preferredWidth: 72
                                        Layout.maximumWidth: 72
                                        Layout.fillHeight: true
                                        MText {
                                            anchors.centerIn: parent
                                            text: String(row.modelData.pid)
                                            font.family: Theme.monoFont
                                            size: Theme.type.labelS
                                            color: Theme.fgSurfaceVariant
                                        }
                                    }
                                }

                                StateLayer {
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: win.selectedPid = row.modelData.pid
                                }
                            }
                        }

                        // Нижняя панель действий над выбранным процессом
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 52
                            radius: Theme.radius.l
                            color: Theme.surfaceContainerHigh

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 8

                                MText {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 0
                                    elide: Text.ElideRight
                                    text: win.selectedProcess
                                        ? (win.selectedProcess.name + " · PID " + win.selectedProcess.pid + " · nice " + (win.selectedProcess.nice ?? 0))
                                        : "Выберите процесс для управления"
                                    size: Theme.type.bodyM
                                    weight: win.selectedProcess ? Theme.strongWeight : Font.Normal
                                    color: win.selectedProcess ? Theme.fgSurface : Theme.fgSurfaceVariant
                                }

                                MiniButton {
                                    text: "Папка"
                                    icon: "folder_open"
                                    variant: "text"
                                    disabled: !win.selectedProcess || !win.selectedProcess.exe
                                    onClicked: TaskManager.openProcessLocation(win.selectedProcess)
                                }

                                MiniButton {
                                    text: "Приоритет"
                                    icon: "priority_high"
                                    variant: "tonal"
                                    disabled: !win.selectedProcess
                                    onClicked: TaskManager.setPriority(win.selectedPid, -10)
                                }

                                MiniButton {
                                    text: win.selectedProcess && win.selectedProcess.state === "T" ? "Продолжить" : "Пауза"
                                    icon: win.selectedProcess && win.selectedProcess.state === "T" ? "play_arrow" : "pause"
                                    variant: "tonal"
                                    disabled: !win.selectedProcess
                                    onClicked: TaskManager.togglePause(win.selectedPid, win.selectedProcess && win.selectedProcess.state === "T")
                                }

                                MiniButton {
                                    text: "SIGKILL"
                                    icon: "bolt"
                                    variant: "outlined"
                                    disabled: !win.selectedProcess
                                    onClicked: TaskManager.endTask(win.selectedPid, true)
                                }

                                MiniButton {
                                    text: "Снять задачу"
                                    icon: "cancel"
                                    variant: "danger"
                                    disabled: !win.selectedProcess
                                    onClicked: TaskManager.endTask(win.selectedPid, false)
                                }
                            }
                        }
                    }

                    // -------------------------------------------------------
                    // ВКЛАДКА 2: ПРОИЗВОДИТЕЛЬНОСТЬ (ОБОРУДОВАНИЕ И ГРАФИКИ)
                    // -------------------------------------------------------
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 16
                        visible: win.activeTab === "performance"

                        // Левый список устройств со спарклайнами (как в Windows Task Manager)
                        Flickable {
                            Layout.preferredWidth: 255
                            Layout.maximumWidth: 255
                            Layout.fillHeight: true
                            contentWidth: width
                            contentHeight: perfNavCol.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: perfNavCol
                                width: parent.width
                                spacing: 8

                                // 1. ЦП
                                Rectangle {
                                    readonly property bool sel: win.perfSection === "cpu"
                                    Layout.fillWidth: true
                                    implicitHeight: 74
                                    radius: Theme.radius.l
                                    color: sel ? Theme.secondaryContainer : Theme.surfaceContainerHigh
                                    border.width: sel ? 2 : 0
                                    border.color: Theme.primary

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 10

                                        SparkGraph {
                                            Layout.preferredWidth: 68
                                            Layout.fillHeight: true
                                            values: TaskManager.cpuHistory
                                            showGrid: false
                                            lineColor: Theme.primary
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 0
                                            spacing: 1
                                            MText { text: "ЦП"; size: Theme.type.titleS; weight: Theme.strongWeight }
                                            MText {
                                                text: (TaskManager.cpu.percent || 0).toFixed(0) + "% · " + (TaskManager.cpu.curGhz || 0).toFixed(2) + " ГГц"
                                                size: Theme.type.bodyS
                                                color: Theme.fgSurfaceVariant
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            MText {
                                                Layout.fillWidth: true
                                                text: TaskManager.cpu.model || ""
                                                size: Theme.type.labelS
                                                color: Theme.outline
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                    StateLayer { onClicked: win.perfSection = "cpu" }
                                }

                                // 2. Память (ОЗУ)
                                Rectangle {
                                    readonly property bool sel: win.perfSection === "memory"
                                    Layout.fillWidth: true
                                    implicitHeight: 74
                                    radius: Theme.radius.l
                                    color: sel ? Theme.secondaryContainer : Theme.surfaceContainerHigh
                                    border.width: sel ? 2 : 0
                                    border.color: Theme.primary

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 10

                                        SparkGraph {
                                            Layout.preferredWidth: 68
                                            Layout.fillHeight: true
                                            values: TaskManager.memHistory
                                            showGrid: false
                                            lineColor: Theme.tertiary
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 0
                                            spacing: 1
                                            MText { text: "Память"; size: Theme.type.titleS; weight: Theme.strongWeight }
                                            MText {
                                                text: TaskManager.formatBytes(TaskManager.memory.used) + " / " + TaskManager.formatBytes(TaskManager.memory.total)
                                                size: Theme.type.bodyS
                                                color: Theme.fgSurfaceVariant
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            MText {
                                                text: (TaskManager.memory.percent || 0).toFixed(0) + "% занято"
                                                size: Theme.type.labelS
                                                color: Theme.outline
                                            }
                                        }
                                    }
                                    StateLayer { onClicked: win.perfSection = "memory" }
                                }

                                // 3. ГПУ (Видеокарта: 3D, Копирование, Видеодекодер, Видеокодер)
                                Rectangle {
                                    readonly property bool sel: win.perfSection === "gpu"
                                    Layout.fillWidth: true
                                    implicitHeight: 82
                                    radius: Theme.radius.l
                                    color: sel ? Theme.secondaryContainer : Theme.surfaceContainerHigh
                                    border.width: sel ? 2 : 0
                                    border.color: Theme.primary

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 10

                                        SparkGraph {
                                            Layout.preferredWidth: 68
                                            Layout.fillHeight: true
                                            values: TaskManager.gpu3dHistory
                                            secondaryValues: TaskManager.gpuDecodeHistory
                                            showGrid: false
                                            lineColor: Theme.primary
                                            secondaryColor: Theme.tertiary
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 0
                                            spacing: 1
                                            RowLayout {
                                                Layout.fillWidth: true
                                                MText { text: "ГПУ 0"; size: Theme.type.titleS; weight: Theme.strongWeight }
                                                Item { Layout.fillWidth: true }
                                                MText {
                                                    visible: (TaskManager.gpu.tempC || 0) > 0
                                                    text: (TaskManager.gpu.tempC || 0).toFixed(0) + " °C"
                                                    size: Theme.type.labelS
                                                    color: Theme.primary
                                                }
                                            }
                                            MText {
                                                text: (TaskManager.gpu.utilTotal || 0).toFixed(0) + "% · Декодер " + (TaskManager.gpu.utilDecode || 0).toFixed(0) + "%"
                                                size: Theme.type.bodyS
                                                color: Theme.fgSurfaceVariant
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            MText {
                                                Layout.fillWidth: true
                                                text: TaskManager.gpu.name || "Видеокарта"
                                                size: Theme.type.labelS
                                                color: Theme.outline
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                    StateLayer { onClicked: win.perfSection = "gpu" }
                                }

                                // 4. Физические диски
                                Repeater {
                                    model: TaskManager.disks || []

                                    Rectangle {
                                        id: diskNav
                                        required property var modelData
                                        readonly property string secKey: "disk:" + modelData.name
                                        readonly property bool sel: win.perfSection === secKey
                                        readonly property var dHist: (TaskManager.diskHistory || {})[modelData.name] || { active: [] }

                                        Layout.fillWidth: true
                                        implicitHeight: 74
                                        radius: Theme.radius.l
                                        color: sel ? Theme.secondaryContainer : Theme.surfaceContainerHigh
                                        border.width: sel ? 2 : 0
                                        border.color: Theme.primary

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 10

                                            SparkGraph {
                                                Layout.preferredWidth: 68
                                                Layout.fillHeight: true
                                                values: diskNav.dHist.active || []
                                                showGrid: false
                                                lineColor: Theme.secondary
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                Layout.preferredWidth: 0
                                                spacing: 1
                                                MText {
                                                    text: "Диск (" + diskNav.modelData.name + ")"
                                                    size: Theme.type.titleS
                                                    weight: Theme.strongWeight
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                MText {
                                                    text: (diskNav.modelData.type || diskNav.modelData.kind || "SSD") + " · " + (diskNav.modelData.activePercent || 0).toFixed(0) + "%"
                                                    size: Theme.type.bodyS
                                                    color: Theme.fgSurfaceVariant
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                MText {
                                                    Layout.fillWidth: true
                                                    text: diskNav.modelData.model || ""
                                                    size: Theme.type.labelS
                                                    color: Theme.outline
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                        StateLayer { onClicked: win.perfSection = diskNav.secKey }
                                    }
                                }

                                // 5. Сетевые интерфейсы
                                Repeater {
                                    model: TaskManager.network || []

                                    Rectangle {
                                        id: netNav
                                        required property var modelData
                                        readonly property string secKey: "net:" + modelData.name
                                        readonly property bool sel: win.perfSection === secKey
                                        readonly property var nHist: (TaskManager.netHistory || {})[modelData.name] || { rx: [], tx: [] }

                                        Layout.fillWidth: true
                                        implicitHeight: 74
                                        radius: Theme.radius.l
                                        color: sel ? Theme.secondaryContainer : Theme.surfaceContainerHigh
                                        border.width: sel ? 2 : 0
                                        border.color: Theme.primary

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 10

                                            SparkGraph {
                                                Layout.preferredWidth: 68
                                                Layout.fillHeight: true
                                                values: netNav.nHist.rx || []
                                                secondaryValues: netNav.nHist.tx || []
                                                autoScale: true
                                                showGrid: false
                                                lineColor: Theme.primary
                                                secondaryColor: Theme.tertiary
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                Layout.preferredWidth: 0
                                                spacing: 1
                                                MText {
                                                    text: netNav.modelData.type + " (" + netNav.modelData.name + ")"
                                                    size: Theme.type.titleS
                                                    weight: Theme.strongWeight
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                MText {
                                                    text: "↓ " + TaskManager.formatRate(netNav.modelData.rxBps)
                                                    size: Theme.type.bodyS
                                                    color: Theme.fgSurfaceVariant
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                MText {
                                                    text: "↑ " + TaskManager.formatRate(netNav.modelData.txBps)
                                                    size: Theme.type.labelS
                                                    color: Theme.outline
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }
                                        }
                                        StateLayer { onClicked: win.perfSection = netNav.secKey }
                                    }
                                }
                            }
                        }

                        // Правая панель деталей выбранного устройства
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            // -----------------------------------------------
                            // ПАНЕЛЬ 1: ЦП
                            // -----------------------------------------------
                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 14
                                visible: win.perfSection === "cpu"

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        spacing: 2
                                        MText {
                                            Layout.fillWidth: true
                                            text: "Центральный процессор (ЦП)"
                                            size: Theme.type.headlineS
                                            weight: Theme.strongWeight
                                            elide: Text.ElideRight
                                        }
                                        MText {
                                            Layout.fillWidth: true
                                            text: TaskManager.cpu.model || ""
                                            size: Theme.type.bodyM
                                            color: Theme.fgSurfaceVariant
                                            elide: Text.ElideRight
                                        }
                                    }

                                    SegmentedButtons {
                                        current: win.cpuPerCoreView ? "cores" : "overall"
                                        options: [
                                            { value: "overall", label: "Общая загрузка" },
                                            { value: "cores", label: "По потокам" }
                                        ]
                                        onSelected: v => win.cpuPerCoreView = (v === "cores")
                                    }
                                }

                                // График ЦП (общий или сетка по ядрам)
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Theme.radius.xl
                                    color: Theme.surfaceContainerHigh
                                    clip: true

                                    // Общий график
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 16
                                        spacing: 8
                                        visible: !win.cpuPerCoreView

                                        RowLayout {
                                            Layout.fillWidth: true
                                            MText { text: "% использования за 60 секунд"; size: Theme.type.labelM; color: Theme.fgSurfaceVariant }
                                            Item { Layout.fillWidth: true }
                                            MText { text: "100%"; size: Theme.type.labelM; color: Theme.fgSurfaceVariant }
                                        }

                                        SparkGraph {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            values: TaskManager.cpuHistory
                                            lineColor: Theme.primary
                                        }
                                    }

                                    // Сетка графиков по логическим процессорам
                                    GridLayout {
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        visible: win.cpuPerCoreView
                                        columns: {
                                            const n = (TaskManager.cpu.cores || []).length;
                                            return n >= 16 ? 4 : n >= 6 ? 3 : 2;
                                        }
                                        rowSpacing: 8
                                        columnSpacing: 8

                                        Repeater {
                                            model: (TaskManager.cpu.cores || []).length

                                            Rectangle {
                                                required property int index
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                radius: Theme.radius.m
                                                color: Theme.surfaceContainerLowest
                                                clip: true

                                                SparkGraph {
                                                    anchors.fill: parent
                                                    anchors.margins: 6
                                                    values: (TaskManager.coresHistory || [])[index] || []
                                                    lineColor: Theme.primary
                                                    showGrid: false
                                                }

                                                RowLayout {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.margins: 8
                                                    MText {
                                                        text: "Поток #" + index
                                                        size: Theme.type.labelS
                                                        color: Theme.fgSurfaceVariant
                                                    }
                                                    Item { Layout.fillWidth: true }
                                                    MText {
                                                        text: ((TaskManager.cpu.cores || [])[index] || 0).toFixed(0) + "%"
                                                        size: Theme.type.labelS
                                                        weight: Theme.strongWeight
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Карточки метрик ЦП
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 4
                                    rowSpacing: 10
                                    columnSpacing: 10

                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredWidth: 0; implicitHeight: 62; radius: Theme.radius.l; color: Theme.surfaceContainerHigh
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                                            MText { text: "Использование"; size: Theme.type.labelS; color: Theme.fgSurfaceVariant }
                                            MText { text: (TaskManager.cpu.percent || 0).toFixed(1) + " %"; size: Theme.type.titleM; weight: Theme.strongWeight }
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredWidth: 0; implicitHeight: 62; radius: Theme.radius.l; color: Theme.surfaceContainerHigh
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                                            MText { text: "Текущая частота"; size: Theme.type.labelS; color: Theme.fgSurfaceVariant }
                                            MText { text: (TaskManager.cpu.curGhz || 0).toFixed(2) + " ГГц"; size: Theme.type.titleM; weight: Theme.strongWeight }
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredWidth: 0; implicitHeight: 62; radius: Theme.radius.l; color: Theme.surfaceContainerHigh
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                                            MText { text: "Ядра / Потоки"; size: Theme.type.labelS; color: Theme.fgSurfaceVariant }
                                            MText { text: (TaskManager.cpu.physicalCores || 1) + " / " + (TaskManager.cpu.logicalCores || 1); size: Theme.type.titleM; weight: Theme.strongWeight }
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredWidth: 0; implicitHeight: 62; radius: Theme.radius.l; color: Theme.surfaceContainerHigh
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                                            MText { text: "Время работы"; size: Theme.type.labelS; color: Theme.fgSurfaceVariant }
                                            MText { text: TaskManager.formatUptime(TaskManager.cpu.uptimeSec); size: Theme.type.titleM; weight: Theme.strongWeight; elide: Text.ElideRight; Layout.fillWidth: true }
                                        }
                                    }
                                }
                            }

                            // -----------------------------------------------
                            // ПАНЕЛЬ 2: ПАМЯТЬ (ОЗУ)
                            // -----------------------------------------------
                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 14
                                visible: win.perfSection === "memory"

                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        spacing: 2
                                        MText { text: "Оперативная память (ОЗУ)"; size: Theme.type.headlineS; weight: Theme.strongWeight }
                                        MText {
                                            text: TaskManager.formatBytes(TaskManager.memory.used) + " из " + TaskManager.formatBytes(TaskManager.memory.total) + " (" + (TaskManager.memory.percent || 0).toFixed(1) + "%)"
                                            size: Theme.type.bodyM
                                            color: Theme.fgSurfaceVariant
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Theme.radius.xl
                                    color: Theme.surfaceContainerHigh

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 16
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            MText { text: "Использование памяти за 60 секунд"; size: Theme.type.labelM; color: Theme.fgSurfaceVariant }
                                            Item { Layout.fillWidth: true }
                                            MText { text: TaskManager.formatBytes(TaskManager.memory.total); size: Theme.type.labelM; color: Theme.fgSurfaceVariant }
                                        }

                                        SparkGraph {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            values: TaskManager.memHistory
                                            lineColor: Theme.tertiary
                                        }
                                    }
                                }

                                // Шкала состава памяти (как в Windows Task Manager)
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 74
                                    radius: Theme.radius.l
                                    color: Theme.surfaceContainerHigh

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            MText { text: "Состав памяти"; size: Theme.type.labelM; weight: Theme.strongWeight }
                                            Item { Layout.fillWidth: true }
                                            MText {
                                                text: "Активно: " + TaskManager.formatBytes(TaskManager.memory.used)
                                                    + " · Кеш и буферы: " + TaskManager.formatBytes((TaskManager.memory.cached || 0) + (TaskManager.memory.buffers || 0))
                                                    + " · Доступно: " + TaskManager.formatBytes(TaskManager.memory.available)
                                                size: Theme.type.labelS
                                                color: Theme.fgSurfaceVariant
                                            }
                                        }

                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 18
                                            radius: 9
                                            color: Theme.surfaceContainerHighest
                                            clip: true

                                            Row {
                                                anchors.fill: parent
                                                Rectangle {
                                                    height: parent.height
                                                    width: parent.width * Math.min(1, (TaskManager.memory.used || 0) / Math.max(1, TaskManager.memory.total || 1))
                                                    color: Theme.primary
                                                }
                                                Rectangle {
                                                    height: parent.height
                                                    width: parent.width * Math.min(1, ((TaskManager.memory.cached || 0) + (TaskManager.memory.buffers || 0)) / Math.max(1, TaskManager.memory.total || 1))
                                                    color: Theme.tertiary
                                                }
                                            }
                                        }
                                    }
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 3
                                    rowSpacing: 10
                                    columnSpacing: 10

                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredWidth: 0; implicitHeight: 60; radius: Theme.radius.l; color: Theme.surfaceContainerHigh
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                                            MText { text: "В использовании"; size: Theme.type.labelS; color: Theme.fgSurfaceVariant }
                                            MText { text: TaskManager.formatBytes(TaskManager.memory.used); size: Theme.type.titleM; weight: Theme.strongWeight }
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredWidth: 0; implicitHeight: 60; radius: Theme.radius.l; color: Theme.surfaceContainerHigh
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                                            MText { text: "Доступно приложениям"; size: Theme.type.labelS; color: Theme.fgSurfaceVariant }
                                            MText { text: TaskManager.formatBytes(TaskManager.memory.available); size: Theme.type.titleM; weight: Theme.strongWeight }
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredWidth: 0; implicitHeight: 60; radius: Theme.radius.l; color: Theme.surfaceContainerHigh
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                                            MText { text: "Подкачка (Swap / ZRAM)"; size: Theme.type.labelS; color: Theme.fgSurfaceVariant }
                                            MText { text: TaskManager.formatBytes(TaskManager.memory.swapUsed) + " / " + TaskManager.formatBytes(TaskManager.memory.swapTotal); size: Theme.type.titleM; weight: Theme.strongWeight }
                                        }
                                    }
                                }
                            }

                            // -----------------------------------------------
                            // ПАНЕЛЬ 3: ГПУ (4 ДВИЖКА КАК В WINDOWS TASK MANAGER)
                            // -----------------------------------------------
                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 12
                                visible: win.perfSection === "gpu"

                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        spacing: 2
                                        MText {
                                            text: "Графический процессор (ГПУ)"
                                            size: Theme.type.headlineS
                                            weight: Theme.strongWeight
                                        }
                                        MText {
                                            text: (TaskManager.gpu.name || "Видеокарта") + (TaskManager.gpu.driver ? " · драйвер " + TaskManager.gpu.driver : "")
                                            size: Theme.type.bodyM
                                            color: Theme.fgSurfaceVariant
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }

                                    Rectangle {
                                        visible: (TaskManager.gpu.tempC || 0) > 0
                                        implicitHeight: 36
                                        implicitWidth: tempRow.implicitWidth + 24
                                        radius: 18
                                        color: Theme.primaryContainer
                                        RowLayout {
                                            id: tempRow
                                            anchors.centerIn: parent
                                            spacing: 6
                                            MIcon { icon: "thermostat"; size: 18; color: Theme.fgPrimaryContainer }
                                            MText {
                                                text: (TaskManager.gpu.tempC || 0).toFixed(0) + " °C"
                                                size: Theme.type.labelL
                                                weight: Theme.strongWeight
                                                color: Theme.fgPrimaryContainer
                                            }
                                        }
                                    }
                                }

                                // Сетка 2×2 графиков движков ГПУ:
                                //   1) 3D / Графика и шейдеры
                                //   2) Копирование (Copy / SDMA)
                                //   3) Видеодекодер (Video Decode / VCN / NVDEC)
                                //   4) Видеокодер (Video Encode / VCN / NVENC)
                                GridLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    columns: 2
                                    rowSpacing: 10
                                    columnSpacing: 10

                                    Repeater {
                                        model: [
                                            { key: "3d", title: "3D / Графика и шейдеры", subtitle: "Рендеринг, игры, композитор и Compute", accentRole: "primary" },
                                            { key: "copy", title: "Копирование (Copy / DMA)", subtitle: "Передача данных между ОЗУ и VRAM", accentRole: "secondary" },
                                            { key: "decode", title: "Видеодекодер (Video Decode)", subtitle: "Аппаратное декодирование видео (AV1 / HEVC / H.264 / VP9)", accentRole: "tertiary" },
                                            { key: "encode", title: "Видеокодер (Video Encode)", subtitle: "Аппаратное кодирование и запись экрана (NVENC / VCN / QuickSync)", accentRole: "primary" }
                                        ]

                                        Rectangle {
                                            id: engCard
                                            required property var modelData
                                            readonly property color engColor: modelData.accentRole === "tertiary" ? Theme.tertiary : modelData.accentRole === "secondary" ? Theme.secondary : Theme.primary
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 0
                                            Layout.fillHeight: true
                                            radius: Theme.radius.l
                                            color: Theme.surfaceContainerHigh

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.margins: 12
                                                spacing: 6

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        Layout.preferredWidth: 0
                                                        spacing: 0
                                                        MText { text: engCard.modelData.title; size: Theme.type.titleS; weight: Theme.strongWeight; elide: Text.ElideRight; Layout.fillWidth: true }
                                                        MText { text: engCard.modelData.subtitle; size: Theme.type.labelS; color: Theme.fgSurfaceVariant; elide: Text.ElideRight; Layout.fillWidth: true }
                                                    }
                                                    MText {
                                                        text: win.gpuEngineVal(engCard.modelData.key).toFixed(1) + " %"
                                                        font.family: Theme.monoFont
                                                        size: Theme.type.titleM
                                                        weight: Theme.strongWeight
                                                        color: engCard.engColor
                                                    }
                                                }

                                                SparkGraph {
                                                    Layout.fillWidth: true
                                                    Layout.fillHeight: true
                                                    values: win.gpuEngineHist(engCard.modelData.key)
                                                    lineColor: engCard.engColor
                                                }
                                            }
                                        }
                                    }
                                }

                                // Полоса и мини-график использования Выделенной видеопамяти (VRAM)
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 68
                                    radius: Theme.radius.l
                                    color: Theme.surfaceContainerHigh

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 14

                                        SparkGraph {
                                            Layout.preferredWidth: 120
                                            Layout.fillHeight: true
                                            values: TaskManager.gpuVramHistory
                                            showGrid: false
                                            lineColor: Theme.tertiary
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 0
                                            spacing: 6

                                            RowLayout {
                                                Layout.fillWidth: true
                                                MText { text: "Выделенная видеопамять (VRAM)"; size: Theme.type.titleS; weight: Theme.strongWeight }
                                                Item { Layout.fillWidth: true }
                                                MText {
                                                    text: TaskManager.formatBytes(TaskManager.gpu.vramUsed) + " из " + TaskManager.formatBytes(TaskManager.gpu.vramTotal)
                                                        + ((TaskManager.gpu.vramTotal || 0) > 0 ? " (" + ((TaskManager.gpu.vramUsed * 100.0) / TaskManager.gpu.vramTotal).toFixed(1) + "%)" : "")
                                                    size: Theme.type.labelL
                                                    weight: Theme.strongWeight
                                                }
                                            }

                                            LinearProgress {
                                                Layout.fillWidth: true
                                                value: (TaskManager.gpu.vramTotal || 0) > 0 ? (TaskManager.gpu.vramUsed / TaskManager.gpu.vramTotal) : 0
                                            }
                                        }
                                    }
                                }

                                // Нижняя сетка телеметрии ГПУ
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 4
                                    rowSpacing: 8
                                    columnSpacing: 8

                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredWidth: 0; implicitHeight: 58; radius: Theme.radius.l; color: Theme.surfaceContainerHigh
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                                            MText { text: "Частота ядра / памяти"; size: Theme.type.labelS; color: Theme.fgSurfaceVariant }
                                            MText { text: (TaskManager.gpu.clockMhz || 0) + " МГц" + ((TaskManager.gpu.memClockMhz || 0) > 0 ? " / " + TaskManager.gpu.memClockMhz + " МГц" : ""); size: Theme.type.titleS; weight: Theme.strongWeight; elide: Text.ElideRight; Layout.fillWidth: true }
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredWidth: 0; implicitHeight: 58; radius: Theme.radius.l; color: Theme.surfaceContainerHigh
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                                            MText { text: "Энергопотребление"; size: Theme.type.labelS; color: Theme.fgSurfaceVariant }
                                            MText { text: (TaskManager.gpu.powerW || 0) > 0 ? TaskManager.gpu.powerW.toFixed(1) + " Вт" : "Н/Д"; size: Theme.type.titleS; weight: Theme.strongWeight }
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredWidth: 0; implicitHeight: 58; radius: Theme.radius.l; color: Theme.surfaceContainerHigh
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                                            MText { text: "Общая память GPU (GTT)"; size: Theme.type.labelS; color: Theme.fgSurfaceVariant }
                                            MText { text: (TaskManager.gpu.gttTotal || 0) > 0 ? TaskManager.formatBytes(TaskManager.gpu.gttUsed) + " / " + TaskManager.formatBytes(TaskManager.gpu.gttTotal) : "Динамическая"; size: Theme.type.titleS; weight: Theme.strongWeight; elide: Text.ElideRight; Layout.fillWidth: true }
                                        }
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredWidth: 0; implicitHeight: 58; radius: Theme.radius.l; color: Theme.surfaceContainerHigh
                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 2
                                            MText { text: "Драйвер / шина PCI"; size: Theme.type.labelS; color: Theme.fgSurfaceVariant }
                                            MText { text: (TaskManager.gpu.driver || "DRM") + (TaskManager.gpu.pci ? " (" + TaskManager.gpu.pci + ")" : ""); size: Theme.type.titleS; weight: Theme.strongWeight; elide: Text.ElideRight; Layout.fillWidth: true }
                                        }
                                    }
                                }
                            }

                            // -----------------------------------------------
                            // ПАНЕЛЬ 4: ВЫБРАННЫЙ ФИЗИЧЕСКИЙ ДИСК
                            // -----------------------------------------------
                            ColumnLayout {
                                id: diskDetailPane
                                anchors.fill: parent
                                spacing: 14
                                visible: win.perfSection.startsWith("disk:")

                                readonly property string diskName: win.perfSection.startsWith("disk:") ? win.perfSection.slice(5) : ""
                                readonly property var diskObj: (TaskManager.disks || []).find(d => d.name === diskName) || ({ name: diskName, model: "Накопитель", type: "SSD", sizeBytes: 0, activePercent: 0, readBps: 0, writeBps: 0, totalReadBytes: 0, totalWriteBytes: 0 })
                                readonly property var histObj: (TaskManager.diskHistory || {})[diskName] || ({ active: [], read: [], write: [] })

                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        spacing: 2
                                        MText {
                                            text: "Диск " + diskDetailPane.diskObj.name + " (" + (diskDetailPane.diskObj.type || diskDetailPane.diskObj.kind || "SSD") + ")"
                                            size: Theme.type.headlineS
                                            weight: Theme.strongWeight
                                        }
                                        MText {
                                            text: (diskDetailPane.diskObj.model || "") + " · Ёмкость " + TaskManager.formatBytes(diskDetailPane.diskObj.sizeBytes || diskDetailPane.diskObj.size)
                                            size: Theme.type.bodyM
                                            color: Theme.fgSurfaceVariant
                                        }
                                    }
                                }

                                // График 1: Активное время (%)
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Theme.radius.xl
                                    color: Theme.surfaceContainerHigh

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 6
                                        RowLayout {
                                            Layout.fillWidth: true
                                            MText { text: "Активное время (%)"; size: Theme.type.titleS; weight: Theme.strongWeight }
                                            Item { Layout.fillWidth: true }
                                            MText { text: (diskDetailPane.diskObj.activePercent || 0).toFixed(1) + " %"; size: Theme.type.titleS; weight: Theme.strongWeight; color: Theme.primary }
                                        }
                                        SparkGraph {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            values: diskDetailPane.histObj.active || []
                                            lineColor: Theme.primary
                                        }
                                    }
                                }

                                // График 2: Скорость чтения и записи (МБ/с)
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Theme.radius.xl
                                    color: Theme.surfaceContainerHigh

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 6
                                        RowLayout {
                                            Layout.fillWidth: true
                                            MText { text: "Скорость обмена данными (Чтение / Запись)"; size: Theme.type.titleS; weight: Theme.strongWeight }
                                            Item { Layout.fillWidth: true }
                                            MText {
                                                text: "Чтение: " + TaskManager.formatRate(diskDetailPane.diskObj.readBps) + " · Запись: " + TaskManager.formatRate(diskDetailPane.diskObj.writeBps)
                                                size: Theme.type.labelM
                                                color: Theme.fgSurfaceVariant
                                            }
                                        }
                                        SparkGraph {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            values: diskDetailPane.histObj.read || []
                                            secondaryValues: diskDetailPane.histObj.write || []
                                            autoScale: true
                                            lineColor: Theme.primary
                                            secondaryColor: Theme.tertiary
                                        }
                                    }
                                }
                            }

                            // -----------------------------------------------
                            // ПАНЕЛЬ 5: ВЫБРАННЫЙ СЕТЕВОЙ ИНТЕРФЕЙС
                            // -----------------------------------------------
                            ColumnLayout {
                                id: netDetailPane
                                anchors.fill: parent
                                spacing: 14
                                visible: win.perfSection.startsWith("net:")

                                readonly property string netName: win.perfSection.startsWith("net:") ? win.perfSection.slice(4) : ""
                                readonly property var netObj: (TaskManager.network || []).find(n => n.name === netName) || ({ name: netName, type: "Ethernet", rxBps: 0, txBps: 0, totalRx: 0, totalTx: 0, speedMbps: 0, mac: "" })
                                readonly property var histObj: (TaskManager.netHistory || {})[netName] || ({ rx: [], tx: [] })

                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        spacing: 2
                                        MText {
                                            text: (netDetailPane.netObj.type || "Сеть") + " (" + netDetailPane.netObj.name + ")"
                                            size: Theme.type.headlineS
                                            weight: Theme.strongWeight
                                        }
                                        MText {
                                            text: "MAC: " + (netDetailPane.netObj.mac || "Н/Д") + " · Всего получено: " + TaskManager.formatBytes(netDetailPane.netObj.totalRx)
                                            size: Theme.type.bodyM
                                            color: Theme.fgSurfaceVariant
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Theme.radius.xl
                                    color: Theme.surfaceContainerHigh

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 16
                                        spacing: 8
                                        RowLayout {
                                            Layout.fillWidth: true
                                            MText { text: "Пропускная способность (Приём / Отправка)"; size: Theme.type.titleS; weight: Theme.strongWeight }
                                            Item { Layout.fillWidth: true }
                                            MText {
                                                text: "↓ Приём: " + TaskManager.formatRate(netDetailPane.netObj.rxBps) + " · ↑ Отправка: " + TaskManager.formatRate(netDetailPane.netObj.txBps)
                                                size: Theme.type.labelM
                                                color: Theme.fgSurfaceVariant
                                            }
                                        }

                                        SparkGraph {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            values: netDetailPane.histObj.rx || []
                                            secondaryValues: netDetailPane.histObj.tx || []
                                            autoScale: true
                                            lineColor: Theme.primary
                                            secondaryColor: Theme.tertiary
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // -------------------------------------------------------
                    // ВКЛАДКА 3: АВТОЗАГРУЗКА ПРИЛОЖЕНИЙ
                    // -------------------------------------------------------
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 14
                        visible: win.activeTab === "autostart"

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                spacing: 2
                                MText {
                                    Layout.fillWidth: true
                                    text: "Автозагрузка приложений"
                                    size: Theme.type.headlineS
                                    weight: Theme.strongWeight
                                    elide: Text.ElideRight
                                }
                                MText {
                                    Layout.fillWidth: true
                                    text: "Программы, автоматически запускающиеся при входе в сессию (~/.config/autostart и /etc/xdg/autostart)"
                                    size: Theme.type.bodyM
                                    color: Theme.fgSurfaceVariant
                                    elide: Text.ElideRight
                                }
                            }

                            Button {
                                text: win.addAutostartOpen ? "Скрыть форму" : "Добавить приложение"
                                icon: win.addAutostartOpen ? "close" : "add"
                                variant: "filled"
                                onClicked: win.addAutostartOpen = !win.addAutostartOpen
                            }
                        }

                        // Выдвижная карточка добавления новой программы в автозагрузку
                        Rectangle {
                            visible: win.addAutostartOpen
                            Layout.fillWidth: true
                            implicitHeight: addFormCol.implicitHeight + 28
                            radius: Theme.radius.l
                            color: Theme.surfaceContainerHigh

                            ColumnLayout {
                                id: addFormCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 14
                                spacing: 10

                                MText {
                                    text: "Добавить команду или приложение в автозагрузку"
                                    size: Theme.type.titleS
                                    weight: Theme.strongWeight
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 10

                                    TextField {
                                        id: autoNameInput
                                        Layout.preferredWidth: 210
                                        icon: "badge"
                                        placeholder: "Название (напр. Telegram)"
                                        fieldColor: Theme.surfaceContainerHighest
                                    }

                                    TextField {
                                        id: autoExecInput
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        icon: "terminal"
                                        placeholder: "Команда запуска (напр. Telegram -autostart)"
                                        fieldColor: Theme.surfaceContainerHighest
                                    }

                                    TextField {
                                        id: autoIconInput
                                        Layout.preferredWidth: 160
                                        icon: "image"
                                        placeholder: "Значок"
                                        fieldColor: Theme.surfaceContainerHighest
                                    }

                                    MiniButton {
                                        text: "Сохранить"
                                        icon: "check"
                                        variant: "filled"
                                        disabled: autoNameInput.text.trim() === "" || autoExecInput.text.trim() === ""
                                        onClicked: {
                                            TaskManager.addAutostart(
                                                autoNameInput.text.trim(),
                                                autoExecInput.text.trim(),
                                                autoIconInput.text.trim() || "application-x-executable",
                                                ""
                                            );
                                            autoNameInput.text = "";
                                            autoExecInput.text = "";
                                            autoIconInput.text = "";
                                            win.addAutostartOpen = false;
                                        }
                                    }
                                }
                            }
                        }

                        // Список элементов автозагрузки
                        ListView {
                            id: autoList
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 8
                            boundsBehavior: Flickable.StopAtBounds
                            model: TaskManager.autostart || []

                            delegate: Rectangle {
                                id: autoItem
                                required property var modelData
                                width: autoList.width
                                implicitHeight: 68
                                radius: Theme.radius.l
                                color: Theme.surfaceContainerHigh
                                clip: true

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 12

                                    AppIcon {
                                        size: 36
                                        icon: autoItem.modelData.icon || "application-x-executable"
                                        styled: false
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        spacing: 2
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            MText {
                                                text: autoItem.modelData.name || ""
                                                size: Theme.type.titleM
                                                weight: Theme.strongWeight
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                                Layout.preferredWidth: 0
                                            }
                                            Rectangle {
                                                implicitHeight: 20
                                                implicitWidth: scopeTxt.implicitWidth + 14
                                                radius: 10
                                                color: autoItem.modelData.scope === "system" ? Theme.surfaceContainerHighest : Theme.tertiaryContainer
                                                MText {
                                                    id: scopeTxt
                                                    anchors.centerIn: parent
                                                    text: autoItem.modelData.scope === "system" ? "Система" : "Пользователь"
                                                    size: Theme.type.labelS
                                                    color: autoItem.modelData.scope === "system" ? Theme.fgSurfaceVariant : Theme.fgTertiaryContainer
                                                }
                                            }
                                        }
                                        MText {
                                            Layout.fillWidth: true
                                            text: autoItem.modelData.exec || autoItem.modelData.comment || ""
                                            font.family: Theme.monoFont
                                            size: Theme.type.labelS
                                            color: Theme.fgSurfaceVariant
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Влияние на запуск (как в Windows Task Manager)
                                    Rectangle {
                                        implicitHeight: 26
                                        implicitWidth: impTxt.implicitWidth + 18
                                        radius: 13
                                        color: autoItem.modelData.impact === "Высокое"
                                            ? Theme.errorContainer
                                            : autoItem.modelData.impact === "Среднее"
                                                ? Theme.secondaryContainer
                                                : Theme.surfaceContainerHighest

                                        MText {
                                            id: impTxt
                                            anchors.centerIn: parent
                                            text: "Влияние: " + (autoItem.modelData.impact || "Низкое")
                                            size: Theme.type.labelS
                                            weight: Theme.strongWeight
                                            color: autoItem.modelData.impact === "Высокое"
                                                ? Theme.fgErrorContainer
                                                : autoItem.modelData.impact === "Среднее"
                                                    ? Theme.fgSecondaryContainer
                                                    : Theme.fgSurfaceVariant
                                        }
                                    }

                                    MText {
                                        Layout.preferredWidth: 76
                                        horizontalAlignment: Text.AlignRight
                                        text: autoItem.modelData.enabled ? "Включено" : "Отключено"
                                        size: Theme.type.labelM
                                        weight: autoItem.modelData.enabled ? Theme.strongWeight : Font.Normal
                                        color: autoItem.modelData.enabled ? Theme.primary : Theme.fgSurfaceVariant
                                    }

                                    MSwitch {
                                        checked: !!autoItem.modelData.enabled
                                        onToggled: val => TaskManager.toggleAutostart(autoItem.modelData.file, val)
                                    }

                                    IconButton {
                                        visible: autoItem.modelData.scope === "user" || !!autoItem.modelData.isUser
                                        icon: "delete"
                                        tooltip: "Удалить из автозагрузки"
                                        onClicked: TaskManager.removeAutostart(autoItem.modelData.file)
                                    }
                                }
                            }
                        }
                    }

                    // -------------------------------------------------------
                    // ВКЛАДКА 4: СЛУЖБЫ SYSTEMD
                    // -------------------------------------------------------
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 14
                        visible: win.activeTab === "services"

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            TextField {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                Layout.minimumWidth: 160
                                icon: "search"
                                placeholder: "Поиск службы по имени или назначению…"
                                fieldColor: Theme.surfaceContainerHigh
                                onTextChanged: win.svcQuery = text
                            }

                            SegmentedButtons {
                                current: win.svcFilter
                                options: [
                                    { value: "running", label: "Работают" },
                                    { value: "user", label: "Сессия" },
                                    { value: "system", label: "Система" },
                                    { value: "all", label: "Все" }
                                ]
                                onSelected: v => win.svcFilter = v
                            }

                            MiniButton {
                                text: "В Настройках"
                                icon: "open_in_new"
                                variant: "tonal"
                                onClicked: Ui.openSettings("services")
                            }
                        }

                        ListView {
                            id: tmSvcList
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 8
                            boundsBehavior: Flickable.StopAtBounds
                            model: {
                                const q = win.svcQuery.trim().toLowerCase();
                                return (TaskManager.services || []).filter(s => {
                                    if (win.svcFilter === "running" && s.sub !== "running")
                                        return false;
                                    if (win.svcFilter === "user" && s.scope !== "user")
                                        return false;
                                    if (win.svcFilter === "system" && s.scope !== "system")
                                        return false;
                                    if (!q)
                                        return true;
                                    return ((s.title || "") + " " + (s.unit || "") + " " + (s.explain || s.description || "") + " " + (s.category || "")).toLowerCase().includes(q);
                                });
                            }

                            delegate: Rectangle {
                                id: svcRow
                                required property var modelData
                                readonly property bool running: modelData.sub === "running"
                                readonly property real memVal: Number(modelData.memoryBytes ?? modelData.memory ?? 0)
                                width: tmSvcList.width
                                implicitHeight: 74
                                radius: Theme.radius.l
                                color: Theme.surfaceContainerHigh
                                clip: true

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 12

                                    Rectangle {
                                        Layout.preferredWidth: 40
                                        Layout.preferredHeight: 40
                                        radius: 20
                                        color: svcRow.running ? Theme.secondaryContainer : Theme.surfaceContainerHighest
                                        MIcon {
                                            anchors.centerIn: parent
                                            icon: svcRow.modelData.icon || "dns"
                                            size: 20
                                            fill: svcRow.running ? 1 : 0
                                            color: svcRow.running ? Theme.fgSecondaryContainer : Theme.fgSurfaceVariant
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 0
                                        spacing: 2
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            MText {
                                                text: svcRow.modelData.title || svcRow.modelData.name
                                                size: Theme.type.titleS
                                                weight: Theme.strongWeight
                                                elide: Text.ElideRight
                                            }
                                            MText {
                                                Layout.fillWidth: true
                                                Layout.preferredWidth: 0
                                                text: svcRow.modelData.unit
                                                font.family: Theme.monoFont
                                                size: Theme.type.labelS
                                                color: Theme.outline
                                                elide: Text.ElideRight
                                            }
                                        }
                                        MText {
                                            Layout.fillWidth: true
                                            text: svcRow.modelData.explain || svcRow.modelData.description || ""
                                            size: Theme.type.bodyS
                                            color: Theme.fgSurfaceVariant
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MText {
                                        visible: svcRow.memVal > 0
                                        text: TaskManager.formatBytes(svcRow.memVal)
                                        font.family: Theme.monoFont
                                        size: Theme.type.labelM
                                        color: Theme.primary
                                    }

                                    MiniButton {
                                        text: "Перезапуск"
                                        icon: "restart_alt"
                                        variant: "tonal"
                                        onClicked: TaskManager.controlService(svcRow.modelData.unit, svcRow.modelData.scope, "restart")
                                    }

                                    MiniButton {
                                        text: svcRow.running ? "Стоп" : "Старт"
                                        icon: svcRow.running ? "stop" : "play_arrow"
                                        variant: svcRow.running ? "outlined" : "filled"
                                        onClicked: TaskManager.controlService(svcRow.modelData.unit, svcRow.modelData.scope, svcRow.running ? "stop" : "start")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
