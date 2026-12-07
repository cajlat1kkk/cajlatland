-- ╭──────────────────────────────────────────────────────────────────────────╮
-- │                                                                          │
-- │   E N V                                                                  │
-- │   environment variables                                                  │
-- │                                                                          │
-- │   github.com/cajlat1kkk/cajlatland                                       │
-- │                                                                          │
-- ╰──────────────────────────────────────────────────────────────────────────╯

hl.env("XCURSOR_SIZE",    "24")
hl.env("HYPRCURSOR_SIZE", "24")

-- · cursor theme: a vector hyprcursor so shake-to-find (input.lua) magnifies
-- · it cleanly. The shell rebuilds it in the chosen colour; Bibata is the
-- · XCursor fallback. `./setup cursors` fetches both.
hl.env("HYPRCURSOR_THEME", "cajlatland-cursor")
hl.env("XCURSOR_THEME",    "Bibata-Modern-Classic")

-- · Qt platform theme; the palette push writes qt6ct's colour scheme.
-- · Quickshell draws from its own Theme.qml and is unaffected.
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- · user folders from user-dirs.dirs, since their names are localised. Parsed
-- · directly because `xdg-user-dir` returns $HOME for an unset key.
local home   = os.getenv("HOME")
local config = os.getenv("XDG_CONFIG_HOME") or home .. "/.config"

local function user_dirs()
    local dirs = {}
    local file = io.open(config .. "/user-dirs.dirs")
    if not file then return dirs end
    for line in file:lines() do
        local name, value = line:match('^XDG_(%u+)_DIR="(.*)"$')
        if name then
            local rest = value:match("^%$HOME(.*)$")
            dirs[name] = (rest and home .. rest or value):gsub("\\(.)", "%1")
        end
    end
    file:close()
    return dirs
end

-- · capture folders, shared by the shell and hyprshot. XDG_SCREENSHOTS_DIR,
-- · XDG_SCREENCASTS_DIR and XDG_CAMERA_DIR in user-dirs.dirs override the
-- · defaults.
local dirs       = user_dirs()
local captures   = dirs.SCREENSHOTS or (dirs.PICTURES or home) .. "/Screenshots"
local recordings = dirs.SCREENCASTS or (dirs.VIDEOS or home) .. "/Screencasts"
local camera     = dirs.CAMERA or (dirs.PICTURES or home) .. "/Camera"
hl.env("CAJLATLAND_CAPTURES",   captures)
hl.env("HYPRSHOT_DIR",       captures)
hl.env("CAJLATLAND_RECORDINGS", recordings)
hl.env("CAJLATLAND_CAMERA",     camera)

-- Prefer native Wayland across toolkits; fall back cleanly to XWayland.
hl.env("XDG_SESSION_TYPE",           "wayland")
hl.env("XDG_CURRENT_DESKTOP",        "Hyprland")
hl.env("XDG_SESSION_DESKTOP",        "Hyprland")
hl.env("GDK_BACKEND",                "wayland,x11,*")
hl.env("QT_QPA_PLATFORM",            "wayland;xcb")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR","1")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("SDL_VIDEODRIVER",            "wayland,x11")
hl.env("CLUTTER_BACKEND",            "wayland")
hl.env("MOZ_ENABLE_WAYLAND",         "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("QT_IM_MODULES",              "wayland;ibus")
hl.env("XMODIFIERS",                 "@im=ibus")

local hw = require("modules.hardware")
if hw.is_pure_nvidia then
    hl.env("LIBVA_DRIVER_NAME",        "nvidia")
    hl.env("GBM_BACKEND",              "nvidia-drm")
    hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
    hl.env("NVD_BACKEND",              "direct")
elseif hw.is_hybrid_nvidia then
    -- Keep Mesa/iGPU for compositing while enabling direct NVDEC offload.
    hl.env("NVD_BACKEND",              "direct")
end

if hw.is_vm then
    hl.env("WLR_NO_HARDWARE_CURSORS",     "1")
    hl.env("WLR_RENDERER_ALLOW_SOFTWARE", "1")
else
    -- Avoid slow Vulkan/dGPU cold probes on hybrid laptops in GTK4 apps.
    hl.env("GSK_RENDERER", "gl")
end
