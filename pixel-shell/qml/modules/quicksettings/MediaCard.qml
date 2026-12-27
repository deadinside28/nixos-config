// Карточка плеера в стиле Android 16: обложка, название, волнистый
// интерактивный прогресс-бар (squiggly seekbar) и управление воспроизведением.
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.common
import qs.widgets
import qs.services
import Pixel.MD3E

ClippingRectangle {
    id: root
    readonly property var player: Media.active
    readonly property bool playing: player?.isPlaying ?? false
    readonly property bool canSeek: (player?.canSeek ?? false) && (player?.lengthSupported ?? false) && (player?.length ?? 0) > 0
    readonly property real progress: (player?.length ?? 0) > 0
        ? Math.max(0, Math.min(1, (player?.position ?? 0) / player.length))
        : 0

    Layout.fillWidth: true
    implicitHeight: cardCol.implicitHeight + 28
    radius: Theme.radius.xl * 0.85
    color: Theme.panelCard

    Image {
        id: art
        anchors.fill: parent
        source: root.player?.trackArtUrl ?? ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: art
        visible: art.status === Image.Ready
        blurEnabled: true
        blur: 0.65
        blurMax: 48
        saturation: 0.25
    }
    Rectangle {
        anchors.fill: parent
        color: Theme.surfaceContainerHigh
        opacity: art.status === Image.Ready ? 0.80 : 0
    }

    readonly property color fg: Theme.fgSurface

    // Позиция обновляется только пока карточка видна и трек играет
    Timer {
        running: root.visible && root.playing
        interval: 1000
        repeat: true
        onTriggered: root.player?.positionChanged()
    }

    ColumnLayout {
        id: cardCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        spacing: 10

        // Верхняя строка: обложка + название/исполнитель + переключение плеера
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ClippingRectangle {
                Layout.preferredWidth: 48
                Layout.preferredHeight: 48
                radius: Theme.radius.m
                color: Theme.primaryContainer
                Image {
                    anchors.fill: parent
                    source: root.player?.trackArtUrl ?? ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 96
                    asynchronous: true
                }
                MIcon {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    icon: "music_note"
                    size: 22
                    color: Theme.fgPrimaryContainer
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                MText {
                    Layout.fillWidth: true
                    text: root.player?.trackTitle || "Ничего не играет"
                    color: root.fg
                    size: Theme.type.titleS
                    weight: Theme.strongWeight
                    elide: Text.ElideRight
                }
                MText {
                    Layout.fillWidth: true
                    text: root.player?.trackArtist || root.player?.identity || ""
                    color: Theme.alpha(root.fg, 0.72)
                    size: Theme.type.bodyS
                    elide: Text.ElideRight
                }
            }

            IconButton {
                visible: Media.players.length > 1
                implicitWidth: 32
                implicitHeight: 32
                iconSize: 18
                icon: "swap_horiz"
                iconColor: Theme.alpha(root.fg, 0.78)
                onClicked: Media.next()
            }
        }

        // Волнистый прогресс-бар (squiggly seekbar)
        Item {
            id: seekBox
            Layout.fillWidth: true
            implicitHeight: 22
            visible: root.player?.lengthSupported ?? false

            property real phase: 0
            property real amplitude: root.playing ? 3.2 : 0
            property real dragRatio: -1
            readonly property real shownRatio: dragRatio >= 0 ? dragRatio : root.progress

            Behavior on amplitude {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutCubic
                }
            }

            NumberAnimation on phase {
                running: root.visible && seekBox.visible && root.playing
                from: 0
                to: Math.PI * 2
                duration: 1400
                loops: Animation.Infinite
            }

            onPhaseChanged: wave.requestPaint()
            onAmplitudeChanged: wave.requestPaint()
            onShownRatioChanged: wave.requestPaint()
            onWidthChanged: wave.requestPaint()

            Canvas {
                id: wave
                anchors.fill: parent
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    const pad = 6;
                    const usable = Math.max(1, width - pad * 2);
                    const midY = height / 2;
                    const splitX = pad + usable * seekBox.shownRatio;

                    // Неактивная часть (ровная линия)
                    if (splitX < width - pad) {
                        ctx.beginPath();
                        ctx.strokeStyle = Theme.alpha(Theme.fgSurface, 0.22).toString();
                        ctx.lineWidth = 2.6;
                        ctx.lineCap = "round";
                        ctx.moveTo(splitX + 6, midY);
                        ctx.lineTo(width - pad, midY);
                        ctx.stroke();
                    }

                    // Активная часть (синусоида при воспроизведении, прямая на паузе)
                    if (splitX > pad) {
                        ctx.beginPath();
                        ctx.strokeStyle = Theme.primary.toString();
                        ctx.lineWidth = 2.8;
                        ctx.lineCap = "round";
                        const freq = 0.26;
                        const amp = seekBox.amplitude;
                        const endX = Math.max(pad, splitX - 4);
                        for (let x = pad; x <= endX; x += 2) {
                            const fade = Math.min(1, (endX - x) / 10);
                            const y = midY + Math.sin((x - pad) * freq - seekBox.phase) * amp * fade;
                            if (x === pad)
                                ctx.moveTo(x, y);
                            else
                                ctx.lineTo(x, y);
                        }
                        ctx.stroke();
                    }

                    // Бегунок
                    ctx.beginPath();
                    ctx.fillStyle = Theme.primary.toString();
                    ctx.arc(splitX, midY, seekMouse.pressed ? 6.5 : 5, 0, Math.PI * 2);
                    ctx.fill();
                }
            }

            MouseArea {
                id: seekMouse
                anchors.fill: parent
                enabled: root.canSeek
                cursorShape: root.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
                preventStealing: true
                function ratioAt(x) {
                    const pad = 6;
                    return Math.max(0, Math.min(1, (x - pad) / Math.max(1, width - pad * 2)));
                }
                onPressed: event => seekBox.dragRatio = ratioAt(event.x)
                onPositionChanged: event => {
                    if (pressed)
                        seekBox.dragRatio = ratioAt(event.x);
                }
                onReleased: event => {
                    if (root.canSeek && root.player)
                        root.player.position = ratioAt(event.x) * root.player.length;
                    seekBox.dragRatio = -1;
                }
                onCanceled: seekBox.dragRatio = -1
            }
        }

        // Нижняя строка: управление воспроизведением
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            IconButton {
                visible: root.player?.shuffleSupported ?? false
                implicitWidth: 34
                implicitHeight: 34
                iconSize: 18
                icon: "shuffle"
                iconColor: (root.player?.shuffle ?? false) ? Theme.primary : Theme.alpha(root.fg, 0.65)
                onClicked: if (root.player)
                    root.player.shuffle = !root.player.shuffle
            }

            Item {
                Layout.fillWidth: true
            }

            IconButton {
                implicitWidth: 38
                implicitHeight: 38
                iconSize: 22
                icon: "skip_previous"
                iconColor: root.fg
                enabled: root.player?.canGoPrevious ?? false
                onClicked: root.player?.previous()
            }

            Rectangle {
                implicitWidth: 46
                implicitHeight: 38
                radius: root.playing ? 12 : 19
                color: Theme.primary
                Behavior on radius {
                    NumberAnimation {
                        duration: Theme.anim.normal
                        easing.type: Easing.OutBack
                    }
                }
                MIcon {
                    anchors.centerIn: parent
                    icon: root.playing ? "pause" : "play_arrow"
                    size: 22
                    fill: 1
                    color: Theme.fgPrimary
                }
                StateLayer {
                    color: Theme.fgPrimary
                    onClicked: root.player?.togglePlaying()
                }
            }

            IconButton {
                implicitWidth: 38
                implicitHeight: 38
                iconSize: 22
                icon: "skip_next"
                iconColor: root.fg
                enabled: root.player?.canGoNext ?? false
                onClicked: root.player?.next()
            }

            Item {
                Layout.fillWidth: true
            }

            IconButton {
                visible: root.player?.loopSupported ?? false
                implicitWidth: 34
                implicitHeight: 34
                iconSize: 18
                icon: (root.player?.loopState ?? MprisLoopState.None) === MprisLoopState.Track ? "repeat_one" : "repeat"
                iconColor: (root.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None ? Theme.primary : Theme.alpha(root.fg, 0.65)
                onClicked: {
                    if (!root.player)
                        return;
                    const s = root.player.loopState;
                    root.player.loopState = s === MprisLoopState.None
                        ? MprisLoopState.Playlist
                        : s === MprisLoopState.Playlist
                        ? MprisLoopState.Track
                        : MprisLoopState.None;
                }
            }
        }
    }
}
