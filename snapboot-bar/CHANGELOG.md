# Changelog

## [Unreleased]

## [0.3.1] - 2026-12-23

### Security

- Window titles and other metadata stay on one line in captured and edited layouts.
  Restoring windows uses the same normalization.
- Capture no longer copies process arguments. Set a command for unknown launchers.
  Launch logs omit commands and URLs. Layouts, backups and logs use owner-only
  permissions. Check older files for secrets before using or sharing them.

## [0.3.0] - 2026-12-22

### Changed

- Installing and enabling the Omarchy plugin includes Snapboot, its visual
  configurator, icons and Hyprland backend. The plugin runs its own version
  even with an older one on PATH. Login startup is opt-in and supports plugin
  paths containing spaces. Existing layouts and login entries stay in place.

- Search for **Snapboot** in the catalog. The listing, bar tooltip and notifications use the same name. The plugin ID is unchanged.
- The widget now lives in the Snapboot project. This distribution copy shares its version. The local icon takes precedence if both widgets are on the bar.

## [0.2.1] - 2026-12-22

The widget now follows Snapboot’s version numbering. The widget is unchanged. Install Snapboot separately to get the export fix.

## [0.1.0] - 2026-12-21

### Added

- Clicking the icon on the Omarchy bar opens the graphical Snapboot menu.
- If Snapboot is not found, a desktop notification appears.
