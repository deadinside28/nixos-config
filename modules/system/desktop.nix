# Hyprland, дисплейный менеджер, порталы, шрифты. Сама оболочка — modules/shell.
{
  pkgs,
  lib,
  username,
  host,
  appearance,
  config,
  pixel-shell,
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

  # Чей диалог выбора файлов: gtk — хостовый GTK, pixel — свой диалог
  # оболочки (pixel-portal), «Настройки → Система». pixel без оболочки сам
  # передаёт запрос GTK, так что диалог не пропадает.
  pixelChooser = config.pixel.system.desktop.fileChooser == "pixel";
  chooser =
    if pixelChooser
    then ["pixel" "gtk"]
    else ["gtk"];
in {
  programs.hyprland.enable = true;
  programs.dconf.enable = true;

  # Экран входа Pixel Greeter и портал выбора файлов берутся из flake pixel-shell
  services.pixel-shell = {
    portal.enable = pixelChooser;
    greeter = {
      enable = true;
      user = username;
      sessionCommand = toString startHyprland;
      primaryMonitor = lib.optionalString (host.monitors != []) (builtins.head host.monitors).name;
      monitors = host.monitors;
      cursorTheme = appearance.cursorTheme;
      cursorSize = appearance.cursorSize;
    };
  };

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
    QT_QPA_PLATFORMTHEME = lib.mkDefault "gtk3";

    XCURSOR_THEME = appearance.cursorTheme;
    XCURSOR_SIZE = toString appearance.cursorSize;

    # GTK4 вне песочницы по умолчанию рисует свой диалог выбора файлов,
    # а не идёт в портал. Этот флаг заставляет его идти в портал — и там
    # его встречает тот же диалог, что и у всех остальных.
    GDK_DEBUG = lib.mkDefault "portals";
  };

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
  # один и тот же диалог выбора файлов: либо свой диалог Pixel Shell (pixel-portal
  # с автоматическим откатом на GTK), либо хостовый GTK (выбирается в system.json:
  # desktop.fileChooser = "pixel" | "gtk"). Туда ведут три дороги:
  #   - нативные Qt-приложения через QT_QPA_PLATFORMTHEME=xdgdesktopportal и
  #     плагин qt-hyprland-theme (= gtk3);
  #   - GTK4 через GDK_DEBUG=portals;
  #   - Flatpak, cpak, AppImage, Chrome/Electron и Wine (при wineHostDialogs).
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
    extraPortals = with pkgs; [
      xdg-desktop-portal-gtk
    ];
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
