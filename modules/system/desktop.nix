# Hyprland, дисплейный менеджер, порталы, шрифты. Сама оболочка — modules/shell.
{
  pkgs,
  lib,
  username,
  host,
  appearance,
  config,
  ...
}: let
  hypr = config.programs.hyprland.package;
  recover = pkgs.writeShellScript "pixel-hypr-recover" ''
    compositor=${hypr}/bin/Hyprland
    ${builtins.readFile ../hyprland/recover.sh}
  '';
  startHyprland = pkgs.writeShellScript "pixel-start-hyprland" ''
    exec ${hypr}/bin/start-hyprland --path ${recover}
  '';

  md3e = pkgs.callPackage ../shell/md3e/package.nix {};
  greeterHyprMonitors = lib.concatStringsSep "\n" (map (m: let
    mode = m.mode or null;
  in
    if mode == null
    then ''hl.monitor({ output = "${m.name}", mode = "preferred", position = "auto", scale = "auto" })''
    else ''hl.monitor({ output = "${m.name}", mode = "${mode.mode}", position = "${mode.position}", scale = "${toString mode.scale}" })'')
  host.monitors);
  greeterRun = pkgs.writeShellScript "pixel-greeter-run" ''
    ${lib.getExe pkgs.quickshell} -p ${../shell/greeter/shell.qml}
    ${hypr}/bin/hyprctl dispatch 'hl.dsp.exit()'
  '';
  # Hyprland 0.57+ использует Lua-конфиг (не старый Hyprlang)
  greeterHyprConf = pkgs.writeText "pixel-greeter-hyprland.lua" ''
    ${greeterHyprMonitors}

    hl.config({
      input = {
        kb_layout = "us,ru",
        kb_options = "grp:alt_shift_toggle",
      },
      misc = {
        disable_hyprland_logo = true,
        force_default_wallpaper = 0,
        disable_splash_rendering = true,
      },
      decoration = {
        blur = {
          enabled = true,
          size = 10,
          passes = 3,
          new_optimizations = true,
          ignore_opacity = true,
        },
      },
      animations = {
        enabled = false,
      },
    })

    -- Размытие живых обоев (mpvpaper / linux-wallpaperengine) под окном гритера
    hl.layer_rule({
      match = { namespace = "^pixel-greeter$" },
      blur = true,
      ignore_alpha = 0,
    })

    -- Нужен хотя бы один бинд, иначе Hyprland включает emergency mode
    hl.bind("SUPER + M", hl.dsp.exit())

    hl.on("hyprland.start", function()
      hl.exec_cmd("${greeterRun}")
    end)
  '';
  greeterBinPath = lib.makeBinPath (with pkgs; [
    coreutils
    mpvpaper
    linux-wallpaperengine
  ]);
  startGreeter = pkgs.writeShellScript "pixel-greeter-session" ''
    export PATH="${greeterBinPath}:$PATH"
    export QT_QPA_PLATFORM=wayland
    # Не будим xdg-desktop-portal / pipewire / gvfs под пользователем greeter:
    # иначе на выходе из гритера падает xdg-desktop-portal-hyprland (coredump) и тормозит вход.
    unset QT_QPA_PLATFORMTHEME GDK_DEBUG
    export QSG_RHI_BACKEND=vulkan
    export MANGOHUD=0
    export DISABLE_MANGOHUD=1
    export QML_IMPORT_PATH="${md3e}/${md3e.qmlPath}"
    export QML_DISK_CACHE=aot,qmlc
    export XDG_CACHE_HOME=/var/cache/pixel-greeter/cache
    export mesa_glthread=false
    export GALLIUM_THREAD=0
    export XCURSOR_THEME="${appearance.cursorTheme}"
    export XCURSOR_SIZE="${toString appearance.cursorSize}"
    export PIXEL_GREETER_USER="${username}"
    export PIXEL_GREETER_PRIMARY="${lib.optionalString (host.monitors != []) (builtins.head host.monitors).name}"
    export PIXEL_GREETER_CMD="${startHyprland}"
    exec ${hypr}/bin/Hyprland --config ${greeterHyprConf}
  '';

  # Чей диалог выбора файлов: gtk — хостовый GTK, pixel — свой диалог
  # оболочки (pixel-portal), «Настройки → Система». pixel без оболочки сам
  # передаёт запрос GTK, так что диалог не пропадает.
  pixelChooser = config.pixel.system.desktop.fileChooser == "pixel";
  chooser =
    if pixelChooser
    then ["pixel" "gtk"]
    else ["gtk"];
  pixel-portal = pkgs.callPackage ../shell/portal/package.nix {inherit username;};
  # Тема Qt «hyprland» = gtk3: с ней xdgdesktopportal берёт оформление у
  # GTK, а файловые диалоги отдаёт порталу (modules/shell/qt-portal-theme)
  qt-hyprland-theme = pkgs.callPackage ../shell/qt-portal-theme/package.nix {};
in {
  programs.hyprland.enable = true;
  programs.dconf.enable = true;

  # Эти переменные раздаёт pam_env при входе в сессию, то есть они достаются
  # вообще всему: грайтеру, systemd --user, Hyprland и всем его детям.
  # Раньше часть из них жила в hyprland.lua и до не-Hyprland процессов
  # не доходила.
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1"; # Electron-приложения на Wayland
    # Путь к кодекам, чтобы Nautilus и другие программы их видели
    GST_PLUGIN_SYSTEM_PATH_1_0 = "/run/current-system/sw/lib/gstreamer-1.0";

    # Qt-приложения (включая саму оболочку на Quickshell) ходят за шрифтом,
    # иконками и палитрой в GTK. Плагин qgtk3 в nixpkgs собирается всегда,
    # ставить qt6ct не нужно.
    #
    # Файловый диалог qgtk3 рисует у себя в процессе, мимо портала. Поэтому
    # со своим диалогом оболочки тема — xdgdesktopportal: диалоги идут в
    # портал, а оформление она берёт у базовой темы рабочего стола
    # «hyprland», которую даёт плагин qt-hyprland-theme (= gtk3).
    QT_QPA_PLATFORMTHEME =
      if pixelChooser
      then "xdgdesktopportal"
      else "gtk3";
    QT_PLUGIN_PATH = lib.mkIf pixelChooser "${qt-hyprland-theme}/lib/qt-6/plugins";

    XCURSOR_THEME = appearance.cursorTheme;
    XCURSOR_SIZE = toString appearance.cursorSize;

    # GTK4 вне песочницы по умолчанию рисует свой диалог выбора файлов,
    # а не идёт в портал. Этот флаг заставляет его идти в портал — и там
    # его встречает тот же GTK-диалог, что и у всех остальных.
    GDK_DEBUG = "portals";
  };

  # Вход и выход: greetd с графическим MD3E-гритером Pixel Greeter
  # (Quickshell + Pixel.MD3E поверх минимального Hyprland, без TTY и tuigreet).
  # Заодно при вводе пароля на входе автоматически разблокируется gnome-keyring.
  services.greetd = {
    enable = true;
    useTextGreeter = false;
    settings = {
      default_session = {
        command = toString startGreeter;
        user = "greeter";
      };
    };
  };

  # Стартуем greetd сразу, не дожидаясь plymouth-quit-wait (убирает 5–7 с чёрного экрана).
  # Вывод уводим в journal, чтобы текст не просвечивал на VT1.
  systemd.services.greetd = {
    after = ["systemd-user-sessions.service" "plymouth-start.service"];
    serviceConfig = {
      StandardOutput = "journal";
      StandardError = "journal";
    };
  };

  # Общий кеш палитры (colors.json), обоев по мониторам и QML-кеша для экрана входа:
  # пишет пользователь из Pixel Shell (Theming.qml), читает greeter.
  systemd.tmpfiles.rules = [
    "d /var/cache/pixel-greeter 0755 ${username} users -"
    "d /var/cache/pixel-greeter/cache 0755 greeter greeter -"
  ];

  # Оболочке нужны: шрифт значков Material Symbols, ночной режим,
  # яркость и редактор соединений для «Настроек».
  # Яркость внешних мониторов по DDC/CI (ddcutil): доступ к /dev/i2c-*
  # для группы i2c, пользователь в ней (users.nix).
  hardware.i2c.enable = true;

  environment.systemPackages = with pkgs; [
    ddcutil
    gtk3 # gtk-launch — запуск приложений из своих биндов
    hyprsunset
    brightnessctl
    xdg-utils
  ];

  # ЕДИНЫЙ ДИАЛОГ ВЫБОРА ФАЙЛОВ.
  # Цель — чтобы любое приложение, как бы оно ни было установлено, показывало
  # одно и то же окно: GTK-диалог хоста в цветах обоев. Туда ведут три дороги:
  #   - нативные GTK3 и Qt (через qgtk3) рисуют его сами, у себя в процессе;
  #   - всё остальное (Flatpak, cpak, AppImage, GTK4, Chrome/Electron)
  #     приходит в портал FileChooser, и портал отдаёт его бэкенду gtk.
  # Поэтому FileChooser здесь прибит к gtk явно.
  xdg.portal = {
    enable = true;
    xdgOpenUsePortal = true;
    config = {
      # Для XDG_CURRENT_DESKTOP=Hyprland портал читает hyprland-portals.conf,
      # и пакет xdg-desktop-portal-hyprland приносит свой такой файл. Он
      # перебивает common, поэтому маршруты нужно писать именно сюда:
      # файл из /etc/xdg побеждает файл из пакета.
      hyprland = {
        default = ["hyprland" "gtk"];
        "org.freedesktop.impl.portal.FileChooser" = chooser;
        "org.freedesktop.impl.portal.ScreenCast" = ["hyprland"];
        "org.freedesktop.impl.portal.Screenshot" = ["hyprland"];
      };
      # Запасной вариант для сессий с другим XDG_CURRENT_DESKTOP.
      common = {
        default = ["gtk"];
        "org.freedesktop.impl.portal.FileChooser" = chooser;
        "org.freedesktop.impl.portal.ScreenCast" = ["hyprland"];
        "org.freedesktop.impl.portal.Screenshot" = ["hyprland"];
      };
    };
    extraPortals = with pkgs;
      [
        xdg-desktop-portal-gtk
      ]
      ++ lib.optional (config.pixel.system.desktop.fileChooser == "pixel") pixel-portal;
  };

  fonts = {
    # Базовый набор NixOS (DejaVu, Liberation, Noto CJK, цветные эмодзи).
    # По умолчанию ВЫКЛЮЧЕН, а fontconfig при этом всё равно прописывает
    # DejaVu как предпочитаемый sans/serif/mono. Пока набора нет, generic-семейства
    # разрешаются во что попало — обычно в первый попавшийся шрифт с широким
    # покрытием, то есть в Noto Sans CJK. Отсюда «странные» буквы везде.
    enableDefaultPackages = true;

    packages = with pkgs; [
      inter # UI-шрифт, есть кириллица
      fira-code
      jetbrains-mono
      noto-fonts # обычный Noto: латиница/кириллица без CJK-метрик
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
      nerd-fonts.symbols-only
      nerd-fonts.jetbrains-mono
      material-symbols # значки оболочки (Material Symbols Rounded)
    ];

    # Без этого блока generic-семейства (sans-serif / monospace / serif)
    # резолвятся непредсказуемо. Порядок важен: первый доступный побеждает.
    fontconfig.defaultFonts = {
      sansSerif = [appearance.uiFont "Inter" "Noto Sans" "Noto Color Emoji"];
      serif = ["Noto Serif" "Noto Color Emoji"];
      monospace = [appearance.monoFont "Noto Sans Mono" "Symbols Nerd Font" "Noto Color Emoji"];
      emoji = ["Noto Color Emoji"];
    };
  };
}
