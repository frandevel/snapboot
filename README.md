# Snapboot

A **declarative startup layout**. You write down (or capture once, then edit) what you
want: "Chrome on the Dell, desktop 2, tiled; the calculator floating at the right". At
login Snapboot opens those apps and puts every window where you said: which monitor, which
desktop, tiled, floating (with size and position) or fullscreen. It is not a "session
restore": it does not remember whatever was open last time, it builds the layout you
described, and it still works the day you plug the monitors into other ports.

Made first for [Omarchy](https://omarchy.org) / Hyprland (Lua config, Hyprland 0.5x+).
Pure bash. It needs only what Omarchy already ships: `bash`, `jq`, `hyprctl`, `flock`,
`gum` (only for the menu) and `uwsm-app`. Nothing else is installed. The part that talks
to the compositor is isolated in a [backend](#porting-to-other-compositors), so other
desktops can be added later; today only `hyprland` exists.

> Status: **prototype**. See [What is not in the prototype](#what-is-not-in-the-prototype).

## Quick start

```bash
./install.sh                 # copies bin/snapboot and backends/ to ~/.local
snapboot capture             # arrange your screen as you like, then save it
snapboot apply --dry-run     # preview: prints the plan, changes nothing
snapboot install             # add ONE line to ~/.config/hypr/autostart.lua
```

`snapboot uninstall` removes that line again. Snapboot only ever edits the block
between its own two marker comments; the rest of `autostart.lua` is never touched.

## Commands

| Command | What it does |
|---|---|
| `capture [--stdout] [--output F] [--skip-class RX]` | Save the current layout as a config. The previous file is kept in `~/.local/state/snapboot/backups/` (last 5 per file). |
| `apply [--dry-run] [--only NAME]` | Open the apps and place them. `--dry-run` prints what it would do and touches nothing. |
| `add [--delay N] [--previous]` | Add the focused window (or the previous one) to the config. |
| `remove NAME` / `list` | Remove an entry / list entries. |
| `import [FILE]` | Convert an Omarchy `escritorios.conf` (default `~/.config/omarchy/escritorios.conf`). |
| `menu` | Small `gum` menu: list, add focused window, remove, test one app. |
| `check` / `init` / `example` | Validate the config / create the commented example / print it. |
| `install` / `uninstall` | Add / remove the login line in `autostart.lua`. |

## Configuration

`~/.config/snapboot/snapboot.conf`. INI-like; a whole line starting with `#` is a comment
(a `#` inside a value, such as a URL, is just text). A fully commented example lives in
[`examples/snapboot.conf`](examples/snapboot.conf).

```ini
[settings]
startup_delay = 3       # seconds to let the session settle
timeout = 30            # default seconds to wait for each window
fallback = Dell Inc. DELL S3425DW 5L0QR44   # monitor to use if one is missing
restore_focus = yes     # give the focus back to what had it
launcher = uwsm-app --  # prefix used to start apps
backend = auto          # auto (detect the compositor) or a backend name: hyprland

[app chat]
command = omarchy-launch-webapp https://web.whatsapp.com/
class = ^chrome-web\.whatsapp\.com__-Default$   # regex on the window class
monitor = Samsung Display Corp. 0x41AB          # monitor DESCRIPTION, not "DP-1"
desktop = 1                                     # desktop 1-10 on that monitor
mode = tile                                     # tile | float | fullscreen
```

Per entry keys: `command`, `class`, `title` (regex, to tell windows of one app apart),
`monitor`, `desktop`, `mode`, `geometry` (`x y w h` in **percent**, float only),
`single` (reuse a window that is already open), `place = no` (only start it),
`timeout`, `enabled = no`.

## Design decisions

- **Monitors by description, not port.** `DP-1` changes when you move a cable;
  "Dell Inc. DELL S3425DW 5L0QR44" does not. Part of the description is enough, in any
  case (`monitor = DELL S3425DW`); an exact description always wins. If a name matches
  several monitors (two identical Dells), `snapboot check` and the log say so and the
  first one is used: write more of the description. If a monitor is missing, the app goes to the
  `fallback` monitor (or the first known one), keeps its desktop number, and the log says so.
- **Desktop N + monitor, not workspace id.** Omarchy gives each monitor a block of ten
  workspaces (`id = block * 10 + slot`) and keeps the block per monitor description in
  `~/.local/state/omarchy/monitors/workspaces`. Snapboot reads that file, so
  "desktop 2 of the Dell" is the right workspace on any Omarchy setup, including the
  synchronized-desktops bindings. If the file is absent it derives the block from the
  monitor's active workspace.
- **Geometry in percent of the usable area** (monitor minus the bar), computed from the
  logical size (pixels / scale). A layout made on a 2560x1600 screen at scale 1.25 is
  reproduced on a 3440x1440 one.
- **Split inside a monitor.** Two tiled windows on an empty desktop split 50/50 (the first
  opened goes left). Any other proportion (60/40…) is done with two `float` entries and
  `geometry`; see `examples/razer.conf`.
- **Several windows of the same app** (three Chrome windows, two charts) are told apart by
  open order and, if the app sets its own titles, by a `title` regex. An entry with no
  `command` only adopts a matching window that another entry did not claim.
- **"Move after open", not window rules.** Snapboot starts apps one by one, waits for the
  new window (diff of window addresses), moves it with `follow=false` and then gives the
  focus back to what had it. Rules would avoid the short flash on the current desktop but
  need generated Lua in the user's config and break for apps that reuse one process. Move
  after open works for every app, including single-instance ones, and never edits your
  Hyprland config.
- **Slow apps:** per-entry `timeout`; if nothing appears the entry is skipped, logged, and
  the run goes on. A lock stops two runs at once (the lock is not inherited by the apps).
- **Dependencies:** only bash, jq, hyprctl, flock and (menu) gum, all in Omarchy. `walker`
  was not used for the menu because it needs a custom provider config; `gum` works from a
  terminal with no setup.
- **Texts:** on-screen messages come in English and Spanish (`SNAPBOOT_LANG=es|en`, else
  the locale). Logs are English, in `~/.local/state/snapboot/snapboot.log`.

## Backends

All compositor-specific work (monitors, windows, moving to a desktop, float / geometry /
fullscreen, focus, the Omarchy workspace blocks and the login autostart line) lives in
`backends/NAME.sh`, one file per compositor, loaded with `source`. `bin/snapboot` itself
never calls `hyprctl`.

- **Choice.** `backend = auto` (default) detects the session from the variables the
  compositor sets: `HYPRLAND_INSTANCE_SIGNATURE` (or a Hyprland instance in
  `$XDG_RUNTIME_DIR/hypr`, for ssh) → `hyprland`; `SWAYSOCK` → sway; `NIRI_SOCKET` → niri;
  KDE (`XDG_CURRENT_DESKTOP`) → kde. A compositor that has no backend yet stops with a clear
  message, e.g. `sway is not supported yet (backends available: hyprland)`. Force one with
  `backend = NAME` in `[settings]` or `SNAPBOOT_BACKEND=NAME`.
- **Why files and not one script.** A backend is a short file that a contributor can read
  and test on its own, and the core stays free of compositor code. The cost is that
  `install.sh` copies two things instead of one: `bin/snapboot` to `~/.local/bin` and
  `backends/` to `~/.local/share/snapboot/backends` (the script also looks next to itself,
  in `$PREFIX/share/snapboot/backends`, `/usr/local/share` and `/usr/share`, or in
  `$SNAPBOOT_LIB`).
- `install` and `uninstall` need no running session: with nothing detected they use the
  `hyprland` backend.

## Porting to other compositors

A backend is a bash file `backends/NAME.sh` that defines the functions below (use a
prefix of your own, such as `sway_`, for helpers). Snapboot sources it once; `DRY=1` means
"print what you would do, change nothing". Look at `backends/hyprland.sh` as the model.

| Function | Contract |
|---|---|
| `WM_NOT_RUNNING` | variable: the error text when there is no session |
| `wm_connect` | return 0 if a session can be reached (set up any socket / env), 1 if not |
| `wm_monitors` | print a JSON array of monitors (schema below) |
| `wm_clients` | print a JSON array of windows (schema below) |
| `wm_active` | print the address of the focused window |
| `wm_desktop_id MON_JSON SLOT` | the compositor's id/name of "desktop SLOT (1-10) on that monitor" |
| `wm_desktop_slot ID` | the reverse: desktop id → slot 1-10 |
| `wm_desktop_owner ID MONS_JSON` | description of the monitor that owns that desktop, or empty (used by `import`) |
| `wm_monitor_order` | monitor descriptions, one per line, in the order to try as fallback (may print nothing) |
| `wm_place ADDR MON_JSON SLOT MODE GEOM` | move the window to its desktop and set `tile` / `float` / `fullscreen`; for `float` with `GEOM` (`x y w h` in percent) call the core helper `geom_px MON_JSON "$GEOM"` for pixels; set `PLACED_WS` to the desktop id |
| `wm_focus ADDR` | give the window the keyboard focus |
| `wm_autostart_install BIN` / `wm_autostart_uninstall` | add / remove the line that runs `BIN apply` at login (only inside your own marker comments) |

Data schema (Hyprland's JSON, so the Hyprland backend passes it through; another backend
translates into it):

- monitor: `id`, `name`, `description` (make, model, serial: the stable name), `x`, `y`,
  `width`, `height` (pixels), `scale`, `transform`, `reserved` (`[left, top, right, bottom]`
  bars), `activeWorkspace.id`.
- window: `address` (stable id), `class`, `title`, `pid`, `mapped`, `floating`,
  `fullscreen` (0 none), `workspace.id`, `monitor` (monitor id), `focusHistoryID`.

What the core does with it: starts the app, waits for a new window by comparing
`wm_clients` before and after, then calls `wm_place`. If a compositor has no native
"window address", any stable id will do.

Planned order: Hyprland (done) → Sway / i3 (one i3-IPC backend can serve both) → niri → KDE
→ GNOME. The interface is inspired by the `WMBackend` of
[tileroot](https://github.com/Hinikaa/tileroot) (MIT), which also puts one backend per
compositor behind a small common interface and detects the desktop on its own; no code was
copied.

What a port to each compositor involves, from a survey of the options (not implemented here):

- **Sway** (and i3-style IPC): low difficulty, almost 1:1. Use `swaymsg` over the i3-IPC
  socket (`$SWAYSOCK`): `-t get_outputs`, `-t get_tree`, then
  `[con_id=N] move container to output "<make model serial>"`, `... to workspace <name>`,
  `floating enable`, `move position X ppt Y ppt` and `resize set W ppt H ppt` (Sway already
  speaks percentages). Workspaces are tied to outputs with `workspace N output A B`. Sway's
  own rules (`assign`, `for_window`) already cover much of this, so the value of a port is
  smaller there.
- **niri**: medium. `niri msg --json windows|outputs` and actions such as
  `MoveWindowToMonitor` and `MoveWindowToWorkspace`. Workspaces are dynamic and have no
  fixed number, so "desktop N" has to be mapped to named workspaces. Floating windows and
  `proportion` sizes exist.
- **KDE Plasma / KWin**: high. There is no terminal command to move windows: a JavaScript
  script has to be loaded into KWin over D-Bus (`org.kde.kwin.Scripting.loadScript`) and
  talk back with the results. Instead of writing those scripts by hand, a backend can call
  [kdotool](https://github.com/jinliu/kdotool) (Apache-2.0, Plasma 6), which generates them.
  Moving a window to another screen still has to be checked. `sendClientToScreen`, the
  window's `desktops` and `frameGeometry` (pixels; the percentages would be computed by
  Snapboot) are the underlying pieces. Virtual desktops are shared across screens.
- **GNOME Shell (45-51)**: it has no command-line window control either. A backend can
  depend on the [window-calls](https://github.com/ickyicky/window-calls) extension, which
  exposes `List`, `MoveToWorkspace`, `Move`, `Resize` and `MoveResize` over D-Bus. It has no
  licence file, so it can only be a dependency the user installs: its code must not be
  copied into Snapboot. It reads the monitor of each window, but changing monitor has to
  be checked.
- The Omarchy-only idea of per-monitor desktop blocks stays in the `hyprland` backend; other
  compositors map "desktop N on monitor M" however they name workspaces.

## Alternatives

Snapboot is deliberately small and aimed at a different job; these are good tools for
neighbouring ones.

- [hyprflow](https://github.com/isorensen/hyprflow), [hyprsession](https://github.com/joshurtree/hyprsession) and
  [hyprresume](https://github.com/IraSkyx/hyprresume) **save a snapshot of the session** and
  bring it back later (hyprresume also rebuilds dwindle/master splits). If you want
  "everything as I left it", they fit better. Snapboot starts from a layout you wrote, matches
  monitors by description and has a fallback monitor, but does not remember the last session.
- [tileroot](https://github.com/Hinikaa/tileroot) (Sway, i3, Hyprland) is the closest in
  spirit on the multi-compositor side: one backend per compositor and a `dump` / `restore`
  workflow. It matches monitors by port and windows by class, and it saves a snapshot;
  Snapboot starts from a layout you write and matches monitors by description. Its backend
  interface was a reference for ours.
- **Hyprland's own rules** (`hl.window_rule`, `hl.workspace_rule`, `exec_cmd`) are the right
  tool when each app is simple: they place windows as they are created, with no tool at all.
  Snapboot adds what rules do not: Omarchy's workspace blocks, starting apps in order and
  telling windows of one app apart, geometry in percent and a fallback when a monitor is
  missing, all in one small file. Many people will not need more than rules.

## Security note

When `capture` cannot find a `.desktop` file for an app, it copies the command line of the
running process (`/proc/PID/cmdline`). That line can contain **tokens, API keys or
passwords** passed as arguments. Such entries carry a `# WARNING` comment: read the file
before sharing it (or committing it to a dotfiles repo) and remove any secret.

## Hyprland dispatchers used

All are Lua dispatchers from the official Hyprland 0.57 docs and are sent with
`hyprctl dispatch "hl.dsp...."`; windows are selected with `window = "address:0x..."`:
`window.move({workspace, follow=false})`, `window.move({x, y, relative=false})`,
`window.resize({x, y, relative=false})`, `window.float({action="on"|"off"})`,
`window.fullscreen({mode, action})`, `focus({window})`. `relative = false` is written out
so the values are absolute whatever the default is. Their effect on a live session is
still to be confirmed in the live test.

## Example: Razer with two screens

[`examples/razer.conf`](examples/razer.conf) describes:

| Desktop | Main (Dell 3440x1440) | Laptop (2560x1600 @1.25) |
|---|---|---|
| 1 | OpenBot + Chrome, half and half | Gmail + WhatsApp |
| 2 | TradegunCharts ES | TradegunCharts NQ |
| 3 | Chrome Turnera beta + Chrome Turnera San Ramón | Chrome Turnera operations panel |

Entries marked `TODO` (the URLs of Turnera San Ramón and the panel) are disabled until
filled in.

## Tests

```bash
bash tests/run.sh
```

Backend detection and the "compositor not supported" errors are covered too. A fake `hyprctl` (`tests/mock-hyprctl`) serves JSON copied from two real machines and
logs every dispatch; `tests/mock-open` is a fake app that appears after a delay and steals
the focus. No real window is ever opened.

## What is not in the prototype

- Tiling split ratios other than 50/50 through layout messages (needs a live test).
- Generating window rules (no flash on the current desktop).
- Opening apps in parallel (sequential is slower but predictable).
- Matching windows by URL (Chrome does not expose it); titles are used instead.
- Re-applying when a monitor is plugged in later.
- Chrome's "restore previous session" extra windows.
- A `walker` menu, packaging (AUR) and a live test on a real session.

## Licence

MIT, see [LICENSE](LICENSE).
