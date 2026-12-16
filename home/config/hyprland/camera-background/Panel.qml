import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "william.camera-background"
  ipcTarget: "william.camera-background"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root
  readonly property color fg: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property color bg: root.bar ? root.bar.background : Commons.Color.background
  readonly property color accentColor: Commons.Color.accent
  readonly property color urgentColor: root.bar ? root.bar.urgent : Commons.Color.urgent
  readonly property string fontFamily: root.bar ? root.bar.fontFamily : Style.font.family

  property string mode: "off"
  property string selectedImage: ""
  property string cameraPref: "auto"
  property string modelSelect: "models/rvm_mobilenetv3_fp32.with_runtime_opt.ort"
  property int blurAmount: 12
  property real thresholdVal: 0.5
  property real smoothVal: 0.5
  property real featherVal: 0.2
  property bool mirrorCamera: false

  property bool active: false
  property string virtualDevice: ""
  property string loopback: "missing"
  property string reason: ""
  property string resolvedCamera: ""
  property string backgroundsDir: ""
  property var cameras: []
  property var images: []
  property var models: []

  property bool busy: false
  property string errorText: ""
  readonly property bool menuOpen: cameraDropdown.popupOpen || modelDropdown.popupOpen

  function open() {
    root.refresh()
    root.controller.show()
  }

  function close() {
    cameraDropdown.close()
    modelDropdown.close()
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  function applyStateJson(raw) {
    try {
      var data = JSON.parse(raw || "")
      if (!data || typeof data !== "object") return
      var s = data.settings || {}
      root.mode = String(s.mode || "off")
      root.selectedImage = String(s.image || "")
      root.cameraPref = String(s.camera || "auto")
      root.modelSelect = String(s.model || "models/rvm_mobilenetv3_fp32.with_runtime_opt.ort")
      root.blurAmount = Number(s.blur !== undefined ? s.blur : 12)
      root.thresholdVal = Number(s.threshold !== undefined ? s.threshold : 0.5)
      root.smoothVal = Number(s.smooth !== undefined ? s.smooth : 0.5)
      root.featherVal = Number(s.feather !== undefined ? s.feather : 0.2)
      root.mirrorCamera = s.mirror === true

      root.active = data.active === true
      root.virtualDevice = String(data.device || "")
      root.loopback = String(data.loopback || "missing")
      root.reason = String(data.reason || "")
      root.resolvedCamera = String(data.resolvedCamera || "")
      root.backgroundsDir = String(data.backgroundsDir || "")
      root.cameras = Array.isArray(data.cameras) ? data.cameras : []
      root.images = Array.isArray(data.images) ? data.images : []
      root.models = Array.isArray(data.models) ? data.models : []
      root.errorText = ""
    } catch (e) {
      root.errorText = "Could not parse camera background state."
    }
  }

  function refresh() {
    if (stateProc.running) return
    stateProc.command = ["hypr-camera-bg", "state-json"]
    stateProc.running = true
  }

  function applyPatch(patch) {
    if (actionProc.running) return
    root.busy = true
    root.errorText = ""
    actionProc.command = ["hypr-camera-bg", "apply-json", JSON.stringify(patch)]
    actionProc.running = true
  }

  function runAction(args) {
    if (actionProc.running) return
    root.busy = true
    root.errorText = ""
    actionProc.command = ["hypr-camera-bg"].concat(args)
    actionProc.running = true
  }

  function fileUrlFor(path) {
    if (!path) return ""
    return "file://" + encodeURI(String(path)).replace(/#/g, "%23").replace(/\?/g, "%3F")
  }

  function statusSummary() {
    if (root.busy) return "Applying changes..."
    if (root.loopback !== "ready") return root.reason || "Virtual camera loopback is not loaded."
    if (root.active) return "Live on " + (root.virtualDevice || "virtual camera")
    if (root.mode === "off") return "Off · raw camera"
    return "On demand · starts when recording"
  }

  Process {
    id: stateProc
    stdout: StdioCollector { id: stateOut; waitForEnd: true }
    stderr: StdioCollector { id: stateErr; waitForEnd: true }
    onExited: function(exitCode) {
      Qt.callLater(function() {
        if (!root) return
        if (exitCode === 0) root.applyStateJson(stateOut.text)
        else root.errorText = String(stateErr.text || "").trim() || "Could not read camera background state."
      })
    }
  }

  Process {
    id: actionProc
    stdout: StdioCollector { id: actionOut; waitForEnd: true }
    stderr: StdioCollector { id: actionErr; waitForEnd: true }
    onExited: function(exitCode) {
      Qt.callLater(function() {
        if (!root) return
        root.busy = false
        var out = String(actionOut.text || "").trim()
        if (exitCode === 0 && out.startsWith("{")) {
          root.applyStateJson(out)
        } else {
          if (exitCode !== 0) {
            root.errorText = String(actionErr.text || "").trim() || "Command failed."
          }
          root.refresh()
        }
      })
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(456))
    contentHeight: panel.fittedContentHeight(contentCol.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: root.menuOpen
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Style.space(10)

        // Header row: title, live status, quick actions
        Row {
          id: headerRow
          width: parent.width
          spacing: Style.space(8)

          Column {
            width: Math.max(Style.space(120), headerRow.width - actionsRow.implicitWidth - headerRow.spacing)
            spacing: Style.space(2)

            Text {
              text: "Camera background"
              textFormat: Text.PlainText
              color: root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
            }

            Row {
              spacing: Style.space(6)
              Rectangle {
                width: Style.space(7)
                height: width
                radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                color: root.loopback !== "ready"
                  ? root.urgentColor
                  : (root.active ? root.accentColor : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.35))
              }
              Text {
                text: root.statusSummary()
                textFormat: Text.PlainText
                color: root.loopback !== "ready"
                  ? root.urgentColor
                  : (root.active ? root.accentColor : Qt.darker(root.fg, 1.35))
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
                width: Math.max(Style.space(80), headerRow.width - actionsRow.implicitWidth - Style.space(24))
              }
            }
          }

          Row {
            id: actionsRow
            spacing: Style.space(4)
            anchors.verticalCenter: parent.verticalCenter

            PanelActionButton {
              iconText: root.active ? "󰓛" : "󰐊"
              tooltipText: root.active ? "Stop live virtual camera" : "Start virtual camera now (for calls)"
              foreground: root.active ? root.urgentColor : root.fg
              hoverColor: root.active ? root.urgentColor : root.accentColor
              fontFamily: root.fontFamily
              bordered: true
              enabled: !root.busy && root.loopback === "ready" && (root.active || root.mode !== "off")
              onClicked: root.runAction([root.active ? "stop" : "start"])
            }

            PanelActionButton {
              iconText: "󰉋"
              tooltipText: "Open CameraBackgrounds folder"
              foreground: root.fg
              fontFamily: root.fontFamily
              bordered: true
              onClicked: Quickshell.execDetached(["hypr-camera-bg", "open-folder"])
            }

            PanelActionButton {
              iconText: "󰒓"
              tooltipText: "Open OBS VirtualCam settings"
              foreground: root.fg
              fontFamily: root.fontFamily
              bordered: true
              onClicked: {
                Quickshell.execDetached(["hypr-camera-bg", "open"])
                root.close()
              }
            }
          }
        }

        // Error banner (when applicable)
        Text {
          visible: root.errorText !== ""
          width: parent.width
          text: root.errorText
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          color: root.urgentColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }

        // Mode switcher: Off | Blur | Image
        ButtonGroup {
          width: parent.width
          foreground: root.fg
          background: root.bg
          accent: root.accentColor
          fontFamily: root.fontFamily
          value: root.mode
          options: [
            { value: "off", label: "Off", icon: "󰖠" },
            { value: "blur", label: "Blur", icon: "󰂵" },
            { value: "image", label: "Image", icon: "󰋩" }
          ]
          onChanged: function(v) {
            root.mode = v
            root.applyPatch({ mode: v })
          }
        }

        // Blur strength slider (Blur mode)
        Column {
          visible: root.mode === "blur"
          width: parent.width
          spacing: Style.space(4)

          Item {
            width: parent.width
            height: blurLabel.implicitHeight
            Text {
              id: blurLabel
              anchors.left: parent.left
              text: "Blur strength"
              textFormat: Text.PlainText
              color: Qt.darker(root.fg, 1.35)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }
            Text {
              anchors.right: parent.right
              text: Math.round(blurSlider.liveValue)
              textFormat: Text.PlainText
              color: root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          PanelSlider {
            id: blurSlider
            width: parent.width
            bar: root.bar
            minimum: 1
            maximum: 25
            step: 1
            integer: true
            value: root.blurAmount
            onReleased: function(v) {
              var n = Math.round(v)
              root.blurAmount = n
              root.applyPatch({ blur: n })
            }
          }
        }

        // Image gallery (Image mode)
        Column {
          visible: root.mode === "image"
          width: parent.width
          spacing: Style.space(6)

          Row {
            width: parent.width
            PanelSectionHeader {
              text: "Backgrounds (" + root.images.length + ")"
              foreground: root.fg
              fontFamily: root.fontFamily
            }
          }

          Flickable {
            id: galleryFlick
            visible: root.images.length > 0
            width: parent.width
            height: Math.min(Style.space(228), galleryGrid.implicitHeight)
            contentWidth: width
            contentHeight: galleryGrid.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Grid {
              id: galleryGrid
              width: galleryFlick.width
              columns: 3
              columnSpacing: Style.space(8)
              rowSpacing: Style.space(8)

              Repeater {
                model: root.images
                delegate: Item {
                  id: tile
                  required property var modelData
                  readonly property bool isSelected: root.selectedImage === modelData.path
                  readonly property real tileW: Math.floor((galleryGrid.width - galleryGrid.columnSpacing * 2) / 3)
                  readonly property real thumbH: Math.round(tileW * 9 / 16)
                  width: tileW
                  height: thumbH + Style.space(20)

                  Rectangle {
                    id: frame
                    width: tile.width
                    height: tile.thumbH
                    radius: Style.cornerRadius
                    color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.08)
                    border.width: tile.isSelected ? 2 : 1
                    border.color: tile.isSelected
                      ? root.accentColor
                      : (tileMouse.containsMouse
                        ? Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.45)
                        : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.16))
                    clip: true

                    Image {
                      anchors.fill: parent
                      anchors.margins: frame.border.width
                      source: root.fileUrlFor(tile.modelData.path)
                      fillMode: Image.PreserveAspectCrop
                      asynchronous: true
                      cache: true
                      sourceSize.width: 260
                    }

                    Rectangle {
                      visible: tile.isSelected
                      anchors.top: parent.top
                      anchors.right: parent.right
                      anchors.margins: Style.space(4)
                      width: Style.space(18)
                      height: width
                      radius: width / 2
                      color: root.accentColor

                      Text {
                        anchors.centerIn: parent
                        text: "✓"
                        textFormat: Text.PlainText
                        color: root.bg
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        font.bold: true
                      }
                    }
                  }

                  Text {
                    anchors.top: frame.bottom
                    anchors.topMargin: Style.space(3)
                    width: tile.width
                    text: tile.modelData.label || tile.modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: tile.isSelected ? root.accentColor : Qt.darker(root.fg, 1.2)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: tile.isSelected
                  }

                  MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      root.selectedImage = tile.modelData.path
                      root.applyPatch({ mode: "image", image: tile.modelData.path })
                    }
                  }
                }
              }
            }
          }

          Row {
            visible: root.images.length === 0
            width: parent.width
            spacing: Style.space(8)
            Text {
              text: "Drop JPG or PNG files into ~/Pictures/CameraBackgrounds"
              textFormat: Text.PlainText
              color: Qt.darker(root.fg, 1.35)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              anchors.verticalCenter: parent.verticalCenter
            }
          }
        }

        PanelSeparator {
          visible: root.mode !== "off"
          foreground: root.fg
        }

        // Camera & segmentation settings (visible when mode != off)
        Column {
          visible: root.mode !== "off"
          width: parent.width
          spacing: Style.space(8)

          Row {
            width: parent.width
            spacing: Style.space(8)

            Dropdown {
              id: cameraDropdown
              width: Math.floor((parent.width - parent.spacing) / 2)
              label: "Camera"
              value: root.cameraPref
              options: root.cameras
              foreground: root.fg
              background: root.bg
              accent: root.accentColor
              fontFamily: root.fontFamily
              onChanged: function(v) {
                root.cameraPref = v
                root.applyPatch({ camera: v })
              }
            }

            Dropdown {
              id: modelDropdown
              width: Math.floor((parent.width - parent.spacing) / 2)
              label: "Segmentation model"
              value: root.modelSelect
              options: root.models
              foreground: root.fg
              background: root.bg
              accent: root.accentColor
              fontFamily: root.fontFamily
              onChanged: function(v) {
                root.modelSelect = v
                root.applyPatch({ model: v })
              }
            }
          }

          PanelSectionHeader {
            text: "Mask tuning"
            foreground: root.fg
            fontFamily: root.fontFamily
          }

          // Threshold
          Column {
            width: parent.width
            spacing: Style.space(2)
            Item {
              width: parent.width
              height: threshLabel.implicitHeight
              Text {
                id: threshLabel
                anchors.left: parent.left
                text: "Threshold"
                textFormat: Text.PlainText
                color: Qt.darker(root.fg, 1.3)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
              Text {
                anchors.right: parent.right
                text: Math.round(thresholdSlider.liveValue * 100) + "%"
                textFormat: Text.PlainText
                color: root.fg
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
            PanelSlider {
              id: thresholdSlider
              width: parent.width
              bar: root.bar
              minimum: 0.1
              maximum: 0.9
              step: 0.05
              value: root.thresholdVal
              onReleased: function(v) {
                var r = Math.round(v * 100) / 100
                root.thresholdVal = r
                root.applyPatch({ threshold: r })
              }
            }
          }

          // Smooth silhouette
          Column {
            width: parent.width
            spacing: Style.space(2)
            Item {
              width: parent.width
              height: smoothLabel.implicitHeight
              Text {
                id: smoothLabel
                anchors.left: parent.left
                text: "Smooth edges"
                textFormat: Text.PlainText
                color: Qt.darker(root.fg, 1.3)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
              Text {
                anchors.right: parent.right
                text: Math.round(smoothSlider.liveValue * 100) + "%"
                textFormat: Text.PlainText
                color: root.fg
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
            PanelSlider {
              id: smoothSlider
              width: parent.width
              bar: root.bar
              minimum: 0.0
              maximum: 1.0
              step: 0.05
              value: root.smoothVal
              onReleased: function(v) {
                var r = Math.round(v * 100) / 100
                root.smoothVal = r
                root.applyPatch({ smooth: r })
              }
            }
          }

          // Feather blend
          Column {
            width: parent.width
            spacing: Style.space(2)
            Item {
              width: parent.width
              height: featherLabel.implicitHeight
              Text {
                id: featherLabel
                anchors.left: parent.left
                text: "Feather"
                textFormat: Text.PlainText
                color: Qt.darker(root.fg, 1.3)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
              Text {
                anchors.right: parent.right
                text: Math.round(featherSlider.liveValue * 100) + "%"
                textFormat: Text.PlainText
                color: root.fg
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
            PanelSlider {
              id: featherSlider
              width: parent.width
              bar: root.bar
              minimum: 0.0
              maximum: 1.0
              step: 0.05
              value: root.featherVal
              onReleased: function(v) {
                var r = Math.round(v * 100) / 100
                root.featherVal = r
                root.applyPatch({ feather: r })
              }
            }
          }

          // Bottom row: Mirror toggle & Reset
          Item {
            width: parent.width
            height: Math.max(mirrorBtn.implicitHeight, resetBtn.implicitHeight)

            Button {
              id: mirrorBtn
              anchors.left: parent.left
              iconText: "󰤼"
              text: root.mirrorCamera ? "Mirror: On" : "Mirror: Off"
              selected: root.mirrorCamera
              bordered: true
              foreground: root.fg
              accent: root.accentColor
              fontFamily: root.fontFamily
              onClicked: {
                var next = !root.mirrorCamera
                root.mirrorCamera = next
                root.applyPatch({ mirror: next })
              }
            }

            Button {
              id: resetBtn
              anchors.right: parent.right
              iconText: "󰑐"
              text: "Reset tuning"
              bordered: true
              foreground: Qt.darker(root.fg, 1.2)
              accent: root.accentColor
              fontFamily: root.fontFamily
              onClicked: root.runAction(["reset"])
            }
          }
        }
      }
    }
  }
}
