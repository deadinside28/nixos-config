{
  username,
  configDir,
  hostname,
  host,
  appearance,
  osConfig,
  pkgs,
  pixel-shell,
  ...
}: {
  imports = [
    pixel-shell.homeManagerModules.default
    ./modules/hyprland/default.nix
    ./modules/hyprland/host.nix
    ./modules/terminal.nix
    ./modules/btop.nix
    ./modules/appearance.nix
    ./modules/cpak-policy.nix
  ];

  programs.pixel-shell = {
    enable = true;
    flakeDir = configDir;
    inherit hostname appearance;
    hostMonitors = host.monitors;
    quickShare = osConfig.pixel.system.services.quickShare;
    scx = osConfig.pixel.system.services.scx;
  };

  home.username = username;
  home.packages = [(pkgs.callPackage ./modules/keyring {})];
  home.homeDirectory = "/home/${username}";
  home.stateVersion = "26.11";

  programs.home-manager.enable = true;
}
