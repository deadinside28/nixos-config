🇷🇺 [Читать на русском](README.md)

# ❄️ NixOS Gaming Config & Pixel Shell

![NixOS](https://img.shields.io/badge/NixOS-Unstable%20(Flakes)-5277C3?logo=nixos&logoColor=white)
![Hyprland](https://img.shields.io/badge/Hyprland-0.57.2%20(Lua)-58E1FF?logo=hyprland&logoColor=white)
![Quickshell](https://img.shields.io/badge/Shell-Pixel%20Shell%20(MD3E)-6750A4?logo=qt&logoColor=white)
![Kernel](https://img.shields.io/badge/Kernel-CachyOS%20%2B%20scx-1793D1)

A declarative **NixOS** configuration (Flakes + Home Manager): a gaming desktop built on **Hyprland 0.57.2** (native Lua config) and a custom shell, **Pixel Shell**, powered by [Quickshell](https://quickshell.org) and a standalone **Material 3 Expressive (`Pixel.MD3E`)** QML component library in the style of Pixel desktop mode / Aluminium OS.

The goal is one cohesive desktop environment rather than a tiling WM with loosely bolted-on panels: fonts, wallpaper-derived colors, cursor, animations and file pickers match everywhere — across native GTK/Qt apps, Flatpak, `cpak` and AppImage.

---

## 🖼️ Screenshots

![Desktop and Bento MD3E Fastfetch](docs/screenshots/desktop.webp)

| Quick Settings & Notifications (MD3E) | App Launcher |
| :---: | :---: |
| ![Quick Settings](docs/screenshots/quicksettings.webp) | ![App Launcher](docs/screenshots/launcher.webp) |
| **Settings (Wallpaper & Style)** | **Task Manager** |
| ![Settings](docs/screenshots/settings.webp) | ![Task Manager](docs/screenshots/taskmanager.webp) |

---

## 💻 Hardware

| Component | Model |
| :--- | :--- |
| **CPU** | AMD Ryzen 7 5700X3D |
| **GPU** | NVIDIA RTX 4060 + AMD (`amd`) |
| **Primary display** | LG Ultrawide `2560×1080 @ 100 Hz` (`DP-3`) |
| **Secondary display** | Acer `1920×1080 @ 100 Hz` (`HDMI-A-1`) |

---

## 🎯 Architecture: Single Source of Truth

Everything specific to the user, appearance or machine is declared once and passed to modules via `specialArgs`:

* `username` and `configDir` in [`flake.nix`](flake.nix) — not hardcoded anywhere else.
* `appearance` in [`flake.nix`](flake.nix) — fonts (`Google Sans Medium`, `JetBrainsMono Nerd Font`), sizes and cursor (`Adwaita 24`) propagated to GTK, Qt, terminal, Flatpak, `cpak` and AppImage.
* `hosts/<name>/host.nix` — per-machine monitors, default workspaces, AMD CPU/GPU and undervolt settings. The directory name becomes the hostname.
* `system.json` — system-level toggles editable from the GUI (**Settings → System**) and consumed by [`modules/system/gui-settings.nix`](modules/system/gui-settings.nix).
* [`pixel-shell/`](pixel-shell/README.md) — standalone shell flake wired via `inputs.pixel-shell` (reusable in any NixOS config or on Arch/CachyOS).

---

## 📱 Pixel Shell & Built-in Apps

Custom desktop shell (**standalone flake [`pixel-shell/`](pixel-shell/README.md)**) built with **Quickshell**, **Pixel.MD3E** (`pixel-shell/md3e`), dynamic wallpaper palettes (`matugen`) and Material 3 Expressive spring motion:

* **Taskbar & Screen Frame (`ScreenHost` + `Taskbar`)** — unified host window with a single blur pass (no seams between the bar and slide-out panels), configurable edge, app strip, tray, notifications and status pill.
* **App Launcher (`SUPER + Space`)** — fuzzy search, frequent apps, custom folders, calculator (`=2+2`), terminal runner (`>htop`) and web search.
* **Quick Settings (`SUPER + N`)** — fixed-height two-column Android 16 / Pixel Desktop shade: split tiles, three separate MD3E slider cards (per-monitor DDC/CI brightness, microphone, master + per-app audio mixer), wavy-seekbar MPRIS media card and notification center with large screenshot previews.
* **Circle to Search & Screen Translate (`SUPER + A` / `SUPER + SHIFT + T`)** — select any screen region for Google Lens search or live on-screen translation (RapidOCR + Tesseract fast models + Google Translate).
* **Task Manager (`CTRL + SHIFT + Esc` / `SUPER + SHIFT + Esc`)** — live CPU, RAM, GPU (3D, copy, video decode/encode, VRAM), disk, network, processes, autostart and `systemd` services.
* **Settings (`SUPER + S`)** — full system configuration GUI: Wi‑Fi/Network, Bluetooth, Displays (drag layout, VRR, auto-revert), Sound, Wallpaper & **Steam Workshop Wallpaper Engine**, App Menu Editor, Window Modes, Keyboard & Mouse, Storage, Services and **System** (edits `system.json` and rebuilds NixOS via `pixel-rebuild` with Polkit prompt and live progress).
* **Built-in apps replacing GNOME counterparts (isolated out-of-process apps via `pixel-app` — zero idle RAM/VRAM in the panel):**
  * **Files (`SUPER + E`, `pixel-files`)** — file manager, properties dialog, SFTP/SSH, AppImage menu integration and an optional custom `xdg-desktop-portal` FileChooser ([`docs/filechooser.md`](docs/filechooser.md)).
  * **Store (`pixel-store`)** — Flathub storefront (`AppStream` + `appstream://`) and unified search across Flathub, Nixpkgs and Chaotic-Nyx.
  * **Notes (`pixel-notes`)** — Markdown notes in `~/Documents/Заметки` with folders, search and pinning.
  * **Calendar (`pixel-calendar`)** — month/week/day/agenda views, `.ics` import/export and a dedicated `pixel-reminders` service.
  * **Archiver (`pixel-files`)** — standalone window for `zip`, `7z`, `rar`, `tar.*`.
* **Android Quick Share** — built-in `pixel-quickshare` Rust service for sending/receiving files over LAN ([`docs/quickshare.md`](docs/quickshare.md)).
* **Live wallpaper auto-pause (`mpvpaper` & `linux-wallpaperengine`)** — automatic `SIGSTOP` across all monitors (or per-monitor, configurable in Wallpaper & Style) when any fullscreen game/window is active in Hyprland (0% CPU / 0% GPU) and instant `SIGCONT` on minimize or exit.
* **Spring-loaded workspaces (`dndSpring`)** — drag files to screen edges to switch workspaces or scroll the window tape.
* **Extras:** hotkey cheatsheet (`SUPER + ~`), overview (`SUPER + TAB`), clipboard history with image previews (`SUPER + V`, `cliphist`), lock screen (`SUPER + ALT + L`), **Pixel Greeter** login screen, **Pixel Proton** (global Proton flags, DLSS/FSR/XeSS DLL swapper, and `VkLayer_bine_shader_mods` / `bine` game profiles GUI), power menu (`SUPER + SHIFT + Q`), Polkit agent, OSD and automatic drive mounting (`pixel-automount`).

---

## ⚙️ System, Gaming & App Compatibility

* **Kernel & performance:** `linuxPackages_cachyos-eac-bin` from [Chaotic-Nyx](https://github.com/chaotic-cx/nyx) + `sched-ext` (`scx-loader`), signed NVIDIA modules (ryzen_smu disabled), quiet Plymouth boot and **Pixel Greeter** on `greetd` (Quickshell + `Pixel.MD3E` with PAM `gnome-keyring` unlock).
* **Hyprland 0.57.2 (Lua):** `scrolling` layout by default with instant per-workspace window mode switching (`SUPER + SHIFT + Space`).
* **Gaming & streaming:** Steam (Gamescope + `-pipewire`), Gamemode, MangoHud / MangoJuice, Lutris, Heroic, ProtonPlus, Protontricks, LACT, Sunshine (Moonlight / MoonDeck), GPU Screen Recorder (AV1, 60 FPS), `vm.unprivileged_userfaultfd = 1` (`bine-ps4` `UFFD_WP_ASYNC` + `PAGEMAP_SCAN`), and built-in `VkLayer_bine_shader_mods` / `bine` game profile management in Pixel Proton.
* **Dev & AI:** Zed, Kitty + Fish + **Fastfetch** (Bento MD3E cards with vector NixOS logo via `kitty-direct`), Google Antigravity 2.0 (`antigravity-nix`), Claude Code, Codex, Docker, Distrobox, WinBoat.
* **Uniform look & file pickers:** `Google Sans Medium` via `fontconfig`, Qt themed via GTK, unified `xdg-desktop-portal` file chooser across GTK3/4, Qt (`qt-portal-theme`), Flatpak, `cpak` and AppImage (`nix-ld` + FUSE direct execution, FHS mounts for `/usr/share/{fonts,icons,themes}`).

---

## 🖥️ Monitors & Workspaces

Configured in [`hosts/nixos/host.nix`](hosts/nixos/host.nix):

* **Primary (`DP-3`, LG Ultrawide):** workspaces **1–4** + **5 (Gaming)** (`SUPER + [1–4, G]`). Games, Gamescope and launchers automatically open floating on workspace **5**.
* **Secondary (`HDMI-A-1`, Acer):** workspaces **6–9** (`SUPER + [F1–F4]`) — **6:** Discord, **7:** Telegram, **8:** YouTube Music, **9:** Steam.

---

## ⌨️ Keybindings

Main modifier: **`SUPER` (Win)**. Full list in [`modules/hyprland/binds.lua`](modules/hyprland/binds.lua).

| Hotkey | Action |
| :--- | :--- |
| `SUPER + ~` | Hotkey cheatsheet |
| `SUPER + Space` | App launcher |
| `SUPER + W` / `T` / `E` / `C` | Chrome / Kitty / Files / Zed |
| `SUPER + S` / `Y` / `N` | Settings / Wallpaper & style / Quick settings |
| `SUPER + V` / `TAB` | Clipboard / Window overview |
| `CTRL + SHIFT + Esc` / `SUPER + SHIFT + Esc` | Pixel Shell Task Manager |
| `SUPER + M` | `btop` overlay (`special:monitor`) |
| `SUPER + SHIFT + S` / `A` / `D` | Screenshot region / full screen / active window |
| `SUPER + A` / `SUPER + SHIFT + T` | Circle to Search (Google Lens) / Screen translate |
| `ALT + F9` / `ALT + F10` | Screen recording panel / quick start-stop |
| `SUPER + Q` / `SUPER + Esc` | Close window / `hyprctl kill` |
| `SUPER + ALT + Space` / `SUPER + SHIFT + Space` | Toggle floating / cycle workspace window mode |
| `SUPER + F` / `SUPER + D` | Fullscreen / maximize |
| `SUPER + SHIFT + Q` / `SUPER + ALT + L` | Power menu / Lock screen |

---

## 📦 Installation & Updates

> **Adapting to another machine:** copy `hosts/nixos` to `hosts/<hostname>`, replace `hardware-configuration.nix`, adjust `disks.nix` and `host.nix` (set `undervolt = null;`), and update `username` / `configDir` in `flake.nix`.

```bash
git clone https://github.com/deadinside28/nixos-config.git ~/nixos-config
cd ~/nixos-config
sudo nixos-rebuild switch --flake .#nixos
```

Update everything or a single flake input (e.g., Antigravity):
```bash
nix flake update && sudo nixos-rebuild switch --flake .#nixos
nix flake update antigravity-nix && sudo nixos-rebuild switch --flake .#nixos
```

Run automated checks (`shell-load` incl. out-of-process apps, `md3e`, `portal`, `portal-qt`, `quickshare`, `proton`, `fileops`, `storage`, `store`, `reminders`, `calendar`):
```bash
nix flake check               # root flake + NixOS eval + 11 shell checks
nix flake check ./pixel-shell # standalone pixel-shell flake checks
```

---

## ⚠️ Known Limitations

* **Steam Remote Play on Wayland** may flicker or crash (upstream Steam issue). Use Gamescope or Sunshine + Moonlight for reliable streaming.
* **Wine** draws its own file chooser by default; host dialogs are available via a patched Wine build in **Settings → System → Gaming** ([`docs/filechooser.md`](docs/filechooser.md)).
