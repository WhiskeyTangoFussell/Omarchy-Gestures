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
// Steps fire once per swipe and go back on left and up, forward on right and
// down; they are what Omarchy's own gestures use.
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
  { value: "tab_new",           label: "New Tab" },
  { value: "tab_close",         label: "Close Tab" },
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

// The two directions for Scrolling Motion, Swiping Motion and Window To
// Workspace. Natural: the content (or window) goes the way your fingers push
// it, so swiping left brings in the next workspace. Inverted: the other way.
// Scrolling and swiping save as the booleans naturalScroll and naturalSwipe.
var MOTIONS = [
  { value: "natural",  label: "Natural" },
  { value: "inverted", label: "Inverted" }
]

// How far Slide Workspaces (Live) travels per workspace: Hyprland's
// workspace_swipe_distance, 200, 300 (its default) or 450 pixels. A slide
// switches after 15% of it either way (see omarchy-gestures-apply).
var SLIDE_DISTANCES = [
  { value: "short",  label: "Short" },
  { value: "medium", label: "Medium" },
  { value: "long",   label: "Long" }
]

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

// The keys a swipe can be held with. Each gets its own four directions per
// finger count: settings keys g3ShiftLeft, g4CtrlUp and so on.
var MODIFIERS = [
  { name: "Shift", label: "Shift" },
  { name: "Ctrl",  label: "Ctrl" }
]

// Every action a finger count's key-held swipes are set to.
function modValues(get, fingers) {
  var out = []
  for (var m = 0; m < MODIFIERS.length; m++) {
    for (var d = 0; d < GESTURE_KEYS.length; d++) {
      out.push(get("g" + fingers + MODIFIERS[m].name + GESTURE_KEYS[d]))
    }
  }
  return out
}

// Settings saved before the Shift and Ctrl rows had a Key and a Second Key
// slot, each with left and right. Returns the settings moved to the new keys
// with the old ones dropped, or null when there is nothing to move. Alt had no
// row to move to and is dropped. The first slot wins when both used one key.
var LEGACY_MOD_KEYS = ["ModKey", "ModLeft", "ModRight", "Mod2Key", "Mod2Left", "Mod2Right"]

function migrated(settings) {
  var found = false
  for (var k in settings) {
    if (settings.hasOwnProperty(k) && /^g[34]Mod2?(Key|Left|Right)$/.test(k)) { found = true; break }
  }
  if (!found) return null
  var out = Object.assign({}, settings)
  var fingerCounts = [3, 4]
  for (var f = 0; f < fingerCounts.length; f++) {
    var n = fingerCounts[f]
    var slots = ["Mod", "Mod2"]
    for (var s = 0; s < slots.length; s++) {
      var key = settings["g" + n + slots[s] + "Key"]
      var name = key === "shift" ? "Shift" : key === "ctrl" ? "Ctrl" : ""
      if (!name || out.hasOwnProperty("g" + n + name + "Left")) continue
      out["g" + n + name + "Left"] = settings["g" + n + slots[s] + "Left"] || "none"
      out["g" + n + name + "Right"] = settings["g" + n + slots[s] + "Right"] || "none"
    }
    for (var l = 0; l < LEGACY_MOD_KEYS.length; l++) delete out["g" + n + LEGACY_MOD_KEYS[l]]
  }
  return out
}

// How far a continuous workspace slide travels. Hyprland's default walks only
// the workspaces that already exist and wraps at the end; "numbered" targets
// by workspace number instead.
var SWIPE_RANGES = [
  { value: "numbered", label: "Every Workspace" },
  { value: "existing", label: "Only Open Ones" }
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
  swipeRange: "numbered",
  swipeForever: false,
  tabDistance: "medium",
  slideDistance: "medium",
  windowMoveDirection: "natural",
  naturalScroll: false,
  naturalSwipe: false,

  // These reproduce Omarchy 4.6.1's own gestures, so turning Omarchy Gestures on
  // changes nothing until you change something.
  //
  g3Left: "workspace_step",
  g3Right: "workspace_step",
  g3Up: "console",
  g3Down: "menu",

  g4Left: "move_to_workspace",
  g4Right: "move_to_workspace",
  g4Up: "none",
  g4Down: "fullscreen",

  // Swipes with Shift or Ctrl held, four directions each. Shift + four
  // fingers left/right moves the focused window to the previous / next
  // workspace, beside the plain four-finger swipe that switches workspace.
  g3ShiftLeft: "none",
  g3ShiftRight: "none",
  g3ShiftUp: "none",
  g3ShiftDown: "none",
  g3CtrlLeft: "none",
  g3CtrlRight: "none",
  g3CtrlUp: "none",
  g3CtrlDown: "none",

  g4ShiftLeft: "move_to_workspace",
  g4ShiftRight: "move_to_workspace",
  g4ShiftUp: "none",
  g4ShiftDown: "none",
  g4CtrlLeft: "none",
  g4CtrlRight: "none",
  g4CtrlUp: "none",
  g4CtrlDown: "none",

  // Whether a finger count's left/right (H) or up/down (V) swipes show as two
  // dropdowns. Pairs that can't be one choice show split whatever this says.
  g3HSplit: false,
  g3VSplit: false,
  g4HSplit: false,
  g4VSplit: false,
  g3ShiftHSplit: false,
  g3ShiftVSplit: false,
  g3CtrlHSplit: false,
  g3CtrlVSplit: false,
  g4ShiftHSplit: false,
  g4ShiftVSplit: false,
  g4CtrlHSplit: false,
  g4CtrlVSplit: false
}

var GESTURE_KEYS = ["Left", "Right", "Up", "Down"]

function defaultFor(key) {
  return DEFAULTS.hasOwnProperty(key) ? DEFAULTS[key] : "none"
}

// Settings keys for one finger count: left, right, up, down.
// The two swipe axes, each a pair of settings keys (one per direction) shown
// as one dropdown unless split.
var AXES = [
  { axis: "H", first: "Left", second: "Right", label: "Swipe ← →", arrows: ["←", "→"] },
  { axis: "V", first: "Up",   second: "Down",  label: "Swipe ↑ ↓", arrows: ["↑", "↓"] }
]

// Choices for a joined pair. Previous Tab and Next Tab become Switch Tabs
// (previous on the first direction, next on the second); everything else is
// the same action both ways.
var PAIR_ACTIONS = (function () {
  var out = []
  for (var i = 0; i < ACTIONS.length; i++) {
    var a = ACTIONS[i]
    if (a.value === "tab_prev") out.push({ value: "tabs", label: "Switch Tabs" })
    else if (a.value !== "tab_next") out.push(a)
  }
  return out
})()

// The joined choice for a pair of directions, or "" when they differ in a
// way one choice can't say.
function pairValue(first, second) {
  if (first === "tab_prev" && second === "tab_next") return "tabs"
  if (first === second && first !== "tab_prev" && first !== "tab_next") return first
  return ""
}

// What to save for a joined choice on a pair of settings keys.
function pairPatch(firstKey, secondKey, value) {
  var patch = {}
  patch[firstKey] = value === "tabs" ? "tab_prev" : value
  patch[secondKey] = value === "tabs" ? "tab_next" : value
  return patch
}

// The joined choice to use when a split pair is merged again: the first
// direction's action, with a tab step becoming Switch Tabs.
function joinValue(first) {
  return (first === "tab_prev" || first === "tab_next") ? "tabs" : first
}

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
