# Состояние по роадмапу

Что сделано в коде по документу «Pixel DE: требования и план развития» (18.10.2026).

Как проверено без живой системы:
- `nix flake check` проходит: конфигурация NixOS вычисляется, 10 проверок собираются (файловые операции, «Память», магазин, напоминания, календарь, портал на настоящей шине D-Bus, свой диалог из Qt-приложения, загрузка оболочки, библиотека MD3E без Quickshell, сборка службы Quick Share);
- `shell-load` запускает настоящий Quickshell 0.3.2 под headless sway и через IPC открывает все окна и страницы настроек. Ошибка QML роняет проверку;
- собраны пакеты (`writeShellApplication` прогоняет shellcheck), в том числе вариант с включёнными «своим диалогом файлов» и Quick Share.

**На железе не проверялось** то, для чего нужны Hyprland, сон, мониторы, звук и сеть. Чек-лист — в `docs/releases.md`.

| Пункт | Что сделано | Где | Осталось |
|---|---|---|---|
| P0 `extract()`, `transfer()`, вставка | ошибки не теряются, распакованное сохраняется | `modules/shell/fileops.sh`, тест | — |
| P0 пересборка из GUI | отдельная служба `pixel-rebuild.service`, переподключение после перезапуска | `SystemConfig.qml` | проверить `switch` |
| P0 блокировка перед сном | ожидание `secure`, delay-ингибитор logind, `lock-session` | `Power.qml`, `Lock.qml` | проверить крышку и кнопку |
| P1 Flatpak-права | убраны `~/nixos-config`, `xdg-data`, `xdg-cache`, `~/work`; игры и диски (`~/Games`, `/mnt`, `/media`, `/run/media`) открыты всем — эмуляторы и лаунчеры видят игры на любом диске | `modules/hyprland/default.nix` | — |
| P1 AppImage | снова прямой запуск через nix-ld, библиотеки как у appimage-run | `modules/system/appimage.nix`, `nix-ld.nix` | — |
| P1 превью | очередь, лимит, ключ по mtime | `Thumbs.qml` | — |
| P1 `FilesWindow` | виртуализация сетки папок | `FilesWindow.qml` | дальнейшее разбиение файла |
| P1 таймаут systemd | 10 с, docker 30 с | `users.nix` | — |
| Андервольт после сна | без `RemainAfterExit`, цели сна | `boot.nix` | — |
| `stateVersion` | не трогался, как требует роадмап | — | сверить с историей установки |
| 5.4 схема `system.json` | опции `pixel.system`, `schemaVersion` | `gui-settings.nix` | — |
| 5.4 настройки | резервная копия, восстановление, `schemaVersion` | `Settings.qml` | — |
| 5.4 путь к конфигу | `configDir` во `flake.nix` | — | — |
| 6 меню приложений | правки поверх `.desktop`, папки, свои команды, источник | `Apps.qml`, `MenuPage.qml` | ручная сортировка перетаскиванием |
| 7 режимы окон | 5 режимов, свой режим стола, перекладка открытых окон | `WindowModes.qml` | точное дерево тайлинга (сейчас — раскладка и порядок) |
| 8–9 реестр и «Память» | размеры Nix/Flatpak, очистка по правилам | `storage.sh`, `Storage.qml` | расширять правила путей |
| 10 магазин | обзор, категории и подборки Flathub, страницы приложений со скриншотами (AppStream), поиск по Flathub и Nix по `flake.lock`, желаемое/фактическое, `appstream://` | `store.sh`, `store-appstream.py`, `Store.qml` | отмена задач; оценки и отзывы (ODRS) |
| 11 диалог файлов | backend портала, запасной путь в GTK | `modules/shell/portal`, `docs/filechooser.md` | привязка к родителю; проверить Wine (`wine-portal.nix`) на живой системе |
| 12 заметки, календарь | Markdown-заметки; календарь с повторами, `.ics`, службой напоминаний | `Notes.qml`, `Calendar.qml`, `reminders.sh` | синхронизация (по решению) |
| 12.3 замена GNOME | убраны Nemo, File Roller, GNOME Calendar, Baobab, pavucontrol, Bazaar — их заменяют приложения оболочки | `packages.nix`, `appimage-menu.nix` | GNOME Text Editor остался: «Заметки» не открывают произвольные файлы |
| 13 Quick Share | своя служба `pixel-quickshare` на `rqs_lib`: приём с согласием, отправка из «Файлов», видимость плиткой; сквозной тест в двух сетевых пространствах | `modules/shell/quickshare`, `docs/quickshare.md` | проверить с телефоном; «Ваши устройства» — блокер аккаунта |
| 14 метрики | `pixel-metrics` (PSS/USS, VRAM, CPU) | `metrics.sh` | снять исходный замер |
| 15 выпуски | процесс, схемы, сценарии | `docs/releases.md` | — |
| 5.2 общая MD3E-библиотека | `Pixel.MD3E`: тема и 18 виджетов на чистом Qt Quick, `ThemeFile` для самостоятельных приложений; «Файлы», «Магазин», «Заметки» и «Календарь» вынесены в отдельные процессы (`pixel-app` + `app-*.qml`), сама оболочка выделена в самостоятельный flake `pixel-shell/` | `pixel-shell/` | вынос оставшихся редко используемых окон при необходимости |
| Производительность | одно окно-хост на монитор (`ScreenHost`); `reserved` в правиле монитора; отключены `glthread` и `GALLIUM_THREAD`; авто-пауза `mpvpaper` через `SIGSTOP`/`SIGCONT` при полноэкранных окнах/играх; `vm.unprivileged_userfaultfd = 1` и управление `VkLayer_bine_shader_mods` / профилями `bine` в Pixel Proton | `ScreenHost.qml`, `WallpaperEngine.qml`, `ProtonWindow.qml`, `gaming.nix` | сверить `pixel-metrics` на живой системе |
