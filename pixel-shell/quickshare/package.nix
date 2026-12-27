# pixel-quickshare — служба Quick Share (src/main.rs) на rqs_lib из
# open-quickshare. Лицензия GPL-3.0-or-later, как у rqs_lib.
# Подключается в modules/system/quickshare.nix.
{
  lib,
  rustPlatform,
  pkg-config,
  protobuf,
  dbus,
  makeWrapper,
  libnotify,
  wl-clipboard,
  xdg-utils,
  networkmanager,
}:
rustPlatform.buildRustPackage {
  pname = "pixel-quickshare";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [./Cargo.toml ./Cargo.lock ./src];
  };
  cargoLock = {
    lockFile = ./Cargo.lock;
    outputHashes = {
      "rqs_lib-0.11.5" = "sha256-R9EjmDVchXXVIoDdHtoShT42lKUS/+b+CD0mlQ9Q6S4=";
      "mdns-sd-0.10.4" = "sha256-y8pHtG7JCJvmWCDlWuJWJDbCGOheD4PN+WmOxnakbE4=";
      "sys_metrics-0.2.7" = "sha256-hCialGTBTA7QdiqlTV6sBdiXpgDEB+96IWLFV2M+36o=";
    };
  };

  nativeBuildInputs = [pkg-config protobuf makeWrapper];
  buildInputs = [dbus];

  # Обход rust-lang/rust#148922 (never-type fallback в новом rustc) в крейте bluer 0.17.3:
  # явно указываем тип возврата `()` у вызовов call_method / method_call без возвращаемого значения.
  preBuild = ''
    bluer="$NIX_BUILD_TOP/cargo-vendor-dir/bluer-0.17.3/src"
    if [ -d "$bluer" ]; then
      substituteInPlace "$bluer/adapter.rs" \
        --replace-fail 'self.call_method("SetDiscoveryFilter",' 'self.call_method::<_, ()>("SetDiscoveryFilter",' \
        --replace-fail 'self.call_method("StartDiscovery",' 'self.call_method::<_, ()>("StartDiscovery",' \
        --replace-fail 'self.call_method("RemoveDevice",' 'self.call_method::<_, ()>("RemoveDevice",'
      substituteInPlace "$bluer/adv.rs" \
        --replace-fail 'proxy.method_call(MANAGER_INTERFACE, "RegisterAdvertisement",' 'proxy.method_call::<(), _, _, _>(MANAGER_INTERFACE, "RegisterAdvertisement",'
      substituteInPlace "$bluer/agent.rs" \
        --replace-fail 'proxy.method_call(MANAGER_INTERFACE, "RegisterAgent",' 'proxy.method_call::<(), _, _, _>(MANAGER_INTERFACE, "RegisterAgent",' \
        --replace-fail 'proxy.method_call(MANAGER_INTERFACE, "RequestDefaultAgent",' 'proxy.method_call::<(), _, _, _>(MANAGER_INTERFACE, "RequestDefaultAgent",'
      substituteInPlace "$bluer/gatt/local.rs" \
        --replace-fail 'proxy.method_call(MANAGER_INTERFACE, "RegisterApplication",' 'proxy.method_call::<(), _, _, _>(MANAGER_INTERFACE, "RegisterApplication",' \
        --replace-fail '.method_call(MANAGER_INTERFACE, "RegisterApplication",' '.method_call::<(), _, _, _>(MANAGER_INTERFACE, "RegisterApplication",'
      substituteInPlace "$bluer/gatt/remote.rs" \
        --replace-fail 'self.call_method("WriteValue",' 'self.call_method::<_, ()>("WriteValue",' \
        --replace-fail 'self.call_method("StartNotify",' 'self.call_method::<_, ()>("StartNotify",'
      substituteInPlace "$bluer/monitor.rs" \
        --replace-fail 'proxy.method_call(MANAGER_INTERFACE, "RegisterMonitor",' 'proxy.method_call::<(), _, _, _>(MANAGER_INTERFACE, "RegisterMonitor",'
    fi
  '';

  # уведомления согласия, буфер обмена, «Открыть папку»; nmcli — Wi-Fi Direct
  # и точка доступа в rqs_lib
  postInstall = ''
    wrapProgram $out/bin/pixel-quickshare \
      --suffix PATH : ${lib.makeBinPath [libnotify wl-clipboard xdg-utils networkmanager]}
  '';

  meta = {
    description = "Quick Share с Android для Pixel Shell";
    license = lib.licenses.gpl3Plus;
    mainProgram = "pixel-quickshare";
  };
}
