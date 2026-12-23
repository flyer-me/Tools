# CachyOS fcitx5 Chinese Input Fix

## Purpose

Fixes fcitx5 Chinese input on a fresh CachyOS KDE Plasma Wayland installation:

- Injects `GTK_IM_MODULE`, `QT_IM_MODULE`, `XMODIFIERS` and `SDL_IM_MODULE` into the systemd user session via `environment.d`, so Steam (CEF/XWayland) and other XWayland apps can switch input methods and commit Chinese text.
- Configures KDE KWin to use fcitx5 on Wayland and sets the default fcitx5 layout group to `keyboard-us` + `pinyin`.
- Makes the candidate window follow the system light/dark color scheme and accent color, using KDE Breeze Dark/Light colors.

This tool intentionally does not include Chrome-specific configuration.

## Scripts

- `scripts/cachyos-fcitx5-setup.sh`: idempotent setup script; installs missing fcitx5 packages, writes user configuration, applies the environment to the current systemd user session, and backs up existing configuration before modifying it.

## Run

```bash
bash ./scripts/cachyos-fcitx5-setup.sh
```

Run as a normal user (not root). After the script finishes, log out and log back in (or reboot), then fully quit and reopen Steam.

Backups are written to `~/.config/fcitx5/backup-<timestamp>/`.

## Risk Notice

- Requires administrator privileges only when missing packages are installed (`sudo pacman -S` for `fcitx5`, `fcitx5-chinese-addons`, `fcitx5-gtk`, `fcitx5-qt`).
- Modifies the current user's configuration: `~/.config/environment.d/50-fcitx.conf`, `~/.config/plasma-workspace/env/fcitx.sh`, `~/.config/kwinrc`, `~/.config/fcitx5/` and `~/.local/share/fcitx5/themes/`.
- Updates the running systemd user environment via `systemctl --user set-environment`; new applications inherit the new input-method variables immediately.
- Existing files are backed up automatically; restore them from the backup directory to roll back, then log in again.
- Intended for CachyOS with KDE Plasma Wayland; other desktop environments are not covered.
