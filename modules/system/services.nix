# Фоновые сервисы: звук, диски (автомонтирование как в Windows), печать, ключи, Flatpak, контейнеры.
# Что включено, а что нет (печать, Docker, Bluetooth…), решает system.json —
# см. gui-settings.nix. Здесь только то, без чего система не живёт.
{...}: {
  services.gvfs.enable = true; # Корзина, сетевые диски и MTP
  services.udisks2.enable = true; # Монтирование внутренних и внешних дисков/SSD

  # Поддержка всех частых файловых систем (включая NTFS через драйвер ядра ntfs3 и exFAT)
  boot.supportedFilesystems = ["ntfs" "exfat" "ext4" "btrfs" "vfat" "xfs" "f2fs"];

  # Разрешаем пользователю (группы wheel и users) монтировать и размонтировать
  # любые внутренние и внешние диски/SSD через udisks2 без запроса пароля (как в Windows).
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if ((action.id == "org.freedesktop.udisks2.filesystem-mount-system" ||
           action.id == "org.freedesktop.udisks2.filesystem-mount" ||
           action.id == "org.freedesktop.udisks2.filesystem-mount-other-seat" ||
           action.id == "org.freedesktop.udisks2.filesystem-unmount-others" ||
           action.id == "org.freedesktop.udisks2.encrypted-unlock-system" ||
           action.id == "org.freedesktop.udisks2.encrypted-unlock" ||
           action.id == "org.freedesktop.udisks2.eject-media-system" ||
           action.id == "org.freedesktop.udisks2.eject-media" ||
           action.id == "org.freedesktop.udisks2.power-off-drive-system" ||
           action.id == "org.freedesktop.udisks2.power-off-drive") &&
          (subject.isInGroup("wheel") || subject.isInGroup("users"))) {
        return polkit.Result.YES;
      }
    });
  '';

  # Хранилище ключей: разблокируется паролем при входе через greetd
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.greetd.enableGnomeKeyring = true;

  services.ollama.enable = true;

  # Цель сессии Hyprland. Её запускает hyprland.lua при старте, а за ней
  # поднимаются оболочка (pixel-shell.service из home-manager), история
  # буфера обмена, автомонтирование дисков и стандартный автозапуск приложений.
  systemd.user.targets.hyprland-session = {
    description = "Hyprland Session Target";
    requires = ["graphical-session.target"];
    after = ["graphical-session.target"];
    wants = ["xdg-desktop-autostart.target"];
  };

  # Список приложений и автообновление — в system.json
  services.flatpak = {
    enable = true;
    update.auto.onCalendar = "weekly";
  };

  services.cpak.enable = true;

  # Звук (PipeWire)
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };
}
