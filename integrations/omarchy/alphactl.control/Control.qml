pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "alphactl.control"
  ipcTarget: "alphactl.control"

  property bool healthy: false
  property string source: "unknown"
  property int brightness: 0
  property int maxBrightness: 15
  property int pendingBrightness: -1
  property int commandRevision: 0
  property var startupCommands: []
  property real wheelAccumulator: 0

  property color zone00Color: "transparent"
  property color zone01Color: "transparent"
  property string feedback: ""
  property bool sameColor: true

  property string focusSection: "brightness"
  property bool cursorActive: false

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.4)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property int displayedBrightness: brightnessSlider.dragging
    ? Math.round(brightnessSlider.liveValue)
    : root.brightness

  readonly property string statusLabel: healthy
    ? strings.t("status").arg(Commons.I18n.formatNumber(displayedBrightness))
        .arg(Commons.I18n.formatNumber(maxBrightness))
    : strings.t("unavailable")

  readonly property bool feedbackIsError: feedback === "failed" || feedback === "loadFailed"

  readonly property bool canSave: root.healthy && !mutation.running && root.pendingBrightness < 0
    && root.startupCommands.length === 0
    && (root.sameColor ? sharedSelector.validSelection
        : firstSelector.validSelection && secondSelector.validSelection)

  readonly property var visibleSections: root.sameColor
    ? ["brightness", "sameColor", "shared", "save"]
    : ["brightness", "sameColor", "zone00", "zone01", "save"]

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Settings {
    id: saved
    location: "file://" + Quickshell.env("HOME") + "/.config/alphactl-plugin.ini"
    property string setup: ""
  }

  function zoneColor(raw) {
    if (typeof raw !== "string" || raw.length > 100) return "transparent"
    const match = /^red: (\d{1,2}), green: (\d{1,2}), blue: (\d{1,2})$/.exec(raw)
    if (!match) return "transparent"
    const channels = [Number(match[1]), Number(match[2]), Number(match[3])]
    if (channels.some(value => value > 15)) return "transparent"
    // The driver reports four-bit channels; expand them for the preview.
    return Qt.rgba(channels[0] / 15, channels[1] / 15, channels[2] / 15, 1)
  }

  function zoneHex(value) {
    if (!root.healthy || value.a <= 0) return "—"
    return "#" + value.toString().slice(-6).toUpperCase()
  }

  function setFeedback(key) {
    root.feedback = key
    if (key === "success" || key === "saved") feedbackTimer.restart()
    else feedbackTimer.stop()
  }

  function saveSetup() {
    const selectors = [sharedSelector, firstSelector, secondSelector]
    saved.setup = JSON.stringify({
      version: 1,
      brightness: root.brightness,
      sameColor: root.sameColor,
      selectors: selectors.map(item => ({choice: item.choiceKey, rgb: item.customRGB}))
    })
    saved.sync()
    root.setFeedback("saved")
  }

  function loadSetup() {
    if (!saved.setup || saved.setup.length > 4096) return
    try {
      const config = JSON.parse(saved.setup)
      if (config.version !== 1 || typeof config.sameColor !== "boolean"
          || !Number.isInteger(config.brightness) || config.brightness < 0 || config.brightness > 15
          || !Array.isArray(config.selectors) || config.selectors.length !== 3) return
      const selectors = [sharedSelector, firstSelector, secondSelector]
      for (let i = 0; i < 3; i++) {
        const entry = config.selectors[i]
        if (!entry || typeof entry.choice !== "string" || typeof entry.rgb !== "string"
            || (entry.rgb !== "" && !/^#?[0-9a-fA-F]{6}$/.test(entry.rgb))
            || !selectors[i].choices.some(choice => choice.key === entry.choice)) return
      }
      for (let i = 0; i < 3; i++) selectors[i].restore(config.selectors[i].choice, config.selectors[i].rgb)
      root.sameColor = config.sameColor
      const commands = [["brightness", String(config.brightness)]]
      if (root.sameColor) {
        if (sharedSelector.validSelection) commands.push(["led", "all", sharedSelector.selectedRGB])
      } else {
        if (firstSelector.validSelection) commands.push(["led", "zone00", firstSelector.selectedRGB])
        if (secondSelector.validSelection) commands.push(["led", "zone01", secondSelector.selectedRGB])
      }
      root.startupCommands = commands
    } catch (e) { root.setFeedback("loadFailed") }
  }

  function refresh() {
    if (!query.running) query.running = true
  }

  function queueBrightness(next) {
    const clamped = Math.max(0, Math.min(root.maxBrightness, Math.round(next)))
    root.pendingBrightness = clamped
    root.brightness = clamped
    brightnessTimer.restart()
  }

  function execute(args) {
    if (mutation.running) return
    setFeedback("")
    commandRevision++
    mutation.command = ["alphactl"].concat(args)
    mutation.running = true
  }

  function moveCursor(delta) {
    const sections = visibleSections
    if (!sections.length) return
    const idx = sections.indexOf(focusSection)
    if (idx < 0) { focusSection = sections[0]; return }
    const next = Math.max(0, Math.min(sections.length - 1, idx + delta))
    focusSection = sections[next]
  }

  function activateCursor() {
    if (focusSection === "sameColor") root.sameColor = !root.sameColor
    else if (focusSection === "shared") sharedSelector.toggleDropdown()
    else if (focusSection === "zone00") firstSelector.toggleDropdown()
    else if (focusSection === "zone01") secondSelector.toggleDropdown()
    else if (focusSection === "save" && root.canSave) root.saveSetup()
  }

  function clampCursor() {
    if (visibleSections.indexOf(focusSection) < 0) focusSection = visibleSections[0]
  }

  onSameColorChanged: clampCursor()
  onOpenedChanged: {
    if (opened) {
      cursorActive = false
      focusSection = "brightness"
      refresh()
    } else {
      sharedSelector.closeDropdown()
      firstSelector.closeDropdown()
      secondSelector.closeDropdown()
    }
  }

  Component.onCompleted: {
    refresh()
    Qt.callLater(loadSetup)
  }

  Timer {
    interval: 100
    running: root.startupCommands.length > 0
    repeat: true
    onTriggered: {
      if (mutation.running) return
      const commands = root.startupCommands.slice()
      root.execute(commands.shift())
      root.startupCommands = commands
    }
  }

  Timer {
    id: brightnessTimer
    interval: 60
    onTriggered: {
      if (mutation.running) { restart(); return }
      const value = root.pendingBrightness
      if (value >= 0) root.execute(["brightness", String(value)])
      root.pendingBrightness = -1
    }
  }

  Timer {
    id: feedbackTimer
    interval: 3500
    onTriggered: if (!root.feedbackIsError) root.feedback = ""
  }

  // Poll only while the panel is open; opening always refreshes CLI changes.
  Timer {
    interval: 3000
    running: root.opened
    repeat: true
    onTriggered: root.refresh()
  }

  Process {
    id: query
    property int revision: 0
    onRunningChanged: if (running) revision = root.commandRevision
    command: ["alphactl", "--json", "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (text.length > 65536) { root.healthy = false; return }
        try {
          const s = JSON.parse(text)
          if (!["input", "gpu", "unknown"].includes(s.source)
              || !Number.isInteger(s.brightness) || !Number.isInteger(s.max_brightness)
              || s.brightness < 0 || s.brightness > 15 || s.max_brightness !== 15) { root.healthy = false; return }
          root.source = s.source
          if (query.revision === root.commandRevision && !mutation.running) {
            root.zone00Color = root.zoneColor(s.zones ? s.zones.zone00 : null)
            root.zone01Color = root.zoneColor(s.zones ? s.zones.zone01 : null)
          }
          if (!brightnessSlider.dragging && root.pendingBrightness < 0 && !mutation.running
              && query.revision === root.commandRevision)
            root.brightness = s.brightness
          root.maxBrightness = s.max_brightness
          root.healthy = true
        } catch (e) { root.healthy = false }
      }
    }
    onExited: function(code, status) { if (code !== 0 || status !== 0) root.healthy = false }
  }

  Process {
    id: mutation
    onExited: function(code, status) {
      root.setFeedback(code === 0 && status === 0 ? "success" : "failed")
      root.refresh()
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "α"
    dimmed: !root.healthy
    tooltipText: strings.t("title")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) root.toggle()
      else if (mouseButton === Qt.MiddleButton) root.refresh()
    }
    onWheelMoved: function(delta) {
      if (!root.healthy) return
      const wheel = Util.wheelSteps(root.wheelAccumulator, delta)
      root.wheelAccumulator = wheel.remainder
      if (wheel.steps === 0) return
      root.queueBrightness(root.brightness + wheel.steps)
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(controls.implicitHeight, Style.space(620))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: sharedSelector.popupOpen || firstSelector.popupOpen || secondSelector.popupOpen
        || sharedSelector.inputFocused || firstSelector.inputFocused || secondSelector.inputFocused
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        if (dy !== 0) root.moveCursor(dy)
        else if (dx !== 0 && root.focusSection === "brightness" && root.healthy)
          root.queueBrightness(root.brightness + dx)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Controls.ScrollView {
        id: scrollArea
        anchors.fill: parent
        clip: true
        Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff
        Controls.ScrollBar.vertical.policy: controls.implicitHeight > height ? Controls.ScrollBar.AsNeeded : Controls.ScrollBar.AlwaysOff
        Binding {
          target: scrollArea.contentItem
          property: "interactive"
          value: controls.implicitHeight > scrollArea.height
        }

        Column {
          id: controls
          width: scrollArea.availableWidth
          spacing: Style.space(14)

          // ---------- Hero ----------
          PanelHero {
            width: parent.width
            title: strings.t("title")
            meta: root.statusLabel
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconOpacity: root.healthy ? 1.0 : 0.45
            iconComponent: Component {
              Text {
                textFormat: Text.PlainText
                text: "α"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
                font.bold: true
              }
            }
          }

          // ---------- Brightness ----------
          PanelSeparator {
            foreground: root.foreground
          }

          Column {
            width: parent.width
            spacing: Style.space(6)

            Item {
              width: parent.width
              implicitHeight: Math.max(brightnessHeader.implicitHeight, brightnessValue.implicitHeight)

              PanelSectionHeader {
                id: brightnessHeader
                text: strings.t("brightness")
                foreground: root.foreground
                fontFamily: root.fontFamily
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: brightnessValue
                textFormat: Text.PlainText
                text: root.healthy
                  ? (root.displayedBrightness === 0
                    ? strings.t("off")
                    : Commons.I18n.formatNumber(root.displayedBrightness) + "/" + Commons.I18n.formatNumber(root.maxBrightness))
                  : "—"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                anchors.right: parent.right
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
              }
            }

            CursorSurface {
              width: parent.width
              height: brightnessSlider.implicitHeight + Style.spacing.controlGap
              hasCursor: root.cursorActive && root.focusSection === "brightness"
              foreground: root.foreground
              outline: true
              opacity: root.healthy ? 1.0 : 0.45

              PanelSlider {
                id: brightnessSlider
                bar: root.bar
                anchors.fill: parent
                anchors.leftMargin: Style.space(6)
                anchors.rightMargin: Style.space(6)
                enabled: root.healthy
                minimum: 0
                maximum: root.maxBrightness
                step: 1
                integer: true
                tickCount: root.maxBrightness + 1
                value: root.brightness
                onMoved: function(v) { root.queueBrightness(v) }
                onReleased: function(v) { root.queueBrightness(v) }
              }

              HoverHandler {
                onHoveredChanged: if (hovered) {
                  root.cursorActive = true
                  root.focusSection = "brightness"
                }
              }
            }
          }

          // ---------- LED Zones & Colour ----------
          PanelSeparator {
            foreground: root.foreground
          }

          Column {
            width: parent.width
            spacing: Style.space(10)

            PanelSectionHeader {
              text: strings.t("zones")
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Row {
              width: parent.width
              spacing: Style.spacing.md

              ZoneCard {
                width: (parent.width - parent.spacing) / 2
                label: strings.t("zone00")
                swatchColor: root.healthy ? root.zone00Color : "transparent"
                hexLabel: root.zoneHex(root.zone00Color)
              }

              ZoneCard {
                width: (parent.width - parent.spacing) / 2
                label: strings.t("zone01")
                swatchColor: root.healthy ? root.zone01Color : "transparent"
                hexLabel: root.zoneHex(root.zone01Color)
              }
            }

            CursorSurface {
              width: parent.width
              implicitHeight: Math.max(Style.spacing.controlHeight + Style.space(4), sameColorRow.implicitHeight + Style.spacing.md * 2)
              hasCursor: root.cursorActive && root.focusSection === "sameColor"
              foreground: root.foreground
              bordered: true

              Row {
                id: sameColorRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.spacing.controlPaddingX
                anchors.rightMargin: Style.spacing.controlPaddingX
                spacing: Style.spacing.md

                Text {
                  textFormat: Text.PlainText
                  text: strings.t("sameColor")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideRight
                  width: parent.width - sameColorSwitch.implicitWidth - parent.spacing
                  anchors.verticalCenter: parent.verticalCenter
                }

                ToggleSwitch {
                  id: sameColorSwitch
                  checked: root.sameColor
                  interactive: false
                  trackHeight: Style.space(18)
                  foreground: root.foreground
                  accent: Commons.Color.accent
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: if (containsMouse) {
                  root.cursorActive = true
                  root.focusSection = "sameColor"
                }
                onClicked: root.sameColor = !root.sameColor
              }
            }

            ColorSelector {
              id: sharedSelector
              width: parent.width
              visible: root.sameColor
              active: root.sameColor
              busy: mutation.running
              interactive: root.healthy
              foreground: root.foreground
              fontFamily: root.fontFamily
              hasCursor: root.cursorActive && root.focusSection === "shared"
              catalog: strings
              onHovered: function(on) { if (on) { root.cursorActive = true; root.focusSection = "shared" } }
              onEscapePressed: keyCatcher.forceActiveFocus()
              onApplyRequested: function(rgb) { root.execute(["led", "all", rgb]) }
            }

            ColorSelector {
              id: firstSelector
              width: parent.width
              visible: !root.sameColor
              active: !root.sameColor
              title: strings.t("zone00")
              busy: mutation.running
              interactive: root.healthy
              foreground: root.foreground
              fontFamily: root.fontFamily
              hasCursor: root.cursorActive && root.focusSection === "zone00"
              catalog: strings
              onHovered: function(on) { if (on) { root.cursorActive = true; root.focusSection = "zone00" } }
              onEscapePressed: keyCatcher.forceActiveFocus()
              onApplyRequested: function(rgb) { root.execute(["led", "zone00", rgb]) }
            }

            PanelSeparator {
              visible: !root.sameColor
              foreground: root.foreground
              strength: 0.08
            }

            ColorSelector {
              id: secondSelector
              width: parent.width
              visible: !root.sameColor
              active: !root.sameColor
              title: strings.t("zone01")
              busy: mutation.running
              interactive: root.healthy
              foreground: root.foreground
              fontFamily: root.fontFamily
              hasCursor: root.cursorActive && root.focusSection === "zone01"
              catalog: strings
              onHovered: function(on) { if (on) { root.cursorActive = true; root.focusSection = "zone01" } }
              onEscapePressed: keyCatcher.forceActiveFocus()
              onApplyRequested: function(rgb) { root.execute(["led", "zone01", rgb]) }
            }
          }

          // ---------- Footer ----------
          PanelSeparator {
            foreground: root.foreground
          }

          Column {
            width: parent.width
            spacing: Style.spacing.md

            Button {
              width: parent.width
              iconText: "󰆓"
              iconSize: Style.font.body
              text: strings.t("saveSetup")
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.body
              bordered: true
              hasCursor: root.cursorActive && root.focusSection === "save"
              enabled: root.canSave
              opacity: enabled ? 1.0 : 0.45
              onHovered: function(on) { if (on) { root.cursorActive = true; root.focusSection = "save" } }
              onClicked: root.saveSetup()
            }

            Text {
              visible: root.feedback !== ""
              width: parent.width
              textFormat: Text.PlainText
              color: root.feedbackIsError ? root.urgent : root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              text: root.feedback ? strings.t(root.feedback) : ""
              wrapMode: Text.WordWrap
            }
          }
        }
      }
    }
  }

  component ZoneCard: BorderSurface {
    id: card
    required property string label
    required property color swatchColor
    required property string hexLabel

    implicitHeight: Math.max(Style.spacing.controlHeight, cardRow.implicitHeight + Style.spacing.md * 2)
    radius: Style.cornerRadius
    color: Style.normalFillFor(root.foreground, Commons.Color.accent)
    borderSpec: Border.controlSpec("normal", root.foreground, Commons.Color.accent)

    Row {
      id: cardRow
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.spacing.controlPaddingX
      anchors.rightMargin: Style.spacing.controlPaddingX
      spacing: Style.spacing.md

      Rectangle {
        id: dot
        width: Style.space(14)
        height: Style.space(14)
        radius: Math.min(Style.cornerRadius, Style.space(3))
        anchors.verticalCenter: parent.verticalCenter
        color: card.swatchColor
        border.width: 1
        border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.35)
      }

      Text {
        id: zoneLabel
        textFormat: Text.PlainText
        text: card.label
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        width: Math.max(0, parent.width - dot.width - hexText.implicitWidth - parent.spacing * 2)
      }

      Text {
        id: hexText
        textFormat: Text.PlainText
        text: card.hexLabel
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        anchors.verticalCenter: parent.verticalCenter
      }
    }
  }
}
