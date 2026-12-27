pragma Singleton

// Цвета из обоев. matugen пересчитывает схему при смене обоев, палитры
// или светлой/тёмной темы и раскладывает шаблоны: colors.json оболочки,
// GTK3/GTK4, kitty, рамки окон Hyprland. После — пинаем тех, кто не
// следит за файлами сам.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services

Singleton {
    id: root

    readonly property bool busy: matugen.running
    readonly property string mode: Settings.data.darkMode ? "dark" : "light"

    readonly property var schemes: [
        {
            value: "scheme-tonal-spot",
            label: "Тональная"
        },
        {
            value: "scheme-vibrant",
            label: "Яркая"
        },
        {
            value: "scheme-expressive",
            label: "Выразительная"
        },
        {
            value: "scheme-fruit-salad",
            label: "Фруктовая"
        },
        {
            value: "scheme-rainbow",
            label: "Радуга"
        },
        {
            value: "scheme-content",
            label: "По содержимому"
        },
        {
            value: "scheme-neutral",
            label: "Нейтральная"
        },
        {
            value: "scheme-monochrome",
            label: "Монохром"
        }
    ]
    readonly property var presets: ["#4285f4", "#1e8e3e", "#f9ab00", "#d93025", "#a142f4", "#e8710a", "#12b5cb", "#e52592", "#5f6368"]

    readonly property string themeSignature: {
        const d = Settings.data;
        return JSON.stringify({
            img: Wallpapers.image,
            colorSource: d.colorSource,
            presetColor: d.presetColor,
            schemeType: d.schemeType,
            mode: root.mode,
            themeApps: d.themeApps,
            font: d.uiFont || Nix.uiFont,
            fontWeight: d.uiFontWeight || Nix.uiFontStyle,
            fontSize: d.uiFontSize || Nix.uiFontSize,
            screenWallpapers: d.screenWallpapers,
            wallpaperType: d.wallpaperType,
            engineWallpaper: d.engineWallpaper,
            engineScaling: d.engineScaling || "fill"
        });
    }

    FileView {
        id: sigFile
        path: Settings.stateDir + "/theme.sig"
        printErrors: false
        atomicWrites: true
        blockLoading: true
    }
    FileView {
        id: colorsCheckFile
        path: Settings.stateDir + "/colors.json"
        printErrors: false
        blockLoading: true
    }

    function regenerate() {
        debounce.restart();
    }
    function regenerateIfChanged() {
        if (!Settings.loaded)
            return;
        const hasColors = colorsCheckFile.text().trim().length > 2;
        if (hasColors && sigFile.text().trim() === root.themeSignature)
            return;
        debounce.restart();
    }

    Connections {
        target: Settings.data
        function onWallpaperChanged() {
            root.regenerate();
        }
        function onWallpaperTypeChanged() {
            root.regenerate();
        }
        function onScreenWallpapersChanged() {
            root.regenerate();
        }
        function onEnginePreviewChanged() {
            root.regenerate();
        }
        function onColorSourceChanged() {
            root.regenerate();
        }
        function onPresetColorChanged() {
            root.regenerate();
        }
        function onSchemeTypeChanged() {
            root.regenerate();
        }
        function onDarkModeChanged() {
            root.regenerate();
        }
        function onThemeAppsChanged() {
            root.regenerate();
        }
    }

    // Появился настоящий кадр живых обоев — палитра по нему точнее
    Connections {
        target: WallpaperEngine
        function onFramesChanged() {
            root.regenerateIfChanged();
        }
    }

    Connections {
        target: Settings
        function onLoadedChanged() {
            if (Settings.loaded)
                root.regenerateIfChanged();
        }
    }

    Timer {
        id: debounce
        interval: 300
        onTriggered: {
            if (matugen.running) {
                restart();
                return;
            }
            const d = Settings.data;
            const config = d.themeApps ? Nix.matugenConfig : Nix.matugenShellConfig;
            const img = Wallpapers.image;
            const useImage = d.colorSource === "wallpaper" && img !== "";
            const src = useImage ? ["image", img, "--source-color-index", "0"] : ["color", "hex", d.presetColor];
            matugen.command = [Nix.matugen, ...src, "-c", config, "-t", d.schemeType, "-m", root.mode, "-q", "--fallback-color", d.presetColor];
            matugen.running = true;
        }
    }

    Process {
        id: matugen
        stderr: StdioCollector {
            onStreamFinished: if (text.trim())
                console.warn("matugen:", text.trim())
        }
        onExited: code => {
            if (code !== 0) {
                console.warn("matugen завершился с кодом", code);
                return;
            }
            sigFile.setText(root.themeSignature);
            const dark = Settings.data.darkMode;
            const img = Wallpapers.image;
            // Собираем обои и команды живых обоев для каждого монитора отдельно
            const screenWalls = {};
            const copyPairs = [];
            for (const s of Quickshell.screens) {
                const sImg = Wallpapers.imageFor(s.name);
                if (sImg) {
                    const dst = "/var/cache/pixel-greeter/wall-" + s.name.replace(/[^A-Za-z0-9._-]/g, "_");
                    screenWalls[s.name] = dst;
                    copyPairs.push(sImg + "\t" + dst);
                }
            }
            const liveSpecs = {};
            if (WallpaperEngine.scanned) {
                for (const t of WallpaperEngine.targets) {
                    const item = WallpaperEngine.items.find(i => i.dir === t.dir);
                    if (item && item.type === "video" && item.file) {
                        liveSpecs[t.screen] = {
                            kind: "video",
                            file: item.file,
                            scaling: Settings.data.engineScaling || "fill"
                        };
                    } else if (t.dir) {
                        liveSpecs[t.screen] = {
                            kind: "scene",
                            dir: t.dir,
                            assetsDir: WallpaperEngine.assetsDir || "",
                            scaling: Settings.data.engineScaling || "fill"
                        };
                    }
                }
            }
            const metaJson = JSON.stringify({
                dark: dark,
                font: Settings.data.uiFont || Nix.uiFont,
                fontWeightName: Settings.data.uiFontWeight || Nix.uiFontStyle,
                fontSize: Settings.data.uiFontSize || Nix.uiFontSize,
                wallpaper: img ? "/var/cache/pixel-greeter/wallpaper" : "",
                screenWallpapers: screenWalls,
                live: liveSpecs
            });
            // Синхронизируем палитру и обои каждого экрана в /var/cache/pixel-greeter атомарно
            Quickshell.execDetached(["sh", "-c", `
                if [ -w /var/cache/pixel-greeter ]; then
                    if [ -f "$4/colors.json" ]; then
                        cp -f -- "$4/colors.json" /var/cache/pixel-greeter/colors.json.tmp &&
                        chmod 644 /var/cache/pixel-greeter/colors.json.tmp &&
                        mv -f /var/cache/pixel-greeter/colors.json.tmp /var/cache/pixel-greeter/colors.json
                    fi
                    if [ -n "$1" ] && [ -f "$1" ]; then
                        cp -f -- "$1" /var/cache/pixel-greeter/wallpaper.tmp &&
                        chmod 644 /var/cache/pixel-greeter/wallpaper.tmp &&
                        mv -f /var/cache/pixel-greeter/wallpaper.tmp /var/cache/pixel-greeter/wallpaper
                    fi
                    printf '%s\\n' "$3" | while IFS='	' read -r src dst; do
                        if [ -n "$src" ] && [ -f "$src" ]; then
                            cp -f -- "$src" "$dst.tmp" &&
                            chmod 644 "$dst.tmp" &&
                            mv -f "$dst.tmp" "$dst"
                        fi
                    done
                    printf '%s\\n' "$2" > /var/cache/pixel-greeter/meta.json.tmp &&
                    chmod 644 /var/cache/pixel-greeter/meta.json.tmp &&
                    mv -f /var/cache/pixel-greeter/meta.json.tmp /var/cache/pixel-greeter/meta.json
                fi
            `, "sh", img, metaJson, copyPairs.join("\n"), Settings.stateDir]);

            if (!Settings.data.themeApps)
                return;
            Quickshell.execDetached(["sh", "-c", `
                gsettings set org.gnome.desktop.interface color-scheme '${dark ? "prefer-dark" : "prefer-light"}'
                gsettings set org.gnome.desktop.interface gtk-theme '${dark ? "adw-gtk3-dark" : "adw-gtk3"}'
                pkill -USR1 -x kitty || true
                f="${Settings.hyprDir}/colors.lua"
                [ -f "$f" ] && hyprctl eval "$(cat "$f")" >/dev/null || true
            `]);
        }
    }

    // Иконки: GTK (settings.ini + gsettings) и сама оболочка через Qt.
    function setIconTheme(name) {
        Settings.data.iconTheme = name;
        Quickshell.execDetached(["sh", "-c", `
            name="$1"; cfg="$2"; state="$3"
            gsettings set org.gnome.desktop.interface icon-theme "$name"
            for f in "$cfg/gtk-3.0/settings.ini" "$cfg/gtk-4.0/settings.ini"; do
                mkdir -p "$(dirname "$f")"
                [ -e "$f" ] || printf '[Settings]\\n' > "$f"
                [ -w "$f" ] || continue
                awk -v val="$name" '
                    BEGIN { found = 0; in_sec = 0 }
                    /^\\[Settings\\]/ { in_sec = 1; print; next }
                    /^\\[/ { if (in_sec && !found) { print "gtk-icon-theme-name=" val; found = 1 } in_sec = 0; print; next }
                    in_sec && /^gtk-icon-theme-name=/ { print "gtk-icon-theme-name=" val; found = 1; next }
                    { print }
                    END {
                        if (!in_sec && !found) print "[Settings]"
                        if (!found) print "gtk-icon-theme-name=" val
                    }
                ' "$f" > "$f.tmp" && mv -f "$f.tmp" "$f"
            done
            # Значки самой оболочки (Qt) берутся при запуске — перезапускаем её.
            printf 'QS_ICON_THEME=%s\\n' "$name" > "$state/env"
            sleep 0.5
            systemctl --user restart pixel-shell
        `, "sh", name, Settings.configDir, Settings.stateDir]);
    }
}
