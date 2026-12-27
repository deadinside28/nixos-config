//@ pragma UseQApplication
//@ pragma AppId pixel-greeter
//@ pragma Env QS_NO_RELOAD_POPUP=1

// Экран входа и выхода из сессии в стиле Material 3 Expressive (Pixel / Caelestia).
// Работает поверх greetd через Quickshell.Services.Greetd и использует
// ту же библиотеку Pixel.MD3E, палитру matugen и обои из /var/cache/pixel-greeter.
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Greetd
import Pixel.MD3E

ShellRoot {
    id: root

    readonly property string targetUser: Quickshell.env("PIXEL_GREETER_USER") || ""
    readonly property string primaryScreen: Quickshell.env("PIXEL_GREETER_PRIMARY") || ""
    readonly property string sessionCmd: Quickshell.env("PIXEL_GREETER_CMD") || "Hyprland"
    readonly property string cacheDir: "/var/cache/pixel-greeter"

    property string password: ""
    property string pendingPassword: ""
    property string errorText: ""
    property bool busy: false
    property bool launching: false
    property string wallpaperPath: ""
    property var screenWallpapers: ({})
    property var liveWallpapers: ({})
    property string layoutCode: "EN"
    property bool capsLock: false
    property date now: new Date()

    function shortLayout(name) {
        if (!name)
            return "EN";
        const n = name.toLowerCase();
        if (n.startsWith("russian"))
            return "RU";
        if (n.startsWith("english"))
            return "EN";
        return name.slice(0, 2).toUpperCase();
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "activelayout")
                return;
            const i = event.data.lastIndexOf(",");
            if (event.data.slice(0, i).includes("virtual"))
                return;
            root.layoutCode = root.shortLayout(event.data.slice(i + 1));
        }
    }

    Process {
        id: kbCheck
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(text).keyboards ?? [];
                    const kb = kbs.find(k => k.main) ?? kbs[0];
                    if (kb) {
                        root.layoutCode = root.shortLayout(kb.active_keymap);
                        root.capsLock = !!kb.capsLock;
                    }
                } catch (e) {}
            }
        }
    }

    // Обновление часов каждую секунду
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    // Подхватываем цвета matugen и настройки шрифта/темы из общего кеша
    FileView {
        id: colorsFile
        path: root.cacheDir + "/colors.json"
        printErrors: false
        onLoaded: {
            try {
                Theme.scheme = JSON.parse(text());
            } catch (e) {}
        }
    }
    FileView {
        id: metaFile
        path: root.cacheDir + "/meta.json"
        printErrors: false
        onLoaded: {
            try {
                const m = JSON.parse(text());
                if (m.dark !== undefined)
                    Theme.dark = !!m.dark;
                if (m.font)
                    Theme.font = m.font;
                if (m.fontWeightName)
                    Theme.fontWeightName = m.fontWeightName;
                if (m.fontSize)
                    Theme.fontSize = m.fontSize;
                if (m.wallpaper)
                    root.wallpaperPath = m.wallpaper;
                if (m.screenWallpapers && typeof m.screenWallpapers === "object")
                    root.screenWallpapers = m.screenWallpapers;
                if (m.live && typeof m.live === "object")
                    root.liveWallpapers = m.live;
            } catch (e) {}
        }
    }

    function buildLiveCmd(screenName, spec) {
        if (!spec || typeof spec !== "object" || Array.isArray(spec))
            return null;
        const safePath = p => typeof p === "string" && p.startsWith("/") && !p.includes("\n");
        const allowedScaling = ["fill", "fit", "stretch", "default"];
        const scaling = allowedScaling.includes(spec.scaling) ? spec.scaling : "fill";
        if (spec.kind === "video" && safePath(spec.file)) {
            const opts = [
                "loop",
                "no-audio",
                "hwdec=no",
                "vd-lavc-threads=2",
                "vo=gpu",
                "gpu-dumb-mode=yes",
                "scale=bilinear",
                "cscale=bilinear",
                "dscale=bilinear",
                "dither=no",
                "deband=no",
                "swapchain-depth=2",
                "cache=no",
                "keep-open=yes",
                "demuxer-max-bytes=8MiB",
                "demuxer-max-back-bytes=2MiB",
                "video-sync=display-desync"
            ];
            if (scaling === "fill")
                opts.push("panscan=1.0");
            else if (scaling === "stretch")
                opts.push("keepaspect=no");
            return ["mpvpaper", "-l", "bottom", "-o", opts.join(" "), screenName, spec.file];
        }
        if (spec.kind === "scene" && safePath(spec.dir)) {
            const cmd = ["linux-wallpaperengine", "--fps", "30", "--silent", "--scaling", scaling, "--screen-root", screenName, "--bg", spec.dir];
            if (safePath(spec.assetsDir))
                cmd.splice(4, 0, "--assets-dir", spec.assetsDir);
            return cmd;
        }
        return null;
    }

    function submit() {
        if (busy || password === "" || targetUser === "")
            return;
        busy = true;
        errorText = "";
        pendingPassword = password;
        password = "";
        if (Greetd.state === GreetdState.Inactive)
            Greetd.createSession(targetUser);
        else if (Greetd.state === GreetdState.ReadyToLaunch)
            Greetd.launch([sessionCmd]);
        else
            Greetd.respond(pendingPassword);
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (responseRequired) {
                const pwd = root.pendingPassword;
                root.pendingPassword = "";
                Greetd.respond(pwd);
            } else if (error && message) {
                root.errorText = message;
            }
        }
        function onReadyToLaunch() {
            root.busy = false;
            root.launching = true;
            root.errorText = "";
            Greetd.launch([root.sessionCmd]);
        }
        function onAuthFailure(message) {
            root.busy = false;
            root.pendingPassword = "";
            root.password = "";
            root.errorText = "Неверный пароль";
            Greetd.cancelSession();
        }
        function onError(err) {
            root.busy = false;
            root.pendingPassword = "";
            root.errorText = String(err || "Ошибка входа");
            Greetd.cancelSession();
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property ShellScreen modelData
            screen: modelData

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusiveZone: -1
            WlrLayershell.namespace: "pixel-greeter"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: isPrimary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            readonly property bool isPrimary: {
                if (root.primaryScreen && Quickshell.screens.some(s => s.name === root.primaryScreen))
                    return modelData.name === root.primaryScreen;
                return modelData === Quickshell.screens[0];
            }
            readonly property string screenWall: root.screenWallpapers[modelData.name] || root.wallpaperPath
            readonly property var liveCmd: root.buildLiveCmd(modelData.name, root.liveWallpapers[modelData.name])
            property bool liveRunning: false

            // Когда живые обои запущены на слое bottom, окно гритера становится
            // полупрозрачным стеклом — Hyprland размывает живые обои на GPU.
            color: liveRunning ? Theme.alpha(Theme.surfaceDim, Theme.dark ? 0.35 : 0.22) : Theme.surfaceDim

            Process {
                id: liveProc
                running: !root.launching && Array.isArray(win.liveCmd) && win.liveCmd.length > 0
                command: Array.isArray(win.liveCmd) ? win.liveCmd : ["true"]
                onRunningChanged: {
                    if (running)
                        liveShowTimer.restart();
                    else
                        win.liveRunning = false;
                }
            }
            Timer {
                id: liveShowTimer
                interval: 400
                onTriggered: if (liveProc.running)
                    win.liveRunning = true
            }

            // Размытые обои конкретного монитора (видны сразу и если живых обоев нет)
            Image {
                id: wall
                anchors.fill: parent
                source: win.screenWall !== "" ? "file://" + win.screenWall : ""
                fillMode: Image.PreserveAspectCrop
                visible: false
                asynchronous: true
            }
            MultiEffect {
                anchors.fill: parent
                visible: !win.liveRunning && wall.status === Image.Ready
                source: wall
                blurEnabled: true
                blur: 1
                blurMax: 64
                brightness: Theme.dark ? -0.25 : -0.1
            }

            // Мягкий градиентный фон, если обои ещё не синхронизированы
            Rectangle {
                anchors.fill: parent
                visible: !win.liveRunning && wall.status !== Image.Ready
                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: Theme.surfaceContainerLowest
                    }
                    GradientStop {
                        position: 1.0
                        color: Theme.surfaceContainerHigh
                    }
                }
            }

            // Часы в стиле Pixel / Android 16 (на всех мониторах)
            ColumnLayout {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: parent.height * 0.14
                spacing: 0

                MText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatTime(root.now, "HH")
                    size: 168
                    weight: Theme.strongWeight
                    color: Theme.primaryFixedDim
                }
                MText {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: -60
                    text: Qt.formatTime(root.now, "mm")
                    size: 168
                    weight: Theme.strongWeight
                    color: Theme.primaryFixed
                }
                MText {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 8
                    text: {
                        const s = Qt.formatDate(root.now, "dddd, d MMMM");
                        return s.charAt(0).toUpperCase() + s.slice(1);
                    }
                    size: Theme.type.titleL
                    color: "white"
                }
            }

            // Блок входа (на основном мониторе)
            ColumnLayout {
                visible: win.isPrimary
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: parent.height * 0.12
                spacing: 14
                width: 360

                // Таблетка пользователя в стиле MD3E
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitHeight: 40
                    implicitWidth: userRow.implicitWidth + 28
                    radius: height / 2
                    color: Theme.alpha(Theme.surfaceContainerHigh, 0.8)

                    RowLayout {
                        id: userRow
                        anchors.centerIn: parent
                        spacing: 10
                        MIcon {
                            icon: "person"
                            size: 20
                            fill: 1
                            color: Theme.primary
                        }
                        MText {
                            text: root.targetUser
                            size: Theme.type.titleS
                            weight: Theme.strongWeight
                            color: Theme.fgSurface
                        }
                    }
                }

                TextField {
                    id: field
                    Layout.fillWidth: true
                    password: true
                    icon: "key"
                    placeholder: "Пароль"
                    fieldColor: Theme.alpha(Theme.surfaceContainerHigh, 0.85)
                    enabled: !root.busy
                    text: root.password
                    onTextChanged: root.password = text
                    onAccepted: root.submit()
                    Component.onCompleted: if (win.isPrimary)
                        forceFocus()

                    transform: Translate {
                        id: shakeTx
                        x: 0
                    }

                    SequentialAnimation {
                        id: shake
                        loops: 2
                        NumberAnimation {
                            target: shakeTx
                            property: "x"
                            to: -12
                            duration: 50
                        }
                        NumberAnimation {
                            target: shakeTx
                            property: "x"
                            to: 12
                            duration: 50
                        }
                        NumberAnimation {
                            target: shakeTx
                            property: "x"
                            to: 0
                            duration: 50
                        }
                    }
                }

                MText {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.busy ? "Вход…" : root.errorText
                    color: root.errorText !== "" ? Theme.error : "white"
                    visible: text !== ""
                }

                // Индикаторы раскладки (EN/RU) и Caps Lock
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8

                    Rectangle {
                        implicitHeight: 30
                        implicitWidth: gKbRow.implicitWidth + 20
                        radius: height / 2
                        color: Theme.alpha(Theme.surfaceContainerHigh, 0.8)
                        RowLayout {
                            id: gKbRow
                            anchors.centerIn: parent
                            spacing: 6
                            MIcon {
                                icon: "language"
                                size: 16
                                color: Theme.primary
                            }
                            MText {
                                text: root.layoutCode
                                size: Theme.type.labelM
                                weight: Theme.strongWeight
                                color: Theme.fgSurface
                            }
                        }
                        StateLayer {
                            onClicked: Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"])
                        }
                    }

                    Rectangle {
                        visible: root.capsLock
                        implicitHeight: 30
                        implicitWidth: gCapsRow.implicitWidth + 20
                        radius: height / 2
                        color: Theme.alpha(Theme.tertiaryContainer, 0.9)
                        RowLayout {
                            id: gCapsRow
                            anchors.centerIn: parent
                            spacing: 6
                            MIcon {
                                icon: "keyboard_capslock"
                                size: 16
                                color: Theme.fgTertiaryContainer
                            }
                            MText {
                                text: "Caps Lock"
                                size: Theme.type.labelM
                                weight: Theme.strongWeight
                                color: Theme.fgTertiaryContainer
                            }
                        }
                    }
                }
            }

            // Кнопки питания в правом нижнем углу (MD3E таблетка)
            Rectangle {
                visible: win.isPrimary
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 28
                implicitHeight: 52
                implicitWidth: powerRow.implicitWidth + 16
                radius: height / 2
                color: Theme.alpha(Theme.surfaceContainerHigh, 0.8)

                RowLayout {
                    id: powerRow
                    anchors.centerIn: parent
                    spacing: 6
                    IconButton {
                        icon: "bedtime"
                        variant: "standard"
                        tooltip: "Сон"
                        onClicked: Quickshell.execDetached(["systemctl", "suspend"])
                    }
                    IconButton {
                        icon: "restart_alt"
                        variant: "standard"
                        tooltip: "Перезагрузка"
                        onClicked: Quickshell.execDetached(["systemctl", "reboot"])
                    }
                    IconButton {
                        icon: "power_settings_new"
                        variant: "filled"
                        tooltip: "Выключение"
                        onClicked: Quickshell.execDetached(["systemctl", "poweroff"])
                    }
                }
            }

            Connections {
                target: root
                function onErrorTextChanged() {
                    if (root.errorText !== "") {
                        shake.start();
                        if (win.isPrimary)
                            field.forceFocus();
                    }
                }
                function onPasswordChanged() {
                    if (field.text !== root.password)
                        field.text = root.password;
                }
            }

            Keys.onEscapePressed: root.password = ""
            Keys.onPressed: event => {
                if (event.key === Qt.Key_CapsLock)
                    root.capsLock = !root.capsLock;
            }
        }
    }
}
