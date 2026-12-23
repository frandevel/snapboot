<p align="center">
  <img src="preview.png" alt="Snapboot: the Snapboot icon on the Omarchy bar" width="820">
</p>

<h1 align="center">Snapboot</h1>

<p align="center">
  Capture your window layout and apply it again from the Omarchy bar with one click.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/Omarchy-4.6.1-1f6feb" alt="Omarchy 4.6.1">
  <img src="https://img.shields.io/badge/version-0.3.0-8250df" alt="Version 0.3.0">
</p>

<p align="center">
  <a href="#features">Features</a> ·
  <a href="#install">Install</a> ·
  <a href="#usage">Usage</a> ·
  <a href="#uninstall">Uninstall</a> ·
  <a href="#faq-and-troubleshooting">FAQ</a>
</p>

## Features

- **One click on the bar** opens the [Snapboot](https://github.com/frandevel/snapboot)
  menu: **Capture current screen**, **Dry run (open nothing)** or **Apply now**.
- **No terminal needed.** The menu uses Omarchy's picker and desktop
  notifications.
- **Nothing runs in the background.** The widget runs the menu only when you
  click, and clicking only opens the menu.
- **Self-contained.** The app, visual configurator, icons and Hyprland backend ship with this plugin.

<p align="center">
  <img src="docs/images/menu.png" alt="The Snapboot menu with nine options, from Open the configurator to View log" width="820">
</p>

<p align="center">
  <img src="docs/images/flow.png" alt="From the bar icon to the menu and the layout applied" width="820">
</p>

## Versions

The app and widget share [one project](https://github.com/frandevel/snapboot)
and version. Edit [the widget source](https://github.com/frandevel/snapboot/tree/main/snapboot-bar)
there. The `snapboot-bar` repository is a distribution copy because Omarchy
needs the manifest at the repository root. Plugin updates include the app
and configurator. Any standalone copy stays separate.

## Requirements

Standard Omarchy 4.6.1 on Hyprland includes the runtime dependencies.
The plugin uses Bash, jq, hyprctl, flock, setsid, the Omarchy menu and
notify-send. The configurator needs Python 3, PyGObject, Pycairo, GTK 4
and libadwaita. On Arch, [system-config-printer](https://archlinux.org/packages/extra/x86_64/system-config-printer/)
pulls in Pycairo, PyGObject and libnotify, and
[Papers](https://archlinux.org/packages/extra/x86_64/papers/) pulls in GTK 4
and libadwaita. Minimal or customized installations may lack these libraries.
The plugin does not install system packages or fetch code at runtime.

## Install

Search for **Snapboot** in the Omarchy plugin catalog and install and enable
it. That's all. Omarchy may ask for confirmation or a bar position.
There is no extra setup script, sudo or PATH change. The plugin runs its
own copy even if an older Snapboot is on your PATH. It does not register
a global terminal command or a separate desktop launcher.

Alternatively, from a terminal:

```bash
omarchy plugin add https://github.com/frandevel/snapboot-bar.git --enable
```

Omarchy asks you to confirm and, in a terminal, which bar section to use
(right by default). If you added it without `--enable`, enable it later:

```bash
omarchy plugin enable io.github.frandevel.snapboot-bar --section right
```

Omarchy plugins run with your user permissions. Review the downloaded files
before you enable the widget.

> [!IMPORTANT]
> If both widgets are on the bar, the local icon takes precedence. To switch
> to the catalog widget, disable the local one with
> `omarchy plugin disable snapboot.menu`, or remove that old integration with
> `snapboot uninstall --bar`. Skip this on a fresh install.

## Usage

Left-click the Snapboot icon on the right of the bar. The Snapboot menu opens
with these options:

| Option | What it does |
| --- | --- |
| Open the configurator | Opens the included Snapboot configurator. |
| Start at login: yes / no | Turns starting Snapboot at login on or off. |
| Capture current screen | Replaces the configuration with what is on screen now, after you confirm. A backup is kept. |
| Dry run (open nothing) | Tells you in a notification how many apps would start and windows would be placed, without opening anything. Only counts go to the log. |
| Apply now | Applies the saved layout now. |
| Add active window | Adds the focused window to the configuration. |
| Remove app | Removes an entry from the configuration. |
| Edit configuration | Opens the configuration file in your editor. |
| View log | Opens the Snapboot log. |

The widget runs its own `bin/snapboot menu --gui` on demand. It uses your
existing Snapboot layout (`~/.config/snapboot/snapboot.conf` by default).
Opening the menu creates a starter file only if none exists. The bar switch
is read-only in this configurator because Omarchy manages the icon.

The bundled app keeps captured fields on one line and never copies process
arguments. If no launcher is known, set **Command** in the configurator. Existing
windows can still be placed. Layouts and logs use owner-only Unix permissions.
Review old logs, backups and exports for secrets and rotate exposed credentials.
An older standalone installation or login entry must be updated separately.

**Start at login** stays off on a fresh install. Turning it on adds a managed
block to Hyprland's `autostart.lua` with the full plugin executable path.
Existing login entries are not migrated. If you want to switch an existing
Snapboot login entry to the bundled app, turn it off and back on from the
plugin menu.

## Uninstall

If you enabled **Start at login** through this plugin, turn it off before
removing the plugin. Omarchy removes the plugin directory without running
a Snapboot cleanup hook. Disabling the bar button alone does not stop login
startup.

```bash
omarchy plugin disable io.github.frandevel.snapboot-bar
omarchy plugin remove io.github.frandevel.snapboot-bar
```

Removal deletes the bundled app and widget. Your saved layout and any
standalone installation stay in place.

If you disabled the local icon and want it back, run
`omarchy plugin enable snapboot.menu`. If you removed it, use
`snapboot install --bar` instead.

## FAQ and troubleshooting

<details>
<summary><b>I click the icon and the menu does not appear</b></summary>

Run the same command in a terminal to see its output:

```bash
"$HOME/.config/omarchy/plugins/io.github.frandevel.snapboot-bar/bin/snapboot" menu --gui
```

Check that the plugin directory allows execution and both files in `bin/`
are executable. Standard Git installs preserve these permissions. A manually
extracted archive or a filesystem mounted with `noexec` may prevent startup.

</details>

<details>
<summary><b>I have both widgets installed</b></summary>

The local widget takes precedence on Omarchy 4.6.1. To use the catalog widget, run
`omarchy plugin disable snapboot.menu`, or `snapboot uninstall --bar`.

</details>

## Tests

Check the plugin folder against the Omarchy manifest schema:

```bash
omarchy plugin validate .
```

## License

Part of [Snapboot](https://github.com/frandevel/snapboot).
Copyright © 2026 Snapboot contributors. Distributed under the [MIT License](LICENSE).
