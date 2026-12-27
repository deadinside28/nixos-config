{pkgs, appearance, ...}: let
  # Векторный логотип NixOS в пастельном акценте MD3E (512×512 PNG) для
  # Kitty graphics protocol (kitty-direct): чёткий при любой ширине терминала.
  nixosLogoPng = pkgs.runCommand "pixel-fastfetch-nixos-logo.png" {
    nativeBuildInputs = [pkgs.librsvg];
  } ''
    sed 's/#ffffff/#b1c6ff/gi' ${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake-white.svg > logo.svg
    rsvg-convert -w 512 -h 512 logo.svg -o $out
  '';
in {
  # --- Терминал Kitty ---
  programs.kitty = {
    enable = true;
    # Был "Noto Sans Mono CJK SC" — это китайский шрифт: латиница и кириллица
    # в нём нарисованы под иероглифы (шире, другие вертикальные метрики,
    # плохой хинтинг на мелких кеглях). Отсюда ощущение «что-то не так».
    # Теперь берём тот же моноширинный, что и весь остальной интерфейс.
    font = {
      name = appearance.monoFont;
      size = appearance.termFontSize;
    };
    settings = {
      confirm_os_window_close = 0;
      remember_window_size = false;
    };
    extraConfig = ''
      # Цвета из обоев: файл пишет matugen оболочки. globinclude не
      # ругается, пока файла ещё нет (до первой смены обоев).
      globinclude pixel-theme.conf
      # Моноширинный шрифт из «Настройки → Обои и стиль → Шрифт»
      globinclude pixel-font.conf
      allow_remote_control socket-only
      listen_on unix:@pixel-kitty
    '';
  };

  # --- Fastfetch конфиг (карточки Bento в стиле MD3E) ---
  xdg.configFile."fastfetch/config.jsonc".text = ''
    {
      "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
      "logo": {
        "type": "kitty-direct",
        "source": "${nixosLogoPng}",
        "width": 22,
        "height": 11,
        "padding": {
          "top": 4,
          "left": 1,
          "right": 2
        }
      },
      "display": {
        "separator": "",
        "size": {
          "ndigits": 1
        },
        "freq": {
          "spaceBeforeUnit": "never"
        },
        "percent": {
          "type": 9,
          "color": {
            "green": "green",
            "yellow": "yellow",
            "red": "red"
          }
        },
        "constants": [
          "──────────────────────────────────────────",
          "\u001b[90m│\u001b[42C│\u001b[42D\u001b[0m"
        ]
      },
      "modules": [
        {
          "type": "custom",
          "format": "{#90}╭─ {#34}System {#90}─────────────────────────────────╮{#}"
        },
        {
          "type": "os",
          "key": "{$2}{#34}  {#}",
          "format": "{pretty-name}"
        },
        {
          "type": "kernel",
          "key": "{$2}{#34}  {#}",
          "format": "{sysname} {release}"
        },
        {
          "type": "packages",
          "key": "{$2}{#34}󰏖  {#}",
          "format": "{nix-all} nix{?flatpak-all} · {flatpak-all} flatpak{?}{?appimage} · {appimage} appimage{?}"
        },
        {
          "type": "shell",
          "key": "{$2}{#34}  {#}",
          "format": "{pretty-name} {version}"
        },
        {
          "type": "custom",
          "format": "{#90}╰{$1}╯{#}"
        },
        {
          "type": "custom",
          "format": "{#90}╭─ {#34}Desktop {#90}────────────────────────────────╮{#}"
        },
        {
          "type": "wm",
          "key": "{$2}{#34}  {#}",
          "format": "{pretty-name} {version}"
        },
        {
          "type": "theme",
          "key": "{$2}{#34}󰉼  {#}",
          "format": "{?theme1}{theme1}{?}{/theme1}{theme2}{/}"
        },
        {
          "type": "icons",
          "key": "{$2}{#34}󰀻  {#}",
          "format": "{?icons1}{icons1}{?}{/icons1}{icons2}{/}"
        },
        {
          "type": "terminal",
          "key": "{$2}{#34}  {#}",
          "format": "{pretty-name} {version}"
        },
        {
          "type": "custom",
          "format": "{#90}╰{$1}╯{#}"
        },
        {
          "type": "custom",
          "format": "{#90}╭─ {#34}Hardware {#90}───────────────────────────────╮{#}"
        },
        {
          "type": "cpu",
          "key": "{$2}{#34}  {#}",
          "format": "{name} @ {freq-max}"
        },
        {
          "type": "gpu",
          "key": "{$2}{#34}󰢮  {#}",
          "format": "{vendor} {name}"
        },
        {
          "type": "memory",
          "key": "{$2}{#34}  {#}",
          "format": "{used} / {total} ({percentage})"
        },
        {
          "type": "disk",
          "key": "{$2}{#34}  {#}",
          "folders": "/",
          "format": "{size-used} / {size-total} ({size-percentage}) · {filesystem}"
        },
        {
          "type": "display",
          "key": "{$2}{#34}󰍹  {#}",
          "compactType": "original-with-refresh-rate"
        },
        {
          "type": "custom",
          "format": "{#90}╰{$1}╯{#}"
        },
        {
          "type": "colors",
          "paddingLeft": 2,
          "symbol": "circle"
        }
      ]
    }
  '';

  # --- Настройка Fish ---
  programs.fish = {
    enable = true;
    interactiveShellInit = ''
      set -g fish_greeting ""
      if not contains -- "$TERM_PROGRAM" vscode zed
          fastfetch
      end
    '';
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true; # Сильно ускоряет загрузку flakes
  };
}
