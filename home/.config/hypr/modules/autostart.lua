-- ╭──────────────────────────────────────────────────────────────────────────╮
-- │                                                                          │
-- │   A U T O S T A R T                                                      │
-- │   processes launched with the session                                    │
-- │                                                                          │
-- │   github.com/cajlat1kkk/cajlatland                                       │
-- │                                                                          │
-- ╰──────────────────────────────────────────────────────────────────────────╯

-- https://wiki.hypr.land/Configuring/Basics/Autostart/

-- Quickshell owns org.freedesktop.Notifications, so no separate notification
-- daemon runs: only one process can hold that bus name.
hl.on("hyprland.start", function()
    hl.exec_cmd("vars='WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP XDG_SESSION_TYPE DISPLAY QT_QPA_PLATFORMTHEME QT_QPA_PLATFORM GSK_RENDERER ELECTRON_OZONE_PLATFORM_HINT'; "
        .. "command -v dbus-update-activation-environment >/dev/null && dbus-update-activation-environment --systemd $vars 2>/dev/null; "
        .. "if command -v systemctl >/dev/null && systemctl --user list-jobs >/dev/null 2>&1; then "
        .. "systemctl --user import-environment $vars 2>/dev/null; "
        .. "systemctl --user start cajlatland-switcher.service 2>/dev/null || true; "
        .. "systemctl --user start cajlatland-media-tap.service 2>/dev/null || true; "
        .. "else command -v python3 >/dev/null && test -f \"$HOME/.local/lib/cajlatland-media-tap.py\" && nohup python3 \"$HOME/.local/lib/cajlatland-media-tap.py\" >/dev/null 2>&1 & fi")
    hl.exec_cmd("if command -v qs >/dev/null; then exec qs -d; elif command -v quickshell >/dev/null; then exec quickshell -d; fi")
    hl.exec_cmd("if command -v awww-daemon >/dev/null; then exec awww-daemon; elif command -v swww-daemon >/dev/null; then exec swww-daemon; fi")
end)

-- · plugins (see input.lua, look.lua), built by `./setup plugins`
--
-- Only reload once something is built: otherwise hyprpm shows a headers
-- notification on every login. Its store is per user under /var/cache.
--
-- A terminal on `./setup plugins`, which asks for the password hyprpm needs,
-- when an install run outside the session left them to this one, or when
-- they no longer load because Hyprland was updated under them. `hyprpm
-- reload` reports success either way; the plugin list is what says.
local apps = require("modules.programs")
hl.on("hyprland.start", function()
    hl.exec_cmd('s="${XDG_STATE_HOME:-$HOME/.local/state}/cajlatland"; '
        .. 'if test -f "$s/plugins-pending"; then r=$(cat "$s/plugins-pending"); '
        .. 'elif test -d "/var/cache/hyprpm/$USER" && { hyprpm reload; '
        .. 'hyprctl plugin list | grep -q "^no plugins loaded" && hyprpm list | grep -q true; }; then r=$(sed -n 3p "$s/version"); '
        .. 'else exit 0; fi; '
        .. 'test -x "$r/setup" && ' .. apps.terminal .. ' --hold "$r/setup" plugins')
end)

-- · polkit agent
--
-- The shell is the session's agent and asks on the island; it starts the
-- KDE agent itself if it cannot register, so none is started here.
