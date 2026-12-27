#!/usr/bin/env python3
"""Тесты бэкенда Pixel Proton (флаги Proton + управление слоем и профилями bine)."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

SCRIPT = Path(sys.argv[1]).resolve()


def run_proton(env, *args, check=True):
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        env=env,
        text=True,
        capture_output=True,
        check=check,
    )


def main():
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        env = dict(os.environ)
        env["HOME"] = str(root)
        env["XDG_CONFIG_HOME"] = str(root / "config")
        env["XDG_STATE_HOME"] = str(root / "state")
        env["XDG_DATA_HOME"] = str(root / "data")
        env.pop("BINE_MODS_CONFIG_DIR", None)

        # 1. Имитируем implicit-манифест bine + плагин апскейлера
        layer_dir = root / "data/vulkan/implicit_layer.d"
        bin_dir = root / "bine-layers"
        layer_dir.mkdir(parents=True)
        bin_dir.mkdir(parents=True)
        (bin_dir / "libbine_shader_mods.so").write_bytes(b"ELF")
        (bin_dir / "libbine_upscaler.so").write_bytes(b"ELF")
        (layer_dir / "VkLayer_bine_implicit.json").write_text(
            json.dumps({
                "file_format_version": "1.2.1",
                "layer": {
                    "name": "VK_LAYER_BINE_implicit",
                    "library_path": str(bin_dir / "libbine_shader_mods.so"),
                    "library_arch": "64",
                },
            }),
            encoding="utf-8",
        )

        # 2. Проверяем state: слой и upscalerPlugin обнаруживаются
        st = json.loads(run_proton(env, "state").stdout)
        assert len(st["bine"]["layers"]) == 1, st
        assert st["bine"]["layers"][0]["libraryExists"] is True, st
        assert st["bine"]["upscalerPlugin"].endswith("libbine_upscaler.so"), st

        # 3. Сохраняем глобальные флаги Proton + DISABLE_BINE_MODS + BINE_MODS_CONFIG_DIR
        custom_dir = root / "custom-bine-games"
        res = json.loads(
            run_proton(
                env,
                "save-flags",
                json.dumps({
                    "ntsync": True,
                    "disableBineMods": True,
                    "bineConfigDir": str(custom_dir),
                }),
            ).stdout
        )
        assert res["ok"] is True
        env_txt = (root / "state/pixel-proton/env").read_text(encoding="utf-8")
        assert "export DISABLE_BINE_MODS=1" in env_txt, env_txt
        assert f"export BINE_MODS_CONFIG_DIR={custom_dir}" in env_txt, env_txt
        envd_txt = (root / "config/environment.d/60-pixel-proton.conf").read_text(encoding="utf-8")
        assert "DISABLE_BINE_MODS=1" in envd_txt, envd_txt
        assert f"BINE_MODS_CONFIG_DIR={custom_dir}" in envd_txt, envd_txt

        # 4. Создаём профиль bine с ручными ключами (как Metaphor_ReFantazio.conf)
        saved = json.loads(
            run_proton(
                env,
                "bine-save-profile",
                json.dumps({
                    "file": "Metaphor_ReFantazio.conf",
                    "name": "Metaphor: ReFantazio",
                    "steamId": "2679460",
                    "exe": "METAPHOR.exe",
                    "enabled": True,
                    "upscalerRole": "synthesized",
                    "upscalerBackend": "fsr3",
                    "scaleMode": "drs_viewport",
                    "renderScale": 0.67,
                    "jitterMode": "projection",
                    "uiBypass": True,
                    "drsUiLayersNative": True,
                    "pluginMode": "replace",
                    "interceptRoles": "upscaler",
                    "fsr4AssetsDir": "/tmp/fsr4-assets",
                    "overlay": True,
                    "hints": "cel_shading",
                    "extraLines": "ui_fragment_shaders=26cfff10e9ff4ce3\ndrs_min_scene_depth_writes=16",
                }),
            ).stdout
        )
        assert saved["ok"] is True
        pfile = custom_dir / "Metaphor_ReFantazio.conf"
        assert pfile.is_file()
        txt = pfile.read_text(encoding="utf-8")
        assert "scale_mode=drs_viewport" in txt and "ui_fragment_shaders=26cfff10e9ff4ce3" in txt
        assert "plugin_mode=replace" in txt and "intercept_roles=upscaler" in txt
        assert "drs_ui_layers_native=1" in txt and "fsr4_assets_dir=/tmp/fsr4-assets" in txt

        # 4b. Новый DRS-профиль с нуля без явных pluginMode/interceptRoles/drsUiLayersNative
        # автоматически получает рабочие значения по умолчанию
        saved_min = json.loads(
            run_proton(
                env,
                "bine-save-profile",
                json.dumps({
                    "file": "steam_999999.conf",
                    "upscalerRole": "synthesized",
                    "scaleMode": "drs_viewport",
                    "renderScale": 0.67,
                }),
            ).stdout
        )
        assert saved_min["ok"] is True
        min_txt = (custom_dir / "steam_999999.conf").read_text(encoding="utf-8")
        assert "plugin_mode=replace" in min_txt
        assert "intercept_roles=upscaler" in min_txt
        assert "drs_ui_layers_native=1" in min_txt

        # 5. Переключение enabled=0 сохраняет остальные ключи
        tog = json.loads(run_proton(env, "bine-toggle-profile", "Metaphor_ReFantazio.conf", "0").stdout)
        assert tog["ok"] is True and tog["enabled"] is False
        txt2 = pfile.read_text(encoding="utf-8")
        assert "enabled=0" in txt2 and "drs_min_scene_depth_writes=16" in txt2

        # 6. Битая ссылка корректно отображается в state
        broken = custom_dir / "broken.conf"
        broken.symlink_to(root / "does-not-exist.conf")
        st2 = json.loads(run_proton(env, "state").stdout)
        by_file = {p["file"]: p for p in st2["bine"]["profiles"]}
        assert by_file["broken.conf"]["brokenSymlink"] is True
        assert by_file["Metaphor_ReFantazio.conf"]["enabled"] is False
        assert by_file["Metaphor_ReFantazio.conf"]["pluginMode"] == "replace"
        assert by_file["Metaphor_ReFantazio.conf"]["interceptRoles"] == "upscaler"
        assert by_file["Metaphor_ReFantazio.conf"]["drsUiLayersNative"] is True
        assert by_file["Metaphor_ReFantazio.conf"]["fsr4AssetsDir"] == "/tmp/fsr4-assets"
        assert "ui_fragment_shaders=26cfff10e9ff4ce3" in by_file["Metaphor_ReFantazio.conf"]["extraLines"]

        # 7. Защита от path traversal в имени профиля
        bad = run_proton(env, "bine-delete-profile", "../escape.conf", check=False)
        assert bad.returncode != 0

        # 8. Удаление профиля
        deleted = json.loads(run_proton(env, "bine-delete-profile", "Metaphor_ReFantazio.conf").stdout)
        assert deleted["ok"] is True and not pfile.exists()

    print("pixel-proton: все проверки (флаги + bine) пройдены")


if __name__ == "__main__":
    main()
