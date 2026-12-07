-- ╭──────────────────────────────────────────────────────────────────────────╮
-- │                                                                          │
-- │   H A R D W A R E                                                        │
-- │   automatic GPU, VM, and chassis detection from sysfs                    │
-- │                                                                          │
-- │   github.com/cajlat1kkk/cajlatland                                       │
-- │                                                                          │
-- ╰──────────────────────────────────────────────────────────────────────────╯

local function read_file(path)
    local handle = io.open(path, "r")
    if not handle then
        return ""
    end
    local data = handle:read("*a") or ""
    handle:close()
    return (data:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function exists(path)
    local handle = io.open(path, "r")
    if handle then
        handle:close()
        return true
    end
    return false
end

local has_nvidia = false
local has_igpu = false

for index = 0, 7 do
    local vendor = read_file("/sys/class/drm/card" .. index .. "/device/vendor"):lower()
    if vendor == "0x10de" then
        has_nvidia = true
    elseif vendor == "0x8086" or vendor == "0x1002" then
        has_igpu = true
    end
end

if not has_nvidia and (exists("/sys/module/nvidia/version") or exists("/dev/nvidia0")) then
    has_nvidia = true
end

local vm_markers = {
    "qemu",
    "kvm",
    "virtualbox",
    "innotek",
    "vmware",
    "bochs",
    "parallels",
    "xen",
    "hyper-v",
    "virtual machine",
}

local is_vm = false
for _, dmi_path in ipairs({
    "/sys/class/dmi/id/sys_vendor",
    "/sys/class/dmi/id/product_name",
    "/sys/class/dmi/id/board_vendor",
    "/sys/hypervisor/type",
}) do
    local text = read_file(dmi_path):lower()
    if text ~= "" then
        for _, marker in ipairs(vm_markers) do
            if text:find(marker, 1, true) then
                is_vm = true
                break
            end
        end
    end
    if is_vm then
        break
    end
end

local has_battery = false
for _, supply in ipairs({ "BAT0", "BAT1", "BAT2", "BATT", "macsmc-battery", "qcom-battmgr-bat" }) do
    if exists("/sys/class/power_supply/" .. supply .. "/capacity") then
        has_battery = true
        break
    end
end

return {
    has_nvidia       = has_nvidia,
    has_igpu         = has_igpu,
    is_pure_nvidia   = has_nvidia and not has_igpu,
    is_hybrid_nvidia = has_nvidia and has_igpu,
    is_vm            = is_vm,
    has_battery      = has_battery,
}
