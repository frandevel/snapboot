# Changelog

All notable changes to Snapboot are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the versioning follows the rule in
the «Versions» section of the README.

## [Unreleased]

## [0.3.1] - 2026-12-23

### Security

- Window titles and other metadata stay on one line in captured and edited layouts.
  Restoring windows uses the same normalization.
- Capture no longer copies process arguments. Set a command for unknown launchers.
  Launch logs omit commands and URLs. Layouts, backups and logs use owner-only
  permissions. Check older files for secrets before using or sharing them.

## [0.3.0] - 2026-12-22

### Added

- The configurator shows the Snapboot version next to its title.

### Changed

- Installing and enabling the Omarchy plugin includes Snapboot, its visual
  configurator, icons and Hyprland backend. The plugin runs its own version
  even with an older one on PATH. Login startup is opt-in and supports plugin
  paths containing spaces. Existing layouts and login entries stay in place.

- The Omarchy catalog, plugin details and bar tooltip now say **Snapboot**.
  The widget shares the app's source tree and version. Both plugin IDs still
  work, and the catalog button hides when the local button is on the bar.

### Fixed

- Clicking an app in the list or on the map now opens its details even when it is already selected or a settings field has focus. Browser URLs use the full panel width. Use **‹ Settings** to go back.

## [0.2.1] - 2026-12-22

### Fixed

- The configurator no longer stays on “Exporting…” if a command prints a non-UTF-8 diagnostic after writing the file. Unexpected worker errors now release the busy state and report failure so you can retry.

## [0.2.0] - 2026-12-22

### Added

- Browser windows without a page: a Chromium-family browser entry with no `url` (not a web app) gets a warning in `check`, `apply --dry-run` and the configurator's **Try**. In the configurator the URL field shows only for browser windows, with a warning under it while it is empty, and the app list marks those entries «No URL».

### Fixed

- Configurator: on Hyprland it now always opens floating and centred on the active monitor, sized to it, instead of taking a tile. A tile moved the other windows around, so «Capture what is on screen» could save a layout that was not yours. The rule lasts only for the session and does not touch your Hyprland configuration.
- Capture never saves the configurator's own window, also when you capture from the bar menu or a terminal while it is open (before, only a capture started from the configurator left it out). The other windows come out as if it were not there.
- `snapboot export` exited with an error when every monitor in the configuration was connected, although the file was written; the configurator then said «Export failed».
- Configurator: picking Google Chrome in **+ Add app** gave the class `^Google-chrome$` from its launcher file, which never matches its window (`google-chrome`), and a command without `--new-window`, so the page opened in a tab of a window that was already open. It now gets the window's class and `--new-window`, like `capture` writes it.
- Configurator: the right panel no longer gets cut off in narrow windows or tiles. It folds and unfolds with the button in its header or `F9` (the choice is remembered), and the toolbar, key hints and both panels wrap or shorten long text with a tooltip instead of hiding controls; when space is short the canvas shrinks.

## [0.1.0] - 2026-12-20

### Added

- App launcher at login: opens each app and puts it on its monitor, desktop and size (tiled, floating or fullscreen).
- Commands `capture`, `apply`, `import`, `check`, `list`, `add` and `remove`, with a preview (`apply --dry-run`) that changes nothing.
- Monitors are identified by their description, not by their port, so the layout still works if you plug a cable into another port.
- Support for Omarchy / Hyprland, with the compositor-specific part kept apart in `backends/`.
- `capture --merge` to add what is on screen to your configuration, and `apply --dry-run --json` to read the plan from other programs.
- Visual configurator (`snapboot-ui`): editor, canvas with your monitors, detail view for each app, drag between monitors and desktops, move and resize floating windows, and a live trial.
- Menu without a terminal and a bar icon for Omarchy, with switches for «Start at login» and «Bar icon».
- Application launcher entry and a welcome screen when there is no configuration yet.
- `snapboot status` (also `--json`) shows the state of the configuration, the login start, the bar icon and the configurator.
- One single package that includes the interface, the launcher entry and the icons.
- Arch Linux / Omarchy packages (`snapboot` and `snapboot-git`) in `packaging/arch`.
- Browser windows reopen with the address of their active tab (a «URL» field in the configurator).
- A warning when the browser restores its last session and may open extra windows.
- «+ Add app» opens a picker like the Omarchy launcher: search your installed apps (web apps and Flatpak included) or your open windows, and Snapboot fills in the command and the window class for you. «Custom…» still lets you write the command yourself.
- Share your configuration as a file: `snapboot export` / `snapboot import` and «Export…» / «Import…» in the configurator. Monitors go by model and place, URLs are left out unless you keep them, and import checks the file, shows the commands it will add and runs nothing.

### Changed

- The example configuration is now generic.

### Fixed

- Capturing or adding an app no longer includes Snapboot's own window.
- In the configurator, Delete removes the selected app instead of erasing letters of its name; inside a text field, Delete and Backspace still edit.
- Opening an app's detail no longer leaves the cursor in the «Name» field (only when adding a new app).
- When it finishes, the focus always returns to the right window, even if the last app is slow to open.

[Unreleased]: https://github.com/frandevel/snapboot/compare/v0.3.0...HEAD
[0.3.0]: https://github.com/frandevel/snapboot/compare/v0.2.1...v0.3.0
[0.2.1]: https://github.com/frandevel/snapboot/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/frandevel/snapboot/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/frandevel/snapboot/releases/tag/v0.1.0
