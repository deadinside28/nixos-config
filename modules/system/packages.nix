# Системные пакеты и политика nixpkgs.
{pkgs, ...}: {
  nixpkgs.config = {
    allowUnfree = true;

    permittedInsecurePackages = [
      "electron-40.10.5"
    ];

    # В nixpkgs-unstable (26.11) пакет gtk+-2.24.33 (gtk2), который тянет за собой
    # FHS-окружение onlyoffice-desktopeditors, помечен через механизм problems:
    # разрешаем его вычисление без остановки сборки.
    problems.handlers = {
      "gtk+".broken = "ignore";
    };
  };

  # Календарь, файловый менеджер, архиватор, анализ диска, микшер и магазин —
  # свои приложения оболочки («Календарь», «Файлы», «Архиватор», «Память»,
  # «Настройки → Звук», «Магазин»), их GNOME-аналоги здесь не ставятся.
  environment.systemPackages = with pkgs; [
    # --- Базовые утилиты и разработка ---
    git
    gnome-text-editor
    qalculate-gtk # калькулятор с единицами, константами, комплексными числами
    psmisc # killall и компания
    fastfetch
    seahorse # работа с ключами
    onlyoffice-desktopeditors
    nixd # языковой сервер для Nix
    alejandra # автоформатер
    distrobox
    xhost # проброс графики XWayland в контейнер
    claude-code
    codex
    google-antigravity # Antigravity 2.0 (агентский менеджер и оркестратор)
    google-antigravity-ide # Antigravity IDE
    google-antigravity-cli # agy CLI (заменил устаревший gemini-cli)

    # --- Сеть и SSH в «Файлах» ---
    openssh
    sshpass

    # --- Превью в «Файлах» ---
    ffmpegthumbnailer
    webp-pixbuf-loader
    poppler_gi
    gnome-epub-thumbnailer

    # --- Wayland и инструменты Hyprland ---
    grim
    slurp
    wl-clipboard
    hyprpicker
    libnotify
    linux-wallpaperengine # живые обои из Steam Workshop

    # --- Темы и внешний вид ---
    nwg-look
    adwaita-icon-theme
    papirus-icon-theme
    adw-gtk3
    glib
    gsettings-desktop-schemas

    # --- Железо, игры и лаунчеры ---
    lact # панель управления GPU (для профиля AMD)
    lutris
    heroic
    protonplus
    protontricks
    mangohud
    goverlay

    # --- Интернет и медиа ---
    google-chrome
    telegram-desktop
    # Обход бага сборки в nixpkgs-unstable: JS extract-zip обрывается на распаковке
    # electron.zip в buildPhase (выход с кодом 0 без out/), подменяем на системный unzip.
    (ytmdesktop.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or []) ++ [unzip];
      preBuild =
        (old.preBuild or "")
        + ''
          cat > node_modules/extract-zip/index.js <<'EOF'
          const { execFileSync } = require("child_process");
          const fs = require("fs");
          module.exports = async function extract(source, opts) {
            fs.mkdirSync(opts.dir, { recursive: true });
            execFileSync("unzip", ["-oq", source, "-d", opts.dir]);
          };
          EOF
        '';
    }))
    qbittorrent
    loupe
    mpv
    celluloid # GTK4-оболочка для mpv
    papers # просмотр PDF с аннотациями (GNOME 50)
    zed-editor # лёгкий редактор кода
    ffmpeg
    # Явный Wayland: одинаковый запуск из терминала, меню и автозапуска.
    (discord.override {
      commandLineArgs = "--ozone-platform=wayland";
    })

    # --- Кодеки GStreamer ---
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-bad
    gst_all_1.gst-plugins-ugly
    gst_all_1.gst-libav

    # --- Архиваторы ---
    unzip
    p7zip
    unrar # вместо unar (gnustep-base сломан в текущем nixpkgs-unstable)

    # --- Виртуализация ---
    winboat
  ];
}
