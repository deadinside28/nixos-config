local SUPER = "SUPER"

-- Файлы, которые пишет оболочка (Настройки → …), лежат в hypr/shell/.
-- На первом запуске их ещё нет — тогда просто остаются значения отсюда.
local function shell(name)
    local ok, err = pcall(require, "shell." .. name)
    if not ok and not tostring(err):find("not found") then
        print("hypr/shell/" .. name .. ".lua: " .. tostring(err))
    end
end

hl.on("hyprland.start", function()
    -- Сначала передаём окружение Wayland, затем перезапускаем службы сессии
    -- (restart нужен, чтобы после краша и авто-перезапуска через start-hyprland
    -- сервисы с PartOf=hyprland-session.target гарантированно поднялись заново).
    hl.exec_cmd([[sh -c 'dbus-update-activation-environment --systemd --all && systemctl --user restart hyprland-session.target']])
    -- Курсор: тема и размер приходят из сессии (flake.nix → appearance).
    hl.exec_cmd([[sh -c 'hyprctl setcursor "$XCURSOR_THEME" "$XCURSOR_SIZE"']])
end)

hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("HYPRCURSOR_THEME", os.getenv("XCURSOR_THEME") or "Adwaita")
hl.env("HYPRCURSOR_SIZE", os.getenv("XCURSOR_SIZE") or "24")

-- Мониторы и воркспейсы этой машины: MONITOR1.., PRIMARY_MONITOR и
-- правила воркспейсов. hypr/host.lua генерируется из hosts/<хост>/host.nix.
require("host")

hl.config({
    input = {
        kb_layout = "us,ru",
        kb_options = "grp:alt_shift_toggle",
    },
    general = {
        layout = "scrolling",
        gaps_in = 4,
        gaps_out = 8,
        border_size = 2,
        col = {
            active_border = "rgba(adc6ffff)",
            inactive_border = "rgba(44474faa)",
        },
    },
    misc = {
        disable_hyprland_logo = true,
        force_default_wallpaper = 0,
    },
    debug = {
        vfr = true, -- Динамическая частота кадров: не нагружает ГПУ, когда кадр не менялся
    },
    cursor = {
        -- Аппаратный курсор нужен для direct scanout (0% нагрузки Hyprland в полноэкранных играх).
        -- Если на NVIDIA курсор начнёт пропадать — вернуть no_hardware_cursors = 1.
        no_hardware_cursors = 0,
        use_cpu_buffer = 2,
    },
    render = {
        -- Не переключать монитор в HDR / wide-gamut автоматически при полноэкранном видео.
        cm_auto_hdr = 0,
        -- Отключено: на NVIDIA direct_scanout вызывает мерцание в полноэкранных играх и эмуляторах
        -- (пропадающее только при появлении любого overlay-слоя поверх игры).
        direct_scanout = 0,
    },
    decoration = {
        rounding = 16,
        rounding_power = 2.4,
        shadow = {
            enabled = true,
            range = 16,
            render_power = 3,
            offset = "0 4",
        },
        blur = {
            enabled = true,
            size = 6,
            passes = 2,
            new_optimizations = false,
            ignore_opacity = true,
            popups = false,
            special = false,
            noise = 0.0117,
            contrast = 0.8916,
            brightness = 1.0,
            vibrancy = 0.2,
        }
    }
})

hl.window_rule({
    match = {
        class = "^(com\\.google\\.Chrome|google-chrome|mpv|io\\.mpv\\.Mpv|io\\.github\\.celluloid_player\\.Celluloid)$"
    },
    monitor = PRIMARY_MONITOR,
    no_vrr = true
})

require("binds")
require("windowrules")

-- Настройки из оболочки — после своих, чтобы перекрывать их:
shell("colors")   -- рамки окон в цветах обоев (matugen)
shell("look")     -- отступы, скругления, рамка, размытие, прозрачность
shell("input")    -- раскладки, повтор клавиш, мышь
shell("monitors") -- разрешение, частота, масштаб, расположение
shell("tiling")   -- раскладка окон и поведение фокуса
shell("modes")    -- режимы окон: плавающие, смешанный, свой режим стола
shell("rules")    -- свои правила окон (после режимов — перекрывают их)
shell("binds")    -- свои бинды и отключённые стандартные

-- Анимации Material 3 Expressive
shell("animations")

-- Панели, лаунчер, уведомления и OSD оболочка анимирует САМА, своими
-- M3-анимациями.
hl.layer_rule({ match = { namespace = "^(quickshell)$" }, no_anim = true, blur = true, ignore_alpha = 0.15 })
hl.layer_rule({ match = { namespace = "^pixel-shell:.*" }, no_anim = true })
-- Скриншоты (slurp, hyprpicker): просто затемнение экрана без выезжающей анимации слоёв
hl.layer_rule({ match = { namespace = "^(selection|slurp|hyprpicker)$" }, no_anim = true })
-- Живые обои (mpvpaper, linux-wallpaperengine) появляются без затухания
hl.layer_rule({ match = { namespace = "^(mpvpaper|linux-wallpaperengine.*|wallpaperengine.*)$" }, no_anim = true })
-- Матовое стекло только под единым хостом (рамка экрана + подложка панели задач +
-- выезжающие меню + уведомления) в слое Top. Иконки Taskbar живут выше в слое
-- Overlay без собственного блюра, а полоски dnd-spring не размывают фон.
hl.layer_rule({
    match = { namespace = "^pixel-shell:host$" },
    blur = true,
    ignore_alpha = 0.35,
})
