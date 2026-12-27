pragma Singleton

// История буфера обмена (cliphist). Записи собирает служба cliphist
// из home-manager; здесь — чтение, выбор, удаление и кеш превью картинок.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // [{ id, line, text, displayText, image, ext, meta }]
    property var entries: []
    // id -> абсолютный путь к декодированному файлу картинки
    property var thumbs: ({})
    readonly property string thumbDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/pixel-clip-thumbs"

    function thumbFor(id) {
        return thumbs[id] ?? "";
    }

    function refresh() {
        list.running = false;
        list.running = true;
    }

    function decodeImages(items) {
        const imgSpecs = [];
        const keepIds = [];
        for (const e of items) {
            if (!e.image)
                continue;
            keepIds.push(e.id);
            if (imgSpecs.length < 40)
                imgSpecs.push(e.id + ":" + (e.ext || "png"));
        }
        if (imgSpecs.length === 0) {
            thumbs = {};
            return;
        }
        thumbProc.running = false;
        thumbProc.command = [
            "sh", "-c",
            'dir="$1"; shift; mkdir -p -m 700 "$dir"; ' +
            'for spec in "$@"; do ' +
            '  id=${spec%%:*}; ext=${spec#*:}; out="$dir/$id.$ext"; ' +
            '  if [ ! -s "$out" ]; then ' +
            '    if printf "%s\\t\\n" "$id" | cliphist decode > "$out.tmp" 2>/dev/null && [ -s "$out.tmp" ]; then ' +
            '      mv -f "$out.tmp" "$out"; ' +
            '    else rm -f "$out.tmp"; continue; fi; ' +
            '  fi; ' +
            '  printf "%s\\t%s\\n" "$id" "$out"; ' +
            'done',
            "sh", root.thumbDir, ...imgSpecs
        ];
        thumbProc.running = true;
    }

    Process {
        id: list
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parsed = text.split("\n").filter(l => l.length > 0).slice(0, 200).map(l => {
                    const tab = l.indexOf("\t");
                    const id = tab >= 0 ? l.slice(0, tab) : l;
                    const body = tab >= 0 ? l.slice(tab + 1) : "";
                    const m = body.match(/^\[\[ binary data (.+?)\s+(png|jpe?g|webp|bmp|gif)(?:\s+(\d+x\d+))?\s*\]\]$/i);
                    const isImg = m !== null;
                    const ext = isImg ? (m[2].toLowerCase() === "jpeg" ? "jpg" : m[2].toLowerCase()) : "";
                    const meta = isImg
                        ? [m[2].toUpperCase(), m[3] ? m[3].replace("x", "×") : "", m[1].trim()].filter(x => x).join(" · ")
                        : "";
                    const clean = body.replace(/\u0000/g, "").replace(/[\r\n\t]+/g, " ").replace(/\s+/g, " ").trim();
                    return {
                        id,
                        line: l,
                        text: body,
                        displayText: isImg ? meta : (clean || body),
                        image: isImg,
                        binary: body.startsWith("[[ binary data"),
                        ext,
                        meta
                    };
                });
                root.entries = parsed;
                root.decodeImages(parsed);
            }
        }
    }

    Process {
        id: thumbProc
        stdout: SplitParser {
            onRead: line => {
                const tab = line.indexOf("\t");
                if (tab <= 0)
                    return;
                const id = line.slice(0, tab);
                const path = line.slice(tab + 1).trim();
                if (!path)
                    return;
                if (root.thumbs[id] === path)
                    return;
                const next = Object.assign({}, root.thumbs);
                next[id] = path;
                root.thumbs = next;
            }
        }
    }

    function copy(entry) {
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | cliphist decode | wl-copy', "sh", entry.line]);
    }
    function remove(entry) {
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | cliphist delete; rm -f -- "$2/$3".*', "sh", entry.line, root.thumbDir, entry.id]);
        entries = entries.filter(e => e.id !== entry.id);
        if (entry.id in thumbs) {
            const next = Object.assign({}, thumbs);
            delete next[entry.id];
            thumbs = next;
        }
    }
    function wipe() {
        Quickshell.execDetached(["sh", "-c", 'cliphist wipe; rm -rf -- "$1"', "sh", root.thumbDir]);
        entries = [];
        thumbs = {};
    }
}
