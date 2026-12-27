# Ярлыки (.desktop) встроенных приложений Pixel Shell.
{...}: {
  xdg.desktopEntries = {
    pixel-shell-settings = {
      name = "Настройки";
      genericName = "Настройки системы";
      comment = "Сеть, экран, звук, обои, приложения, службы и параметры NixOS";
      icon = "pixel-shell-settings";
      exec = "pixel-shell settings toggle";
      categories = ["Settings" "System"];
    };

    pixel-shell-taskmanager = {
      name = "Диспетчер задач";
      genericName = "Мониторинг системы и процессов";
      comment = "Процессы, автозагрузка, службы и нагрузка ЦП, ОЗУ, ГПУ (3D, декодер, кодер), дисков и сети";
      icon = "pixel-shell-taskmanager";
      exec = "pixel-shell taskmanager toggle";
      categories = ["System" "Monitor" "Utility"];
    };

    pixel-shell-proton = {
      name = "Proton";
      genericName = "Настройка Proton и DLL";
      comment = "Глобальные флаги Proton, DLSS 4 / FSR 4 / OptiScaler и подмена DLL в играх Steam";
      icon = "sports_esports";
      exec = "pixel-shell proton toggle";
      categories = ["Game" "Settings" "Utility"];
    };

    pixel-shell-notes = {
      name = "Заметки";
      genericName = "Заметки";
      comment = "Заметки в Markdown: папки, поиск, закреплённые";
      icon = "pixel-shell-notes";
      exec = "pixel-app notes open";
      categories = ["Office" "Utility"];
      settings.StartupWMClass = "pixel-notes";
    };

    pixel-shell-calendar = {
      name = "Календарь";
      genericName = "Календарь";
      comment = "События, повторы, напоминания, импорт и экспорт .ics";
      icon = "pixel-shell-calendar";
      exec = "pixel-calendar %f";
      categories = ["Office" "Calendar"];
      mimeType = ["text/calendar"];
      settings.StartupWMClass = "pixel-calendar";
    };

    pixel-shell-store = {
      name = "Магазин";
      genericName = "Установка приложений";
      comment = "Приложения из Nixpkgs, Chaotic-Nyx и Flatpak";
      icon = "pixel-shell-store";
      exec = "pixel-store-open %u";
      mimeType = ["x-scheme-handler/appstream"];
      categories = ["System" "PackageManager"];
      settings.StartupWMClass = "pixel-store";
    };

    # «Файлы» — свой проводник оболочки (отдельный процесс pixel-files);
    # он же открывает папки по умолчанию (inode/directory).
    pixel-shell-files = {
      name = "Файлы";
      genericName = "Файловый менеджер";
      comment = "Папки, загрузки, диски и корзина";
      icon = "pixel-shell-files";
      exec = "pixel-app files open %U";
      categories = ["System" "FileManager" "Utility"];
      mimeType = ["inode/directory"];
      settings.StartupWMClass = "pixel-files";
    };

    pixel-shell-quickshare = {
      name = "Quick Share";
      comment = "Отправить файлы на телефон";
      icon = "pixel-shell-quickshare";
      exec = "pixel-share %F";
      noDisplay = true;
    };

    pixel-shell-update = {
      name = "Обновление системы";
      icon = "pixel-shell-update";
      exec = "pixel-shell settings open system";
      noDisplay = true;
    };

    pixel-shell-archive = {
      name = "Архиватор";
      genericName = "Архивы";
      comment = "Открыть, распаковать и дополнить zip, 7z, rar, tar";
      icon = "pixel-shell-archive";
      exec = "pixel-app files archive %f";
      categories = ["Utility" "Archiving" "Compression"];
      mimeType = [
        "application/zip"
        "application/x-7z-compressed"
        "application/vnd.rar"
        "application/x-rar"
        "application/x-tar"
        "application/x-compressed-tar"
        "application/x-xz-compressed-tar"
        "application/x-zstd-compressed-tar"
        "application/x-bzip2-compressed-tar"
        "application/gzip"
      ];
      noDisplay = true;
      settings.StartupWMClass = "pixel-files";
    };
  };
}
