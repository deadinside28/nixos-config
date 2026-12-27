// Обои на фоновом слое каждого экрана, со сменой через плавный переход.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services
import Pixel.MD3E

PanelWindow {
    id: root
    required property ShellScreen modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "pixel-shell:wallpaper"
    color: Theme.surfaceDim

    // Если на этом экране крутятся живые обои (mpvpaper / linux-wallpaperengine
    // в слое bottom выше нас), после их старта прячем фоновое окно и выгружаем
    // текстуры, чтобы не держать два лишних полноэкранных Vulkan swapchain в VRAM.
    readonly property bool hasLiveWallpaper: WallpaperEngine.scanned && WallpaperEngine.targets.some(t => t.screen === modelData.name)
    property bool liveSettled: false
    onHasLiveWallpaperChanged: {
        if (hasLiveWallpaper) {
            settleTimer.restart();
        } else {
            settleTimer.stop();
            liveSettled = false;
            a.source = source ? "file://" + source : "";
        }
    }
    Timer {
        id: settleTimer
        interval: 3000
        onTriggered: {
            if (root.hasLiveWallpaper) {
                root.liveSettled = true;
                a.source = "";
                b.source = "";
            }
        }
    }
    visible: !liveSettled

    // Под живыми обоями Wallpaper Engine (они на слое bottom, выше) лежит
    // их превью — его видно, пока linux-wallpaperengine запускается.
    readonly property string source: {
        const _ = Settings.data.screenWallpapers;
        const __ = Settings.data.wallpaper + Settings.data.wallpaperType + Settings.data.enginePreview;
        const ___ = WallpaperEngine.frames;
        return Wallpapers.imageFor(modelData.name);
    }

    property Image current: a
    property bool firstShown: false
    onSourceChanged: {
        if (root.liveSettled)
            return;
        if (!firstShown && source !== "") {
            a.source = "file://" + source;
            root.current = a;
            root.firstShown = true;
            return;
        }
        const next = current === a ? b : a;
        next.source = source ? "file://" + source : "";
    }

    Image {
        id: a
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize: Qt.size(root.width, root.height)
        opacity: root.current === a ? 1 : 0
        onStatusChanged: if (status === Image.Ready && root.current !== a) {
            root.current = a;
            b.source = "";
        }
        Behavior on opacity {
            enabled: root.firstShown
            NumberAnimation {
                duration: Theme.anim.extraSlow
                easing.type: Easing.InOutQuad
            }
        }
    }
    Image {
        id: b
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize: Qt.size(root.width, root.height)
        opacity: root.current === b ? 1 : 0
        onStatusChanged: if (status === Image.Ready && root.current !== b) {
            root.current = b;
            a.source = "";
        }
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.anim.extraSlow
                easing.type: Easing.InOutQuad
            }
        }
    }

    Component.onCompleted: {
        if (source) {
            a.source = "file://" + source;
            firstShown = true;
        }
    }
}
