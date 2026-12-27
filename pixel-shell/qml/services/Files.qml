pragma Singleton

// «Файлы» — свой проводник в духе Aluminium OS. Здесь общее для всех
// окон: список открытых окон, буфер копирования, места в боковой панели,
// значки по типам и операции над файлами (cp/mv/gio).
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

Singleton {
    id: root

    readonly property string home: Settings.home

    // true только внутри отдельного процесса app-files.qml; в главной оболочке
    // и остальных приложениях вызовы open/archive/properties запускают pixel-app.
    property bool hostWindows: false

    // Открытые окна: [{ id, path }]
    property var windows: []
    property int nextId: 1
    function open(path) {
        let p = String(path || home);
        if (p.startsWith("file://"))
            p = decodeURIComponent(p.slice(7));
        if (p.startsWith("~"))
            p = home + p.slice(1);
        if (p.length > 1 && p.endsWith("/"))
            p = p.slice(0, -1);
        // архив — в отдельном окне архиватора
        if (isArchive(p.split("/").pop())) {
            openArchiveWindow(p);
            return;
        }
        if (!hostWindows) {
            Quickshell.execDetached(["pixel-app", "files", "open", p]);
            return;
        }
        windows = [...windows, {
                id: nextId,
                path: p,
                archive: ""
            }];
        nextId++;
    }
    // Окна архиватора: [{ id, path }]
    property var archiveWindows: []
    function openArchiveWindow(path) {
        let p = String(path);
        if (p.startsWith("file://"))
            p = decodeURIComponent(p.slice(7));
        if (!hostWindows) {
            Quickshell.execDetached(["pixel-app", "files", "archive", p]);
            return;
        }
        archiveWindows = [...archiveWindows, {
                id: nextId,
                path: p
            }];
        nextId++;
    }
    // Окна «Свойства»: { id, paths }
    property var propsWindows: []
    function properties(paths) {
        const list = (paths ?? []).map(p => String(p).replace(/^file:\/\//, "")).filter(p => p);
        if (!list.length)
            return;
        if (!hostWindows) {
            Quickshell.execDetached(["pixel-app", "files", "properties", list.join("\n")]);
            return;
        }
        propsWindows = [...propsWindows, {
                id: nextId,
                paths: list
            }];
        nextId++;
    }
    function closeProperties(id) {
        propsWindows = propsWindows.filter(w => w.id !== id);
    }
    function closeArchiveWindow(id) {
        archiveWindows = archiveWindows.filter(w => w.id !== id);
    }
    function closeWindow(id) {
        windows = windows.filter(w => w.id !== id);
    }

    // Буфер копирования между окнами: { mode: "copy" | "cut", paths: [] }
    property var clipboard: ({
            mode: "",
            paths: []
        })
    function setClipboard(mode, paths) {
        clipboard = {
            mode,
            paths
        };
        // и в системный буфер — корректный RFC 3986 text/uri-list с percent-encoding
        const uris = (paths ?? []).map(p => "file://" + String(p).split("/").map(seg => encodeURIComponent(seg)).join("/"));
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\r\\n" "$@" | wl-copy --type text/uri-list', "sh", ...uris]);
    }

    // --- Места ---------------------------------------------------------------
    readonly property var places: [
        {
            path: home,
            name: "Мои файлы",
            icon: "home"
        },
        {
            path: home + "/Desktop",
            name: "Рабочий стол",
            icon: "desktop_windows"
        },
        {
            path: home + "/Documents",
            name: "Документы",
            icon: "description"
        },
        {
            path: home + "/Downloads",
            name: "Загрузки",
            icon: "download"
        },
        {
            path: home + "/Pictures",
            name: "Изображения",
            icon: "image"
        },
        {
            path: home + "/Music",
            name: "Музыка",
            icon: "music_note"
        },
        {
            path: home + "/Videos",
            name: "Видео",
            icon: "movie"
        }
    ]
    // Закладки GTK (их же видят диалоги выбора файлов)
    property var bookmarks: []
    FileView {
        path: Settings.configDir + "/gtk-3.0/bookmarks"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.bookmarks = text().split("\n").filter(l => l.startsWith("file://")).map(l => {
            const sp = l.indexOf(" ");
            const path = decodeURIComponent((sp > 0 ? l.slice(0, sp) : l).slice(7));
            return {
                path,
                name: sp > 0 ? l.slice(sp + 1) : path.split("/").pop(),
                icon: "bookmark"
            };
        })
    }
    function addBookmark(path) {
        if (bookmarks.some(b => b.path === path))
            return;
        const uri = "file://" + String(path).split("/").map(seg => encodeURIComponent(seg)).join("/");
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s\\n" "$2" >> "$1"', "sh", Settings.configDir + "/gtk-3.0/bookmarks", uri]);
    }
    function removeBookmark(path) {
        const uri = "file://" + String(path).split("/").map(seg => encodeURIComponent(seg)).join("/");
        Quickshell.execDetached(["sh", "-c", `
            [ -f "$1" ] || exit 0
            awk -v t="$2" '$0 != t && index($0, t " ") != 1' "$1" > "$1.tmp" && mv -f "$1.tmp" "$1"
        `, "sh", Settings.configDir + "/gtk-3.0/bookmarks", uri]);
    }

    // Все диски и SSD (внутренние и внешние, кроме корня и системных boot/nix/swap).
    // Автомонтированием при старте и подключении занимается служба pixel-automount;
    // здесь диски только показываются, а при клике в боковой панели монтируются
    // по требованию — иначе кнопка «Отключить» сразу же монтировала бы диск обратно.
    property var drives: []
    function refreshDrives() {
        drivesProc.running = true;
    }
    Process {
        id: drivesProc
        command: ["lsblk", "-J", "-o", "NAME,PATH,TYPE,FSTYPE,LABEL,SIZE,RM,TRAN,MOUNTPOINTS,PARTTYPE"]
        stdout: StdioCollector {
            onStreamFinished: {
                let j;
                try {
                    j = JSON.parse(text);
                } catch (e) {
                    return;
                }
                const out = [];
                const sysPartTypes = [
                    "c12a7328-f81f-11d2-ba4b-00a0c93ec93b", // EFI System Partition
                    "21686148-6449-6e6f-744e-656564454649", // BIOS Boot
                    "0657fd6d-a4ab-43c4-84e5-0933c84b4f4f", // Linux Swap
                    "e3c9e316-0b5c-4db8-817d-f92df00215ae"  // Microsoft Reserved (MSR)
                ];
                const walk = (n, parentTran, parentRm) => {
                    const tran = n.tran || parentTran || "";
                    const rm = n.rm === true || n.rm === "1" || parentRm || tran === "usb";
                    const fstype = (n.fstype || "").toLowerCase();
                    const ptype = (n.parttype || "").toLowerCase();
                    const mps = (n.mountpoints || []).filter(m => m && m !== "");
                    const mp = mps[0] || "";
                    const isPart = n.type === "part" || n.type === "crypt" || n.type === "lvm" || (n.type === "disk" && fstype !== "" && !(n.children && n.children.length));
                    const isSysMount = mp === "/" || /^\/(boot|nix|efi)(\/|$)/.test(mp) || mp.startsWith("[SWAP]");
                    const isSysFs = !fstype || ["swap", "crypto_luks", "lvm2_member", "squashfs", "iso9660"].includes(fstype) || sysPartTypes.includes(ptype);

                    if (isPart && !isSysMount && !isSysFs) {
                        const label = (n.label || "").trim();
                        const size = (n.size || "").trim();
                        const name = label || (mp ? mp.split("/").pop() : "") || (n.name || n.path);
                        out.push({
                            dev: n.path,
                            path: mp,
                            mounted: mp !== "",
                            name: name + (size ? " (" + size + ")" : ""),
                            rawName: name,
                            size: size,
                            removable: rm,
                            icon: rm ? "usb" : "hard_drive"
                        });
                    }
                    for (const c of (n.children || []))
                        walk(c, tran, rm);
                };
                for (const d of (j.blockdevices || [])) {
                    if (!/^(zram|loop)/.test(d.name || ""))
                        walk(d, d.tran || "", d.rm === true || d.rm === "1");
                }
                root.drives = out;
            }
        }
    }
    // Открыть диск из боковой панели: если уже смонтирован — сразу перейти,
    // если нет — смонтировать через udisksctl и перейти в точку монтирования.
    function openDrive(drive, cb) {
        if (drive.path) {
            if (cb)
                cb(drive.path);
            return;
        }
        if (!drive.dev)
            return;
        const p = driveMountProc.createObject(root, {
            dev: drive.dev
        });
        p.done.connect(mp => {
            root.refreshDrives();
            if (mp && cb)
                cb(mp);
        });
        busy++;
        p.running = true;
    }
    property Component driveMountProc: Component {
        Process {
            id: dmp
            property string dev
            signal done(string mountpoint)
            command: ["sh", "-c", 'udisksctl mount --no-user-interaction -b "$1" >/dev/null 2>&1 || true; lsblk -nr -o MOUNTPOINT "$1" 2>/dev/null | head -n1', "sh", dev]
            stdout: StdioCollector {
                id: dmpOut
            }
            onExited: {
                root.busy--;
                dmp.done(dmpOut.text.trim());
                dmp.destroy();
            }
        }
    }
    function unmountDrive(drive) {
        if (!drive || !drive.dev)
            return;
        Quickshell.execDetached(["sh", "-c", 'udisksctl unmount --no-user-interaction -b "$1" >/dev/null 2>&1', "sh", drive.dev]);
        Qt.callLater(refreshDrives);
    }

    Timer {
        // флешки и диски появляются и пропадают — опрашиваем, пока открыто окно
        running: root.windows.length > 0
        interval: 4000
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.refreshDrives();
            root.refreshTemplates();
        }
    }

    readonly property string trashDir: (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/Trash/files"

    // --- Шаблоны создания файлов (как в Windows: «Создать → …») ---------------
    readonly property var fileTypes: [
        {
            kind: "txt",
            label: "Текстовый документ (.txt)",
            defaultName: "Новый документ.txt",
            icon: "description"
        },
        {
            kind: "md",
            label: "Заметка Markdown (.md)",
            defaultName: "Новая заметка.md",
            icon: "article"
        },
        {
            kind: "docx",
            label: "Документ Word / Office (.docx)",
            defaultName: "Документ.docx",
            icon: "docs"
        },
        {
            kind: "xlsx",
            label: "Таблица Excel / Office (.xlsx)",
            defaultName: "Таблица.xlsx",
            icon: "table_chart"
        },
        {
            kind: "pptx",
            label: "Презентация PowerPoint / Office (.pptx)",
            defaultName: "Презентация.pptx",
            icon: "slideshow"
        },
        {
            kind: "sh",
            label: "Скрипт Bash (.sh)",
            defaultName: "script.sh",
            icon: "terminal"
        },
        {
            kind: "py",
            label: "Скрипт Python (.py)",
            defaultName: "main.py",
            icon: "code"
        },
        {
            kind: "json",
            label: "Файл JSON (.json)",
            defaultName: "config.json",
            icon: "data_object"
        }
    ]

    // Пользовательские шаблоны из ~/Templates и ~/Шаблоны
    property var userTemplates: []
    function refreshTemplates() {
        tmplProc.running = true;
    }
    Process {
        id: tmplProc
        command: ["sh", "-c", 'for d in "$1/Templates" "$1/Шаблоны"; do [ -d "$d" ] && find "$d" -maxdepth 1 -type f -printf "%p\\t%f\\n" 2>/dev/null; done; true', "sh", root.home]
        stdout: StdioCollector {
            onStreamFinished: root.userTemplates = text.split("\n").filter(l => l).map(l => {
                const [path, name] = l.split("\t");
                return {
                    kind: "template",
                    label: name,
                    defaultName: name,
                    templatePath: path,
                    icon: "Insert_drive_file".toLowerCase()
                };
            })
        }
    }

    function createFile(dir, kind, name, templatePath) {
        const args = [Nix.fileops, "create-file", dir, kind, name];
        if (templatePath)
            args.push(templatePath);
        run(args, dir);
    }

    // --- Типы и значки -------------------------------------------------------
    readonly property var kinds: ({
            image: ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif", "heic", "tiff", "ico", "jxl"],
            video: ["mp4", "mkv", "webm", "mov", "avi", "m4v", "wmv", "flv", "ts"],
            audio: ["mp3", "flac", "ogg", "opus", "wav", "m4a", "aac", "wma"],
            document: ["pdf", "doc", "docx", "odt", "rtf", "txt", "md", "xls", "xlsx", "ods", "csv", "ppt", "pptx", "odp", "epub", "djvu"],
            archive: ["zip", "rar", "7z", "tar", "gz", "xz", "zst", "bz2", "tgz", "iso"],
            code: ["nix", "qml", "js", "ts", "py", "rs", "c", "cpp", "h", "go", "java", "lua", "sh", "json", "toml", "yaml", "yml", "html", "css", "xml", "kt"],
            app: ["appimage", "exe", "msi", "deb", "rpm", "flatpakref", "desktop"]
        })
    function kindOf(name, isDir) {
        if (isDir)
            return "folder";
        const ext = name.includes(".") ? name.split(".").pop().toLowerCase() : "";
        for (const k in kinds)
            if (kinds[k].includes(ext))
                return k;
        return "file";
    }
    function kindLabel(k) {
        return ({
                folder: "Папка",
                image: "Изображение",
                video: "Видео",
                audio: "Аудио",
                document: "Документ",
                archive: "Архив",
                code: "Код",
                app: "Программа",
                file: "Файл"
            })[k] ?? "Файл";
    }
    // Значок темы по типу файла
    function iconFor(name, path, isDir) {
        if (isDir) {
            const special = {
                [home + "/Desktop"]: "user-desktop",
                [home + "/Documents"]: "folder-documents",
                [home + "/Downloads"]: "folder-download",
                [home + "/Pictures"]: "folder-pictures",
                [home + "/Music"]: "folder-music",
                [home + "/Videos"]: "folder-videos",
                [home + "/Public"]: "folder-publicshare",
                [home + "/Templates"]: "folder-templates",
                [home]: "user-home"
            };
            return special[path] ?? "folder";
        }
        const ext = name.includes(".") ? name.split(".").pop().toLowerCase() : "";
        const byExt = {
            pdf: "application-pdf",
            zip: "application-zip",
            appimage: "application-x-executable",
            exe: "application-x-ms-dos-executable",
            iso: "application-x-cd-image",
            sh: "application-x-shellscript",
            html: "text-html",
            json: "application-json",
            md: "text-markdown",
            torrent: "application-x-bittorrent",
            doc: "x-office-document",
            docx: "x-office-document",
            odt: "x-office-document",
            xls: "x-office-spreadsheet",
            xlsx: "x-office-spreadsheet",
            ods: "x-office-spreadsheet",
            ppt: "x-office-presentation",
            pptx: "x-office-presentation",
            odp: "x-office-presentation"
        };
        if (byExt[ext])
            return byExt[ext];
        return ({
                image: "image-x-generic",
                video: "video-x-generic",
                audio: "audio-x-generic",
                document: "text-x-generic",
                archive: "package-x-generic",
                code: "text-x-script",
                app: "application-x-executable",
                file: "text-x-generic"
            })[kindOf(name, false)];
    }

    function humanSize(b) {
        if (b < 1024)
            return b + " Б";
        const u = ["КБ", "МБ", "ГБ", "ТБ"];
        let i = -1;
        do {
            b /= 1024;
            i++;
        } while (b >= 1024 && i < u.length - 1)
        return (b < 10 ? b.toFixed(1) : Math.round(b)) + " " + u[i];
    }
    function humanDate(d) {
        if (!d)
            return "";
        const now = new Date();
        const t = new Date(d);
        const day = 86400000;
        const start = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
        const hm = t.toLocaleTimeString(Qt.locale("ru_RU"), "HH:mm");
        if (t.getTime() >= start)
            return "Сегодня, " + hm;
        if (t.getTime() >= start - day)
            return "Вчера, " + hm;
        return t.toLocaleDateString(Qt.locale("ru_RU"), t.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy");
    }

    // --- Операции ------------------------------------------------------------
    // Идущие операции (для полоски прогресса в окнах)
    property int busy: 0
    signal changed(string dir)

    function run(cmd, dir) {
        const p = opProc.createObject(root, {
            cmd,
            dir: dir ?? ""
        });
        // Новая операция — старую ошибку убираем. Успех не стирает ошибку
        // параллельной операции: иначе она пропала бы, не успев показаться.
        lastError = "";
        busy++;
        p.running = true;
    }
    property string lastError: ""
    property Component opProc: Component {
        Process {
            id: op
            property var cmd: []
            property string dir
            command: cmd
            stderr: StdioCollector {
                id: err
            }
            onExited: code => {
                root.busy--;
                if (code !== 0) {
                    root.lastError = err.text.trim().split("\n").pop() || "Операция не удалась";
                    // Окна «Файлов» нет (например, распаковали из архиватора
                    // и закрыли его) — ошибка не должна пройти незамеченной
                    if (root.windows.length === 0)
                        Quickshell.execDetached(["notify-send", "-a", "Файлы", "-i", "dialog-error", "Операция с файлами не удалась", root.lastError]);
                }
                root.changed(op.dir);
                op.destroy();
            }
        }
    }

    function openFile(path) {
        Quickshell.execDetached(["gio", "open", path]);
    }
    function openWith(desktopId, path) {
        Quickshell.execDetached(["gtk-launch", desktopId, path]);
    }
    function openTerminal(dir) {
        Quickshell.execDetached([Nix.terminal, "--directory", dir]);
    }
    function trash(paths) {
        run(["gio", "trash", "--", ...paths]);
    }
    function deleteForever(paths) {
        run(["rm", "-rf", "--", ...paths]);
    }
    function restore(paths) {
        // gio восстанавливает по trash:///имя
        run(["gio", "trash", "--restore", ...paths.map(p => "trash:///" + encodeURIComponent(p.split("/").pop()))]);
    }
    function emptyTrash() {
        run(["gio", "trash", "--empty"]);
    }
    function mkdir(dir, name) {
        run(["mkdir", "-p", "--", dir + "/" + name], dir);
    }
    function rename(path, name) {
        const dir = path.slice(0, path.lastIndexOf("/"));
        run(["mv", "-n", "--", path, dir + "/" + name], dir);
    }

    // Проверить совпадение имён перед вставкой или копированием/перемещением
    function checkConflicts(dir, paths, cb) {
        const p = confProc.createObject(root, {
            dir,
            paths: paths ?? []
        });
        p.done.connect(cb);
        p.running = true;
    }
    property Component confProc: Component {
        Process {
            id: cp
            property string dir
            property var paths: []
            signal done(var conflicts)
            command: [Nix.fileops, "check-conflicts", dir, ...paths]
            stdout: StdioCollector {
                id: cpOut
            }
            onExited: {
                const list = cpOut.text.split("\n").map(s => s.trim()).filter(s => s);
                cp.done(list);
                cp.destroy();
            }
        }
    }

    // Вставка с поддержкой выбора действия при совпадении имён:
    // policy: "rename" (оставить оба) | "replace" (заменить) | "skip" (пропустить)
    function paste(dir, policy) {
        const cut = clipboard.mode === "cut" && clipboard.paths.length > 0;
        const pol = policy || "rename";
        const args = [Nix.fileops, "paste", cut ? "cut" : "copy", dir, ...(cut ? clipboard.paths : [])];
        run(["env", "PIXEL_FILEOPS_POLICY=" + pol, ...args], dir);
        if (cut)
            clipboard = {
                mode: "",
                paths: []
            };
    }
    // Копирование или перемещение конкретных путей (перетаскивание)
    function transfer(paths, dir, move, policy) {
        const pol = policy || "rename";
        run(["env", "PIXEL_FILEOPS_POLICY=" + pol, Nix.fileops, "transfer", move ? "move" : "copy", dir, ...paths], dir);
    }

    // --- Архивы: внутрь как в папку, распаковка, сжатие (bsdtar) ---------------
    readonly property string archiveCache: (Quickshell.env("XDG_CACHE_HOME") || home + "/.cache") + "/pixel-shell/archives"
    function isArchive(name) {
        return /\.(zip|7z|rar|tar|tgz|tbz2|txz|tzst|tar\.(gz|bz2|xz|zst|lz4)|gz|xz|bz2|zst|iso|cab|jar|deb|rpm)$/i.test(name);
    }
    function archiveBase(name) {
        return name.replace(/\.(tar\.(gz|bz2|xz|zst|lz4)|[^.]+)$/i, "");
    }
    // Содержимое архива распаковывается в кеш, и окно ходит по нему как по
    // обычной папке: открывать, копировать и перетаскивать файлы куда угодно.
    function openArchive(path, cb) {
        const dir = archiveCache + "/" + Qt.md5(path);
        const p = archProc.createObject(root, {
            path,
            dir
        });
        p.done.connect(cb);
        busy++;
        p.running = true;
    }
    property Component archProc: Component {
        Process {
            id: arp
            property string path
            property string dir
            signal done(bool ok, string dir)
            command: ["sh", "-c", `
                find "$3" -mindepth 1 -maxdepth 1 -mtime +1 -exec rm -rf {} + 2>/dev/null
                if [ ! -e "$2/.pixel-done" ] || [ "$1" -nt "$2/.pixel-done" ]; then
                    rm -rf "$2"; mkdir -p "$2"
                    bsdtar -xf "$1" -C "$2" && touch "$2/.pixel-done"
                fi
            `, "sh", path, dir, root.archiveCache]
            stderr: StdioCollector {
                id: arErr
            }
            onExited: code => {
                root.busy--;
                if (code !== 0)
                    root.lastError = "Не удалось открыть архив: " + arErr.text.trim().split("\n").pop();
                arp.done(code === 0, arp.dir);
                arp.destroy();
            }
        }
    }
    // Добавить файлы в архив: кладём их в распакованную копию и собираем
    // архив заново в том же формате (bsdtar выбирает его по расширению)
    function addToArchive(archive, rootDir, dir, paths) {
        const suffix = archive.split("/").pop().slice(archiveBase(archive.split("/").pop()).length);
        run([Nix.fileops, "add-to-archive", archive, rootDir, dir, suffix, ...paths], dir);
    }

    // Распаковать рядом: в папку с именем архива (если внутри один каталог —
    // просто его), как на ChromeOS. Если перенести результат не удалось,
    // распакованное остаётся во временной папке, путь — в ошибке.
    function extract(path, destDir) {
        const dir = destDir || path.slice(0, path.lastIndexOf("/"));
        run([Nix.fileops, "extract", path, dir, archiveBase(path.split("/").pop())], dir);
    }
    function compress(paths, dir) {
        const name = paths.length === 1 ? archiveBase(paths[0].split("/").pop()) || paths[0].split("/").pop() : "Архив";
        run([Nix.fileops, "compress", dir, name, ...paths.map(p => p.split("/").pop())], dir);
    }

    // --- Программы и скрипты ---------------------------------------------------
    function isScript(name) {
        return /\.(sh|bash|run|py|pl|rb)$/i.test(name);
    }
    function isAppImage(name) {
        return /\.appimage$/i.test(name);
    }
    // Запуск: AppImage — через appimage-run (если есть), скрипт — в терминале.
    // Права на выполнение выставляются сами, chmod руками не нужен.
    function launch(path) {
        Quickshell.execDetached(["sh", "-c", `
            f="$1"; term="$2"
            chmod +x -- "$f"
            cd "$(dirname -- "$f")" || exit 1
            case "$f" in
                *.[Aa]pp[Ii]mage|*.APPIMAGE)
                    if command -v appimage-run >/dev/null; then exec appimage-run "$f"; else exec "$f"; fi ;;
                *.sh|*.bash|*.run|*.py|*.pl|*.rb)
                    exec "$term" --hold -- "$f" ;;
                *) exec "$f" ;;
            esac
        `, "sh", path, Nix.terminal]);
    }
    function setExecutable(path, on) {
        run(["chmod", on ? "+x" : "-x", "--", path], path.slice(0, path.lastIndexOf("/")));
    }
    // Узнать, исполняемый ли файл и есть ли он уже в меню приложений
    readonly property string appsDir: (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/applications"
    function isAppImagePath(path) {
        return /\.appimage$/i.test(path);
    }
    function desktopIdFor(path) {
        if (isAppImagePath(path)) {
            const b = path.split("/").pop().replace(/\.[Aa]pp[Ii]mage$/, "");
            const slug = Array.from(b).map(c => /[A-Za-z0-9._-]/.test(c) ? c : "_".repeat(unescape(encodeURIComponent(c)).length)).join("");
            return "appimage-" + slug;
        }
        return "pixel-files-" + Qt.md5(path).slice(0, 10);
    }
    function inspect(path, cb) {
        const p = inspProc.createObject(root, {
            path
        });
        p.done.connect(cb);
        p.running = true;
    }
    property Component inspProc: Component {
        Process {
            id: ip
            property string path
            signal done(bool exec, bool inMenu)
            command: ["sh", "-c", '[ -x "$1" ] && echo x; [ -e "$2" ] && echo m; true', "sh", path, root.appsDir + "/" + root.desktopIdFor(path) + ".desktop"]
            stdout: StdioCollector {
                id: ipOut
            }
            onExited: {
                ip.done(ipOut.text.includes("x"), ipOut.text.includes("m"));
                ip.destroy();
            }
        }
    }
    // Ярлык в меню приложений (лаунчер оболочки и все остальные)
    function addToMenu(path) {
        if (isAppImagePath(path)) {
            run(["appimage-menu-add", path]);
            return;
        }
        const name = path.split("/").pop().replace(/\.(appimage|sh|bash|run|py)$/i, "").replace(/[-_.]+(x86_64|amd64|linux|v?\d[\w.]*)$/i, "").replace(/[-_]+/g, " ");
        run(["sh", "-c", `
            f="$1"; out="$2"; name="$3"; term=false
            chmod +x -- "$f"
            exec_line="\\"$f\\""
            case "$f" in
                *.sh|*.bash|*.run|*.py|*.pl|*.rb) term=true ;;
            esac
            mkdir -p "$(dirname "$out")"
            printf '[Desktop Entry]\\nType=Application\\nName=%s\\nExec=%s\\nPath=%s\\nIcon=application-x-executable\\nTerminal=%s\\nCategories=Utility;\\nComment=Добавлено из «Файлов»: %s\\n' \\
                "$name" "$exec_line" "$(dirname -- "$f")" "$term" "$f" > "$out"
        `, "sh", path, appsDir + "/" + desktopIdFor(path) + ".desktop", name]);
    }
    function removeFromMenu(path) {
        if (isAppImagePath(path)) {
            run(["appimage-menu-remove", path]);
            return;
        }
        run(["rm", "-f", appsDir + "/" + desktopIdFor(path) + ".desktop"]);
    }

    // --- Сетевые папки (gvfs: sftp/ssh, smb, ftp, webdav) ---------------------
    readonly property string gvfsDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user") + "/gvfs"
    property var mounts: []
    function refreshMounts() {
        mountsProc.running = true;
    }
    Process {
        id: mountsProc
        command: ["sh", "-c", 'for d in "$1"/*; do [ -d "$d" ] && printf "%s\\n" "$d"; done; true', "sh", root.gvfsDir]
        stdout: StdioCollector {
            onStreamFinished: root.mounts = text.split("\n").filter(l => l).map(path => {
                const id = path.split("/").pop();
                const kv = {};
                for (const part of (id.split(":")[1] ?? "").split(","))
                    kv[part.split("=")[0]] = decodeURIComponent(part.split("=")[1] ?? "");
                const proto = id.split(":")[0].replace("-share", "");
                const name = kv.share ? kv.share + " на " + kv.server : (kv.user ? kv.user + "@" : "") + (kv.host ?? kv.server ?? id);
                return {
                    path,
                    name,
                    proto,
                    icon: proto === "smb" ? "lan" : proto === "sftp" ? "terminal" : "cloud"
                };
            })
        }
    }
    Timer {
        running: root.windows.length > 0
        interval: 4000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshMounts()
    }
    // Подключить: поддерживаются sftp://, ssh://, user@host (Steam Deck и др.),
    // smb://, ftp://, davs://. Для SSH/SFTP автоматически принимает ключ хоста
    // (accept-new) и корректно передаёт логин/пароль или SSH-ключ в gio mount.
    function connect(uri, user, pass, save, cb) {
        const p = mountProc.createObject(root, {
            uri,
            user,
            pass
        });
        p.done.connect((ok, path, normUri, err) => {
            const savedUri = normUri || uri;
            if (ok && save && !Settings.data.netPlaces.some(n => n.uri === savedUri))
                Settings.data.netPlaces = [...Settings.data.netPlaces, {
                        uri: savedUri,
                        user
                    }];
            refreshMounts();
            cb(ok, path, err);
        });
        busy++;
        p.running = true;
    }
    property Component mountProc: Component {
        Process {
            id: mp
            property string uri
            property string user
            property string pass
            signal done(bool ok, string path, string normUri, string err)
            // Пароль передаём строго через stdin (не через argv — не светим в /proc/pid/cmdline)
            stdinEnabled: true
            onStarted: {
                write((mp.pass ?? "") + "\n");
                stdinEnabled = false;
            }
            command: ["bash", "-c", `
                uri="$1"; user="$2"
                IFS= read -r pass || pass=""
                case "$uri" in
                    ssh://*) uri="sftp://\${uri#ssh://}" ;;
                    *://*) ;;
                    *@*) uri="sftp://$uri" ;;
                    \\\\*|//*|*/*)
                        clean=$(printf '%s' "$uri" | tr '\\\\' '/' | sed 's|^/*||')
                        uri="smb://$clean" ;;
                    *) uri="sftp://$uri" ;;
                esac

                if [[ "$uri" == sftp://* ]]; then
                    rest="\${uri#sftp://}"
                    hostpart="\${rest%%/*}"
                    pathpart=""
                    [[ "$rest" == */* ]] && pathpart="/\${rest#*/}"
                    if [ -n "$user" ] && [[ "$hostpart" != *@* ]]; then
                        hostpart="$user@$hostpart"
                        uri="sftp://$hostpart$pathpart"
                    fi
                    hp="\${hostpart#*@}"
                    h="\${hp%%:*}"
                    p=""
                    [[ "$hp" == *:* ]] && p="\${hp#*:}"
                    mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
                    # Честный TOFU (accept-new): добавляем ключ хоста только если его
                    # ещё нет в known_hosts — уже известные хосты не перезаписываются.
                    if command -v ssh-keyscan >/dev/null 2>&1 && command -v ssh-keygen >/dev/null 2>&1 && [ -n "$h" ]; then
                        lookup="$h"
                        [ -n "$p" ] && [ "$p" != "22" ] && lookup="[$h]:$p"
                        if [ ! -f "$HOME/.ssh/known_hosts" ] || ! ssh-keygen -F "$lookup" -f "$HOME/.ssh/known_hosts" >/dev/null 2>&1; then
                            if [ -n "$p" ]; then
                                ssh-keyscan -T 3 -p "$p" -- "$h" >> "$HOME/.ssh/known_hosts" 2>/dev/null || true
                            else
                                ssh-keyscan -T 3 -- "$h" >> "$HOME/.ssh/known_hosts" 2>/dev/null || true
                            fi
                        fi
                    fi
                fi

                if ! gio info "$uri" >/dev/null 2>&1; then
                    if [ -z "$user" ] && [ -z "$pass" ]; then
                        if [[ "$uri" == smb://* ]]; then
                            gio mount -a "$uri" </dev/null || exit 1
                        else
                            gio mount "$uri" </dev/null || exit 1
                        fi
                    else
                        case "$uri" in
                            smb://*)
                                printf '%s\\n%s\\n%s\\n' "$user" "WORKGROUP" "$pass" | gio mount "$uri" || exit 1 ;;
                            sftp://*)
                                if [[ "\${uri#sftp://}" == *@* ]]; then
                                    printf '%s\\n' "$pass" | gio mount "$uri" || exit 1
                                else
                                    printf '%s\\n%s\\n' "$user" "$pass" | gio mount "$uri" || exit 1
                                fi ;;
                            *)
                                printf '%s\\n%s\\n' "$user" "$pass" | gio mount "$uri" || exit 1 ;;
                        esac
                    fi
                fi
                loc=$(gio info "$uri" 2>/dev/null | sed -n 's/^local path: //p')
                printf '%s\\n%s\\n' "$loc" "$uri"
            `, "bash", uri, user]
            stdout: StdioCollector {
                id: mpOut
            }
            stderr: StdioCollector {
                id: mpErr
            }
            onExited: code => {
                root.busy--;
                const lines = mpOut.text.trim().split("\n");
                const loc = lines[0] ?? "";
                const normUri = lines[1] ?? mp.uri;
                mp.done(code === 0 && loc !== "", loc, normUri, mpErr.text.trim().split("\n").pop());
                mp.destroy();
            }
        }
    }
    function disconnect(path) {
        run(["gio", "mount", "-u", path]);
        Qt.callLater(refreshMounts);
    }
    function forgetPlace(uri) {
        Settings.data.netPlaces = Settings.data.netPlaces.filter(n => n.uri !== uri);
    }

    // Приложения, которые умеют открывать этот файл (для «Открыть с помощью»)
    function appsFor(path, cb) {
        const p = appsProc.createObject(root, {
            path
        });
        p.done.connect(cb);
        p.running = true;
    }
    property Component appsProc: Component {
        Process {
            id: ap
            property string path
            signal done(var apps, string current)
            command: ["sh", "-c", 'export LC_ALL=C; m=$(xdg-mime query filetype "$1" 2>/dev/null); echo "#$m"; gio mime "$m" 2>/dev/null', "sh", path]
            stdout: StdioCollector {
                onStreamFinished: {
                    let def = "";
                    const ids = [];
                    let section = "";
                    for (const l of text.split("\n")) {
                        if (l.startsWith("Default application"))
                            def = (l.split(":")[1] ?? "").trim();
                        else if (l.startsWith("Registered applications") || l.startsWith("Recommended applications"))
                            section = "apps";
                        else if (section === "apps" && l.startsWith("\t")) {
                            const id = l.trim();
                            if (!ids.includes(id))
                                ids.push(id);
                        }
                    }
                    const apps = ids.map(id => DesktopEntries.byId(id.replace(/\.desktop$/, ""))).filter(e => e && !e.noDisplay);
                    ap.done(apps, def.replace(/\.desktop$/, ""));
                    ap.destroy();
                }
            }
        }
    }
    function setDefaultApp(path, desktopId) {
        Quickshell.execDetached(["sh", "-c", 'xdg-mime default "$2.desktop" "$(xdg-mime query filetype "$1")"', "sh", path, desktopId]);
    }
}
