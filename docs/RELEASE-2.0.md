# Cajlatland 2.0.0

## Personalisation

![Style gallery](images/style-gallery.webp)

Open **Settings → Appearance → Style gallery**. Select a thumbnail and choose **Apply style**. Midnight, Sakura, Ocean, Forest, Bourbon, Monochrome, Frost, Nebula, Carbon and Sunset use the bundled wallpapers. Missing wallpapers disable their tiles. The first-run assistant includes the same gallery.

Applying a style updates the current profile's wallpaper, palette, shadows, surface styles, corner radius, accent saturation, clock and motion settings. Duplicate your profile first to preserve the entire previous combination. The gallery keeps pinned applications, keyboard shortcuts and widget positions. Scheduled day and night changes still apply.

**Desktop surfaces** offers rain, snow, a cursor glow and parallax for still wallpapers. These effects default to off. Game mode disables them. Liquid has an optional moving edge highlight. Actual window refraction requires the Hyprglass plugin. The Light palette affects settings and Switcher. The bar and dock keep their separate styles.

## Control centre

![Control centre layouts](images/control-layouts.webp)

Choose Compact, Bento, Liquid, Minimal or Dashboard to replace the current grid. Liquid also changes the bar surface. The existing editor supports moving and resizing individual blocks afterwards.

## Dock and island

- Group pinned apps in a folder and open them from its grid. Enable Trash to open the desktop trash through GIO.
- Launch animation, notification counters and live previews have independent switches. Badges count notifications from this session in history, so they may differ from an application's own unread count.
- A focused window can be minimised through its dock menu with running apps enabled. An outline and app icon animate to the dock. Open the menu again to restore a specific window.
- Notifications with a numeric value hint show progress in the island and over the matching dock icon while visible.
- The spectrum can use cover colours. Bluetooth connection notices include charge when the device reports it.

## Lock and login

Depth uses the bundled moonlit castle on landscape displays. Select it as the desktop or lock wallpaper. Enabling depth uses wallpaper instead of a desktop capture. Music and password entry hide the foreground. Weather and the notification count are optional. Message text stays hidden.

The login background changes blur as the sign-in form opens. Plymouth fades in the mark. GRUB colour defaults apply only without a configured theme or background and preserve explicit menu colours.

## Installation

Download both files to the same directory. Check the package before starting the installer as a regular user.

```bash
sha256sum --check cajlatland.run.sha256
bash cajlatland.run --check
bash cajlatland.run
```

The installer keeps modified local configuration files and places incoming changes beside them as .new files. Review these when upgrading, particularly changes to shared QML components.
