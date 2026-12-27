🇬🇧 [Read this in English](README_EN.md)

# ❄️ NixOS Gaming Config & Pixel Shell

![NixOS](https://img.shields.io/badge/NixOS-Unstable%20(Flakes)-5277C3?logo=nixos&logoColor=white)
![Hyprland](https://img.shields.io/badge/Hyprland-0.57.2%20(Lua)-58E1FF?logo=hyprland&logoColor=white)
![Quickshell](https://img.shields.io/badge/Shell-Pixel%20Shell%20(MD3E)-6750A4?logo=qt&logoColor=white)
![Kernel](https://img.shields.io/badge/Kernel-CachyOS%20%2B%20scx-1793D1)

Декларативная конфигурация **NixOS** (Flakes + Home Manager): игровой десктоп на **Hyprland 0.57.2** (конфиг на Lua) с собственной оболочкой **Pixel Shell** на [Quickshell](https://quickshell.org) и библиотекой компонентов **Material 3 Expressive (`Pixel.MD3E`)** в духе режима рабочего стола Pixel / Aluminium OS.

Главная цель конфига — ощущение цельного окружения рабочего стола, а не разрозненного набора оконного менеджера и панелек: шрифты, палитра из обоев, курсор, анимации и диалоги выбора файлов совпадают везде — в нативных GTK/Qt-программах, Flatpak, `cpak` и AppImage.

---

## 🖼️ Скриншоты

![Рабочий стол и Fastfetch Bento MD3E](docs/screenshots/desktop.webp)

| Быстрые настройки и уведомления (MD3E) | Лаунчер приложений |
| :---: | :---: |
| ![Быстрые настройки](docs/screenshots/quicksettings.webp) | ![Лаунчер](docs/screenshots/launcher.webp) |
| **Настройки (Обои и стиль)** | **Диспетчер задач** |
| ![Настройки](docs/screenshots/settings.webp) | ![Диспетчер задач](docs/screenshots/taskmanager.webp) |

---

## 📑 Содержание

- [Скриншоты](#%EF%B8%8F-скриншоты)
- [Железо](#-железо)
- [Архитектура: единая точка правды](#-архитектура-единая-точка-правды)
- [Pixel Shell и встроенные приложения](#-pixel-shell-и-встроенные-приложения)
- [Система, игры и совместимость](#-система-игры-и-совместимость)
- [Мониторы и воркспейсы](#%EF%B8%8F-мониторы-и-воркспейсы)
- [Горячие клавиши](#%EF%B8%8F-горячие-клавиши)
- [Структура репозитория](#-структура-репозитория)
- [Установка и обновление](#-установка-и-обновление)
- [Проверки и тесты](#-проверки-и-тесты)
- [Известные ограничения](#%EF%B8%8F-известные-ограничения)

---

## 💻 Железо

| Компонент | Модель |
| :--- | :--- |
| **CPU** | AMD Ryzen 7 5700X3D |
| **GPU** | NVIDIA RTX 4060 + AMD (`amd`) |
| **Основной монитор** | LG Ultrawide `2560×1080 @ 100 Hz` (`DP-3`) |
| **Дополнительный монитор** | Acer `1920×1080 @ 100 Hz` (`HDMI-A-1`) |

---

## 🎯 Архитектура: единая точка правды

Всё, что зависит от пользователя, внешнего вида или конкретной машины, задаётся один раз и пробрасывается во все модули через `specialArgs`:

* `username` и `configDir` в [`flake.nix`](flake.nix) — имя пользователя и путь к флейку (`~/nixos-config` по умолчанию) нигде больше не зашиты.
* `appearance` в [`flake.nix`](flake.nix) — единые шрифты (`Google Sans Medium`, `JetBrainsMono Nerd Font`), кегли и курсор (`Adwaita 24`) для GTK, Qt, терминала, Flatpak, `cpak` и AppImage.
* `hosts/<имя>/host.nix` — железо конкретной машины (мониторы, стартовые воркспейсы, AMD CPU/GPU, параметры андервольта). Имя папки становится именем хоста.
* `system.json` — системные настройки, которыми можно управлять прямо из GUI («Настройки → Система») и которые читает [`modules/system/gui-settings.nix`](modules/system/gui-settings.nix).
* [`pixel-shell/`](pixel-shell/README.md) — самостоятельный flake оболочки, подключённый как `inputs.pixel-shell` (готов к использованию в любом NixOS-конфиге или на Arch/CachyOS).

---

## 📱 Pixel Shell и встроенные приложения

Собственная оболочка (**самостоятельный flake [`pixel-shell/`](pixel-shell/README.md)**), построенная на **Quickshell** и переиспользуемой QML-библиотеке **Pixel.MD3E** (`pixel-shell/md3e`) с динамической палитрой из обоев (`matugen`) и пружинными анимациями Material 3 Expressive:

* **Панель задач и рамка экрана (`ScreenHost` + `Taskbar`)** — единое окно-хост с общим размытием (без швов между панелью и выезжающими меню), расположение у любого края, индикаторы окон, трей, уведомления и таблетка статуса.
* **Лаунчер (`SUPER + Space`)** — нечёткий поиск приложений, часто используемые, папки, калькулятор (`=2+2`), запуск команд в терминале (`>htop`) и поиск в интернете.
* **Быстрые настройки (`SUPER + N`)** — двухколоночная шторка фиксированной высоты в стиле Android 16 / Pixel Desktop: сплит-плитки, три отдельных блока MD3E-слайдеров (яркость каждого монитора по DDC/CI, микрофон, общий звук и микшер по приложениям), медиаплеер MPRIS с волнистым прогресс-баром и центр уведомлений с крупными превью скриншотов.
* **Обвести и найти / перевод экрана (`SUPER + A` / `SUPER + SHIFT + T`)** — как на Pixel: поиск выделенной области в Google Lens и перевод текста прямо поверх экрана (RapidOCR + быстрые модели Tesseract + Google Translate).
* **Диспетчер задач (`CTRL + SHIFT + Esc` / `SUPER + SHIFT + Esc`)** — живая телеметрия ЦП, ОЗУ, ГПУ (3D, копирование, видеодекодер/кодер, VRAM), дисков, сети, процессов, автозагрузки и служб `systemd`.
* **«Настройки» (`SUPER + S`)** — единое окно настройки всей системы: сеть/Wi‑Fi, Bluetooth, мониторы (с перетаскиванием, VRR и автооткатом), звук, обои и **Wallpaper Engine** из Steam Workshop, редактор меню приложений, режимы окон, клавиатура/мышь, память, службы и раздел **«Система»** (правит `system.json` и пересобирает NixOS через `pixel-rebuild` с прогрессом и окном Polkit).
* **Свои приложения вместо GNOME-аналогов (вынесены в отдельные процессы через `pixel-app` — 0 МБ простоя в панели):**
  * **«Файлы» (`SUPER + E`, процесс `pixel-files`)** — файловый менеджер, свойства файлов, SFTP/SSH, интеграция AppImage в меню приложений и собственный портал выбора файлов ([`docs/filechooser.md`](docs/filechooser.md)).
  * **«Магазин» (процесс `pixel-store`)** — витрина Flathub (AppStream + `appstream://`) и поиск по Flathub, Nixpkgs и Chaotic-Nyx с установкой пакетов в `system.json`.
  * **«Заметки» (процесс `pixel-notes`)** — Markdown-заметки в `~/Documents/Заметки` с папками, поиском и закреплением.
  * **«Календарь» (процесс `pixel-calendar`)** — месяц/неделя/день/повестка, импорт/экспорт `.ics` и отдельная служба напоминаний `pixel-reminders`.
  * **«Архиватор» (в процессе `pixel-files`)** — отдельное окно для `zip`, `7z`, `rar`, `tar.*`.
* **Quick Share с Android** — встроенная служба `pixel-quickshare` для приёма и отправки файлов по локальной сети ([`docs/quickshare.md`](docs/quickshare.md)).
* **Авто-пауза живых обоев (`mpvpaper` и `linux-wallpaperengine`)** — автоматический `SIGSTOP` всех живых обоев (или только активного монитора — опция в «Обои и стиль») при полноэкранной игре/окне в Hyprland (0% CPU и 0% GPU) и мгновенный `SIGCONT` при закрытии или сворачивании.
* **Перетаскивание файлов между воркспейсами (`dndSpring`)** — пружинящие воркспейсы у верхнего края и автопрокрутка ленты у боковых краёв.
* **Прочее:** шпаргалка горячих клавиш (`SUPER + ~`), обзор окон (`SUPER + TAB`), история буфера обмена с превью изображений (`SUPER + V`, `cliphist`), экран блокировки (`SUPER + ALT + L`), экран входа **Pixel Greeter**, меню питания (`SUPER + SHIFT + Q`), **Pixel Proton** (глобальные флаги Proton, подмена DLSS/FSR/XeSS DLL и управление `VkLayer_bine_shader_mods` / профилями `bine`), агент Polkit, OSD и автоподключение дисков/SSD (`pixel-automount`).

---

## ⚙️ Система, игры и совместимость

### Производительность и система
* **Ядро:** `linuxPackages_cachyos-eac-bin` из [Chaotic-Nyx](https://github.com/chaotic-cx/nyx) + планировщик `sched-ext` (`scx-loader`).
* [Подготовка Secure Boot и проверка EAC](docs/eac.md). Андервольт через `ryzen_smu` отключён.
* **Вход и загрузка:** тихий Plymouth с логотипом материнской платы, графический экран входа **Pixel Greeter** на `greetd` (Quickshell + `Pixel.MD3E` поверх минимального Hyprland, автоматическая разблокировка `gnome-keyring` через PAM).
* **Hyprland 0.57.2 (Lua):** раскладка `scrolling` по умолчанию + переключение режимов окон на лету (Лента / Мозаика / Главное окно / Смешанный / Плавающие) через `SUPER + SHIFT + Space`.

### Гейминг и медиа
* **Steam** (с Gamescope и `-pipewire` для Steam Remote Play), Gamemode, MangoHud / MangoJuice, Lutris, Heroic, ProtonPlus, Protontricks, LACT.
* **`bine` и эмуляция:** включён `vm.unprivileged_userfaultfd = 1` (для `UFFD_WP_ASYNC` + `PAGEMAP_SCAN` в `bine-ps4`), а в **Pixel Proton** встроено управление Vulkan-слоем `VkLayer_bine_shader_mods` / `VK_LAYER_BINE_implicit` и игровыми DRS-профилями (`~/.config/bine/games/*.conf`).
* **Sunshine** (автозапуск, открытые порты, Avahi для Moonlight / MoonDeck).
* **Запись экрана** через GPU Screen Recorder (AV1, 60 FPS) с панелью выбора области и звука.
* **Разработка и ИИ:** Zed, Kitty + Fish + **Fastfetch** (Bento-карточки в стиле MD3E с векторным логотипом NixOS через `kitty-direct`), Google Antigravity 2.0 (`antigravity-nix`), Claude Code, Codex, Docker, Distrobox, WinBoat.

### Единый вид и форматы приложений
* **Google Sans Medium** подменяет обычное начертание через `fontconfig`, Qt наследует тему и шрифт от GTK.
* **Единый диалог выбора файлов** через `xdg-desktop-portal` для GTK3/GTK4, Qt (через свой плагин `qt-portal-theme`), Flatpak, `cpak` и AppImage; опционально — системные диалоги для Wine ([`docs/filechooser.md`](docs/filechooser.md)).
* **Flatpak** (`nix-flatpak` + автообновление), **[cpak](https://github.com/Containerpak/cpak)**, **AppImage** (прямой запуск через `nix-ld` + FUSE без распаковки и кеша, FHS-совместимость для `/usr/share/{fonts,icons,themes}`).

---

## 🖥️ Мониторы и воркспейсы

Настраиваются в [`hosts/nixos/host.nix`](hosts/nixos/host.nix) (генерирует `hypr/host.lua`):

* **Основной монитор (`DP-3`, LG Ultrawide):**
  * Воркспейсы **1–4** и игровой **5 (Gaming)** — `SUPER + [1–4, G]`.
  * Игры (`content = game`), Gamescope и лаунчеры (Lutris, Heroic, Bottles) автоматически открываются на воркспейсе **5** в плавающем режиме.
* **Дополнительный монитор (`HDMI-A-1`, Acer):**
  * Воркспейсы **6–9** — `SUPER + [F1–F4]`:
    * `6 (F1)` — Discord
    * `7 (F2)` — Telegram
    * `8 (F3)` — YouTube Music
    * `9 (F4)` — Steam

---

## ⌨️ Горячие клавиши

Основной модификатор — **`SUPER` (Win)**. Все бинды описаны в [`modules/hyprland/binds.lua`](modules/hyprland/binds.lua).

### 🚀 Запуск и оболочка
| Сочетание | Действие |
| :--- | :--- |
| `SUPER + ~` | Шпаргалка горячих клавиш |
| `SUPER + Space` | Лаунчер приложений |
| `SUPER + W` | Google Chrome |
| `SUPER + T` | Терминал (Kitty) |
| `SUPER + E` | «Файлы» |
| `SUPER + C` | Zed |
| `SUPER + S` | «Настройки» |
| `SUPER + Y` | «Настройки → Обои и стиль» |
| `SUPER + N` | Быстрые настройки и уведомления |
| `SUPER + V` | История буфера обмена |
| `SUPER + TAB` | Обзор окон |
| `CTRL + SHIFT + Esc` / `SUPER + SHIFT + Esc` | «Диспетчер задач» Pixel Shell |
| `SUPER + M` | `btop` в выезжающем воркспейсе (`special:monitor`) |
| `SUPER + SHIFT + Q` | Меню питания |
| `SUPER + ALT + L` | Блокировка экрана |

### 📸 Скриншоты, запись экрана и Lens
| Сочетание | Действие |
| :--- | :--- |
| `SUPER + SHIFT + S` | Скриншот области (в буфер + `~/Pictures/Screenshots`) |
| `SUPER + SHIFT + A` | Скриншот всего экрана |
| `SUPER + SHIFT + D` | Скриншот активного окна |
| `SUPER + A` | Обвести и найти (Google Lens) |
| `SUPER + SHIFT + T` | Перевод текста на экране |
| `ALT + F9` | Панель выбора параметров записи экрана / стоп |
| `ALT + F10` | Быстрый старт/стоп записи с прошлыми настройками |

### 🪟 Окна и воркспейсы
| Сочетание | Действие |
| :--- | :--- |
| `SUPER + Q` / `SUPER + Esc` | Закрыть окно / принудительно убить (`hyprctl kill`) |
| `SUPER + ALT + Space` | Переключить плавающий режим окна |
| `SUPER + SHIFT + Space` | Сменить режим окон текущего стола |
| `SUPER + F` / `SUPER + D` | Полный экран / развернуть с панелью |
| `SUPER + J` | Переключить направление разделения |
| `SUPER + Стрелки` / `SUPER + SHIFT + Стрелки` | Фокус / перемещение окна |
| `ALT + Tab` | Следующее окно |
| `SUPER + ЛКМ / ПКМ` | Перетаскивание / изменение размера окна |
| `SUPER + [1–4, G]` / `SUPER + [F1–F4]` | Переключить воркспейс (1-й / 2-й монитор) |
| `SUPER + SHIFT + [1–4, G, F1–F4]` | Перенести окно на воркспейс |
| `SUPER + CTRL + ←/→/↓` | Соседний / пустой воркспейс на мониторе |
| `SUPER + Колесо` | Листать воркспейсы |

---

## 🗃 Структура репозитория

```text
flake.nix                      Входы, username, appearance, system.json, сборка хостов и checks
system.json                    Системные параметры из GUI («Настройки → Система»)
configuration.nix              Точка сборки системных модулей NixOS
home.nix                       Точка сборки модулей Home Manager

hosts/nixos/                   Конфигурация машины (имя папки = имя хоста)
  host.nix                     Мониторы, воркспейсы, AMD GPU, параметры андервольта
  default.nix                  Подключение железа (hardware-configuration.nix, disks.nix)

modules/system/                Системные модули NixOS
  boot.nix                     Загрузчик, параметры ядра, Plymouth, андервольт
  eac.nix                      CachyOS EAC, подписанный systemd-boot и служба EOS
  gpu-nvidia.nix               Профиль RTX 4060 (по умолчанию) и специализация amd
  desktop.nix                  Hyprland, Pixel Greeter (greetd), порталы, шрифты
  gui-settings.nix             Применение system.json к опциям NixOS
  gaming.nix                   Steam, Gamescope, Sunshine, LACT
  packages.nix                 Системные пакеты
  services.nix                 Звук, Flatpak, cpak, Docker, сети и службы
  appimage.nix                 Прямой запуск AppImage и шим appimage-run
  appimage-menu.nix            Интеграция AppImage в меню и MIME по умолчанию
  fhs-compat.nix, nix-ld.nix   Совместимость с FHS и сторонними бинарниками
  google-sans.nix              Шрифт Google Sans
  quickshare.nix               Служба Quick Share
  wine-portal.nix              Сборка Wine с системным диалогом выбора файлов
  network.nix, users.nix       Сеть, локаль, пользователь

modules/                       Модули Home Manager
  appearance.nix               GTK/Qt, fontconfig, курсор
  cpak-policy.nix              Общая политика порталов для cpak
  keyring/                     Опциональная TPM-разблокировка связки ключей (pixel-keyring)
  terminal.nix, btop.nix       Kitty, Fish, Fastfetch, btop
  hyprland/                    Конфиг Hyprland на Lua (hyprland.lua, binds.lua, windowrules.lua, host.nix, recover.sh)

pixel-shell/                   Самостоятельный flake Pixel Shell (подключается как inputs.pixel-shell)
  flake.nix                    Выходы: nixosModules, homeManagerModules, packages, 11 checks
  nixos.nix, home-manager.nix  Типизированные модули NixOS и Home Manager (pixel-app, pixel-*, matugen)
  desktop-entries.nix          Ярлыки (.desktop) встроенных и вынесенных приложений оболочки
  lens.nix                     Обёртка pixel-lens (RapidOCR + Tesseract)
  proton.py                    Бэкенд Pixel Proton (флаги Proton, подмена DLL, VkLayer_bine и профили)
  greeter/                     Экран входа Pixel Greeter (Quickshell + MD3E)
  qml/                         Интерфейс (shell.qml + отдельные процессы app-files/store/notes/calendar.qml)
  md3e/                        Самостоятельная QML-библиотека Material 3 Expressive (Pixel.MD3E)
  portal/                      Собственный xdg-desktop-portal FileChooser
  qt-portal-theme/             Qt-плагин темы для портальных диалогов
  quickshare/                  Rust-служба Quick Share (rqs_lib)
  lens/                        OCR + перевод экрана (RapidOCR / Tesseract)
  icons/, shaders/, matugen/   Значки, GLSL-шейдеры, шаблоны цветов

patches/wine/                  Патчи Wine для xdg-desktop-portal FileChooser
scripts/                       ruv.py (андервольт Ryzen), check-eac.sh (проверка EAC)
docs/                          Документация (eac, filechooser, quickshare, releases) и скриншоты (`screenshots/`)
```

---

## 📦 Установка и обновление

> **Для другой машины:** скопируйте `hosts/nixos` в `hosts/<имя-хоста>`, замените `hardware-configuration.nix` (`nixos-generate-config --show-hardware-config`), поправьте `disks.nix` и `host.nix` (андервольт лучше отключить: `undervolt = null;`). В `flake.nix` укажите свой `username` и при необходимости `configDir`.

```bash
# 1. Клонировать репозиторий
git clone https://github.com/deadinside28/nixos-config.git ~/nixos-config
cd ~/nixos-config

# 2. Применить конфигурацию
sudo nixos-rebuild switch --flake .#nixos
```

### Обновление входов
```bash
# Обновить все входы и пересобрать
nix flake update && sudo nixos-rebuild switch --flake .#nixos

# Обновить только один вход (например, Antigravity)
nix flake update antigravity-nix && sudo nixos-rebuild switch --flake .#nixos
```

> Внутри системы пересборку и обновление также можно запускать через `pixel-rebuild switch` или из GUI в **«Настройки → Система»**.
> Flakes учитывают только файлы, известные git — новые файлы нужно добавлять через `git add`.

---

## 🧪 Проверки и тесты

В [`flake.nix`](flake.nix) определены автоматические проверки оболочки, порталов и скриптов:

```bash
nix flake check              # корень + конфигурация NixOS + 11 проверок оболочки
nix flake check ./pixel-shell # автономная проверка самостоятельного flake pixel-shell
```

Проверяются: `shell-load` (главная оболочка и все 4 вынесенных процесса `app-files`, `app-store`, `app-notes`, `app-calendar` под headless Sway без ошибок QML), `md3e`, `portal`, `portal-qt`, `quickshare`, `proton` (флаги + `bine`), `fileops`, `storage`, `store`, `reminders`, `calendar`.

---

## ⚠️ Известные ограничения

* **Steam Remote Play на Wayland** может мигать или вылетать — баг клиента Steam. Надёжнее стримить из сессии Gamescope или через Sunshine + Moonlight.
* **Wine:** стандартные сборки Wine рисуют собственный файловый диалог. Системный диалог включается в «Настройки → Система → Игры → Системные диалоги в Wine» ([`docs/filechooser.md`](docs/filechooser.md)); Proton и раннеры Lutris/Heroic не затрагиваются.
