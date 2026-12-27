// Кнопка-значок M3. Варианты: standard | filled | tonal | outlined.
import QtQuick

Rectangle {
    id: root

    property string icon
    property string variant: "standard"
    property bool toggled: false
    property real iconSize: 24
    property color iconColor: {
        switch (variant) {
        case "filled":
            return toggled || !checkable ? Theme.fgPrimary : Theme.primary;
        case "tonal":
            return toggled || !checkable ? Theme.fgSecondaryContainer : Theme.fgSurfaceVariant;
        default:
            return toggled ? Theme.primary : Theme.fgSurfaceVariant;
        }
    }
    property bool checkable: false
    property string tooltip: ""
    signal clicked
    signal rightClicked

    implicitWidth: 40
    implicitHeight: 40
    // MD3 Expressive: морфинг формы при нажатии и переключении
    radius: stateLayer.pressed ? Theme.radius.s : (toggled && checkable ? Theme.radius.m : height / 2)
    color: {
        switch (variant) {
        case "filled":
            return toggled || !checkable ? Theme.primary : Theme.surfaceContainerHighest;
        case "tonal":
            return toggled || !checkable ? Theme.secondaryContainer : Theme.surfaceContainerHighest;
        default:
            return "transparent";
        }
    }
    border.width: variant === "outlined" ? 1 : 0
    border.color: Theme.outlineVariant

    Behavior on radius {
        NumberAnimation {
            duration: Theme.anim.expressiveFastSpatialDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.anim.expressiveFastSpatial
        }
    }
    Behavior on color {
        ColorAnimation {
            duration: Theme.anim.fast
        }
    }

    MIcon {
        anchors.centerIn: parent
        icon: root.icon
        size: root.iconSize
        color: root.iconColor
        fill: root.toggled ? 1 : 0
    }

    StateLayer {
        id: stateLayer
        color: root.iconColor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: event => event.button === Qt.RightButton ? root.rightClicked() : root.clicked()
    }
}
