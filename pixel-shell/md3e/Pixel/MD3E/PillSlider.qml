// Слайдер из быстрых настроек Pixel: широкая скруглённая «таблетка»,
// заполненная часть — основной цвет, значок внутри слева.
import QtQuick
import QtQuick.Effects

Rectangle {
    id: root

    property real value: 0 // 0…1
    property string icon: "volume_up"
    property bool muted: false
    signal moved(real value)
    signal iconClicked

    implicitHeight: 52
    radius: height / 2
    color: Theme.panelTile

    Rectangle {
        id: pillMask
        anchors.fill: parent
        radius: root.radius
        visible: false
        layer.enabled: true
    }

    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: pillMask
        }

        Rectangle {
            id: fill
            height: parent.height
            // Диапазон заполнения строго [height, width], чтобы 0…100%
            // линейно совпадали с положением курсора правее значка
            width: parent.height + (parent.width - parent.height) * Math.max(0, Math.min(1, root.value))
            radius: height / 2
            color: root.muted ? Theme.outline : Theme.primary
            Behavior on width {
                enabled: !mouse.pressed
                NumberAnimation {
                    duration: Theme.anim.fast
                }
            }
            Behavior on color {
                ColorAnimation {
                    duration: Theme.anim.fast
                }
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        function update(x) {
            const span = Math.max(1, width - root.height);
            root.moved(Math.max(0, Math.min(1, (x - root.height) / span)));
        }
        onPressed: event => {
            if (event.x < root.height)
                return;
            update(event.x);
        }
        onPositionChanged: event => {
            if (pressed && event.x >= 0)
                update(event.x);
        }
        onClicked: event => {
            if (event.x < root.height)
                root.iconClicked();
        }
        onWheel: event => {
            const steps = event.angleDelta.y !== 0 ? event.angleDelta.y / 120 : 0;
            if (steps !== 0)
                root.moved(Math.max(0, Math.min(1, root.value + steps * 0.03)));
        }
    }

    MIcon {
        x: (root.height - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        icon: root.icon
        size: 24
        fill: 1
        color: root.muted ? Theme.surface : Theme.fgPrimary
    }
}
