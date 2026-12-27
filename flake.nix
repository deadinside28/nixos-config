{
  description = "My Gaming NixOS with CachyOS Kernel via Chaotic-Nyx and standalone Pixel Shell flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";

    cpak = {
      url = "github:Containerpak/cpak/v2";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Самостоятельный flake Pixel Shell (+ Pixel.MD3E, pixel-portal, pixel-quickshare,
    # вынесенные процессы app-files/store/notes/calendar и Pixel Greeter).
    # При выносе в отдельный GitHub-репозиторий достаточно заменить на:
    #   url = "github:deadinside28/pixel-shell";
    pixel-shell = {
      url = "path:./pixel-shell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Google Antigravity 2.0 (агентский менеджер + IDE + CLI с автообновлением)
    antigravity-nix = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-flatpak.url = "github:gmodena/nix-flatpak";

    # База "какой файл в каком пакете" для nix-locate
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    self,
    nixpkgs,
    chaotic,
    pixel-shell,
    antigravity-nix,
    home-manager,
    nix-flatpak,
    nix-index-database,
    cpak,
    ...
  }: let
    inherit (nixpkgs) lib;

    # Первая точка правды — пользователь. Один на все машины; прокидывается в
    # модули через specialArgs, чтобы имя не было зашито по конфигу.
    username = "deadinside";

    # Где лежит этот flake на машине. Его правит и пересобирает оболочка
    # («Настройки → Система», обновления). Клонировал в другое место —
    # поменяй здесь.
    configDir = "/home/${username}/nixos-config";

    # Вторая точка правды — внешний вид. Один и тот же набор значений
    # уезжает и в системные модули, и в home-manager, и в оверрайды
    # Flatpak, чтобы шрифт с курсором совпадали везде, а не в трёх местах
    # по отдельности.
    appearance = {
      uiFont = "Google Sans";
      uiFontStyle = "Medium"; # начертание: Regular / Medium / Bold
      uiFontSize = 12;
      monoFont = "JetBrainsMono Nerd Font";
      monoFontSize = 12;
      monoFontStyle = "Medium"; # Regular / Medium / SemiBold / Bold
      termFontSize = 16; # у терминала свой кегль
      cursorTheme = "Adwaita";
      cursorSize = 24;
    };

    # Третья точка правды — системные настройки из GUI. Файл правит
    # оболочка («Настройки → Система»), руками его тоже можно править.
    # Ключи и значения по умолчанию — в modules/system/gui-settings.nix.
    sys = lib.importJSON ./system.json;

    # Машины. Каждая папка в hosts/ — отдельный хост, имя папки становится
    # именем хоста (networking.hostName) и именем конфигурации:
    #   sudo nixos-rebuild switch --flake .#<имя>
    hostNames = builtins.attrNames (
      lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./hosts)
    );

    mkHost = hostname: let
      host = import ./hosts/${hostname}/host.nix;
    in
      lib.nixosSystem {
        specialArgs = {inherit username configDir hostname host appearance sys pixel-shell;};
        modules = [
          chaotic.nixosModules.default
          pixel-shell.nixosModules.default
          ({pkgs, ...}: {
            boot.kernelPackages = pkgs.linuxPackages_cachyos-eac-bin;
            nixpkgs.overlays = [antigravity-nix.overlays.default];
          })

          ./hosts/${hostname}
          ./configuration.nix

          nix-flatpak.nixosModules.nix-flatpak
          nix-index-database.nixosModules.nix-index
          cpak.nixosModules.default

          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.backupFileExtension = "backup";
            home-manager.extraSpecialArgs = {inherit username configDir hostname host appearance sys pixel-shell;};
            home-manager.users.${username} = import ./home.nix;
          }
        ];
      };
  in {
    nixosConfigurations = lib.genAttrs hostNames mkHost;
    packages.x86_64-linux =
      pixel-shell.packages.x86_64-linux
      // {
        pixel-keyring = nixpkgs.legacyPackages.x86_64-linux.callPackage ./modules/keyring {};
      };

    # Все проверки из самостоятельного flake pixel-shell + проверка реального
    # Nix.qml, сгенерированного из конфигурации nixosConfigurations.<host>.
    checks.x86_64-linux = let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      md3e = pixel-shell.packages.x86_64-linux.md3e;
      hm = self.nixosConfigurations.${builtins.head hostNames}.config.home-manager.users.${username};
      nixQml = pkgs.writeText "Nix.qml" hm.xdg.configFile."quickshell/pixel/common/Nix.qml".text;
      cfg = pkgs.runCommand "pixel-shell-qml" {} ''
        cp -r ${pixel-shell}/qml $out
        chmod -R u+w $out
        cp ${nixQml} $out/common/Nix.qml
      '';
    in
      pixel-shell.checks.x86_64-linux
      // {
        shell-load = pkgs.runCommand "pixel-shell-load-test" {
          nativeBuildInputs = with pkgs; [bash coreutils gnugrep gnused];
        } ''
          bash ${pixel-shell}/load-test.sh ${pkgs.quickshell}/bin/quickshell ${pkgs.sway-unwrapped}/bin/sway ${cfg} ${md3e}/${md3e.qmlPath}
          touch $out
        '';
      };
  };
}
