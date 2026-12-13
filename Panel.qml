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

  // A multi-finger drag and a swipe of the same finger count cannot coexist:
  // libinput gives the contact to the drag. omarchy-gestures-apply drops the drag
  // and says so in the generated file; surface it here too, so the setting
  // does not look like it silently did nothing.
  readonly property bool dragShadowed: {
    var mode = get("drag")
    if (mode === "off") return false
    if (!gesturesOn) return true  // Omarchy's defaults hold three and four fingers
    var fingers = mode === "threefinger" ? 3 : 4
    var keys = Model.slotKeys(fingers)
    for (var i = 0; i < keys.length; i++) {
      if (get(keys[i]) !== "none") return true
    }
    if (get("g" + fingers + "ModKey") !== "none"
        && (get("g" + fingers + "ModLeft") !== "none" || get("g" + fingers + "ModRight") !== "none")) return true
    return false
  }

  // The workspace-swipe tuning only means anything while some gesture is
  // actually mapped to "workspace", so the section hides rather than offering
  // settings that change nothing.
  readonly property bool workspaceSwipeMapped: {
    if (!gesturesOn) return false
    var fingerCounts = [2, 3, 4]
    for (var f = 0; f < fingerCounts.length; f++) {
      var keys = Model.slotKeys(fingerCounts[f])
      for (var i = 0; i < keys.length; i++) {
        if (get(keys[i]) === "workspace") return true
      }
    }
    return false
  }

  // Under clickfinger the middle button is a three-finger click, so binding it
  // buys press-and-drag window handling — at the cost of applications never
  // seeing a middle click again. Say which half of that trade is in effect.
  readonly property string middleButtonNote: {
    var v = get("middleButton")
    var what = v === "resize" ? "Three-finger click and drag resizes the window."
             : v === "move"   ? "Three-finger click and drag moves the window."
             : v === "ignore" ? "Three-finger click does nothing."
             : "Three-finger click takes a screenshot."
    return what + " Applications no longer get a middle click from the touchpad"
      + " (a mouse's middle button is unaffected)."
  }

  // The tab-swipe distance only matters while a swipe switches tabs.
  readonly property bool tabSwipeMapped: {
    if (!gesturesOn) return false
    var fingerCounts = [3, 4]
    for (var f = 0; f < fingerCounts.length; f++) {
      var keys = Model.slotKeys(fingerCounts[f])
      for (var i = 0; i < 4; i++) {
        var v = get(keys[i])
        if (v === "tab_prev" || v === "tab_next") return true
      }
    }
    return false
  }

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

  // The panel edits whole axes, pinch included. Hyprland's combined directions
  // (`horizontal`, `vertical`, `pinch`) shadow their halves, and only the
  // combined form animates continuously under your fingers — so offering the
  // halves separately would invite a mapping that cannot exist. The
  // per-direction keys stay editable from the plugin's settings schema for
  // anyone who wants an asymmetric map.
  readonly property var axisSlots: ({ horizontal: [0, 1], vertical: [2, 3], pinch: [4, 5] })

  function saveAxis(fingers, axis, value) {
    var keys = Model.slotKeys(fingers)
    var slots = axisSlots[axis]
    var patch = {}
    patch[keys[slots[0]]] = value
    patch[keys[slots[1]]] = value
    save(patch)
  }

  function axisValue(fingers, axis) {
    return get(Model.slotKeys(fingers)[axisSlots[axis][0]])
  }

  function apply() {
    if (applyProc.running) { applyDebounce.restart(); return }
    applyProc.command = Model.commandFor(root.scriptPath, root.get)
    applyProc.running = true
  }

  // The Apply button: write the config from the saved settings and always
  // reload Hyprland, so it also refreshes after an outside edit. Its state is
  // "", "applying", "applied" or "error".
  property string applyState: ""

  function applyNow() {
    if (manualApplyProc.running) return
    applyDebounce.stop()
    root.applyState = "applying"
    manualApplyProc.command = Model.commandFor(root.scriptPath, root.get, ["--reload"])
    manualApplyProc.running = true
  }

  Process {
    id: manualApplyProc
    onExited: function(exitCode) {
      root.applyState = exitCode === 0 ? "applied" : "error"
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
  onSettingsChanged: applyDebounce.restart()

  // A fresh install, or a generated file removed by something else, heals
  // itself without the user ever opening the panel.
  Component.onCompleted: applyDebounce.restart()

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰠡"
    tooltipText: Model.summary(root.get)
    // Left click opens the panel. Right click does nothing, so a stray click
    // never switches gestures off.
    onPressed: function(b) {
      if (b !== Qt.RightButton) root.toggle()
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
            implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, applyButton.implicitHeight)

            Text {
              id: heroIcon
              text: "󰠡"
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
              anchors.right: applyButton.left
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
                text: Model.summary(root.get).toUpperCase()
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                font.letterSpacing: 1.2
                elide: Text.ElideRight
                width: parent.width
              }
            }

            Button {
              id: applyButton
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: root.applyState === "applying" ? "Applying…"
                  : root.applyState === "applied" ? "Applied"
                  : "Apply"
              tooltipText: "Write these settings and reload Hyprland"
              bordered: true
              enabled: root.applyState !== "applying"
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.applyNow()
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

          Toggle {
            width: parent.width
            label: "Use Omarchy Gestures"
            description: "Off hands gestures back to Omarchy's defaults."
            checked: root.gesturesOn
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.save({ enabled: !root.gesturesOn })
          }

          Text {
            visible: !root.gesturesOn
            width: parent.width
            text: "Omarchy's default gestures are in use. Turn on Use Omarchy Gestures to use the map below instead."
            color: root.dim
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

          // Two fingers get pinch only. Their swipes are scroll, and a gesture
          // bound there would take scrolling away from every application.
          Column {
            width: parent.width
            spacing: Style.space(10)
            opacity: root.gesturesOn ? 1.0 : 0.45

            Behavior on opacity { NumberAnimation { duration: 160 } }

            PanelSectionHeader {
              text: "TWO FINGERS"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            SettingDropdown {
              width: (parent.width - Style.space(18)) / 2
              label: "Pinch"
              actionOptions: Model.PINCH_ACTIONS
              boundValue: root.axisValue(2, "pinch")
              onPicked: function(v) { root.saveAxis(2, "pinch", v) }
            }

            Text {
              visible: root.axisValue(2, "pinch") !== "none"
              width: parent.width
              text: "While this is mapped, the compositor takes the two-finger pinch before applications see it — browsers and image viewers lose their own pinch-to-zoom."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }

          PanelSeparator { foreground: root.foreground }

          // ---------- Workspace swipe ----------
          Column {
            width: parent.width
            spacing: Style.space(10)
            visible: root.workspaceSwipeMapped

            PanelSectionHeader {
              text: "WORKSPACE SWIPE"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            SettingDropdown {
              width: (parent.width - Style.space(18)) / 2
              label: "Reaches"
              actionOptions: Model.SWIPE_RANGES
              boundValue: root.get("swipeRange")
              onPicked: function(v) { root.save({ swipeRange: v }) }
            }

            Toggle {
              width: parent.width
              label: "Keep Swiping Without Lifting"
              description: "Cross several workspaces in one motion instead of one per swipe."
              checked: root.get("swipeForever") === true
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.save({ swipeForever: root.get("swipeForever") !== true })
            }
          }

          PanelSeparator {
            foreground: root.foreground
            visible: root.workspaceSwipeMapped
          }

          // ---------- Tab swipe ----------
          Column {
            width: parent.width
            spacing: Style.space(10)
            visible: root.tabSwipeMapped

            PanelSectionHeader {
              text: "TAB SWIPE"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            SettingDropdown {
              width: (parent.width - Style.space(18)) / 2
              label: "Distance Per Tab"
              actionOptions: Model.TAB_DISTANCES
              boundValue: root.get("tabDistance")
              onPicked: function(v) { root.save({ tabDistance: v }) }
            }

            Text {
              width: parent.width
              text: "Sends Ctrl+PageUp / Ctrl+PageDown to the focused window. Keep swiping to cross several tabs; with previous and next on opposite directions, reversing walks back."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }

          PanelSeparator {
            foreground: root.foreground
            visible: root.tabSwipeMapped
          }

          // ---------- Touchpad behaviour ----------
          Column {
            width: parent.width
            spacing: Style.space(10)

            PanelSectionHeader {
              text: "TOUCHPAD"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Row {
              width: parent.width
              spacing: Style.space(18)

              SettingDropdown {
                width: (parent.width - parent.spacing) / 2
                label: "Middle Click"
                actionOptions: Model.MIDDLE_BUTTONS
                boundValue: root.get("middleButton")
                onPicked: function(v) { root.save({ middleButton: v }) }
              }

              SettingDropdown {
                width: (parent.width - parent.spacing) / 2
                label: "Multi-Finger Drag"
                actionOptions: Model.DRAG_MODES
                boundValue: root.get("drag")
                onPicked: function(v) { root.save({ drag: v }) }
              }
            }

            Text {
              width: parent.width
              text: "Natural scrolling and the click method are in OmaControl or ~/.config/hypr/input.lua."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
            Text {
              visible: root.get("middleButton") !== "none"
              width: parent.width
              text: root.middleButtonNote
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }

            Text {
              visible: root.dragShadowed
              width: parent.width
              text: root.gesturesOn
                ? "Drag stays off while swipes of the same finger count are mapped — libinput can only give those fingers to one of the two."
                : "Drag stays off while Omarchy's default gestures hold three and four fingers."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }
        }
      }
    }
  }

  // One finger count: four swipe directions plus pinch.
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

    // One dropdown per direction: Omarchy's own map puts different actions on
    // up and down. Matching halves of a follow-your-fingers action are joined
    // into one continuous gesture by omarchy-gestures-apply.
    Repeater {
      model: [
        { label: "Swipe ←", slot: 0 },
        { label: "Swipe →", slot: 1 },
        { label: "Swipe ↑", slot: 2 },
        { label: "Swipe ↓", slot: 3 }
      ]

      delegate: SettingDropdown {
        required property var modelData
        width: fingerColumn.width
        label: modelData.label
        boundValue: root.get(Model.slotKeys(fingerColumn.fingers)[modelData.slot])
        onPicked: function(v) {
          var patch = {}
          patch[Model.slotKeys(fingerColumn.fingers)[modelData.slot]] = v
          root.save(patch)
        }
      }
    }

    SettingDropdown {
      width: fingerColumn.width
      label: "Pinch"
      actionOptions: Model.PINCH_ACTIONS
      boundValue: root.axisValue(fingerColumn.fingers, "pinch")
      onPicked: function(v) { root.saveAxis(fingerColumn.fingers, "pinch", v) }
    }

    // Swipes with a key held: pick the key, then what left and right do
    // while it is down. Hyprland keeps these apart from the plain swipes.
    SettingDropdown {
      width: fingerColumn.width
      label: "Key"
      actionOptions: Model.MOD_KEYS
      boundValue: root.get("g" + fingerColumn.fingers + "ModKey")
      onPicked: function(v) {
        var patch = {}
        patch["g" + fingerColumn.fingers + "ModKey"] = v
        root.save(patch)
      }
    }

    Repeater {
      model: [
        { arrow: "←", key: "ModLeft" },
        { arrow: "→", key: "ModRight" }
      ]

      delegate: SettingDropdown {
        required property var modelData
        readonly property string modKey: root.get("g" + fingerColumn.fingers + "ModKey")
        visible: modKey !== "none"
        width: fingerColumn.width
        label: Model.modKeyLabel(modKey) + " + Swipe " + modelData.arrow
        boundValue: root.get("g" + fingerColumn.fingers + modelData.key)
        onPicked: function(v) {
          var patch = {}
          patch["g" + fingerColumn.fingers + modelData.key] = v
          root.save(patch)
        }
      }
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
