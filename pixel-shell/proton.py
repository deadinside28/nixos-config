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
    "disableBineMods": False,
    "bineConfigDir": "",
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
    if flags.get("disableBineMods"):
        pairs.append(("DISABLE_BINE_MODS", "1"))
    bine_dir = str(flags.get("bineConfigDir", "") or "").strip()
    if bine_dir:
        pairs.append(("BINE_MODS_CONFIG_DIR", bine_dir))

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
        envd_prefixes = ("PROTON_", "DXVK_", "VKD3D_", "WINE", "BINE_")
        envd_exact = {"DISABLE_BINE_MODS"}
        envd_skip = {"PROTON_LOG"}
        envd_pairs = [
            (k, v) for k, v in pairs
            if (k.startswith(envd_prefixes) or k in envd_exact) and k not in envd_skip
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


# --- bine: VkLayer_bine_shader_mods / VK_LAYER_BINE_implicit -----------------

BINE_MANAGED_KEYS = (
    "name",
    "steam_id",
    "exe",
    "enabled",
    "plugin",
    "plugin_mode",
    "intercept_roles",
    "upscaler_role",
    "upscaler_backend",
    "scale_mode",
    "render_scale",
    "jitter_mode",
    "ui_bypass",
    "drs_ui_layers_native",
    "overlay",
    "sharpness",
    "hints",
    "fsr4_assets_dir",
    "shader_mods",
    "shader_dump",
)


def bine_profiles_dir(flags: dict | None = None) -> Path:
    if flags is None:
        flags = load_flags()
    custom = str(flags.get("bineConfigDir", "") or "").strip()
    if custom:
        return Path(custom).expanduser()
    env_dir = os.environ.get("BINE_MODS_CONFIG_DIR", "").strip()
    if env_dir:
        return Path(env_dir).expanduser()
    cfg_home = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config"))
    return cfg_home / "bine/games"


def inspect_bine_layers() -> tuple[list[dict], str]:
    data_home = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share"))
    search = [
        ("implicit", data_home / "vulkan/implicit_layer.d"),
        ("explicit", data_home / "vulkan/explicit_layer.d"),
        ("implicit", Path("/etc/vulkan/implicit_layer.d")),
        ("explicit", Path("/etc/vulkan/explicit_layer.d")),
    ]
    layers: list[dict] = []
    upscaler_plugin = ""
    seen: set[str] = set()
    for kind, folder in search:
        if not folder.is_dir():
            continue
        for p in sorted(folder.glob("*bine*.json")):
            key = str(p)
            if key in seen:
                continue
            seen.add(key)
            entry = {
                "kind": kind,
                "file": p.name,
                "path": str(p),
                "name": p.stem,
                "arch": "32" if ".x86." in p.name else "64",
                "libraryPath": "",
                "libraryExists": False,
                "description": "",
            }
            try:
                raw = json.loads(p.read_text(encoding="utf-8"))
                layer = raw.get("layer", {}) if isinstance(raw, dict) else {}
                entry["name"] = str(layer.get("name", entry["name"]))
                entry["arch"] = str(layer.get("library_arch", entry["arch"]))
                entry["description"] = str(layer.get("description", ""))
                lib_path = str(layer.get("library_path", ""))
                entry["libraryPath"] = lib_path
                if lib_path:
                    lp = Path(lib_path) if os.path.isabs(lib_path) else (p.parent / lib_path)
                    entry["libraryExists"] = lp.is_file()
                    if not upscaler_plugin and lp.parent.is_dir():
                        cand = lp.parent / "libbine_upscaler.so"
                        if cand.is_file():
                            upscaler_plugin = str(cand)
            except Exception:
                pass
            layers.append(entry)
    return layers, upscaler_plugin


def _parse_bool(val: str, default: bool) -> bool:
    if val == "":
        return default
    return val.strip().lower() in ("1", "true", "yes", "on")


def _parse_float(val: str, default: float) -> float:
    try:
        return float(val)
    except Exception:
        return default


def parse_bine_profile(path: Path) -> dict:
    broken = path.is_symlink() and not path.exists()
    target = ""
    if path.is_symlink():
        try:
            target = os.readlink(path)
        except OSError:
            target = ""
    values: dict[str, str] = {}
    extra_lines: list[str] = []
    raw_text = ""
    if not broken and path.is_file():
        try:
            raw_text = path.read_text(encoding="utf-8", errors="replace")
            for line in raw_text.splitlines():
                stripped = line.strip()
                if not stripped or stripped.startswith("#") or "=" not in stripped:
                    continue
                k, v = stripped.split("=", 1)
                k = k.strip()
                v = v.strip()
                if k:
                    values[k] = v
                    if k not in BINE_MANAGED_KEYS:
                        extra_lines.append(f"{k}={v}")
        except Exception:
            pass

    stem = path.stem
    steam_id = values.get("steam_id", "")
    exe = values.get("exe", "")
    if not steam_id and stem.startswith("steam_") and stem[6:].isdigit():
        steam_id = stem[6:]
    if not exe and stem.startswith("exe_"):
        exe = stem[4:]
    display = values.get("name") or (f"Steam {steam_id}" if steam_id else exe or stem)

    upscaler_role = values.get("upscaler_role", "off")
    scale_mode = values.get("scale_mode", "native_split")
    default_plugin_mode = "replace" if (values.get("plugin") or upscaler_role != "off") else "off"
    default_roles = "upscaler" if upscaler_role != "off" else ""
    default_drs_native = scale_mode == "drs_viewport"

    return {
        "file": path.name,
        "path": str(path),
        "name": display,
        "steamId": steam_id,
        "exe": exe,
        "enabled": _parse_bool(values.get("enabled", "1"), True),
        "plugin": values.get("plugin", ""),
        "pluginMode": values.get("plugin_mode", default_plugin_mode),
        "interceptRoles": values.get("intercept_roles", default_roles),
        "upscalerRole": upscaler_role,
        "upscalerBackend": values.get("upscaler_backend", "none"),
        "scaleMode": scale_mode,
        "renderScale": max(0.25, min(1.0, _parse_float(values.get("render_scale", "0.67"), 0.67))),
        "jitterMode": values.get("jitter_mode", "off"),
        "uiBypass": _parse_bool(values.get("ui_bypass", "1"), True),
        "drsUiLayersNative": _parse_bool(values.get("drs_ui_layers_native", "1" if default_drs_native else "0"), default_drs_native),
        "overlay": _parse_bool(values.get("overlay", "1"), True),
        "sharpness": max(0.0, min(1.0, _parse_float(values.get("sharpness", "0.0"), 0.0))),
        "hints": values.get("hints", ""),
        "fsr4AssetsDir": values.get("fsr4_assets_dir", ""),
        "shaderMods": values.get("shader_mods", ""),
        "shaderDump": values.get("shader_dump", ""),
        "extraLines": "\n".join(extra_lines),
        "brokenSymlink": broken,
        "symlinkTarget": target,
    }


def list_bine_profiles(flags: dict | None = None) -> list[dict]:
    pdir = bine_profiles_dir(flags)
    if not pdir.is_dir():
        return []
    out = []
    for p in sorted(pdir.glob("*.conf"), key=lambda x: x.name.lower()):
        out.append(parse_bine_profile(p))
    return out


def _validate_bine_filename(filename: str) -> str:
    fn = filename.strip()
    if not fn.endswith(".conf"):
        fn += ".conf"
    if "/" in fn or "\\" in fn or ".." in fn or not re.fullmatch(r"[A-Za-z0-9._+-]+\.conf", fn):
        raise ValueError(f"Недопустимое имя файла профиля: {filename}")
    return fn


def _atomic_write_text(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.parent / f".{path.name}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(content)
        fh.flush()
        os.fsync(fh.fileno())
    os.replace(tmp, path)


def _update_conf_lines(existing_lines: list[str], updates: dict[str, str], drop_keys: set[str]) -> str:
    remaining = dict(updates)
    out: list[str] = []
    for line in existing_lines:
        stripped = line.strip()
        if not stripped or stripped.startswith("#") or "=" not in stripped:
            out.append(line)
            continue
        k = stripped.split("=", 1)[0].strip()
        if k in drop_keys:
            continue
        if k in updates:
            if k in remaining:
                out.append(f"{k}={remaining.pop(k)}")
        else:
            out.append(line)
    for k, v in remaining.items():
        out.append(f"{k}={v}")
    return "\n".join(out).rstrip("\n") + "\n"


def cmd_bine_save_profile(raw_json: str) -> None:
    data = json.loads(raw_json)
    fn = _validate_bine_filename(str(data.get("file", "")))
    pdir = bine_profiles_dir()
    path = pdir / fn

    existing_lines: list[str] = []
    if path.is_file() and not (path.is_symlink() and not path.exists()):
        try:
            existing_lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
        except Exception:
            existing_lines = []

    updates: dict[str, str] = {}
    drop_keys: set[str] = set()

    def put_str(key: str, val: str, omit_empty: bool = True) -> None:
        s = str(val or "").replace("\r", " ").replace("\n", " ").strip()
        if s or not omit_empty:
            updates[key] = s
        else:
            drop_keys.add(key)

    put_str("name", data.get("name", ""))
    put_str("steam_id", data.get("steamId", ""))
    put_str("exe", data.get("exe", ""))
    updates["enabled"] = "1" if data.get("enabled", True) else "0"

    role = str(data.get("upscalerRole", "off") or "off").strip()
    if role and role != "off":
        updates["upscaler_role"] = role
    else:
        drop_keys.add("upscaler_role")

    plugin_val = str(data.get("plugin", "") or "").replace("\r", " ").replace("\n", " ").strip()
    put_str("plugin", plugin_val)

    default_pmode = "replace" if (role != "off" or plugin_val) else "off"
    pmode = str(data.get("pluginMode", default_pmode) or default_pmode).strip()
    if pmode in ("replace", "observe") or (pmode == "off" and plugin_val):
        updates["plugin_mode"] = pmode
    else:
        drop_keys.add("plugin_mode")

    default_roles = "upscaler" if role != "off" else ""
    iroles = data.get("interceptRoles", default_roles)
    put_str("intercept_roles", iroles)

    backend = str(data.get("upscalerBackend", "none") or "none").strip()
    if backend and backend != "none":
        updates["upscaler_backend"] = backend
    else:
        drop_keys.add("upscaler_backend")

    scale_mode = str(data.get("scaleMode", "native_split") or "native_split").strip()
    updates["scale_mode"] = scale_mode

    try:
        rscale = max(0.25, min(1.0, float(data.get("renderScale", 0.67))))
    except Exception:
        rscale = 0.67
    updates["render_scale"] = f"{rscale:.3g}"

    jitter = str(data.get("jitterMode", "off") or "off").strip()
    if jitter and jitter != "off":
        updates["jitter_mode"] = jitter
    else:
        drop_keys.add("jitter_mode")

    updates["ui_bypass"] = "1" if data.get("uiBypass", True) else "0"
    drs_native = data.get("drsUiLayersNative", scale_mode == "drs_viewport")
    if scale_mode == "drs_viewport":
        updates["drs_ui_layers_native"] = "1" if drs_native else "0"
    elif drs_native:
        updates["drs_ui_layers_native"] = "1"
    else:
        drop_keys.add("drs_ui_layers_native")
    updates["overlay"] = "1" if data.get("overlay", True) else "0"

    try:
        sharp = max(0.0, min(1.0, float(data.get("sharpness", 0.0))))
    except Exception:
        sharp = 0.0
    if sharp > 0:
        updates["sharpness"] = f"{sharp:.2f}"
    else:
        drop_keys.add("sharpness")

    put_str("hints", data.get("hints", ""))
    put_str("fsr4_assets_dir", data.get("fsr4AssetsDir", ""))
    put_str("shader_mods", data.get("shaderMods", ""))
    put_str("shader_dump", data.get("shaderDump", ""))

    # Дополнительные строки key=value (сохраняют ручные правки вроде ui_fragment_shaders)
    extra_keys: set[str] = set()
    for raw_line in str(data.get("extraLines", "") or "").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        ek, ev = line.split("=", 1)
        ek = ek.strip()
        ev = ev.strip()
        if ek and ek not in BINE_MANAGED_KEYS and re.fullmatch(r"[A-Za-z0-9_.-]+", ek):
            updates[ek] = ev
            extra_keys.add(ek)

    # Убираем прежние нестандартные ключи, только если пользователь явно передал extraLines
    if "extraLines" in data:
        for line in existing_lines:
            st = line.strip()
            if st and not st.startswith("#") and "=" in st:
                k = st.split("=", 1)[0].strip()
                if k and k not in BINE_MANAGED_KEYS and k not in extra_keys:
                    drop_keys.add(k)

    if path.is_symlink():
        path.unlink()
    content = _update_conf_lines(existing_lines, updates, drop_keys)
    _atomic_write_text(path, content)
    print(json.dumps({"ok": True, "file": fn, "path": str(path)}, ensure_ascii=False))


def cmd_bine_toggle_profile(filename: str, enabled_str: str) -> None:
    fn = _validate_bine_filename(filename)
    path = bine_profiles_dir() / fn
    if not path.is_file():
        print(json.dumps({"ok": False, "error": f"Профиль не найден или ссылка битая: {fn}"}))
        sys.exit(1)
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    val = "1" if enabled_str.lower() in ("1", "true", "yes", "on") else "0"
    content = _update_conf_lines(lines, {"enabled": val}, set())
    if path.is_symlink():
        path = path.resolve()
    _atomic_write_text(path, content)
    print(json.dumps({"ok": True, "file": fn, "enabled": val == "1"}, ensure_ascii=False))


def cmd_bine_delete_profile(filename: str) -> None:
    fn = _validate_bine_filename(filename)
    path = bine_profiles_dir() / fn
    if path.is_symlink() or path.exists():
        path.unlink()
    print(json.dumps({"ok": True, "file": fn}, ensure_ascii=False))


def cmd_state() -> None:
    flags = load_flags()
    layers, upscaler_plugin = inspect_bine_layers()
    print(json.dumps({
        "flags": flags,
        "envPath": str(ENV_FILE),
        "dllLibraryDir": str(DLL_LIB_DIR),
        "dllLibrary": list_dll_library(),
        "protons": list_protons(),
        "bine": {
            "profilesDir": str(bine_profiles_dir(flags)),
            "layers": layers,
            "upscalerPlugin": upscaler_plugin,
            "profiles": list_bine_profiles(flags),
        },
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
        print("usage: pixel-proton state|save-flags|scan-games|swap-dll|restore-dll|import-dll|bine-save-profile|bine-toggle-profile|bine-delete-profile", file=sys.stderr)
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
    elif cmd == "bine-save-profile":
        cmd_bine_save_profile(sys.argv[2])
    elif cmd == "bine-toggle-profile":
        cmd_bine_toggle_profile(sys.argv[2], sys.argv[3])
    elif cmd == "bine-delete-profile":
        cmd_bine_delete_profile(sys.argv[2])
    else:
        print(f"unknown command: {cmd}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
