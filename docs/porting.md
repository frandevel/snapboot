# Porting Snapboot to other compositors

Snapboot supports **only Omarchy / Hyprland today**. This page documents the backend
interface for anyone who wants to try another compositor; it is not a roadmap and carries
no dates. See the [README](../README.md) for what exists now.

A backend is a bash file `backends/NAME.sh` that defines the functions below (use a
prefix of your own, such as `sway_`, for helpers). Snapboot sources it once; `DRY=1` means
"print what you would do, change nothing". Look at [`backends/hyprland.sh`](../backends/hyprland.sh) as the model.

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
| `wm_ui_window CLASS [WxH]` | optional: before the configurator opens, make the next window of that class float, centred on the focused monitor, at `WxH` (logical pixels) or a size of your own that fits the monitor; print the size as `WxH`. Only for the running session, never in the user's configuration. Without it the configurator opens wherever the compositor puts new windows |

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
