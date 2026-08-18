# setup-nemo

[![Bash](https://img.shields.io/badge/Language-Bash-4EAA25?logo=gnu-bash&logoColor=white)](https://www.gnu.org/software/bash/)
[![Platform: Linux](https://img.shields.io/badge/Platform-Linux-FCC624?logo=linux&logoColor=black)](https://www.linux.org/)

[Deutsche Version](README.de.md)

## Table of Contents

- [About](#about)
- [Supported Distributions](#supported-distributions)
- [Requirements](#requirements)
- [Installation](#installation)
- [How It Works](#how-it-works)
- [Safety and Idempotency](#safety-and-idempotency)
- [Limitations](#limitations)
- [Credits](#credits)

## About

`setup-nemo` is a Bash script that installs the Nemo file manager on Linux and configures it as your default file manager. The script handles multiple desktop environments and Linux distributions to ensure Nemo is set as the default handler for directory-related file operations.

The script:
- Detects and uses your system's package manager (rpm-ostree, apt-get, dnf, pacman, or zypper)
- Installs Nemo if it is not already installed
- Sets Nemo as the default file manager via `xdg-mime`
- Configures desktop-environment-specific shortcuts to launch Nemo when your DE's "Open File Manager" or Home folder shortcut is used

## Supported Distributions

The script supports any Linux distribution with one of these package managers:

- **Atomic/Immutable Fedora variants** (`rpm-ostree`) — Fedora Silverblue, Kinoite, Bazzite, uCore, and other `rpm-ostree`-based systems
- **Debian/Ubuntu** (`apt-get`)
- **Fedora/RHEL** (`dnf`)
- **Arch/Manjaro** (`pacman`)
- **openSUSE** (`zypper`)

The script checks for `rpm-ostree` first, so on atomic Fedora variants (where both `rpm-ostree` and `dnf` may exist), the script correctly uses `rpm-ostree` instead of `dnf` for package installation.

Other package managers (such as `yum`, `apk`) are not currently handled.

## Requirements

- Bash 4.0 or later
- `sudo` access for package installation
- `xdg-mime` (usually available by default on desktop Linux systems)
- One of the supported package managers

## Installation

Clone or download this repository and run the script:

```bash
./install.sh
```

The script is interactive and designed for local-machine use. Do not run the script itself as root; it will call `sudo` internally when needed for package installation.

The script is idempotent: it is safe to run it multiple times. It checks whether Nemo is already installed and whether it is already set as the default file manager, and skips those steps if they are already complete.

## How It Works

The script is verbose and explanatory. It logs not just the actions it takes, but *why* each step happens — for example, why `rpm-ostree` is chosen over `dnf` on atomic systems, why Nemo isn't usable until reboot on those systems, or why a setting is left untouched because it is a custom user value. It also logs before-and-after values for every configuration change (xdg-mime default, XFCE helpers.rc, gsettings values), not just confirmation that a change was made.

### Default File Manager (All Desktops)

The script sets Nemo as the default handler for `inode/directory` (folder/directory MIME type) using `xdg-mime`. This is the standard mechanism that most desktop environments respect for file manager selection.

### Atomic/Immutable Distributions (rpm-ostree)

On atomic Fedora variants (Silverblue, Kinoite, Bazzite, uCore, and similar `rpm-ostree`-based systems), `rpm-ostree install` layers the Nemo package onto a new ostree deployment. This means Nemo is **not** available in the currently running session immediately after installation — only after you reboot into the new deployment.

When the script detects `rpm-ostree`, it:

1. Runs `rpm-ostree install -y nemo` to layer Nemo onto a new deployment
2. Explains why Nemo isn't usable yet: the package went into a new, inactive deployment rather than the currently booted filesystem
3. Tells you that the new deployment is already staged and requires no further `rpm-ostree` command (it will be selected automatically on next boot; optionally run `rpm-ostree status` in a terminal to confirm it is pending)
4. Gives you concrete reboot instructions: use your desktop environment's own Reboot/Restart menu option, or run `systemctl reboot` in a terminal
5. Tells you to re-run `./install.sh` after logging back in — this is safe and expected, since `nemo` will now be on `PATH`, and the script will skip the installation and proceed directly to setting Nemo as the default file manager and configuring desktop-specific shortcuts
6. Exits cleanly with status 0 (this is expected success, not a failure)

### XFCE

On XFCE, the script updates `~/.config/xfce4/helpers.rc` to set `FileManager=nemo.desktop`. This configuration is used by XFCE's "Open File Manager" shortcut (which runs `exo-open --launch FileManager`). The script creates the directory and file if they do not exist and preserves all other settings.

**Note:** This XFCE integration has been implemented according to XFCE's documented `helpers.rc` format but has not been tested end-to-end on a live XFCE system.

### GNOME, Cinnamon, MATE, Unity, Budgie

On these desktops, the script uses `gsettings` with dynamic schema and key discovery. It searches for a default-file-manager setting and, if found and the current value is empty or a known file manager, sets it to Nemo. It also checks for a media-keys `home` key: if that key launches a command (not a keyboard binding), the script applies the same logic.

**Note:** On GNOME in the development environment, this script was verified to correctly detect that there is no default-file-manager schema (GNOME relies entirely on `mimeapps.list`/`xdg-mime`) and that the media-keys `home` key is a keyboard binding (not a command), so no `gsettings` changes are made. Cinnamon and MATE have not been tested on live systems.

### GNOME Shell Dock/Favorites

The `xdg-mime` default alone does not affect GNOME Shell's dock/taskbar (the "favorites" list). The dock pins apps by desktop-file ID directly and launches that exact ID regardless of the `inode/directory` MIME default. If another file manager is already pinned to the dock and Nemo is not, the script replaces it in place with `nemo.desktop`, preserving its position and all other pinned apps.

This mechanism only operates if:
- The `org.gnome.shell` schema and its `favorite-apps` key are detected on the system (gate on the schema itself, not on desktop environment labels, so it applies specifically to GNOME Shell)
- Exactly one recognized file manager entry is pinned (if zero or more than one are found, the script leaves the dock alone rather than guessing)
- Nemo is not already pinned

**Note:** This GNOME Shell dock-favorite swap was verified end-to-end in the development environment (Fedora Silverblue, GNOME Shell): `org.gnome.Nautilus.desktop` was confirmed pinned with `nemo.desktop` absent, and after running the script it was confirmed swapped to `nemo.desktop`.

### KDE Plasma

On KDE, the script relies on the `xdg-mime` default set above and logs a note that you may need to verify or set Nemo manually under **System Settings > Default Applications** if KDE does not pick it up automatically.

**Note:** The script does not write any KDE-specific configuration files.

### Other Desktop Environments

For unrecognized desktop environments, the script relies on the `xdg-mime` default and logs a message to that effect.

### The "Files" Naming Collision

Nemo's upstream `.desktop` file ships with `Name=Files` by design — Nemo was built as a drop-in Nautilus/"Files" replacement for Cinnamon. On a system where both Nautilus and Nemo are installed side by side (not Nemo's typical deployment target, but possible when layering Nemo onto stock GNOME), both apps will appear labeled "Files" in the application menu and search results, distinguishable only by icon.

At the end of a successful installation, the script checks the actual installed `nemo.desktop` file and, if its `Name=` field reads `Files`, also checks whether a colliding `org.gnome.Nautilus.desktop` or `nautilus.desktop` file is present with the same label. Only when both are confirmed does it log a note explaining this, and suggests launching Nemo via `nemo` in a terminal or by opening a folder directly to confirm which application you're starting.

Renaming Nemo away from "Files" was considered but intentionally not implemented — the project's stance is to leave Nemo's official branding intact and instead fix the underlying user-facing bug (the dock icon behavior covered above in the GNOME Shell Dock/Favorites section).

## Safety and Idempotency

**Safe to re-run:** The script checks the current state before making any changes. It skips installation if Nemo is already on `PATH`, skips setting the default if Nemo is already the default, and skips desktop-specific configuration if it is already applied or if the required settings cannot be verified.

**Verification before write:** The script never overwrites a configuration value unless it recognizes the current value as a known file manager. Unknown or custom values are left untouched, with a log message explaining why.

**Does not require root:** Do not run the script as root. It will call `sudo` internally for package installation. Running it as your regular user is the correct approach.

**Uses temporary files safely:** File updates (such as the XFCE `helpers.rc` modification) use temporary files and atomic moves, with cleanup on exit via shell traps.

## Limitations

- **Verified on atomic Fedora + GNOME:** The script has been executed end-to-end on Fedora Silverblue with GNOME Shell, confirming the `rpm-ostree` installation flow, the post-reboot re-run, the `xdg-mime` default being set, and the GNOME Shell dock-favorite swap all work correctly. The `Name=Files` collision detection was also verified live in this environment.
- **Unverified on other systems:** The XFCE, KDE, Cinnamon, and MATE branches are implemented according to their documented configuration formats and have been syntax-checked, but have not been executed end-to-end on live systems of those types.
- **Distro-specific package names:** This script assumes the Nemo package is named `nemo` in all supported package managers. If your distribution names or packages it differently, the script will fail.
- **Desktop detection:** Desktop environment detection relies on `$XDG_CURRENT_DESKTOP` and `$DESKTOP_SESSION` environment variables. If your DE does not set these correctly, it may not be detected.

## Credits

This project uses:

- **Bash** — for scripting and command execution
- **xdg-mime** — for setting standard MIME type associations
- **gsettings** — for probing and configuring GNOME/Cinnamon/MATE/Unity/Budgie file manager settings
- **xfce4-helpers** — for XFCE file manager configuration
- **Nemo** — the excellent file manager from the Cinnamon project

