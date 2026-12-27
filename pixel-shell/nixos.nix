# NixOS-модуль Pixel Shell: опциональные системные сервисы —
# Quick Share (pixel-quickshare), портал выбора файлов (pixel-portal +
# qt-portal-theme) и экран входа Pixel Greeter (greetd + Quickshell MD3E).
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.pixel-shell;
  md3e = pkgs.callPackage ./md3e/package.nix {};
  portalPkg = pkgs.callPackage ./portal/package.nix {};
  qtThemePkg = pkgs.callPackage ./qt-portal-theme/package.nix {};
  quicksharePkg = pkgs.callPackage ./quickshare/package.nix {};

  g = cfg.greeter;
  hypr = g.hyprlandPackage;
  greeterHyprMonitors = lib.concatStringsSep "\n" (map (m: let
    mode = m.mode or null;
  in
    if mode == null
    then ''hl.monitor({ output = "${m.name}", mode = "preferred", position = "auto", scale = "auto" })''
    else ''hl.monitor({ output = "${m.name}", mode = "${mode.mode}", position = "${mode.position}", scale = "${toString mode.scale}" })'')
  g.monitors);
  greeterRun = pkgs.writeShellScript "pixel-greeter-run" ''
    ${lib.getExe pkgs.quickshell} -p ${./greeter/shell.qml}
    ${hypr}/bin/hyprctl dispatch 'hl.dsp.exit()'
  '';
  greeterHyprConf = pkgs.writeText "pixel-greeter-hyprland.lua" ''
    ${greeterHyprMonitors}

    hl.config({
      input = {
        kb_layout = "${g.kbLayout}",
        kb_options = "${g.kbOptions}",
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

    hl.layer_rule({
      match = { namespace = "^pixel-greeter$" },
      blur = true,
      ignore_alpha = 0,
    })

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
    unset QT_QPA_PLATFORMTHEME GDK_DEBUG
    export QSG_RHI_BACKEND=vulkan
    export MANGOHUD=0
    export DISABLE_MANGOHUD=1
    export QML_IMPORT_PATH="${md3e}/${md3e.qmlPath}"
    export QML_DISK_CACHE=aot,qmlc
    export XDG_CACHE_HOME=/var/cache/pixel-greeter/cache
    export mesa_glthread=false
    export GALLIUM_THREAD=0
    export XCURSOR_THEME="${g.cursorTheme}"
    export XCURSOR_SIZE="${toString g.cursorSize}"
    export PIXEL_GREETER_USER="${g.user}"
    export PIXEL_GREETER_PRIMARY="${g.primaryMonitor}"
    export PIXEL_GREETER_CMD="${g.sessionCommand}"
    exec ${hypr}/bin/Hyprland --config ${greeterHyprConf}
  '';
in {
  options.services.pixel-shell = {
    quickShare = {
      enable = lib.mkEnableOption "Служба Quick Share с Android (pixel-quickshare)";
      port = lib.mkOption {
        type = lib.types.port;
        default = 47380;
        description = "TCP-порт для входящих передач Quick Share.";
      };
      systemdTarget = lib.mkOption {
        type = lib.types.str;
        default = "hyprland-session.target";
        description = "Пользовательский systemd target для автозапуска службы.";
      };
    };

    portal = {
      enable = lib.mkEnableOption "Портал выбора файлов Pixel Shell (pixel-portal + qt-portal-theme)";
    };

    greeter = {
      enable = lib.mkEnableOption "Графический экран входа Pixel Greeter (greetd + Quickshell MD3E)";
      user = lib.mkOption {
        type = lib.types.str;
        description = "Имя пользователя по умолчанию для входа.";
      };
      sessionCommand = lib.mkOption {
        type = lib.types.str;
        default = "start-hyprland";
        description = "Команда запуска сессии после успешного входа.";
      };
      primaryMonitor = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "Имя основного монитора для формы ввода пароля.";
      };
      monitors = lib.mkOption {
        type = lib.types.listOf lib.types.attrs;
        default = [];
        description = "Список мониторов для Hyprland гритера.";
      };
      cursorTheme = lib.mkOption {
        type = lib.types.str;
        default = "Adwaita";
      };
      cursorSize = lib.mkOption {
        type = lib.types.int;
        default = 24;
      };
      kbLayout = lib.mkOption {
        type = lib.types.str;
        default = "us,ru";
      };
      kbOptions = lib.mkOption {
        type = lib.types.str;
        default = "grp:alt_shift_toggle";
      };
      hyprlandPackage = lib.mkOption {
        type = lib.types.package;
        default = config.programs.hyprland.package;
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.quickShare.enable {
      environment.systemPackages = [quicksharePkg];

      systemd.user.services.pixel-quickshare = {
        description = "Quick Share с Android";
        partOf = ["graphical-session.target"];
        after = ["graphical-session.target"];
        wantedBy = [cfg.quickShare.systemdTarget];
        serviceConfig = {
          ExecStart = "${lib.getExe quicksharePkg} --port ${toString cfg.quickShare.port}";
          Restart = "on-failure";
          RestartSec = 1;
          TimeoutStopSec = 10;
        };
      };

      networking.firewall = {
        allowedTCPPorts = [cfg.quickShare.port];
        allowedUDPPorts = [5353];
      };
    })

    (lib.mkIf cfg.portal.enable {
      xdg.portal.extraPortals = [portalPkg];
      environment.sessionVariables = {
        QT_QPA_PLATFORMTHEME = lib.mkForce "xdgdesktopportal";
        QT_PLUGIN_PATH = "${qtThemePkg}/lib/qt-6/plugins";
        GDK_DEBUG = "portals";
      };
    })

    (lib.mkIf g.enable {
      services.greetd = {
        enable = true;
        useTextGreeter = false;
        settings.default_session = {
          command = toString startGreeter;
          user = "greeter";
        };
      };
      systemd.services.greetd = {
        after = ["systemd-user-sessions.service" "plymouth-start.service"];
        serviceConfig = {
          StandardOutput = "journal";
          StandardError = "journal";
        };
      };
      systemd.tmpfiles.rules = [
        "d /var/cache/pixel-greeter 0755 ${g.user} users -"
        "d /var/cache/pixel-greeter/cache 0755 greeter greeter -"
      ];
    })
  ];
}
