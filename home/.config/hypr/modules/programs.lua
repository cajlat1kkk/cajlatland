-- ╭──────────────────────────────────────────────────────────────────────────╮
-- │                                                                          │
-- │   P R O G R A M S                                                        │
-- │   default applications · consumed by other modules                       │
-- │                                                                          │
-- │   github.com/cajlat1kkk/cajlatland                                       │
-- │                                                                          │
-- ╰──────────────────────────────────────────────────────────────────────────╯

-- Single place declaring which program does what. To use it:
--     local apps = require("modules.programs")

local function find_in_path(bin)
    local path_env = os.getenv("PATH") or "/usr/local/bin:/usr/bin:/bin"
    for dir in path_env:gmatch("[^:]+") do
        local full = dir .. "/" .. bin
        local handle = io.open(full, "r")
        if handle then
            handle:close()
            return full
        end
    end
    return nil
end

local function default_browser()
    local home   = os.getenv("HOME") or ""
    local config = os.getenv("XDG_CONFIG_HOME") or (home .. "/.config")
    local file   = io.open(config .. "/mimeapps.list")
    if file then
        local in_default = false
        for line in file:lines() do
            local section = line:match("^%s*%[(.+)%]%s*$")
            if section then
                in_default = (section == "Default Applications")
            elseif in_default then
                local desktop = line:match("^x%-scheme%-handler/https?=(.-);?$")
                    or line:match("^text/html=(.-);?$")
                if desktop and desktop ~= "" then
                    file:close()
                    return "gtk-launch " .. desktop
                end
            end
        end
        file:close()
    end
    for _, bin in ipairs({ "firefox", "chromium", "zen-browser", "brave", "google-chrome-stable", "vivaldi" }) do
        if find_in_path(bin) then
            return bin
        end
    end
    return [[gtk-launch "$(xdg-settings get default-web-browser)"]]
end

local function default_terminal()
    local candidates = {
        { bin = "kitty",          cmd = "kitty -1" },
        { bin = "foot",           cmd = "foot" },
        { bin = "alacritty",      cmd = "alacritty" },
        { bin = "wezterm",        cmd = "wezterm" },
        { bin = "ghostty",        cmd = "ghostty" },
        { bin = "konsole",        cmd = "konsole" },
        { bin = "gnome-terminal", cmd = "gnome-terminal" },
    }
    for _, entry in ipairs(candidates) do
        if find_in_path(entry.bin) then
            return entry.cmd
        end
    end
    return "kitty -1"
end

local function default_file_manager()
    local candidates = {
        { bin = "nautilus",   cmd = "nautilus --new-window" },
        { bin = "dolphin",    cmd = "dolphin" },
        { bin = "nemo",       cmd = "nemo" },
        { bin = "pcmanfm-qt", cmd = "pcmanfm-qt" },
        { bin = "pcmanfm",    cmd = "pcmanfm" },
    }
    for _, entry in ipairs(candidates) do
        if find_in_path(entry.bin) then
            return entry.cmd
        end
    end
    return default_terminal() .. " yazi"
end

return {
    terminal     = default_terminal(),
    file_manager = default_file_manager(),

    -- The system default browser, resolved once at config load.
    browser      = default_browser(),
}
