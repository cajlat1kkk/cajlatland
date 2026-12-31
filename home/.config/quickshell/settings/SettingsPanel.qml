// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G S   P A N E L                                            │
// │   Windows 11 Fluent navigation & hubs on Graphite Studio design tokens   │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

import "../theme"
import "../services"
import "../components"

Item {
    id: root

    signal closed()
    signal panelRequested(string panel)

    property bool collapsed: false
    property var hoveredRailItem: null
    property real hoveredRailY: 0

    readonly property int sidebarExpandedWidth: 268
    readonly property int sidebarCollapsedWidth: 68
    readonly property int sidebarWidth: root.collapsed ? root.sidebarCollapsedWidth : root.sidebarExpandedWidth

    Component.onCompleted: {
        VersionService.listFiles()
        SwitcherService.refresh()
        LaptopPowerService.subscribe()
    }
    Component.onDestruction: LaptopPowerService.release()

    // Ctrl+K / Ctrl+F focuses the global "Find a setting" box.
    Shortcut {
        sequences: ["Ctrl+K", "Ctrl+F"]
        onActivated: {
            if (root.collapsed)
                root.collapsed = false
            search.forceActiveFocus()
            search.selectAll()
        }
    }

    FileView {
        id: hostFile
        path: "/etc/hostname"
        printErrors: false
    }

    readonly property string hostName: {
        const raw = hostFile.loaded ? hostFile.text().trim() : ""
        return raw !== "" ? raw : (Quickshell.env("HOSTNAME") || "cajlatland")
    }

    readonly property bool hasUpdatesAttention:
        VersionService.behind > 0 || VersionService.unsynced || VersionService.pendingFilesCount > 0

    // ── LEGACY 17 SECTIONS (preserved for deep links, search & visual tests) ──

    readonly property var sections: [
        { id: "bar", category: "shell", icon: "󰧨", label: Tr.t("Bar"),
          blurb: Tr.t("How the top bar is drawn, what it carries and its workspaces."),
          tabs: [{ id: "style", label: Tr.t("Style") },
                 { id: "layout", label: Tr.t("Layout") },
                 { id: "workspaces", label: Tr.t("Workspaces") }],
          keywords: "bar style grouped spread one capsule bezel frame rounded corners screen sides capsules wallpaper every screen monitors height margin scale ground glass classic liquid shadow layout left right split drag catalogue chip icon ring figure hover shape modules media claude battery timer volume brightness network wifi speed download upload traffic bluetooth weather stats cpu updates pet capture record screenshot buttons workspaces strip dots bars rings numbers roman kanji greek apps icons shown available shared per screen панель верхняя строка модули рабочие столы",
          page: barPage },

        { id: "island", category: "shell", icon: "󰌢", label: Tr.t("Island"),
          blurb: Tr.t("The island at rest, what runs beside the time, and notifications."),
          tabs: [{ id: "island", label: Tr.t("The island") },
                 { id: "notifications", label: Tr.t("Notifications") }],
          keywords: "island notch floating glance hover clock time date seconds format beside running activities privacy microphone camera recording virtual machines workspace notification notifications toast do not disturb silence timeout history clear островок уведомления не беспокоить",
          page: islandPage },

        { id: "controls", category: "shell", icon: "󰕰", label: Tr.t("Control Centre"),
          blurb: Tr.t("What the island opens onto when you click it."),
          tabs: [],
          keywords: "controls control centre center panel doors buttons row pet games notes board tasks kanban stats blocks grid toggles tiles arrange edit tray wifi bluetooth airplane microphone focus song music recognise shazam keep awake caffeine clock time центр управления плитки переключатели",
          page: controlsPage },

        { id: "launcher", category: "shell", icon: "󰍉", label: Tr.t("Launcher"),
          blurb: Tr.t("Search, sigils and the clipboard history."),
          tabs: [{ id: "results", label: Tr.t("Results") },
                 { id: "sigils", label: Tr.t("Sigils") },
                 { id: "clipboard", label: Tr.t("Clipboard") }],
          keywords: "launcher search apps results fallback fallbacks web address url browser terminal command calculate run window timer note task board prefix sigil order recent frequency clipboard history copy paste images wipe lock лаунчер поиск приложения буфер обмена",
          page: launcherPage },

        { id: "dock", category: "shell", icon: "󱂩", label: Tr.t("Dock"),
          blurb: Tr.t("The dock and the applications kept on it."),
          tabs: [],
          keywords: "dock apps applications launcher pinned kept favourite favorite running edge bottom left right align icon size magnify ground glass classic liquid background opacity shadow autohide taskbar menu windows close every screen monitors док панель задач закреплённые",
          page: dockPage },

        { id: "widgets", category: "shell", icon: "󰕮", label: Tr.t("Desktop"),
          blurb: Tr.t("What sits on the wallpaper, under the windows."),
          tabs: [],
          keywords: "widgets desktop wallpaper widget place drag size shape arrange edit tray face theme analogue modern sticker ground glass classic liquid background opacity shadow edges deck notes spectrum empty workspace виджеты рабочий стол заметки",
          page: widgetsPage },

        { id: "modules", category: "shell", icon: "󰆧", label: Tr.t("Modules"),
          blurb: Tr.t("What the modules know, on the bar, the desktop and the panels."),
          tabs: [],
          keywords: "modules weather location place city github contributions username markets crypto bitcoin price currency exchange rate pet creature plush paper pixel egg species style lyrics lrclib song music media card cover shape round circle captures screenshots recordings photos file names suffix calendar events google outlook icloud ics ical link agenda khal notes note handwriting модули погода календарь скриншоты",
          page: modulesPage },

        { id: "appearance", category: "desk", icon: "󰏘", label: Tr.t("Appearance"),
          blurb: Tr.t("Wallpaper, terminal, fonts and the shell's motion."),
          tabs: [{ id: "surfaces", label: Tr.t("Desktop surfaces"),
                   terms: [Tr.t("Focus mode"), Tr.t("Corner radius"), Tr.t("Shadow intensity"),
                           Tr.t("Liquid edge light"), Tr.t("Settings palette"), Tr.t("Settings background opacity"), Tr.t("Graphite"), "OLED", Tr.t("Accent saturation")] },
                 { id: "looks", label: Tr.t("Style gallery") },
                 { id: "wallpaper", label: Tr.t("Wallpaper") },
                 { id: "terminal", label: Tr.t("Terminal") },
                 { id: "file-manager", label: Tr.t("File manager") },
                 { id: "type", label: Tr.t("Type"), terms: [Tr.t("Interface density")] },
                 { id: "motion", label: Tr.t("Motion") }],
          keywords: "density graphite oled focus mode corner radius плотность графит концентрация радиус appearance personalization theme colour color palette wallpaper обои тема персонализация transition fade wipe wave circle random terminal kitty ground glass greeting fastfetch fa scene lava lamp critters koi invaders font family sans mono nerd icons typeface шрифт animation speed pace curve easing motion game mode performance file manager nautilus sidebar opacity проводник файлы прозрачность боковая панель apparence thème couleur fond d'écran police transparence gestionnaire fichiers erscheinungsbild farbe hintergrundbild schriftart transparenz dateimanager apariencia tema fondo pantalla fuente transparencia",
          page: appearancePage },

        { id: "windows", category: "desk", icon: "󰖯", label: Tr.t("Windows"),
          blurb: Tr.t("How Hyprland lays out, draws and animates windows."),
          tabs: [],
          keywords: "windows layout dwindle master scrolling rounding border gaps inner outer opacity inactive blur refraction glass hyprglass shadow animation preset hyprland окна скругление отступы размытие",
          page: windowsPage },

        { id: "scratchpads", category: "desk", icon: "󰖲", label: Tr.t("Scratchpads"),
          blurb: Tr.t("Special workspaces with a name, a key, an icon and a command."),
          tabs: [],
          keywords: "scratchpad scratchpads special workspace named toggle key shortcut command script terminal app launch icon glyph скратчпад быстрые окна",
          page: scratchpadsPage },

        { id: "monitors", category: "desk", icon: "󰍹", label: Tr.t("Displays"),
          blurb: Tr.t("Screen layout, modes and the laptop lid."),
          tabs: [{ id: "arrangement", label: Tr.t("Arrangement") },
                 { id: "screen", label: Tr.t("The screen") },
                 { id: "lid", label: Tr.t("The lid") }],
          keywords: "displays monitor screen resolution refresh scale rotate transform vrr mirror extend primary lid clamshell laptop close brightness dim darker below backlight floor экран монитор дисплей разрешение масштаб яркость крышка",
          page: monitorsPage },

        { id: "input", category: "desk", icon: "󰍽", label: Tr.t("Input"),
          blurb: Tr.t("Keyboard, mouse and touchpad."),
          tabs: [{ id: "keyboard", label: Tr.t("Keyboard") },
                 { id: "mouse", label: Tr.t("Mouse") },
                 { id: "touchpad", label: Tr.t("Touchpad") }],
          keywords: "input keyboard layout repeat mouse sensitivity pointer cursor size colour color shake find gestures touchpad scrolling ввод клавиатура мышь тачпад жесты прокрутка entrée clavier souris pavé tactile gestes eingabe tastatur maus touchpad gesten entrada teclado ratón panel táctil gestos",
          page: inputPage },

        { id: "keys", category: "desk", icon: "󰌌", label: Tr.t("Keys"),
          blurb: Tr.t("Every keybinding, the shell's and Hyprland's."),
          tabs: [{ id: "all", label: Tr.t("All shortcuts") },
                 { id: "shell", label: Tr.t("The shell's own") },
                 { id: "compositor", label: Tr.t("Hyprland and system") },
                 { id: "applications", label: Tr.t("Default applications") }],
          keywords: "keys shortcut shortcuts binding hotkey super win клавиши бинды горячие сочетания раскладка приложения по умолчанию touches raccourcis clavier tastenkürzel tasten teclas atajos",
          page: keysPage },

        { id: "session", category: "session", icon: "󰌾", label: Tr.t("Session"),
          blurb: Tr.t("Your account, the lock screen, face unlock and idle behaviour."),
          tabs: [{ id: "lock", label: Tr.t("Lock screen") },
                 { id: "face", label: Tr.t("Face unlock") },
                 { id: "idle", label: Tr.t("When you leave") }],
          keywords: "session lock blur password suspend security idle timeout sleep screen off dpms away never lock after avatar picture name account clock stacked inline flip face unlock howdy camera infrared enrol enroll scan faces recognise music song lyrics cover now playing сеанс аккаунт учётная запись блокировка пароль лицо caméra verrouillage bildschirmsperre bloqueo",
          page: sessionPage },

        { id: "datetime", category: "session", icon: "󰥔", label: Tr.t("Language & Date"),
          blurb: Tr.t("Language, time zone, date and clock format."),
          tabs: [{ id: "language", label: Tr.t("Language") },
                 { id: "datetime", label: Tr.t("Date & Time") }],
          keywords: "language locale system date time clock timezone 24-hour 12-hour format ntp язык дата время система часы секунды часовой пояс langue heure fuseau horaire sprache datum uhrzeit zeitzone idioma fecha hora zona horaria",
          page: datetimePage },

        { id: "system", category: "session", icon: "󰍛", label: Tr.t("System"),
          blurb: Tr.t("Profiles, updates, language and this machine."),
          tabs: [{ id: "profiles", label: Tr.t("Profiles") },
                 { id: "updates", label: Tr.t("Updates") },
                 { id: "diagnostics", label: Tr.t("Diagnostics") },
                 { id: "machine", label: Tr.t("This machine") }],
          keywords: "diagnostics doctor диагностика панель восстановление system about version update updates upgrade обновление обновления changelog commits cpu memory uptime reset defaults language french german spanish russian english profile profiles профили switch rename duplicate delete import export backup file json changed files edited deleted restore wallpapers .new config dotfiles keep mine système diagnostic mises à jour profils diagnose aktualisierungen systemdiagnose diagnósticos actualizaciones perfiles",
          page: systemPage },

        { id: "about", category: "session", icon: "󰋼", label: Tr.t("About us"),
          blurb: Tr.t("About the project and its author"), tabs: [],
          keywords: "author project profile github cajlat1kk cajlatland автор проект профиль о системе à propos über uns acerca de", page: aboutPage },

        { id: "power", category: "session", icon: "󰁹", label: Tr.t("Power & battery"),
          blurb: Tr.t("Battery usage, power modes, 60 Hz saver, thermals and RAM optimization."),
          tabs: [{ id: "power", label: Tr.t("Power & battery") },
                 { id: "memory", label: Tr.t("Memory & performance") }],
          keywords: "power battery energy eco saver 60hz refresh rate hz watts health charge limit thermal temperature ssd cpu gpu fan memory ram ozu cache trim low ram quiet night питание батарея энергия энергосбережение герцовка память озу кэш температура",
          page: powerPage }
    ]

    // ── WINDOWS 11 TOP-LEVEL SIDEBAR CATEGORIES ─────────────────────────────

    readonly property var navItems: [
        { navId: "home", icon: "home", label: Tr.t("Home"),
          subtitle: Tr.t("Overview, quick actions and device status"),
          directSection: "", directTab: "", hasBadge: false },
        { navId: "system_hub", icon: "monitors", label: Tr.t("System"),
          subtitle: Tr.t("Displays, notifications, diagnostics and device info"),
          directSection: "", directTab: "", hasBadge: false },
        { navId: "personalization", icon: "appearance", label: Tr.t("Personalization"),
          subtitle: Tr.t("Background, colour palette, surfaces, fonts and motion"),
          directSection: "", directTab: "", hasBadge: false },
        { navId: "shell_hub", icon: "bar", label: Tr.t("Bar, Island & Dock"),
          subtitle: Tr.t("Top bar, dynamic island, control centre and application dock"),
          directSection: "", directTab: "", hasBadge: false },
        { navId: "desktop_hub", icon: "windows", label: Tr.t("Windows & Desktop"),
          subtitle: Tr.t("Hyprland window rules, desktop widgets and scratchpads"),
          directSection: "", directTab: "", hasBadge: false },
        { navId: "apps_hub", icon: "launcher", label: Tr.t("Launcher & Modules"),
          subtitle: Tr.t("Application launcher, clipboard, default apps and module feeds"),
          directSection: "", directTab: "", hasBadge: false },
        { navId: "input_hub", icon: "input", label: Tr.t("Input & Shortcuts"),
          subtitle: Tr.t("Keyboard, layout switcher, mouse, touchpad and hotkeys"),
          directSection: "", directTab: "", hasBadge: false },
        { navId: "accounts_hub", icon: "session", label: Tr.t("Accounts & Session"),
          subtitle: Tr.t("Account, lock screen, face unlock, idle timers and profiles"),
          directSection: "", directTab: "", hasBadge: false },
        { navId: "time_lang", icon: "datetime", label: Tr.t("Time & Language"),
          subtitle: Tr.t("Language, time zone, date and clock format."),
          directSection: "datetime", directTab: "language", hasBadge: false },
        { navId: "updates_hub", icon: "refresh", label: Tr.t("Update & Recovery"),
          subtitle: Tr.t("Check updates, changed files, backups and recovery"),
          directSection: "system", directTab: "updates", hasBadge: true }
    ]

    readonly property var featuredPalettes: [
        "graphite_studio", "graphite_light", "catppuccin_mocha", "nord", "adaptive"
    ]

    // Cards inside each Windows 11 Category Hub
    function hubCardsFor(navId: string): var {
        switch (navId) {
        case "system_hub":
            return [
                { icon: "power", title: Tr.t("Power & battery"),
                  subtitle: Tr.t("Battery, power modes, 60 Hz saver and cooling telemetry."),
                  section: "power", tab: "power" },
                { icon: "zap", title: Tr.t("Memory & performance"),
                  subtitle: Tr.t("Live RAM usage, low-RAM mode, sleeping services and cache trim."),
                  section: "power", tab: "memory" },
                { icon: "monitors", title: Tr.t("Displays"),
                  subtitle: Tr.t("Screen layout, modes and the laptop lid."),
                  section: "monitors", tab: "arrangement" },
                { icon: "island", title: Tr.t("Notifications"),
                  subtitle: Tr.t("Do not disturb, banners, timeout and history."),
                  section: "island", tab: "notifications" },
                { icon: "shield", title: Tr.t("Diagnostics"),
                  subtitle: Tr.t("Health checks, doctor report and shell recovery."),
                  section: "system", tab: "diagnostics" },
                { icon: "system", title: Tr.t("This machine"),
                  subtitle: Tr.t("Processor, memory, uptime and hardware details."),
                  section: "system", tab: "machine" },
                { icon: "about", title: Tr.t("About us"),
                  subtitle: Tr.t("About the project and its author"),
                  section: "about", tab: "" }
            ]
        case "personalization":
            return [
                { icon: "sparkles", title: Tr.t("Style gallery"),
                  subtitle: Tr.t("Curated themes, palettes and one-click presets."),
                  section: "appearance", tab: "looks" },
                { icon: "appearance", title: Tr.t("Wallpaper"),
                  subtitle: Tr.t("Static and animated wallpapers, transitions and favourites."),
                  section: "appearance", tab: "wallpaper" },
                { icon: "sliders", title: Tr.t("Desktop surfaces"),
                  subtitle: Tr.t("Glass, liquid, focus mode, corner radius and panel finish."),
                  section: "appearance", tab: "surfaces" },
                { icon: "book", title: Tr.t("Type"),
                  subtitle: Tr.t("Interface fonts, monospace font and UI density."),
                  section: "appearance", tab: "type" },
                { icon: "zap", title: Tr.t("Motion"),
                  subtitle: Tr.t("Animation pace, easing curve and game mode."),
                  section: "appearance", tab: "motion" },
                { icon: "command", title: Tr.t("Terminal"),
                  subtitle: Tr.t("Kitty glass ground, opacity and startup greeting."),
                  section: "appearance", tab: "terminal" },
                { icon: "folder", title: Tr.t("File manager"),
                  subtitle: Tr.t("Nautilus window style, transparency and sidebar shade."),
                  section: "appearance", tab: "file-manager" }
            ]
        case "shell_hub":
            return [
                { icon: "bar", title: Tr.t("Bar"),
                  subtitle: Tr.t("How the top bar is drawn, what it carries and its workspaces."),
                  section: "bar", tab: "style" },
                { icon: "sliders", title: Tr.t("Layout"),
                  subtitle: Tr.t("Arrange modules and capsules along the top bar."),
                  section: "bar", tab: "layout" },
                { icon: "app-window", title: Tr.t("Workspaces"),
                  subtitle: Tr.t("Workspace indicators, numbers and running app icons."),
                  section: "bar", tab: "workspaces" },
                { icon: "island", title: Tr.t("Island"),
                  subtitle: Tr.t("The island at rest, what runs beside the time, and notifications."),
                  section: "island", tab: "island" },
                { icon: "controls", title: Tr.t("Control Centre"),
                  subtitle: Tr.t("What the island opens onto when you click it."),
                  section: "controls", tab: "" },
                { icon: "dock", title: Tr.t("Dock"),
                  subtitle: Tr.t("The dock and the applications kept on it."),
                  section: "dock", tab: "" }
            ]
        case "desktop_hub":
            return [
                { icon: "windows", title: Tr.t("Windows"),
                  subtitle: Tr.t("How Hyprland lays out, draws and animates windows."),
                  section: "windows", tab: "" },
                { icon: "widgets", title: Tr.t("Desktop"),
                  subtitle: Tr.t("What sits on the wallpaper, under the windows."),
                  section: "widgets", tab: "" },
                { icon: "scratchpads", title: Tr.t("Scratchpads"),
                  subtitle: Tr.t("Special workspaces with a name, a key, an icon and a command."),
                  section: "scratchpads", tab: "" }
            ]
        case "apps_hub":
            return [
                { icon: "launcher", title: Tr.t("Launcher"),
                  subtitle: Tr.t("Search, sigils and the clipboard history."),
                  section: "launcher", tab: "results" },
                { icon: "file", title: Tr.t("Clipboard"),
                  subtitle: Tr.t("Clipboard history size, images and lock wipe."),
                  section: "launcher", tab: "clipboard" },
                { icon: "app-window", title: Tr.t("Default applications"),
                  subtitle: Tr.t("Browser, terminal, editor and file manager roles."),
                  section: "keys", tab: "applications" },
                { icon: "modules", title: Tr.t("Modules"),
                  subtitle: Tr.t("What the modules know, on the bar, the desktop and the panels."),
                  section: "modules", tab: "" }
            ]
        case "input_hub":
            return [
                { icon: "input", title: Tr.t("Keyboard"),
                  subtitle: Tr.t("Keyboard layouts, repeat rate and switching options."),
                  section: "input", tab: "keyboard" },
                { icon: "languages", title: "Cajlatland Switcher",
                  subtitle: Tr.t("Automatic layout switcher, AI model, dictionary and exclusions."),
                  section: "", tab: "", action: "switcher",
                  badge: SwitcherService.statusLabel },
                { icon: "sliders", title: Tr.t("Mouse"),
                  subtitle: Tr.t("Pointer sensitivity, cursor theme, size and shake to find."),
                  section: "input", tab: "mouse" },
                { icon: "sparkles", title: Tr.t("Touchpad"),
                  subtitle: Tr.t("Natural scrolling, tap-to-click and multi-finger gestures."),
                  section: "input", tab: "touchpad" },
                { icon: "keys", title: Tr.t("Keys"),
                  subtitle: Tr.t("Every keybinding, the shell's and Hyprland's."),
                  section: "keys", tab: "all" }
            ]
        case "accounts_hub":
            return [
                { icon: "session", title: Tr.t("Lock screen"),
                  subtitle: Tr.t("Your account, the lock screen, face unlock and idle behaviour."),
                  section: "session", tab: "lock" },
                { icon: "shield", title: Tr.t("Face unlock"),
                  subtitle: Tr.t("Infrared camera enrollment and hands-free unlock."),
                  section: "session", tab: "face" },
                { icon: "datetime", title: Tr.t("When you leave"),
                  subtitle: Tr.t("Automatic lock, screen sleep and suspend timeouts."),
                  section: "session", tab: "idle" },
                { icon: "book", title: Tr.t("Profiles"),
                  subtitle: Tr.t("Switch, duplicate, export or reset configuration profiles."),
                  section: "system", tab: "profiles" }
            ]
        default:
            return []
        }
    }

    function relatedLinksFor(sectionId: string): var {
        switch (sectionId) {
        case "appearance":
            return [
                { icon: "windows", title: Tr.t("Windows"), subtitle: Tr.t("How Hyprland lays out, draws and animates windows."), section: "windows", tab: "" },
                { icon: "bar", title: Tr.t("Bar"), subtitle: Tr.t("How the top bar is drawn, what it carries and its workspaces."), section: "bar", tab: "style" },
                { icon: "monitors", title: Tr.t("Displays"), subtitle: Tr.t("Screen layout, modes and the laptop lid."), section: "monitors", tab: "arrangement" }
            ]
        case "bar":
        case "island":
        case "controls":
        case "dock":
            return [
                { icon: "appearance", title: Tr.t("Desktop surfaces"), subtitle: Tr.t("Glass, liquid, focus mode, corner radius and panel finish."), section: "appearance", tab: "surfaces" },
                { icon: "widgets", title: Tr.t("Desktop"), subtitle: Tr.t("What sits on the wallpaper, under the windows."), section: "widgets", tab: "" },
                { icon: "modules", title: Tr.t("Modules"), subtitle: Tr.t("What the modules know, on the bar, the desktop and the panels."), section: "modules", tab: "" }
            ]
        case "input":
        case "keys":
            return [
                { icon: "languages", title: "Cajlatland Switcher", subtitle: Tr.t("Automatic layout switcher, AI model, dictionary and exclusions."), section: "", tab: "", action: "switcher", badge: SwitcherService.statusLabel },
                { icon: "datetime", title: Tr.t("Language & Date"), subtitle: Tr.t("Language, time zone, date and clock format."), section: "datetime", tab: "language" }
            ]
        case "monitors":
        case "windows":
        case "widgets":
        case "scratchpads":
            return [
                { icon: "appearance", title: Tr.t("Personalization"), subtitle: Tr.t("Background, colour palette, surfaces, fonts and motion"), section: "personalization", tab: "" },
                { icon: "keys", title: Tr.t("Keys"), subtitle: Tr.t("Every keybinding, the shell's and Hyprland's."), section: "keys", tab: "all" }
            ]
        case "session":
        case "datetime":
            return [
                { icon: "book", title: Tr.t("Profiles"), subtitle: Tr.t("Switch, duplicate, export or reset configuration profiles."), section: "system", tab: "profiles" },
                { icon: "input", title: Tr.t("Keyboard"), subtitle: Tr.t("Keyboard layouts, repeat rate and switching options."), section: "input", tab: "keyboard" }
            ]
        case "system":
        case "about":
            return [
                { icon: "shield", title: Tr.t("Diagnostics"), subtitle: Tr.t("Health checks, doctor report and shell recovery."), section: "system", tab: "diagnostics" },
                { icon: "about", title: Tr.t("About us"), subtitle: Tr.t("About the project and its author"), section: "about", tab: "" }
            ]
        default:
            return []
        }
    }

    readonly property var recommendedCards: [
        { icon: "power", title: Tr.t("Power & battery"),
          subtitle: LaptopPowerService.thermalSummary,
          section: "power", tab: "power" },
        { icon: "zap", title: Tr.t("Memory & performance"),
          subtitle: Tr.t("Low-RAM mode, sleeping services and cache trim"),
          section: "power", tab: "memory" },
        { icon: "appearance", title: Tr.t("Wallpaper"),
          subtitle: Tr.t("Choose background and transitions"),
          section: "appearance", tab: "wallpaper" },
        { icon: "monitors", title: Tr.t("Displays"),
          subtitle: Tr.t("Arrangement, refresh rate and scale"),
          section: "monitors", tab: "arrangement" },
        { icon: "languages", title: "Cajlatland Switcher",
          subtitle: `${SwitcherService.statusLabel} · ${SwitcherService.pairLabel}`,
          section: "", tab: "", action: "switcher",
          badge: SwitcherService.statusLabel },
        { icon: "refresh", title: Tr.t("Updates"),
          subtitle: Tr.t("Check updates and apply config changes"),
          section: "system", tab: "updates" }
    ]

    readonly property string guide: "https://github.com/cajlat1kkk/cajlatland#readme"

    // ── NAVIGATION TRAIL & BREADCRUMB STATE ─────────────────────────────────

    property var trail: [{ hub: "home", section: "", tab: "" }]
    property int cursor: 0
    property var visited: ({})

    readonly property string hub: root.trail[root.cursor].hub
    readonly property string section: root.trail[root.cursor].section
    readonly property string tab: root.trail[root.cursor].tab

    readonly property var activeNav:
        root.navItems.find(item => item.navId === root.hub) ?? root.navItems[0]

    readonly property var current:
        root.sections.find(entry => entry.id === root.section) ?? root.sections[0]

    readonly property bool searching: root.filter.trim() !== ""
    readonly property bool isHomeView: !root.searching && root.hub === "home" && root.section === ""
    readonly property bool isHubView: !root.searching && root.hub !== "home" && root.section === ""
    readonly property bool isSectionView: !root.searching && root.section !== ""
    readonly property bool showBreadcrumbParent:
        root.isSectionView && root.activeNav.directSection === "" && root.hub !== "home"

    readonly property bool canBack:
        root.searching || root.cursor > 0 || (root.section !== "" && root.activeNav.directSection === "")

    function firstTab(id: string): string {
        const entry = root.sections.find(other => other.id === id)
        return entry && entry.tabs.length > 0 ? entry.tabs[0].id : ""
    }

    function hubForSection(id: string, wantedTab: string): string {
        switch (id) {
        case "monitors":
        case "about":
        case "power":
            return "system_hub"
        case "island":
            return wantedTab === "notifications" ? "system_hub" : "shell_hub"
        case "appearance":
            return "personalization"
        case "bar":
        case "controls":
        case "dock":
            return "shell_hub"
        case "windows":
        case "widgets":
        case "scratchpads":
            return "desktop_hub"
        case "launcher":
        case "modules":
            return "apps_hub"
        case "keys":
            return wantedTab === "applications" ? "apps_hub" : "input_hub"
        case "input":
            return "input_hub"
        case "session":
            return "accounts_hub"
        case "datetime":
            return "time_lang"
        case "system":
            if (wantedTab === "updates")
                return "updates_hub"
            if (wantedTab === "profiles")
                return "accounts_hub"
            return "system_hub"
        default:
            return "home"
        }
    }

    function clearSearch(): void {
        search.text = ""
        root.rawFilter = ""
        root.filter = ""
    }

    function triggerCard(card: var): void {
        if (!card)
            return
        if (card.action === "switcher") {
            SwitcherService.openGui()
            return
        }
        if (card.section) {
            root.clearSearch()
            root.go(card.section, card.tab ?? "")
        }
    }

    function go(id: string, wanted: string): void {
        const nav = root.navItems.find(item => item.navId === id)
        let nextHub = root.hub
        let nextSection = ""
        let nextTab = ""

        if (nav) {
            nextHub = nav.navId
            if (nav.directSection !== "") {
                nextSection = nav.directSection
                nextTab = wanted !== undefined && wanted !== ""
                    ? wanted : (nav.directTab || root.firstTab(nextSection))
            } else {
                nextSection = ""
                nextTab = ""
            }
        } else {
            nextSection = id
            nextTab = wanted !== undefined && wanted !== ""
                ? wanted : (root.visited[id] ?? root.firstTab(id))
            nextHub = root.hubForSection(id, nextTab)
        }

        if (root.searching)
            root.clearSearch()

        if (nextHub === root.hub && nextSection === root.section && nextTab === root.tab)
            return

        const path = root.trail.slice(0, root.cursor + 1)
        path.push({ hub: nextHub, section: nextSection, tab: nextTab })
        root.trail = path
        root.cursor = path.length - 1
        page.contentY = 0
    }

    function show(part: string): void {
        if (part === root.tab)
            return
        const kept = Object.assign({}, root.visited)
        kept[root.section] = part
        root.visited = kept
        const nextHub = root.hubForSection(root.section, part)
        const path = root.trail.slice()
        path[root.cursor] = { hub: nextHub, section: root.section, tab: part }
        root.trail = path
        page.contentY = 0
    }

    function back(): void {
        if (root.searching) {
            root.clearSearch()
            return
        }
        if (root.cursor > 0) {
            root.cursor--
            page.contentY = 0
            return
        }
        if (root.section !== "" && root.activeNav.directSection === "")
            root.go(root.hub, "")
    }

    function forward(): void {
        if (root.cursor < root.trail.length - 1) {
            root.cursor++
            page.contentY = 0
        }
    }

    // ── GLOBAL SEARCH ───────────────────────────────────────────────────────

    property string rawFilter: ""
    property string filter: ""

    Timer {
        id: searchDebounce
        interval: 60
        onTriggered: root.filter = root.rawFilter
    }

    function highlight(label: string): string {
        const term = root.filter.trim().toLowerCase()
        const at = label.toLowerCase().indexOf(term)
        const escape = s => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        if (!term || at < 0)
            return escape(label)
        return escape(label.slice(0, at)) + "<b><u>" + escape(label.slice(at, at + term.length))
            + "</u></b>" + escape(label.slice(at + term.length))
    }

    function tabMatches(tab: var, term: string): bool {
        return tab.label.toLowerCase().includes(term)
            || (tab.terms ?? []).some(word => word.toLowerCase().includes(term))
    }

    function matches(entry: var): bool {
        const term = root.filter.trim().toLowerCase()
        if (term === "")
            return true
        return entry.label.toLowerCase().includes(term)
            || entry.keywords.includes(term)
            || entry.blurb.toLowerCase().includes(term)
            || entry.tabs.some(t => root.tabMatches(t, term))
    }

    readonly property var shown: root.sections.filter(entry => root.matches(entry))

    readonly property var switcherSearch: ({
        keywords: "cajlatland switcher layout keyboard grammar commas ai dictionary exclusions переключатель раскладка словарь грамматика запятые"
    })

    function inlineControlFor(key: string): Component {
        switch (key) {
        case "focus": return qcFocus
        case "dnd": return qcDnd
        case "nightlight": return qcNightLight
        case "quietnight": return qcQuietNight
        case "lowram": return qcLowRam
        case "hz60": return qcHz60
        case "autohz": return qcAutoHz
        case "gamemode": return qcGameMode
        case "groupnotif": return qcGroupNotif
        case "dock": return qcDock
        case "density": return qcDensity
        case "palette": return qcPalette
        default: return null
        }
    }

    readonly property var quickSearchControls: [
        { key: "focus", icon: "shield", title: Tr.t("Focus mode"),
          subtitle: Tr.t("Hide widgets and the dock. Silence non-critical notifications."),
          breadcrumb: Tr.t("Quick controls"), section: "appearance", tab: "surfaces",
          keywords: "focus mode concentration do not disturb dnd фокус концентрация" },
        { key: "dnd", icon: "island", title: Tr.t("Do Not Disturb"),
          subtitle: Tr.t("Silence notification banners"),
          breadcrumb: Tr.t("Notifications"), section: "island", tab: "notifications",
          keywords: "do not disturb dnd silence notifications не беспокоить уведомления" },
        { key: "nightlight", icon: "zap", title: Tr.t("Night light"),
          subtitle: Tr.t("Warm screen temperature for evening use"),
          breadcrumb: Tr.t("Displays"), section: "monitors", tab: "screen",
          keywords: "night light warm sunset blue light ночной свет" },
        { key: "quietnight", icon: "zap", title: Tr.t("Quiet night"),
          subtitle: Tr.t("Night light, Do Not Disturb and power saver in one click"),
          breadcrumb: Tr.t("Power & battery"), section: "power", tab: "power",
          keywords: "quiet night eco sleep dnd ночной тихий режим" },
        { key: "lowram", icon: "power", title: Tr.t("Low-RAM mode"),
          subtitle: Tr.t("Slower sensor polling, no empty desktop surfaces, single-screen dock"),
          breadcrumb: Tr.t("Memory & performance"), section: "power", tab: "memory",
          keywords: "low ram memory ozu optimize экономия памяти озу" },
        { key: "hz60", icon: "power", title: Tr.t("60 Hz saver"),
          subtitle: Tr.t("Current display refresh rate: %1").arg(PowerSaverService.currentHzLabel),
          breadcrumb: Tr.t("Power & battery"), section: "power", tab: "power",
          keywords: "60 hz refresh rate battery saver герцовка батарея" },
        { key: "autohz", icon: "monitors", title: Tr.t("Lower refresh rate on battery"),
          subtitle: Tr.t("Automatically switch %1 down to 60 Hz when unplugged").arg(PowerSaverService.nativeHzLabel),
          breadcrumb: Tr.t("Power & battery"), section: "power", tab: "power",
          keywords: "auto 60hz battery refresh rate герцовка авто батарея" },
        { key: "gamemode", icon: "zap", title: Tr.t("Game mode"),
          subtitle: Tr.t("Disable blur, shadows and animations for maximum performance"),
          breadcrumb: Tr.t("Memory & performance"), section: "appearance", tab: "motion",
          keywords: "game mode performance fps игровой режим производительность" },
        { key: "groupnotif", icon: "island", title: Tr.t("Group notifications by application"),
          subtitle: Tr.t("Collapse repeated alerts from the same app"),
          breadcrumb: Tr.t("Notifications"), section: "island", tab: "notifications",
          keywords: "group notifications apps history группировка уведомления" },
        { key: "dock", icon: "dock", title: Tr.t("Dock"),
          subtitle: Tr.t("Show or hide the application dock"),
          breadcrumb: Tr.t("Bar, Island & Dock"), section: "dock", tab: "",
          keywords: "dock taskbar apps док панель задач" },
        { key: "density", icon: "sliders", title: Tr.t("Interface density"),
          subtitle: Tr.t("Spacing and control height"),
          breadcrumb: Tr.t("Personalization"), section: "appearance", tab: "type",
          keywords: "density compact comfortable spacing плотность" },
        { key: "palette", icon: "appearance", title: Tr.t("Settings palette"),
          subtitle: Tr.t("Adaptive, Graphite, Light or OLED"),
          breadcrumb: Tr.t("Personalization"), section: "appearance", tab: "surfaces",
          keywords: "palette finish graphite oled light theme палитра тема графит" }
    ]

    readonly property var searchResults: {
        const term = root.filter.trim().toLowerCase()
        if (term === "")
            return []
        const out = []
        for (const qc of root.quickSearchControls) {
            if (qc.key === "hz60" || qc.key === "autohz") {
                if (!PowerSaverService.canLowerRefresh)
                    continue
            }
            if (qc.title.toLowerCase().includes(term)
                    || qc.subtitle.toLowerCase().includes(term)
                    || qc.keywords.includes(term)) {
                out.push({
                    icon: qc.icon,
                    title: qc.title,
                    subtitle: qc.subtitle,
                    breadcrumb: qc.breadcrumb,
                    section: qc.section,
                    tab: qc.tab,
                    action: "",
                    badge: "",
                    controlKey: qc.key
                })
            }
        }
        if (root.switcherSearch.keywords.includes(term)) {
            out.push({
                icon: "languages",
                title: "Cajlatland Switcher",
                subtitle: Tr.t("Automatic layout switcher, AI model, dictionary and exclusions."),
                breadcrumb: Tr.t("Input & Shortcuts"),
                section: "", tab: "", action: "switcher",
                badge: SwitcherService.statusLabel,
                controlKey: ""
            })
        }
        for (const entry of root.shown) {
            const parentHubId = root.hubForSection(entry.id, "")
            const parentNav = root.navItems.find(n => n.navId === parentHubId)
            const parentLabel = parentNav ? parentNav.label : ""
            const matchedTabs = entry.tabs.filter(t => root.tabMatches(t, term))
            if (matchedTabs.length > 0) {
                for (const part of matchedTabs) {
                    const tabHubId = root.hubForSection(entry.id, part.id)
                    const tabNav = root.navItems.find(n => n.navId === tabHubId)
                    out.push({
                        icon: entry.id,
                        title: part.label,
                        subtitle: entry.blurb,
                        breadcrumb: tabNav ? `${tabNav.label} › ${entry.label}` : entry.label,
                        section: entry.id, tab: part.id, action: "", badge: "", controlKey: ""
                    })
                }
            } else {
                out.push({
                    icon: entry.id,
                    title: entry.label,
                    subtitle: entry.blurb,
                    breadcrumb: parentLabel,
                    section: entry.id, tab: root.firstTab(entry.id), action: "", badge: "", controlKey: ""
                })
            }
        }
        return out
    }

    function openMatch(): void {
        const term = root.rawFilter.trim().toLowerCase()
        if (!term)
            return
        root.filter = root.rawFilter
        if (!root.searchResults.length)
            return
        const first = root.searchResults[0]
        root.triggerCard(first)
    }

    // ── MAIN LAYOUT ─────────────────────────────────────────────────────────

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ── WINDOWS 11 FLUENT SIDEBAR ON GRAPHITE STUDIO TOKENS ─────────────

        Rectangle {
            id: sidebarPane
            Layout.preferredWidth: root.sidebarWidth
            Layout.minimumWidth: root.sidebarWidth
            Layout.maximumWidth: root.sidebarWidth
            Layout.fillHeight: true
            color: Qt.alpha(Theme.sidebarBg, Theme.settingsAlpha)
            Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.durationMedium; easing.type: Theme.easing } }
            Behavior on Layout.minimumWidth { NumberAnimation { duration: Theme.durationMedium; easing.type: Theme.easing } }
            Behavior on Layout.maximumWidth { NumberAnimation { duration: Theme.durationMedium; easing.type: Theme.easing } }

            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: 1
                color: Theme.cardBorder
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.collapsed ? 10 : 14
                spacing: 10

                // Top compact Settings title + collapse toggle
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        Layout.alignment: root.collapsed ? Qt.AlignHCenter : Qt.AlignVCenter
                        radius: 7
                        color: Theme.accent

                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Qt.resolvedUrl("../theme/cajlatland_logo.png")
                            sourceClipRect: Qt.rect(240, 240, 560, 560)
                            mipmap: true
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.collapsed ? (root.collapsed = false) : root.go("home", "")
                        }
                    }

                    Text {
                        visible: !root.collapsed
                        Layout.fillWidth: true
                        text: Tr.t("Settings")
                        elide: Text.ElideRight
                        color: Theme.panelText
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        visible: !root.collapsed
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 6
                        color: collapseMouse.containsMouse ? Theme.hoverWash : "transparent"

                        LucideIcon {
                            anchors.centerIn: parent
                            name: "chevron-left"
                            size: 16
                            color: collapseMouse.containsMouse ? Theme.panelText : Theme.panelMuted
                        }

                        MouseArea {
                            id: collapseMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.collapsed = true
                        }
                    }
                }

                // Windows 11 Top-Left User Profile Card
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.collapsed ? 46 : 58
                    radius: 8
                    color: accountMouse.containsMouse ? Theme.hoverWash : "transparent"
                    border.color: accountMouse.containsMouse ? Theme.cardBorder : "transparent"
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: root.collapsed ? 0 : 8
                        anchors.rightMargin: root.collapsed ? 0 : 8
                        spacing: 10

                        Item {
                            Layout.preferredWidth: root.collapsed ? parent.width : 38
                            Layout.preferredHeight: 38

                            Avatar {
                                anchors.centerIn: parent
                                width: root.collapsed ? 32 : 38
                                height: root.collapsed ? 32 : 38
                                source: AccountService.avatar
                                initials: AccountService.initials
                                toneSeed: AccountService.name || Quickshell.env("USER") || "C"
                            }
                        }

                        ColumnLayout {
                            visible: !root.collapsed
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: AccountService.name || Quickshell.env("USER") || "User"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.panelText
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: ProfileService.current?.name || Tr.t("Local account")
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                color: Theme.panelMuted
                                elide: Text.ElideRight
                            }
                        }
                    }

                    MouseArea {
                        id: accountMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.go("accounts_hub", "")
                    }
                }

                // Windows 11 "Find a setting" Search Box with bottom copper focus indicator
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 6
                    color: root.collapsed
                        ? (searchIconMouse.containsMouse ? Theme.hoverWash : Theme.controlBg)
                        : Theme.controlBg
                    border.color: Theme.cardBorder
                    border.width: 1
                    clip: true

                    // Bottom copper focus underline (Windows 11 Fluent TextBox signature)
                    Rectangle {
                        visible: !root.collapsed
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: search.activeFocus ? 2 : 1
                        color: search.activeFocus ? Theme.accent : Theme.borderStrong

                        Behavior on color { ColorAnimation { duration: Theme.durationFast } }
                    }

                    LucideIcon {
                        visible: root.collapsed
                        anchors.centerIn: parent
                        name: "search"
                        size: 17
                        color: Theme.panelMuted
                    }

                    MouseArea {
                        id: searchIconMouse
                        anchors.fill: parent
                        visible: root.collapsed
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.collapsed = false
                            search.forceActiveFocus()
                        }
                    }

                    RowLayout {
                        visible: !root.collapsed
                        anchors.fill: parent
                        anchors.leftMargin: 11
                        anchors.rightMargin: 10
                        spacing: 8

                        TextInput {
                            id: search

                            Layout.fillWidth: true
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            color: Theme.panelText
                            selectByMouse: true
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.accentText
                            clip: true

                            onTextEdited: {
                                root.rawFilter = text
                                searchDebounce.restart()
                            }
                            Keys.onReturnPressed: root.openMatch()
                            Keys.onEnterPressed: root.openMatch()
                            Keys.onEscapePressed: event => {
                                if (search.text === "") {
                                    event.accepted = false
                                    return
                                }
                                root.clearSearch()
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                visible: search.text === ""
                                text: Tr.t("Find a setting")
                                elide: Text.ElideRight
                                font: search.font
                                color: Theme.panelDim
                            }
                        }

                        LucideIcon {
                            visible: search.text !== ""
                            name: "x"
                            size: 14
                            color: clearMouse.containsMouse ? Theme.panelText : Theme.panelMuted

                            MouseArea {
                                id: clearMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.clearSearch()
                            }
                        }

                        Rectangle {
                            visible: search.text === "" && !search.activeFocus
                            implicitWidth: hintKey.implicitWidth + 10
                            implicitHeight: 20
                            radius: 4
                            color: Theme.surfaceNested
                            border.color: Theme.cardBorder
                            border.width: 1

                            Text {
                                id: hintKey
                                anchors.centerIn: parent
                                text: "Ctrl+K"
                                font.family: Theme.fontMono
                                font.pixelSize: 10
                                color: Theme.panelDim
                            }
                        }

                        LucideIcon {
                            name: "search"
                            size: 15
                            color: search.activeFocus ? Theme.panelAccent : Theme.panelMuted
                        }
                    }
                }

                // 10-item Windows 11 Category Navigation List
                ListView {
                    id: sidebarView
                    objectName: "settingsSidebar"

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 3
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.navItems

                    delegate: Item {
                        id: navEntry

                        required property var modelData
                        readonly property bool active: !root.searching && navEntry.modelData.navId === root.hub
                        readonly property bool showDot: navEntry.modelData.hasBadge && root.hasUpdatesAttention

                        width: sidebarView.width
                        height: 40

                        Rectangle {
                            id: navRowBg
                            anchors.fill: parent
                            radius: 6
                            color: navEntry.active
                                ? Theme.controlBg
                                : (navMouse.containsMouse ? Theme.hoverWash : "transparent")
                            border.color: navEntry.active ? Theme.cardBorder : "transparent"
                            border.width: 1

                            Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                            // Windows 11 3px vertical copper accent indicator bar on left edge
                            Rectangle {
                                visible: navEntry.active
                                anchors.left: parent.left
                                anchors.leftMargin: 2
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3
                                height: 18
                                radius: 2
                                color: Theme.accent
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: root.collapsed ? 0 : 12
                                anchors.rightMargin: root.collapsed ? 0 : 10
                                spacing: 11

                                Item {
                                    Layout.preferredWidth: root.collapsed ? navRowBg.width : 20
                                    Layout.preferredHeight: 20

                                    LucideIcon {
                                        anchors.centerIn: parent
                                        name: navEntry.modelData.icon
                                        size: 18
                                        color: navEntry.active ? Theme.panelAccent
                                            : (navMouse.containsMouse ? Theme.panelText : Theme.panelMuted)
                                    }

                                    Rectangle {
                                        visible: root.collapsed && navEntry.showDot
                                        anchors.top: parent.top
                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        width: 6
                                        height: 6
                                        radius: Theme.radiusPill
                                        color: Theme.accent
                                    }
                                }

                                Text {
                                    visible: !root.collapsed
                                    Layout.fillWidth: true
                                    text: navEntry.modelData.label
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: navEntry.active ? Font.DemiBold : Font.Normal
                                    color: navEntry.active ? Theme.panelText
                                        : (navMouse.containsMouse ? Theme.panelText : Theme.panelMuted)
                                }

                                Rectangle {
                                    visible: !root.collapsed && navEntry.showDot
                                    Layout.preferredWidth: 7
                                    Layout.preferredHeight: 7
                                    radius: Theme.radiusPill
                                    color: Theme.accent
                                }
                            }

                            MouseArea {
                                id: navMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.go(navEntry.modelData.navId, "")
                                onContainsMouseChanged: {
                                    if (root.collapsed && containsMouse) {
                                        const pt = navEntry.mapToItem(root, 0, 0)
                                        root.hoveredRailY = pt.y + (navEntry.height - 32) / 2
                                        root.hoveredRailItem = navEntry.modelData
                                    } else if (root.hoveredRailItem === navEntry.modelData && !containsMouse) {
                                        root.hoveredRailItem = null
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── WINDOWS 11 CONTENT AREA ─────────────────────────────────────────

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 14
            Layout.margins: 24
            Layout.topMargin: 18

            // Top bar: Back / Forward + Breadcrumb Header + Guide / Close
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                IconButton {
                    lucideIcon: "chevron-left"
                    iconSize: 16
                    enabled: root.canBack
                    opacity: root.canBack ? 1 : 0.3
                    onClicked: root.back()
                }

                IconButton {
                    lucideIcon: "chevron-right"
                    iconSize: 16
                    enabled: root.cursor < root.trail.length - 1
                    opacity: root.cursor < root.trail.length - 1 ? 1 : 0.3
                    onClicked: root.forward()
                }

                // Windows 11 Breadcrumb Title
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Clickable parent category breadcrumb (e.g. "Personalization ›")
                        Text {
                            visible: root.showBreadcrumbParent
                            text: root.activeNav.label
                            font.family: Theme.fontFamily
                            font.pixelSize: 22
                            font.weight: Font.DemiBold
                            color: crumbMouse.containsMouse ? Theme.panelText : Theme.panelMuted

                            Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                            MouseArea {
                                id: crumbMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.go(root.hub, "")
                            }
                        }

                        LucideIcon {
                            visible: root.showBreadcrumbParent
                            Layout.alignment: Qt.AlignVCenter
                            name: "chevron-right"
                            size: 16
                            color: Theme.panelDim
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.searching
                                ? Tr.t("Search results")
                                : (root.isSectionView
                                    ? (root.activeNav.directSection !== "" ? root.activeNav.label : root.current.label)
                                    : root.activeNav.label)
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: 22
                            font.weight: Font.DemiBold
                            color: Theme.panelText
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: root.searching
                            ? Tr.t("Showing results for \"%1\"").arg(root.filter.trim())
                            : (root.isSectionView ? (root.current.blurb ?? "") : (root.activeNav.subtitle ?? ""))
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.panelMuted
                    }
                }

                IconButton {
                    lucideIcon: "help-circle"
                    iconSize: 17
                    onClicked: Qt.openUrlExternally(root.guide)
                }

                IconButton {
                    lucideIcon: "x"
                    iconSize: 17
                    onClicked: root.closed()
                }
            }

            // Pivot TabStrip on drilled-down sections with tabs
            TabStrip {
                visible: root.isSectionView && root.current.tabs.length > 0
                tabs: root.isSectionView ? root.current.tabs : []
                current: root.tab
                onPicked: id => root.show(id)
            }

            // Scrollable Page Body
            Flickable {
                id: page

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: body.implicitHeight + 28
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: body

                    width: Math.min(980, Math.max(0, page.width - 12))
                    x: (page.width - width) / 2
                    spacing: 20

                    // ── 1. GLOBAL SEARCH RESULTS VIEW ───────────────────────

                    ColumnLayout {
                        visible: root.searching
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: root.searching ? root.searchResults : []

                            SettingsActionCard {
                                required property var modelData
                                icon: modelData.icon
                                title: root.highlight(modelData.title)
                                richTitle: true
                                subtitle: modelData.subtitle
                                breadcrumb: modelData.breadcrumb
                                badge: modelData.badge ?? ""
                                inlineControl: modelData.controlKey ? root.inlineControlFor(modelData.controlKey) : null
                                onTriggered: root.triggerCard(modelData)
                            }
                        }

                        Rectangle {
                            visible: root.searching && root.searchResults.length === 0
                            Layout.fillWidth: true
                            implicitHeight: 112
                            radius: 8
                            color: Theme.cardBg
                            border.color: Theme.cardBorder
                            border.width: 1

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 6

                                LucideIcon {
                                    Layout.alignment: Qt.AlignHCenter
                                    name: "search"
                                    size: 22
                                    color: Theme.panelDim
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: Tr.t("No matching settings")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    color: Theme.panelText
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: Tr.t("Try another keyword or browse categories on the left.")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    color: Theme.panelMuted
                                }
                            }
                        }
                    }

                    // ── 2. WINDOWS 11 HOME DASHBOARD ────────────────────────

                    ColumnLayout {
                        visible: root.isHomeView
                        Layout.fillWidth: true
                        spacing: 20

                        SettingsDeviceBanner {
                            hostName: root.hostName
                            hasUpdatesAttention: root.hasUpdatesAttention
                            showChips: true
                            onOpenMachine: root.go("system", "machine")
                            onOpenNetwork: root.panelRequested("network")
                            onOpenPersonalization: root.go("personalization", "")
                            onOpenUpdates: root.go("updates_hub", "")
                        }

                        // Recommended settings (2-column Fluent grid)
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            GroupHeading {
                                title: Tr.t("Recommended settings")
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: body.width >= 620 ? 2 : 1
                                columnSpacing: 8
                                rowSpacing: 6

                                Repeater {
                                    model: root.isHomeView ? root.recommendedCards : []

                                    SettingsActionCard {
                                        required property var modelData
                                        Layout.preferredWidth: 1
                                        compact: true
                                        icon: modelData.icon
                                        title: modelData.title
                                        subtitle: modelData.subtitle
                                        badge: modelData.badge ?? ""
                                        onTriggered: root.triggerCard(modelData)
                                    }
                                }
                            }
                        }

                        // Personalize your device (Windows 11 quick theme switcher card)
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: homePersCol.implicitHeight + 32
                            radius: 8
                            color: Theme.cardBg
                            border.color: Theme.cardBorder
                            border.width: 1

                            ColumnLayout {
                                id: homePersCol
                                anchors.fill: parent
                                anchors.margins: 16
                                spacing: 12

                                RowLayout {
                                    Layout.fillWidth: true

                                    Text {
                                        Layout.fillWidth: true
                                        text: Tr.t("Personalize your device")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                        color: Theme.panelText
                                    }

                                    Text {
                                        text: Tr.t("Browse all")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: browseAllMouse.containsMouse ? Theme.accentHover : Theme.panelAccent

                                        MouseArea {
                                            id: browseAllMouse
                                            anchors.fill: parent
                                            anchors.margins: -4
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.go("personalization", "")
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Repeater {
                                        model: root.isHomeView ? root.featuredPalettes : []

                                        SettingsThemeSwatch {
                                            required property string modelData
                                            paletteId: modelData
                                        }
                                    }
                                }
                            }
                        }

                        // Quick Controls (Windows 11 separate Fluent row cards)
                        SettingGroup {
                            title: Tr.t("Quick controls")

                            SettingRow {
                                icon: "zap"
                                label: Tr.t("Quiet night")
                                reading: Tr.t("Night light, Do Not Disturb and power saver in one click")
                                ToggleSwitch {
                                    checked: PowerSaverService.quietNightActive
                                    onToggled: () => PowerSaverService.toggleQuietNight()
                                }
                            }

                            SettingRow {
                                visible: PowerSaverService.canLowerRefresh
                                icon: "power"
                                label: Tr.t("60 Hz saver")
                                reading: Tr.t("Current display refresh rate: %1").arg(PowerSaverService.currentHzLabel)
                                ToggleSwitch {
                                    checked: SettingsService.battery60HzActive
                                    onToggled: () => PowerSaverService.toggle60Hz()
                                }
                            }

                            SettingRow {
                                icon: "shield"
                                label: Tr.t("Focus mode")
                                reading: Tr.t("Hide widgets and the dock. Silence non-critical notifications.")
                                ToggleSwitch {
                                    checked: SettingsService.focusMode
                                    onToggled: value => SettingsService.set("focusMode", value)
                                }
                            }

                            SettingRow {
                                icon: "appearance"
                                label: Tr.t("Settings palette")
                                SegmentedControl {
                                    options: [
                                        { id: "adaptive", label: Tr.t("Adaptive") },
                                        { id: "graphite", label: Tr.t("Graphite") },
                                        { id: "light", label: Tr.t("Light") },
                                        { id: "oled", label: "OLED" }
                                    ]
                                    current: SettingsService.panelFinish
                                    onSelected: id => SettingsService.set("panelFinish", id)
                                }
                            }

                            SettingRow {
                                icon: "sliders"
                                label: Tr.t("Interface density")
                                SegmentedControl {
                                    options: [
                                        { id: "compact", label: Tr.t("Compact") },
                                        { id: "default", label: Tr.t("Default") },
                                        { id: "comfortable", label: Tr.t("Comfortable") }
                                    ]
                                    current: SettingsService.density
                                    onSelected: id => SettingsService.set("density", id)
                                }
                            }
                        }
                    }

                    // ── 3. CATEGORY HUB VIEWS ───────────────────────────────

                    ColumnLayout {
                        visible: root.isHubView
                        Layout.fillWidth: true
                        spacing: 16

                        // Compact Device Banner on System Hub
                        SettingsDeviceBanner {
                            visible: root.isHubView && root.hub === "system_hub"
                            hostName: root.hostName
                            hasUpdatesAttention: root.hasUpdatesAttention
                            showChips: false
                            onOpenMachine: root.go("system", "machine")
                        }

                        // Windows 11 Personalization Live Theme Hero on Personalization Hub
                        Rectangle {
                            visible: root.isHubView && root.hub === "personalization"
                            Layout.fillWidth: true
                            implicitHeight: persHeroLayout.implicitHeight + 32
                            radius: 10
                            color: Theme.cardBg
                            border.color: Theme.cardBorder
                            border.width: 1

                            ColumnLayout {
                                id: persHeroLayout
                                anchors.fill: parent
                                anchors.margins: 16
                                spacing: 14

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 18

                                    ClippingRectangle {
                                        Layout.preferredWidth: 184
                                        Layout.preferredHeight: 112
                                        radius: 8
                                        color: Theme.bgDeep
                                        border.color: Theme.borderStrong
                                        border.width: 2
                                        contentUnderBorder: true

                                        Image {
                                            id: persWall
                                            anchors.fill: parent
                                            source: WallpaperService.currentWallpaper !== ""
                                                ? DesktopService.urlOf(WallpaperService.currentWallpaper) : ""
                                            visible: source !== "" && status === Image.Ready
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            cache: false
                                            sourceSize.width: 380
                                            sourceSize.height: 240
                                        }

                                        Rectangle {
                                            anchors.top: parent.top
                                            anchors.topMargin: 6
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 68
                                            height: 5
                                            radius: 3
                                            color: Qt.alpha(Theme.text, 0.80)
                                        }

                                        Rectangle {
                                            anchors.bottom: parent.bottom
                                            anchors.bottomMargin: 6
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 56
                                            height: 6
                                            radius: 3
                                            color: Qt.alpha(Theme.accent, 0.90)
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 10

                                        Text {
                                            text: Tr.t("Select a theme to apply")
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 14
                                            font.weight: Font.DemiBold
                                            color: Theme.panelText
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Repeater {
                                                model: (root.isHubView && root.hub === "personalization")
                                                    ? root.featuredPalettes : []

                                                SettingsThemeSwatch {
                                                    required property string modelData
                                                    paletteId: modelData
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Action cards list for the active Category Hub
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: root.isHubView ? root.hubCardsFor(root.hub) : []

                                SettingsActionCard {
                                    required property var modelData
                                    icon: modelData.icon
                                    title: modelData.title
                                    subtitle: modelData.subtitle
                                    badge: modelData.badge ?? ""
                                    onTriggered: root.triggerCard(modelData)
                                }
                            }
                        }
                    }

                    // ── 4. DRILLED-DOWN SECTION PAGE + RELATED SETTINGS ─────

                    Loader {
                        id: pageLoader

                        visible: root.isSectionView
                        active: root.isSectionView
                        Layout.fillWidth: true
                        sourceComponent: root.isSectionView ? root.current.page : null

                        onLoaded: {
                            if (pageLoader.item)
                                pageLoader.item.tab = Qt.binding(() => root.tab)
                        }
                        onSourceComponentChanged: {
                            if (root.isSectionView)
                                pageFade.restart()
                        }

                        NumberAnimation {
                            id: pageFade
                            target: pageLoader
                            property: "opacity"
                            from: 0
                            to: 1
                            duration: Theme.durationFast
                            easing.type: Theme.easing
                        }
                    }

                    // Windows 11 "Related settings" footer
                    ColumnLayout {
                        id: relatedBox
                        readonly property var links: root.isSectionView ? root.relatedLinksFor(root.section) : []
                        visible: root.isSectionView && relatedBox.links.length > 0
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        spacing: 6

                        GroupHeading {
                            title: Tr.t("Related settings")
                        }

                        Repeater {
                            model: relatedBox.links

                            SettingsActionCard {
                                required property var modelData
                                compact: true
                                icon: modelData.icon
                                title: modelData.title
                                subtitle: modelData.subtitle
                                badge: modelData.badge ?? ""
                                onTriggered: root.triggerCard(modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── COLLAPSED RAIL FLOATING TOOLTIP ─────────────────────────────────────
    Item {
        id: railTooltip
        visible: root.collapsed && root.hoveredRailItem !== null
        x: root.sidebarCollapsedWidth - 2
        y: root.hoveredRailY
        width: railTipText.implicitWidth + 28
        height: 32
        z: 50

        Rectangle {
            id: railTipBg
            anchors.fill: parent
            radius: 8
            color: Theme.popoverBg
            border.color: Theme.borderStrong
            border.width: 1
        }

        MultiEffect {
            source: railTipBg
            anchors.fill: railTipBg
            shadowEnabled: true
            shadowColor: Theme.popoverShadow
            shadowBlur: 0.6
            shadowVerticalOffset: 4
        }

        Text {
            id: railTipText
            anchors.centerIn: parent
            text: root.hoveredRailItem ? root.hoveredRailItem.label : ""
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
            color: Theme.panelText
        }
    }

    // ── SECTION PAGE COMPONENTS ─────────────────────────────────────────────

    Component { id: barPage;         BarSection {} }
    Component { id: islandPage;      IslandSection {} }
    Component { id: widgetsPage;     WidgetsSection { onArranging: root.closed() } }
    Component { id: modulesPage;     ModulesSection {} }
    Component { id: controlsPage;    ControlsSection {
        onArranging: {
            root.panelRequested("controls")
            root.closed()
        } } }
    Component { id: dockPage;        DockSection {} }
    Component { id: launcherPage;    LauncherSection {} }
    Component { id: appearancePage;  AppearanceSection { onPanelRequested: name => root.panelRequested(name) } }
    Component { id: windowsPage;     WindowsSection {} }
    Component { id: inputPage;       InputSection {} }
    Component { id: monitorsPage;    MonitorsSection {} }
    Component { id: scratchpadsPage; ScratchpadsSection {} }
    Component { id: keysPage;        KeysSection {} }
    Component { id: sessionPage;     SessionSection {} }
    Component { id: datetimePage;    DateTimeSection { onOpenInput: root.go("input", "keyboard") } }
    Component { id: systemPage;      SystemSection {} }
    Component { id: powerPage;       PowerSection {} }
    Component { id: qcFocus;         ToggleSwitch { checked: SettingsService.focusMode; onToggled: v => SettingsService.set("focusMode", v) } }
    Component { id: qcDnd;           ToggleSwitch { checked: NotificationService.doNotDisturb; onToggled: () => NotificationService.toggleDoNotDisturb() } }
    Component { id: qcNightLight;    ToggleSwitch { checked: SunsetService.on; enabled: SunsetService.available; onToggled: () => SunsetService.toggle() } }
    Component { id: qcQuietNight;    ToggleSwitch { checked: PowerSaverService.quietNightActive; onToggled: () => PowerSaverService.toggleQuietNight() } }
    Component { id: qcLowRam;        ToggleSwitch { checked: SettingsService.lowRamMode; onToggled: v => SettingsService.set("lowRamMode", v) } }
    Component { id: qcHz60;          ToggleSwitch { checked: SettingsService.battery60HzActive; onToggled: () => PowerSaverService.toggle60Hz() } }
    Component { id: qcAutoHz;        ToggleSwitch { checked: SettingsService.autoBatteryRefreshRate; onToggled: v => { SettingsService.set("autoBatteryRefreshRate", v); PowerSaverService.syncRefreshRate() } } }
    Component { id: qcGameMode;      ToggleSwitch { checked: SettingsService.gameMode; onToggled: v => SettingsService.set("gameMode", v) } }
    Component { id: qcGroupNotif;    ToggleSwitch { checked: SettingsService.groupNotifications; onToggled: v => SettingsService.set("groupNotifications", v) } }
    Component { id: qcDock;          ToggleSwitch { checked: SettingsService.dockEnabled; onToggled: v => SettingsService.set("dockEnabled", v) } }
    Component { id: qcDensity;       SegmentedControl { options: [{ id: "compact", label: Tr.t("Compact") }, { id: "default", label: Tr.t("Default") }, { id: "comfortable", label: Tr.t("Comfortable") }]; current: SettingsService.density; onSelected: id => SettingsService.set("density", id) } }
    Component { id: qcPalette;       SegmentedControl { options: [{ id: "adaptive", label: Tr.t("Adaptive") }, { id: "graphite", label: Tr.t("Graphite") }, { id: "light", label: Tr.t("Light") }, { id: "oled", label: "OLED" }]; current: SettingsService.panelFinish; onSelected: id => SettingsService.set("panelFinish", id) } }
    Component {
        id: aboutPage
        SettingsSection {
            property string tab: ""

            SettingGroup {
                joined: true

                Item {
                    Layout.fillWidth: true
                    implicitHeight: aboutHero.implicitHeight + 36

                    ColumnLayout {
                        id: aboutHero
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 12

                        RowLayout {
                            spacing: 14
                            Rectangle {
                                Layout.preferredWidth: 56
                                Layout.preferredHeight: 56
                                radius: 14
                                color: Theme.accent
                                Image {
                                    anchors.centerIn: parent
                                    width: 34
                                    height: 34
                                    source: Qt.resolvedUrl("../theme/cajlatland_logo.png")
                                    sourceClipRect: Qt.rect(240, 240, 560, 560)
                                    mipmap: true
                                }
                            }
                            ColumnLayout {
                                spacing: 2
                                Text {
                                    text: "cajlatland"
                                    font.family: Theme.fontSignature
                                    font.pixelSize: 30
                                    color: Theme.panelText
                                }
                                Text {
                                    text: Tr.t("A Hyprland shell, and the desk around it")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.panelMuted
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: Tr.t("cajlatland is an open-source Hyprland configuration for Arch Linux. It brings together several projects in one desktop with an application dock, a control centre and editable keyboard shortcuts.")
                            wrapMode: Text.WordWrap
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeRegular
                            color: Theme.panelText
                        }
                    }
                }
            }

            SettingGroup {
                title: Tr.t("Configuration author")

                SettingRow {
                    label: "cajlat1kk"
                    reading: "github.com/cajlat1kkk/cajlatland"

                    Flow {
                        spacing: 8

                        PillButton {
                            text: "GitHub · @cajlat1kkk"
                            active: true
                            horizontalPadding: 14
                            onClicked: Qt.openUrlExternally("https://github.com/cajlat1kkk")
                        }
                        PillButton {
                            text: "VK · ilyshalaev"
                            horizontalPadding: 14
                            onClicked: Qt.openUrlExternally("https://vk.ru/ilyshalaev")
                        }
                        PillButton {
                            text: "Telegram · @IlyShalaev"
                            horizontalPadding: 14
                            onClicked: Qt.openUrlExternally("https://t.me/IlyShalaev")
                        }
                    }
                }
            }
        }
    }
}
