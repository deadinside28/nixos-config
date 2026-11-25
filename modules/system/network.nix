# Сеть, брандмауэр, время и локаль.
{hostname, ...}: {
  networking = {
    hostName = hostname; # из flake.nix
    networkmanager.enable = true;
    # Открытые порты (59999 — MoonDeck Buddy) задаются в system.json;
    # порты Sunshine открывает его собственный openFirewall.
  };

  # Обнаружение в локальной сети (Sunshine / MoonDeck)
  # Включается в system.json. В NixOS 26.11 опции publish.* переехали в settings.publish.*
  services.avahi = {
    nssmdns4 = true;
    settings.publish = {
      disable-publishing = false;
      publish-addresses = true;
      disable-user-service-publishing = false;
    };
  };

  # Часовой пояс и язык — в system.json (modules/system/gui-settings.nix).
}
