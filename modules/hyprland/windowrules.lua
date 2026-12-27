-- Window rules wiki https://wiki.hypr.land/Configuring/Basics/Window-Rules/

-- Generic floating position
hl.window_rule({ match = { float = true }, center = true })

-- Picture-in-Picture
hl.window_rule({
    match             = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" },
    float             = true,
    keep_aspect_ratio = true,
    size              = { "max(monitor_w, monitor_h)*0.25", "min(monitor_w, monitor_h)*0.25" },
    pin               = true,
})

-- Gaming

-- Обновленный список (исправили класс Heroic на актуальный)
local gamingApps = "^(steam_app.*|gamescope|net\\.lutris\\.Lutris|heroic|com\\.usebottles\\.bottles)$"
local gamingWorkspace = 5

hl.window_rule({ match = { content = "game" }, workspace = gamingWorkspace })

hl.window_rule({
    match = { class = "^(net\\.lutris\\.Lutris|heroic|com\\.usebottles\\.bottles)$" },
    size = { "1200", "800" }
})

-- Отправляем игры/лаунчеры на 5 воркспейс и СРАЗУ делаем их плавающими
hl.window_rule({ 
    match = { class = gamingApps }, 
    workspace = gamingWorkspace,
    float = true,
    center = true
})

-- Точечные настройки окон Steam
hl.window_rule({ match = { class = "^(steam)$", title = "^(Friends List)$" }, float = true })
hl.window_rule({ match = { class = "^(steam)$", title = "^(Launching\\.{3})$" }, float = true, center = true, workspace = gamingWorkspace })

-- Оставляем это правило как подстраховку: 
-- всё остальное, что открывается (например, диалоговые окна или дочерние процессы), 
-- УЖЕ находясь на 5 воркспейсе, будет плавающим
hl.window_rule({
    match = { workspace = tostring(gamingWorkspace) },
    float = true,
    center = true
})

-- Apps
-- Убрано fullscreen_state = 0, чтобы остальные .exe файлы также могли открываться на весь экран
hl.window_rule({ match = { class = "^(.*\\.exe)$" }, float = true, monitor = PRIMARY_MONITOR, center = true })
hl.window_rule({ match = { class = "^(.*[Ll]auncher.*)$" }, float = true, monitor = PRIMARY_MONITOR })
hl.window_rule({ match = { class = "^(.*[Cc]alc.*)$" }, float = true, size = { "max(monitor_w, monitor_h)*0.17", "min(monitor_w, monitor_h)*0.43" } })
hl.window_rule({ match = { class = "^(org\\.kde\\.keditfiletype)$" }, float = true })
hl.window_rule({ match = { class = "^(org\\.kde\\.ark|org\\.gnome\\.FileRoller|engrampa|xarchiver)$" }, float = true, center = true, size = { "max(monitor_w, monitor_h)*0.40", "min(monitor_w, monitor_h)*0.40" } })
hl.window_rule({ match = { class = "^(.*satty.*)$", title = "^(Satty)$" }, min_size = { "max(monitor_w, monitor_h)*0.35", "min(monitor_w, monitor_h)*0.35" }, float = true })

-- Диалог выбора файлов оболочки (pixel-portal): плавающий, по центру
hl.window_rule({
    match = { class = "^(pixel-shell)$", title = "^(.* — выбор файла)$" },
    float = true,
    center = true,
    size = { "920", "620" }
})

-- Плавающее окно выбора экрана для стрима (портал xdg)
hl.window_rule({
    match = {
        title = "^(Select what to share)$"
    },
    float = true,
    center = true,
    size = { "400", "400" }
})

hl.window_rule({ 
    match = { 
        class = "^(org\\.telegram\\.desktop)$", 
        title = "^(Media viewer|Просмотр медиа)$" 
    }, 
    float = true, 
    center = true 
})

hl.window_rule({
    match = {
        class = "^([Gg]oogle-chrome)$",
        title = "^(Вход – Google Аккаунты.*)$"
    },
    float = true,
    center = true
})

-- Плавающие диалоговые окна и настройки Steam (всё, кроме главного окна)
hl.window_rule({ 
    match = { 
        class = "^(steam)$", 
        title = "negative:^(Steam)$" 
    }, 
    float = true, 
    center = true 
})

-- Float Utility Windows
local floatApps = {
    { class = "^(kvantummanager|qt[56]ct|nwg-look)$" },
    { class = "^(org\\.pulseaudio\\.pavucontrol|blueman-manager|nm-applet|nm-connection-editor)$" },
    { title = "^(Winetricks.*|Protontricks.*)$" },
}
for _, m in ipairs(floatApps) do hl.window_rule({ match = m, float = true }) end

-- Float Common Modals
local modalMatches = {
    { title = "^(Open|Authentication Required|Add Folder to Workspace|Choose Files|Save As|Confirm to replace files|File Operation Progress)$" },
    { initial_title = "^(Open File)$" },
    { class = "^([Xx]dg-desktop-portal-gtk)$" },
    { title = "^(File Upload|Choose wallpaper|Library)(.*)$" },
    { class = "^(.*dialog.*)$" },
    { title = "^(.*dialog.*)$" },
    { class = "^(hyprland-share-picker)$"},
}
for _, m in ipairs(modalMatches) do hl.window_rule({ match = m, float = true }) end

-- Kitty не должен открываться в монопольном maximize-режиме поверх ленты
hl.window_rule({
    match = { class = "^(kitty)$" },
    suppress_event = "maximize",
})

-- Нативная обработка кнопки «Свернуть» (−) в заголовках любых приложений (Antigravity,
-- Chrome, Telegram, Discord и т.д.): Hyprland 0.57 шлёт событие window.minimize,
-- а мы отправляем окно в special:minimized без переключения туда (обратно — клик в докбаре).
hl.on("window.minimize", function(w, minimized)
    local sel = nil
    if w ~= nil then
        local ok, addr = pcall(function() return w.address end)
        if ok and addr and tostring(addr) ~= "" then
            addr = tostring(addr)
            sel = addr:find("^0x") and ("address:" .. addr) or ("address:0x" .. addr)
        end
    end
    if minimized == false then
        local ok, ws = pcall(hl.get_active_workspace)
        local wsId = (ok and ws ~= nil and ws.id) or 1
        local args = { workspace = wsId }
        if sel then args.window = sel end
        hl.dispatch(hl.dsp.window.move(args))
    else
        local args = { workspace = "special:minimized", follow = false }
        if sel then args.window = sel end
        hl.dispatch(hl.dsp.window.move(args))
    end
end)

-- Fix some dragging issues with XWayland
hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },
    no_focus = true,
})

-- Жестко загоняем WinBoat (FreeRDP) в тайлинг, игнорируя его попытки задать размер
hl.window_rule({ match = { class = "^(xfreerdp)$" }, tile = true })
-- Добавляем специальное правило для отключения запросов размера от X11 (XWayland)
hl.window_rule({ 
    match = { class = "^(xfreerdp)$", xwayland = true }, 
    float = false, -- Принудительно отключаем плавающий режим
    fullscreen = false 
})

hl.window_rule({ match = { class = "^(winboat)$" }, tile = true })

hl.window_rule({
    match = { class = "^winboat-.*$" },
    opacity = "1.0 override 1.0 override 1.0 override",
})

hl.window_rule({
    match = { class = "^winboat-.*$", title = "^RemoteApp Marker Window$" },
    opacity = "0.0 override 0.0 override 0.0 override",
    no_blur = true,
    no_shadow = true,
})

-- «Настройки», «Диспетчер задач» и служебные окна оболочки (включая Архиватор) — плавающие по центру.
-- «Файлы» встают в раскладку, как обычное приложение.
hl.window_rule({ match = { class = "^(pixel-shell)$", title = "^(Настройки|Диспетчер задач|Обновление системы|Quick Share|Proton)$" }, float = true, center = true })
hl.window_rule({ match = { class = "^(pixel-shell)$", title = "^(Настройки)$" }, size = { "1180", "800" } })
hl.window_rule({ match = { class = "^(pixel-shell)$", title = "^(Диспетчер задач)$" }, size = { "1240", "800" } })
hl.window_rule({ match = { class = "^(pixel-shell)$", title = "^(Proton)$" }, size = { "1080", "760" } })
hl.window_rule({ match = { class = "^(pixel-shell)$", title = "^(Обновление системы)$" }, size = { "760", "640" } })
hl.window_rule({ match = { class = "^(pixel-shell)$", title = "^(Quick Share)$" }, size = { "460", "560" } })
hl.window_rule({ match = { class = "^(pixel-shell|pixel-files)$", title = "^(Свойства — .*)$" }, float = true, center = true, size = { "540", "680" } })
hl.window_rule({ match = { class = "^(pixel-shell|pixel-files)$", title = "^(Архив — .*)$" }, float = true, center = true, size = { "860", "640" } })

-- Autostart Apps to Monitor 2
hl.window_rule({ match = { class = "^(discord)$" }, workspace = "6" })
hl.window_rule({ match = { class = "^(org\\.telegram\\.desktop)$" }, workspace = "7" })
hl.window_rule({ match = { class = "^(com\\.pocoguy\\.Muse|youtube-music-desktop-app)$" }, workspace = "8" })
hl.window_rule({ match = { class = "^(steam)$" }, workspace = "9" })

-- Мониторинг (btop) — выезжающий воркспейс special:monitor.
hl.workspace_rule({
    workspace = "special:monitor",
    layout    = "dwindle",
})
hl.window_rule({
    match     = { class = "^(btop-monitor)$" },
    workspace = "special:monitor",
    opacity   = "0.85 override 0.85 override 1.0 override",
})
-- Не размываем весь экран при открытом special-воркспейсе, иначе пустой
-- special:monitor или special:minimized превращает весь рабочий стол в мыло.
hl.config({
    decoration = {
        dim_special = 0.0,
        blur = { special = false },
    },
})
