# Pixel Shell — своя оболочка на Quickshell вместо DMS: панель задач,
# лаунчер, быстрые настройки, уведомления, экран блокировки, агент polkit
# и приложение «Настройки», из которого настраивается вся система.
#
# QML лежит в ./qml и раскладывается в ~/.config/quickshell/pixel.
# Изменяемое состояние живёт вне Nix:
#   ~/.local/state/pixel-shell/settings.json — настройки оболочки;
#   ~/.local/state/pixel-shell/colors.json   — палитра из обоев (matugen);
#   ~/.config/hypr/shell/*.lua               — окна, ввод, мониторы, цвета рамок;
#   <flake>/system.json                      — настройки NixOS из раздела «Система».
{
  config,
  pkgs,
  lib,
  appearance,
  hostname,
  configDir,
  osConfig,
  host,
  ...
}: let
  flake = configDir;
  stateDir = "${config.xdg.stateHome}/pixel-shell";
  configHome = config.xdg.configHome;

  quickshell = pkgs.quickshell;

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

    // Сгенерировано из modules/shell/default.nix.
    Singleton {
        readonly property string uiFont: "${appearance.uiFont}"
        readonly property string uiFontStyle: "${appearance.uiFontStyle}"
        readonly property int uiFontSize: ${toString appearance.uiFontSize}
        readonly property string monoFont: "${appearance.monoFont}"
        readonly property string monoFontStyle: "${appearance.monoFontStyle}"
        readonly property int monoFontSize: ${toString appearance.monoFontSize}
        readonly property string terminal: "kitty"
        readonly property string matugen: "${lib.getExe pkgs.matugen}"
        readonly property string fileops: "${lib.getExe pixel-fileops}"
        readonly property string storage: "${lib.getExe pixel-storage}"
        readonly property string store: "${lib.getExe pixel-store}"
        readonly property string taskman: "${lib.getExe pixel-taskman}"
        readonly property string proton: "${lib.getExe pixel-proton}"
        readonly property string matugenConfig: "${matugenFull}"
        readonly property string matugenShellConfig: "${matugenShell}"
        readonly property string flake: "${flake}"
        readonly property string hostname: "${hostname}"
        readonly property string quickshellVersion: "${quickshell.version}"
        readonly property bool quickShare: ${lib.boolToString osConfig.pixel.system.services.quickShare}
        readonly property bool scx: ${lib.boolToString osConfig.pixel.system.services.scx}
        // мониторы из hosts/<хост>/host.nix: стартовые режимы (hypr/host.lua)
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
          host.monitors)}
    }
  '';

  # Шейдеры QML компилируются заранее (qsb): тематические значки.
  shaders = pkgs.runCommand "pixel-shell-shaders" {nativeBuildInputs = [pkgs.qt6.qtshadertools];} ''
    mkdir -p $out
    for f in ${./shaders}/*.frag; do
      qsb --qt6 -o "$out/$(basename "$f").qsb" "$f"
    done
  '';

  # pixel-shell <цель> <функция> [аргументы] — IPC для биндов.
  pixel-shell = pkgs.writeShellScriptBin "pixel-shell" ''
    if [ $# -eq 0 ] || [ "$1" = show ]; then
      exec ${lib.getExe quickshell} -c pixel ipc show
    fi
    # «Файлы» без пути (из лаунчера или по биндy) — домашняя папка
    if [ "$1" = files ] && [ "''${2:-}" = open ] && [ -z "''${3:-}" ]; then
      set -- files open "$HOME"
    fi
    exec ${lib.getExe quickshell} -c pixel ipc call "$@"
  '';

  # Файловые операции «Файлов» и архиватора (вставка, перенос, распаковка,
  # сжатие, создание файлов). Отдельным скриптом, чтобы проверять сбои: fileops-test.sh.
  pixel-fileops = pkgs.writeShellApplication {
    name = "pixel-fileops";
    runtimeInputs = with pkgs; [coreutils findutils gnused gnugrep libarchive wl-clipboard];
    text = builtins.readFile ./fileops.sh;
  };

  # Раздел «Память»: размеры и очистка данных приложений. nix и flatpak —
  # системные (из PATH), чтобы версия совпадала с демоном и установкой.
  pixel-storage = pkgs.writeShellApplication {
    name = "pixel-storage";
    runtimeInputs = with pkgs; [coreutils findutils gawk gnugrep gnused procps];
    text = builtins.readFile ./storage.sh;
  };

  # Каталог «Магазина»: индекс пакетов Nix из ревизий flake.lock и поиск
  # Flatpak. nix и flatpak — системные (из PATH).
  pixel-store = pkgs.writeShellApplication {
    name = "pixel-store";
    runtimeInputs = with pkgs; [coreutils findutils gawk gnugrep jq curl python3];
    text = "appstream_py=${./store-appstream.py}\n" + builtins.readFile ./store.sh;
  };

  # Исходные метрики ресурсов: PSS/USS по группам процессов, память, VRAM, CPU
  pixel-metrics = pkgs.writeShellApplication {
    name = "pixel-metrics";
    runtimeInputs = with pkgs; [coreutils findutils gnused gawk jq];
    text = builtins.readFile ./metrics.sh;
  };

  # Бэкенд «Диспетчера задач» и раздела «Настройки → Службы»:
  # живая телеметрия ЦП, ОЗУ, ГПУ (3D, копирование, видеодекодер, видеокодер, VRAM),
  # дисков, сети, процессов, автозагрузки и служб systemd.
  pixel-taskman = pkgs.writeShellApplication {
    name = "pixel-taskman";
    runtimeInputs = with pkgs; [coreutils procps util-linux pciutils systemd hyprland python3];
    text = ''
      exec ${lib.getExe pkgs.python3} ${./taskman.py} "$@"
    '';
  };

  # Бэкенд «Pixel Proton»: глобальные флаги Proton, сканер Steam-игр и подмена DLL (DLSS/FSR/XeSS)
  pixel-proton = pkgs.writeShellApplication {
    name = "pixel-proton";
    runtimeInputs = with pkgs; [coreutils python3];
    text = ''
      exec ${lib.getExe pkgs.python3} ${./proton.py} "$@"
    '';
  };

  # Автоматическое монтирование всех внутренних и внешних дисков/SSD (как в Windows):
  # при входе в сессию и при подключении нового накопителя монтирует все разделы
  # с файловыми системами (кроме swap, EFI System Partition и служебных разделов).
  pixel-automount = pkgs.writeShellApplication {
    name = "pixel-automount";
    runtimeInputs = with pkgs; [coreutils util-linux udisks jq systemd gnugrep];
    text = ''
      mount_all() {
        lsblk -J -o PATH,TYPE,FSTYPE,MOUNTPOINTS,PARTTYPE 2>/dev/null |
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

      mount_all

      udevadm monitor --udev --subsystem-match=block | while IFS= read -r line; do
        case "$line" in
          *" add "*|*" change "*)
            sleep 0.5
            mount_all
            ;;
        esac
      done
    '';
  };

  # Ярлык «Календаря»: без файла — открыть, с .ics — импортировать
  # «Магазин» по ссылке appstream://<id> (кнопка «Установить» на Flathub)
  # или просто открыть
  pixel-store-open = pkgs.writeShellScriptBin "pixel-store-open" ''
    if [ $# -gt 0 ] && [ -n "$1" ]; then exec pixel-shell store app "$1"; fi
    exec pixel-shell store open
  '';

  # Отправить файлы через Quick Share: pixel-share <файл>…
  pixel-share = pkgs.writeShellScriptBin "pixel-share" ''
    exec pixel-shell quickshare send "$(printf '%s\n' "$@")"
  '';

  pixel-calendar = pkgs.writeShellScriptBin "pixel-calendar" ''
    if [ $# -gt 0 ]; then exec pixel-shell calendar importFile "$1"; fi
    exec pixel-shell calendar open
  '';

  # Напоминания календаря — своей службой, независимо от оболочки
  # Тема и виджеты MD3E — отдельная библиотека (md3e/), оболочка
  # подключает её через QML_IMPORT_PATH
  md3e = pkgs.callPackage ./md3e/package.nix {};
  # Свои значки приложений оболочки (icons/)
  icons = pkgs.callPackage ./icons/package.nix {};

  pixel-reminders = pkgs.writeShellApplication {
    name = "pixel-reminders";
    runtimeInputs = with pkgs; [coreutils gnugrep jq libnotify];
    text = builtins.readFile ./reminders.sh;
  };

  # Скриншоты: area | full | window. Картинка — в буфер и в уведомление.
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
          geom=$(hyprctl activewindow -j | jq -r '"\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')
          grim -g "$geom" "$f"; what="Скриншот окна" ;;
        *) echo "pixel-screenshot area|full|window" >&2; exit 1 ;;
      esac
      wl-copy < "$f"
      mkdir -p "$HOME/Pictures/Screenshots"
      saved="$HOME/Pictures/Screenshots/$(date +%F_%H-%M-%S).png"
      cp "$f" "$saved"
      body="Скопирован в буфер обмена и сохранён в Pictures/Screenshots"
      # Служба Quick Share запущена — кнопка «Отправить на телефон»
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

  # Запись экрана: повторный вызов останавливает.
  #   pixel-record [screen[:МОНИТОР]|area|window] [system|mic|none]
  # Без аргументов — что выбрано последним в оболочке (record.env).
  # Параметры (кадры, кодек, качество, папка) — из «Настройки → Экран».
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
        *) area="screen:$area" ;; # старый вызов: pixel-record <монитор> [mic]
      esac

      what="Весь экран"
      case "$area" in
        area)
          geom=$(slurp -b 00000099 -c ffffff -w 2 -f "%wx%h+%x+%y") || exit 0
          target=(-w region -region "$geom"); what="Область" ;;
        window)
          geom=$(hyprctl activewindow -j | jq -r '"\(.size[0])x\(.size[1])+\(.at[0])+\(.at[1])"')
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
      # оболочка узнаёт о записи отсюда, а не опросом pidof: «started» сразу,
      # «stopped» — когда рекордер завершится (остановкой или сбоем)
      (
        gpu-screen-recorder "''${target[@]}" -f "$REC_FPS" "''${args[@]}" -k "$REC_CODEC" -q "$REC_QUALITY" \
          -cursor "$REC_CURSOR" -c "$REC_CONTAINER" -o "$file" || true
        pixel-shell record stopped >/dev/null 2>&1 || true
      ) &
      pixel-shell record started >/dev/null 2>&1 || true
      notify-send -a "Запись экрана" -i camera-video "Запись начата" "$what, $label · ''${REC_CODEC^^}, $REC_FPS кадров/с"
    '';
  };

  # «Обвести и найти» и перевод экрана вынесены в ./lens.nix
  inherit (import ./lens.nix {inherit pkgs lib;}) pixel-lens;

  # Пересборка из «Настройки → Система». Сборка идёт от пользователя
  # (flake лежит в домашней папке, root на чужой git-репозиторий ругается),
  # а переключение — через pkexec, пароль спрашивает агент polkit оболочки.
  # Строки «::stage …» — подписи этапов для интерфейса, «@nix {…}» —
  # события Nix (--log-format internal-json), из них считается прогресс.
  pixel-rebuild = pkgs.writeShellApplication {
    name = "pixel-rebuild";
    # Команды для pkexec намеренно в одинарных кавычках: $1 раскрывает
    # уже bash под root, а не этот скрипт.
    excludeShellChecks = ["SC2016"];
    runtimeInputs = with pkgs; [coreutils git systemd];
    text = ''
      mode=''${1:-switch}
      flake="${flake}"
      host="${hostname}"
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

      # Флейк видит только файлы, известные git, — новый system.json
      # без этого был бы невидим для сборки.
      git add --intent-to-add system.json 2>/dev/null || true

      # internal-json: оболочка разбирает события Nix и рисует прогресс
      echo "::stage Собираю систему…"
      out=$(nix build --no-link --print-out-paths --log-format internal-json "$flake#nixosConfigurations.$host.config.system.build.toplevel")
      echo "Собрано: $out"

      if [ "$mode" = build ]; then
        echo "::stage Сборка прошла без ошибок"
        exit 0
      fi

      # Профиль хранит всё поколение. При switch активируем вариант текущей
      # видеокарты, при boot ставим основное поколение со всеми специализациями.
      target="$out"
      if [ "$mode" = switch ]; then
        if [ -r /run/current-system/etc/pixel-gpu ]; then
          gpu=$(cat /run/current-system/etc/pixel-gpu)
        else
          gpu=$(cat "$out/etc/pixel-gpu")
        fi
        case "$gpu" in amd|nvidia) ;; *) exit 1 ;; esac
        if [[ $(cat "$out/etc/pixel-gpu") != "$gpu" ]]; then
          target="$out/specialisation/$gpu"
        fi
        if [[ ! -x "$target/bin/switch-to-configuration" || $(cat "$target/etc/pixel-gpu") != "$gpu" ]]; then
          echo "::stage В новом поколении отсутствует профиль $gpu"
          exit 1
        fi
      fi

      # Настройка порталов до переключения: xdg-desktop-portal — служба
      # systemd --user, switch её не перезапускает, и она жила бы со старой
      # (например, без своего диалога выбора файлов)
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
in {
  imports = [./desktop-entries.nix];

  # `import Pixel.MD3E` в своих QML-приложениях и `qs -c pixel` из терминала
  home.sessionVariables.QML_IMPORT_PATH = "${md3e}/${md3e.qmlPath}";

  home.packages = [
    icons
    quickshell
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

  # QML по файлам (recursive), чтобы рядом можно было положить
  # сгенерированный common/Nix.qml.
  xdg.configFile."quickshell/pixel" = {
    source = ./qml;
    recursive = true;
  };
  xdg.configFile."quickshell/pixel/common/Nix.qml".text = nixQml;
  xdg.configFile."quickshell/pixel/shaders".source = shaders;

  systemd.user.services.pixel-shell = {
    Unit = {
      Description = "Pixel Shell (Quickshell)";
      PartOf = ["graphical-session.target" "hyprland-session.target"];
      After = ["graphical-session.target"];
      X-Restart-Triggers = ["${./qml}" "${md3e}" "${matugenFull}" "${shaders}"];
    };
    Service = {
      ExecStart = "${lib.getExe quickshell} -c pixel";
      Restart = "on-failure";
      RestartSec = 1;
      # QS_ICON_THEME — тема значков из «Настройки → Обои и стиль»
      EnvironmentFile = "-${stateDir}/env";
      # Приложения запускаются в своих scope (systemd-run), так что
      # перезапуск оболочки их не трогает.
      Environment = [
        "QT_QPA_PLATFORM=wayland"
        # На NVIDIA Qt6 с OpenGL принудительно откатывается на `basic` render loop
        # (QTBUG-95817) с фиксированным таймером ~60 FPS без VSync — отсюда рывки
        # анимаций и прокрутки на 100 Гц. Vulkan RHI включает нативный threaded loop
        # на полной частоте монитора (100 Гц) без лагов.
        "QSG_RHI_BACKEND=vulkan"
        # Страховка: не допускаем инжект Vulkan-слоя MangoHud в Qt6-оболочку,
        # иначе libMangoHud может крашить Qt6 при пересоздании swapchain.
        "MANGOHUD=0"
        "DISABLE_MANGOHUD=1"
        "QML_IMPORT_PATH=${md3e}/${md3e.qmlPath}"
        # Mesa на каждый GL-контекст (у каждого окна оболочки свой) заводит
        # поток glthread и поток драйвера (u_threaded_context) со своими
        # буферами: при 20 окнах это ~90 потоков и сотни МБ. Оболочке,
        # которая рисует мало, они не дают выигрыша — отключаем.
        "mesa_glthread=false"
        "GALLIUM_THREAD=0"
        "QML_DISK_CACHE=aot,qmlc"
        "PATH=${lib.makeBinPath (with pkgs; [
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
        ])}:/run/wrappers/bin:${config.home.homeDirectory}/.nix-profile/bin:/etc/profiles/per-user/${config.home.username}/bin:/var/lib/flatpak/exports/bin:/run/current-system/sw/bin"
      ];
    };
    Install.WantedBy = ["hyprland-session.target"];
  };

  # Напоминания календаря: читают ~/.local/state/pixel-calendar/reminders.json,
  # который пишет оболочка; работают и пока оболочка перезапускается.
  systemd.user.services.pixel-reminders = {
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
    Install.WantedBy = ["hyprland-session.target"];
  };

  # Автоматическое монтирование всех дисков, разделов и SSD (как в Windows)
  systemd.user.services.pixel-automount = {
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
    Install.WantedBy = ["hyprland-session.target"];
  };

  # История буфера обмена для Super+V
  services.cliphist = {
    enable = true;
    allowImages = true;
    systemdTargets = ["hyprland-session.target"];
  };

  # Каталоги, куда оболочка пишет сама.
  home.activation.pixelShellDirs = lib.hm.dag.entryAfter ["writeBoundary"] ''
    run mkdir -p "${stateDir}" "${configHome}/hypr/shell" "${config.home.homeDirectory}/Pictures/Wallpapers"
  '';
}
