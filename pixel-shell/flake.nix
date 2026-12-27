{
  description = "Pixel Shell — Material 3 Expressive desktop shell for Hyprland (Quickshell + Pixel.MD3E + pixel-portal + pixel-quickshare)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = {
    self,
    nixpkgs,
  }: let
    inherit (nixpkgs) lib;
    systems = ["x86_64-linux" "aarch64-linux"];
    forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
  in {
    nixosModules = {
      default = import ./nixos.nix;
      pixel-shell = import ./nixos.nix;
    };

    homeManagerModules = {
      default = import ./home-manager.nix;
      pixel-shell = import ./home-manager.nix;
    };

    packages = forAllSystems (pkgs: let
      md3e = pkgs.callPackage ./md3e/package.nix {};
      icons = pkgs.callPackage ./icons/package.nix {};
      portal = pkgs.callPackage ./portal/package.nix {};
      qt-portal-theme = pkgs.callPackage ./qt-portal-theme/package.nix {};
      quickshare = pkgs.callPackage ./quickshare/package.nix {};
      lensPkgs = import ./lens.nix {inherit pkgs lib;};
      shaders = pkgs.runCommand "pixel-shell-shaders" {nativeBuildInputs = [pkgs.qt6.qtshadertools];} ''
        mkdir -p $out
        for f in ${./shaders}/*.frag; do
          qsb --qt6 -o "$out/$(basename "$f").qsb" "$f"
        done
      '';
      greeter = pkgs.runCommand "pixel-greeter" {} ''
        install -Dm444 ${./greeter/shell.qml} $out/share/pixel-greeter/shell.qml
      '';
    in {
      inherit md3e icons portal qt-portal-theme quickshare shaders greeter;
      lens = lensPkgs.pixel-lens;
      lens-ocr = lensPkgs.pixel-lens-ocr;
      default = pkgs.symlinkJoin {
        name = "pixel-shell-components";
        paths = [md3e icons portal qt-portal-theme quickshare lensPkgs.pixel-lens greeter];
      };
    });

    checks = forAllSystems (pkgs: let
      testSh = name: deps:
        pkgs.runCommand "pixel-${name}-test" {nativeBuildInputs = deps;} ''
          bash ${./.}/${name}-test.sh ${./.}/${name}.sh
          touch $out
        '';
      md3e = pkgs.callPackage ./md3e/package.nix {};
      portalPkg = pkgs.callPackage ./portal/package.nix {};
      theme = pkgs.callPackage ./qt-portal-theme/package.nix {};
    in {
      fileops = testSh "fileops" (with pkgs; [bash coreutils findutils gnused gnugrep libarchive]);
      storage = testSh "storage" (with pkgs; [bash coreutils findutils gnused gnugrep gawk]);
      store = testSh "store" (with pkgs; [bash coreutils findutils gnused gnugrep gawk jq python3]);
      reminders = testSh "reminders" (with pkgs; [bash coreutils gnugrep jq]);

      proton = pkgs.runCommand "pixel-proton-test" {nativeBuildInputs = [pkgs.python3];} ''
        python3 ${./proton-test.py} ${./proton.py}
        touch $out
      '';

      calendar = pkgs.runCommand "pixel-calendar-test" {nativeBuildInputs = [pkgs.nodejs];} ''
        TZ=Europe/Berlin node ${./calendar-test.js} ${./qml/services/calendar.js}
        touch $out
      '';

      portal = pkgs.runCommand "pixel-portal-test" {
        nativeBuildInputs = [pkgs.dbus (pkgs.python3.withPackages (ps: [ps.dbus-next]))];
      } ''
        sed "s|<listen>.*</listen>|<listen>unix:tmpdir=$TMPDIR</listen>|" \
          ${pkgs.dbus}/share/dbus-1/session.conf > bus.conf
        dbus-run-session --config-file=bus.conf -- python3 ${./portal/test_portal.py} ${./portal/pixel-portal.py}
        touch $out
      '';

      portal-qt = let
        qtPlugins = lib.makeSearchPath "lib/qt-6/plugins" (with pkgs.qt6; [qtbase qtwayland qtdeclarative]);
        dataDirs = lib.concatStringsSep ":" [
          "${pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${pkgs.gsettings-desktop-schemas.name}"
          "${pkgs.gtk3}/share/gsettings-schemas/${pkgs.gtk3.name}"
        ];
      in
        pkgs.runCommand "pixel-portal-qt-test" {
          nativeBuildInputs = with pkgs; [bash coreutils gnugrep dbus python3];
        } ''
          sed "s|<listen>.*</listen>|<listen>unix:tmpdir=$TMPDIR</listen>|" \
            ${pkgs.dbus}/share/dbus-1/session.conf > bus.conf
          dbus-run-session --config-file=bus.conf -- bash ${./portal/qt-e2e.sh} \
            ${pkgs.sway-unwrapped}/bin/sway ${pkgs.xdg-desktop-portal}/libexec/xdg-desktop-portal \
            ${portalPkg} ${pkgs.qt6.qtdeclarative}/bin/qml ${qtPlugins} \
            ${pkgs.qt6.qtdeclarative}/lib/qt-6/qml ${dataDirs} ${theme}/lib/qt-6/plugins
          touch $out
        '';

      md3e = let
        qt = pkgs.qt6;
      in
        pkgs.runCommand "pixel-md3e-test" {
          FONTCONFIG_FILE = pkgs.makeFontsConf {fontDirectories = [pkgs.dejavu_fonts];};
        } ''
          mkdir -p state/pixel-shell
          echo '{"darkMode": false, "uiFontSize": 13}' > state/pixel-shell/settings.json
          export LANG=C.UTF-8 HOME=$PWD XDG_STATE_HOME=$PWD/state QT_QPA_PLATFORM=offscreen \
            QT_PLUGIN_PATH=${qt.qtbase}/lib/qt-6/plugins QML_XHR_ALLOW_FILE_READ=1 QT_FORCE_STDERR_LOGGING=1 \
            QML_IMPORT_PATH=${qt.qtdeclarative}/lib/qt-6/qml:${md3e}/${md3e.qmlPath}
          ${qt.qtdeclarative}/bin/qml ${md3e}/share/pixel-md3e/gallery.qml -- --quit --shot=$PWD/shot.png 2>&1 | tee log
          test -s shot.png
          if grep -v "^$" log; then echo "md3e: предупреждения QML"; exit 1; fi
          touch $out
        '';

      shell-load = let
        nixQml = pkgs.writeText "Nix.qml" ''
          pragma Singleton
          import Quickshell
          Singleton {
              readonly property string uiFont: "Google Sans"
              readonly property string uiFontStyle: "Medium"
              readonly property int uiFontSize: 12
              readonly property string monoFont: "JetBrainsMono Nerd Font"
              readonly property string monoFontStyle: "Medium"
              readonly property int monoFontSize: 12
              readonly property string terminal: "kitty"
              readonly property string matugen: "matugen"
              readonly property string fileops: "pixel-fileops"
              readonly property string storage: "pixel-storage"
              readonly property string store: "pixel-store"
              readonly property string taskman: "pixel-taskman"
              readonly property string proton: "pixel-proton"
              readonly property string matugenConfig: ""
              readonly property string matugenShellConfig: ""
              readonly property string flake: "/tmp/flake"
              readonly property string hostname: "nixos"
              readonly property string quickshellVersion: "${pkgs.quickshell.version}"
              readonly property bool quickShare: true
              readonly property bool scx: true
              readonly property var hostMonitors: []
          }
        '';
        cfg = pkgs.runCommand "pixel-shell-qml" {} ''
          cp -r ${./qml} $out
          chmod -R u+w $out
          cp ${nixQml} $out/common/Nix.qml
        '';
      in
        pkgs.runCommand "pixel-shell-load-test" {
          nativeBuildInputs = with pkgs; [bash coreutils gnugrep gnused];
        } ''
          bash ${./load-test.sh} ${pkgs.quickshell}/bin/quickshell ${pkgs.sway-unwrapped}/bin/sway ${cfg} ${md3e}/${md3e.qmlPath}
          touch $out
        '';

      quickshare = pkgs.callPackage ./quickshare/package.nix {};
    });
  };
}
