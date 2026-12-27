// Лаунчер: выезжает прямо из панели задач (докбара) или снизу/сбоку из
// рамки экрана (Настройки → Меню приложений → Откуда выезжает меню) и
// плавно перетекает в панель/рамку за счёт вогнутых скруглений (attachEdge).
// Сверху строка поиска, ниже — частые приложения и сетка всех по алфавиту.
// Поиск по названию, ключевым словам и описанию; Enter запускает первое,
// стрелки ходят по сетке. «=2+2» — калькулятор, «>команда» — запуск в
// терминале, иначе последним пунктом — поиск в интернете.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common
import qs.widgets
import qs.services
import qs.modules.settings
import Pixel.MD3E

Overlay {
    id: root
    name: "launcher"
    open: Ui.panel === "launcher"
    focusTarget: search.input
    onDismissed: Ui.close()

    property string query: ""
    readonly property bool searching: query.trim() !== ""
    // Открытая папка меню («Настройки → Приложения → Меню приложений»)
    property string folder: ""
    property var fileResults: []
    readonly property var settingResults: searching && calc === "" && !query.trim().startsWith(">")
        ? SettingsIndex.search(query).slice(0, 4).map(p => ({
            kind: "setting",
            name: p.title,
            comment: "Настройки · " + p.subtitle,
            micon: p.icon,
            page: p.page
        }))
        : []
    readonly property var results: searching
        ? [...Apps.search(query), ...settingResults, ...fileResults]
        : Apps.launcherItems(folder)
    readonly property int columns: Math.max(3, Math.min(10, Settings.data.launcherColumns))
    property int current: 0

    Timer {
        id: fileSearchTimer
        interval: 180
        onTriggered: {
            const q = root.query.trim();
            if (q.length < 2 || root.calc !== "" || q.startsWith(">")) {
                root.fileResults = [];
                return;
            }
            fileSearchProc.running = false;
            fileSearchProc.command = [
                "sh", "-c",
                'find "$1" -maxdepth 4 -not -path "*/.*" -iname "*$2*" 2>/dev/null | head -n 6',
                "sh", Settings.home, q
            ];
            fileSearchProc.running = true;
        }
    }
    Process {
        id: fileSearchProc
        stdout: StdioCollector {
            onStreamFinished: {
                const notesDir = Settings.data.notesDir || (Settings.home + "/Documents/Заметки");
                root.fileResults = text.split("\n").filter(p => p).map(p => {
                    const name = p.split("/").pop();
                    const rel = p.startsWith(Settings.home + "/") ? "~/" + p.slice(Settings.home.length + 1) : p;
                    const isNote = p.startsWith(notesDir + "/") && name.endsWith(".md");
                    return {
                        kind: isNote ? "note" : "file",
                        name: isNote ? name.replace(/\.md$/, "") : name,
                        comment: isNote ? "Заметка · " + rel : rel,
                        micon: isNote ? "description" : "insert_drive_file",
                        path: p
                    };
                });
            }
        }
    }

    // Откуда выезжает меню приложений: со стороны докбара ("bar") или из
    // выбранного края рамки экрана ("bottom" | "top" | "left" | "right")
    readonly property string edge: {
        const e = Settings.data.launcherEdge || "bar";
        return (e === "bar" || e === "") ? Bar.edge : e;
    }

    onOpenChanged: {
        if (open) {
            query = "";
            search.text = "";
            folder = "";
            fileResults = [];
            current = 0;
            search.forceFocus();
            Qt.callLater(() => search.forceFocus());
        }
    }
    onQueryChanged: {
        current = 0;
        if (query.trim().length < 2)
            fileResults = [];
        else
            fileSearchTimer.restart();
    }
    onFolderChanged: current = 0

    // Если нажали клавишу, пока фокус ещё не перешёл в поле ввода — сразу пишем в поиск
    Keys.onPressed: event => {
        if (search.input.activeFocus)
            return;
        if (event.key === Qt.Key_Escape) {
            if (root.folder !== "")
                root.folder = "";
            else
                Ui.close();
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.runQuery();
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Backspace) {
            if (search.text.length > 0)
                search.text = search.text.slice(0, -1);
            else if (root.folder !== "")
                root.folder = "";
            search.forceFocus();
            event.accepted = true;
            return;
        }
        if (event.text && event.text.length > 0 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            search.forceFocus();
            search.text += event.text;
            event.accepted = true;
        }
    }

    // Калькулятор: только цифры, скобки и операторы — ничего не исполняем.
    readonly property string calc: {
        const q = query.trim().replace(/^=/, "").replace(/,/g, ".").replace(/×/g, "*").replace(/÷/g, "/");
        if (!/^[\d\s.+\-*/()%^]+$/.test(q) || !/\d\s*[+\-*/%^]\s*[\d(]/.test(q))
            return "";
        try {
            const v = Function(`"use strict"; return (${q.replace(/\^/g, "**")})`)();
            return Number.isFinite(v) ? String(Math.round(v * 1e10) / 1e10) : "";
        } catch (e) {
            return "";
        }
    }

    function activate(i) {
        if (i >= results.length)
            return;
        const item = results[i];
        if (item.isFolder) {
            folder = item.folder;
            return;
        }
        if (item.kind === "setting") {
            Ui.openSettings(item.page);
            return;
        }
        if (item.kind === "note") {
            Quickshell.execDetached(["pixel-app", "notes", "open", item.path || ""]);
            Ui.close();
            return;
        }
        if (item.kind === "file") {
            Files.openFile(item.path);
            Ui.close();
            return;
        }
        Apps.launch(item);
        Ui.close();
    }
    function runQuery() {
        const q = query.trim();
        if (calc !== "") {
            Quickshell.clipboardText = calc;
            Ui.close();
        } else if (q.startsWith(">")) {
            Apps.run([Nix.terminal, "--hold", "sh", "-c", q.slice(1)]);
            Ui.close();
        } else if (results.length > 0) {
            activate(current);
        } else if (q !== "") {
            webSearch();
        }
    }
    function webSearch() {
        Quickshell.execDetached(["xdg-open", Settings.data.searchEngine + encodeURIComponent(query.trim())]);
        Ui.close();
    }

    readonly property int edgeClearance: 48

    Card {
        id: card
        width: 660
        height: Math.min(720, root.height - root.insetTop - root.insetBottom - (root.edge === "left" || root.edge === "right" ? root.edgeClearance * 2 : root.edgeClearance))
        attachEdge: root.edge
        shadow: false
        // Примыкающий край жёстко зафиксирован у панели задач или рамки экрана
        // (в том числе снизу экрана), плавно перетекая в неё вогнутыми уголками
        x: root.edge === "left"
            ? root.insetLeft
            : root.edge === "right"
            ? root.width - root.insetRight - width
            : Math.max(root.insetLeft + root.edgeClearance, root.insetLeft + (root.width - root.insetLeft - root.insetRight - width) / 2)
        y: root.edge === "top"
            ? root.insetTop
            : root.edge === "bottom"
            ? root.height - root.insetBottom - height
            : Math.max(root.insetTop + root.edgeClearance, root.insetTop + (root.height - root.insetTop - root.insetBottom - height) / 2)
        opacity: Math.min(1, root.clampedProgress * 1.15)
        scale: 0.94 + 0.06 * root.clampedProgress
        // Кешируем карточку в GPU-текстуру только на время анимации открытия/закрытия
        layer.enabled: root.progress > 0.001 && root.progress < 0.999
        layer.smooth: true
        transformOrigin: root.edge === "left" ? Item.Left : root.edge === "right" ? Item.Right : root.edge === "top" ? Item.Top : Item.Bottom
        color: Theme.panel

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: 20
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            // Без нижнего поля у контейнера: сетка и список доходят до самого
            // нижнего края карточки, чтобы внизу не было толстой пустой полосы.
            anchors.bottomMargin: 0
            spacing: 16

            TextField {
                id: search
                Layout.fillWidth: true
                icon: "search"
                placeholder: "Поиск приложений, настроек, файлов, расчёты"
                fieldColor: Theme.panelTile
                onTextChanged: root.query = text
                onAccepted: root.runQuery()
                onEscapePressed: root.folder !== "" ? root.folder = "" : Ui.close()
                input.Keys.onPressed: event => {
                    // Backspace в пустом поиске — из папки наверх
                    if (event.key === Qt.Key_Backspace && search.text === "" && root.folder !== "") {
                        root.folder = "";
                        event.accepted = true;
                        return;
                    }
                    const n = root.results.length;
                    if (n === 0)
                        return;
                    let c = root.current;
                    switch (event.key) {
                    case Qt.Key_Right:
                        if (search.input.cursorPosition < search.text.length)
                            return;
                        c = Math.min(n - 1, c + 1);
                        break;
                    case Qt.Key_Left:
                        if (search.input.cursorPosition > 0)
                            return;
                        c = Math.max(0, c - 1);
                        break;
                    case Qt.Key_Down:
                        c = Math.min(n - 1, c + (root.searching ? 1 : root.columns));
                        break;
                    case Qt.Key_Up:
                        c = Math.max(0, c - (root.searching ? 1 : root.columns));
                        break;
                    case Qt.Key_Tab:
                        c = (c + 1) % n;
                        break;
                    default:
                        return;
                    }
                    root.current = c;
                    event.accepted = true;
                }
            }

            // Калькулятор / команда / интернет
            ListItem {
                visible: root.calc !== ""
                icon: "calculate"
                iconTinted: true
                iconBg: Theme.tertiaryContainer
                iconFg: Theme.fgTertiaryContainer
                title: "= " + root.calc
                subtitle: "Enter — скопировать результат"
                onClicked: root.runQuery()
            }
            ListItem {
                visible: root.query.trim().startsWith(">")
                icon: "terminal"
                iconTinted: true
                title: root.query.trim().slice(1) || "команда"
                subtitle: "Выполнить в терминале"
                onClicked: root.runQuery()
            }

            // Открытая папка: заголовок и возврат
            RowLayout {
                visible: !root.searching && root.folder !== ""
                Layout.fillWidth: true
                spacing: 8
                IconButton {
                    icon: "arrow_back"
                    onClicked: root.folder = ""
                }
                MIcon {
                    icon: "folder"
                    fill: 1
                    color: Theme.primary
                }
                MText {
                    Layout.fillWidth: true
                    text: root.folder
                    size: Theme.type.titleM
                    weight: Theme.strongWeight
                }
            }

            // Частые — только без поиска
            ColumnLayout {
                visible: !root.searching && root.folder === "" && Apps.frequent.length > 0
                Layout.fillWidth: true
                spacing: 8
                MText {
                    text: "Часто используемые"
                    color: Theme.fgSurfaceVariant
                    size: Theme.type.labelL
                    weight: Theme.strongWeight
                    Layout.leftMargin: 8
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Repeater {
                        model: Apps.frequent.slice(0, root.columns)
                        AppTile {
                            required property var modelData
                            Layout.fillWidth: true
                            app: modelData
                            onLaunch: {
                                Apps.launch(modelData);
                                Ui.close();
                            }
                        }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    height: 1
                    color: Theme.alpha(Theme.outlineVariant, 0.5)
                }
            }

            // Результаты поиска списком, все приложения — сеткой
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                GridView {
                    id: grid
                    anchors.fill: parent
                    visible: !root.searching
                    clip: true
                    topMargin: 4
                    bottomMargin: 16
                    cellWidth: width / root.columns
                    cellHeight: Settings.data.launcherIconSize + (Settings.data.launcherLabels ? 60 : 24)
                    model: root.searching ? [] : root.results
                    currentIndex: root.current
                    boundsBehavior: Flickable.StopAtBounds
                    highlightFollowsCurrentItem: false
                    onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)
                    delegate: AppTile {
                        required property var modelData
                        required property int index
                        width: grid.cellWidth
                        height: grid.cellHeight
                        app: modelData
                        highlighted: index === root.current
                        onLaunch: root.activate(index)
                    }
                }

                ListView {
                    id: list
                    anchors.fill: parent
                    visible: root.searching
                    clip: true
                    topMargin: 4
                    bottomMargin: 16
                    spacing: 2
                    model: root.searching ? root.results : []
                    currentIndex: root.current
                    boundsBehavior: Flickable.StopAtBounds
                    onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        required property int index
                        width: list.width
                        height: 60
                        radius: Theme.radius.l
                        color: index === root.current ? Theme.secondaryContainer : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 16
                            AppIcon {
                                visible: !row.modelData.micon
                                size: 36
                                icon: row.modelData.icon ?? ""
                            }
                            Rectangle {
                                visible: !!row.modelData.micon
                                implicitWidth: 36
                                implicitHeight: 36
                                radius: 18
                                color: row.modelData.kind === "setting" ? Theme.primaryContainer : Theme.tertiaryContainer
                                MIcon {
                                    anchors.centerIn: parent
                                    icon: row.modelData.micon ?? ""
                                    size: 20
                                    fill: 1
                                    color: row.modelData.kind === "setting" ? Theme.fgPrimaryContainer : Theme.fgTertiaryContainer
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                MText {
                                    Layout.fillWidth: true
                                    text: row.modelData.name
                                    size: Theme.type.bodyL
                                    color: row.index === root.current ? Theme.fgSecondaryContainer : Theme.fgSurface
                                }
                                MText {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    text: row.modelData.comment || row.modelData.genericName || ""
                                    size: Theme.type.bodyS
                                    color: Theme.fgSurfaceVariant
                                }
                            }
                            MIcon {
                                visible: row.index === root.current
                                icon: "keyboard_return"
                                size: 20
                                color: Theme.fgSecondaryContainer
                            }
                        }
                        StateLayer {
                            onClicked: root.activate(row.index)
                            onContainsMouseChanged: if (containsMouse)
                                root.current = row.index
                        }
                    }
                    footer: ListItem {
                        width: list.width
                        visible: root.searching && root.calc === "" && !root.query.trim().startsWith(">")
                        icon: "travel_explore"
                        iconTinted: true
                        title: "Искать «" + root.query.trim() + "» в интернете"
                        onClicked: root.webSearch()
                    }
                }

                MText {
                    anchors.centerIn: parent
                    visible: root.searching && root.results.length === 0 && root.calc === ""
                    anchors.verticalCenterOffset: -40
                    text: "Ничего не нашлось"
                    color: Theme.fgSurfaceVariant
                    size: Theme.type.bodyL
                }
            }
        }
    }
}
