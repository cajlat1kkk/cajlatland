<p align="center">
  <img src="docs/images/cajlatland-logo.webp" width="104" height="104" alt="Cajlatland logo">
</p>

<h1 align="center">Cajlatland</h1>

<p align="center">A customizable Wayland desktop for Arch Linux, built with Hyprland and Quickshell.</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#gallery">Gallery</a> ·
  <a href="#shortcuts">Shortcuts</a> ·
  <a href="#cajlatland-switcher">Switcher</a> ·
  <a href="#troubleshooting">Troubleshooting</a>
</p>

![Cajlatland desktop with a top bar, a centered clock, an application dock and a moonlit castle wallpaper](docs/images/desktop.webp)

## Install

On an up-to-date Arch Linux system, sign in as a regular user with `sudo` access. You need Git to install from source. Run the command from a terminal in your existing Hyprland session or from a TTY.

```bash
git clone https://github.com/cajlat1kkk/cajlatland.git && cd cajlatland && ./install.sh
```

The installer brings in the required packages, copies the configuration and backs up files it replaces. After installation, sign out and choose **Hyprland** at the login screen. If Hyprland prompts you to build its plugins on first login, follow the prompt.

The full installation includes **Kitty with Zsh and Fastfetch**, **Nautilus with 7-Zip actions**, **Firefox**, **Telegram Desktop**, **btop** and **ONLYOFFICE Desktop Editors**. ONLYOFFICE is installed from Flathub if it is missing. The system setup also handles NetworkManager, BlueZ, and CUPS with Avahi, while respecting the network manager already in use.

<details>
<summary>Install from a release or install just the shell</summary>

Download the installer and its checksum from [GitHub Releases](https://github.com/cajlat1kkk/cajlatland/releases/latest). Run the following command from the download directory.

```bash
sha256sum --check cajlatland.run.sha256 && bash ./cajlatland.run --check && bash ./cajlatland.run
```

For the shell and Hyprland configuration, use `./setup install --shell-only` from the checkout. Run `./setup report` to see which packages, system files and extras are outside that installation mode.

</details>

### Installation profiles

Preview the package list and check prerequisites before choosing a profile. Installation repeats the checks automatically.

```bash
./setup preflight --profile standard
./setup install --profile standard
```

| Profile | Included |
| --- | --- |
| `minimal` | Hyprland, Quickshell, Kitty and core dependencies. Same as `--shell-only`. |
| `standard` | Core, desktop apps, Switcher, system configuration and plugins. Skips AUR and extras. |
| `developer` | Standard plus Neovim, language tools, Lua, inotify-tools and Docker. |
| `gaming` | Standard plus Steam, MangoHud, Gamescope and GameMode. Requires the multilib repository. |
| `full` | The original complete pacman list including QEMU and editor tools, AUR and extras. Docker and the gaming packages are separate. |
| `custom` | Start with full and select components in the terminal menu with `./setup install --profile custom`, or use skip flags with `--noconfirm`. |

```bash
./setup install --profile custom --skip-aur --skip-plugins --skip-extras
./setup install --profile minimal --portable
```

Use `--skip-packages` or `--skip-system` to omit package installation or system files. Portable mode skips both, plugins and extras. Install desktop dependencies yourself in this mode. A portable installation outside the minimal profile still uses Git to fetch Oh My Zsh and its plugins.

On a fresh Arch installation, `./install.sh` and the release installer use the full pacman list with AUR and extras disabled. Both accept `--profile NAME`. Run `./setup preflight` to inspect the saved choices. A value of `1` on the skip line means that step is disabled.

The installer remembers the profile, portable mode, skip flags and AUR helper in `$XDG_STATE_HOME/cajlatland/install-plan` (normally under `~/.local/state`). Selecting a profile explicitly resets these choices. Switching profiles leaves previously installed packages in place. Older installations recorded only shell-only mode. Repeat any previous skip flags or `--portable` on the first install or update with this version.

## Personalisation

[What’s new in Cajlatland 2.0](docs/RELEASE-2.0.md)

Open **Appearance → Style gallery** for ten coordinated desktop looks. **Control Centre** includes five ready-made layouts. Each choice updates the current profile.

![Cajlatland style gallery](docs/images/style-gallery.webp)

![Desktop surface controls in the Light settings palette](docs/images/desktop-surfaces.webp)

Open **Settings → Appearance → Desktop surfaces** to apply Classic, Glass or Liquid to the bar, widgets and dock together. Each layer retains its own controls. Game mode temporarily disables glass. The sliders adjust corner radius, shadow strength, Liquid edge lighting and shell accent saturation. Enable shadows on the layers where you want them.

- **Highlights and selections** follow the current wallpaper, even with a fixed palette. Launcher and notification text stays white.
- **Settings palette** changes the settings windows and Switcher. Adaptive follows the accent. Graphite, Light and OLED use fixed surfaces.
- **Settings background opacity** adjusts the window backdrop from 80% to 100%. Cards stay opaque. Blur depends on Hyprland.
- **Appearance → Type** offers Compact, Default and Comfortable density. Compact uses the original font sizes.
- **Appearance → File manager** previews Nautilus with the current wallpaper, opacity and sidebar shading. The preview approximates compositor blur.
- **Focus mode** hides the dock and widgets and silences non-critical notifications. Switching it off restores their previous settings.
- **Dock → Live window previews** shows one unambiguous running window after a short hover. This is off by default. It pauses during shell recording, capture, screen lock and game mode.
- **Island → Notifications** offers two optional PipeWire sounds. The default is silent.

Use Tab and Shift+Tab to move between controls, then Enter or Space to activate a focused button, switch or style tile. Press Enter in settings search to jump to a matching section or tab.

![Notification sounds in the Graphite settings palette](docs/images/notification-tones.webp)

## Gallery

| Settings | Keyboard shortcuts |
| --- | --- |
| [![Appearance settings for the Nautilus file manager](docs/images/settings.webp)](docs/images/settings.webp) | [![Cajlatland keyboard shortcut editor with search and categories](docs/images/shortcuts.webp)](docs/images/shortcuts.webp) |
| The file manager has its own background style, opacity and sidebar settings. | Search for an action and assign a shortcut in the same window. |

<p align="center">
  <a href="docs/images/installer.webp"><img src="docs/images/installer.webp" width="740" alt="Cajlatland terminal installer with a mint-colored ASCII cat and the setup menu"></a>
</p>

## Using the desktop

- **Top bar and central island** show workspaces, the clock, keyboard layout, volume and battery. Click the island for quick settings, media, calendar and notifications.
- **Application dock** hides when a window is open. Move the pointer to the center of the bottom edge to reveal it.
- **Appearance** lets you add your own desktop and lock-screen wallpapers, choose the terminal greeting scene, and set translucent backgrounds for Kitty and Nautilus separately.
- **Language and input** settings cover interface language, keyboard layouts, mouse and touchpad gestures, timezone and clock format.
- **Nautilus archives** are available under **7-Zip** in the context menu. Select a file or folder to create a `.7z` or `.zip` archive alongside it.

## Shortcuts

| Action | Shortcut |
| --- | --- |
| Open the application launcher | Tap **Super** |
| Open the terminal | **Super + Enter** |
| Open the file manager | **Super + E** |
| Open quick settings | **Super + A** |
| Move the focused window to another workspace | **Super + Shift + number** |
| Resize the focused window | **Super + Alt + arrow key** |
| Lock the screen | **Super + L** |

Open **Settings → Keyboard Shortcuts** to change bindings and choose which apps open for shortcut actions. Set the keyboard layout switch in **Settings → Keyboard**. **Alt + Shift** is one of the available combinations.

## Cajlatland Switcher

<p align="center">
  <a href="docs/images/switcher.webp"><img src="docs/images/switcher.webp" width="620" alt="Cajlatland Switcher with controls for automatic correction, test input and settings"></a>
</p>

Switcher runs in the background and corrects Russian and English typing in compatible Wayland and IBus text fields. Type `ghbdtn` and press **Space** to try automatic conversion to **привет**. The correction runs locally.

| Gesture | Action |
| --- | --- |
| Tap **Shift** | Change the active layout |
| Tap **Shift** twice | Convert selected text or the last word |
| Press both **Shift** keys | Pause or resume automatic correction |
| Hold **Shift** | Use Shift for capitalization and shortcuts |

Open **Cajlatland Switcher** from the app launcher to test typing and manage app exclusions. Password fields and terminals are protected. The installer configures GTK/IBus support for Yandex Browser under XWayland. Fully restart the browser after installation to load that configuration.

[Switcher source and documentation](home/.local/share/cajlatland-switcher) · [Standalone Switcher repository](https://github.com/cajlat1kkk/cajlatland-switcher)

## Updates and local changes

Use **Settings → System → Updates**, or run `./setup update` from the checkout. Git installations pull from the checkout's upstream branch. Standalone installations check GitHub Releases and download the latest stable installer when a newer release is available. The updater verifies its SHA-256 checksum and release tag before applying the saved choices. Older standalone installers need a one-time manual upgrade using the release instructions above. If an installed file has your edits, the updater saves the incoming copy beside it with a `.new` suffix. Look in `~/.local/state/cajlatland/backups/` for files saved during installation.

| Customize | Source |
| --- | --- |
| Window rules, keybindings and autostart | [Hyprland modules](home/.config/hypr) |
| Panels, dock and settings | [Quickshell configuration](home/.config/quickshell) |
| Default desktop preferences | [Default settings](home/.local/share/cajlatland/default-settings.json) |
| File manager theme and archive actions | [Nautilus extensions](home/.local/share/nautilus-python/extensions) |
| Login screen, boot splash and system defaults | [System configuration](system) |
| Package lists | [Repositories and AUR](packages) |

Run `./setup check` to validate configuration edits. Run `./packaging/build.sh` to build `dist/cajlatland.run`, then `bash dist/cajlatland.run --check` to verify the archive.

## Troubleshooting

Open **Settings → System → Diagnostics** to check the panel, Switcher, screen-sharing portal, audio, Wi-Fi and Bluetooth. The report lists versions and service states.

If the panel is missing, use the commands below from a terminal in your Hyprland session.

```bash
cajlatland doctor
cajlatland doctor --repair-panel
```

Recovery can start Quickshell, show a hidden panel and restore missing panel files when their checksums match the installed copy.

## About

Cajlatland is an open-source project maintained by **cajlat1kk**. It incorporates work from [M4OS](https://github.com/mylinuxforwork/dotfiles) and Andreu Massanet. The desktop configuration is distributed under [GPL-3.0](LICENSE).

[GitHub](https://github.com/cajlat1kkk) · [VK](https://vk.ru/ilyshalaev) · [Telegram](https://t.me/IlyShalaev)


## Release automation

Pushes to `main` run the test suite, verify the installer and test the install, update and uninstall cycle on Arch. After both jobs pass, GitHub Actions publishes the installer and its SHA-256 checksum. An untagged commit increments the patch version. Push an explicit `vMAJOR.MINOR.PATCH` tag together with the commit for a minor or major release.

To retry publication, run **Actions → Release → Run workflow** on `main`. A tagged commit reuses its version. Existing assets must match the verified build. Pull requests and pushes to `dev` only run checks.
