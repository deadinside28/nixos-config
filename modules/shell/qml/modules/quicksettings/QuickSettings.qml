// Быстрые настройки и центр уведомлений — плавно вырастают из панели задач
// и рамки экрана (attachEdge), образуя единый контур, а полупрозрачные
// плитки и карточки уведомлений размывают фон под собой, как в Android 16.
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

    property bool mixerOpen: false
    property bool brightOpen: false
    readonly property bool hasNotifs: Notifs.count > 0 || !SystemConfig.cardDismissed

    // Отступ от краёв экрана, чтобы вогнутые уголки (20px) всегда попадали
    // на ровную часть панели/рамки и не наезжали на скругление угла монитора (24px)
    readonly property int edgeClearance: 48
    readonly property int maxCardHeight: Math.max(320, root.height - root.insetTop - root.insetBottom - edgeClearance * 2)

    Card {
        id: qsShell
        width: 460
        height: Math.min(qsHeader.implicitHeight + qsBodyCol.implicitHeight + 38, root.maxCardHeight)
        attachEdge: Bar.edge
        shadow: false
        color: Theme.panel

        // Примыкающий край жёстко зафиксирован у панели задач / рамки экрана,
        // а раскрытие идёт через scale от transformOrigin — без нахлёста на панель.
        x: Bar.edge === "left"
            ? root.insetLeft
            : Bar.edge === "right"
            ? root.width - root.insetRight - width
            : Math.max(root.insetLeft + root.edgeClearance, root.width - root.insetRight - root.edgeClearance - width)
        y: Bar.edge === "top"
            ? root.insetTop
            : Bar.edge === "bottom"
            ? root.height - root.insetBottom - height
            : Math.max(root.insetTop + root.edgeClearance, root.height - root.insetBottom - root.edgeClearance - height)
        opacity: Math.min(1, root.clampedProgress * 1.15)
        scale: 0.94 + 0.06 * root.clampedProgress
        transformOrigin: Bar.edge === "left" ? Item.Left : Bar.edge === "right" ? Item.Right : Bar.edge === "top" ? Item.Top : Item.Bottom

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: 16
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.bottomMargin: 6
            spacing: 14

            // Шапка (всегда видна сверху): время, дата, заряд и кнопки
            RowLayout {
                id: qsHeader
                Layout.fillWidth: true
                Layout.leftMargin: 8
                spacing: 4

                ColumnLayout {
                    spacing: 0
                    MText {
                        text: Time.time
                        size: Theme.type.headlineM
                        weight: Font.Normal
                    }
                    MText {
                        text: Time.dateLong.charAt(0).toUpperCase() + Time.dateLong.slice(1)
                        color: Theme.fgSurfaceVariant
                    }
                }
                Item {
                    Layout.fillWidth: true
                }
                MText {
                    visible: Battery.present
                    text: Math.round(Battery.percent * 100) + "%"
                    color: Theme.fgSurfaceVariant
                    Layout.rightMargin: 8
                }
                IconButton {
                    icon: "lock"
                    variant: "tonal"
                    onClicked: {
                        Ui.close();
                        Ui.locked = true;
                    }
                }
                IconButton {
                    icon: "settings"
                    variant: "tonal"
                    onClicked: Ui.openSettings("")
                }
                IconButton {
                    icon: "power_settings_new"
                    variant: "filled"
                    onClicked: Ui.open("power")
                }
            }

            // Прокручиваемое тело: слайдеры, микшер, плитки, плеер и уведомления
            // никогда не вылезают за нижний край карточки и не обрезаются
            Flickable {
                id: qsFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: qsBodyCol.implicitHeight + 10
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: qsBodyCol
                    width: qsFlick.width
                    spacing: 14

                    // Слайдеры
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        PillSlider {
                            Layout.fillWidth: true
                            icon: Audio.icon
                            muted: Audio.muted
                            value: Audio.volume
                            onMoved: v => Audio.setVolume(v)
                            onIconClicked: Audio.toggleMute()
                        }
                        IconButton {
                            implicitWidth: 52
                            implicitHeight: 52
                            variant: "tonal"
                            checkable: true
                            toggled: root.mixerOpen
                            icon: "tune"
                            onClicked: root.mixerOpen = !root.mixerOpen
                        }
                    }

                    // Микшер: громкость каждого приложения, как в Windows
                    Rectangle {
                        Layout.fillWidth: true
                        visible: root.mixerOpen
                        implicitHeight: mixCol.implicitHeight + 24
                        radius: Theme.radius.xl * 0.8
                        color: Theme.panelCard

                        ColumnLayout {
                            id: mixCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            anchors.leftMargin: 16
                            spacing: 4

                            Repeater {
                                model: ScriptModel {
                                    values: Audio.appKeys
                                }
                                AppVolumeRow {
                                    required property string modelData
                                    Layout.fillWidth: true
                                    compact: true
                                    app: Audio.appByKey(modelData)
                                }
                            }
                            MText {
                                visible: Audio.apps.length === 0
                                Layout.topMargin: 4
                                Layout.bottomMargin: 4
                                text: "Сейчас ничего не играет"
                                color: Theme.fgSurfaceVariant
                            }
                            Button {
                                Layout.alignment: Qt.AlignRight
                                variant: "text"
                                icon: "settings"
                                text: "Настройки звука"
                                onClicked: Ui.openSettings("sound")
                            }
                        }
                    }

                    // Яркость — как звук: общий слайдер и раскрывашка по мониторам
                    RowLayout {
                        Layout.fillWidth: true
                        visible: Brightness.available && Settings.data.qsShowBrightness
                        spacing: 8
                        PillSlider {
                            Layout.fillWidth: true
                            icon: "brightness_6"
                            value: Brightness.value
                            onMoved: v => Brightness.set(v)
                        }
                        IconButton {
                            visible: Brightness.names.length > 1
                            implicitWidth: 52
                            implicitHeight: 52
                            variant: "tonal"
                            checkable: true
                            toggled: root.brightOpen
                            icon: "desktop_windows"
                            onClicked: root.brightOpen = !root.brightOpen
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        visible: root.brightOpen && Brightness.available && Settings.data.qsShowBrightness
                        implicitHeight: brightCol.implicitHeight + 24
                        radius: Theme.radius.xl * 0.8
                        color: Theme.panelCard

                        ColumnLayout {
                            id: brightCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            anchors.leftMargin: 16
                            spacing: 4

                            Repeater {
                                model: ScriptModel {
                                    values: Brightness.names
                                }
                                RowLayout {
                                    id: brow
                                    required property string modelData
                                    readonly property real level: Brightness.valueFor(modelData)
                                    Layout.fillWidth: true
                                    spacing: 12
                                    Rectangle {
                                        implicitWidth: 32
                                        implicitHeight: 32
                                        radius: 16
                                        color: brow.modelData === Ui.activeScreen ? Theme.primaryContainer : Theme.secondaryContainer
                                        MIcon {
                                            anchors.centerIn: parent
                                            icon: brow.modelData === "backlight" ? "laptop" : "monitor"
                                            size: 18
                                            color: brow.modelData === Ui.activeScreen ? Theme.fgPrimaryContainer : Theme.fgSecondaryContainer
                                        }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        RowLayout {
                                            Layout.fillWidth: true
                                            MText {
                                                Layout.fillWidth: true
                                                text: Brightness.label(brow.modelData)
                                                size: Theme.type.bodyM
                                                elide: Text.ElideRight
                                            }
                                            MText {
                                                text: Math.round(brow.level * 100) + "%"
                                                color: Theme.fgSurfaceVariant
                                                size: Theme.type.bodyS
                                            }
                                        }
                                        MSlider {
                                            Layout.fillWidth: true
                                            implicitHeight: 32
                                            value: brow.level
                                            onMoved: v => Brightness.set(v, brow.modelData)
                                        }
                                    }
                                }
                            }
                            Button {
                                Layout.alignment: Qt.AlignRight
                                variant: "text"
                                icon: "settings"
                                text: "Настройки экрана"
                                onClicked: Ui.openSettings("display")
                            }
                        }
                    }

                    // Плитки — состав и порядок из «Настройки → Быстрые настройки»
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 8
                        rowSpacing: 8

                        Repeater {
                            model: Settings.data.qsTiles.filter(id => QsTiles.byId(id))
                            Tile {
                                id: tile
                                required property string modelData
                                readonly property var t: QsTiles.byId(modelData)
                                icon: t.icon()
                                label: t.label
                                sublabel: t.sub()
                                active: t.active()
                                hasDetails: !!t.details
                                onToggled: t.toggle()
                                onDetails: t.details()
                            }
                        }
                    }

                    MediaCard {
                        Layout.fillWidth: true
                        visible: Media.hasPlayer && Settings.data.qsShowMedia
                    }

                    // --- Уведомления (единой секцией в стиле Android 16) ---------------
                    Rectangle {
                        Layout.fillWidth: true
                        visible: root.hasNotifs
                        implicitHeight: notifCol.implicitHeight + 24
                        radius: Theme.radius.xl
                        color: Theme.alpha(Theme.surfaceContainerLow, Theme.panelItemOpacity * 0.85)

                        ColumnLayout {
                            id: notifCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: 6
                                MText {
                                    Layout.fillWidth: true
                                    text: "Уведомления"
                                    size: Theme.type.titleS
                                    weight: Theme.strongWeight
                                    color: Theme.fgSurfaceVariant
                                }
                                Button {
                                    variant: "tonal"
                                    implicitHeight: 30
                                    visible: Notifs.count > 0
                                    text: "Очистить все"
                                    onClicked: Notifs.clearAll()
                                }
                            }

                            // Обновление системы — первой карточкой
                            UpdateCard {
                                Layout.fillWidth: true
                                visible: !SystemConfig.cardDismissed
                                cardColor: Theme.panelCard
                            }

                            ListView {
                                Layout.fillWidth: true
                                implicitHeight: Math.min(contentHeight, 260)
                                clip: true
                                spacing: 6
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
                        }
                    }
                }
            }
        }
    }
}
