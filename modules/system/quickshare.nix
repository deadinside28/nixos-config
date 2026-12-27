# Quick Share с Android: подключается из самостоятельного flake pixel-shell
# (pixel-shell/nixos.nix). Управляется из system.json («Настройки → Система»).
{config, ...}: {
  services.pixel-shell.quickShare.enable = config.pixel.system.services.quickShare;
}
