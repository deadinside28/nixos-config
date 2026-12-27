local mainMod = "SUPER"

---------------------------
---- WINDOW MANAGEMENT ----
---------------------------

-- Window manipulation
hl.bind(mainMod .. " + Escape",      hl.dsp.exec_cmd("hyprctl kill"))
hl.bind(mainMod .. " + Q",           hl.dsp.window.close())
hl.bind(mainMod .. " + ALT + Space", hl.dsp.window.float({ action = "toggle" }))
-- Режим окон текущего стола: Лента → Мозаика → Главное окно → Смешанный → Плавающие
hl.bind(mainMod .. " + SHIFT + Space", hl.dsp.exec_cmd("pixel-shell windows cycle"))
-- KDE-подобные действия для плавающих окон: прижатие к половине экрана, сворачивание, поверх всех
local function snapHalf(side)
    return function()
        local m = hl.get_active_monitor()
        if not m then return end
        local scale = (m.scale and m.scale > 0) and m.scale or 1
        local mw = math.floor((m.width or 1920) / scale)
        local mh = math.floor((m.height or 1080) / scale)
        local mx = m.x or 0
        local my = m.y or 0
        local x = side == "right" and math.floor(mx + mw * 0.5) or (mx + 12)
        local y = my + 12
        local w = math.floor(mw * 0.49)
        local h = math.floor(mh * 0.94)
        hl.dispatch(hl.dsp.window.move({ x = x, y = y, exact = true }))
        hl.dispatch(hl.dsp.window.resize({ x = w, y = h, exact = true }))
    end
end
hl.bind(mainMod .. " + ALT + Left",  snapHalf("left"))
hl.bind(mainMod .. " + ALT + Right", snapHalf("right"))
hl.bind(mainMod .. " + ALT + Up",    hl.dsp.window.fullscreen({ mode = 1 }))
hl.bind(mainMod .. " + ALT + Down",  hl.dsp.window.move({ workspace = "special:minimized", follow = false }))
hl.bind(mainMod .. " + ALT + P",     hl.dsp.window.pin())
hl.bind(mainMod .. " + D",           hl.dsp.window.fullscreen({ mode = 1 }))
hl.bind(mainMod .. " + F",           hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + J",           hl.dsp.layout("togglesplit"))

-- Change focus
hl.bind(mainMod .. " + Left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + Right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + Up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + Down",  hl.dsp.focus({ direction = "down" }))
hl.bind("ALT + Tab",           hl.dsp.window.cycle_next())

-- Move active window around workspaces & monitors
hl.bind(mainMod .. " + SHIFT + Up",                   hl.dsp.window.move({ direction = "up" }))
hl.bind(mainMod .. " + SHIFT + Right",                hl.dsp.window.move({ direction = "right" }))
hl.bind(mainMod .. " + SHIFT + Left",                 hl.dsp.window.move({ direction = "left" }))
hl.bind(mainMod .. " + SHIFT + Down",                 hl.dsp.window.move({ direction = "down" }))

-- Воркспейсы
hl.bind(mainMod .. " + CONTROL + SHIFT + Right",      hl.dsp.window.move({ workspace = "r+1" }))
hl.bind(mainMod .. " + CONTROL + SHIFT + Left",       hl.dsp.window.move({ workspace = "r-1" }))
hl.bind(mainMod .. " + CONTROL + SHIFT + mouse_up",   hl.dsp.window.move({ workspace = "r+1" }))
hl.bind(mainMod .. " + CONTROL + SHIFT + mouse_down", hl.dsp.window.move({ workspace = "r-1" }))

-- Перемещение активного окна на воркспейсы основного монитора (1-4 и Gaming)
hl.bind(mainMod .. " + SHIFT + 1", hl.dsp.window.move({ workspace = 1 }))
hl.bind(mainMod .. " + SHIFT + 2", hl.dsp.window.move({ workspace = 2 }))
hl.bind(mainMod .. " + SHIFT + 3", hl.dsp.window.move({ workspace = 3 }))
hl.bind(mainMod .. " + SHIFT + 4", hl.dsp.window.move({ workspace = 4 }))
hl.bind(mainMod .. " + SHIFT + G", hl.dsp.window.move({ workspace = 5 }))

-- Перемещение активного окна на воркспейсы второго монитора (6-9 на F1-F4)
hl.bind(mainMod .. " + SHIFT + F1", hl.dsp.window.move({ workspace = 6 }))
hl.bind(mainMod .. " + SHIFT + F2", hl.dsp.window.move({ workspace = 7 }))
hl.bind(mainMod .. " + SHIFT + F3", hl.dsp.window.move({ workspace = 8 }))
hl.bind(mainMod .. " + SHIFT + F4", hl.dsp.window.move({ workspace = 9 }))

hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-------------------
---- UTILITIES ----
-------------------

-- Screen Capture
-- Скриншот выделенной области (Win + Shift + S)
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("pixel-screenshot area"))

-- Скриншот всего экрана (Win + Shift + A)
hl.bind(mainMod .. " + SHIFT + A", hl.dsp.exec_cmd("pixel-screenshot full"))

-- Скриншот активного окна (Win + Shift + D)
hl.bind(mainMod .. " + SHIFT + D", hl.dsp.exec_cmd("pixel-screenshot window"))

-- Обвести и найти (Win + A) и перевод экрана (Win + Shift + T), как на Pixel
hl.bind(mainMod .. " + A", hl.dsp.exec_cmd("pixel-shell lens search"))
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd("pixel-shell lens translate"))

-- Запись экрана: панель «что записывать» (Alt + F9; если запись идёт — стоп)
hl.bind("ALT + F9", hl.dsp.exec_cmd("pixel-shell record toggle"))

-- Запись экрана сразу, с прошлым выбором (Alt + F10; повторно — стоп)
hl.bind("ALT + F10", hl.dsp.exec_cmd("pixel-record"))

------------------
---- LAUNCHER ----
------------------

-- Application Launchers
hl.bind(mainMod .. " + grave", hl.dsp.exec_cmd("pixel-shell cheatsheet toggle"))
hl.bind(mainMod .. " + space", hl.dsp.exec_cmd("pixel-shell launcher toggle"))
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("pixel-shell clipboard toggle"))
-- Диспетчер задач Pixel Shell в стиле MD3E (Ctrl + Shift + Escape и Win + Shift + Escape)
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd("pixel-shell taskmanager toggle"))
hl.bind(mainMod .. " + SHIFT + Escape", hl.dsp.exec_cmd("pixel-shell taskmanager toggle"))
-- Мониторинг (btop): выезжающий воркспейс special:monitor (Win + M).
-- Если btop ещё не запущен — запускаем его и сразу открываем special:monitor.
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("sh -c '(pgrep -f \"[c]lass btop-monitor\" >/dev/null || kitty --class btop-monitor -o font_size=12 btop &) ; hyprctl dispatch '\''hl.dsp.workspace.toggle_special(\"monitor\")'\'''"))
hl.bind(mainMod .. " + S", hl.dsp.exec_cmd("pixel-shell settings toggle"))
hl.bind(mainMod .. " + N", hl.dsp.exec_cmd("pixel-shell quicksettings toggle"))
hl.bind(mainMod .. " + Y", hl.dsp.exec_cmd("pixel-shell settings open style"))
hl.bind(mainMod .. " + TAB", hl.dsp.exec_cmd("pixel-shell overview toggle"))
hl.bind(mainMod .. " + SHIFT + Q", hl.dsp.exec_cmd("pixel-shell power toggle"))

-- Security
hl.bind(mainMod .. " + ALT + L", hl.dsp.exec_cmd("pixel-shell lock lock"))

-- Звук и медиа (индикатор громкости покажет оболочка)
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 2%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 2%-"), { locked = true, repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("pixel-shell media toggle"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("pixel-shell media toggle"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("pixel-shell media next"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("pixel-shell media previous"), { locked = true })

-- Brightness Controls
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("pixel-shell brightness up"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("pixel-shell brightness down"), { locked = true, repeating = true })

-- Запуск приложений
hl.bind(mainMod .. " + W", hl.dsp.exec_cmd("google-chrome-stable"))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("pixel-shell files open"))
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd("kitty"))
hl.bind(mainMod .. " + C", hl.dsp.exec_cmd("zeditor"))

-------------------------------
---- WORKSPACES & MONITORS ----
-------------------------------

-- Переключение воркспейсов на основном мониторе (1-4)
hl.bind(mainMod .. " + 1", hl.dsp.focus({ workspace = 1 }))
hl.bind(mainMod .. " + 2", hl.dsp.focus({ workspace = 2 }))
hl.bind(mainMod .. " + 3", hl.dsp.focus({ workspace = 3 }))
hl.bind(mainMod .. " + 4", hl.dsp.focus({ workspace = 4 }))
hl.bind(mainMod .. " + G", hl.dsp.focus({ workspace = 5 }))

-- Переключение воркспейсов на втором мониторе (6-9 на F1-F4)
hl.bind(mainMod .. " + F1", hl.dsp.focus({ workspace = 6 }))
hl.bind(mainMod .. " + F2", hl.dsp.focus({ workspace = 7 }))
hl.bind(mainMod .. " + F3", hl.dsp.focus({ workspace = 8 }))
hl.bind(mainMod .. " + F4", hl.dsp.focus({ workspace = 9 }))

-- Move to adjacent workspaces and next empty on a given monitor
hl.bind(mainMod .. " + CONTROL + Right",       hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + CONTROL + Left",        hl.dsp.focus({ workspace = "m-1" }))
hl.bind(mainMod .. " + CONTROL + Down",        hl.dsp.focus({ workspace = "emptym" }))

-- Scroll through existing workspaces & monitors
hl.bind(mainMod .. " + mouse_down",           hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + mouse_up",             hl.dsp.focus({ workspace = "m-1" }))
hl.bind(mainMod .. " + CONTROL + mouse_up",   hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + CONTROL + mouse_down", hl.dsp.focus({ workspace = "m-1" }))
