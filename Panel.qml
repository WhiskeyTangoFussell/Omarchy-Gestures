import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Omarchy Gestures — bar button plus a gesture-mapping popup.
//
// The panel never writes Lua. It persists the mapping into its inline
// shell.json entry and shells out to omarchy-gestures-apply, which writes it where
// Omarchy expects your gestures: a marked block in ~/.config/hypr/input.lua,
// with omarchy_default_gestures = false in hyprland.lua while it is on.
Panel {
  id: root
  moduleName: "io.github.whiskeytangofussell.omarchy-gestures"
  ipcTarget: "io.github.whiskeytangofussell.omarchy-gestures"

  readonly property string scriptPath: Qt.resolvedUrl("omarchy-gestures-apply").toString().replace("file://", "")

  readonly property bool gesturesOn: get("enabled") === true
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // The workspace-swipe tuning only means anything while some gesture is
  // actually mapped to "workspace", so the section hides rather than offering
  // settings that change nothing.
  readonly property bool workspaceSwipeMapped: {
    if (!gesturesOn) return false
    var fingerCounts = [3, 4]
    for (var f = 0; f < fingerCounts.length; f++) {
      var n = fingerCounts[f]
      var keys = Model.slotKeys(n)
      for (var i = 0; i < keys.length; i++) {
        if (get(keys[i]) === "workspace") return true
      }
      if (Model.modValues(get, n).indexOf("workspace") >= 0) return true
    }
    return false
  }

  // The Window To Workspace direction only matters while a swipe uses it.
  readonly property bool windowMoveMapped: {
    if (!gesturesOn) return false
    var fingerCounts = [3, 4]
    for (var f = 0; f < fingerCounts.length; f++) {
      var values = Model.slotKeys(fingerCounts[f]).map(function (k) { return get(k) })
        .concat(Model.modValues(get, fingerCounts[f]))
      if (values.indexOf("move_to_workspace") >= 0) return true
    }
    return false
  }

  // The tab-swipe distance only matters while a swipe switches tabs.
  readonly property bool tabSwipeMapped: {
    if (!gesturesOn) return false
    var fingerCounts = [3, 4]
    for (var f = 0; f < fingerCounts.length; f++) {
      var values = Model.slotKeys(fingerCounts[f]).map(function (k) { return get(k) })
        .concat(Model.modValues(get, fingerCounts[f]))
      for (var i = 0; i < values.length; i++) {
        if (values[i] === "tab_prev" || values[i] === "tab_next") return true
      }
    }
    return false
  }

  // Whether the Settings section is open: open at first, then kept as you
  // leave it while the shell runs.
  property bool settingsOpen: true

  property bool dropdownOwnsKeys: false

  // Effective value for a settings key: whatever the shell persisted, else the
  // plugin's own default. Every read goes through here so an unsaved key never
  // reads as "none" and silently unmaps a gesture.
  function get(key) { return root.setting(key, Model.defaultFor(key)) }

  // Persist into the inline shell.json entry, then regenerate the Lua. The
  // regeneration is debounced so walking a dropdown with the keyboard does not
  // fire a hyprctl reload per hovered row.
  function save(patch) {
    root.settings = Object.assign({}, root.settings, patch)
    if (root.bar && root.bar.shell) root.bar.shell.updateEntryInline(root.moduleName, root.settings)
    applyDebounce.restart()
  }

  // Only a widget on the real bar writes config. A preview (omarchy agent look
  // plugin) has no bar or shell, and applying there would write its default
  // settings over the user's gestures.
  readonly property bool live: !!(root.bar && root.bar.shell)

  function apply() {
    if (!root.live) return
    if (applyProc.running) { applyDebounce.restart(); return }
    applyProc.command = Model.commandFor(root.scriptPath, root.get)
    applyProc.running = true
  }

  // The Apply button: write the config from the saved settings and always
  // reload Hyprland, so it also refreshes after an outside edit. Its state is
  // "", "applying", "applied" or "error".
  property string applyState: ""

  // Says how a right-click apply went, since the panel is usually closed.
  function notify(ok) {
    notifyProc.command = ok
      ? ["omarchy-notification-send", "-g", "󰝃", "-t", "2500", "--transient",
         "Omarchy Gestures", "Gestures applied and Hyprland reloaded"]
      : ["omarchy-notification-send", "-g", "󰝃", "-u", "critical",
         "Omarchy Gestures", "Hyprland reported a config error. Run hyprctl configerrors to see it."]
    notifyProc.running = true
  }

  Process { id: notifyProc }

  function applyNow() {
    if (!root.live || manualApplyProc.running) return
    applyDebounce.stop()
    root.applyState = "applying"
    manualApplyProc.command = Model.commandFor(root.scriptPath, root.get, ["--reload"])
    manualApplyProc.running = true
  }

  Process {
    id: manualApplyProc
    onExited: function(exitCode) {
      root.applyState = exitCode === 0 ? "applied" : "error"
      root.notify(exitCode === 0)
      if (exitCode === 0) applyStateReset.restart()
    }
  }

  Timer {
    id: applyStateReset
    interval: 2000
    onTriggered: if (root.applyState === "applied") root.applyState = ""
  }

  Timer {
    id: applyDebounce
    interval: 350
    onTriggered: root.apply()
  }

  // omarchy-gestures-apply reloads Hyprland itself, and only when a file changed.
  Process { id: applyProc }

  // Regenerate whenever the persisted settings change, including the moment
  // the shell first hands them over: a freshly enabled widget starts with an
  // empty object, so applying only at Component.onCompleted would write the
  // defaults and never revisit them. The debounce collapses the burst.
  onSettingsChanged: {
    // Settings from before the Shift and Ctrl rows move to them once.
    var moved = root.live ? Model.migrated(root.settings) : null
    if (moved) {
      root.settings = moved
      root.bar.shell.updateEntryInline(root.moduleName, moved)
      return
    }
    applyDebounce.restart()
  }

  // A fresh install, or a generated file removed by something else, heals
  // itself without the user ever opening the panel.
  Component.onCompleted: applyDebounce.restart()

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰝃"
    tooltipText: "Omarchy Gestures\nLeft Click to Open, Right Click to Reload"
    // Left click opens the panel. Right click writes the settings again and
    // reloads Hyprland, with a notification saying how it went.
    onPressed: function(b) {
      if (b === Qt.RightButton) root.applyNow()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(460))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: root.dropdownOwnsKeys
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      // The card height is capped to what fits on screen, and this panel is
      // taller than a small laptop display once both finger columns and the
      // touchpad section are open — without this the bottom rows were simply
      // cut off rather than reachable.
      Flickable {
        id: scroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
          id: column
          width: scroll.width
          spacing: Style.space(14)

          // ---------- Hero ----------
          Item {
            width: parent.width
            implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroSwitch.implicitHeight)

            Text {
              id: heroIcon
              text: "󰝃"
              color: root.gesturesOn ? root.foreground : root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.display
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter

              Behavior on color { ColorAnimation { duration: 200 } }
            }

            Column {
              id: heroLabels
              anchors.left: heroIcon.right
              anchors.leftMargin: Style.space(14)
              anchors.right: heroSwitch.left
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)

              // The name, with the version and target Omarchy faded beside it.
              Row {
                width: parent.width
                spacing: Style.space(8)

                Text {
                  id: heroName
                  textFormat: Text.PlainText
                  text: "Omarchy Gestures"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.title
                  font.bold: true
                  elide: Text.ElideRight
                  width: Math.min(implicitWidth, parent.width - heroVersion.implicitWidth - parent.spacing)
                }

                Text {
                  id: heroVersion
                  anchors.baseline: heroName.baseline
                  textFormat: Text.PlainText
                  text: "v" + Model.VERSION + " (Omarchy " + Model.OMARCHY_TARGET + ")"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }

              Text {
                textFormat: Text.PlainText
                text: "Touchpad Gestures with Modifier Support"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
                width: parent.width
              }
            }

            ToggleSwitch {
              id: heroSwitch
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              checked: root.gesturesOn
              foreground: root.foreground
              onToggled: root.save({ enabled: !root.gesturesOn })
            }
          }

          PanelSeparator { foreground: root.foreground }

          Text {
            visible: root.applyState === "error"
            width: parent.width
            text: "Hyprland reported a config error after applying. Run hyprctl configerrors in a terminal to see it."
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          // ---------- Swipes, one column per finger count ----------
          Row {
            width: parent.width
            spacing: Style.space(18)
            opacity: root.gesturesOn ? 1.0 : 0.45

            Behavior on opacity { NumberAnimation { duration: 160 } }

            FingerColumn {
              width: (parent.width - parent.spacing) / 2
              fingers: 3
              title: "THREE FINGERS"
            }

            FingerColumn {
              width: (parent.width - parent.spacing) / 2
              fingers: 4
              title: "FOUR FINGERS"
            }
          }

          // ---------- Settings (collapsible) ----------
          PanelSeparator { foreground: root.foreground }

          SectionToggle {
            width: parent.width
            text: "SETTINGS"
            expanded: root.settingsOpen
            onToggled: root.settingsOpen = !root.settingsOpen
          }

          Column {
            width: parent.width
            spacing: Style.space(10)
            visible: root.settingsOpen

            SettingRow {
              width: parent.width
              label: "Scrolling Motion"
              description: "Natural moves the content with your fingers, like a phone. Inverted moves it the opposite way, like a mouse wheel."
              options: Model.MOTIONS
              value: root.get("naturalScroll") === true ? "natural" : "inverted"
              onPicked: function(v) { root.save({ naturalScroll: v === "natural" }) }
            }

            SettingRow {
              width: parent.width
              label: "Swiping Motion"
              description: "Natural moves workspaces with your fingers: swiping left brings in the next one. Inverted goes to the previous one. Window To Workspace has its own setting."
              options: Model.MOTIONS
              value: root.get("naturalSwipe") === true ? "natural" : "inverted"
              onPicked: function(v) { root.save({ naturalSwipe: v === "natural" }) }
            }

            // Slide Workspaces (Live): how far it reaches and whether it keeps
            // going, in one box. Shown only while some swipe uses it.
            BorderSurface {
              visible: root.workspaceSwipeMapped
              width: parent.width
              implicitHeight: slideContent.implicitHeight + Style.spacing.huge
              radius: Style.cornerRadius
              color: Style.controlFill(false, false, root.foreground, Commons.Color.accent)
              borderSpec: Border.controlSpec("normal", root.foreground, Commons.Color.accent)

              Column {
                id: slideContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: parent.borderLeft + Style.spacing.rowPaddingX
                anchors.rightMargin: parent.borderRight + Style.spacing.rowPaddingX
                spacing: Style.space(8)

                Text {
                  textFormat: Text.PlainText
                  text: "Slide Workspaces"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.subtitle
                  font.bold: true
                }

                Item {
                  width: parent.width
                  height: Math.max(reachLabel.implicitHeight, reachChoice.height)

                  Text {
                    id: reachLabel
                    anchors.left: parent.left
                    anchors.right: reachChoice.left
                    anchors.rightMargin: Style.spacing.rowPaddingX
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: "Which Workspaces It Reaches"
                    color: Qt.darker(root.foreground, 1.5)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    wrapMode: Text.WordWrap
                  }

                  SettingDropdown {
                    id: reachChoice
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(180)
                    showLabel: false
                    actionOptions: Model.SWIPE_RANGES
                    boundValue: root.get("swipeRange")
                    onPicked: function(v) { root.save({ swipeRange: v }) }
                  }
                }

                Item {
                  width: parent.width
                  height: Math.max(distanceLabel.implicitHeight, distanceChoice.height)

                  Text {
                    id: distanceLabel
                    anchors.left: parent.left
                    anchors.right: distanceChoice.left
                    anchors.rightMargin: Style.spacing.rowPaddingX
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: "Swipe Distance"
                    color: Qt.darker(root.foreground, 1.5)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    wrapMode: Text.WordWrap
                  }

                  SettingDropdown {
                    id: distanceChoice
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(180)
                    showLabel: false
                    actionOptions: Model.SLIDE_DISTANCES
                    boundValue: root.get("slideDistance")
                    onPicked: function(v) { root.save({ slideDistance: v }) }
                  }
                }

                Item {
                  width: parent.width
                  height: Math.max(keepLabel.implicitHeight, keepSwitch.implicitHeight)

                  Text {
                    id: keepLabel
                    anchors.left: parent.left
                    anchors.right: keepSwitch.left
                    anchors.rightMargin: Style.spacing.rowPaddingX
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: "Keep Going Without Lifting"
                    color: Qt.darker(root.foreground, 1.5)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    wrapMode: Text.WordWrap
                  }

                  ToggleSwitch {
                    id: keepSwitch
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    checked: root.get("swipeForever") === true
                    foreground: root.foreground
                    onToggled: root.save({ swipeForever: root.get("swipeForever") !== true })
                  }
                }
              }
            }

            // Shown only while some swipe uses Window To Workspace.
            SettingRow {
              visible: root.windowMoveMapped
              width: parent.width
              label: "Window To Workspace"
              description: "Natural sends the window the way you push it: swiping left moves it to the next workspace. Inverted moves it to the previous one."
              options: Model.MOTIONS
              value: root.get("windowMoveDirection")
              onPicked: function(v) { root.save({ windowMoveDirection: v }) }
            }

            // Shown only while a swipe switches tabs.
            SettingRow {
              visible: root.tabSwipeMapped
              width: parent.width
              label: "Tab Swipe Distance"
              description: "How far to swipe for each tab with Switch Tabs, Previous Tab or Next Tab. Keep swiping to cross several; reversing walks back."
              options: Model.TAB_DISTANCES
              value: root.get("tabDistance")
              onPicked: function(v) { root.save({ tabDistance: v }) }
            }
          }
        }
      }
    }
  }

  // A setting laid out like the toggles: bold label and description on the
  // left, a dropdown on the right.
  component SettingRow: BorderSurface {
    id: settingRow

    property string label: ""
    property string description: ""
    property var options: []
    property string value: ""
    signal picked(string value)

    implicitHeight: Math.max(54, settingContent.implicitHeight + Style.spacing.huge)
    radius: Style.cornerRadius
    color: Style.controlFill(false, false, root.foreground, Commons.Color.accent)
    borderSpec: Border.controlSpec("normal", root.foreground, Commons.Color.accent)

    Row {
      id: settingContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: settingRow.borderLeft + Style.spacing.rowPaddingX
      anchors.rightMargin: settingRow.borderRight + Style.spacing.rowPaddingX
      spacing: Style.spacing.rowPaddingX

      Column {
        width: parent.width - settingChoice.width - parent.spacing
        spacing: Style.spacing.xs
        anchors.verticalCenter: parent.verticalCenter

        Text {
          textFormat: Text.PlainText
          text: settingRow.label
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.subtitle
          font.bold: true
          elide: Text.ElideRight
          width: parent.width
        }

        Text {
          textFormat: Text.PlainText
          visible: settingRow.description !== ""
          text: settingRow.description
          color: Qt.darker(root.foreground, 1.5)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          width: parent.width
        }
      }

      SettingDropdown {
        id: settingChoice
        width: Style.space(130)
        anchors.verticalCenter: parent.verticalCenter
        showLabel: false
        actionOptions: settingRow.options
        boundValue: settingRow.value
        onPicked: function(v) { settingRow.picked(v) }
      }
    }
  }

  // One finger count: its plain swipes, then its Shift and Ctrl swipes.
  component FingerColumn: Column {
    id: fingerColumn

    required property int fingers
    required property string title

    spacing: Style.space(10)

    PanelSectionHeader {
      text: fingerColumn.title
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    // One dropdown per axis (left/right, up/down) whose choice covers both
    // directions, or two when split. Matching halves of a follow-your-fingers
    // action are joined into one continuous gesture by omarchy-gestures-apply.
    Repeater {
      model: Model.AXES

      delegate: AxisPicker {
        width: fingerColumn.width
        prefix: "g" + fingerColumn.fingers
      }
    }

    // Then the same swipes with Shift held, then with Ctrl held, each group
    // set apart by extra space. Hyprland keeps them apart from the plain
    // swipes, so all of them work at once.
    Repeater {
      model: Model.MODIFIERS

      delegate: Column {
        id: modRows

        required property var modelData

        width: fingerColumn.width
        topPadding: Style.space(18)
        spacing: Style.space(10)

        Repeater {
          model: Model.AXES

          delegate: AxisPicker {
            width: modRows.width
            prefix: "g" + fingerColumn.fingers + modRows.modelData.name
            labelPrefix: modRows.modelData.label + " + "
          }
        }
      }
    }
  }

  // A dropdown's label, with an optional faded link at the right end of the
  // row (Split, Merge).
  component AxisLabel: Item {
    id: axisLabel

    property string text: ""
    property string linkText: ""
    signal linkClicked()

    width: parent ? parent.width : implicitWidth
    implicitHeight: Math.max(labelText.implicitHeight, linkLabel.implicitHeight)

    Text {
      id: labelText
      anchors.left: parent.left
      anchors.right: linkLabel.visible ? linkLabel.left : parent.right
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: axisLabel.text
      color: Qt.darker(root.foreground, 1.4)
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
      elide: Text.ElideRight
    }

    Text {
      id: linkLabel
      visible: axisLabel.linkText !== ""
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: axisLabel.linkText
      color: linkArea.containsMouse ? Qt.darker(root.foreground, 1.4) : root.dim
      opacity: linkArea.containsMouse ? 1.0 : 0.7
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.underline: linkArea.containsMouse

      MouseArea {
        id: linkArea
        anchors.fill: parent
        anchors.margins: -Style.space(4)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: axisLabel.linkClicked()
      }
    }
  }

  // One axis (left/right or up/down) of swipes: one dropdown whose choice
  // covers both directions, or two when split.
  component AxisPicker: Column {
    id: axisColumn

    // Settings key prefix ("g3", or "g3Shift" for a key-held row), the axis
    // (an entry of Model.AXES), and text put before each label ("Shift + ").
    required property string prefix
    required property var modelData
    property string labelPrefix: ""
    readonly property string firstKey: prefix + modelData.first
    readonly property string secondKey: prefix + modelData.second
    readonly property string splitKey: prefix + modelData.axis + "Split"
    readonly property string joined: Model.pairValue(root.get(firstKey), root.get(secondKey))
    readonly property bool isSplit: root.get(splitKey) === true || joined === ""

    spacing: Style.space(10)

    // Joined: one choice for both directions, with Split at the right of its label.
    Column {
      visible: !axisColumn.isSplit
      width: parent.width
      spacing: Style.spacing.labelGap

      AxisLabel {
        text: axisColumn.labelPrefix + axisColumn.modelData.label
        linkText: "Split"
        onLinkClicked: {
          var patch = {}
          patch[axisColumn.splitKey] = true
          root.save(patch)
        }
      }

      SettingDropdown {
        width: parent.width
        showLabel: false
        actionOptions: Model.PAIR_ACTIONS
        boundValue: axisColumn.joined
        onPicked: function(v) { root.save(Model.pairPatch(axisColumn.firstKey, axisColumn.secondKey, v)) }
      }
    }

    // Split: one choice per direction, with Merge at the right of the first label.
    Repeater {
      model: axisColumn.isSplit ? [0, 1] : []

      delegate: Column {
        id: halfColumn

        required property int modelData
        readonly property string key: modelData === 0 ? axisColumn.firstKey : axisColumn.secondKey

        width: axisColumn.width
        spacing: Style.spacing.labelGap

        AxisLabel {
          text: axisColumn.labelPrefix + "Swipe " + axisColumn.modelData.arrows[halfColumn.modelData]
          linkText: halfColumn.modelData === 0 ? "Merge" : ""
          onLinkClicked: {
            var patch = Model.pairPatch(axisColumn.firstKey, axisColumn.secondKey,
                                        Model.joinValue(root.get(axisColumn.firstKey)))
            patch[axisColumn.splitKey] = false
            root.save(patch)
          }
        }

        SettingDropdown {
          width: parent.width
          showLabel: false
          boundValue: root.get(halfColumn.key)
          onPicked: function(v) {
            var patch = {}
            patch[halfColumn.key] = v
            root.save(patch)
          }
        }
      }
    }
  }

  // A section header that opens and closes the section below it, with the
  // same chevrons the Bluetooth panel uses for its expandable groups.
  component SectionToggle: Item {
    id: sectionToggle

    property string text: ""
    property bool expanded: false
    signal toggled()

    implicitHeight: sectionLabel.implicitHeight + Style.space(4)

    PanelSectionHeader {
      id: sectionLabel
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: sectionToggle.text
      foreground: sectionArea.containsMouse ? Qt.lighter(root.foreground, 1.2) : root.foreground
      fontFamily: root.fontFamily
    }

    Text {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: sectionToggle.expanded ? "⌄" : "›"
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
    }

    MouseArea {
      id: sectionArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: sectionToggle.toggled()
    }
  }

  // Dropdown that reports its popup state, so the panel's key catcher stops
  // competing for j/k while a list is open.
  //
  // `value` is driven from `boundValue` through a handler rather than bound
  // straight to it: Dropdown assigns to its own `value` when a row is chosen,
  // which would destroy a declarative binding and leave the control deaf to
  // any later change made elsewhere, such as the settings schema.
  component SettingDropdown: Dropdown {
    property string boundValue: ""
    property var actionOptions: Model.ACTIONS

    signal picked(string value)

    options: actionOptions
    value: boundValue

    onBoundValueChanged: if (value !== boundValue) value = boundValue
    onChanged: function(v) { picked(v) }
    onPopupOpenChanged: root.dropdownOwnsKeys = popupOpen
  }
}
