#!/usr/bin/env python3
"""Backend for Pixel Proton (global Proton flags, Steam game scanner, DLSS/FSR/XeSS DLL swapper)."""

import json
import os
import re
import shlex
import shutil
import sys
from pathlib import Path

HOME = Path.home()
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME", HOME / ".local/state")) / "pixel-proton"
DATA_DIR = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share")) / "pixel-proton"
CONFIG_FILE = STATE_DIR / "config.json"
ENV_FILE = STATE_DIR / "env"
ENVD_FILE = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config")) / "environment.d/60-pixel-proton.conf"
DLL_LIB_DIR = DATA_DIR / "dlls"

DEFAULT_FLAGS = {
    "wayland": False,
    "hdr": False,
    "ntsync": True,
    "nvapi": True,
    "dlssPreset": "off",  # off | latest | preset_k | preset_j
    "fsr4Upgrade": False,
    "optiscaler": False,
    "mangohud": True,
    "gamemode": False,
    "protonLog": False,
    "customEnv": "",
}

UPSCALER_DLLS = {
    "nvngx_dlss.dll": ("DLSS", "Super Resolution"),
    "nvngx_dlssg.dll": ("DLSS-G", "Frame Generation"),
    "nvngx_dlssd.dll": ("DLSS-D", "Ray Reconstruction"),
    "amd_fidelityfx_dx12.dll": ("FSR", "FidelityFX DX12"),
    "amd_fidelityfx_vk.dll": ("FSR", "FidelityFX Vulkan"),
    "amd_fidelityfx_upscaler_dx12.dll": ("FSR", "FidelityFX Upscaler"),
    "ffx_fsr2_api_x64.dll": ("FSR 2", "FSR 2 API"),
    "ffx_fsr2_api_dx12_x64.dll": ("FSR 2", "FSR 2 DX12"),
    "ffx_fsr2_api_vk_x64.dll": ("FSR 2", "FSR 2 Vulkan"),
    "libxess.dll": ("XeSS", "Intel XeSS"),
}

SKIP_NAME_TOKENS = (
    "proton ",
    "steamworks common redistributables",
    "steam linux runtime",
)


def load_flags() -> dict:
    flags = dict(DEFAULT_FLAGS)
    if CONFIG_FILE.is_file():
        try:
            data = json.loads(CONFIG_FILE.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                flags.update(data)
        except Exception:
            pass
    return flags


def build_env_pairs(flags: dict) -> list[tuple[str, str]]:
    pairs: list[tuple[str, str]] = []
    if flags.get("wayland"):
        pairs.append(("PROTON_ENABLE_WAYLAND", "1"))
    if flags.get("hdr"):
        pairs.append(("PROTON_ENABLE_HDR", "1"))
    if flags.get("ntsync"):
        pairs.append(("PROTON_USE_NTSYNC", "1"))
    dlss = flags.get("dlssPreset", "off")
    if flags.get("nvapi") or dlss != "off":
        pairs.append(("PROTON_ENABLE_NVAPI", "1"))
    if dlss != "off":
        pairs.append(("PROTON_ENABLE_NGX_UPDATER", "1"))
        preset_map = {
            "latest": "render_preset_latest",
            "preset_k": "render_preset_k",
            "preset_j": "render_preset_j",
        }
        sel = preset_map.get(dlss, "render_preset_latest")
        drs = ",".join([
            "NGX_DLSS_SR_OVERRIDE=on",
            "NGX_DLSS_RR_OVERRIDE=on",
            "NGX_DLSS_FG_OVERRIDE=on",
            f"NGX_DLSS_SR_OVERRIDE_RENDER_PRESET_SELECTION={sel}",
            f"NGX_DLSS_RR_OVERRIDE_RENDER_PRESET_SELECTION={sel}",
        ])
        pairs.append(("DXVK_NVAPI_DRS_SETTINGS", drs))
    if flags.get("fsr4Upgrade"):
        pairs.append(("PROTON_FSR4_UPGRADE", "1"))
    if flags.get("optiscaler"):
        pairs.append(("PROTON_USE_OPTISCALER", "1"))
    if flags.get("mangohud"):
        pairs.append(("MANGOHUD", "1"))
    if flags.get("gamemode"):
        pairs.append(("GAMEMODERUN", "1"))
    if flags.get("protonLog"):
        pairs.append(("PROTON_LOG", "1"))

    custom = str(flags.get("customEnv", "") or "")
    for raw in custom.splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k = k.strip()
        if re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", k):
            pairs.append((k, v.strip()))
    return pairs


def find_all_proton_dirs() -> list[Path]:
    """Все папки Proton: compatibilitytools.d/* + steamapps/common/Proton*."""
    candidates: list[Path] = []
    seen: set[str] = set()

    def add(p: Path) -> None:
        if not p.is_dir() or not (p / "proton").is_file():
            return
        try:
            key = str(p.resolve())
        except Exception:
            key = str(p)
        if key not in seen:
            seen.add(key)
            candidates.append(p)

    for d in (
        HOME / ".local/share/Steam/compatibilitytools.d",
        HOME / ".steam/root/compatibilitytools.d",
        HOME / ".var/app/com.valvesoftware.Steam/.local/share/Steam/compatibilitytools.d",
    ):
        if d.is_dir():
            for child in sorted(d.iterdir()):
                add(child)

    for lib in find_steam_libraries():
        common = lib / "steamapps/common"
        if common.is_dir():
            for child in sorted(common.glob("Proton*")):
                add(child)

    return candidates


def sync_user_settings(pairs: list[tuple[str, str]]) -> int:
    """Пишет user_settings.py во все установленные Proton — подхватывается сразу при запуске игры без перезапуска Steam."""
    settings_dict = {k: v for k, v in pairs}
    body = (
        "# Сгенерировано Pixel Proton — читается Proton при каждом запуске игры без перезапуска Steam.\n"
        f"user_settings = {json.dumps(settings_dict, ensure_ascii=False, indent=4)}\n"
    )
    synced = 0
    for pdir in find_all_proton_dirs():
        try:
            (pdir / "user_settings.py").write_text(body, encoding="utf-8")
            synced += 1
        except Exception:
            pass
    return synced


def save_flags(raw_json: str) -> None:
    incoming = json.loads(raw_json)
    flags = dict(DEFAULT_FLAGS)
    flags.update(incoming)

    STATE_DIR.mkdir(parents=True, exist_ok=True)
    CONFIG_FILE.write_text(json.dumps(flags, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    pairs = build_env_pairs(flags)
    env_lines = [
        "# Сгенерировано Pixel Proton. Подхватывается Steam автоматически.",
        *[f"export {k}={shlex.quote(v)}" for k, v in pairs],
        "",
    ]
    ENV_FILE.write_text("\n".join(env_lines), encoding="utf-8")

    # Мгновенное применение без перезапуска Steam через user_settings.py каждого Proton
    synced = sync_user_settings(pairs)

    # Также пишем в environment.d для Lutris / Heroic / Bottles — только
    # переменные Proton/DXVK/VKD3D/Wine, чтобы MANGOHUD/PROTON_LOG не текли
    # в глобальную пользовательскую сессию и не-игровые Vulkan-приложения.
    try:
        envd_prefixes = ("PROTON_", "DXVK_", "VKD3D_", "WINE")
        envd_skip = {"PROTON_LOG"}
        envd_pairs = [
            (k, v) for k, v in pairs
            if k.startswith(envd_prefixes) and k not in envd_skip
        ]
        if envd_pairs:
            ENVD_FILE.parent.mkdir(parents=True, exist_ok=True)
            def _fmt_envd(val: str) -> str:
                if re.search(r'[\s"\'\\$#]', val):
                    esc = val.replace("\\", "\\\\").replace('"', '\\"')
                    return f'"{esc}"'
                return val
            envd_lines = [
                "# Сгенерировано Pixel Proton (только флаги Proton/DXVK/Wine)",
                *[f"{k}={_fmt_envd(v)}" for k, v in envd_pairs],
                "",
            ]
            ENVD_FILE.write_text("\n".join(envd_lines), encoding="utf-8")
        elif ENVD_FILE.exists():
            ENVD_FILE.unlink()
    except Exception:
        pass

    print(json.dumps({"ok": True, "envPath": str(ENV_FILE), "count": len(pairs), "syncedProtons": synced}))


def find_steam_libraries() -> list[Path]:
    roots = [
        HOME / ".local/share/Steam",
        HOME / ".steam/steam",
        HOME / ".var/app/com.valvesoftware.Steam/.local/share/Steam",
    ]
    libs: list[Path] = []
    seen: set[str] = set()

    def add(p: Path) -> None:
        try:
            rp = p.resolve()
        except Exception:
            return
        key = str(rp)
        if key not in seen and (rp / "steamapps").is_dir():
            seen.add(key)
            libs.append(rp)

    for r in roots:
        if not r.exists():
            continue
        add(r)
        vdf = r / "steamapps/libraryfolders.vdf"
        if vdf.is_file():
            try:
                text = vdf.read_text(encoding="utf-8", errors="ignore")
                for m in re.finditer(r'"path"\s+"([^"]+)"', text):
                    add(Path(m.group(1)))
            except Exception:
                pass
    return libs


def list_protons() -> list[dict]:
    dirs = [
        HOME / ".local/share/Steam/compatibilitytools.d",
        HOME / ".steam/root/compatibilitytools.d",
        HOME / ".var/app/com.valvesoftware.Steam/.local/share/Steam/compatibilitytools.d",
    ]
    out = []
    seen: set[str] = set()
    for d in dirs:
        if not d.is_dir():
            continue
        for child in sorted(d.iterdir()):
            if not child.is_dir():
                continue
            key = child.name
            if key in seen:
                continue
            seen.add(key)
            out.append({
                "name": child.name,
                "path": str(child),
                "hasUserSettings": (child / "user_settings.py").is_file(),
            })
    return out


def list_dll_library() -> list[dict]:
    DLL_LIB_DIR.mkdir(parents=True, exist_ok=True)
    items = []
    for p in sorted(DLL_LIB_DIR.rglob("*.dll")):
        if not p.is_file():
            continue
        low = p.name.lower()
        kind = "DLL"
        if "dlssg" in low:
            kind = "DLSS-G"
        elif "dlssd" in low:
            kind = "DLSS-D"
        elif "dlss" in low:
            kind = "DLSS"
        elif "fsr" in low or "fidelityfx" in low:
            kind = "FSR"
        elif "xess" in low:
            kind = "XeSS"
        items.append({
            "name": str(p.relative_to(DLL_LIB_DIR)),
            "filename": p.name,
            "path": str(p),
            "size": p.stat().st_size,
            "kind": kind,
        })
    return items


def cmd_state() -> None:
    print(json.dumps({
        "flags": load_flags(),
        "envPath": str(ENV_FILE),
        "dllLibraryDir": str(DLL_LIB_DIR),
        "dllLibrary": list_dll_library(),
        "protons": list_protons(),
    }, ensure_ascii=False))


def cmd_scan_games() -> None:
    games = []
    seen_ids: set[str] = set()
    for lib in find_steam_libraries():
        steamapps = lib / "steamapps"
        for acf in sorted(steamapps.glob("appmanifest_*.acf")):
            try:
                text = acf.read_text(encoding="utf-8", errors="ignore")
            except Exception:
                continue
            m_id = re.search(r'"appid"\s+"(\d+)"', text)
            m_name = re.search(r'"name"\s+"([^"]+)"', text)
            m_dir = re.search(r'"installdir"\s+"([^"]+)"', text)
            if not (m_id and m_name and m_dir):
                continue
            appid, name, installdir = m_id.group(1), m_name.group(1), m_dir.group(1)
            if appid in seen_ids:
                continue
            if any(tok in name.lower() for tok in SKIP_NAME_TOKENS):
                continue
            game_path = steamapps / "common" / installdir
            if not game_path.is_dir():
                continue
            seen_ids.add(appid)

            dlls = []
            for root_dir, _dirs, files in os.walk(game_path):
                for fn in files:
                    low = fn.lower()
                    if low in UPSCALER_DLLS:
                        full = Path(root_dir) / fn
                        kind, desc = UPSCALER_DLLS[low]
                        bak = Path(str(full) + ".pixel-bak")
                        try:
                            size = full.stat().st_size
                        except Exception:
                            size = 0
                        dlls.append({
                            "path": str(full),
                            "relPath": str(full.relative_to(game_path)),
                            "filename": fn,
                            "kind": kind,
                            "desc": desc,
                            "size": size,
                            "hasBackup": bak.is_file(),
                        })

            games.append({
                "appid": appid,
                "name": name,
                "path": str(game_path),
                "dlls": dlls,
            })

    games.sort(key=lambda g: (0 if g["dlls"] else 1, g["name"].lower()))
    print(json.dumps(games, ensure_ascii=False))


def cmd_swap_dll(target: str, source: str) -> None:
    t = Path(target)
    s = Path(source)
    if not t.is_file():
        print(json.dumps({"ok": False, "error": f"Целевой файл не найден: {target}"}))
        sys.exit(1)
    if not s.is_file():
        print(json.dumps({"ok": False, "error": f"Исходная DLL не найдена: {source}"}))
        sys.exit(1)
    bak = Path(str(t) + ".pixel-bak")
    if not bak.exists():
        shutil.copy2(t, bak)
    shutil.copy2(s, t)
    print(json.dumps({"ok": True, "target": str(t), "backup": str(bak)}))


def cmd_restore_dll(target: str) -> None:
    t = Path(target)
    bak = Path(str(t) + ".pixel-bak")
    if not bak.is_file():
        print(json.dumps({"ok": False, "error": "Резервная копия оригинала не найдена"}))
        sys.exit(1)
    shutil.move(str(bak), str(t))
    print(json.dumps({"ok": True, "target": str(t)}))


def cmd_import_dll(source: str) -> None:
    s = Path(source)
    if not s.is_file():
        print(json.dumps({"ok": False, "error": f"Файл не найден: {source}"}))
        sys.exit(1)
    DLL_LIB_DIR.mkdir(parents=True, exist_ok=True)
    dst = DLL_LIB_DIR / s.name
    shutil.copy2(s, dst)
    print(json.dumps({"ok": True, "path": str(dst)}))


def main() -> None:
    if len(sys.argv) < 2:
        print("usage: pixel-proton state|save-flags|scan-games|swap-dll|restore-dll|import-dll", file=sys.stderr)
        sys.exit(1)
    cmd = sys.argv[1]
    if cmd == "state":
        cmd_state()
    elif cmd == "save-flags":
        save_flags(sys.argv[2])
    elif cmd == "scan-games":
        cmd_scan_games()
    elif cmd == "swap-dll":
        cmd_swap_dll(sys.argv[2], sys.argv[3])
    elif cmd == "restore-dll":
        cmd_restore_dll(sys.argv[2])
    elif cmd == "import-dll":
        cmd_import_dll(sys.argv[2])
    else:
        print(f"unknown command: {cmd}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
