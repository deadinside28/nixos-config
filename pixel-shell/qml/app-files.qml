//@ pragma UseQApplication
//@ pragma AppId pixel-files
//@ pragma Env QS_NO_RELOAD_POPUP=1

// «Файлы» (+ «Архиватор» и «Свойства») — самостоятельный процесс Quickshell.
// Запускается по требованию через pixel-app files … и завершается после
// закрытия последнего окна, освобождая всю память и превью.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.modules.files

ShellRoot {
    id: root

    property bool ready: false
    readonly property int openCount: Files.windows.length + Files.archiveWindows.length + Files.propsWindows.length

    function handle(action, arg) {
        if (action === "archive" && arg)
            Files.openArchiveWindow(arg);
        else if (action === "properties" && arg)
            Files.properties(String(arg).split("\n").filter(p => p));
        else
            Files.open(arg || Files.home);
    }

    Component.onCompleted: {
        Files.hostWindows = true;
        handle(Quickshell.env("PIXEL_APP_ACTION") || "open", Quickshell.env("PIXEL_APP_ARG") || "");
        ready = true;
    }

    onOpenCountChanged: {
        if (ready && openCount === 0)
            quitTimer.restart();
        else
            quitTimer.stop();
    }
    Connections {
        target: Files
        function onBusyChanged() {
            if (root.ready && root.openCount === 0 && Files.busy === 0)
                quitTimer.restart();
        }
    }
    Timer {
        id: quitTimer
        interval: 400
        onTriggered: {
            if (root.openCount === 0 && Files.busy === 0)
                Qt.quit();
        }
    }

    IpcHandler {
        target: "app"
        function open(path: string): void {
            root.handle("open", path);
        }
        function archive(path: string): void {
            root.handle("archive", path);
        }
        function properties(paths: string): void {
            root.handle("properties", paths);
        }
    }

    FilesWindows {}
    ThemeBridge {}
}
