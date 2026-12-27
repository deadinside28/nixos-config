//@ pragma UseQApplication
//@ pragma AppId pixel-notes
//@ pragma Env QS_NO_RELOAD_POPUP=1

// «Заметки» — самостоятельный процесс Quickshell.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.modules.notes

ShellRoot {
    id: root

    property bool ready: false

    function handle(action, arg) {
        if (arg)
            Notes.requestOpen(String(arg).replace(/^file:\/\//, ""));
        Ui.notesOpen = true;
    }

    Component.onCompleted: {
        handle(Quickshell.env("PIXEL_APP_ACTION") || "open", Quickshell.env("PIXEL_APP_ARG") || "");
        ready = true;
    }

    Connections {
        target: Ui
        function onNotesOpenChanged() {
            if (root.ready && !Ui.notesOpen)
                quitTimer.restart();
            else
                quitTimer.stop();
        }
    }
    Timer {
        id: quitTimer
        interval: 500
        onTriggered: {
            if (!Ui.notesOpen)
                Qt.quit();
        }
    }

    IpcHandler {
        target: "app"
        function open(path: string): void {
            root.handle("open", path);
        }
    }

    NotesWindow {}
    ThemeBridge {}
}
