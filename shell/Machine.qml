pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

Singleton {
  id: root

  property var stats: ({})

  readonly property var padBattery: UPower.devices.values.find(function(device) {
    return device.type === UPowerDeviceType.GamingInput && device.ready && device.percentage > 0
  }) || null
  readonly property var laptop: UPower.displayDevice && UPower.displayDevice.isLaptopBattery ? UPower.displayDevice : null

  readonly property var readings: {
    var list = []
    if (stats.cpu !== undefined) list.push({ name: "CPU", value: stats.cpu + "°C", alert: stats.cpu >= 90 })
    if (stats.gpu !== undefined) list.push({ name: "GPU", value: stats.gpu + "°C", alert: stats.gpu >= 85 })
    if (stats.ram !== undefined) list.push({ name: "RAM", value: stats.ram + "%", alert: stats.ram >= 90 })
    if (laptop) list.push(battery(I18n.t("machine.battery"), laptop))
    if (Gamepad.connected) list.push(padBattery ? battery(I18n.t("machine.pad"), padBattery) : { name: I18n.t("machine.pad"), value: I18n.t("machine.padReady"), alert: false })
    return list
  }

  readonly property var disks: Store.disks.map(function(disk) {
    return { name: (disk.disk || I18n.t("machine.disk")).toUpperCase(), used: Store.usedShare(disk), alert: disk.freeGb < 10 }
  })

  function battery(name, device) {
    var percent = Math.round(device.percentage * 100)
    return { name: name, value: percent + "%", alert: percent <= 15 && device.state !== UPowerDeviceState.Charging }
  }

  Process {
    running: true
    command: [Quickshell.shellPath("bin/omachine-stats")]
    stdout: SplitParser {
      onRead: function(line) {
        try { root.stats = JSON.parse(line) } catch (error) { console.warn("omachine: sensors: " + line) }
      }
    }
  }
}
