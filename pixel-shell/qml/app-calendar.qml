//@ pragma UseQApplication
//@ pragma AppId pixel-calendar
//@ pragma Env QS_NO_RELOAD_POPUP=1

// «Календарь» — самостоятельный процесс Quickshell (напоминания живут в
// отдельной службе pixel-reminders и работают при закрытом окне).
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.modules.calendar

ShellRoot {
    id: root

    property bool ready: false

    function handle(action, arg) {
        Ui.calendarOpen = true;
        if (action === "importFile" && arg)
            Calendar.importIcs(String(arg).replace(/^file:\/\//, ""));
    }

    Component.onCompleted: {
        handle(Quickshell.env("PIXEL_APP_ACTION") || "open", Quickshell.env("PIXEL_APP_ARG") || "");
        ready = true;
    }

    Connections {
        target: Ui
        function onCalendarOpenChanged() {
            if (root.ready && !Ui.calendarOpen)
                quitTimer.restart();
            else
                quitTimer.stop();
        }
    }
    Timer {
        id: quitTimer
        interval: 500
        onTriggered: {
            if (!Ui.calendarOpen)
                Qt.quit();
        }
    }

    IpcHandler {
        target: "app"
        function open(): void {
            root.handle("open", "");
        }
        function importFile(path: string): void {
            root.handle("importFile", path);
        }
    }

    CalendarWindows {}
    ThemeBridge {}
}
