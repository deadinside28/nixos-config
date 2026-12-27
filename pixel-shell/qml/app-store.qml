//@ pragma UseQApplication
//@ pragma AppId pixel-store
//@ pragma Env QS_NO_RELOAD_POPUP=1

// «Магазин» — самостоятельный процесс Quickshell.
// Каталог Flathub/AppStream и индекс nixpkgs живут только пока открыто окно.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.services
import qs.modules.store

ShellRoot {
    id: root

    property bool ready: false

    function handle(action, arg) {
        if (action === "search" && arg)
            Store.showSearch(arg);
        else if (action === "app" && arg)
            Store.showApp(arg);
        else
            Ui.storeOpen = true;
    }

    Component.onCompleted: {
        handle(Quickshell.env("PIXEL_APP_ACTION") || "open", Quickshell.env("PIXEL_APP_ARG") || "");
        ready = true;
    }

    Connections {
        target: Ui
        function onStoreOpenChanged() {
            if (root.ready && !Ui.storeOpen && !Store.updating)
                quitTimer.restart();
            else
                quitTimer.stop();
        }
    }
    Connections {
        target: Store
        function onUpdatingChanged() {
            if (root.ready && !Ui.storeOpen && !Store.updating)
                quitTimer.restart();
        }
    }
    Timer {
        id: quitTimer
        interval: 400
        onTriggered: {
            if (!Ui.storeOpen && !Store.updating)
                Qt.quit();
        }
    }

    IpcHandler {
        target: "app"
        function open(): void {
            root.handle("open", "");
        }
        function search(query: string): void {
            root.handle("search", query);
        }
        function app(id: string): void {
            root.handle("app", id);
        }
    }

    StoreWindow {}
    ThemeBridge {}
}
