pragma Singleton

// Живые обои Wallpaper Engine через linux-wallpaperengine и mpvpaper.
//
// Обои берутся из мастерской Steam (приложение 431960) во всех
// библиотеках Steam — родной, Flatpak и дополнительных дисках из
// libraryfolders.vdf. Ресурсы самого Wallpaper Engine (assets) нужны
// для «сценовых» обоев: для этого Wallpaper Engine должен быть куплен
// и установлен в Steam (запускать его не нужно).
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

Singleton {
    id: root

    // [{ dir, id, title, type, preview }]
    property var items: []
    property string assetsDir: ""
    property bool scanning: scan.running
    // Экраны с живыми обоями: [{ screen, dir }]
    readonly property var targets: {
        const _ = Settings.data.screenWallpapers;
        const __ = Settings.data.wallpaperType + Settings.data.engineWallpaper;
        return Quickshell.screens.map(s => ({
                    screen: s.name,
                    w: Wallpapers.forScreen(s.name)
                })).filter(t => t.w.type === "engine" && t.w.engine).map(t => ({
                    screen: t.screen,
                    dir: t.w.engine
                }));
    }
    readonly property bool active: targets.length > 0
    readonly property var current: items.find(i => i.dir === Wallpapers.current.engine) ?? null
    property string lastError: ""
    // Пока не знаем тип обоев (видео или сцена) — ничего не запускаем
    property bool scanned: false

    // Кадры в полном качестве вместо мутного preview.gif:
    //   сцена — снимок экрана от самого linux-wallpaperengine (--screenshot);
    //   видео — кадр из файла через ffmpeg.
    property var frames: ({})
    readonly property string frameDir: (Quickshell.env("XDG_CACHE_HOME") || Settings.home + "/.cache") + "/pixel-shell/frames"
    function frameFor(dir) {
        return frames[dir] ?? "";
    }
    function setFrame(dir, path) {
        const f = Object.assign({}, frames);
        f[dir] = path;
        frames = f;
    }

    function refresh() {
        scan.running = true;
    }
    Component.onCompleted: refresh()

    Process {
        id: scan
        command: ["sh", "-c", `
            mkdir -p "${root.frameDir}"
            roots="$HOME/.local/share/Steam $HOME/.steam/steam $HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"
            libs=""
            for r in $roots; do
                [ -d "$r/steamapps" ] && libs="$libs
$(readlink -f "$r")"
                vdf="$r/steamapps/libraryfolders.vdf"
                [ -f "$vdf" ] && libs="$libs
$(sed -n 's/^[[:space:]]*"path"[[:space:]]*"\\(.*\\)"/\\1/p' "$vdf")"
            done
            echo "$libs" | sort -u | while read -r lib; do
                [ -n "$lib" ] || continue
                a="$lib/steamapps/common/wallpaper_engine/assets"
                [ -d "$a" ] && printf 'assets\\t%s\\n' "$a"
                for d in "$lib"/steamapps/workshop/content/431960/*/; do
                    [ -f "$d/project.json" ] || continue
                    d=\${d%/}
                    id=\${d##*/}
                    jq -r --arg d "$d" '["item", $d, (.title // ""), ((.type // "") | ascii_downcase), (.preview // ""), (.file // "")] | @tsv' "$d/project.json" 2>/dev/null
                    if [ -s "${root.frameDir}/$id.jpg" ]; then
                        printf 'frame\\t%s\\t%s\\n' "$d" "${root.frameDir}/$id.jpg"
                    elif [ -s "${root.frameDir}/scene-$id.png" ]; then
                        printf 'frame\\t%s\\t%s\\n' "$d" "${root.frameDir}/scene-$id.png"
                    fi
                done
            done
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = [];
                const seen = {};
                const initialFrames = {};
                for (const line of text.split("\n")) {
                    const f = line.split("\t");
                    if (f[0] === "assets" && !root.assetsDir)
                        root.assetsDir = f[1];
                    if (f[0] === "frame" && f[1] && f[2]) {
                        initialFrames[f[1]] = f[2];
                        continue;
                    }
                    if (f[0] !== "item")
                        continue;
                    const id = f[1].split("/").pop();
                    if (seen[id])
                        continue;
                    seen[id] = true;
                    list.push({
                        dir: f[1],
                        id: id,
                        title: f[2] || id,
                        type: f[3] || "scene",
                        preview: f[4] ? f[1] + "/" + f[4] : "",
                        file: f[5] ? f[1] + "/" + f[5] : ""
                    });
                }
                if (Object.keys(initialFrames).length > 0)
                    root.frames = Object.assign({}, root.frames, initialFrames);
                root.items = list.sort((a, b) => a.title.localeCompare(b.title));
                root.scanned = true;
            }
        }
    }

    function apply(item) {
        Wallpapers.apply({
            type: "engine",
            engine: item.dir,
            preview: item.preview
        });
    }

    // Общие параметры для всех мониторов
    readonly property var baseArgs: {
        const d = Settings.data;
        const a = ["--fps", String(d.engineFps)];
        if (d.engineSilent)
            a.push("--silent");
        else
            a.push("--volume", String(d.engineVolume));
        if (!d.enginePauseFullscreen)
            a.push("--no-fullscreen-pause");
        else
            a.push("--fullscreen-pause-only-active");
        if (assetsDir)
            a.push("--assets-dir", assetsDir);
        if (!d.engineParticles)
            a.push("--disable-particles");
        if (!d.engineParallax)
            a.push("--disable-parallax");
        if (!d.engineMouse)
            a.push("--disable-mouse");
        return a;
    }

    // Как показывать обои на экране:
    //   video — сам видеофайл через mpvpaper с облегчённым конвейером GPU
    //           (gpu-dumb-mode=yes, vd-lavc-dr=yes, ограниченный буфер demuxer в ОЗУ);
    //   scene / web — linux-wallpaperengine.
    function commandFor(screen, dir) {
        const d = Settings.data;
        const item = items.find(i => i.dir === dir);
        if (item && item.type === "video" && item.file) {
            // На NVIDIA hwdec=auto-safe поднимает CUDA-контекст (~250-350 МБ VRAM
            // на каждый монитор). Программный декодер с 2 потоками даёт 1-2% CPU
            // и экономит >500 МБ VRAM.
            const opts = [
                "loop",
                "hwdec=no",
                "vd-lavc-threads=2",
                "vo=gpu",
                "gpu-dumb-mode=yes",
                "scale=bilinear",
                "cscale=bilinear",
                "dscale=bilinear",
                "dither=no",
                "deband=no",
                "swapchain-depth=2",
                "cache=no",
                "keep-open=yes",
                "demuxer-max-bytes=8MiB",
                "demuxer-max-back-bytes=2MiB",
                "video-sync=display-desync"
            ];
            opts.push(d.engineSilent ? "no-audio" : "volume=" + d.engineVolume);
            if (d.engineScaling === "fill")
                opts.push("panscan=1.0");
            else if (d.engineScaling === "stretch")
                opts.push("keepaspect=no");
            const cmd = ["mpvpaper", "-l", "bottom"];
            if (d.enginePauseFullscreen)
                cmd.push("-p");
            cmd.push("-o", opts.join(" "), screen, item.file);
            return cmd;
        }
        // Параметры сцены (если меняли в настройках)
        const props = (d.engineProps ?? {})[dir] ?? {};
        const set = [];
        for (const k of Object.keys(props))
            set.push("--set-property", k + "=" + props[k]);
        return ["linux-wallpaperengine", ...baseArgs, ...set, "--scaling", d.engineScaling, "--screen-root", screen, "--bg", dir];
    }

    // Кадр из видеообоев — один раз на файл
    function extractFrame(item) {
        const out = frameDir + "/" + item.id + ".jpg";
        if (frames[item.dir] || extracting.includes(item.id))
            return;
        extracting = [...extracting, item.id];
        Quickshell.execDetached(["sh", "-c", `mkdir -p "$1"; [ -s "$2" ] || ffmpeg -loglevel error -y -ss 2 -i "$3" -frames:v 1 -q:v 2 "$2" || ffmpeg -loglevel error -y -i "$3" -frames:v 1 -q:v 2 "$2"`, "sh", frameDir, out, item.file]);
        frameWait.createObject(root, {
            dir: item.dir,
            path: out
        });
    }
    property var extracting: []
    onTargetsChanged: extractTimer.restart()
    onItemsChanged: extractTimer.restart()
    Timer {
        id: extractTimer
        interval: 100
        onTriggered: {
            for (const t of root.targets) {
                const item = root.items.find(i => i.dir === t.dir);
                if (item && item.type === "video" && item.file)
                    root.extractFrame(item);
            }
        }
    }

    // Ждём файл кадра (ffmpeg или linux-wallpaperengine пишут его не сразу)
    property Component frameWait: Component {
        Timer {
            id: waiter
            property string dir
            property string path
            property int tries: 0
            interval: 1500
            repeat: true
            running: true
            onTriggered: {
                tries++;
                checker.running = true;
            }
            property Process checker: Process {
                command: ["test", "-s", waiter.path]
                onExited: code => {
                    if (code === 0) {
                        root.setFrame(waiter.dir, waiter.path);
                        waiter.destroy();
                    } else if (waiter.tries > 20) {
                        waiter.destroy();
                    }
                }
            }
        }
    }

    function setProp(dir, name, value) {
        const all = Object.assign({}, Settings.data.engineProps);
        all[dir] = Object.assign({}, all[dir] ?? {}, {
            [name]: String(value)
        });
        Settings.data.engineProps = all;
    }
    function resetProps(dir) {
        const all = Object.assign({}, Settings.data.engineProps);
        delete all[dir];
        Settings.data.engineProps = all;
    }

    // Отдельный процесс на каждый монитор: смена обоев на одном экране не
    // перезапускает другой.
    Variants {
        model: root.scanned ? root.targets.map(t => JSON.stringify([t.screen, ...root.commandFor(t.screen, t.dir)])) : []

        Scope {
            id: inst
            required property string modelData
            readonly property var parts: JSON.parse(modelData)
            readonly property string bgDir: parts[parts.length - 1] ?? ""
            readonly property string itemId: bgDir.split("/").pop() || inst.parts[0]
            // Стабильное имя снимка по ID обоев: если кадр уже сохранён на диске,
            // не заставляем linux-wallpaperengine рендерить скриншот при каждом старте.
            readonly property string shot: parts[1] === "linux-wallpaperengine" ? root.frameDir + "/scene-" + itemId + ".png" : ""

            Component.onCompleted: {
                if (inst.shot) {
                    root.frameWait.createObject(root, {
                        dir: inst.bgDir,
                        path: inst.shot
                    });
                }
            }

            Process {
                id: proc
                running: true
                command: inst.shot && !root.frames[inst.bgDir]
                    ? [...inst.parts.slice(1), "--screenshot", inst.shot, "--screenshot-delay", "90"]
                    : inst.parts.slice(1)
                stderr: StdioCollector {
                    onStreamFinished: {
                        const t = text.trim().split("\n").filter(l => /error|fail|cannot|could not/i.test(l)).slice(-3).join("\n");
                        if (t)
                            root.lastError = inst.parts[0] + ": " + t;
                    }
                }
                onExited: code => {
                    if (code !== 0 && code !== 15 && code !== 143)
                        retry.restart();
                }
            }
            Timer {
                id: retry
                interval: 5000
                onTriggered: proc.running = true
            }
        }
    }
}
