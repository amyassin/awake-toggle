# AwakeToggle

A macOS menu bar app that toggles system sleep on/off with a single click.

**Sun icon** = sleep disabled (awake mode) · **Moon icon** = sleep allowed (normal)

## Install

```bash
./awake-toggle.sh install
```

This compiles a native Swift menu bar app, installs it to `/Applications/AwakeToggle.app`, and launches it.

## Uninstall

```bash
./awake-toggle.sh uninstall
```

Removes the app, re-enables sleep, and cleans up the sudoers rule.

## How it works

- **Left-click** the menu bar icon to toggle between awake and normal mode
- **Right-click** for status and quit
- Uses `pmset disablesleep` under the hood, backed by `caffeinate` to keep the display alive
- On personal Macs: sets up a passwordless sudoers rule so toggling is instant
- On managed Macs (MDM): falls back to the native macOS auth dialog automatically

## Requirements

- macOS 13.0+
- Xcode Command Line Tools (`xcode-select --install`)

## Start at login

System Settings > General > Login Items > add AwakeToggle

## License

MIT
