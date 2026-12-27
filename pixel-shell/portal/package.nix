# pixel-portal — backend xdg-desktop-portal FileChooser (pixel-portal.py).
# Не привязан к конкретному имени пользователя: ищет pixel-shell в PATH,
# ~/.nix-profile/bin, /etc/profiles/per-user/$USER/bin и /run/current-system/sw/bin.
{
  lib,
  writeTextDir,
  python3,
  makeWrapper,
  runCommand,
  symlinkJoin,
  username ? null,
}: let
  py = python3.withPackages (ps: [ps.dbus-next]);
  extraPath =
    lib.optionalString (username != null) "/etc/profiles/per-user/${username}/bin:"
    + "/run/current-system/sw/bin";
  bin = runCommand "pixel-portal-bin" {nativeBuildInputs = [makeWrapper];} ''
    mkdir -p $out/bin $out/libexec
    cp ${./pixel-portal.py} $out/libexec/pixel-portal.py
    makeWrapper ${py}/bin/python3 $out/bin/pixel-portal \
      --add-flags $out/libexec/pixel-portal.py \
      --prefix PATH : ${extraPath}
  '';
in
  symlinkJoin {
    name = "pixel-portal";
    paths = [
      bin
      (writeTextDir "share/xdg-desktop-portal/portals/pixel.portal" ''
        [portal]
        DBusName=org.freedesktop.impl.portal.desktop.pixel
        Interfaces=org.freedesktop.impl.portal.FileChooser
      '')
      (writeTextDir "share/dbus-1/services/org.freedesktop.impl.portal.desktop.pixel.service" ''
        [D-BUS Service]
        Name=org.freedesktop.impl.portal.desktop.pixel
        Exec=${bin}/bin/pixel-portal
      '')
    ];
    meta = {
      description = "xdg-desktop-portal FileChooser backend for Pixel Shell";
      mainProgram = "pixel-portal";
    };
  }
