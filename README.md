# Omarchy Gestures

Customize Omarchy's touchpad gestures from the bar, including swiping between
browser tabs. A fork of [heroesofcode/omagesture](https://github.com/heroesofcode/omagesture),
rebuilt for Omarchy 4.6.1 (Hyprland 0.57) to edit gestures the way Omarchy
documents it instead of generating config of its own.

![The Omarchy Gestures panel in the Omarchy bar](preview.png)

## Install

```bash
omarchy plugin add https://github.com/WhiskeyTangoFussell/Omarchy-Gestures --enable
```

Needs Omarchy 4.6 or later and a multi-touch trackpad. Tested with Omarchy
4.6.1, which the panel shows beside the version. The scripts use
`hyprctl`, `jq`, `awk`, `sed` and `grep`, which ship with Omarchy.

## Where your gestures go

Omarchy's `~/.config/hypr/hyprland.lua` says how to replace its gestures:
set `omarchy_default_gestures = false`, and add your own in `hypr/input.lua`.
Omarchy Gestures does exactly that, and nothing else:

- In `hyprland.lua` it uncomments the `-- omarchy_default_gestures = false`
  line that is already there (or adds one before `require("default.hypr.omarchy")`),
  marked `-- omarchy-gestures:managed`.
- In `input.lua` it writes your gestures in one block at the end, between
  `-- omarchy-gestures:begin` and `-- omarchy-gestures:end`. Everything outside the block
  stays as it was.

Hyprland refuses a second gesture on the same fingers and direction, and
unsetting one that does not exist is a config error, even inside `pcall`, so
switching Omarchy's defaults off as a whole is the only reliable way to replace
them.

Turn off **Use Omarchy Gestures** in the panel and the flag goes back to a
comment and the gestures leave the block: you are back on Omarchy's defaults.
Hyprland reloads only when a file actually changed.

## Defaults

The defaults are Omarchy 4.6.1's own gestures, so turning Omarchy Gestures on changes
nothing until you change something:

| Gesture | Action |
|---|---|
| Three fingers ← → | Previous / next workspace |
| Three fingers ↑ | Quake console |
| Three fingers ↓ | Omarchy menu |
| Four fingers ← → | Move window to previous / next workspace |
| Four fingers ↓ | Fullscreen |

Every swipe direction (three and four fingers) can be set to: nothing, switch
workspace, window to workspace, slide workspaces (live), previous tab, next
tab, Quake console, scratchpad, Omarchy menu, fullscreen, maximize, float /
tile, move window (live), resize window (live), close window, or zoom screen.
*Switch workspace* and *Window to workspace* go to the previous workspace on ←
and ↑, and the next on → and ↓. *(live)* actions animate under your fingers.

## Swipes with a key held

Three and four fingers each have a **Key** setting (None, Shift, Ctrl or Alt)
and then a left and a right swipe that only fire while that key is held, with
the same actions as plain swipes. Hyprland keeps them apart from the plain
swipes on the same fingers, so both work at once.

By default **Shift + four-finger swipe ← →** moves the focused window to the
previous or next workspace, beside the plain four-finger swipe that switches
workspace.

## Swiping between tabs

*Previous tab* and *Next tab* send Ctrl+PageUp and Ctrl+PageDown to the focused
window. Every major browser reads those as the tab to the left and right
(Ctrl+Tab is avoided: some browsers set it to most-recently-used order), and so
do many other tabbed apps.

Tab swipes are continuous: the first tab changes after a short distance and
then one more for every further stretch of travel, so one long swipe crosses
several tabs. Put *Previous tab* and *Next tab* on opposite directions of the
same fingers (say four fingers ← and →) and they become one gesture: reverse
the swipe without lifting and it walks back through the tabs it crossed. **Tab
swipe → Distance per tab** sets how far each tab takes.

## Touchpad settings

The click method is not here: OmaControl and `input.lua` already own it, and
two tools writing one setting fight. The panel has these touchpad settings:

- **Middle click**: what the touchpad's three-finger click does: a normal
  middle click, nothing, hold and drag to move or resize the window, or a
  region screenshot. The bind is limited to touchpads, as in Omarchy's
  `input.lua` example, so a mouse's middle button is never affected.
- **Multi-finger drag**: libinput gives three or four fingers either to a drag
  or to swipes, never both, so the drag is dropped (and the panel says so)
  while swipes of the same finger count are mapped, or while Omarchy's own
  gestures hold them.
- **Natural Scrolling**: two-finger scrolling moves the content with your
  fingers. Touchpad only; a mouse wheel is left alone. OmaControl's file loads
  after `input.lua`, so if you set natural scrolling in OmaControl as well,
  OmaControl's value wins.
- **Natural Swiping**: the same idea for swipes. The content follows your
  fingers, so swiping left goes to the next workspace and right to the
  previous one. It applies to the actions whose direction comes from the
  swipe: Switch Workspace, Window To Workspace and Slide Workspaces (Live).
  Actions with a direction of their own, like Previous Tab, stay as chosen.
  Natural scrolling does not change swipes, and Natural Swiping does not change
  scrolling: libinput reports them separately.

## Using it

Click the 󰠡 icon in the bar to open the panel. **Use Omarchy Gestures**
switches between your map and Omarchy's defaults, and **Apply** writes the
config and reloads Hyprland.

Each swipe direction has its own setting, since Omarchy's own map puts different
actions on up and down. When both directions of an axis get the same
follow-your-fingers action (slide workspaces, move, resize, zoom), they are
joined into one continuous gesture.

## From a terminal

`omarchy-gestures-apply` is the only thing that writes Lua; the panel shells out to
it. Missing keys fall back to the defaults, so partial objects are fine.

```bash
./omarchy-gestures-apply                           # apply the map the panel saved
./omarchy-gestures-apply '{"g4Left":"tab_prev","g4Right":"tab_next"}'
./omarchy-gestures-apply --print                   # show what would be written, change nothing
./omarchy-gestures-apply --remove                  # take it all out, back to Omarchy's defaults

./omarchy-gestures-diagnose                        # name every gesture as it arrives
./omarchy-gestures-diagnose --stop                 # tally what fired, restore your map
```

The panel writes its saved settings again the next time anything changes, so
settings passed on the command line are for trying things out.

## Slide workspaces: how far it reaches

*Slide workspaces (follows fingers)* is Hyprland's native `workspace` gesture.
It picks the target with the `m` selector by default, which walks only the
workspaces that exist and wraps at the end. **Reaches: every workspace** sets
`gestures:workspace_swipe_use_r` so it targets by number instead, and **Keep
swiping without lifting** sets `workspace_swipe_forever`. Omarchy's own
*previous / next workspace* step needs neither.

## Why move is a click-drag and resize is a swipe

Moving needs aim: dragging a tiled window swaps it with whatever sits under the
cursor, so the gesture has to carry a pointer position. Resizing does not — it
is a magnitude, and a swipe expresses that fine.

So the one mechanism that moves the pointer (press the trackpad with three
fingers and drag, which `clickfinger` reports as a middle-button drag) suits
moving, and resizing suits a swipe. Both are in the panel: **Middle click** →
*Hold & drag to move* or *to resize*, and *Resize window* on any swipe.

## Two-finger click is deliberately not bound

Two fingers are right-click under `clickfinger`. Binding that to a drag would
consume it, and every context menu on the system would stop opening.

Hyprland's `binds:drag_threshold` looks like the way around it — with a
non-zero threshold a click that never moves should reach the application while
a genuine drag triggers the bind, which would let two-finger click keep its
menu *and* gain window dragging. The option exists and accepts a value, but
that pass-through behaviour was never confirmed in testing, so nothing ships
using it.

## Things that are true and not obvious

**There is no window overview.** Hyprland has no Mission Control without the
`hyprexpo` plugin, which Omarchy does not ship by default. The `Scratchpad`
action is the nearest thing on offer. If you install hyprexpo, add its
dispatcher as a new action token.

**Resize needs something to resize against.** With a single window on the
workspace the tiling has no split to move, so the gesture looks dead. Open a
second window and the swipe walks the divider between them.

**Hyprland's native `resize` gesture action did nothing when tested.** It
registers without complaint, which makes it look configured, but on the machine
this was built on a four-finger swipe bound to it left tiled windows untouched
— while
`hl.dsp.window.resize({ relative = true })`, the dispatcher behind
`SUPER` + right-drag, moved the split correctly (557px to 677px and back).
So `resize_window` emits a small Lua handler that feeds each motion delta into
that dispatcher instead of using the built-in action. Registering cleanly and
doing something are two separate things to verify.

**Two fingers are left alone on purpose.** Their swipes are scroll and their
click is right-click, so binding either costs something the whole system uses.

**No pinch gestures, for now.** Pinches are left to applications (zooming in
browsers and image viewers). Some trackpads also never report a pinch above two
fingers: on a MacBook's internal `bcm5974`, squeezing three or four fingers
arrives as a horizontal swipe. `omarchy-gestures-diagnose` still reports
pinches, to check what your touchpad sends.

**Multi-finger drag and swipes of the same finger count are mutually
exclusive.** libinput gives the contact to one or the other. Asking for both
drops the drag, and both the panel and the generated file say so rather than
leaving you with a setting that silently did nothing.

**A hand-written gesture wins.** A `hl.gesture` of your own in `input.lua`,
above Omarchy Gestures's block, is registered first, and Omarchy Gestures's gesture on the
same fingers and direction then errors as "overshadowed". The same goes for any
other tool that registers gestures. Check `hyprctl configerrors` after changing
the mapping.

## Uninstall

```bash
~/.config/omarchy/plugins/io.github.whiskeytangofussell.omarchy-gestures/omarchy-gestures-apply --remove
omarchy plugin remove io.github.whiskeytangofussell.omarchy-gestures
```

`--remove` takes the block out of `input.lua`, puts the flag in `hyprland.lua`
back as it was, and reloads Hyprland, so Omarchy's default gestures return.
