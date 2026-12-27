# Pixel Shell (Quickshell + Material 3 Expressive)

Самостоятельный flake оболочки **Pixel Shell** для **Hyprland** (в стиле Pixel Desktop / Aluminium OS):

- **`Pixel.MD3E`** (`md3e/`) — библиотека виджетов Material 3 Expressive на чистом Qt Quick (`Theme`, `ThemeFile`, 18 компонентов).
- **Лёгкая оболочка (`qml/shell.qml`)** — панель задач, единое окно-хост `ScreenHost`, лаунчер, шторка быстрых настроек и уведомлений, буфер обмена, обзор окон, шпаргалка, экран блокировки, Polkit-агент, OSD, Lens/перевод экрана, Диспетчер задач, Pixel Proton (флаги Proton, подмена DLL и управление `VkLayer_bine_shader_mods` / игровыми DRS-профилями `bine`), авто-пауза живых обоев (`mpvpaper` и `linux-wallpaperengine` через `SIGSTOP`/`SIGCONT` на всех мониторах при полноэкранных играх), Настройки.
- **Вынесенные приложения (`pixel-app`)** — «Файлы» (+ «Архиватор» и «Свойства»), «Магазин», «Заметки» и «Календарь» запускаются в собственных изолированных процессах Quickshell (`app-*.qml`) и автоматически завершаются после закрытия окон, не удерживая память и VRAM в процессе панели.
- **`pixel-portal` + `qt-portal-theme`** — собственный `xdg-desktop-portal` FileChooser с откатом на GTK и Qt6 QPA-плагином темы `hyprland`.
- **`pixel-quickshare`** — Rust-служба Quick Share с Android (`rqs_lib`: LAN mDNS, BLE, Wi-Fi Direct).
- **Pixel Greeter (`greeter/`)** — графический экран входа поверх `greetd`.

---

## Подключение к своему NixOS (Flakes + Home Manager)

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pixel-shell = {
      url = "github:deadinside28/pixel-shell"; # или path:./pixel-shell внутри монорепо
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, home-manager, pixel-shell, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        pixel-shell.nixosModules.default
        {
          services.pixel-shell = {
            portal.enable = true;
            quickShare.enable = true;
            # Опционально: экран входа Pixel Greeter
            # greeter = { enable = true; user = "alice"; };
          };
        }
        home-manager.nixosModules.home-manager
        {
          home-manager.users.alice = {
            imports = [ pixel-shell.homeManagerModules.default ];
            programs.pixel-shell = {
              enable = true;
              flakeDir = "/home/alice/nixos-config";
              hostname = "myhost";
            };
          };
        }
      ];
    };
  };
}
```

### Отдельные пакеты flake

```bash
nix build .#md3e             # библиотека Pixel.MD3E
nix build .#portal           # xdg-desktop-portal FileChooser
nix build .#qt-portal-theme  # Qt6 плагин темы «hyprland»
nix build .#quickshare       # Rust-служба Quick Share
nix build .#lens             # OCR + Google Lens / перевод экрана
nix build .#icons            # значки приложений Pixel Shell
```

---

## Использование на Arch / CachyOS (без NixOS)

Все компоненты можно собрать и поставить напрямую:

1. Установите зависимости: `quickshell`, `qt6-base`, `qt6-declarative`, `qt6-shadertools`, `matugen`, `cliphist`, `wl-clipboard`, `grim`, `slurp`, `hyprpicker`, `hyprsunset`, `ddcutil`, `ttf-material-symbols-variable-git`.
2. Скопируйте `md3e/Pixel` в `/usr/lib/qt6/qml/Pixel` (или добавьте путь в `QML_IMPORT_PATH`).
3. Соберите шейдеры: `for f in shaders/*.frag; do qsb --qt6 -o "qml/shaders/$(basename "$f").qsb" "$f"; done`.
4. Скопируйте `qml/` в `~/.config/quickshell/pixel/` и создайте `common/Nix.qml` с путями к утилитам (`matugen`, `fileops.sh`, `taskman.py`, `proton.py` и т.д.).
5. При желании соберите `quickshare/` (`cargo build --release`) и `qt-portal-theme/` (`cmake -B build && cmake --build build`).
6. Запускайте оболочку: `quickshell -c pixel`, а тяжёлые приложения — `quickshell -p ~/.config/quickshell/pixel/app-files.qml` (аналогично `app-store`, `app-notes`, `app-calendar`).

---

## Проверки

```bash
nix flake check
```

Прогоняет 11 проверок: `shell-load` (главная оболочка + все 4 вынесенных процесса `app-files`, `app-store`, `app-notes`, `app-calendar` под headless Sway), `md3e`, `portal`, `portal-qt`, `quickshare`, `proton` (флаги + `bine`), `fileops`, `storage`, `store`, `reminders`, `calendar`.
