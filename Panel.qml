import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Always-on night light: a moon in the bar and a panel with the full control
// set. There is no schedule anywhere — the chosen temperature stays applied
// until it is changed here, and `nightlight apply` restores it at login.
Panel {
  id: panel
  moduleName: "sri.nightlight"
  ipcTarget: "sri.nightlight"
  manageIpc: false

  // The helper ships inside the plugin folder so `omarchy plugin add` installs
  // a self-contained widget.
  readonly property string helper: String(Qt.resolvedUrl("nightlight")).replace(/^file:\/\//, "")
  readonly property int minTemperature: 1500
  readonly property int maxTemperature: 5800
  readonly property int temperatureStep: 50
  readonly property var presets: [1900, 2700, 3400, 4000, 4800, 5500]

  readonly property bool vertical: bar ? bar.vertical : false
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  property int temperature: 4000
  property bool enabled: true
  property bool stateLoaded: false
  property bool cursorActive: false
  property bool queuedPush: false
  property real wheelAccumulator: 0

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // ---------- state ----------

  function refresh() {
    if (!statusProc.running) statusProc.running = true
  }

  function temperatureName(kelvin) {
    if (kelvin <= 1800) return "Candlelight"
    if (kelvin <= 2400) return "Ember"
    if (kelvin <= 3000) return "Warm"
    if (kelvin <= 3600) return "Cozy"
    if (kelvin <= 4300) return "Night"
    if (kelvin <= 5000) return "Reading"
    return "Soft daylight"
  }

  function clampTemperature(kelvin) {
    var value = Math.round(Number(kelvin) / temperatureStep) * temperatureStep
    if (isNaN(value)) value = 4000
    return Math.max(minTemperature, Math.min(maxTemperature, value))
  }

  function applyTemperature(kelvin) {
    panel.temperature = panel.clampTemperature(kelvin)
    panel.enabled = true
    panel.pushState()
  }

  function setEnabled(value) {
    panel.enabled = value
    panel.pushState()
  }

  // One hyprsunset write at a time; a newer choice replaces an in-flight one.
  function pushState() {
    if (taskProc.running) {
      panel.queuedPush = true
      return
    }
    panel.queuedPush = false
    taskProc.command = panel.enabled
      ? [panel.helper, "set", String(panel.temperature)]
      : [panel.helper, "off"]
    taskProc.running = true
  }

  function adjustTemperature(delta) {
    panel.applyTemperature(panel.temperature + delta)
  }

  // ---------- processes ----------

  Process {
    id: statusProc
    command: [panel.helper, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var lines = String(text || "").split("\n")
        for (var i = 0; i < lines.length; i++) {
          var line = String(lines[i]).trim()
          if (line.indexOf("enabled=") === 0)
            panel.enabled = line.slice(8).trim() === "true"
          else if (line.indexOf("temperature=") === 0) {
            var temp = parseInt(line.slice(12), 10)
            if (!isNaN(temp)) panel.temperature = panel.clampTemperature(temp)
          }
        }
        panel.stateLoaded = true
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) panel.stateLoaded = true
    }
  }

  Process {
    id: taskProc
    onExited: function() {
      if (panel.queuedPush) panel.pushState()
      else panel.refresh()
    }
  }

  // Re-applies the remembered state once the shell comes up. The Hyprland
  // autostart does the same for the brief window before the shell exists.
  Process {
    id: applyProc
    command: [panel.helper, "apply"]
    onExited: panel.refresh()
  }

  Timer {
    id: wheelApply
    interval: 220
    repeat: false
    onTriggered: panel.pushState()
  }

  Component.onCompleted: applyProc.running = true

  onOpenedChanged: if (opened) refresh()

  // ---------- IPC ----------

  ShellIpc {
    target: "sri.nightlight"

    function status(): string {
      return JSON.stringify({ enabled: panel.enabled, temperature: panel.temperature })
    }
    function refresh(): void { panel.refresh() }
    function setTemperature(value: string): string {
      panel.applyTemperature(Number(value))
      return String(panel.temperature)
    }
    function enable(): string { panel.setEnabled(true); return "on" }
    function disable(): string { panel.setEnabled(false); return "off" }
    function toggleLight(): string { panel.setEnabled(!panel.enabled); return panel.enabled ? "on" : "off" }
    function open(): void { panel.open() }
    function close(): void { panel.close() }
    function show(): void { panel.open() }
    function hide(): void { panel.close() }
    function toggle(): void { panel.toggle() }
  }

  // ---------- bar button ----------

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: panel.bar
    text: "󰔎"
    labelText: panel.enabled && !panel.vertical ? panel.temperature + "K" : ""
    slotSize: Style.bar.iconSlot * (labelText !== "" ? 2 : 1)
    active: panel.enabled
    useActiveColor: false
    tooltipText: panel.enabled
      ? "Night light " + panel.temperature + "K · scroll to adjust · right-click to toggle"
      : "Night light off · click for settings"

    onPressed: function(b) {
      if (b === Qt.RightButton) panel.setEnabled(!panel.enabled)
      else panel.toggle()
    }

    onWheelMoved: function(delta) {
      var wheel = Util.wheelSteps(panel.wheelAccumulator, delta)
      panel.wheelAccumulator = wheel.remainder
      if (wheel.steps === 0) return
      panel.temperature = panel.clampTemperature(panel.temperature + wheel.steps * 100)
      panel.enabled = true
      wheelApply.restart()
    }
  }

  // ---------- popup ----------

  KeyboardPanel {
    id: keyPanel
    anchorItem: button
    owner: panel
    bar: panel.bar
    open: panel.opened
    focusTarget: keyPanel.loadedContent
    contentWidth: keyPanel.fittedContentWidth(Style.space(380))
    contentHeight: keyPanel.fittedContentHeight(keyPanel.loadedContentHeight, Style.space(520))

    content: PanelKeyCatcher {
      id: catcher
      implicitHeight: panelColumn.implicitHeight
      anchors.fill: parent

      onMoveRequested: function(dx, dy) {
        if (dy !== 0) panel.adjustTemperature(-dy * 100)
        else if (dx !== 0) panel.adjustTemperature(dx * 100)
      }
      onActivateRequested: panel.setEnabled(!panel.enabled)
      onCloseRequested: panel.close()
      onTabRequested: function(direction) { panel.switchPanel(direction) }

      Column {
        id: panelColumn
        width: parent.width
        spacing: Style.space(14)

          // ---------- Hero ----------
          PanelHero {
            id: hero
            width: parent.width
            title: "Night Light"
            meta: panel.enabled
              ? "ALWAYS ON · " + panel.temperatureName(slider.dragging ? slider.liveValue : panel.temperature).toUpperCase()
              : "OFF · DAYLIGHT"
            detail: panel.enabled ? panel.temperature + "K" : ""
            foreground: panel.foreground
            fontFamily: panel.fontFamily
            iconOpacity: panel.enabled ? 1.0 : 0.5

            iconComponent: Component {
              Text {
                text: "󰔎"
                color: panel.foreground
                font.family: panel.fontFamily
                font.pixelSize: Style.font.display
              }
            }

            trailingControl: Component {
              ToggleSwitch {
                checked: panel.enabled
                foreground: panel.foreground
                onHovered: function(hovered) { if (hovered) panel.cursorActive = true }
                onToggled: panel.setEnabled(!panel.enabled)
              }
            }
          }

          PanelSeparator {
            foreground: panel.foreground
          }

          // ---------- Temperature ----------
          Column {
            width: parent.width
            spacing: Style.space(6)

            Item {
              width: parent.width
              implicitHeight: Math.max(sectionHeader.implicitHeight, valueText.implicitHeight)

              PanelSectionHeader {
                id: sectionHeader
                text: "TEMPERATURE"
                foreground: panel.foreground
                fontFamily: panel.fontFamily
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: valueText
                textFormat: Text.PlainText
                text: Math.round(slider.dragging ? slider.liveValue : panel.temperature) + "K"
                color: Qt.darker(panel.foreground, 1.4)
                font.family: panel.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                anchors.right: parent.right
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
              }
            }

            CursorSurface {
              id: sliderRow
              width: parent.width
              height: slider.implicitHeight + Style.spacing.controlGap
              hasCursor: panel.cursorActive
              foreground: panel.foreground
              outline: true

              PanelSlider {
                id: slider
                bar: panel.bar
                anchors.fill: parent
                anchors.leftMargin: Style.space(6)
                anchors.rightMargin: Style.space(6)
                minimum: panel.minTemperature
                maximum: panel.maxTemperature
                step: panel.temperatureStep
                value: panel.enabled ? panel.temperature : panel.maxTemperature
                integer: true
                enabled: panel.enabled
                opacity: panel.enabled ? 1.0 : 0.45
                onReleased: function(v) { panel.applyTemperature(v) }
              }

              HoverHandler {
                onHoveredChanged: if (hovered) panel.cursorActive = true
              }
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: panel.temperatureName(panel.temperature) + " · lower is warmer"
              color: Qt.darker(panel.foreground, 1.6)
              font.family: panel.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          // ---------- Presets ----------
          Column {
            width: parent.width
            spacing: Style.space(10)

            PanelSectionHeader {
              text: "PRESETS"
              foreground: panel.foreground
              fontFamily: panel.fontFamily
            }

            Grid {
              id: presetGrid
              width: parent.width
              columns: 3
              spacing: Style.spacing.xs

              readonly property real cellWidth: (width - spacing * (columns - 1)) / columns

              Repeater {
                model: panel.presets

                Button {
                  required property int modelData

                  width: presetGrid.cellWidth
                  text: modelData + "K"
                  fontSize: Style.font.caption
                  foreground: panel.foreground
                  fontFamily: panel.fontFamily
                  horizontalPadding: Style.spacing.sm
                  verticalPadding: Style.spacing.controlPaddingY
                  bordered: true
                  active: panel.enabled && panel.temperature === modelData
                  onClicked: panel.applyTemperature(modelData)
                }
              }
            }
          }

          // ---------- Footnote ----------
          Column {
            width: parent.width
            spacing: Style.space(4)

            PanelSeparator {
              width: parent.width
              foreground: panel.foreground
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              wrapMode: Text.WordWrap
              text: "No timer, no schedule — this temperature stays applied until you change it. It is restored automatically after a restart."
              color: Qt.darker(panel.foreground, 1.7)
              font.family: panel.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          Item {
            width: parent.width
            height: Style.space(4)
          }
        }
      }
    }
  }
