pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Column {
  id: root

  required property var catalog
  property string title: ""
  property bool active: true
  property bool busy: false
  property bool interactive: true
  property bool hasCursor: false
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family

  readonly property var choices: [
    {key: "themeAccent", value: Commons.Color.accent},
    {key: "themeForeground", value: Commons.Color.foreground},
    {key: "themeBackground", value: Commons.Color.background},
    {key: "themeUrgent", value: Commons.Color.urgent},
    {key: "themeMuted", value: Commons.Color.muted},
    {key: "red", value: "#ff0000"}, {key: "orange", value: "#ff8000"},
    {key: "yellow", value: "#ffff00"}, {key: "green", value: "#00ff00"},
    {key: "cyan", value: "#00ffff"}, {key: "blue", value: "#0000ff"},
    {key: "purple", value: "#ff00ff"}, {key: "white", value: "#ffffff"},
    {key: "customRGB", value: "transparent"}
  ]
  readonly property var dropdownOptions: root.choices.map(choice => ({
    value: choice.key,
    label: root.catalog.t(choice.key)
  }))

  property int selectedIndex: choices.length - 1
  readonly property bool custom: selectedIndex === choices.length - 1
  readonly property color selectedColor: custom
    ? (colorInput.acceptableInput ? "#" + colorInput.text.replace(/^#/, "") : "transparent")
    : choices[selectedIndex].value
  readonly property string selectedRGB: selectedColor.a > 0 ? selectedColor.toString().slice(-6) : ""
  readonly property string choiceKey: choices[selectedIndex].key
  readonly property string customRGB: colorInput.text
  readonly property bool validSelection: !custom || colorInput.acceptableInput
  readonly property bool popupOpen: picker.popupOpen
  readonly property bool inputFocused: colorInput.activeFocus

  signal applyRequested(string rgb)
  signal hovered(bool isHovered)
  signal escapePressed()

  function toggleDropdown() {
    if (interactive) picker.toggle()
  }

  function closeDropdown() {
    if (picker.popupOpen) picker.close()
  }

  function restore(choice, rgb) {
    const index = choices.findIndex(entry => entry.key === choice)
    if (index < 0 || typeof rgb !== "string" || (rgb !== "" && !/^#?[0-9a-fA-F]{6}$/.test(rgb))) return false
    selectedIndex = index
    picker.value = choice
    colorInput.text = rgb
    presetTimer.stop()
    return true
  }

  function schedulePreset() {
    if (active && !custom) presetTimer.restart()
    else presetTimer.stop()
  }

  onActiveChanged: schedulePreset()
  onSelectedRGBChanged: schedulePreset()
  onChoiceKeyChanged: picker.value = choiceKey

  spacing: Style.spacing.lg

  Timer {
    id: presetTimer
    interval: 150
    onTriggered: {
      if (!root.active || root.custom) return
      if (root.busy) { restart(); return }
      if (/^[0-9a-fA-F]{6}$/.test(root.selectedRGB))
        root.applyRequested(root.selectedRGB)
    }
  }

  PanelSectionHeader {
    visible: root.title !== ""
    text: root.title
    foreground: root.foreground
    fontFamily: root.fontFamily
  }

  Row {
    width: parent.width
    spacing: Style.spacing.md
    enabled: root.interactive
    opacity: root.interactive ? 1.0 : 0.45

    Dropdown {
      id: picker
      width: parent.width - previewFrame.width - parent.spacing
      showLabel: false
      foreground: root.foreground
      fontFamily: root.fontFamily
      options: root.dropdownOptions
      value: root.choiceKey
      hasCursor: root.hasCursor
      onHovered: function(isHovered) { root.hovered(isHovered) }
      onChanged: function(val) {
        const idx = root.choices.findIndex(entry => entry.key === val)
        if (idx < 0) return
        root.selectedIndex = idx
        root.schedulePreset()
      }
    }

    BorderSurface {
      id: previewFrame
      width: Style.spacing.controlHeight
      height: Style.spacing.controlHeight
      radius: Style.cornerRadius
      color: Style.normalFillFor(root.foreground, Commons.Color.accent)
      borderSpec: Border.controlSpec("normal", root.foreground, Commons.Color.accent)

      Rectangle {
        anchors.fill: parent
        anchors.margins: Style.space(4)
        radius: Math.max(0, Style.cornerRadius - Style.space(2))
        color: root.selectedColor
        border.width: root.selectedColor.a > 0 ? 0 : 1
        border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.28)
      }
    }
  }

  Row {
    id: swatchRow
    width: parent.width
    spacing: Style.spacing.sm
    enabled: root.interactive
    opacity: root.interactive ? 1.0 : 0.45

    readonly property var swatches: root.choices.slice(5, 13)
    readonly property real cellWidth: swatches.length > 0
      ? (width - spacing * (swatches.length - 1)) / swatches.length
      : 0

    Repeater {
      model: swatchRow.swatches

      delegate: BorderSurface {
        id: swatch
        required property var modelData
        required property int index

        readonly property bool isSelected: root.selectedIndex === index + 5
        readonly property bool isHovered: swatchMouse.containsMouse

        width: swatchRow.cellWidth
        height: Style.space(22)
        radius: Style.cornerRadius
        color: isSelected
          ? Style.selectedFillFor(root.foreground, Commons.Color.accent)
          : (isHovered ? Style.hoverFillFor(root.foreground, Commons.Color.accent) : Style.normalFillFor(root.foreground, Commons.Color.accent))
        borderSpec: isSelected
          ? Border.controlSpec("selected", root.foreground, Commons.Color.accent)
          : (isHovered
            ? Border.controlSpec("hover-cursor", root.foreground, Commons.Color.accent)
            : Border.controlSpec("normal", root.foreground, Commons.Color.accent))

        Accessible.role: Accessible.Button
        Accessible.name: root.catalog.t(modelData.key)

        scale: swatchMouse.pressed ? 0.92 : 1.0
        Behavior on scale {
          NumberAnimation {
            duration: Style.duration(120)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }
        Behavior on color { ColorAnimation { duration: Style.duration(100) } }

        Rectangle {
          anchors.fill: parent
          anchors.margins: swatch.isSelected ? Style.space(4) : Style.space(3)
          radius: Math.max(0, Style.cornerRadius - Style.space(2))
          color: swatch.modelData.value

          Behavior on anchors.margins {
            NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic }
          }
        }

        MouseArea {
          id: swatchMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.selectedIndex = swatch.index + 5
            root.schedulePreset()
          }
        }

        PanelToolTip {
          visible: swatchMouse.containsMouse
          text: root.catalog.t(swatch.modelData.key)
          fontFamily: root.fontFamily
        }
      }
    }
  }

  Row {
    id: customRow
    visible: root.custom
    width: parent.width
    spacing: Style.spacing.md
    enabled: root.interactive
    opacity: root.interactive ? 1.0 : 0.45

    readonly property real rowHeight: Math.max(Style.spacing.controlHeight, colorInput.implicitHeight, applyButton.implicitHeight)

    TextField {
      id: colorInput
      width: parent.width - applyButton.implicitWidth - parent.spacing
      height: customRow.rowHeight
      verticalPadding: Style.space(4)
      foreground: root.foreground
      font.family: root.fontFamily
      enabled: root.custom && root.interactive
      placeholderText: root.catalog.t("colorHint")
      maximumLength: 7
      validator: RegularExpressionValidator { regularExpression: /#?[0-9a-fA-F]{6}/ }
      onAccepted: {
        if (root.active && colorInput.acceptableInput && !root.busy)
          root.applyRequested(colorInput.text)
      }
      Keys.onEscapePressed: function(event) {
        colorInput.focus = false
        root.escapePressed()
        event.accepted = true
      }
    }

    Button {
      id: applyButton
      height: customRow.rowHeight
      text: root.catalog.t("applyColor")
      foreground: root.foreground
      fontFamily: root.fontFamily
      fontSize: Style.font.bodySmall
      bordered: true
      enabled: root.active && root.interactive && colorInput.acceptableInput && !root.busy
      opacity: enabled ? 1.0 : 0.45
      onClicked: root.applyRequested(colorInput.text)
    }
  }
}
