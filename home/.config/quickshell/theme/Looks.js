.pragma library

// Only visual settings belong here. Keep the user's widgets, launchers and shortcuts.
const collection = [
    ["Graphite", "japanese-castle-full-moon", "graphite_studio", "classic", "graphite", 14, "stacked", 100],
    ["Stone", "marble-statue-back", "graphite_light", "classic", "light", 14, "inline", 95],
    ["Sakura", "pagoda-fuji-blossom", "rose_pine", "glass", "graphite", 14, "inline", 95],
    ["Ocean", "capri-faraglioni", "nord", "glass", "graphite", 14, "inline", 90],
    ["Forest", "emerald-cliffs", "adaptive", "classic", "graphite", 12, "stacked", 90],
    ["Bourbon", "orange-tree-coast", "gruvbox_dark", "glass", "graphite", 14, "flip", 85],
    ["Steel", "warrior-blue-mist", "tokyo_night", "classic", "graphite", 12, "inline", 85],
    ["Slate", "heather-pond-moon", "catppuccin_mocha", "glass", "graphite", 16, "flip", 95],
    ["Carbon", "red-lamborghini-urus-rain", "crimson", "classic", "oled", 12, "flip", 75],
    ["Sunset", "jason-lucia-sunset", "cyberpunk", "glass", "graphite", 14, "inline", 100]
].map(([name, image, palette, style, panelFinish, cornerSize, lockClock, motionScale]) => ({
    name, file: image + ".jpeg", palette,
    settings: {
        surfaceStyle: style, desktopGround: style, dockGround: style,
        panelFinish, cornerSize, lockClock, motionScale,
        accentSaturation: 100,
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
