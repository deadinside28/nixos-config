{writeShellApplication, python3, systemd, coreutils}:
let
  python = python3.withPackages (ps: [ps.secretstorage]);
in writeShellApplication {
  name = "pixel-keyring";
  runtimeInputs = [systemd coreutils];
  text = ''
    ulimit -c 0
    umask 077
    exec ${python}/bin/python3 -I ${./keyring.py} "$@"
  '';
}
