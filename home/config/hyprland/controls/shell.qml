import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "plugins/panels/audio" as Audio
import "plugins/panels/bluetooth" as Bluetooth
import "plugins/panels/network" as Network
import "plugins/panels/tailscale" as Tailscale
import "plugins/panels/power" as Power
import "plugins/panels/monitor" as Monitor
import "plugins/panels/wifiqr" as WifiQr
import "plugins/panels/elsewhen" as Elsewhen
import "plugins/panels/calendar" as Calendar
import "plugins/panels/weather" as WeatherRadar
import "plugins/services/media" as MediaService
import "plugins/services/battery" as BatteryService
import "plugins/services/nightlight" as NightlightService
import "plugins/osd" as Osd
import "plugins/reminders" as Reminders
import "plugins/imagepicker" as ImagePicker
import "plugins/agents" as Agents
import "plugins/arxiv" as ArxivScanner
import "plugins/polkit" as Polkit
import "plugins/menu" as OmarchyMenu
import "plugins/emojis" as BetterEmojis
import "plugins/herdr" as HerdrPanel
import "plugins/omastats" as OmaStats
import "plugins/webcam" as WebcamControls
import "plugins/camera-bg" as CameraBgPanel
import "plugins/github" as GithubPanel

// Only a host adapter. The panel implementations and shared UI are upstream.
ShellRoot {
  id: host
  property var options: JSON.parse(Quickshell.env("HYPR_CONTROLS_SETTINGS"))
  property var panels: ({
    audio: audio,
    bluetooth: bluetooth,
    network: network,
    tailscale: tailscale,
    power: power,
    monitor: monitor,
    elsewhen: elsewhen,
    calendar: calendar,
    weather: weather,
    agents: agents,
    arxiv: arxiv,
    herdr: herdr,
    stats: stats,
    webcam: webcam,
    "camera-bg": cameraBg,
    github: github
  })
  property var agentSettings: JSON.parse(Quickshell.env("HYPR_AGENTS_SETTINGS") || "{}")
  readonly property bool startupDeferring: false

  function firstPartyServiceFor(id) {
    if (id === "omarchy.media") return mediaService
    if (id === "omarchy.battery") return batteryService
    if (id === "omarchy.nightlight") return nightlightService
    return null
  }

  function serviceFor(id) {
    if (id === "crmne.omastats") return omaStatsService
    return firstPartyServiceFor(id)
  }

  function updateEntryInline(moduleName, entry) {
    if (!entry) return
    if (moduleName === "tmn73.calendar") {
      calendar.settings = entry
      Quickshell.execDetached(["hypr-calendar-settings", JSON.stringify(entry)])
    } else if (moduleName === "eduardodallecort.weather-radar") {
      weather.settings = entry
      radar.settings = entry
      Quickshell.execDetached(["hypr-weather-settings", JSON.stringify(entry)])
    } else if (moduleName === "omarchy.elsewhen") {
      elsewhen.settings = entry
      Quickshell.execDetached(["hypr-panel-settings-write", "elsewhen", JSON.stringify(entry)])
    } else if (moduleName === "jankeesvw.herdr") {
      herdr.settings = entry
      Quickshell.execDetached(["hypr-panel-settings-write", "herdr", JSON.stringify(entry)])
    } else if (moduleName === "crmne.omastats") {
      stats.settings = entry
      Quickshell.execDetached(["hypr-panel-settings-write", "omastats", JSON.stringify(entry)])
    } else if (moduleName === "io.github.kristoferlund.webcam") {
      webcam.settings = entry
      Quickshell.execDetached(["hypr-panel-settings-write", "webcam", JSON.stringify(entry)])
    } else if (moduleName === "robzolkos.github") {
      github.settings = entry
      Quickshell.execDetached(["hypr-panel-settings-write", "github", JSON.stringify(entry)])
    }
  }

  function applyStoredSettings(raw, panel, service) {
    try {
      var parsed = JSON.parse(raw || "")
      if (!parsed || typeof parsed !== "object") return
      panel.settings = parsed
      if (service) service.settings = parsed
    } catch (error) {
    }
  }

  function summon(id, payload) {
    var raw = typeof payload === "string" ? payload : JSON.stringify(payload || {})
    if (id === "omarchy.osd") {
      osd.open(raw)
      return true
    }
    if (id === "omarchy.wifiqr") {
      wifiqr.open(raw)
      return true
    }
    if (id === "omarchy.reminders") {
      reminders.open(raw)
      return true
    }
    if (id === "omarchy.image-picker") {
      imagePicker.open(raw)
      return true
    }
    if (host.emojiId(id)) {
      emojis.open(raw)
      return true
    }
    if (id === "omarchy.menu") {
      keybindingsMenu.open(raw)
      return true
    }
    return false
  }

  function hide(id) {
    if (id === "omarchy.osd") { osd.close(); return true }
    if (id === "omarchy.wifiqr") { wifiqr.close(); return true }
    if (id === "omarchy.reminders") { reminders.close(); return true }
    if (id === "omarchy.image-picker") { imagePicker.close(); return true }
    if (host.emojiId(id)) { emojis.close(); return true }
    if (id === "omarchy.menu") { keybindingsMenu.close(); return true }
    return false
  }

  function switchPanel(owner, direction) {
    var list = [audio, bluetooth, network, tailscale, monitor, stats]
    if (power.batteryPresent) list.splice(4, 0, power)
    var index = list.indexOf(owner)
    if (index < 0) return false
    list[(index + direction + list.length) % list.length].open()
    return true
  }

  PluginBarApi {
    id: barApi
    pluginId: "hyprland-controls"
    moduleName: "hyprland-controls"
    shell: host
    position: host.options.position
    vertical: position === "left" || position === "right"
    barSize: host.options.width
    foreground: Color.popups.text
    barForeground: Color.bar.text
    background: Color.popups.background
    urgent: Color.urgent
    fontFamily: host.options.font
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
    _switchPanelFrom: function(owner, direction) {
      return host.switchPanel(owner, direction)
    }
    _moduleWidgets: function(id) {
      return Object.values(host.panels).filter(panel => panel.moduleName === id)
    }
    _run: function(command) { Quickshell.execDetached(["bash", "-c", command]) }
  }

  // First-party background services hosted in-process.
  MediaService.Service { id: mediaService; shell: host }
  BatteryService.Service { id: batteryService; shell: host }
  NightlightService.Service { id: nightlightService; shell: host }

  // Community background services hosted in-process.
  OmaStats.OmaStatsService { id: omaStatsService }

  // Unmapped items: their original bar buttons create no visible second bar.
  // KeyboardPanel gets its output/anchor from the small portability patch.
  Item {
    Audio.Panel { id: audio; bar: barApi }
    Bluetooth.Panel { id: bluetooth; bar: barApi }
    Network.Panel { id: network; bar: barApi }
    Tailscale.Panel { id: tailscale; bar: barApi }
    Power.Panel { id: power; bar: barApi }
    Monitor.Panel { id: monitor; bar: barApi }
    Elsewhen.Panel { id: elsewhen; bar: barApi }
    HerdrPanel.Panel { id: herdr; bar: barApi }
    OmaStats.OmaStatsWidget { id: stats; bar: barApi }
    WebcamControls.Panel { id: webcam; bar: barApi }
    CameraBgPanel.Panel { id: cameraBg; bar: barApi }
    GithubPanel.Panel { id: github; bar: barApi }

    Item {
      id: calendarAnchor
      width: 1
      height: 1
      visible: false
    }
    // The clock lives in Waybar. This is only the popup, centred on the rail.
    Calendar.Panel {
      id: calendar
      bar: barApi
      anchorItem: calendarAnchor
    }
    WeatherRadar.Service { id: radar }
    Item {
      id: weatherAnchor
      width: 1
      height: 1
      visible: false
    }
    WeatherRadar.Panel {
      id: weather
      bar: barApi
      anchorItem: weatherAnchor
      radar: radar
    }
    // Waybar owns the click. Keep the popup available before the first record lands.
    Agents.Panel {
      id: agents
      bar: barApi
      settings: host.agentSettings
      visible: true
    }
    // Waybar owns the badge. This is the pinned scanner popup.
    Item {
      id: arxiv
      property bool opened: scanner.popupOpen
      function open() {
        scanner.popupOpen = true
        scanner.markViewed()
      }
      function close() {
        scanner.close()
      }
      ArxivScanner.BarWidget {
        id: scanner
        bar: barApi
      }
    }
    // Same palette as the panels. Replaces the unthemed Hyprland agent.
    Polkit.PolkitAgent { }
  }

  // Persisted panel settings watchers.
  FileView {
    path: Quickshell.env("HYPR_CALENDAR_SETTINGS") || ""
    watchChanges: true
    printErrors: false
    onLoaded: host.applyStoredSettings(text(), calendar, null)
    onFileChanged: reload()
  }
  FileView {
    path: Quickshell.env("HYPR_WEATHER_SETTINGS") || ""
    watchChanges: true
    printErrors: false
    onLoaded: host.applyStoredSettings(text(), weather, radar)
    onFileChanged: reload()
  }
  FileView {
    path: Quickshell.env("HYPR_ELSEWHEN_SETTINGS") || ""
    watchChanges: true
    printErrors: false
    onLoaded: host.applyStoredSettings(text(), elsewhen, null)
    onFileChanged: reload()
  }
  FileView {
    path: Quickshell.env("HYPR_HERDR_SETTINGS") || ""
    watchChanges: true
    printErrors: false
    onLoaded: host.applyStoredSettings(text(), herdr, null)
    onFileChanged: reload()
  }
  FileView {
    path: Quickshell.env("HYPR_OMASTATS_SETTINGS") || ""
    watchChanges: true
    printErrors: false
    onLoaded: host.applyStoredSettings(text(), stats, null)
    onFileChanged: reload()
  }
  FileView {
    path: Quickshell.env("HYPR_WEBCAM_SETTINGS") || ""
    watchChanges: true
    printErrors: false
    onLoaded: host.applyStoredSettings(text(), webcam, null)
    onFileChanged: reload()
  }
  FileView {
    path: Quickshell.env("HYPR_GITHUB_SETTINGS") || ""
    watchChanges: true
    printErrors: false
    onLoaded: host.applyStoredSettings(text(), github, null)
    onFileChanged: reload()
  }

  // Overlays and modals.
  Osd.Osd {
    id: osd
  }

  WifiQr.Panel {
    id: wifiqr
    shell: host
  }

  Reminders.ReminderFlow {
    id: reminders
    shell: host
  }

  ImagePicker.ImagePicker {
    id: imagePicker
  }

  // Pinned Omarchy menu, select mode only. Super+K fills it from hyprctl.
  OmarchyMenu.Menu {
    id: keybindingsMenu
    shell: host
  }

  BetterEmojis.BetterEmojis {
    id: emojis
    shell: host
  }

  function emojiId(id) {
    return id === "omarchy.emojis" || id === "wessel.better-emojis"
  }

  IpcHandler {
    target: "shell"
    function summon(id: string, payloadJson: string): string {
      return host.summon(id, payloadJson || "{}") ? "ok" : "unknown"
    }
    function hide(id: string): string {
      return host.hide(id) ? "ok" : "unknown"
    }
    function toggle(id: string, payloadJson: string): string {
      if (host.emojiId(id)) {
        emojis.toggle()
        return "ok"
      }
      if (id === "omarchy.reminders") {
        if (reminders.opened) reminders.close()
        else reminders.open(payloadJson || "{}")
        return "ok"
      }
      return "unknown"
    }
  }

  function placePanel(name, output, x, y) {
    var panel = host.panels[name]
    if (!panel) return null
    barApi.externalScreen = Quickshell.screens.find(s => s.name === output)
      ?? Quickshell.screens[0]
    barApi.externalAnchor = Qt.point(x, y)
    return panel
  }

  IpcHandler {
    target: "controls"
    // Not named show: quickshell ipc treats show as its own subcommand.
    function reveal(name: string, output: string, x: real, y: real): void {
      var panel = host.placePanel(name, output, x, y)
      if (panel && !panel.opened) panel.open()
    }
    function toggle(name: string, output: string, x: real, y: real): void {
      var panel = host.placePanel(name, output, x, y)
      if (!panel) return
      if (panel.opened) panel.close()
      else panel.open()
    }
  }
}
