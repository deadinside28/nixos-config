// Слой состояния M3: подсветка при наведении/нажатии и рябь от точки клика.
// Кладётся внутрь любого прямоугольника; радиус берётся у родителя.
import QtQuick
import QtQuick.Effects

MouseArea {
    id: root

    property color color: Theme.fgSurface
    property real radius: parent?.radius ?? 0
    property bool disabled: false
    property real topLeftRadius: parent?.topLeftRadius ?? radius
    property real topRightRadius: parent?.topRightRadius ?? radius
    property real bottomLeftRadius: parent?.bottomLeftRadius ?? radius
    property real bottomRightRadius: parent?.bottomRightRadius ?? radius

    anchors.fill: parent
    hoverEnabled: true
    enabled: !disabled
    cursorShape: disabled ? Qt.ArrowCursor : Qt.PointingHandCursor

    onPressed: event => {
        ripple.px = event.x;
        ripple.py = event.y;
        ripple.active = false;
        ripple.active = true;
    }

    // Невидимая маска для точной обрезки круга ряби по скруглённым углам
    // («таблетке»). Обычный clip: true в Qt Quick режет только по прямоугольному
    // bounding box без учёта radius, из-за чего анимация ряби на таблетках
    // выглядела прямоугольной. Маска включается только на время нажатия.
    Rectangle {
        id: maskShape
        anchors.fill: parent
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        visible: false
        layer.enabled: ripple.active
    }

    Rectangle {
        id: clip
        anchors.fill: parent
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        color: Theme.alpha(root.color, root.pressed ? Theme.pressOpacity : root.containsMouse ? Theme.hoverOpacity : 0)
        layer.enabled: ripple.active && (root.topLeftRadius > 0 || root.topRightRadius > 0 || root.bottomLeftRadius > 0 || root.bottomRightRadius > 0)
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: maskShape
        }

        Behavior on color {
            ColorAnimation {
                duration: Theme.anim.fast
            }
        }

        // Круг ряби создаётся только на время анимации.
        Loader {
            id: ripple
            property real px
            property real py
            active: false
            sourceComponent: Rectangle {
                id: circle
                readonly property real d: Math.max(root.width, root.height) * 2.2
                x: ripple.px - d / 2
                y: ripple.py - d / 2
                width: d
                height: d
                radius: d / 2
                color: root.color
                opacity: 0
                scale: 0
                ParallelAnimation {
                    running: true
                    onFinished: ripple.active = false
                    NumberAnimation {
                        target: circle
                        property: "scale"
                        from: 0
                        to: 1
                        duration: Theme.anim.slow
                        easing.type: Easing.OutCubic
                    }
                    SequentialAnimation {
                        NumberAnimation {
                            target: circle
                            property: "opacity"
                            to: 0.10
                            duration: 60
                        }
                        NumberAnimation {
                            target: circle
                            property: "opacity"
                            to: 0
                            duration: Theme.anim.slow
                        }
                    }
                }
            }
        }
    }
}
