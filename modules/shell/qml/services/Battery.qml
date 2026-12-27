pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

Singleton {
    id: root

    // На десктопе без upower.service обращение к UPower.displayDevice на старте
    // тормозит запуск оболочки (~1 с на неудачную D-Bus активацию). Подключаем
    // UPower только если в /sys/class/power_supply реально есть батарея.
    property bool hasBatterySysfs: false
    Process {
        running: true
        command: ["sh", "-c", "ls -d /sys/class/power_supply/BAT* /sys/class/power_supply/CMB* >/dev/null 2>&1"]
        onExited: code => {
            if (code === 0)
                root.hasBatterySysfs = true;
        }
    }
    LazyLoader {
        id: upowerLoader
        active: root.hasBatterySysfs
        QtObject {
            readonly property var device: UPower.displayDevice
        }
    }

    readonly property var device: upowerLoader.item?.device ?? null
    readonly property bool present: device?.isLaptopBattery ?? false
    readonly property real percent: device?.percentage ?? 0
    readonly property bool charging: device?.state === UPowerDeviceState.Charging || device?.state === UPowerDeviceState.FullyCharged
    readonly property string icon: {
        if (charging)
            return "battery_charging_full";
        const steps = ["battery_0_bar", "battery_1_bar", "battery_2_bar", "battery_3_bar", "battery_4_bar", "battery_5_bar", "battery_6_bar", "battery_full"];
        return steps[Math.min(7, Math.floor(percent * 8))];
    }
}
