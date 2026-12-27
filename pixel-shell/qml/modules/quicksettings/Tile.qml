// Плитка быстрых настроек в стиле Android 16 / Pixel Desktop:
// при наличии раздела настроек (hasDetails) разделена тонкой линией на
// основную зону переключения (вкл/выкл) и правую кнопку «>» (подробности).
import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets
import Pixel.MD3E

Rectangle {
    id: root

    property string icon
    property string label
    property string sublabel: ""
    property bool active: false
    property bool hasDetails: false
    signal toggled
    signal details

    readonly property color fg: active ? Theme.fgPrimary : Theme.fgSurface
    readonly property color fgVariant: active ? Theme.alpha(Theme.fgPrimary, 0.78) : Theme.fgSurfaceVariant

    Layout.fillWidth: true
    implicitHeight: 62
    radius: active ? 22 : 16
    color: active ? Theme.primary : Theme.panelTile
    clip: true

    Behavior on radius {
        NumberAnimation {
            duration: Theme.anim.normal
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.anim.expressiveSpatial
        }
    }
    Behavior on color {
        ColorAnimation {
            duration: Theme.anim.fast
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // Основная область плитки — переключение состояния
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            StateLayer {
                color: root.fg
                radius: 0
                onClicked: root.toggled()
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: root.hasDetails ? 8 : 12
                spacing: 10

                MIcon {
                    icon: root.icon
                    size: 20
                    fill: root.active ? 1 : 0
                    color: root.fg
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    MText {
                        Layout.fillWidth: true
                        text: root.label
                        color: root.fg
                        size: Theme.type.titleS
                        weight: Theme.strongWeight
                        elide: Text.ElideRight
                    }
                    MText {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: root.sublabel
                        color: root.fgVariant
                        size: Theme.type.bodyS
                        elide: Text.ElideRight
                    }
                }
            }
        }

        // Разделитель и кнопка подробностей («>»)
        Rectangle {
            visible: root.hasDetails
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            Layout.topMargin: 12
            Layout.bottomMargin: 12
            color: Theme.alpha(root.fg, 0.2)
        }

        Item {
            visible: root.hasDetails
            Layout.preferredWidth: 34
            Layout.fillHeight: true

            StateLayer {
                color: root.fg
                radius: 0
                onClicked: root.details()
            }

            MIcon {
                anchors.centerIn: parent
                icon: "chevron_right"
                size: 18
                color: root.fgVariant
            }
        }
    }
}
