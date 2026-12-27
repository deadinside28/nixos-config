// Шпаргалка по горячим клавишам (SUPER + ~ / Ё), в стиле end-4 / Caelestia и MD3E.
import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets
import qs.services
import Pixel.MD3E

Overlay {
    id: root
    name: "cheatsheet"
    dim: true
    open: Ui.panel === "cheatsheet"
    focusTarget: search.input
    onDismissed: Ui.close()

    property string query: ""

    onOpenChanged: {
        if (open) {
            query = "";
            search.text = "";
            search.forceFocus();
            Qt.callLater(() => search.forceFocus());
        }
    }

    readonly property var baseSections: [
        {
            icon: "rocket_launch",
            title: "Оболочка и приложения",
            items: [
                { keys: ["SUPER", "~"], desc: "Шпаргалка горячих клавиш" },
                { keys: ["SUPER", "Space"], desc: "Лаунчер приложений и поиск" },
                { keys: ["SUPER", "N"], desc: "Быстрые настройки и уведомления" },
                { keys: ["SUPER", "S"], desc: "Настройки системы" },
                { keys: ["SUPER", "Y"], desc: "Обои и стиль" },
                { keys: ["SUPER", "TAB"], desc: "Обзор всех окон" },
                { keys: ["SUPER", "V"], desc: "История буфера обмена" },
                { keys: ["CTRL", "SHIFT", "Esc"], desc: "Диспетчер задач" },
                { keys: ["SUPER", "M"], desc: "Мониторинг btop" },
                { keys: ["SUPER", "W"], desc: "Google Chrome" },
                { keys: ["SUPER", "T"], desc: "Терминал Kitty" },
                { keys: ["SUPER", "E"], desc: "Файлы" },
                { keys: ["SUPER", "C"], desc: "Редактор Zed" },
                { keys: ["SUPER", "SHIFT", "Q"], desc: "Меню питания" },
                { keys: ["SUPER", "ALT", "L"], desc: "Блокировка экрана" }
            ]
        },
        {
            icon: "window",
            title: "Окна и режимы",
            items: [
                { keys: ["SUPER", "Q"], desc: "Закрыть активное окно" },
                { keys: ["SUPER", "Esc"], desc: "Принудительно убить окно" },
                { keys: ["SUPER", "F"], desc: "Полный экран" },
                { keys: ["SUPER", "D"], desc: "Развернуть с панелью" },
                { keys: ["SUPER", "ALT", "Space"], desc: "Плавающий режим окна" },
                { keys: ["SUPER", "SHIFT", "Space"], desc: "Сменить режим стола (Лента/Мозаика…)" },
                { keys: ["SUPER", "J"], desc: "Переключить направление разделения" },
                { keys: ["SUPER", "←↑↓→"], desc: "Переместить фокус" },
                { keys: ["SUPER", "SHIFT", "←↑↓→"], desc: "Переместить окно" },
                { keys: ["ALT", "Tab"], desc: "Следующее окно" },
                { keys: ["SUPER", "ЛКМ"], desc: "Перетащить окно" },
                { keys: ["SUPER", "ПКМ"], desc: "Изменить размер окна" }
            ]
        },
        {
            icon: "workspaces",
            title: "Воркспейсы и мониторы",
            items: [
                { keys: ["SUPER", "1…4"], desc: "Столы 1–4 (основной монитор)" },
                { keys: ["SUPER", "G"], desc: "Игровой стол 5 (Gaming)" },
                { keys: ["SUPER", "F1…F4"], desc: "Столы 6–9 (второй монитор)" },
                { keys: ["SUPER", "SHIFT", "1…4 / G"], desc: "Перенести окно на стол 1–5" },
                { keys: ["SUPER", "SHIFT", "F1…F4"], desc: "Перенести окно на стол 6–9" },
                { keys: ["SUPER", "CTRL", "← / →"], desc: "Соседний стол на мониторе" },
                { keys: ["SUPER", "CTRL", "↓"], desc: "Пустой стол на мониторе" },
                { keys: ["SUPER", "Колесо"], desc: "Листать столы" }
            ]
        },
        {
            icon: "photo_camera",
            title: "Скриншоты, запись и Lens",
            items: [
                { keys: ["SUPER", "SHIFT", "S"], desc: "Скриншот области" },
                { keys: ["SUPER", "SHIFT", "A"], desc: "Скриншот всего экрана" },
                { keys: ["SUPER", "SHIFT", "D"], desc: "Скриншот активного окна" },
                { keys: ["SUPER", "A"], desc: "Обвести и найти (Google Lens)" },
                { keys: ["SUPER", "SHIFT", "T"], desc: "Перевести текст на экране" },
                { keys: ["ALT", "F9"], desc: "Панель записи экрана / стоп" },
                { keys: ["ALT", "F10"], desc: "Быстрый старт/стоп записи" },
                { keys: ["ALT", "Shift"], desc: "Сменить раскладку (EN / RU)" }
            ]
        }
    ]

    readonly property var sections: {
        const list = baseSections.slice();
        const custom = (Settings.data.userBinds ?? []).filter(b => b.key);
        if (custom.length > 0) {
            list.push({
                icon: "tune",
                title: "Свои горячие клавиши",
                items: custom.map(b => ({
                    keys: [...(b.mods ? b.mods.split(/\s*\+\s*/).filter(x => x) : []), b.key],
                    desc: b.action + (b.arg ? ": " + b.arg : "")
                }))
            });
        }
        const q = root.query.trim().toLowerCase();
        if (!q)
            return list;
        return list.map(sec => ({
            icon: sec.icon,
            title: sec.title,
            items: sec.items.filter(it => (it.desc + " " + it.keys.join(" ")).toLowerCase().includes(q))
        })).filter(sec => sec.items.length > 0);
    }

    Card {
        anchors.centerIn: parent
        width: Math.min(1080, root.width - 80)
        height: Math.min(760, root.height - 80)
        color: Theme.panel
        radius: Theme.radius.xl
        opacity: Math.min(1, root.clampedProgress * 1.15)
        scale: 0.94 + 0.06 * root.clampedProgress
        layer.enabled: root.progress > 0.001 && root.progress < 0.999
        layer.smooth: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 16

            // Шапка
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    implicitWidth: 42
                    implicitHeight: 42
                    radius: 14
                    color: Theme.primaryContainer
                    MIcon {
                        anchors.centerIn: parent
                        icon: "keyboard"
                        fill: 1
                        color: Theme.fgPrimaryContainer
                    }
                }
                ColumnLayout {
                    spacing: 0
                    MText {
                        text: "Горячие клавиши"
                        size: Theme.type.titleL
                        weight: Theme.strongWeight
                    }
                    MText {
                        text: "SUPER + ~ или Esc — закрыть"
                        size: Theme.type.bodyS
                        color: Theme.fgSurfaceVariant
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                TextField {
                    id: search
                    Layout.preferredWidth: 300
                    implicitHeight: 44
                    icon: "search"
                    placeholder: "Поиск клавиш и действий…"
                    fieldColor: Theme.panelTile
                    onTextChanged: root.query = text
                    onEscapePressed: Ui.close()
                }

                Button {
                    variant: "tonal"
                    icon: "tune"
                    text: "Настроить"
                    onClicked: Ui.openSettings("input")
                }

                IconButton {
                    icon: "close"
                    onClicked: Ui.close()
                }
            }

            // Сетка категорий
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: grid.implicitHeight + 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                GridLayout {
                    id: grid
                    width: parent.width
                    columns: width >= 820 ? 2 : 1
                    columnSpacing: 14
                    rowSpacing: 14

                    Repeater {
                        model: root.sections
                        Rectangle {
                            id: secCard
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignTop
                            implicitHeight: secCol.implicitHeight + 28
                            radius: Theme.radius.xl * 0.85
                            color: Theme.panelCard

                            ColumnLayout {
                                id: secCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 14
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.bottomMargin: 4
                                    spacing: 10
                                    MIcon {
                                        icon: secCard.modelData.icon
                                        size: 20
                                        fill: 1
                                        color: Theme.primary
                                    }
                                    MText {
                                        Layout.fillWidth: true
                                        text: secCard.modelData.title
                                        size: Theme.type.titleM
                                        weight: Theme.strongWeight
                                    }
                                }

                                Repeater {
                                    model: secCard.modelData.items
                                    RowLayout {
                                        id: bindRow
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 10

                                        Row {
                                            spacing: 4
                                            Repeater {
                                                model: bindRow.modelData.keys
                                                Rectangle {
                                                    id: cap
                                                    required property string modelData
                                                    readonly property bool isMod: ["SUPER", "CTRL", "ALT", "SHIFT"].includes(modelData)
                                                    implicitHeight: 26
                                                    implicitWidth: capTxt.implicitWidth + 14
                                                    radius: 8
                                                    color: isMod ? Theme.primaryContainer : Theme.surfaceContainerHighest
                                                    border.width: isMod ? 0 : 1
                                                    border.color: Theme.alpha(Theme.outlineVariant, 0.7)
                                                    MText {
                                                        id: capTxt
                                                        anchors.centerIn: parent
                                                        text: cap.modelData
                                                        font.family: Theme.monoFont
                                                        size: Theme.type.labelS
                                                        weight: Theme.strongWeight
                                                        color: cap.isMod ? Theme.fgPrimaryContainer : Theme.fgSurface
                                                    }
                                                }
                                            }
                                        }

                                        MText {
                                            Layout.fillWidth: true
                                            text: bindRow.modelData.desc
                                            size: Theme.type.bodyM
                                            color: Theme.fgSurfaceVariant
                                            elide: Text.ElideRight
                                            horizontalAlignment: Text.AlignRight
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
}
