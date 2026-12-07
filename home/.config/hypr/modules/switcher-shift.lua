-- Release bindings for a modifier alone are cancelled by Hyprland when it
-- participates in a shortcut. Both bindings let the original key through.
local pending, generation = nil, 0
local presses = {}
local function send(name, event)
    local runtime = os.getenv("XDG_RUNTIME_DIR")
    local pipe = runtime and io.open(runtime .. "/" .. name, "r+")
    if pipe then pipe:write(event); pipe:close() end
end
for _, side in ipairs({"L", "R"}) do
    local key = "Shift_" .. side
    local opposite = side == "L" and "Shift_R" or "Shift_L"
    hl.bind(side == "L" and "code:50" or "code:62", function()
        generation = generation + 1
        local token = generation
        presses[key] = token
        if hl.is_key_down(opposite) then
            presses = {}
            pending = nil
            send("cajlatland-switcher.shift", "p")
        else
            hl.timer(function()
                if presses[key] == token then presses[key] = nil end
            end, {timeout=200, type="oneshot"})
        end
    end, { non_consuming=true, ignore_mods=true, description="Switcher · Press Shift" })
    hl.bind(key, function()
        if not presses[key] then return end
        presses[key] = nil
        if pending then
            pending = nil
            send("cajlatland-switcher.shift", "d")
            send("cajlatland-switcher.ibus-shift", "d")
        else
            send("cajlatland-switcher.shift", "s")
            local ticket = {}
            pending = ticket
            hl.timer(function()
                if pending == ticket then
                    pending = nil
                end
            end, {timeout=300, type="oneshot"})
        end
    end, { release=true, non_consuming=true, description="Switcher · Tap Shift" })
end
