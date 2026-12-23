# Snapboot: declarative startup layout for Omarchy (Hyprland)

![Snapboot](docs/img/snapboot-cabecera-en.png)

A **declarative startup layout for Omarchy (Hyprland)**. Today only Omarchy / Hyprland is
supported. You write down (or capture once, then edit) what you
want: "Chrome on the external monitor, desktop 2, tiled; the calculator floating at the right". At
login Snapboot opens those apps and puts every window where you said: which monitor, which
desktop, tiled, floating (with size and position) or fullscreen. It is not a "session
restore": it does not remember whatever was open last time, it builds the layout you
described, and it still works the day you plug the monitors into other ports.

Made for [Omarchy](https://omarchy.org) / Hyprland (Lua config, Hyprland 0.5x+).
Pure bash. It needs only what Omarchy already ships: `bash`, `jq`, `hyprctl`, `flock`,
`gum` (only for the menu) and `uwsm-app`. Nothing else is installed. The part that talks
to the compositor is isolated in a [backend](#backends) (see [Future](#future-other-compositors)).

> Status: **prototype**. See [What is not in the prototype](#what-is-not-in-the-prototype).

## Quick start

On standard Omarchy 4.6.1, install and enable **Snapboot** in the plugin
catalog. Click its bar icon and choose **Open the configurator**. The plugin
includes the app, icons, configurator and Hyprland backend. It does not need
a separate Snapboot install, a PATH change, extra downloads or sudo.
**Start at login** is optional. Existing layouts and login settings are kept.
Before removing the plugin, turn off login startup if you enabled it through
the plugin. See the [plugin guide](snapboot-bar/README.md) for requirements.

### Standalone command line alternative

```bash
./install.sh                 # copies bin/snapboot and backends/ to ~/.local
snapboot capture             # arrange your screen as you like, then save it
snapboot apply --dry-run     # preview: prints the plan, changes nothing
snapboot install             # add ONE line to ~/.config/hypr/autostart.lua
```

`snapboot uninstall` removes that line again. Snapboot only ever edits the block
between its own two marker comments; the rest of `autostart.lua` is never touched.

## Arch Linux / Omarchy

There is a PKGBUILD in `packaging/arch/`. The stable one is `PKGBUILD` (`snapboot`) and the
development one is `PKGBUILD-git` (`snapboot-git`, from the latest git commit). To build and
install it with makepkg:

```bash
cd packaging/arch
makepkg -p PKGBUILD-git -si   # development version; builds and installs with pacman
makepkg -si                   # stable version (PKGBUILD), once its release tag exists
```

One package is all you need (`yay -S snapboot`, or the makepkg commands above): it also brings
the visual configurator (`snapboot-ui`) with its dependencies (`python-gobject`, `python-cairo`,
`gtk4`, `libadwaita`), a launcher entry called «Snapboot» and the icons. No second package.

The package puts the script in `/usr/bin/snapboot`, the configurator in `/usr/bin/snapboot-ui`, the
launcher entry in `/usr/share/applications`, the icons in `/usr/share/icons/hicolor`, the backends in
`/usr/share/snapboot/backends`, the licence in `/usr/share/licenses/snapboot` and the README
and examples in `/usr/share/doc/snapboot`. After that, `snapboot install` adds the login line
as usual.

## Commands

| Command | What it does |
|---|---|
| `capture [--stdout] [--output F] [--skip-class RX] [--keep-self] [--merge]` | Save the current layout as a config (`--merge`: update the position of entries that already exist, matched by class and title, add new windows, delete nothing, keep comments and order). The window you run it from (your terminal, even through tmux or a shell) is left out; `--keep-self` keeps it. The configurator's own window is never captured, wherever you run it from. The previous file is kept in `~/.local/state/snapboot/backups/` (last 5 per file). |
| `apply [--dry-run [--json]] [--only NAME]` | Open the apps and place them. `--dry-run` prints what it would do and touches nothing; `--json` prints the same plan as data, for other programs. |
| `add [--delay N] [--previous [--keep-self]]` | Add the focused window (or the previous one, never the window you typed in) to the config. |
| `remove NAME` / `list` | Remove an entry / list entries. |
| `export FILE [--keep-urls]` | Write your configuration to a file to share with other people (see *Sharing a configuration*). `-` writes to the screen. |
| `import FILE [--merge\|--replace] [--map N=MONITOR] [--plan [--json]] [--yes]` | Add the apps of a shared file to yours (`--merge`, the default) or replace yours with them. It checks the file, shows the commands it will add and asks first; it keeps a backup. |
| `import [FILE]` | Convert an Omarchy `escritorios.conf` (default `~/.config/omarchy/escritorios.conf`). |
| `menu` | Small `gum` menu in the terminal: list, add focused window, remove, test one app. |
| `menu --gui` | The same idea without a terminal: a picker (Omarchy's menu, or `walker --dmenu`) and desktop notifications. See below. |
| `check` / `init` / `example` | Validate the config / create the commented example / print it. |
| `ui [--or-menu]` | Open the visual configurator (see below). `--or-menu` (used by the launcher entry) opens `menu --gui` instead when the configurator is not installed. |
| `status [--json]` | What is set up: the config file (and how many apps), the login line, the bar icon and the configurator. `--json` for other programs (the configurator reads it). |
| `monitors` | Print the compositor's monitors as JSON (what the configurator draws). |
| `install` / `uninstall` | Add / remove the login line in `autostart.lua`. |
| `install --bar` / `uninstall --bar` | Add / remove the bar icon that opens `menu --gui`. |

## Menu without a terminal and bar icon

`snapboot menu --gui` shows: capture the current screen (asks first, because it replaces the
config; a backup is kept), dry run (only counts go to the notification and
log), apply now, add the active window, remove an app, edit the configuration, view the log.
Results arrive as `notify-send` notifications.

On Omarchy 4.6.1, search for **Snapboot** in the plugin catalog to add the
[bar widget](snapboot-bar/README.md). Its menu runs the app from the plugin
directory, even if an older Snapboot is on your `PATH`. Omarchy manages this
icon. The bundled configurator shows the bar switch as read-only.

Alternatively, `snapboot install --bar` adds a local icon for this installation.
Choose one method. Existing users can keep the local icon. If both entries are
on the bar, the 0.3.0 catalog widget hides its button until the local entry is
removed. `snapboot uninstall --bar` leaves the catalog plugin alone.

- **Omarchy 4.x (its own shell, no Waybar):** installs the plugin `snapboot.menu` in
  `~/.config/omarchy/plugins/` and enables it with `omarchy-plugin-enable`. If the shell is
  not running it tells you the command to run later.
- **Waybar (older Omarchy):** adds a `custom/snapboot` module to `~/.config/waybar/config.jsonc`
  on lines tagged `// snapboot` (backup first) and restarts Waybar. If the file does not have
  the expected layout it changes nothing and says so. This path is only tested against sample
  files, not a real Waybar.

`snapboot uninstall --bar` removes exactly what was added. A keyboard shortcut is not
installed; if you want one, add this line yourself to `~/.config/hypr/bindings.lua`
(Omarchy 4.6 keeps personal shortcuts there, with `o.bind`):

```lua
o.bind("SUPER + ALT + S", "Snapboot", "snapboot menu --gui")
```

## Without a terminal

For the standalone Arch package:

1. Open «Snapboot» from the application launcher. The first time, with no `snapboot.conf`, it
   offers **Capture what is on screen** or **Start empty**.
2. Turn on **Start at login** and, if you want it, **Icon in the bar** (on the welcome page, or
   later in *General settings*). They run `snapboot install` / `install --bar` (and `uninstall`)
   and show the real state, read from `snapboot status --json`.
3. The bar menu also has **Start at login: yes/no** and **Open the configurator**.

The package only installs system files (`/usr/bin`, `/usr/share`); it never edits `~/.config`.
Those two switches are the only things that do, and only when you turn them on.

## Visual configurator

`snapboot ui` (or «Snapboot» in the application launcher, or «Abrir configurador» / "Open the
configurator" in the bar menu) opens a window to edit the same `snapboot.conf` without typing
it. It is a separate program in the same package (`bin/snapboot-ui`: Python 3 + GTK 4 +
libadwaita). The shell script itself needs none of them (with `install.sh` on another distro,
install `python-gobject`, `python-cairo`, `gtk4` and `libadwaita` yourself) and the window does not
reimplement anything: it reads and writes the config file (comments and order are kept) and
asks `snapboot` for the trial (`apply --dry-run --json`), for applying and for capturing.
On Hyprland it always opens floating and centred on the active monitor, sized to it, so it
never takes a tile and moves your other windows before a capture. That is a rule for the
running session only (`hyprctl eval`); your Hyprland configuration is not touched.

- **Left**: the apps in start order, with a switch each (disabling does not delete).
- **Centre**: your monitors at their real position, the desktop (1…0) you pick on each one, and
  the apps on it drawn as Hyprland would tile them (50/50 splits), floating ones as cards.
- **Right**: general settings, or the details of the selected app, with the exact lines
  that will be written. Click an app in the list or on the map to open its details,
  even if it is already selected or the panel is folded. Browser windows show the
  saved URL here. Use **‹ Settings** to return to general settings. Moving through
  the list with the arrow keys keeps your current panel open. Press Enter outside
  a text field to open the details. The title bar shows the version reported by Snapboot.
- **Toolbar**: *Capture what is on screen* (asks every time: merge or replace), *Try* (dry run,
  opens nothing), *Apply*, *Save* (keeps a backup).
- **Export…** (`e`) / **Import…** (`i`): share your configuration as a file (see *Sharing a
  configuration*). Import shows every command and lets you pick the local monitor for each
  monitor of the file; the result opens in the editor, unsaved, so you can check it first.
- **+ Add app** (`n`): a picker like the Omarchy launcher, no command to remember. Type to
  filter, ↑↓ and Enter (or a double click) to add.
  - *Installed apps*: the apps of the launcher (their `.desktop` files: system, Flatpak,
    `~/.local/share/applications` with Omarchy's web apps). The command is the `Exec` line
    without its `%U`/`%f` codes, the same thing the launcher runs and capture writes; the
    class is the app's `StartupWMClass`. When the app does not declare it (or for a web app,
    whose window class Chromium makes up from the URL) the class is a reasoned guess and the
    detail says so: if the window is not placed, open the app and use *Capture*.
  - *Open windows*: the windows on screen, with the command, class and place that capture
    would write for them.
  - *Custom…*: an empty entry to write the command by hand. The command stays editable in
    the detail in every case.

Everything works from the keyboard: arrows select an app (↑↓) and its monitor (←→), `1`…`0`
the desktop, `t`/`f`/`F` tile, float, fullscreen, Shift+arrows resize a floating app by 5 %,
Ctrl+arrows move it, Alt+↑↓ change the start order, Space enables/disables, Enter opens the
detail, `n` adds an app, Del removes it, `c` `p` `a` capture / try / apply, Ctrl+S saves, `F9`
folds or unfolds the side panel, `?` lists all keys.

## Configuration

`~/.config/snapboot/snapboot.conf`. INI-like; a whole line starting with `#` is a comment
(a `#` inside a value, such as a URL, is just text). A fully commented example lives in
[`examples/snapboot.conf`](examples/snapboot.conf).

```ini
[settings]
startup_delay = 3       # seconds to let the session settle
timeout = 30            # default seconds to wait for each window
fallback = Example Corp. Example Monitor 27 0000001   # monitor to use if one is missing
restore_focus = yes     # give the focus back to what had it
launcher = uwsm-app --  # prefix used to start apps
backend = auto          # auto (detect the compositor) or a backend name: hyprland

[app chat]
command = omarchy-launch-webapp https://web.whatsapp.com/
class = ^chrome-web\.whatsapp\.com__-Default$   # regex on the window class
monitor = Example Corp. Laptop Panel          # monitor DESCRIPTION, not "DP-1"
desktop = 1                                     # desktop 1-10 on that monitor
mode = tile                                     # tile | float | fullscreen
```

Per entry keys: `command`, `class`, `title` (regex, to tell windows of one app apart),
`monitor`, `desktop`, `mode`, `geometry` (`x y w h` in **percent**, float only),
`single` (reuse a window that is already open), `place = no` (only start it),
`timeout`, `enabled = no`, `url` (see below).

### Browser windows and their URL

For a normal Chromium-family browser window (Google Chrome, Chromium, Brave, Edge,
Vivaldi) `capture` writes the page of its **active tab**:

```ini
[app google-chrome]
command = google-chrome-stable --new-window
url = https://example.com/panel
class = ^google-chrome$
title = ^Panel
```

`apply` appends `url` to `command`, so the window opens with that page. The URL comes
from the browser's own session file (`~/.config/<browser>/<profile>/Sessions/`), read
only, matched to each window by the active tab's title. No debug port, no extension.
If the match is not certain (two open tabs with that title and different pages, the
session not written yet, an unknown browser) the entry gets a `TODO` comment instead of
a URL and capture says how many windows were left without one. Only the active tab is
kept, not the other tabs of the window. Web apps (`--app=`, `omarchy-launch-webapp`)
already carry their URL in `command` and are left alone. You can edit or clear the URL
by hand or in the configurator (field **URL** of the entry).

A browser window with no `url` opens without a page, so `check`, `apply --dry-run` and the
configurator's **Try** warn about it. In the configurator the **URL** field shows only for
these browser windows; when it is empty a warning sits under it and the app list marks the
entry **No URL**. Picking Google Chrome (or another of these browsers) in **+ Add app** gives
the class of its window and `--new-window`, and leaves the cursor in the URL field.

> **"Continue where you left off".** If the browser reopens its last session when it
> starts (`session.restore_on_startup = 1` in the profile's `Preferences`), the restored
> windows and the ones Snapboot opens add up: they may appear twice. `capture`, `check`
> and `apply --dry-run` (the configurator's **Try**) warn about it. Turn that setting
> off, or remove `url` from those entries and let the browser restore them.

## Design decisions

- **Monitors by description, not port.** `DP-1` changes when you move a cable;
  "Example Corp. Example Monitor 27 0000001" does not. Part of the description is enough, in any
  case (`monitor = Example Monitor 27`); an exact description always wins. If a name matches
  several monitors (two identical monitors), `snapboot check` and the log say so and the
  first one is used: write more of the description. If a monitor is missing, the app goes to the
  `fallback` monitor (or the first known one), keeps its desktop number, and the log says so.
- **Desktop N + monitor, not workspace id.** Omarchy gives each monitor a block of ten
  workspaces (`id = block * 10 + slot`) and keeps the block per monitor description in
  `~/.local/state/omarchy/monitors/workspaces`. Snapboot reads that file, so
  "desktop 2 of the external monitor" is the right workspace on any Omarchy setup, including the
  synchronized-desktops bindings. If the file is absent it derives the block from the
  monitor's active workspace.
- **Geometry in percent of the usable area** (monitor minus the bar), computed from the
  logical size (pixels / scale). A layout made on a 2560x1600 screen at scale 1.25 is
  reproduced on a 3440x1440 one.
- **Split inside a monitor.** Two tiled windows on an empty desktop split 50/50 (the first
  opened goes left). Any other proportion (60/40…) is done with two `float` entries and
  `geometry`; see `examples/two-monitors.conf`.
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

## Future: other compositors

Snapboot supports Omarchy / Hyprland only. Internally the compositor-specific code is behind
a small interface (`backends/hyprland.sh`), so a port is possible, but there is no plan or
date for one. The interface and notes on Sway, niri, KDE and GNOME are in
[docs/porting.md](docs/porting.md).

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

## Sharing a configuration

`snapboot export FILE` (or **Export…** in the configurator) writes a file that another person
can import on their computer with `snapboot import FILE` (or **Import…**).

- **Monitors go by model and place**, never by serial number: each monitor becomes a
  `[monitor N]` section with its model, its place from left to right (`order = 2/3`) and its
  size, and the apps say `monitor = @N`. On import, a monitor of the same model is used; if
  the models differ but the count is the same, they are matched left to right; otherwise the
  apps go to the fallback monitor. You can always choose by hand (`--map N=MONITOR`, or the
  list in the import window).
- **URLs are left out** by default, because a saved page can be private; `--keep-urls` (or
  unticking the box) keeps them. Comments, the `launcher` and the `backend` are never
  exported or imported: they belong to each computer.
- **Import never runs anything.** It checks the file first (a header with the format version,
  known sections and keys only, no control or hidden characters) and refuses it, changing
  nothing, if something is wrong. Then it lists the commands it will add, since Snapboot runs
  them at every login, and asks before writing (`--yes` to accept without a terminal). An
  app whose program is not installed here is added turned off, with a warning. Apps you
  already have are skipped, and a name that is taken gets a number. The previous file is
  kept in the backups folder.

## Security note

Capture and Add keep window titles, classes, monitor descriptions and other metadata
on one line. The configurator applies the same boundary. Snapboot normalizes line
breaks to spaces when matching windows too, and keeps Unicode text.

Snapboot never copies a running process's argument list. It uses installed desktop
entries or recognized browser launchers. If it cannot find a launcher, it leaves a
TODO. The entry can still place an open window. Set its **Command** to start it at
login. Use Merge to keep your existing commands when updating the layout.

On filesystems with Unix permissions, the configuration, backups, temporary files,
exports and logs are created owner-only (0600). Snapboot also tightens permissions
on the active config, UI state, current and rotated logs and managed backups when
used. Keep these in trusted directories. Use regular files owned by your account,
without symbolic or hard links. Network and shared mounts may ignore permissions.

Launch logs omit command lines and page URLs. Explicit previews, import reports,
titles, browser session URLs and commands can still contain private data. Review
layouts before sharing and only import commands you trust. **Older files are not
scrubbed.** Inspect old layouts, backups, logs, leftover temporary files and exports,
including synced copies. Remove sensitive content and rotate any exposed credentials.
Existing commands are never removed automatically. Review them before enabling login.

## Hyprland dispatchers used

All are Lua dispatchers from the official Hyprland 0.57 docs and are sent with
`hyprctl dispatch "hl.dsp...."`; windows are selected with `window = "address:0x..."`:
`window.move({workspace, follow=false})`, `window.move({x, y, relative=false})`,
`window.resize({x, y, relative=false})`, `window.float({action="on"|"off"})`,
`window.fullscreen({mode, action})`, `focus({window})`. `relative = false` is written out
so the values are absolute whatever the default is. Their effect on a live session is
still to be confirmed in the live test.

## Example: laptop with an external monitor

[`examples/two-monitors.conf`](examples/two-monitors.conf) is a made-up setup (a laptop
docked to an external monitor) that describes:

| Desktop | External monitor (3440x1440) | Laptop (2560x1600 @1.25) |
|---|---|---|
| 1 | Terminal + browser, half and half | Mail + a web app |
| 2 | Editor, project A | Editor, project B |
| 3 | Docs + wiki | Dashboard |

Entries marked `TODO` (the URLs of the wiki and the dashboard) are disabled until filled in.
It also shows `single`, `title`, `timeout`, a floating split and the `fallback` monitor.

## Versions

Snapboot uses [semantic versioning](https://semver.org/), applied **per release, not per
commit**. Every release has a normal MAJOR.MINOR.PATCH number; there are no `-beta` or `-rc`
suffixes. Whether a release is beta or stable depends on the channel it is published in,
not on its number. While the version is below 1.0: a new feature raises the second number
(0.1.0 → 0.2.0) and a fix raises the third (0.1.0 → 0.1.1). The first release was
`v0.1.0`. What changed in each release is in [CHANGELOG.md](CHANGELOG.md); unreleased work is
listed under «Unreleased».

The version lives in `VERSION` at the top of `bin/snapboot`. The tests check that it is
exactly equal to `pkgver` in `packaging/arch/PKGBUILD`.

### Preparing the Omarchy widget

Edit the widget in [snapboot-bar/](snapboot-bar/). Omarchy expects a manifest
at the repository root, so [frandevel/snapboot-bar](https://github.com/frandevel/snapboot-bar)
is a distribution copy. Keep its ID `io.github.frandevel.snapboot-bar`.
The generated files in `omarchy-plugin/` retain `snapboot.menu`, its entry point
and the absolute executable path used by local installs.

From the project root, run `tools/bar-dist.py sync` after changing the widget
or the app version. Review and commit the generated files with the source.
Use `tools/bar-dist.py check` to detect drift without writing. To stage a clean
copy with Python 3, put the catalog artwork in `snapboot-bar/preview.png` and run

```bash
dist=$(tools/bar-dist.py build) && tools/bar-dist.py verify "$dist"
```

The tool prints a new temporary directory. Distribute that directory, not
`snapboot-bar/` alone. It includes the manifest, widget, documentation, license,
artwork, executable copies of `bin/snapboot` and `bin/snapboot-ui`, the backend
and the application icons. Verification checks the file list, content and
executable permissions. Preserve the executable bits in Git. The tool never
updates a checkout or publishes. To test before the artwork is ready, add `--without-preview` to
both commands. Do not distribute that test copy.

## Tests

```bash
bash tests/run.sh
python3 tests/bar-dist.py
python3 tests/bar-widget.py  # optional, requires PySide6 (Qt Quick)
```

For a local Git clone using Omarchy's own add, validation and menu scripts,
point `OMARCHY_TEST_ROOT` at a trusted Omarchy checkout and run
`SNAPBOOT_TEST_GTK=1 xvfb-run -a python3 tests/bar-widget.py`. This opens the
bundled configurator on a private display with a temporary home. The shell
IPC, plugin enable action and Hyprland are simulated.

The main suite also checks the configurator's file model and, if `xvfb-run` and GTK 4 are available, starts the
window headless and drives it with keys. The pointer regression test uses libXtst
on a private Xvfb display (`bash tests/ui-detail.sh`). `tests/ui-run.sh "wait 800;shot out.png;quit"` runs it
with generic demo data and saves a screenshot.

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
- Packaging (AUR) and a live test of the bar icon on a real session.

## Licence

MIT, see [LICENSE](LICENSE).
