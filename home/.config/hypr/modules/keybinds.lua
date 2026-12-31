-- ╭──────────────────────────────────────────────────────────────────────────╮
-- │                                                                          │
-- │   K E Y B I N D S                                                        │
-- │   keyboard and mouse bindings                                            │
-- │                                                                          │
-- │   github.com/cajlat1kkk/cajlatland                                       │
-- │                                                                          │
-- ╰──────────────────────────────────────────────────────────────────────────╯

-- No bind uses /, ., ' or `: they are shifted or dead keys on a Spanish layout.

local apps    = require("modules.programs")
local mainMod = "SUPER"


-- ── PROFILE KEYS ────────────────────────────────────────────────────────────

-- The shell writes the active profile's bindings to keys.tsv
-- (description<TAB>combination, empty = unbound) and reloads Hyprland when
-- they change. Descriptions are the keys, so renaming one drops its binding
-- from every profile. The combinations below are the fallback.
local function profile_keys()
    local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
    local keys  = {}
    local file  = io.open(state .. "/quickshell/keys.tsv")
    if not file then
        return keys
    end
    for line in file:lines() do
        local description, combination = line:match("^([^#\t][^\t]*)\t(.*)$")
        if description then
            keys[description] = combination
        end
    end
    file:close()
    return keys
end

local keys = profile_keys()

-- A combination written the way any spelling of it compares.
local function normal(combination)
    return (combination:upper():gsub("%s", ""))
end

-- Combinations the profile has given to a bind of its own.
local taken = {}
for _, combination in pairs(keys) do
    if combination ~= "" then
        taken[normal(combination)] = true
    end
end

-- Shadow Cyrillic keysyms so Latin letter binds keep working when a
-- non-Latin layout (such as ru,us) sits at XKB layout index 0.
local LATIN_TO_CYRILLIC = {
    Q = "Cyrillic_shorti", W = "Cyrillic_tse",    E = "Cyrillic_u",        R = "Cyrillic_ka",
    T = "Cyrillic_ie",     Y = "Cyrillic_en",     U = "Cyrillic_ghe",      I = "Cyrillic_sha",
    O = "Cyrillic_shcha",  P = "Cyrillic_ze",     A = "Cyrillic_ef",       S = "Cyrillic_yeru",
    D = "Cyrillic_ve",     F = "Cyrillic_a",      G = "Cyrillic_pe",       H = "Cyrillic_er",
    J = "Cyrillic_o",      K = "Cyrillic_el",     L = "Cyrillic_de",       Z = "Cyrillic_ya",
    X = "Cyrillic_che",    C = "Cyrillic_es",     V = "Cyrillic_em",       B = "Cyrillic_i",
    N = "Cyrillic_te",     M = "Cyrillic_softsign",
    COMMA = "Cyrillic_be", PERIOD = "Cyrillic_yu",
}

local function cyrillic_combination(combination)
    local prefix, key = combination:match("^(.-%+)[%s]*([^+%s]+)[%s]*$")
    if not key then
        prefix, key = "", combination:match("^([%S]+)$")
    end
    if not key then
        return nil
    end
    local mapped = LATIN_TO_CYRILLIC[key:upper()]
    if not mapped then
        return nil
    end
    return prefix == "" and mapped or (prefix .. " " .. mapped)
end

local function bind_with_alias(combination, action, options)
    hl.bind(combination, action, options)
    local alias = cyrillic_combination(combination)
    if alias then
        local shadow = {}
        for k, v in pairs(options or {}) do
            shadow[k] = v
        end
        shadow.description = "__layout_alias__"
        hl.bind(alias, action, shadow)
    end
end

local function unbind_with_alias(combination)
    hl.unbind(combination)
    local alias = cyrillic_combination(combination)
    if alias then
        hl.unbind(alias)
    end
end

-- `hl.bind`, on the profile's combination for this description. A bind the
-- profile does not name keeps its fallback only while no named bind holds it.
local function bind(combination, action, options)
    local chosen = keys[options.description]
    if chosen == nil then
        chosen = combination
        if taken[normal(chosen)] then
            chosen = ""
        end
    end
    if chosen ~= "" then
        bind_with_alias(chosen, action, options)
    end
end


-- ── BINDS ───────────────────────────────────────────────────────────────────

hl.config({
    binds = {
        workspace_back_and_forth = false,
    },
})


-- ── APPLICATIONS ────────────────────────────────────────────────────────────

-- Keep the description stable for profiles and let Settings read the actual
-- launch command separately. The same value is passed to the dispatcher.
local function preferred_apps()
    local home = os.getenv("HOME") or ""
    local state = os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")
    local file = io.open(state .. "/quickshell/shortcut-apps.tsv")
    local chosen = {}
    if not file then
        return chosen
    end
    local data_home = os.getenv("XDG_DATA_HOME") or (home .. "/.local/share")
    local data_dirs = os.getenv("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    local search = table.concat({data_home, data_dirs}, ":")
    for line in file:lines() do
        local role, id = line:match("^([%l_]+)\t([%w][%w._-]*)$")
        if role and apps[role] then
            for directory in search:gmatch("[^:]+") do
                local entry = io.open(directory .. "/applications/" .. id .. ".desktop")
                if entry then
                    entry:close()
                    chosen[role] = "gtk-launch " .. id .. ".desktop"
                    break
                end
            end
        end
    end
    file:close()
    return chosen
end

local preferred = preferred_apps()
local app_commands = {}
local function app_bind(key, description, role)
    local command = preferred[role] or apps[role]
    app_commands[description] = command
    bind(mainMod .. " + " .. key, hl.dsp.exec_cmd(command), { description = description })
end

app_bind("Return", "Applications · Open a terminal", "terminal")
app_bind("E", "Applications · Open the file manager", "file_manager")
app_bind("B", "Applications · Open the browser", "browser")


-- ── WINDOWS ─────────────────────────────────────────────────────────────────

-- · floating size
--
-- A floated window keeps its tiled size, which for a lone window is the whole
-- workspace. Float it at a fraction of the monitor instead, centred.
local FLOAT_FRACTION = 0.6

-- Resize and centre only when going tiled → floating; the state must be read
-- before the toggle.
local function float_centred()
    local window = hl.get_active_window()
    if not window then
        return
    end

    local was_floating = window.floating
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    if was_floating then
        return
    end

    local monitor = hl.get_active_monitor()
    if not monitor then
        return
    end

    -- The monitor reports physical pixels; the dispatcher takes logical ones.
    local scale = monitor.scale or 1
    hl.dispatch(hl.dsp.window.resize({
        x     = math.floor(monitor.width / scale * FLOAT_FRACTION),
        y     = math.floor(monitor.height / scale * FLOAT_FRACTION),
        exact = true,
    }))
    hl.dispatch(hl.dsp.window.center())
end

-- The split is dwindle's. Master turns its stack to the next side instead;
-- scrolling has no split, and the key does nothing there.
local function flip_split()
    local workspace = hl.get_active_workspace()
    local layout = workspace and workspace.tiled_layout
    if layout == "dwindle" then
        hl.dispatch(hl.dsp.layout("togglesplit"))
    elseif layout == "master" then
        hl.dispatch(hl.dsp.layout("orientationnext"))
    end
end

-- Close the active tab in Kitty (exiting the window if it was the last tab),
-- or close the focused window directly for every other application.
local function close_focused()
    local window = hl.get_active_window()
    if not window then
        return
    end
    if window.class == "kitty" and type(window.pid) == "number" and window.pid > 0 then
        local address = tostring(window.address or ""):gsub("[^%x]", "")
        local fallback = address ~= ""
            and string.format("hyprctl dispatch 'hl.dsp.window.close({ window = \"address:%s\" })'", address)
            or "hyprctl dispatch 'hl.dsp.window.close()'"
        local cmd = string.format(
            'sock="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/kitty.sock-%d"; '
            .. 'if [ -S "$sock" ] && command -v kitten >/dev/null 2>&1 '
            .. '&& kitten @ --to "unix:$sock" close-tab --match state:focused >/dev/null 2>&1; then '
            .. 'exit 0; fi; %s >/dev/null 2>&1',
            window.pid, fallback
        )
        hl.dispatch(hl.dsp.exec_cmd(cmd))
        return
    end
    hl.dispatch(hl.dsp.window.close())
end

bind(mainMod .. " + Q",           close_focused,         { description = "Windows · Close the focused window" })
bind(mainMod .. " + SHIFT + Q",   hl.dsp.window.kill(),  { description = "Windows · Kill the focused window" })
bind(mainMod .. " + F",           hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }), { description = "Windows · Full screen" })
bind(mainMod .. " + SHIFT + F",   hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }),  { description = "Windows · Maximise, keeping the bar" })
bind(mainMod .. " + SHIFT + Space", float_centred,        { description = "Windows · Float or tile the window" })
bind(mainMod .. " + P",           hl.dsp.window.pseudo(), { description = "Windows · Toggle pseudo-tiling" })
bind(mainMod .. " + J",           flip_split,             { description = "Windows · Flip the split direction" })
bind(mainMod .. " + SHIFT + L",   hl.dsp.global("quickshell:layout"), { description = "Windows · Cycle the layout" })

-- · move focus
bind(mainMod .. " + left",  hl.dsp.focus({ direction = "l" }), { description = "Windows · Focus the window left" })
bind(mainMod .. " + right", hl.dsp.focus({ direction = "r" }), { description = "Windows · Focus the window right" })
bind(mainMod .. " + up",    hl.dsp.focus({ direction = "u" }), { description = "Windows · Focus the window up" })
bind(mainMod .. " + down",  hl.dsp.focus({ direction = "d" }), { description = "Windows · Focus the window down" })

-- · cycle windows
bind("ALT + Tab",         hl.dsp.window.cycle_next(),                 { repeating = true, description = "Windows · Next window" })
bind("ALT + SHIFT + Tab", hl.dsp.window.cycle_next({ next = false }), { repeating = true, description = "Windows · Previous window" })

-- · move the window itself
bind(mainMod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "l" }), { description = "Windows · Move the window left" })
bind(mainMod .. " + SHIFT + right", hl.dsp.window.move({ direction = "r" }), { description = "Windows · Move the window right" })
bind(mainMod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "u" }), { description = "Windows · Move the window up" })
bind(mainMod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "d" }), { description = "Windows · Move the window down" })

-- · drag and resize with the mouse
bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true, description = "Windows · Drag the window" })
bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Windows · Resize the window" })

-- Hyprland ignores the browser's XWayland minimize request. Hide only the
-- tagged capture notice on the current workspace without closing the stream.
bind(mainMod .. " + ALT + H", function()
    local active = hl.get_active_special_workspace() or hl.get_active_workspace()
    if not active then
        return
    end
    for _, window in ipairs(hl.get_windows({ tag = "browser-screen-share-notice*" })) do
        if window.workspace and window.workspace.id == active.id then
            hl.dispatch(hl.dsp.window.move({
                window = window,
                workspace = "special:screen-share-notices",
                follow = false,
            }))
        end
    end
end, { description = "Windows · Hide the screen-sharing notice" })


-- ── WORKSPACES ──────────────────────────────────────────────────────────────

-- Shared, or each screen with ten of its own: the shell writes the mode and
-- the screens' order to a file, read on every press so a change needs no
-- reload. The screens in order when each has its own, nil when shared.
local function screen_order()
    local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
    local file  = io.open(state .. "/quickshell/workspaces")
    if not file then
        return nil
    end
    local lines = {}
    for line in file:lines() do
        if line ~= "" and line:sub(1, 1) ~= "#" then
            lines[#lines + 1] = line
        end
    end
    file:close()
    if lines[1] ~= "screen" then
        return nil
    end
    return { table.unpack(lines, 2) }
end

-- The workspace before this screen's first; 0 when they are shared.
local function screen_base(monitor)
    local order = monitor and screen_order()
    for position, name in ipairs(order or {}) do
        if name == monitor.name then
            return (position - 1) * 10
        end
    end
    return 0
end

-- Selecting the active workspace leaves focus in place.
local function to_workspace(index)
    return function()
        local monitor = hl.get_active_monitor()
        local active  = hl.get_active_workspace()
        local target  = screen_base(monitor) + index
        if active and active.id == target then
            return
        end
        hl.dispatch(hl.dsp.focus({ workspace = target, on_current_monitor = true }))
    end
end

-- Into this screen's own ten, or the shared ten.
local function move_to_workspace(index)
    return function()
        local monitor = hl.get_active_monitor()
        hl.dispatch(hl.dsp.window.move({ workspace = screen_base(monitor) + index }))
    end
end

-- · SUPER + [1-9,0] switches; adding ALT sends the window there
--
-- Shared, a number brings its workspace to the screen you are on rather than
-- taking you to the screen it is on: `on_current_monitor` swaps the two
-- screens' workspaces where it has to. Per screen, it is this screen's own.
for i = 1, 10 do
    local key = i % 10  -- 10 maps to the 0 key
    bind(mainMod .. " + " .. key,         to_workspace(i),
         { description = "Workspaces · Go to workspace " .. i })
    bind(mainMod .. " + ALT + " .. key,   move_to_workspace(i),
         { description = "Workspaces · Move the window to workspace " .. i })
end

-- · scroll wheel to cycle through the ones on this screen
bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "m+1" }), { description = "Workspaces · Next workspace" })
bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "m-1" }), { description = "Workspaces · Previous workspace" })

-- · the scratchpad: a special workspace shown over the one you are on.
-- · SUPER + Z shows or hides it; adding SHIFT sends the window into it, or
-- · back out to the workspace under it.
local scratchpad = "special:scratchpad"

local function scratchpad_send()
    local window = hl.get_active_window()
    if not window then
        return
    end
    if window.workspace and window.workspace.name == scratchpad then
        local monitor = hl.get_active_monitor()
        if monitor and monitor.active_workspace then
            hl.dispatch(hl.dsp.window.move({ workspace = monitor.active_workspace.id }))
        end
        return
    end
    hl.dispatch(hl.dsp.window.move({ workspace = scratchpad, follow = false }))
end

bind(mainMod .. " + Z",         hl.dsp.workspace.toggle_special("scratchpad"),
     { description = "Workspaces · Show or hide the scratchpad" })
bind(mainMod .. " + SHIFT + Z", scratchpad_send,
     { description = "Workspaces · Send the window to the scratchpad or back" })


-- ── SCREENS ─────────────────────────────────────────────────────────────────

-- · the keyboard, and the workspace under it, across screens. A window
-- · crosses with the window keys above: with nothing that way, they hand it
-- · to the next screen.

-- The two screens trade what they are showing, and the keyboard goes with the
-- workspace. Moving it instead buries the other screen's workspace behind
-- this one and leaves a new empty one where you were. The direction is
-- resolved by moving the keyboard first: nothing that way leaves it where it
-- was and changes nothing. With ten workspaces each, the windows trade and
-- the workspaces stay, so every screen keeps its own numbers.
local function trade_workspace(direction)
    return function()
        local here = hl.get_active_monitor()
        if not here then
            return
        end

        hl.dispatch(hl.dsp.focus({ monitor = direction }))

        local there = hl.get_active_monitor()
        if not there or there.name == here.name then
            return
        end

        if not screen_order() then
            hl.dispatch(hl.dsp.workspace.swap_monitors({ monitor1 = here.name, monitor2 = there.name }))
            return
        end

        local from, to = here.active_workspace, there.active_workspace
        if not from or not to then
            return
        end
        local leaving  = hl.get_workspace_windows(from.id) or {}
        local arriving = hl.get_workspace_windows(to.id) or {}
        for _, window in ipairs(leaving) do
            hl.dispatch(hl.dsp.window.move({ workspace = to.id, window = "address:" .. window.address, follow = false }))
        end
        for _, window in ipairs(arriving) do
            hl.dispatch(hl.dsp.window.move({ workspace = from.id, window = "address:" .. window.address, follow = false }))
        end
    end
end

bind(mainMod .. " + CTRL + left",         hl.dsp.focus({ monitor = "l" }), { description = "Screens · Focus the screen left" })
bind(mainMod .. " + CTRL + right",        hl.dsp.focus({ monitor = "r" }), { description = "Screens · Focus the screen right" })
bind("", hl.dsp.window.move({ monitor = "l" }), { description = "Screens · Send the window to the screen left" })
bind("", hl.dsp.window.move({ monitor = "r" }), { description = "Screens · Send the window to the screen right" })
bind(mainMod .. " + ALT + SHIFT + left",  trade_workspace("l"), { description = "Screens · Take the workspace to the screen left" })
bind(mainMod .. " + ALT + SHIFT + right", trade_workspace("r"), { description = "Screens · Take the workspace to the screen right" })


-- ── MEDIA KEYS ──────────────────────────────────────────────────────────────

-- · volume and brightness; brightness goes through the shell, which knows
-- · the focused screen and how to dim it
-- · the most the volume key raises to is the shell's (Settings › Control
-- · Centre › Sound), read on every press so a change needs no reload
local function volume_limit()
    local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
    local file  = io.open(state .. "/quickshell/settings.json")
    if not file then
        return 1
    end
    local text = file:read("a")
    file:close()
    local most = tonumber(text:match('"volumeMax"%s*:%s*(%d+)') or "")
    return most and math.max(100, math.min(150, most)) / 100 or 1
end

local function volume_up()
    hl.dispatch(hl.dsp.exec_cmd("wpctl set-volume -l " .. volume_limit() .. " @DEFAULT_AUDIO_SINK@ 5%+"))
end

bind("XF86AudioRaiseVolume",  volume_up, { locked = true, repeating = true, description = "Media · Volume up" })
bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true, description = "Media · Volume down" })
bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true, description = "Media · Mute output" })
bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true, description = "Media · Mute microphone" })
bind("XF86MonBrightnessUp",   hl.dsp.global("quickshell:brightnessUp"),                          { locked = true, repeating = true, description = "Media · Brightness up" })
bind("XF86MonBrightnessDown", hl.dsp.global("quickshell:brightnessDown"),                        { locked = true, repeating = true, description = "Media · Brightness down" })

-- · Acer laptops send XF86Launch6 for the microphone key
bind("XF86Launch6",           hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true, description = "Media · Mute microphone (Acer)" })

-- · Caps Lock, passed on as ever and told to the shell, which says on the
-- · island whether it is now on or off: Hyprland sends no event for it
bind("Caps_Lock", hl.dsp.global("quickshell:capsLock"),
     { description = "Shell · Say when Caps Lock turns on or off", ignore_mods = true, non_consuming = true })

-- · player; distinct descriptions so each key can be rebound separately
bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "Media · Play or pause" })
bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "Media · Play or pause, from the pause key" })
bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),       { locked = true, description = "Media · Next track" })
bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),   { locked = true, description = "Media · Previous track" })


-- ── SESSION ─────────────────────────────────────────────────────────────────

-- · the power button opens the session menu instead of powering off (logind
-- · is told to ignore it, see system/etc/systemd/logind.conf.d/). Some
-- · machines never report a short press, so the menu has keyboard binds too.
bind(mainMod .. " + X",         hl.dsp.global("quickshell:session"), { description = "Session · Session menu" })
bind("CTRL + ALT + Delete",     hl.dsp.global("quickshell:session"), { description = "Session · Session menu, from CTRL + ALT + Delete" })
bind("XF86PowerOff",            hl.dsp.global("quickshell:session"), { description = "Session · Session menu, from the power button" })
bind(mainMod .. " + L",         hl.dsp.global("quickshell:lock"),    { description = "Session · Lock the screen" })
bind(mainMod .. " + SHIFT + E", hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"), { description = "Session · Exit Hyprland" })


-- ── UTILITIES ───────────────────────────────────────────────────────────────

-- · dpms actually powers the panel off, unlike brightness 0. Only this bind
-- · wakes it (key/mouse wake is off). The dispatcher toggles; it ignores
-- · a state argument.
bind(mainMod .. " + SHIFT + D", hl.dsp.dpms(), { locked = true, description = "Utilities · Turn the screen off or back on" })
bind(mainMod .. " + CTRL + R",  hl.dsp.exec_cmd("pkill -x quickshell; pkill -x qs; sleep 0.5; qs -d"), { description = "Utilities · Restart the shell" })


-- ── SHELL ───────────────────────────────────────────────────────────────────

-- · global shortcuts registered by the shell
bind(mainMod .. " + Space",     hl.dsp.global("quickshell:launcher"),   { description = "Shell · Open the launcher" })

-- · Super alone, reported to the shell, which acts on it only when Settings
-- · says so: a tap opens the launcher, a hold shows the workspace numbers.
-- · The tap fires on release only when no other key was pressed since; the
-- · hold reports both press and release, ignoring modifiers, and does not
-- · swallow the key.
bind("SUPER_L", hl.dsp.global("quickshell:superTap"),
     { description = "Shell · Open the launcher when Super is tapped", release = true, ignore_mods = true })
bind("SUPER_L", hl.dsp.global("quickshell:workspaceNumber"),
     { description = "Shell · Show the workspace numbers while Super is held",
       ignore_mods = true, non_consuming = true })
bind(mainMod .. " + A",         hl.dsp.global("quickshell:controls"),   { description = "Shell · Open the control centre" })
bind(mainMod .. " + TAB",       hl.dsp.global("quickshell:overview"),   { description = "Shell · Open the workspace overview" })
bind(mainMod .. " + comma",     hl.dsp.global("quickshell:settings"),   { description = "Shell · Open settings" })
bind(mainMod .. " + T",         hl.dsp.global("quickshell:appearance"), { description = "Shell · Open appearance" })
bind(mainMod .. " + SHIFT + T", hl.dsp.global("quickshell:palette"),    { description = "Shell · Open the palette" })
bind(mainMod .. " + U",         hl.dsp.global("quickshell:stats"),      { description = "Shell · Open system statistics" })
bind(mainMod .. " + SHIFT + P", hl.dsp.global("quickshell:pet"),        { description = "Shell · Open the pet" })
bind(mainMod .. " + G",         hl.dsp.global("quickshell:games"),      { description = "Shell · Open the games" })
bind(mainMod .. " + S",         hl.dsp.global("quickshell:notes"),      { description = "Shell · Open the notes" })
bind(mainMod .. " + K",         hl.dsp.global("quickshell:board"),      { description = "Shell · Open the task board" })

-- · key sheet, read from `hyprctl binds`. H, since / is SHIFT + 7 on a
-- · Spanish layout
bind(mainMod .. " + H",         hl.dsp.global("quickshell:keys"),       { description = "Shell · Show every key" })

-- · the same sheet in a window of its own
bind(mainMod .. " + SHIFT + H", hl.dsp.global("quickshell:cheatsheetWindow"), { description = "Shell · Open the cheatsheet in a window" })

-- · zen: the bar away and its band to the windows; and the widgets away
bind(mainMod .. " + CTRL + B",  hl.dsp.global("quickshell:zen"),        { description = "Shell · Hide or show the bar" })
bind(mainMod .. " + CTRL + W",  hl.dsp.global("quickshell:widgets"),    { description = "Shell · Hide or show the desktop widgets" })
bind("", hl.dsp.global("quickshell:osk"), { description = "Shell · Show or hide the on-screen keyboard" })
bind(mainMod .. " + SHIFT + G", hl.dsp.global("quickshell:game"),       { description = "Shell · Turn game mode on or off" })

-- · packages panel (pacman + AUR); installs run in a terminal
bind(mainMod .. " + I",         hl.dsp.global("quickshell:packages"),   { description = "Shell · Open the packages" })
bind(mainMod .. " + SHIFT + M", hl.dsp.global("quickshell:machines"),   { description = "Shell · Open the virtual machines" })
bind(mainMod .. " + O",         hl.dsp.global("quickshell:servers"),    { description = "Shell · Open the development servers" })
bind(mainMod .. " + Y",         hl.dsp.global("quickshell:screentime"), { description = "Shell · Open the screen time" })
bind(mainMod .. " + SHIFT + W", hl.dsp.global("quickshell:camera"),     { description = "Shell · Open the camera effects" })

-- · clipboard history is a launcher mode
bind(mainMod .. " + V",         hl.dsp.global("quickshell:clipboard"),  { description = "Shell · Open the clipboard history" })

-- · emoji, a launcher mode too
bind(mainMod .. " + period",    hl.dsp.global("quickshell:emoji"),      { description = "Shell · Pick an emoji" })

-- · colour picker (hyprpicker); the result goes to the clipboard
bind(mainMod .. " + SHIFT + C", hl.dsp.global("quickshell:picker"),     { description = "Shell · Pick a colour off the screen" })

-- · capture surface. The direct captures below are unbound by default and
-- · can be assigned in Settings → Keys.
bind(mainMod .. " + SHIFT + S", hl.dsp.global("quickshell:capture"), { description = "Shell · Open the capture surface" })
bind("Print",                   hl.dsp.global("quickshell:capture"), { description = "Shell · Open the capture surface, from Print" })
bind(mainMod .. " + SHIFT + R", hl.dsp.global("quickshell:record"),  { description = "Shell · Start or stop recording the screen" })
bind("", hl.dsp.global("quickshell:captureRegion"), { description = "Shell · Capture a region" })
bind("", hl.dsp.global("quickshell:captureWindow"), { description = "Shell · Capture a window" })
bind("", hl.dsp.global("quickshell:captureScreen"), { description = "Shell · Capture the whole screen" })
bind("", hl.dsp.global("quickshell:captureEdit"),   { description = "Shell · Capture a region and annotate it" })
bind("", hl.dsp.global("quickshell:captureText"),   { description = "Shell · Read a region as text" })
bind("", hl.dsp.global("quickshell:captureQr"),     { description = "Shell · Scan a QR code" })
bind("", hl.dsp.global("quickshell:widgetsEdit"), { description = "Shell · Arrange the desktop widgets" })
bind("", hl.dsp.global("quickshell:media"), { description = "Shell · Open the media panel" })
bind("", hl.dsp.global("quickshell:connectivity"), { description = "Shell · Open Wi-Fi, Bluetooth and Sound" })
bind("", hl.dsp.global("quickshell:dismissNotification"), { description = "Shell · Dismiss the notification" })


-- ── SCRATCHPADS ─────────────────────────────────────────────────────────────

-- The scratchpads of Settings → Scratchpads, written by the shell to
-- scratchpads.tsv (name, combination, label, command: tab-separated, the
-- combination empty for none). Each is a special workspace: its key shows or
-- hides it, and starts the command on it first when it holds no window. The
-- key is the user's choice, so it replaces whatever else holds it.
--
-- Done here rather than by a script: a key press costs no process.
do
    -- The command as a shell word, started in its own systemd scope under
    -- UWSM so it does not die with the compositor, and plainly without it.
    local function start_line(command)
        local quoted = "'" .. command:gsub("'", "'\\''") .. "'"
        return "sh -c 'if command -v uwsm-app >/dev/null; then exec uwsm-app -- sh -c \"$1\"; "
            .. "else exec sh -c \"$1\"; fi' _ " .. quoted
    end

    local function toggle_scratchpad(name, command)
        local workspace = hl.get_workspace("special:" .. name)
        if command ~= "" and (workspace == nil or workspace.windows == 0) then
            hl.dispatch(hl.dsp.exec_cmd(start_line(command), { workspace = "special:" .. name }))
        end
        hl.dispatch(hl.dsp.workspace.toggle_special(name))
    end

    local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
    local file  = io.open(state .. "/quickshell/scratchpads.tsv")
    if file then
        for line in file:lines() do
            local name, combination, label, command = line:match("^([^#\t][^\t]*)\t([^\t]*)\t([^\t]*)\t?(.*)$")
            if name and combination ~= "" then
                unbind_with_alias(combination)
                local description = "Workspaces · Scratchpad " .. (label ~= "" and label or name)
                bind_with_alias(combination, function() toggle_scratchpad(name, command) end,
                        { description = description })
                app_commands[description] = command
            end
        end
        file:close()
    end
end


-- ── LID ─────────────────────────────────────────────────────────────────────

-- Plain `hl.bind`, not profile keys. Kept out of monitors.lua: a `switch:`
-- bind in the same file as `hl.monitor()` calls is silently never registered.
--
-- `switch:on` is the lid closing. `locked = true` so it also fires on the lock
-- screen. The shell decides what to do (Settings → Displays).
hl.bind("switch:on:Lid Switch",  hl.dsp.global("quickshell:lidClosed"),
        { locked = true, description = "Session · The laptop lid was closed" })
hl.bind("switch:off:Lid Switch", hl.dsp.global("quickshell:lidOpened"),
        { locked = true, description = "Session · The laptop lid was opened" })

-- Store the names and commands only for this Hyprland instance. Settings
-- reads them as text. It never evaluates or runs the recorded commands.
do
    local runtime = os.getenv("XDG_RUNTIME_DIR")
    local instance = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
    if runtime and instance then
        local path = runtime .. "/cajlatland-app-bindings-" .. instance .. ".tsv"
        local temporary = path .. ".tmp"
        local file = io.open(temporary, "w")
        if file then
            local lines = {}
            for description, command in pairs(app_commands) do
                lines[#lines + 1] = description:gsub("[\t\r\n]", " ") .. "\t"
                    .. command:gsub("[\t\r\n]", " ") .. "\n"
            end
            local written = file:write(table.concat(lines))
            local closed = file:close()
            if not (written and closed and os.rename(temporary, path)) then
                os.remove(temporary)
            end
        end
    end
end

return bind
