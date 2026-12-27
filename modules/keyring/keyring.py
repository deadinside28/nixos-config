"""Opt-in unlock of an existing login collection. Never change its password."""
import getpass
import os
from pathlib import Path
import shutil
import subprocess as sp
import sys
import tempfile

import secretstorage
from secretstorage.util import DBusAddressWrapper, SS_PATH, open_session, format_secret

LOGIN = SS_PATH + "/collection/login"
NAME = "pixel-login-keyring"
STATE = Path.home() / ".local/state/pixel-keyring"
BLOB = STATE / "login.cred"
UNIT = Path.home() / ".config/systemd/user/pixel-keyring.service"
CREDS = "/run/current-system/sw/bin/systemd-creds"


def unlock(connection, password):
    if not password:
        raise ValueError
    session = open_session(connection)
    if not session.encrypted:
        raise RuntimeError
    service = DBusAddressWrapper(SS_PATH, "org.gnome.keyring.InternalUnsupportedGuiltRiddenInterface", connection)
    secret = format_secret(session, password, "text/plain")
    service.call("UnlockWithMasterPassword", "o(oayays)", LOGIN, secret)
    if secretstorage.Collection(connection, LOGIN).is_locked():
        raise RuntimeError


def decrypt(blob):
    return sp.check_output([CREDS, "decrypt", "--user", "--no-ask-password",
                            "--name=" + NAME, "-", "-"], input=blob, timeout=15)


def _resolve_exec():
    """Путь к pixel-keyring: сначала локальный out-link, иначе установленный в профиле."""
    pinned = STATE / "package/bin/pixel-keyring"
    if pinned.is_file():
        return str(pinned)
    found = shutil.which("pixel-keyring")
    if found:
        return found
    sys.exit("pixel-keyring не найден в PATH (и нет ~/.local/state/pixel-keyring/package).")


def enroll(connection):
    exec_bin = _resolve_exec()
    if not sys.stdin.isatty():
        raise RuntimeError
    if not secretstorage.Collection(connection, LOGIN).is_locked():
        sys.exit("Сначала заблокируйте связку «Вход» в Seahorse.")
    print("Только отдельный пароль связки. Процессы вашего пользователя смогут получить его.")
    password = getpass.getpass("Пароль связки «Вход» (не пароль NixOS): ").encode()
    unlock(connection, password)
    print("Для привязки к TPM подтвердите sudo системным паролем.", flush=True)
    sp.run(["/run/wrappers/bin/sudo", "-v"], check=True)
    # PCR 7 (Secure Boot policy) стабилен при обновлении ядра/initrd и смене
    # специализации NVIDIA ↔ AMD, в отличие от PCR 9/12.
    blob = sp.check_output(["/run/wrappers/bin/sudo", "-n", CREDS, "encrypt",
                            "--uid=" + str(os.getuid()), "--name=" + NAME,
                            "--with-key=host+tpm2", "--tpm2-device=auto",
                            "--tpm2-pcrs=7", "-", "-"], input=password)
    if decrypt(blob) != password:
        raise RuntimeError
    STATE.mkdir(parents=True, exist_ok=True)
    UNIT.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=STATE, delete=False) as tmp:
        tmp.write(blob)
    os.replace(tmp.name, BLOB)
    UNIT.write_text(f"""[Unit]
Description=Unlock GNOME login keyring with TPM
ConditionPathExists=%h/.local/state/pixel-keyring/login.cred
Before=hyprland-session.target xdg-desktop-autostart.target
After=dbus.socket

[Service]
Type=oneshot
ExecStart={exec_bin} unlock
TimeoutStartSec=20
LimitCORE=0

[Install]
WantedBy=hyprland-session.target
""")
    sp.run(["systemctl", "--user", "enable", UNIT.name], check=True)
    print("Привязка проверена. Сохраните отдельный пароль для ручного входа.")


def main():
    mode = sys.argv[1] if len(sys.argv) == 2 else "help"
    if mode == "disable":
        sp.run(["systemctl", "--user", "disable", "--now", UNIT.name], check=True)
        BLOB.unlink(missing_ok=True)
        UNIT.unlink(missing_ok=True)
        sp.run(["systemctl", "--user", "daemon-reload"], check=True)
        return
    if mode not in ("enroll", "unlock"):
        sys.exit("pixel-keyring enroll | unlock | disable")
    connection = secretstorage.dbus_init()
    if mode == "enroll":
        enroll(connection)
    elif secretstorage.Collection(connection, LOGIN).is_locked():
        unlock(connection, decrypt(BLOB.read_bytes()))


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit("Отменено.")
    except Exception as error:
        sys.exit(f"Ошибка ({type(error).__name__}). Используйте ручную разблокировку связки.")
