# Snapboot

Open the apps you chose when you log in, and put every window where you want it:
which monitor, which desktop, tiled, floating (with size and position) or fullscreen.

Made for [Omarchy](https://omarchy.org) / Hyprland (Lua config, Hyprland 0.5x+). Pure
bash. It needs only what Omarchy already ships: `bash`, `jq`, `hyprctl`, `flock`,
`gum` (only for the menu) and `uwsm-app`. Nothing else is installed.

> Status: **prototype**. See [What is not in the prototype](#what-is-not-in-the-prototype).

## Quick start

```bash
./install.sh                 # copies bin/snapboot to ~/.local/bin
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

A fake `hyprctl` (`tests/mock-hyprctl`) serves JSON copied from two real machines and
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
