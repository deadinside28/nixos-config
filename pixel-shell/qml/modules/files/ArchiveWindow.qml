// Архиватор: отдельное окно для zip, 7z, rar, tar… в стиле «Файлов».
// Архив распаковывается в кеш (bsdtar), и по нему ходишь как по папке:
// файлы можно выделить мышкой (рамкой), перетащить куда угодно, или
// перетащить в окно — добавятся в архив.
import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import qs.common
import qs.widgets
import qs.services
import Pixel.MD3E

FloatingWindow {
    id: win
    required property var entry // { id, path }

    readonly property string archive: entry.path
    readonly property string name: archive.split("/").pop()
    readonly property string parentDir: archive.slice(0, archive.lastIndexOf("/")) || "/"
    // rar и подобные bsdtar только читает
    readonly property bool writable: /\.(zip|7z|tar|tgz|tbz2|txz|tar\.(gz|bz2|xz|zst))$/i.test(name)

    title: "Архив — " + name
    implicitWidth: 860
    implicitHeight: 640
    minimumSize: Qt.size(560, 420)
    color: Theme.surfaceContainer
    visible: true
    onVisibleChanged: if (!visible)
        Files.closeArchiveWindow(entry.id)

    property string root: ""
    property string path: ""
    property bool failed: false
    property var selected: ({})
    readonly property var selectedPaths: Object.keys(selected).filter(k => selected[k])

    function load() {
        failed = false;
        Files.openArchive(archive, (ok, dir) => {
            win.failed = !ok;
            if (ok) {
                win.root = dir;
                if (!win.path.startsWith(dir))
                    win.path = dir;
            }
        });
    }
    Component.onCompleted: load()
    // Добавление не удалось — копия в кеше могла разойтись с архивом:
    // pixel-fileops снял отметку распаковки, перечитываем архив заново
    Connections {
        target: Files
        function onChanged(dir) {
            if (dir === win.path && Files.lastError !== "")
                win.load();
        }
    }

    FolderListModel {
        id: model
        folder: win.path ? "file://" + win.path : ""
        showDirsFirst: true
        showHidden: true
        nameFilters: ["*"]
        caseSensitive: false
    }
    // служебная отметка распаковки — не показываем
    readonly property var rows: {
        const _ = model.count;
        const out = [];
        for (let i = 0; i < model.count; i++) {
            const n = model.get(i, "fileName");
            if (n === ".pixel-done")
                continue;
            out.push({
                name: n,
                path: model.get(i, "filePath"),
                isDir: model.get(i, "fileIsDir"),
                size: model.get(i, "fileSize"),
                modified: model.get(i, "fileModified")
            });
        }
        return out;
    }
    property var info: ({
            size: 0
        })

    function goUp() {
        if (path !== root)
            path = path.slice(0, path.lastIndexOf("/"));
        selected = {};
    }

    Shortcut {
        sequence: "Escape"
        onActivated: picker.visible ? picker.visible = false : win.visible = false
    }
    Shortcut {
        sequences: ["Backspace", "Alt+Up"]
        onActivated: win.goUp()
    }
    Shortcut {
        sequence: "Ctrl+A"
        onActivated: {
            const s = {};
            for (const r of win.rows)
                s[r.path] = true;
            win.selected = s;
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        // --- Шапка ---------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 16
            Rectangle {
                implicitWidth: 64
                implicitHeight: 64
                radius: 20
                color: Theme.primaryContainer
                MIcon {
                    anchors.centerIn: parent
                    icon: "folder_zip"
                    size: 32
                    fill: 1
                    color: Theme.fgPrimaryContainer
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                MText {
                    Layout.fillWidth: true
                    text: win.name
                    size: Theme.type.headlineS
                    elide: Text.ElideMiddle
                }
                MText {
                    Layout.fillWidth: true
                    text: win.failed ? "Не удалось открыть архив" : !win.root ? "Открываю…" : (win.parentDir.replace(Files.home, "~") + (win.writable ? "" : " · только чтение"))
                    color: win.failed ? Theme.error : Theme.fgSurfaceVariant
                    elide: Text.ElideMiddle
                }
            }
            IconButton {
                icon: "folder_open"
                tooltip: "Показать в «Файлах»"
                onClicked: Files.open(win.parentDir)
            }
            Button {
                variant: "tonal"
                icon: "drive_file_move"
                text: "Распаковать в…"
                onClicked: picker.visible = true
            }
            Button {
                icon: "unarchive"
                text: "Распаковать"
                onClicked: {
                    Files.extract(win.archive);
                    win.visible = false;
                }
            }
        }

        // --- Содержимое ----------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radius.xl
            color: Theme.surface
            clip: true
            border.width: drop.containsDrag ? 2 : 0
            border.color: Theme.primary

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 6

                // путь внутри архива
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    IconButton {
                        icon: "arrow_upward"
                        opacity: win.path !== win.root ? 1 : 0.38
                        onClicked: win.goUp()
                    }
                    MText {
                        Layout.fillWidth: true
                        text: win.name + win.path.slice(win.root.length).split("/").join("  ›  ")
                        size: Theme.type.titleS
                        weight: Theme.strongWeight
                        elide: Text.ElideLeft
                    }
                    MText {
                        text: (win.selectedPaths.length > 0 ? "Выбрано: " + win.selectedPaths.length + " из " : "") + win.rows.length + " " + (win.rows.length === 1 ? "объект" : "объектов")
                        color: Theme.fgSurfaceVariant
                        size: Theme.type.bodyS
                    }
                }
                LinearProgress {
                    Layout.fillWidth: true
                    visible: Files.busy > 0 || (!win.root && !win.failed)
                    value: -1
                }
                MText {
                    Layout.fillWidth: true
                    visible: Files.lastError !== ""
                    text: Files.lastError
                    color: Theme.error
                    size: Theme.type.bodyS
                    wrapMode: Text.Wrap
                }

                Item {
                    id: listArea
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Выделение рамкой мыши (лассо) в архиваторе
                    QtObject {
                        id: lasso
                        property bool pending: false
                        property bool active: false
                        property real startX: 0
                        property real startY: 0
                        property real startDocX: 0
                        property real startDocY: 0
                        property real curX: 0
                        property real curY: 0
                        property var baseSelection: ({})

                        function beginFrom(item, x, y, mods, keepInitial) {
                            const pt = item.mapToItem(listArea, x, y);
                            pending = true;
                            active = false;
                            startX = pt.x;
                            startY = pt.y;
                            curX = pt.x;
                            curY = pt.y;
                            const docPt = list.contentItem.mapFromItem(listArea, pt.x, pt.y);
                            startDocX = docPt.x;
                            startDocY = docPt.y;
                            baseSelection = (mods & (Qt.ControlModifier | Qt.ShiftModifier)) ? Object.assign({}, win.selected) : {};
                            if (!keepInitial && !(mods & (Qt.ControlModifier | Qt.ShiftModifier)))
                                win.selected = {};
                        }
                        function moveFrom(item, x, y) {
                            if (!pending && !active)
                                return false;
                            const pt = item.mapToItem(listArea, x, y);
                            curX = Math.max(0, Math.min(listArea.width, pt.x));
                            curY = Math.max(0, Math.min(listArea.height, pt.y));
                            if (!active) {
                                if (Math.hypot(curX - startX, curY - startY) < 6)
                                    return false;
                                active = true;
                            }
                            updateSelection();
                            return true;
                        }
                        function end() {
                            const wasActive = active;
                            pending = false;
                            active = false;
                            return wasActive;
                        }
                        function updateSelection() {
                            if (!active)
                                return;
                            const curDoc = list.contentItem.mapFromItem(listArea, curX, curY);
                            const y1 = Math.min(startDocY, curDoc.y);
                            const y2 = Math.max(startDocY, curDoc.y);
                            const next = Object.assign({}, baseSelection);
                            for (let i = 0; i < win.rows.length; i++) {
                                const iy1 = i * 54;
                                const iy2 = iy1 + 52;
                                if (iy2 >= y1 && iy1 <= y2) {
                                    const p = win.rows[i].path;
                                    next[p] = !baseSelection[p];
                                }
                            }
                            win.selected = next;
                        }
                    }

                    Rectangle {
                        visible: lasso.active
                        z: 20
                        readonly property point startScreen: listArea.mapFromItem(list.contentItem, lasso.startDocX, lasso.startDocY)
                        readonly property real sx: Math.max(0, Math.min(listArea.width, startScreen.x))
                        readonly property real sy: Math.max(0, Math.min(listArea.height, startScreen.y))
                        x: Math.min(sx, lasso.curX)
                        y: Math.min(sy, lasso.curY)
                        width: Math.abs(lasso.curX - sx)
                        height: Math.abs(lasso.curY - sy)
                        radius: 6
                        color: Theme.alpha(Theme.primary, 0.18)
                        border.width: 1.5
                        border.color: Theme.primary
                    }

                    ListView {
                        id: list
                        anchors.fill: parent
                        clip: true
                        spacing: 2
                        interactive: !lasso.active && !lasso.pending
                        boundsBehavior: Flickable.StopAtBounds
                        model: win.rows

                        MouseArea {
                            anchors.fill: parent
                            z: -1
                            preventStealing: true
                            onPressed: event => lasso.beginFrom(list, event.x, event.y, event.modifiers, false)
                            onPositionChanged: event => {
                                if (pressed)
                                    lasso.moveFrom(list, event.x, event.y);
                            }
                            onReleased: lasso.end()
                            onCanceled: lasso.end()
                            onWheel: event => event.accepted = false
                        }

                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            readonly property bool sel: !!win.selected[modelData.path]
                            readonly property bool isFileItem: true
                            width: list.width
                            height: 52
                            radius: 26
                            color: sel ? Theme.primaryContainer : rma.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                            // перетаскивание наружу через невидимого «посредника»
                            Item {
                                id: proxy
                                readonly property bool isFileItem: true
                                readonly property bool fromArchive: true
                                width: 1
                                height: 1
                                Drag.active: rma.drag.active && rma.allowFileDrag
                                Drag.dragType: Drag.Automatic
                                Drag.supportedActions: Qt.CopyAction
                                Drag.proposedAction: Qt.CopyAction
                                Drag.mimeData: ({
                                        "text/uri-list": (row.sel ? win.selectedPaths : [row.modelData.path]).map(p => "file://" + encodeURI(p)).join("\r\n")
                                    })
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 16
                                spacing: 12
                                FileIcon {
                                    size: 32
                                    name: row.modelData.name
                                    isDir: row.modelData.isDir
                                }
                                MText {
                                    Layout.fillWidth: true
                                    text: row.modelData.name
                                    elide: Text.ElideMiddle
                                    color: row.sel ? Theme.fgPrimaryContainer : Theme.fgSurface
                                }
                                MText {
                                    Layout.preferredWidth: 100
                                    text: row.modelData.isDir ? "—" : Files.humanSize(row.modelData.size)
                                    color: row.sel ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
                                }
                                MText {
                                    Layout.preferredWidth: 130
                                    text: Files.humanDate(row.modelData.modified)
                                    color: row.sel ? Theme.fgPrimaryContainer : Theme.fgSurfaceVariant
                                }
                            }
                            MouseArea {
                                id: rma
                                anchors.fill: parent
                                hoverEnabled: true
                                preventStealing: true
                                cursorShape: Qt.PointingHandCursor
                                property bool allowFileDrag: false
                                drag.target: allowFileDrag ? proxy : null
                                drag.threshold: 10
                                onPressed: event => {
                                    const hasMods = (event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0;
                                    if (row.sel && !hasMods) {
                                        allowFileDrag = true;
                                        proxy.x = event.x;
                                        proxy.y = event.y;
                                        row.grabToImage(r => proxy.Drag.imageSource = r.url, Qt.size(Math.min(row.width, 320), row.height));
                                    } else {
                                        allowFileDrag = false;
                                        lasso.beginFrom(row, event.x, event.y, event.modifiers, true);
                                        const s = hasMods ? Object.assign({}, win.selected) : {};
                                        s[row.modelData.path] = !s[row.modelData.path];
                                        win.selected = s;
                                    }
                                }
                                onPositionChanged: event => {
                                    if (pressed && !allowFileDrag)
                                        lasso.moveFrom(row, event.x, event.y);
                                }
                                onReleased: lasso.end()
                                onCanceled: lasso.end()
                                onDoubleClicked: {
                                    lasso.end();
                                    if (row.modelData.isDir) {
                                        win.path = row.modelData.path;
                                        win.selected = {};
                                    } else
                                        Files.openFile(row.modelData.path);
                                }
                            }
                        }
                    }
                }
                MText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: win.writable ? "Перетащи файлы сюда — они добавятся в архив. Отсюда — тащи куда угодно" : "Файлы отсюда можно перетащить куда угодно"
                    size: Theme.type.bodyS
                    color: Theme.fgSurfaceVariant
                }
            }

            DropArea {
                id: drop
                anchors.fill: parent
                enabled: win.writable && win.root !== ""
                keys: ["text/uri-list"]
                onDropped: d => {
                    if (d.source && d.source.fromArchive)
                        return;
                    const paths = d.urls.map(u => decodeURIComponent(String(u).replace(/^file:\/\//, "")));
                    if (!paths.length)
                        return;
                    Files.addToArchive(win.archive, win.root, win.path, paths);
                    d.accept(Qt.CopyAction);
                }
            }
        }
    }

    // «Распаковать в…» — быстрые места или свой путь
    Item {
        id: picker
        anchors.fill: parent
        visible: false
        z: 10
        Rectangle {
            anchors.fill: parent
            color: Theme.alpha(Theme.scrim, 0.32)
            MouseArea {
                anchors.fill: parent
                onClicked: picker.visible = false
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(460, parent.width - 48)
            height: pcol.implicitHeight + 48
            radius: Theme.radius.xl
            color: Theme.surfaceContainerHigh
            MouseArea {
                anchors.fill: parent
            }
            ColumnLayout {
                id: pcol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 24
                spacing: 8
                MText {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.bottomMargin: 8
                    text: "Распаковать в"
                    size: Theme.type.headlineS
                }
                Repeater {
                    model: [
                        {
                            icon: "folder",
                            name: "Рядом с архивом",
                            path: win.parentDir
                        },
                        ...Files.places.filter(p => p.path !== win.parentDir)
                    ]
                    Rectangle {
                        id: pl
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 48
                        radius: 24
                        color: Theme.surfaceContainerHighest
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            spacing: 14
                            MIcon {
                                icon: pl.modelData.icon
                                color: Theme.primary
                            }
                            MText {
                                Layout.fillWidth: true
                                text: pl.modelData.name
                            }
                        }
                        StateLayer {
                            radius: pl.radius
                            onClicked: {
                                Files.extract(win.archive, pl.modelData.path);
                                Files.open(pl.modelData.path);
                                win.visible = false;
                            }
                        }
                    }
                }
                Button {
                    Layout.alignment: Qt.AlignRight
                    Layout.topMargin: 8
                    variant: "text"
                    text: "Отмена"
                    onClicked: picker.visible = false
                }
            }
        }
    }
}
