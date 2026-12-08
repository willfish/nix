import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "notifications" as Notifications
import "center" as NotificationCenter

// Host adapter for first-party Omarchy notifications v2 + Notification Center archive.
// Waybar remains the bar; this process owns org.freedesktop.Notifications, the toast
// decks, and the frosted-glass notification history panel.
ShellRoot {
  id: host

  property var options: JSON.parse(Quickshell.env("HYPR_NOTIFICATIONS_BAR") || "{}")
  property string configPath: Quickshell.env("HYPR_NOTIFICATIONS_SETTINGS")
  property var widgetSettings: ({})
  property var bar: barApi

  function applyConfig(raw) {
    var text = String(raw || "").trim()
    if (!text) return
    try {
      var parsed = JSON.parse(text)
      if (parsed && typeof parsed === "object") {
        widgetSettings = parsed
        centerPanel.settings = parsed
      }
    } catch (e) {
      console.warn("notification-center settings parse failed", e)
    }
  }

  function serviceFor(id) {
    var key = String(id || "")
    if (key === "omarchy.notifications") return daemon
    if (key === "jankeesvw.notification-center") return archive
    return null
  }

  function firstPartyServiceFor(id) {
    return String(id || "") === "omarchy.notifications" ? daemon : null
  }

  function updateEntryInline(moduleName, settings) {
    if (String(moduleName || "") !== "jankeesvw.notification-center") return false
    var next = JSON.parse(JSON.stringify(settings || {}))
    delete next.id
    widgetSettings = next
    centerPanel.settings = next
    configFile.setText(JSON.stringify(next, null, 2) + "\n")
    return true
  }

  PluginBarApi {
    id: barApi
    pluginId: "hypr-notifications"
    moduleName: "jankeesvw.notification-center"
    shell: host
    position: host.options.position || "left"
    barSize: Number(host.options.width) > 0 ? Number(host.options.width) : 48
    vertical: position === "left" || position === "right"
    foreground: Color.popups.text
    barForeground: Color.bar.text
    background: Color.popups.background
    urgent: Color.urgent
    fontFamily: host.options.font || Style.font.family
    property var externalScreen: Quickshell.screens[0] ?? null
    property point externalAnchor: Qt.point(0, 0)
    _requestPopout: function(owner) {
      var previous = barApi.activePopout
      barApi.activePopout = owner
      if (previous && previous !== owner) previous.closeForPopoutSwitch()
    }
    _releasePopout: function(owner) {
      if (barApi.activePopout === owner) barApi.activePopout = null
    }
    _moduleWidgets: function(id) {
      return String(id || "") === "jankeesvw.notification-center" ? [centerPanel] : []
    }
    _run: function(command) { Quickshell.execDetached(["bash", "-c", command]) }
  }

  FileView {
    id: configFile
    path: host.configPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: host.applyConfig(text())
    onLoadFailed: host.applyConfig("")
    onFileChanged: reload()
  }

  Notifications.Service {
    id: daemon
    shell: host
  }

  NotificationCenter.Service {
    id: archive
    shell: host
  }

  Item {
    NotificationCenter.Panel {
      id: centerPanel
      bar: barApi
    }
  }

  IpcHandler {
    target: "notifications-host"

    function toggle(output: string, x: real, y: real): string {
      var screens = Quickshell.screens || []
      var screen = null
      for (var i = 0; i < screens.length; i++) {
        if (screens[i] && screens[i].name === output) screen = screens[i]
      }
      barApi.externalScreen = screen || screens[0] || null
      barApi.externalAnchor = Qt.point(x, y)
      if (centerPanel.opened) centerPanel.close()
      else centerPanel.open()
      return centerPanel.opened ? "open" : "closed"
    }

    function status(): string {
      return JSON.stringify({
        dnd: !!daemon.doNotDisturb,
        unread: Number(archive.unread || 0),
        total: Array.isArray(archive.entries) ? archive.entries.length : 0
      })
    }
  }
}
