# Home Manager модуль Pixel Shell (Quickshell + Pixel.MD3E).
# Самостоятельный: не зависит от specialArgs конкретного nixos-config —
# всё настраивается через options.programs.pixel-shell.
{
  config,
  pkgs,
  lib,
  osConfig ? {},
  ...
}: let
  cfg = config.programs.pixel-shell;
  flake = cfg.flakeDir;
  stateDir = "${config.xdg.stateHome}/pixel-shell";
  configHome = config.xdg.configHome;
  quickshell = cfg.package;
  appearance = cfg.appearance;

  # matugen: полный набор шаблонов и только цвета оболочки (если
  # «Красить приложения» выключено).
  shellTemplate = ''
    [templates.shell]
    input_path = "${./matugen/shell-colors.json}"
    output_path = "${stateDir}/colors.json"
  '';
  matugenShell = pkgs.writeText "matugen-shell.toml" ''
    [config]
    ${shellTemplate}
  '';
  matugenFull = pkgs.writeText "matugen-full.toml" ''
    [config]
    ${shellTemplate}
    [templates.gtk3]
    input_path = "${./matugen/gtk.css}"
    output_path = "${configHome}/gtk-3.0/gtk.css"

    [templates.gtk4]
    input_path = "${./matugen/gtk.css}"
    output_path = "${configHome}/gtk-4.0/gtk.css"

    [templates.kitty]
    input_path = "${./matugen/kitty.conf}"
    output_path = "${configHome}/kitty/pixel-theme.conf"

    [templates.hyprland]
    input_path = "${./matugen/hyprland.lua}"
    output_path = "${configHome}/hypr/shell/colors.lua"
  '';

  # Данные из Nix, которые нужны QML. Остальной QML — статичные файлы.
  nixQml = ''
    pragma Singleton
    import Quickshell

    // Сгенерировано из pixel-shell/home-manager.nix.
    Singleton {
        readonly property string uiFont: "${appearance.uiFont}"
        readonly property string uiFontStyle: "${appearance.uiFontStyle}"
        readonly property int uiFontSize: ${toString appearance.uiFontSize}
        readonly property string monoFont: "${appearance.monoFont}"
        readonly property string monoFontStyle: "${appearance.monoFontStyle}"
        readonly property int monoFontSize: ${toString appearance.monoFontSize}
        readonly property string terminal: "${cfg.terminal}"
        readonly property string matugen: "${lib.getExe pkgs.matugen}"
        readonly property string fileops: "${lib.getExe pixel-fileops}"
        readonly property string storage: "${lib.getExe pixel-storage}"
        readonly property string store: "${lib.getExe pixel-store}"
        readonly property string taskman: "${lib.getExe pixel-taskman}"
        readonly property string proton: "${lib.getExe pixel-proton}"
        readonly property string matugenConfig: "${matugenFull}"
        readonly property string matugenShellConfig: "${matugenShell}"
        readonly property string flake: "${flake}"
        readonly property string hostname: "${cfg.hostname}"
        readonly property string quickshellVersion: "${quickshell.version}"
        readonly property bool quickShare: ${lib.boolToString cfg.quickShare}
        readonly property bool scx: ${lib.boolToString cfg.scx}
        // стартовые мониторы (если заданы в конфигурации хоста)
        readonly property var hostMonitors: ${builtins.toJSON (map (m: let
            md =
              if (m.mode or null) == null
              then {}
              else m.mode;
          in {
            inherit (m) name;
            mode = md.mode or "preferred";
            position = md.position or "auto";
            scale = toString (md.scale or "auto");
          })
          cfg.hostMonitors)}
    }
  '';

  # Шейдеры QML компилируются заранее (qsb): тематические значки.
  shaders = pkgs.runCommand "pixel-shell-shaders" {nativeBuildInputs = [pkgs.qt6.qtshadertools];} ''
    mkdir -p $out
    for f in ${./shaders}/*.frag; do
      qsb --qt6 -o "$out/$(basename "$f").qsb" "$f"
    done
  '';

  # Тема и виджеты MD3E — отдельная библиотека (md3e/), оболочка и
  # вынесенные приложения подключают её через QML_IMPORT_PATH.
  md3e = pkgs.callPackage ./md3e/package.nix {};
  icons = pkgs.callPackage ./icons/package.nix {};

  # Общий PATH для процесса оболочки и вынесенных приложений (pixel-app)
  shellPath = "${lib.makeBinPath (with pkgs; [
    coreutils
    findutils
    gnugrep
    gnused
    gawk
    procps
    util-linux
    udisks
    pciutils
    systemd
    glib
    openssh
    sshpass
    libnotify
    wl-clipboard
    cliphist
    brightnessctl
    hyprsunset
    mpvpaper # видеообои Wallpaper Engine
    ffmpeg # кадры из видеообоев для превью и палитры; ffprobe — «Свойства»
    exiv2 # EXIF снимков в «Свойствах»
    libarchive # bsdtar: архивы в «Файлах»
    ddcutil # яркость внешних мониторов
    xdg-utils
    flatpak
    matugen
    jq
    git
    python3
  ])}:/run/wrappers/bin:${config.home.homeDirectory}/.nix-profile/bin:/etc/profiles/per-user/${config.home.username}/bin:/var/lib/flatpak/exports/bin:/run/current-system/sw/bin";

  # pixel-app <files|store|notes|calendar> [action] [arg] — запуск вынесенных
  # тяжёлых приложений в собственных процессах Quickshell. Если приложение
  # уже открыто — шлёт IPC в существующий процесс; после закрытия окон
  # процесс завершается сам и освобождает всю память/VRAM.
  pixel-app = pkgs.writeShellScriptBin "pixel-app" ''
    app="''${1:-}"
    action="''${2:-open}"
    arg="''${3:-}"
    case "$app" in
      files|store|notes|calendar) ;;
      *) echo "usage: pixel-app files|store|notes|calendar [action] [arg]" >&2; exit 2 ;;
    esac
    if [ "$app" = files ] && [ "$action" = open ] && [ -z "$arg" ]; then
      arg="$HOME"
    fi
    cfg_dir="''${PIXEL_SHELL_CONFIG_DIR:-''${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/pixel}"
    qml="$cfg_dir/app-$app.qml"

    # Быстрый путь: процесс уже работает — отправляем IPC туда
    if [ -n "$arg" ]; then
      if ${lib.getExe quickshell} ipc -p "$qml" call app "$action" "$arg" >/dev/null 2>&1; then
        exit 0
      fi
    else
      if ${lib.getExe quickshell} ipc -p "$qml" call app "$action" >/dev/null 2>&1; then
        exit 0
      fi
    fi

    # Холодный старт в отдельном systemd-scope (app.slice)
    state_env="''${XDG_STATE_HOME:-$HOME/.local/state}/pixel-shell/env"
    if [ -r "$state_env" ]; then
      set -a
      # shellcheck source=/dev/null
      . "$state_env"
      set +a
    fi
    export QT_QPA_PLATFORM="''${QT_QPA_PLATFORM:-wayland}"
    if [ -z "''${QT_QUICK_BACKEND:-}" ]; then
      export QSG_RHI_BACKEND="''${QSG_RHI_BACKEND:-vulkan}"
    fi
    export MANGOHUD=0
    export DISABLE_MANGOHUD=1
    export QML_IMPORT_PATH="${md3e}/${md3e.qmlPath}''${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
    export mesa_glthread=false
    export GALLIUM_THREAD=0
    export QML_DISK_CACHE=aot,qmlc
    export PATH="${shellPath}''${PATH:+:$PATH}"
    export PIXEL_APP_ACTION="$action"
    export PIXEL_APP_ARG="$arg"

    if command -v systemd-run >/dev/null 2>&1 && systemctl --user is-system-running >/dev/null 2>&1; then
      exec systemd-run --user --scope --collect --quiet --slice=app.slice -- ${lib.getExe quickshell} -p "$qml"
    fi
    exec ${lib.getExe quickshell} -p "$qml"
  '';

  # pixel-shell <цель> <функция> [аргументы] — IPC для биндов.
  pixel-shell = pkgs.writeShellScriptBin "pixel-shell" ''
    if [ $# -eq 0 ] || [ "$1" = show ]; then
      exec ${lib.getExe quickshell} -c pixel ipc show
    fi
    case "$1" in
      files)
        shift
        exec ${lib.getExe pixel-app} files "''${1:-open}" "''${2:-}" ;;
      archive)
        shift
        exec ${lib.getExe pixel-app} files archive "''${2:-''${1:-}}" ;;
      store|notes|calendar)
        target="$1"; shift
        exec ${lib.getExe pixel-app} "$target" "''${1:-open}" "''${2:-}" ;;
    esac
    exec ${lib.getExe quickshell} -c pixel ipc call "$@"
  '';

  pixel-fileops = pkgs.writeShellApplication {
    name = "pixel-fileops";
    runtimeInputs = with pkgs; [coreutils findutils gnused gnugrep libarchive wl-clipboard];
    text = builtins.readFile ./fileops.sh;
  };

  pixel-storage = pkgs.writeShellApplication {
    name = "pixel-storage";
    runtimeInputs = with pkgs; [coreutils findutils gawk gnugrep gnused procps];
    text = builtins.readFile ./storage.sh;
  };

  pixel-store = pkgs.writeShellApplication {
    name = "pixel-store";
    runtimeInputs = with pkgs; [coreutils findutils gawk gnugrep jq curl python3];
    text = "appstream_py=${./store-appstream.py}\n" + builtins.readFile ./store.sh;
  };

  pixel-metrics = pkgs.writeShellApplication {
    name = "pixel-metrics";
    runtimeInputs = with pkgs; [coreutils findutils gnused gawk jq];
    text = builtins.readFile ./metrics.sh;
  };

  pixel-taskman = pkgs.writeShellApplication {
    name = "pixel-taskman";
    runtimeInputs = with pkgs; [coreutils procps util-linux pciutils systemd hyprland python3];
    text = ''
      exec ${lib.getExe pkgs.python3} ${./taskman.py} "$@"
    '';
  };

  pixel-proton = pkgs.writeShellApplication {
    name = "pixel-proton";
    runtimeInputs = with pkgs; [coreutils python3];
    text = ''
      exec ${lib.getExe pkgs.python3} ${./proton.py} "$@"
    '';
  };

  pixel-automount = pkgs.writeShellApplication {
    name = "pixel-automount";
    runtimeInputs = with pkgs; [coreutils util-linux udisks jq systemd gnugrep gawk];
    text = ''
      mount_candidates() {
        lsblk -J -o PATH,TYPE,FSTYPE,MOUNTPOINTS,PARTTYPE "$@" 2>/dev/null |
          jq -r '
            .. | objects |
            select(
              (.type == "part" or .type == "crypt" or .type == "lvm") and
              (.fstype != null and .fstype != "" and .fstype != "swap" and .fstype != "crypto_LUKS" and .fstype != "LVM2_member" and .fstype != "squashfs" and .fstype != "iso9660") and
              ((.mountpoints // []) | map(select(. != null and . != "")) | length == 0) and
              ((.parttype // "" | ascii_downcase) != "c12a7328-f81f-11d2-ba4b-00a0c93ec93b") and
              ((.parttype // "" | ascii_downcase) != "21686148-6449-6e6f-744e-656564454649") and
              ((.parttype // "" | ascii_downcase) != "0657fd6d-a4ab-43c4-84e5-0933c84b4f4f") and
              ((.parttype // "" | ascii_downcase) != "e3c9e316-0b5c-4db8-817d-f92df00215ae")
            ) | .path // empty
          ' | while IFS= read -r dev; do
            [ -n "$dev" ] || continue
            udisksctl mount --no-user-interaction -b "$dev" >/dev/null 2>&1 || true
          done
      }

      mount_candidates

      udevadm monitor --udev --subsystem-match=block | while IFS= read -r line; do
        case "$line" in
          *" add "*)
            syspath=$(printf '%s\n' "$line" | awk '{for(i=1;i<=NF;i++) if($i=="add") {print $(i+1); exit}}')
            dev="/dev/$(basename -- "$syspath")"
            if [ -b "$dev" ]; then
              sleep 0.5
              mount_candidates "$dev"
            fi
            ;;
        esac
      done
    '';
  };

  pixel-store-open = pkgs.writeShellScriptBin "pixel-store-open" ''
    if [ $# -gt 0 ] && [ -n "$1" ]; then exec ${lib.getExe pixel-app} store app "$1"; fi
    exec ${lib.getExe pixel-app} store open
  '';

  pixel-share = pkgs.writeShellScriptBin "pixel-share" ''
    exec ${lib.getExe pixel-shell} quickshare send "$(printf '%s\n' "$@")"
  '';

  pixel-calendar = pkgs.writeShellScriptBin "pixel-calendar" ''
    if [ $# -gt 0 ]; then exec ${lib.getExe pixel-app} calendar importFile "$1"; fi
    exec ${lib.getExe pixel-app} calendar open
  '';

  pixel-reminders = pkgs.writeShellApplication {
    name = "pixel-reminders";
    runtimeInputs = with pkgs; [coreutils gnugrep jq libnotify];
    text = builtins.readFile ./reminders.sh;
  };

  pixel-screenshot = pkgs.writeShellApplication {
    name = "pixel-screenshot";
    runtimeInputs = with pkgs; [grim slurp wl-clipboard libnotify hyprpicker jq hyprland coreutils] ++ [pixel-shell];
    text = ''
      f="''${XDG_RUNTIME_DIR:-/tmp}/screenshot.png"
      case "''${1:-area}" in
        area)
          hyprpicker -r -z & pid=$!
          sleep 0.05
          geom=$(slurp -b 00000088 -c ffffff -w 2 -s 00000000) || { kill "$pid"; exit 0; }
          grim -g "$geom" "$f"; kill "$pid"; what="Скриншот области" ;;
        full)
          grim "$f"; what="Скриншот экрана" ;;
        window)
          geom=$(hyprctl activewindow -j | jq -r 'if (.address // "") != "" and (.size[0] // 0) > 0 and (.size[1] // 0) > 0 then "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])" else "" end')
          if [ -z "$geom" ]; then
            notify-send -a "Скриншот" -i dialog-information "Нет активного окна" "Открой или выбери окно для скриншота"
            exit 0
          fi
          grim -g "$geom" "$f"; what="Скриншот окна" ;;
        *) echo "pixel-screenshot area|full|window" >&2; exit 1 ;;
      esac
      wl-copy < "$f"
      mkdir -p "$HOME/Pictures/Screenshots"
      saved="$HOME/Pictures/Screenshots/$(date +%F_%H-%M-%S).png"
      cp "$f" "$saved"
      body="Скопирован в буфер обмена и сохранён в Pictures/Screenshots"
      if [ -S "''${XDG_RUNTIME_DIR:-/tmp}/pixel-quickshare.sock" ]; then
        (
          act=$(notify-send -a "Скриншот" -i "$saved" --action=share="Отправить через Quick Share" --wait "$what" "$body")
          if [ "$act" = share ]; then pixel-shell quickshare send "$saved"; fi
        ) &
      else
        notify-send -a "Скриншот" -i "$saved" "$what" "$body"
      fi
    '';
  };

  pixel-record = pkgs.writeShellApplication {
    name = "pixel-record";
    runtimeInputs = with pkgs; [procps psmisc ffmpeg libnotify coreutils slurp jq hyprland] ++ [pixel-shell];
    excludeShellChecks = ["SC1091"];
    text = ''
      REC_FPS=60 REC_CODEC=av1 REC_QUALITY=very_high REC_CONTAINER=mp4 REC_CURSOR=yes REC_DIR="$HOME/Videos"
      REC_AREA=screen REC_AUDIO=system
      env="''${XDG_STATE_HOME:-$HOME/.local/state}/pixel-shell/record.env"
      # shellcheck source=/dev/null
      [ -r "$env" ] && . "$env"
      last="''${XDG_RUNTIME_DIR:-/tmp}/pixel-record.last"

      if pidof gpu-screen-recorder >/dev/null; then
        killall -SIGINT gpu-screen-recorder
        while pidof gpu-screen-recorder >/dev/null; do sleep 0.1; done
        file=$(cat "$last" 2>/dev/null || true)
        thumb="''${XDG_RUNTIME_DIR:-/tmp}/gsr_thumb.jpg"
        ffmpeg -y -i "$file" -vframes 1 "$thumb" -loglevel error || true
        notify-send -a "Запись экрана" -i "$thumb" "Запись завершена" "Файл сохранён: $file"
        exit 0
      fi

      area=''${1:-$REC_AREA}
      audio=''${2:-$REC_AUDIO}
      case "$area" in
        screen|screen:*|area|window) ;;
        *) area="screen:$area" ;;
      esac

      what="Весь экран"
      case "$area" in
        area)
          geom=$(slurp -b 00000099 -c ffffff -w 2 -f "%wx%h+%x+%y") || exit 0
          target=(-w region -region "$geom"); what="Область" ;;
        window)
          geom=$(hyprctl activewindow -j | jq -r 'if (.address // "") != "" and (.size[0] // 0) > 0 and (.size[1] // 0) > 0 then "\(.size[0])x\(.size[1])+\(.at[0])+\(.at[1])" else "" end')
          if [ -z "$geom" ]; then
            notify-send -a "Запись экрана" -i dialog-information "Нет активного окна" "Открой или выбери окно для записи"
            exit 0
          fi
          target=(-w region -region "$geom"); what="Окно" ;;
        *)
          mon=''${area#screen}; mon=''${mon#:}
          [ -n "$mon" ] || mon=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name')
          target=(-w "$mon") ;;
      esac

      args=()
      case "$audio" in
        mic) args=(-a "default_output|default_input"); label="со звуком и микрофоном" ;;
        none) label="без звука" ;;
        *) args=(-a default_output); label="со звуком" ;;
      esac

      mkdir -p "$REC_DIR"
      file="$REC_DIR/video_$(date +%F_%H-%M-%S).$REC_CONTAINER"
      echo "$file" > "$last"
      (
        gpu-screen-recorder "''${target[@]}" -f "$REC_FPS" "''${args[@]}" -k "$REC_CODEC" -q "$REC_QUALITY" \
          -cursor "$REC_CURSOR" -c "$REC_CONTAINER" -o "$file" || true
        pixel-shell record stopped >/dev/null 2>&1 || true
      ) &
      pixel-shell record started >/dev/null 2>&1 || true
      notify-send -a "Запись экрана" -i camera-video "Запись начата" "$what, $label · ''${REC_CODEC^^}, $REC_FPS кадров/с"
    '';
  };

  inherit (import ./lens.nix {inherit pkgs lib;}) pixel-lens;

  pixel-rebuild = pkgs.writeShellApplication {
    name = "pixel-rebuild";
    excludeShellChecks = ["SC2016"];
    runtimeInputs = with pkgs; [coreutils git systemd];
    text = ''
      mode=''${1:-switch}
      flake="${flake}"
      host="${cfg.hostname}"
      sudo_sh() { /run/wrappers/bin/pkexec ${pkgs.bash}/bin/bash -c "$1" pixel-rebuild "''${@:2}"; }

      case "$mode" in
        rollback)
          echo "::stage Жду подтверждения…"
          sudo_sh '/run/current-system/sw/bin/nixos-rebuild boot --rollback'
          echo "::stage Откат подготовлен. Выберите нужную видеокарту при перезагрузке"
          exit 0 ;;
        rollback-to)
          gen="''${2:-}"
          if [[ ! "$gen" =~ ^[0-9]+$ ]]; then
            echo "Укажите номер поколения" >&2
            exit 1
          fi
          echo "::stage Жду подтверждения для поколения $gen…"
          sudo_sh '/run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --switch-generation "$1" && /nix/var/nix/profiles/system/bin/switch-to-configuration boot' "$gen"
          echo "::stage Поколение $gen выбрано для следующей загрузки"
          exit 0 ;;
        gc)
          days=$(${lib.getExe pkgs.jq} -r '.nix.gcDays // 14' "$flake/system.json" 2>/dev/null || echo 14)
          [[ "$days" =~ ^[0-9]+$ ]] || days=14
          echo "::stage Чищу пользовательские поколения…"
          nix-collect-garbage --delete-older-than "''${days}d"
          echo "::stage Жду подтверждения для системных поколений…"
          sudo_sh '/run/current-system/sw/bin/nix-collect-garbage --delete-older-than "$1" && /run/current-system/bin/switch-to-configuration boot' "''${days}d"
          echo "::stage Очистка завершена"
          exit 0 ;;
        switch|boot|build) ;;
        *) echo "pixel-rebuild switch|boot|build|rollback|gc [--update]" >&2; exit 1 ;;
      esac

      cd "$flake"
      if [ "''${2:-}" = --update ]; then
        echo "::stage Обновляю flake.lock…"
        nix flake update --flake "$flake" --log-format internal-json
      fi

      git add --intent-to-add system.json 2>/dev/null || true

      echo "::stage Собираю систему…"
      out=$(nix build --no-link --print-out-paths --log-format internal-json "$flake#nixosConfigurations.$host.config.system.build.toplevel")
      echo "Собрано: $out"

      if [ "$mode" = build ]; then
        echo "::stage Сборка прошла без ошибок"
        exit 0
      fi

      target="$out"
      if [ "$mode" = switch ]; then
        if [ -r /run/current-system/etc/pixel-gpu ]; then
          gpu=$(cat /run/current-system/etc/pixel-gpu)
        elif [ -r "$out/etc/pixel-gpu" ]; then
          gpu=$(cat "$out/etc/pixel-gpu")
        else
          gpu=""
        fi
        if [ -n "$gpu" ]; then
          case "$gpu" in amd|nvidia) ;; *) exit 1 ;; esac
          if [[ $(cat "$out/etc/pixel-gpu" 2>/dev/null || true) != "$gpu" ]]; then
            target="$out/specialisation/$gpu"
          fi
          if [[ ! -x "$target/bin/switch-to-configuration" || $(cat "$target/etc/pixel-gpu" 2>/dev/null || true) != "$gpu" ]]; then
            echo "::stage В новом поколении отсутствует профиль $gpu"
            exit 1
          fi
        fi
      fi

      portals() { cat /etc/xdg/xdg-desktop-portal/*.conf /run/current-system/sw/share/xdg-desktop-portal/portals/*.portal 2>/dev/null | sha256sum; }
      before=$(portals)

      echo "::stage Жду подтверждения…"
      sudo_sh '/run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --set "$1" && "$3/bin/switch-to-configuration" "$2"' "$out" "$mode" "$target"

      if [ "$mode" = switch ] && [ "$(portals)" != "$before" ]; then
        echo "Настройка порталов изменилась — перезапускаю xdg-desktop-portal"
        systemctl --user try-restart xdg-desktop-portal.service || true
      fi
      echo "::stage Готово"
    '';
  };

  desktopEntries = (import ./desktop-entries.nix {}).xdg.desktopEntries;
in {
  options.programs.pixel-shell = {
    enable = lib.mkEnableOption "Pixel Shell (Quickshell + Material 3 Expressive)";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.quickshell;
      description = "Пакет Quickshell для запуска Pixel Shell и вынесенных приложений.";
    };

    flakeDir = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/nixos-config";
      description = "Путь к NixOS flake (для раздела «Настройки → Система» и Магазина).";
    };

    hostname = lib.mkOption {
      type = lib.types.str;
      default = osConfig.networking.hostName or "nixos";
      description = "Имя конфигурации NixOS (nixosConfigurations.<hostname>).";
    };

    terminal = lib.mkOption {
      type = lib.types.str;
      default = "kitty";
      description = "Команда терминала по умолчанию.";
    };

    systemdTarget = lib.mkOption {
      type = lib.types.str;
      default = "hyprland-session.target";
      description = "Пользовательский systemd target графической сессии.";
    };

    quickShare = lib.mkOption {
      type = lib.types.bool;
      default = osConfig.services.pixel-shell.quickShare.enable or (osConfig.pixel.system.services.quickShare or false);
      description = "Включена ли системная служба pixel-quickshare.";
    };

    scx = lib.mkOption {
      type = lib.types.bool;
      default = osConfig.services.scx-loader.enable or (osConfig.pixel.system.services.scx or false);
      description = "Включена ли служба scx-loader (плитка планировщика в шторке).";
    };

    appearance = lib.mkOption {
      type = lib.types.attrs;
      default = {
        uiFont = "Google Sans";
        uiFontStyle = "Medium";
        uiFontSize = 12;
        monoFont = "JetBrainsMono Nerd Font";
        monoFontStyle = "Medium";
        monoFontSize = 12;
      };
      description = "Базовые шрифты и размеры интерфейса оболочки.";
    };

    hostMonitors = lib.mkOption {
      type = lib.types.listOf lib.types.attrs;
      default = [];
      description = "Стартовые режимы мониторов (список { name, mode = { mode, position, scale } }).";
    };

    cliphist.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Включить службу истории буфера обмена cliphist.";
    };

    automount.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Включить службу автомонтирования дисков pixel-automount.";
    };

    reminders.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Включить службу напоминаний календаря pixel-reminders.";
    };

    desktopEntries.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Устанавливать .desktop ярлыки встроенных и вынесенных приложений Pixel Shell.";
    };
  };

  config = lib.mkIf cfg.enable {
    xdg.desktopEntries = lib.mkIf cfg.desktopEntries.enable desktopEntries;

    home.sessionVariables.QML_IMPORT_PATH = "${md3e}/${md3e.qmlPath}";

    home.packages = [
      icons
      quickshell
      pixel-app
      pixel-shell
      pixel-screenshot
      pixel-record
      pixel-rebuild
      pixel-lens
      pixel-calendar
      pixel-share
      pixel-store-open
      pixel-metrics
      pixel-taskman
      pixel-proton
      pixel-automount
    ];

    xdg.configFile."quickshell/pixel" = {
      source = ./qml;
      recursive = true;
    };
    xdg.configFile."quickshell/pixel/common/Nix.qml".text = nixQml;
    xdg.configFile."quickshell/pixel/shaders".source = shaders;

    systemd.user.services.pixel-shell = {
      Unit = {
        Description = "Pixel Shell (Quickshell)";
        PartOf = ["graphical-session.target" cfg.systemdTarget];
        After = ["graphical-session.target"];
        X-Restart-Triggers = ["${./qml}" "${md3e}" "${matugenFull}" "${shaders}"];
      };
      Service = {
        ExecStart = "${lib.getExe quickshell} -c pixel";
        Restart = "on-failure";
        RestartSec = 1;
        EnvironmentFile = "-${stateDir}/env";
        Environment = [
          "QT_QPA_PLATFORM=wayland"
          "QSG_RHI_BACKEND=vulkan"
          "MANGOHUD=0"
          "DISABLE_MANGOHUD=1"
          "QML_IMPORT_PATH=${md3e}/${md3e.qmlPath}"
          "mesa_glthread=false"
          "GALLIUM_THREAD=0"
          "QML_DISK_CACHE=aot,qmlc"
          "PATH=${shellPath}"
        ];
      };
      Install.WantedBy = [cfg.systemdTarget];
    };

    systemd.user.services.pixel-reminders = lib.mkIf cfg.reminders.enable {
      Unit = {
        Description = "Pixel Shell: напоминания календаря";
        PartOf = ["graphical-session.target"];
        After = ["graphical-session.target"];
      };
      Service = {
        ExecStart = lib.getExe pixel-reminders;
        Restart = "always";
        RestartSec = 5;
      };
      Install.WantedBy = [cfg.systemdTarget];
    };

    systemd.user.services.pixel-automount = lib.mkIf cfg.automount.enable {
      Unit = {
        Description = "Pixel Shell: автоматическое монтирование дисков и SSD";
        PartOf = ["graphical-session.target"];
        After = ["graphical-session.target"];
      };
      Service = {
        ExecStart = lib.getExe pixel-automount;
        Restart = "always";
        RestartSec = 3;
      };
      Install.WantedBy = [cfg.systemdTarget];
    };

    services.cliphist = lib.mkIf cfg.cliphist.enable {
      enable = true;
      allowImages = true;
      systemdTargets = [cfg.systemdTarget];
    };

    home.activation.pixelShellDirs = lib.hm.dag.entryAfter ["writeBoundary"] ''
      run mkdir -p "${stateDir}" "${configHome}/hypr/shell" "${config.home.homeDirectory}/Pictures/Wallpapers"
    '';
  };
}
