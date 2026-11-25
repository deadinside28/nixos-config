// Раздел «Настройки → Службы»: красивый список запущенных системных и
// пользовательских служб systemd в стиле Material 3 Expressive с человеческими
// описаниями (что за служба и зачем она нужна), фильтрами, управлением и логами.
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.widgets
import qs.services
import Pixel.MD3E

SettingsPage {
    id: page
    title: "Службы"
    description: "Запущенные системные и пользовательские службы NixOS и оболочки Pixel Shell — с понятным описанием, потреблением памяти, журналом событий и быстрым перезапуском."

    property string filterMode: "running" // running | user | system | failed | all
    property string searchQuery: ""

    Component.onCompleted: TaskManager.refreshServices()

    // Компактная кнопка действий внутри карточки службы
    component ActionPill: Rectangle {
        id: ap
        property string text: ""
        property string icon: ""
        property string variant: "tonal" // filled | tonal | outlined | text
        signal clicked

        readonly property color fg: {
            switch (variant) {
            case "filled":
                return Theme.fgPrimary;
            case "tonal":
                return Theme.fgSecondaryContainer;
            default:
                return Theme.primary;
            }
        }

        implicitHeight: 34
        implicitWidth: apRow.implicitWidth + (variant === "text" ? 16 : 24)
        radius: height / 2
        color: {
            if (variant === "text" || variant === "outlined")
                return "transparent";
            return variant === "filled" ? Theme.primary : Theme.secondaryContainer;
        }
        border.width: variant === "outlined" ? 1 : 0
        border.color: Theme.outline

        RowLayout {
            id: apRow
            anchors.centerIn: parent
            spacing: 6
            MIcon {
                visible: ap.icon !== ""
                icon: ap.icon
                size: 16
                color: ap.fg
            }
            MText {
                text: ap.text
                color: ap.fg
                size: Theme.type.labelM
                weight: Theme.strongWeight
            }
        }

        StateLayer {
            color: ap.fg
            onClicked: ap.clicked()
        }
    }

    readonly property var filteredServices: {
        const q = page.searchQuery.trim().toLowerCase();
        return (TaskManager.services || []).filter(s => {
            if (page.filterMode === "running" && s.sub !== "running")
                return false;
            if (page.filterMode === "user" && s.scope !== "user")
                return false;
            if (page.filterMode === "system" && s.scope !== "system")
                return false;
            if (page.filterMode === "failed" && s.active !== "failed" && s.sub !== "failed")
                return false;
            if (!q)
                return true;
            const hay = ((s.title || "") + " " + (s.name || "") + " " + (s.unit || "") + " " + (s.explain || s.description || "") + " " + (s.category || "")).toLowerCase();
            return hay.includes(q);
        });
    }

    readonly property int runningCount: (TaskManager.services || []).filter(s => s.sub === "running").length
    readonly property int userCount: (TaskManager.services || []).filter(s => s.scope === "user" && s.sub === "running").length
    readonly property int systemCount: (TaskManager.services || []).filter(s => s.scope === "system" && s.sub === "running").length
    readonly property int failedCount: (TaskManager.services || []).filter(s => s.active === "failed" || s.sub === "failed").length

    function countForKey(k) {
        if (k === "running")
            return page.runningCount;
        if (k === "system")
            return page.systemCount;
        if (k === "user")
            return page.userCount;
        if (k === "failed")
            return page.failedCount;
        return 0;
    }

    // --- Сводка и переход в Диспетчер задач -------------------------------
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: summaryCol.implicitHeight + 36
        radius: Theme.radius.xl
        color: Theme.surfaceContainerHigh
        clip: true

        ColumnLayout {
            id: summaryCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 46
                    Layout.preferredHeight: 46
                    radius: 23
                    color: Theme.primaryContainer
                    MIcon {
                        anchors.centerIn: parent
                        icon: "dns"
                        size: 24
                        fill: 1
                        color: Theme.fgPrimaryContainer
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    spacing: 2
                    MText {
                        Layout.fillWidth: true
                        text: "Фоновые службы и демоны"
                        size: Theme.type.titleM
                        weight: Theme.strongWeight
                        elide: Text.ElideRight
                    }
                    MText {
                        Layout.fillWidth: true
                        text: "Активно: " + page.runningCount + " (" + page.systemCount + " системных · " + page.userCount + " сессии)"
                        size: Theme.type.bodyM
                        color: Theme.fgSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                IconButton {
                    icon: "refresh"
                    variant: "tonal"
                    tooltip: "Обновить список служб"
                    onClicked: TaskManager.refreshServices()
                }

                ActionPill {
                    text: "Диспетчер задач"
                    icon: "monitoring"
                    variant: "filled"
                    onClicked: Ui.taskManagerOpen = true
                }
            }

            // Плитки-счётчики (ровно по 25% ширины)
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Repeater {
                    model: [
                        { key: "running", label: "Работают", icon: "play_circle" },
                        { key: "system", label: "Системные", icon: "shield" },
                        { key: "user", label: "Сессия", icon: "person" },
                        { key: "failed", label: "Сбои", icon: "error" }
                    ]

                    Rectangle {
                        id: statCard
                        required property var modelData
                        readonly property bool activeFilter: page.filterMode === modelData.key
                        readonly property color activeBg: modelData.key === "failed" ? Theme.errorContainer : modelData.key === "user" ? Theme.tertiaryContainer : modelData.key === "system" ? Theme.secondaryContainer : Theme.primaryContainer
                        readonly property color activeFg: modelData.key === "failed" ? Theme.fgErrorContainer : modelData.key === "user" ? Theme.fgTertiaryContainer : modelData.key === "system" ? Theme.fgSecondaryContainer : Theme.fgPrimaryContainer
                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        implicitHeight: 66
                        radius: Theme.radius.l
                        color: activeFilter ? activeBg : Theme.surfaceContainerHighest
                        border.width: activeFilter ? 2 : 0
                        border.color: Theme.primary
                        clip: true

                        Behavior on color {
                            ColorAnimation { duration: Theme.anim.fast }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            MIcon {
                                icon: statCard.modelData.icon
                                size: 22
                                fill: statCard.activeFilter ? 1 : 0
                                color: statCard.activeFilter ? statCard.activeFg : Theme.fgSurfaceVariant
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                spacing: 0
                                MText {
                                    text: String(page.countForKey(statCard.modelData.key))
                                    size: Theme.type.titleL
                                    weight: Theme.strongWeight
                                    color: statCard.activeFilter ? statCard.activeFg : Theme.fgSurface
                                }
                                MText {
                                    text: statCard.modelData.label
                                    size: Theme.type.labelM
                                    color: statCard.activeFilter ? statCard.activeFg : Theme.fgSurfaceVariant
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }

                        StateLayer {
                            onClicked: page.filterMode = statCard.modelData.key
                        }
                    }
                }
            }
        }
    }

    // --- Поиск и фильтр по режиму -----------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        TextField {
            id: svcSearch
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            icon: "search"
            placeholder: "Поиск службы по названию, юниту или назначению…"
            fieldColor: Theme.surfaceContainerHigh
            onTextChanged: page.searchQuery = text
        }

        SegmentedButtons {
            current: page.filterMode
            options: [
                { value: "running", label: "Активные" },
                { value: "user", label: "Сессия" },
                { value: "system", label: "Система" },
                { value: "all", label: "Все" }
            ]
            onSelected: value => page.filterMode = value
        }
    }

    // --- Список карточек служб --------------------------------------------
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        Repeater {
            model: page.filteredServices

            Rectangle {
                id: card
                required property var modelData
                readonly property bool isRunning: modelData.sub === "running"
                readonly property bool isFailed: modelData.active === "failed" || modelData.sub === "failed"
                readonly property bool logsOpen: TaskManager.serviceLogsUnit === modelData.unit && TaskManager.serviceLogsScope === modelData.scope
                readonly property real memVal: Number(modelData.memoryBytes ?? modelData.memory ?? 0)

                Layout.fillWidth: true
                implicitHeight: cardCol.implicitHeight + 28
                radius: Theme.radius.xl
                color: isFailed ? Theme.alpha(Theme.errorContainer, 0.35) : Theme.surfaceContainerHigh
                border.width: logsOpen ? 1.5 : 0
                border.color: Theme.primary
                clip: true

                Behavior on implicitHeight {
                    NumberAnimation {
                        duration: Theme.anim.fast
                        easing.type: Easing.OutCubic
                    }
                }

                ColumnLayout {
                    id: cardCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        // Иконка категории
                        Rectangle {
                            Layout.preferredWidth: 42
                            Layout.preferredHeight: 42
                            Layout.alignment: Qt.AlignTop
                            radius: 21
                            color: card.isFailed ? Theme.errorContainer : card.isRunning ? Theme.secondaryContainer : Theme.surfaceContainerHighest

                            MIcon {
                                anchors.centerIn: parent
                                icon: card.modelData.icon || "dns"
                                size: 22
                                fill: card.isRunning ? 1 : 0
                                color: card.isFailed ? Theme.fgErrorContainer : card.isRunning ? Theme.fgSecondaryContainer : Theme.fgSurfaceVariant
                            }
                        }

                        // Название, техническое имя и человеческое описание
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 0
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                MText {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 0
                                    text: card.modelData.title || card.modelData.name
                                    size: Theme.type.titleM
                                    weight: Theme.strongWeight
                                    elide: Text.ElideRight
                                }

                                // Плашка категории
                                Rectangle {
                                    implicitHeight: 22
                                    implicitWidth: catLbl.implicitWidth + 14
                                    radius: 11
                                    color: Theme.surfaceContainerHighest
                                    MText {
                                        id: catLbl
                                        anchors.centerIn: parent
                                        text: card.modelData.category || "Система"
                                        size: Theme.type.labelS
                                        color: Theme.fgSurfaceVariant
                                    }
                                }

                                // Плашка области (Пользовательская / Системная)
                                Rectangle {
                                    implicitHeight: 22
                                    implicitWidth: scopeLbl.implicitWidth + 14
                                    radius: 11
                                    color: card.modelData.scope === "user" ? Theme.tertiaryContainer : Theme.surfaceContainerHighest
                                    MText {
                                        id: scopeLbl
                                        anchors.centerIn: parent
                                        text: card.modelData.scope === "user" ? "Пользователь" : "Система"
                                        size: Theme.type.labelS
                                        color: card.modelData.scope === "user" ? Theme.fgTertiaryContainer : Theme.fgSurfaceVariant
                                    }
                                }

                                // Статус
                                Rectangle {
                                    implicitHeight: 24
                                    implicitWidth: statusRow.implicitWidth + 16
                                    radius: 12
                                    color: card.isFailed ? Theme.errorContainer : card.isRunning ? Theme.primaryContainer : Theme.surfaceContainerHighest

                                    RowLayout {
                                        id: statusRow
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Rectangle {
                                            width: 7
                                            height: 7
                                            radius: 3.5
                                            color: card.isFailed ? Theme.error : card.isRunning ? Theme.primary : Theme.outline
                                        }

                                        MText {
                                            text: card.isFailed ? "Сбой" : card.isRunning ? "Работает" : (card.modelData.sub === "exited" ? "Активна" : "Остановлена")
                                            size: Theme.type.labelS
                                            weight: Theme.strongWeight
                                            color: card.isFailed ? Theme.fgErrorContainer : card.isRunning ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
                                        }
                                    }
                                }
                            }

                            // Человеческое объяснение того, что делает служба
                            MText {
                                Layout.fillWidth: true
                                text: card.modelData.explain || card.modelData.description || ""
                                size: Theme.type.bodyM
                                color: Theme.fgSurfaceVariant
                                wrapMode: Text.WordWrap
                            }

                            // Нижняя строка: имя .service, PID, потребление ОЗУ и кнопки управления
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 2
                                spacing: 8

                                MText {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 0
                                    text: card.modelData.unit
                                        + ((card.modelData.pid || 0) > 0 ? "  ·  PID " + card.modelData.pid : "")
                                        + (card.memVal > 0 ? "  ·  " + TaskManager.formatBytes(card.memVal) : "")
                                    font.family: Theme.monoFont
                                    size: Theme.type.labelM
                                    color: Theme.fgSurfaceVariant
                                    elide: Text.ElideRight
                                }

                                // Кнопка журнала
                                ActionPill {
                                    text: card.logsOpen ? "Скрыть лог" : "Журнал"
                                    icon: "terminal"
                                    variant: card.logsOpen ? "filled" : "text"
                                    onClicked: TaskManager.loadServiceLogs(card.modelData.unit, card.modelData.scope)
                                }

                                // Кнопка перезапуска
                                ActionPill {
                                    text: "Перезапуск"
                                    icon: "restart_alt"
                                    variant: "tonal"
                                    onClicked: TaskManager.controlService(card.modelData.unit, card.modelData.scope, "restart")
                                }

                                // Кнопка пуска / остановки
                                ActionPill {
                                    text: card.isRunning ? "Остановить" : "Запустить"
                                    icon: card.isRunning ? "stop" : "play_arrow"
                                    variant: card.isRunning ? "outlined" : "filled"
                                    onClicked: TaskManager.controlService(card.modelData.unit, card.modelData.scope, card.isRunning ? "stop" : "start")
                                }
                            }
                        }
                    }

                    // Раскрывающийся блок логов journalctl
                    Rectangle {
                        visible: card.logsOpen
                        Layout.fillWidth: true
                        implicitHeight: Math.min(260, logText.implicitHeight + 28)
                        radius: Theme.radius.l
                        color: Theme.surfaceContainerLowest
                        clip: true

                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 12
                            contentWidth: width
                            contentHeight: logText.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            MText {
                                id: logText
                                width: parent.width
                                font.family: Theme.monoFont
                                size: Theme.type.labelM
                                color: Theme.fgSurface
                                wrapMode: Text.WrapAnywhere
                                text: TaskManager.serviceLogsLoading ? "Загрузка журнала событий…" : TaskManager.serviceLogsText
                            }
                        }
                    }
                }
            }
        }

        // Заглушка, если ничего не найдено
        Rectangle {
            visible: page.filteredServices.length === 0
            Layout.fillWidth: true
            implicitHeight: 140
            radius: Theme.radius.xl
            color: Theme.surfaceContainerHigh

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 8
                MIcon {
                    Layout.alignment: Qt.AlignHCenter
                    icon: "dns"
                    size: 36
                    color: Theme.fgSurfaceVariant
                }
                MText {
                    Layout.alignment: Qt.AlignHCenter
                    text: TaskManager.servicesLoading ? "Загружаю список служб…" : "Службы по этому фильтру не найдены"
                    color: Theme.fgSurfaceVariant
                }
            }
        }
    }
}
