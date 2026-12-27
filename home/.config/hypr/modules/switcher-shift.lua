-- Universal Hyprland input bridge & Shift gestures for Cajlatland Switcher.
-- Uses a non-blocking Unix datagram socket exclusively so Hyprland can never
-- stall even if the switcher daemon is stopped or restarting.
local runtime = os.getenv("XDG_RUNTIME_DIR")
local sock = runtime and (runtime .. "/cajlatland-switcher.sock") or nil
local bridge = nil

do
    local cache = os.getenv("XDG_CACHE_HOME") or ((os.getenv("HOME") or "") .. "/.cache")
    local so = cache .. "/cajlatland-switcher/build/wayland/libswitcher_lua.so"
    local loader = package and package.loadlib and package.loadlib(so, "luaopen_switcher_bridge")
    if loader then
        local ok, mod = pcall(loader)
        if ok and type(mod) == "table" and type(mod.send) == "function" then
            bridge = mod
        end
    end
end

local function emit(payload)
    if bridge and sock then
        bridge.send(sock, payload)
    end
end

-- Pure-Lua O(1) modifier tracking by XKB keycode on regular typing keys,
-- self-healed via hl.is_key_down() on Shift press/release so a missed release
-- can never leave Shift switching stuck.
local MOD_CODES = {
    [50] = true,  -- Shift_L
    [62] = true,  -- Shift_R
    [37] = true,  -- Control_L
    [105] = true, -- Control_R
    [64] = true,  -- Alt_L
    [108] = true, -- Alt_R
    [92] = true,  -- ISO_Level3_Shift
    [203] = true, -- Mode_switch
    [133] = true, -- Super_L
    [134] = true, -- Super_R
}

local OTHER_MOD_MAP = {
    { 37,  "Control_L" },
    { 105, "Control_R" },
    { 64,  "Alt_L" },
    { 108, "Alt_R" },
    { 92,  "ISO_Level3_Shift" },
    { 133, "Super_L" },
    { 134, "Super_R" },
}

local TAP_MAX_MS = 300
local DOUBLE_MAX_MS = 380

local down = {}
local tap_code = nil
local tap_press_ms = 0
local last_tap_ms = 0

local function sync_and_check_other_mods()
    local active = false
    for i = 1, #OTHER_MOD_MAP do
        local entry = OTHER_MOD_MAP[i]
        local is_down = hl.is_key_down(entry[2])
        down[entry[1]] = is_down
        if is_down then
            active = true
        end
    end
    return active or down[203] == true
end

local function current_mod_mask()
    local m = 0
    if down[50] or down[62] then m = m + 1 end
    if down[37] or down[105] then m = m + 2 end
    if down[64] or down[108] or down[92] or down[203] then m = m + 4 end
    if down[133] or down[134] then m = m + 8 end
    return m
end

-- Handle both regular key forwarding and Shift tap / double-tap / both-Shifts
-- gestures directly from Hyprland's raw input.keyboard.key event stream.
-- This avoids Keybinds::CKeybindManager modmask/shadowing conflicts with
-- Shift press+release bindings and works identically across layouts & locks.
hl.on("input.keyboard.key", function(xkb_code, time_ms, state)
    local pressed = (state == 1)

    if xkb_code == 50 or xkb_code == 62 then
        local opposite_code = (xkb_code == 50) and 62 or 50
        local opposite_name = (xkb_code == 50) and "Shift_R" or "Shift_L"
        if pressed then
            if down[xkb_code] then
                return -- ignore duplicate press while held
            end
            down[xkb_code] = true
            local opp_down = hl.is_key_down(opposite_name)
            down[opposite_code] = opp_down
            if sync_and_check_other_mods() then
                tap_code = nil
                last_tap_ms = 0
                return
            end
            if opp_down then
                tap_code = nil
                last_tap_ms = 0
                emit("p")
                return
            end
            tap_code = xkb_code
            tap_press_ms = time_ms
        else
            down[xkb_code] = false
            if tap_code ~= xkb_code then
                return
            end
            tap_code = nil
            if sync_and_check_other_mods() then
                last_tap_ms = 0
                return
            end
            local dt = time_ms - tap_press_ms
            if dt < 0 or dt > TAP_MAX_MS then
                last_tap_ms = 0
                return
            end
            if last_tap_ms > 0 then
                local gap = time_ms - last_tap_ms
                if gap >= 0 and gap <= DOUBLE_MAX_MS then
                    last_tap_ms = 0
                    emit("d")
                    return
                end
            end
            last_tap_ms = time_ms
            emit("s")
        end
        return
    end

    if MOD_CODES[xkb_code] then
        down[xkb_code] = pressed
    end
    if pressed then
        tap_code = nil
        last_tap_ms = 0
        if not MOD_CODES[xkb_code] and bridge and sock then
            bridge.send(sock, string.format("K %d 1 %d %d", xkb_code, current_mod_mask(), time_ms))
        end
    end
end)

hl.on("window.active", function()
    tap_code = nil
    last_tap_ms = 0
    emit("F")
end)
