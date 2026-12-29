// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   P A L E T T E S                                                        │
// │   Graphite Studio curated colour schemes · zero neon                     │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton

import QtQuick

// Single source of truth for studio palettes.
// Existing IDs are preserved for profile & gallery compatibility, while every
// palette follows the calm Graphite Studio tonal language with zero neon.
QtObject {
    id: root

    readonly property var list: [
        {
            id: "graphite_studio",
            name: "Graphite Studio",
            badge: "Warm Graphite",
            swatches: ["#E8B98A", "#D9A479", "#785A50", "#4F635B"],
            colors: {
                background: "#0D0C0B", surface: "#1A1816", surfaceHover: "#24211E",
                border: "#2A2724", text: "#EDE8E3", textMuted: "#9A938C",
                accent: "#E8B98A", accentHover: "#D9A479", accentText: "#141210",
                red: "#D46A6A", green: "#7BAE7F", yellow: "#D9B26F", blue: "#7A9EC2"
            }
        },
        {
            id: "graphite_light",
            name: "Graphite Studio Light",
            badge: "Warm Stone",
            swatches: ["#C88D5D", "#B57B4C", "#8C7268", "#5E756B"],
            colors: {
                background: "#F5F2EE", surface: "#FFFFFF", surfaceHover: "#EFEAE3",
                border: "#DDD6CE", text: "#1A1816", textMuted: "#5C5650",
                accent: "#C88D5D", accentHover: "#B57B4C", accentText: "#FFFFFF",
                red: "#B85555", green: "#527F57", yellow: "#B0893D", blue: "#53769B"
            }
        },
        {
            id: "catppuccin_mocha",
            name: "Studio Slate",
            badge: "Dusty Plum",
            swatches: ["#9F8CAB", "#B59EB8", "#7A9EC2", "#7BAE7F"],
            colors: {
                background: "#100F12", surface: "#1B191E", surfaceHover: "#252229",
                border: "#2C2830", text: "#EDE8E3", textMuted: "#9A938C",
                accent: "#A893B5", accentHover: "#967FA5", accentText: "#141210",
                red: "#CC727A", green: "#7FA886", yellow: "#CBB382", blue: "#839CB8"
            }
        },
        {
            id: "catppuccin_latte",
            name: "Warm Parchment",
            badge: "Light Stone",
            swatches: ["#785A50", "#4F635B", "#65586E", "#545D6B"],
            colors: {
                background: "#F2EEE9", surface: "#FAF8F5", surfaceHover: "#EAE4DC",
                border: "#D8D0C6", text: "#23201D", textMuted: "#665F58",
                accent: "#8C6549", accentHover: "#75523A", accentText: "#FAF8F5",
                red: "#AD5252", green: "#4F7854", yellow: "#A37E38", blue: "#4E6E91"
            }
        },
        {
            id: "tokyo_night",
            name: "Midnight Steel",
            badge: "Cool Graphite",
            swatches: ["#8AA4BE", "#708BA6", "#65586E", "#7BAE7F"],
            colors: {
                background: "#0D0E10", surface: "#17191C", surfaceHover: "#202328",
                border: "#26292E", text: "#E8E6E3", textMuted: "#91969E",
                accent: "#8FA8C2", accentHover: "#7A94B0", accentText: "#111316",
                red: "#C97272", green: "#7EA684", yellow: "#CBB17D", blue: "#8FA8C2"
            }
        },
        {
            id: "gruvbox_dark",
            name: "Bourbon Bronze",
            badge: "Warm Umber",
            swatches: ["#D4A36A", "#BE8E55", "#7C6E58", "#89A37E"],
            colors: {
                background: "#12100E", surface: "#1D1A17", surfaceHover: "#28231E",
                border: "#2E2924", text: "#ECE5DB", textMuted: "#9E9386",
                accent: "#D4A36A", accentHover: "#C28F54", accentText: "#141210",
                red: "#C97065", green: "#8AA37B", yellow: "#D4AE6A", blue: "#8098A6"
            }
        },
        {
            id: "nord",
            name: "Nordic Mist",
            badge: "Muted Frost",
            swatches: ["#8EADB8", "#7494A1", "#5C6B73", "#8FA896"],
            colors: {
                background: "#0F1112", surface: "#191C1E", surfaceHover: "#222629",
                border: "#282D30", text: "#EAEAE8", textMuted: "#939A9E",
                accent: "#91B0BB", accentHover: "#7C9CA8", accentText: "#101314",
                red: "#C27575", green: "#85A38C", yellow: "#CEB584", blue: "#86A0B5"
            }
        },
        {
            id: "rose_pine",
            name: "Dusk Terracotta",
            badge: "Soft Clay",
            swatches: ["#D4A59A", "#C18E82", "#65586E", "#7B989E"],
            colors: {
                background: "#110F0F", surface: "#1C1919", surfaceHover: "#262222",
                border: "#2D2828", text: "#EDE7E4", textMuted: "#9C928E",
                accent: "#D4A59A", accentHover: "#C28F84", accentText: "#141210",
                red: "#C9767D", green: "#7FA096", yellow: "#D6B485", blue: "#86A2B0"
            }
        },
        {
            id: "cyberpunk",
            name: "Carbon Amber",
            badge: "Studio Amber",
            swatches: ["#DFB07A", "#C49159", "#6E5D4F", "#87A68F"],
            colors: {
                background: "#0B0A09", surface: "#161412", surfaceHover: "#211E1B",
                border: "#2A2622", text: "#EDE8E3", textMuted: "#968E86",
                accent: "#DFB07A", accentHover: "#CCA06B", accentText: "#141210",
                red: "#CC706B", green: "#7FA886", yellow: "#DFB07A", blue: "#7D9AB5"
            }
        },
        {
            id: "bauhaus",
            name: "Raw Clay",
            badge: "Architectural",
            swatches: ["#C97C63", "#B4674E", "#D6B480", "#8A9AA6"],
            colors: {
                background: "#100F0E", surface: "#1B1917", surfaceHover: "#262320",
                border: "#2D2926", text: "#ECE7E2", textMuted: "#99918A",
                accent: "#C97C63", accentHover: "#B56A52", accentText: "#141210",
                red: "#C96D63", green: "#7FA17E", yellow: "#D4B07A", blue: "#7E98AD"
            }
        },
        {
            id: "crimson",
            name: "Aged Copper",
            badge: "Smoked Cedar",
            swatches: ["#C98878", "#B27060", "#785A50", "#919E8A"],
            colors: {
                background: "#0F0C0C", surface: "#1A1514", surfaceHover: "#241E1D",
                border: "#2C2422", text: "#EDE6E2", textMuted: "#9B908C",
                accent: "#C98878", accentHover: "#B67363", accentText: "#141210",
                red: "#C96E6E", green: "#7E9E82", yellow: "#D1AD75", blue: "#7D97AD"
            }
        }
    ]

    function byId(paletteId: string): var {
        return root.list.find(palette => palette.id === paletteId) ?? null
    }
}
