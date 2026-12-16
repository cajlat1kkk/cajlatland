.pragma library

// Only visual settings belong here. Keep the user's widgets, launchers and shortcuts.
const collection = [
    ["Midnight", "japanese-castle-full-moon", "tokyo_night", "glass", "adaptive", 22, "stacked", 100],
    ["Sakura", "pagoda-fuji-blossom", "rose_pine", "liquid", "light", 26, "inline", 105],
    ["Ocean", "capri-faraglioni", "nord", "liquid", "adaptive", 24, "inline", 95],
    ["Forest", "emerald-cliffs", "adaptive", "glass", "graphite", 18, "stacked", 90],
    ["Bourbon", "orange-tree-coast", "gruvbox_dark", "glass", "adaptive", 16, "flip", 85],
    ["Monochrome", "marble-statue-back", "adaptive", "classic", "oled", 10, "inline", 70],
    ["Frost", "tiger-snow", "catppuccin_latte", "liquid", "light", 24, "stacked", 95],
    ["Nebula", "heather-pond-moon", "catppuccin_mocha", "liquid", "adaptive", 28, "flip", 110],
    ["Carbon", "red-lamborghini-urus-rain", "crimson", "classic", "graphite", 12, "flip", 75],
    ["Sunset", "jason-lucia-sunset", "adaptive", "glass", "adaptive", 20, "inline", 100]
].map(([name, image, palette, style, panelFinish, cornerSize, lockClock, motionScale]) => ({
    name, file: image + ".jpeg", palette,
    settings: {
        surfaceStyle: style, desktopGround: style, dockGround: style,
        panelFinish, cornerSize, lockClock, motionScale,
        accentSaturation: name === "Monochrome" ? 0 : 100,
        dockShadow: style !== "classic", widgetShadow: style === "glass",
        barShadow: style === "liquid", wallpaperTransition: "fade"
    }
}))

// Each tuple is a block id, column, row and size, in control centre cells.
const layouts = [
    ["Compact", 4, 4, [["toggles",0,0,"2x2"], ["media",2,0,"2x2"], ["volume",0,2,"2x1"],
        ["brightness",2,2,"2x1"], ["shortcuts",0,3,"4x1"]]],
    ["Bento", 6, 6, [["toggles",0,0,"2x3"], ["media",2,0,"4x2"], ["volume",2,2,"2x1"],
        ["brightness",4,2,"2x1"], ["calendar",0,3,"2x3"], ["weather",2,3,"2x3"], ["tasks",4,3,"2x3"]]],
    ["Liquid", 4, 6, [["media",0,0,"4x2"], ["toggles",0,2,"2x3"], ["weather",2,2,"2x2"],
        ["volume",2,4,"2x1"], ["brightness",0,5,"2x1"], ["session",2,5,"2x1"]]],
    ["Minimal", 4, 3, [["toggles",0,0,"4x2"], ["volume",0,2,"2x1"], ["brightness",2,2,"2x1"]]],
    ["Dashboard", 6, 8, [["clock",0,0,"2x2"], ["weather",2,0,"2x2"], ["notifications",4,0,"2x8"],
        ["media",0,2,"4x2"], ["calendar",0,4,"2x4"], ["toggles",2,4,"2x2"],
        ["volume",2,6,"2x1"], ["brightness",2,7,"2x1"]]]
].map(([name, columns, rows, cells]) => ({
    name, columns, rows, blocks: cells.map(([id,col,row,size]) => ({id,col,row,size}))
}))
