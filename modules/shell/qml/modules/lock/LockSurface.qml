// Сам экран блокировки: размытые обои, большие часы как на Pixel,
// поле пароля внизу.
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import qs.common
import qs.widgets
import qs.services
import Pixel.MD3E

Rectangle {
    id: root
    required property var lock
    property bool capsOn: Keyboard.capsLock
    color: Theme.surfaceDim
    Component.onCompleted: Keyboard.refresh()

    Image {
        id: wall
        anchors.fill: parent
        source: Wallpapers.image ? "file://" + Wallpapers.image : ""
        fillMode: Image.PreserveAspectCrop
        visible: false
        asynchronous: true
    }
    MultiEffect {
        anchors.fill: parent
        source: wall
        blurEnabled: true
        blur: 1
        blurMax: 64
        brightness: Theme.dark ? -0.25 : -0.1
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: parent.height * 0.14
        spacing: 0

        MText {
            Layout.alignment: Qt.AlignHCenter
            text: Qt.formatTime(Time.now, "HH")
            size: 168
            weight: Theme.strongWeight
            color: Theme.primaryFixedDim
        }
        MText {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: -60
            text: Qt.formatTime(Time.now, "mm")
            size: 168
            weight: Theme.strongWeight
            color: Theme.primaryFixed
        }
        MText {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 8
            text: Time.dateLong.charAt(0).toUpperCase() + Time.dateLong.slice(1)
            size: Theme.type.titleL
            color: "white"
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: parent.height * 0.12
        spacing: 12
        width: 360

        MIcon {
            Layout.alignment: Qt.AlignHCenter
            icon: "lock"
            fill: 1
            color: "white"
        }

        TextField {
            id: field
            Layout.fillWidth: true
            password: true
            icon: "key"
            placeholder: "Пароль"
            fieldColor: Theme.alpha(Theme.surfaceContainerHigh, 0.85)
            enabled: !root.lock.busy
            text: root.lock.password
            onTextChanged: root.lock.password = text
            onAccepted: root.lock.unlock()
            Component.onCompleted: forceFocus()

            // Тряска при ошибке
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
            text: root.lock.busy ? "Проверка…" : root.lock.error
            color: root.lock.error ? Theme.error : "white"
            visible: text !== ""
        }

        // Индикаторы раскладки (RU/EN) и Caps Lock
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8

            Rectangle {
                visible: Keyboard.code !== ""
                implicitHeight: 30
                implicitWidth: kbRow.implicitWidth + 20
                radius: height / 2
                color: Theme.alpha(Theme.surfaceContainerHigh, 0.8)
                RowLayout {
                    id: kbRow
                    anchors.centerIn: parent
                    spacing: 6
                    MIcon {
                        icon: "language"
                        size: 16
                        color: Theme.primary
                    }
                    MText {
                        text: Keyboard.code
                        size: Theme.type.labelM
                        weight: Theme.strongWeight
                        color: Theme.fgSurface
                    }
                }
                StateLayer {
                    onClicked: Keyboard.next()
                }
            }

            Rectangle {
                visible: root.capsOn
                implicitHeight: 30
                implicitWidth: capsRow.implicitWidth + 20
                radius: height / 2
                color: Theme.alpha(Theme.tertiaryContainer, 0.9)
                RowLayout {
                    id: capsRow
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

    Connections {
        target: root.lock
        function onErrorChanged() {
            if (root.lock.error !== "")
                shake.start();
        }
        function onPasswordChanged() {
            if (field.text !== root.lock.password)
                field.text = root.lock.password;
        }
    }

    // Клавиши громкости и т.п. сюда не доходят — и не надо.
    Keys.onEscapePressed: root.lock.password = ""
    Keys.onPressed: event => {
        if (event.key === Qt.Key_CapsLock)
            root.capsOn = !root.capsOn;
    }
}
