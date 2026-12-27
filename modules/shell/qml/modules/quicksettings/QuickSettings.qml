// Двухколоночная шторка быстрых настроек и центра уведомлений в стиле
// Android 16 / Pixel Desktop: фиксированная высота, управление ближе к панели
// задач; порядок слайдеров — мониторы (каждый отдельно) → микрофон → общий звук
// → громкость по приложениям.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets
import qs.services
import qs.modules.notifications
import Pixel.MD3E

Overlay {
    id: root
    name: "quicksettings"
    open: Ui.panel === "quicksettings"
    onDismissed: Ui.close()

    readonly property bool hasNotifs: Notifs.count > 0 || !SystemConfig.cardDismissed
    readonly property bool showMedia: Media.hasPlayer && Settings.data.qsShowMedia
    // Колонка управления всегда ближе к панели задач: при доке слева — слева,
    // при доке справа/снизу/сверху (шторка у правого края) — справа.
    readonly property bool controlsFirst: Bar.edge === "left"

    // Одноразовые действия выносятся в компактную полоску под сеткой тумблеров
    readonly property var actionIds: ["screenshot", "record", "lens", "translate", "clipboard"]
    readonly property var toggleTiles: Settings.data.qsTiles.filter(id => !actionIds.includes(id) && id !== "mic" && QsTiles.byId(id))
    readonly property var actionTiles: Settings.data.qsTiles.filter(id => actionIds.includes(id) && QsTiles.byId(id))

    function shortActionLabel(id, fallback) {
        return ({
                screenshot: "Скриншот",
                record: Ui.recording ? "Стоп" : "Запись",
                lens: "Lens",
                translate: "Перевод",
                clipboard: "Буфер"
            })[id] ?? fallback;
    }

    // Отступ от краёв экрана, чтобы вогнутые уголки (20px) не наезжали на скругление монитора
    readonly property int edgeClearance: 48
    readonly property int maxCardWidth: Math.max(640, root.width - root.insetLeft - root.insetRight - edgeClearance * 2)
    readonly property int maxCardHeight: Math.max(420, root.height - root.insetTop - root.insetBottom - edgeClearance * 2)

    Card {
        id: qsShell
        width: Math.min(820, root.maxCardWidth)
        // Фиксированная высота с одинаковыми отступами сверху и снизу при боковой панели
        height: Bar.vertical ? root.maxCardHeight : Math.min(760, root.maxCardHeight)
        attachEdge: Bar.edge
        shadow: false
        color: Theme.panel

        x: Bar.edge === "left"
            ? root.insetLeft
            : Bar.edge === "right"
            ? root.width - root.insetRight - width
            : Math.max(root.insetLeft + root.edgeClearance, root.width - root.insetRight - root.edgeClearance - width)
        y: Bar.edge === "top"
            ? root.insetTop
            : Bar.edge === "bottom"
            ? root.height - root.insetBottom - height
            : root.insetTop + root.edgeClearance
        opacity: Math.min(1, root.clampedProgress * 1.15)
        scale: 0.94 + 0.06 * root.clampedProgress
        layer.enabled: root.progress > 0.001 && root.progress < 0.999
        layer.smooth: true
        transformOrigin: Bar.edge === "left" ? Item.Left : Bar.edge === "right" ? Item.Right : Bar.edge === "top" ? Item.Top : Item.Bottom

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // Общая верхняя шапка: дата слева, служебные кнопки справа
            RowLayout {
                id: qsHeader
                Layout.fillWidth: true
                Layout.leftMargin: 4
                spacing: 8

                MText {
                    text: Time.dateLong.charAt(0).toUpperCase() + Time.dateLong.slice(1)
                    size: Theme.type.titleM
                    weight: Theme.strongWeight
                }

                // Индикатор активной записи экрана (клик останавливает запись)
                Rectangle {
                    visible: Ui.recording
                    implicitHeight: 28
                    implicitWidth: recRow.implicitWidth + 18
                    radius: height / 2
                    color: Theme.errorContainer
                    RowLayout {
                        id: recRow
                        anchors.centerIn: parent
                        spacing: 6
                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            color: Theme.error
                        }
                        MText {
                            text: "Запись"
                            size: Theme.type.labelM
                            weight: Theme.strongWeight
                            color: Theme.fgErrorContainer
                        }
                    }
                    StateLayer {
                        color: Theme.fgErrorContainer
                        onClicked: {
                            Quickshell.execDetached(["pixel-record"]);
                            Ui.close();
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                MText {
                    visible: Battery.present
                    text: Math.round(Battery.percent * 100) + "%"
                    color: Theme.fgSurfaceVariant
                    Layout.rightMargin: 4
                }

                IconButton {
                    implicitWidth: 36
                    implicitHeight: 36
                    iconSize: 19
                    icon: "lock"
                    variant: "tonal"
                    onClicked: {
                        Ui.close();
                        Ui.locked = true;
                    }
                }
                IconButton {
                    implicitWidth: 36
                    implicitHeight: 36
                    iconSize: 19
                    icon: "settings"
                    variant: "tonal"
                    onClicked: Ui.openSettings("")
                }
                IconButton {
                    implicitWidth: 36
                    implicitHeight: 36
                    iconSize: 19
                    icon: "power_settings_new"
                    variant: "filled"
                    onClicked: Ui.open("power")
                }
            }

            // Тонкий разделитель под шапкой
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.alpha(Theme.outlineVariant, 0.32)
            }

            // Две колонки: порядок зависит от края панели задач (управление ближе к панели)
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14
                layoutDirection: root.controlsFirst ? Qt.LeftToRight : Qt.RightToLeft

                // --- Колонка 1: Быстрые настройки (управление) -----------------
                Flickable {
                    id: controlsFlick
                    Layout.preferredWidth: Math.round(qsShell.width * 0.49)
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: controlsCol.implicitHeight + 4
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: controlsCol
                        width: controlsFlick.width
                        layoutDirection: Qt.LeftToRight
                        spacing: 10

                        // Сетка плиток-переключателей (2 колонки)
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 8
                            rowSpacing: 8

                            Repeater {
                                model: root.toggleTiles
                                Tile {
                                    required property string modelData
                                    readonly property var t: QsTiles.byId(modelData)
                                    icon: t ? t.icon() : ""
                                    label: t ? t.label : ""
                                    sublabel: t ? t.sub() : ""
                                    active: t ? t.active() : false
                                    hasDetails: !!(t && t.details)
                                    onToggled: if (t)
                                        t.toggle()
                                    onDetails: if (t && t.details)
                                        t.details()
                                }
                            }
                        }

                        // Полоска быстрых действий (Скриншот, Запись, Lens, Перевод, Буфер)
                        Rectangle {
                            visible: root.actionTiles.length > 0
                            Layout.fillWidth: true
                            implicitHeight: root.actionTiles.length > 3 ? 58 : 44
                            radius: Theme.radius.xl * 0.75
                            color: Theme.panelCard

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 4
                                spacing: 4

                                Repeater {
                                    model: root.actionTiles
                                    Rectangle {
                                        id: actBtn
                                        required property string modelData
                                        readonly property var t: QsTiles.byId(modelData)
                                        readonly property bool on: t ? t.active() : false
                                        readonly property bool stacked: root.actionTiles.length > 3
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: Theme.radius.l * 0.85
                                        color: on ? (modelData === "record" ? Theme.errorContainer : Theme.primaryContainer) : "transparent"

                                        readonly property color fg: on
                                            ? (modelData === "record" ? Theme.fgErrorContainer : Theme.fgPrimaryContainer)
                                            : Theme.fgSurface

                                        Loader {
                                            anchors.centerIn: parent
                                            sourceComponent: actBtn.stacked ? stackedContent : inlineContent
                                        }
                                        Component {
                                            id: inlineContent
                                            Row {
                                                spacing: 6
                                                MIcon {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    icon: actBtn.t ? actBtn.t.icon() : ""
                                                    size: 17
                                                    color: actBtn.fg
                                                }
                                                MText {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: root.shortActionLabel(actBtn.modelData, actBtn.t ? actBtn.t.label : "")
                                                    size: Theme.type.labelM
                                                    weight: Theme.strongWeight
                                                    color: actBtn.fg
                                                }
                                            }
                                        }
                                        Component {
                                            id: stackedContent
                                            Column {
                                                spacing: 2
                                                MIcon {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    icon: actBtn.t ? actBtn.t.icon() : ""
                                                    size: 18
                                                    color: actBtn.fg
                                                }
                                                MText {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: root.shortActionLabel(actBtn.modelData, actBtn.t ? actBtn.t.label : "")
                                                    size: Theme.type.labelS
                                                    weight: Theme.strongWeight
                                                    color: actBtn.fg
                                                }
                                            }
                                        }

                                        StateLayer {
                                            color: actBtn.fg
                                            onClicked: if (actBtn.t)
                                                actBtn.t.toggle()
                                        }
                                    }
                                }
                            }
                        }

                        // 1. Отдельная карточка — Экраны (каждый монитор своим MD3E-ползунком)
                        Rectangle {
                            visible: Brightness.available && Settings.data.qsShowBrightness && Brightness.names.length > 0
                            Layout.fillWidth: true
                            implicitHeight: screensCol.implicitHeight + 22
                            radius: Theme.radius.xl * 0.8
                            color: Theme.panelCard

                            ColumnLayout {
                                id: screensCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 12
                                anchors.topMargin: 11
                                anchors.bottomMargin: 11
                                spacing: 8

                                Repeater {
                                    model: ScriptModel {
                                        values: Brightness.available && Settings.data.qsShowBrightness ? Brightness.names : []
                                    }
                                    RowLayout {
                                        id: brow
                                        required property string modelData
                                        readonly property real level: Brightness.valueFor(modelData)
                                        Layout.fillWidth: true
                                        spacing: 10

                                        Item {
                                            implicitWidth: 32
                                            implicitHeight: 32
                                            MIcon {
                                                anchors.centerIn: parent
                                                icon: brow.modelData === "backlight" ? "laptop" : "monitor"
                                                size: 20
                                                color: brow.modelData === Ui.activeScreen ? Theme.primary : Theme.fgSurfaceVariant
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            RowLayout {
                                                Layout.fillWidth: true
                                                MText {
                                                    Layout.fillWidth: true
                                                    text: Brightness.label(brow.modelData)
                                                    size: Theme.type.labelM
                                                    weight: Theme.strongWeight
                                                    color: Theme.fgSurface
                                                    elide: Text.ElideRight
                                                }
                                                MText {
                                                    Layout.preferredWidth: 44
                                                    horizontalAlignment: Text.AlignRight
                                                    text: Math.round(brow.level * 100) + "%"
                                                    size: Theme.type.labelM
                                                    color: Theme.fgSurfaceVariant
                                                    elide: Text.ElideNone
                                                }
                                            }
                                            MSlider {
                                                Layout.fillWidth: true
                                                implicitHeight: 34
                                                value: brow.level
                                                onMoved: v => Brightness.set(v, brow.modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // 2. Отдельная карточка — Микрофон
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: micRow.implicitHeight + 22
                            radius: Theme.radius.xl * 0.8
                            color: Theme.panelCard

                            RowLayout {
                                id: micRow
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 12
                                anchors.topMargin: 11
                                anchors.bottomMargin: 11
                                spacing: 10

                                Rectangle {
                                    implicitWidth: 32
                                    implicitHeight: 32
                                    radius: 16
                                    color: Audio.micMuted || Audio.source === null ? Theme.alpha(Theme.fgSurface, 0.08) : Theme.primaryContainer
                                    MIcon {
                                        anchors.centerIn: parent
                                        icon: Audio.micMuted || Audio.source === null ? "mic_off" : "mic"
                                        size: 18
                                        color: Audio.micMuted || Audio.source === null ? Theme.fgSurfaceVariant : Theme.fgPrimaryContainer
                                    }
                                    StateLayer {
                                        color: Audio.micMuted || Audio.source === null ? Theme.fgSurface : Theme.fgPrimaryContainer
                                        onClicked: Audio.toggleMicMute()
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    RowLayout {
                                        Layout.fillWidth: true
                                        MText {
                                            Layout.fillWidth: true
                                            text: "Микрофон"
                                            size: Theme.type.labelM
                                            weight: Theme.strongWeight
                                            color: Audio.micMuted || Audio.source === null ? Theme.fgSurfaceVariant : Theme.fgSurface
                                        }
                                        MText {
                                            Layout.preferredWidth: 44
                                            horizontalAlignment: Text.AlignRight
                                            text: Audio.source === null ? "—" : Audio.micMuted ? "Выкл" : Math.round(Audio.micVolume * 100) + "%"
                                            size: Theme.type.labelM
                                            color: Theme.fgSurfaceVariant
                                            elide: Text.ElideNone
                                        }
                                    }
                                    MSlider {
                                        Layout.fillWidth: true
                                        implicitHeight: 34
                                        value: Audio.micVolume
                                        muted: Audio.micMuted || Audio.source === null
                                        disabled: Audio.source === null
                                        onMoved: v => Audio.setMicVolume(v)
                                    }
                                }
                            }
                        }

                        // 3. Отдельная карточка — Звук (общий + каждое приложение отдельно)
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: audioCol.implicitHeight + 22
                            radius: Theme.radius.xl * 0.8
                            color: Theme.panelCard

                            ColumnLayout {
                                id: audioCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 12
                                anchors.topMargin: 11
                                anchors.bottomMargin: 11
                                spacing: 8

                                // 3a. Общий звук
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 10

                                    Rectangle {
                                        implicitWidth: 32
                                        implicitHeight: 32
                                        radius: 16
                                        color: Audio.muted ? Theme.alpha(Theme.fgSurface, 0.08) : Theme.primaryContainer
                                        MIcon {
                                            anchors.centerIn: parent
                                            icon: Audio.icon
                                            size: 18
                                            color: Audio.muted ? Theme.fgSurfaceVariant : Theme.fgPrimaryContainer
                                        }
                                        StateLayer {
                                            color: Audio.muted ? Theme.fgSurface : Theme.fgPrimaryContainer
                                            onClicked: Audio.toggleMute()
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        RowLayout {
                                            Layout.fillWidth: true
                                            MText {
                                                Layout.fillWidth: true
                                                text: "Звук"
                                                size: Theme.type.labelM
                                                weight: Theme.strongWeight
                                                color: Audio.muted ? Theme.fgSurfaceVariant : Theme.fgSurface
                                            }
                                            MText {
                                                Layout.preferredWidth: 44
                                                horizontalAlignment: Text.AlignRight
                                                text: Audio.muted ? "Выкл" : Math.round(Audio.volume * 100) + "%"
                                                size: Theme.type.labelM
                                                color: Theme.fgSurfaceVariant
                                                elide: Text.ElideNone
                                            }
                                        }
                                        MSlider {
                                            Layout.fillWidth: true
                                            implicitHeight: 34
                                            value: Audio.volume
                                            muted: Audio.muted
                                            onMoved: v => Audio.setVolume(v)
                                        }
                                    }
                                }

                                // Разделитель перед приложениями
                                Rectangle {
                                    visible: Audio.appKeys.length > 0
                                    Layout.fillWidth: true
                                    implicitHeight: 1
                                    color: Theme.alpha(Theme.outlineVariant, 0.28)
                                }

                                // 3b. Громкость каждого приложения отдельно
                                Repeater {
                                    model: ScriptModel {
                                        values: Audio.appKeys
                                    }
                                    RowLayout {
                                        id: arow
                                        required property string modelData
                                        readonly property var app: Audio.appByKey(modelData)
                                        Layout.fillWidth: true
                                        spacing: 10

                                        Item {
                                            implicitWidth: 32
                                            implicitHeight: 32
                                            AppIcon {
                                                anchors.centerIn: parent
                                                size: 28
                                                icon: arow.app.icon
                                                opacity: arow.app.muted ? 0.4 : 1
                                            }
                                            Rectangle {
                                                visible: arow.app.nodes.length > 1
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                anchors.margins: -2
                                                width: 15
                                                height: 15
                                                radius: 8
                                                color: Theme.secondaryContainer
                                                MText {
                                                    anchors.centerIn: parent
                                                    text: String(arow.app.nodes.length)
                                                    size: 9
                                                    weight: Theme.strongWeight
                                                    color: Theme.fgSecondaryContainer
                                                }
                                            }
                                            StateLayer {
                                                onClicked: Audio.toggleAppMute(arow.app)
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            RowLayout {
                                                Layout.fillWidth: true
                                                MText {
                                                    Layout.fillWidth: true
                                                    text: arow.app.name
                                                    size: Theme.type.labelM
                                                    weight: Theme.strongWeight
                                                    color: arow.app.muted ? Theme.fgSurfaceVariant : Theme.fgSurface
                                                    elide: Text.ElideRight
                                                }
                                                MText {
                                                    Layout.preferredWidth: 44
                                                    horizontalAlignment: Text.AlignRight
                                                    text: arow.app.muted ? "Выкл" : Math.round(arow.app.volume * 100) + "%"
                                                    size: Theme.type.labelM
                                                    color: Theme.fgSurfaceVariant
                                                    elide: Text.ElideNone
                                                }
                                            }
                                            MSlider {
                                                Layout.fillWidth: true
                                                implicitHeight: 34
                                                value: arow.app.volume
                                                muted: arow.app.muted
                                                onMoved: v => Audio.setAppVolume(arow.app, v)
                                            }
                                        }

                                        Rectangle {
                                            implicitWidth: 30
                                            implicitHeight: 30
                                            radius: 15
                                            color: arow.app.muted ? Theme.alpha(Theme.fgSurface, 0.08) : Theme.primaryContainer
                                            MIcon {
                                                anchors.centerIn: parent
                                                icon: arow.app.muted ? "volume_off" : "volume_up"
                                                size: 16
                                                color: arow.app.muted ? Theme.fgSurfaceVariant : Theme.fgPrimaryContainer
                                            }
                                            StateLayer {
                                                color: arow.app.muted ? Theme.fgSurface : Theme.fgPrimaryContainer
                                                onClicked: Audio.toggleAppMute(arow.app)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Вертикальный разделитель колонок
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    color: Theme.alpha(Theme.outlineVariant, 0.32)
                }

                // --- Колонка 2: Уведомления + Медиаплеер -----------------------
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    layoutDirection: Qt.LeftToRight
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 2
                        spacing: 8

                        MText {
                            text: "Уведомления"
                            size: Theme.type.titleS
                            weight: Theme.strongWeight
                            color: Theme.fgSurface
                        }
                        Rectangle {
                            visible: Notifs.count > 0
                            implicitHeight: 20
                            implicitWidth: Math.max(20, cntTxt.implicitWidth + 10)
                            radius: 10
                            color: Theme.secondaryContainer
                            MText {
                                id: cntTxt
                                anchors.centerIn: parent
                                text: String(Notifs.count)
                                size: Theme.type.labelS
                                weight: Theme.strongWeight
                                color: Theme.fgSecondaryContainer
                            }
                        }
                        Item {
                            Layout.fillWidth: true
                        }
                        Rectangle {
                            visible: Notifs.count > 0
                            implicitHeight: 28
                            implicitWidth: clearTxt.implicitWidth + 16
                            radius: 14
                            color: "transparent"
                            MText {
                                id: clearTxt
                                anchors.centerIn: parent
                                text: "Очистить все"
                                size: Theme.type.labelM
                                weight: Theme.strongWeight
                                color: Theme.primary
                            }
                            StateLayer {
                                color: Theme.primary
                                onClicked: Notifs.clearAll()
                            }
                        }
                    }

                    // Обновление системы — первой карточкой
                    UpdateCard {
                        Layout.fillWidth: true
                        visible: !SystemConfig.cardDismissed
                        cardColor: Theme.panelCard
                    }

                    // Список уведомлений или спокойная заглушка
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        ListView {
                            anchors.fill: parent
                            visible: Notifs.count > 0
                            clip: true
                            spacing: 8
                            boundsBehavior: Flickable.StopAtBounds
                            model: ScriptModel {
                                values: Notifs.list
                            }
                            delegate: NotificationCard {
                                required property var modelData
                                width: ListView.view.width
                                notification: modelData
                                cardColor: Theme.panelCard
                                onClosed: Notifs.dismiss(modelData)
                            }
                        }

                        ColumnLayout {
                            anchors.centerIn: parent
                            visible: !root.hasNotifs
                            spacing: 8
                            MIcon {
                                Layout.alignment: Qt.AlignHCenter
                                icon: "notifications_none"
                                size: 36
                                color: Theme.alpha(Theme.fgSurfaceVariant, 0.45)
                            }
                            MText {
                                Layout.alignment: Qt.AlignHCenter
                                text: "Нет уведомлений"
                                size: Theme.type.bodyM
                                color: Theme.alpha(Theme.fgSurfaceVariant, 0.7)
                            }
                        }
                    }

                    // Карточка плеера внизу колонки уведомлений
                    MediaCard {
                        Layout.fillWidth: true
                        visible: root.showMedia
                    }
                }
            }
        }
    }

}
