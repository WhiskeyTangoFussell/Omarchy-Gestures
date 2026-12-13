.pragma library

// Shared, UI-free logic for Omarchy Gestures.
//
// Panel.qml owns pixels; this file owns the action catalogue, the defaults and
// the command handed to omarchy-gestures-apply. The script stays the only thing that
// writes Lua, so the panel and the CLI cannot disagree about what a gesture
// means.

// Every action the panel offers, in menu order. `value` is the token
// omarchy-gestures-apply understands; `label` is what a person reads.
//
// Steps fire once per swipe and go back on left, up and pinch-in, forward on
// right, down and pinch-out; they are what Omarchy's own gestures use.
// "(live)" actions are native Hyprland gestures that animate continuously
// under your fingers. Switch workspace and Window to workspace go to the
// previous one on left / up and the next one on right / down.
var ACTIONS = [
  { value: "none",              label: "Nothing" },
  { value: "workspace_step",    label: "Switch Workspace" },
  { value: "move_to_workspace", label: "Window To Workspace" },
  { value: "workspace",         label: "Slide Workspaces (Live)" },
  { value: "tab_prev",          label: "Previous Tab" },
  { value: "tab_next",          label: "Next Tab" },
  { value: "console",           label: "Quake Console" },
  { value: "special",           label: "Scratchpad" },
  { value: "menu",              label: "Omarchy Menu" },
  { value: "fullscreen",        label: "Fullscreen" },
  { value: "maximize",          label: "Maximize" },
  { value: "float",             label: "Float / Tile" },
  { value: "move_window",       label: "Move Window (Live)" },
  { value: "resize_window",     label: "Resize Window (Live)" },
  { value: "close_window",      label: "Close Window" },
  { value: "zoom",              label: "Zoom Screen" }
]

// Pinch carries a scale, not a distance, so tab switching is swipe-only.
var PINCH_ACTIONS = ACTIONS.filter(function (a) { return a.value !== "tab_prev" && a.value !== "tab_next" })

// How far a swipe travels per tab when switching tabs.
var TAB_DISTANCES = [
  { value: "short",  label: "Short" },
  { value: "medium", label: "Medium" },
  { value: "long",   label: "Long" }
]

// Shown beside the name in the panel. Keep in step with manifest.json's
// "version": a plugin's QML cannot read its manifest.
var VERSION = "2.0.1"

// The Omarchy release this version is written and tested against, shown
// beside the version. Update it when retesting on a newer Omarchy.
var OMARCHY_TARGET = "4.6.1"

// The key held for a key-modified swipe.
var MOD_KEYS = [
  { value: "none",  label: "None" },
  { value: "shift", label: "Shift" },
  { value: "ctrl",  label: "Ctrl" },
  { value: "alt",   label: "Alt" }
]

function modKeyLabel(value) {
  for (var i = 0; i < MOD_KEYS.length; i++) {
    if (MOD_KEYS[i].value === value) return MOD_KEYS[i].label
  }
  return "Key"
}

var DRAG_MODES = [
  { value: "off",         label: "Off" },
  { value: "threefinger", label: "Three Fingers" },
  { value: "fourfinger",  label: "Four Fingers" }
]

// How far a continuous workspace slide travels. Hyprland's default walks only
// the workspaces that already exist and wraps at the end; "numbered" targets
// by workspace number instead.
var SWIPE_RANGES = [
  { value: "numbered", label: "Every Workspace" },
  { value: "existing", label: "Only Open Ones" }
]

// What the touchpad's middle button (a three-finger click under clickfinger)
// does. The bind is limited to touchpads, so a mouse's middle button is never
// affected.
var MIDDLE_BUTTONS = [
  { value: "none",       label: "Middle Click (Normal)" },
  { value: "ignore",     label: "Ignore" },
  { value: "move",       label: "Hold & Drag To Move" },
  { value: "resize",     label: "Hold & Drag To Resize" },
  { value: "screenshot", label: "Screenshot Region" }
]

// Mirrors manifest.json's barWidget.defaults and the DEFAULTS block in
// omarchy-gestures-apply.
//
// Repeated here on purpose: the shell hands a freshly enabled widget an empty
// settings object, so reading the manifest alone would generate an empty
// gesture file on first run and only come good once the user touched
// something. Going through defaultFor() means the first write is already the
// intended mapping.
var DEFAULTS = {
  enabled: true,
  drag: "off",
  middleButton: "none",
  swipeRange: "numbered",
  swipeForever: false,
  tabDistance: "medium",

  // These reproduce Omarchy 4.6.1's own gestures, so turning Omarchy Gestures on
  // changes nothing until you change something.
  //
  // Two fingers stay unmapped: their swipes are scroll and their pinch is
  // applications' zoom.
  g2PinchIn: "none",
  g2PinchOut: "none",

  g3Left: "workspace_step",
  g3Right: "workspace_step",
  g3Up: "console",
  g3Down: "menu",
  g3PinchIn: "none",
  g3PinchOut: "none",

  g4Left: "move_to_workspace",
  g4Right: "move_to_workspace",
  g4Up: "none",
  g4Down: "fullscreen",
  g4PinchIn: "none",
  g4PinchOut: "none",

  // Swipes with a key held, left and right only. Shift + four fingers moves
  // the focused window to the previous / next workspace, beside the plain
  // four-finger swipe that switches workspace.
  g3ModKey: "none",
  g3ModLeft: "none",
  g3ModRight: "none",
  g4ModKey: "shift",
  g4ModLeft: "move_to_workspace",
  g4ModRight: "move_to_workspace"
}

var GESTURE_KEYS = ["Left", "Right", "Up", "Down", "PinchIn", "PinchOut"]

function defaultFor(key) {
  return DEFAULTS.hasOwnProperty(key) ? DEFAULTS[key] : "none"
}

// Settings keys for one finger count: left, right, up, down, pinch in, out.
function slotKeys(fingers) {
  var keys = []
  for (var i = 0; i < GESTURE_KEYS.length; i++) keys.push("g" + fingers + GESTURE_KEYS[i])
  return keys
}

function labelFor(value) {
  for (var i = 0; i < ACTIONS.length; i++) {
    if (ACTIONS[i].value === value) return ACTIONS[i].label
  }
  return value
}

// Whole settings object with every key resolved. `get` is a one-argument
// function returning the effective value for a key, so this stays free of QML.
function settingsFor(get) {
  var out = {}
  for (var key in DEFAULTS) {
    if (DEFAULTS.hasOwnProperty(key)) out[key] = get(key)
  }
  return out
}

// `flags` are extra options for the script, such as ["--reload"].
function commandFor(scriptPath, get, flags) {
  return ["bash", scriptPath].concat(flags || []).concat([JSON.stringify(settingsFor(get))])
}

// One-line description of the active mapping, for the bar tooltip.
function summary(get) {
  if (!get("enabled")) return "Omarchy's default gestures"

  var parts = []
  var fingerCounts = [3, 4]
  for (var f = 0; f < fingerCounts.length; f++) {
    var n = fingerCounts[f]
    var left = get("g" + n + "Left")
    if (left !== "none" && left === get("g" + n + "Right")) {
      parts.push(n + " Fingers ← →: " + labelFor(left))
    }
  }

  return parts.length ? parts.join(" · ") : "Omarchy Gestures"
}
