pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.UPower

// Native battery (UPower). Health and power modes come from scripts/wabi-battery (only with the panel open).
Singleton {
    readonly property var device: UPower.displayDevice
    // does this computer have one? Without it (a desktop computer) the bar shows the performance in its place
    readonly property bool present: !System.noBattery && !!device && device.ready && device.isLaptopBattery && device.isPresent
    readonly property int percent: device ? Math.round(device.percentage > 1 ? device.percentage : device.percentage * 100) : 0
    readonly property bool plugged: device && (device.state === UPowerDeviceState.Charging
                                               || device.state === UPowerDeviceState.FullyCharged
                                               || device.state === UPowerDeviceState.PendingCharge)
    readonly property string icon: plugged ? "󰂄"
        : ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"][Math.max(0, Math.min(9, Math.round(percent / 10) - 1))]
}
