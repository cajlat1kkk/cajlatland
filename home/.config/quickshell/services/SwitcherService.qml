pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import "../theme"

Singleton {
    id: root

    readonly property string bin: `${Quickshell.env("HOME")}/.local/bin/cajlatland-switcher`
    readonly property string engineBin: `${Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache"}/cajlatland-switcher/build/release/cajlatland-switcher`
    readonly property string shareDir: `${Quickshell.env("HOME")}/.local/share/cajlatland-switcher`
    readonly property string configDir: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/cajlatland-switcher`
    readonly property string stateDir: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/cajlatland-switcher`
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    property bool installed: false
    property bool running: false
    property bool paused: false
    property var excludedClasses: []

    // Preferences loaded from switcher.ini
    property var prefs: ({
        enabled: true, layout: true, typos: true,
        single: true, double: true, chord: true,
        ai: true, ai_learning: true,
        mixed_caps: true, spacing: true, grammar: true, commas: true,
        engine: "lm",
        primary: "us", secondary: "ru"
    })
    property var userDict: [] // [{ word, replacement }]
    property var aiStats: ({ updates: 0, accuracy: 100.0, active_weights: 0 })
    property int learnedExceptions: 0
    property int watchingExceptions: 0
    property string lastTestResult: ""
    property var lastInspect: null

    readonly property string focusedClass: HyprlandService.focusedWindow?.class ?? ""
    readonly property bool focusedExcluded: {
        const cls = root.focusedClass.toLowerCase()
        if (!cls)
            return false
        if (root.excludedClasses.some(item => item.toLowerCase() === cls))
            return true
        return root.excludedClasses.some(item => item.toLowerCase() === "jetbrains-*")
            && cls.startsWith("jetbrains-")
    }

    readonly property string pairLabel:
        `${String(root.prefs.primary ?? "us").toUpperCase()} / ${String(root.prefs.secondary ?? "ru").toUpperCase()}`

    readonly property string statusLabel: {
        if (!root.running)
            return Tr.t("Off")
        if (root.paused)
            return Tr.t("Paused")
        if (root.focusedExcluded)
            return Tr.t("Excluded")
        return Tr.t("Active")
    }

    readonly property Process statusProc: Process {
        command: ["sh", "-c",
            `test -x "${root.bin}" && echo installed=1 || echo installed=0; `
            + `systemctl --user is-active --quiet cajlatland-switcher.service && echo running=1 || echo running=0; `
            + `test -e "${root.runtimeDir}/cajlatland-switcher.paused" && echo paused=1 || echo paused=0`]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.installed = text.includes("installed=1")
                root.running = text.includes("running=1")
                root.paused = text.includes("paused=1")
            }
        }
    }

    readonly property Process stateProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (data.prefs)
                        root.prefs = data.prefs
                    if (Array.isArray(data.dict))
                        root.userDict = data.dict
                    if (data.aiStats)
                        root.aiStats = data.aiStats
                    if (typeof data.permanent === "number")
                        root.learnedExceptions = data.permanent
                    if (typeof data.pending === "number")
                        root.watchingExceptions = data.pending
                } catch (err) {
                }
            }
        }
    }

    readonly property Process testProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                root.lastTestResult = text.replace(/\n$/, "")
            }
        }
    }

    readonly property Process inspectProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.lastInspect = JSON.parse(text)
                } catch (err) {
                    root.lastInspect = null
                }
            }
        }
    }

    readonly property FileView excludedFile: FileView {
        path: `${root.configDir}/excluded-apps.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(text())
                const list = Array.isArray(parsed) ? parsed : (parsed.applications ?? [])
                root.excludedClasses = Array.isArray(list) ? list : []
            } catch (err) {
                root.excludedClasses = []
            }
        }
    }

    readonly property Process actionProc: Process {
        onExited: {
            root.refresh()
            root.loadState()
        }
    }

    function refresh(): void {
        if (!root.statusProc.running)
            root.statusProc.running = true
        root.excludedFile.reload()
    }

    function loadState(): void {
        const py = `
import configparser, json, pathlib, sqlite3, subprocess
cfg_dir = pathlib.Path(${JSON.stringify(root.configDir)})
state_db = pathlib.Path(${JSON.stringify(root.stateDir)}) / "exceptions.sqlite3"
engine = pathlib.Path(${JSON.stringify(root.engineBin)})
c = configparser.ConfigParser()
c.read(cfg_dir / "switcher.ini")
keys = ("enabled","layout","typos","single","double","chord","ai","ai_learning","mixed_caps","spacing","grammar","commas")
prefs = {k: c.getboolean("Switcher", k, fallback=True) for k in keys}
raw_eng = c.get("Switcher", "engine", fallback="lm").strip().lower()
prefs["engine"] = raw_eng if raw_eng in ("lite", "lm") else "lm"
prefs["primary"] = c.get("Switcher", "primary", fallback="us").strip().lower() or "us"
prefs["secondary"] = c.get("Switcher", "secondary", fallback="ru").strip().lower() or "ru"
entries = []
ud = cfg_dir / "user-dictionary.tsv"
if ud.is_file():
    for raw in ud.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"): continue
        if "\\t" in line:
            w, r = line.split("\\t", 1)
            entries.append({"word": w.strip().lower(), "replacement": r.strip()})
        else:
            entries.append({"word": line.lower(), "replacement": ""})
perm = pend = 0
if state_db.exists():
    try:
        with sqlite3.connect(state_db) as conn:
            t = {r[0] for r in conn.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            if "ignored" in t: perm = conn.execute("SELECT COUNT(*) FROM ignored").fetchone()[0]
            if "rejections" in t: pend = conn.execute("SELECT COUNT(*) FROM rejections WHERE count < 2").fetchone()[0]
    except Exception:
        pass
ai = {"updates": 0, "accuracy": 100.0, "active_weights": 0}
if engine.is_file():
    try:
        ai = json.loads(subprocess.check_output([str(engine), "ai-stats"], text=True, timeout=0.6))
    except Exception:
        pass
print(json.dumps({"prefs": prefs, "dict": sorted(entries, key=lambda e: e["word"]), "aiStats": ai, "permanent": perm, "pending": pend}))
`
        root.stateProc.running = false
        root.stateProc.command = ["python3", "-c", py]
        root.stateProc.running = true
    }

    function setPref(key: string, value: var): void {
        const next = Object.assign({}, root.prefs)
        next[key] = value
        root.prefs = next
        const valStr = typeof value === "boolean" ? (value ? "true" : "false") : String(value)
        const py = `
import configparser, pathlib, subprocess, tempfile, os
cfg_dir = pathlib.Path(${JSON.stringify(root.configDir)})
cfg_dir.mkdir(parents=True, exist_ok=True)
p = cfg_dir / "switcher.ini"
c = configparser.ConfigParser()
c.read(p)
s = c.setdefault("Switcher", {})
s[${JSON.stringify(key)}] = ${JSON.stringify(valStr)}
with tempfile.NamedTemporaryFile("w", dir=cfg_dir, delete=False, encoding="utf-8") as f:
    c.write(f, space_around_delimiters=False)
os.replace(f.name, p)
if ${JSON.stringify(key)} == "enabled":
    subprocess.run(["systemctl", "--user", "${value ? "restart" : "stop"}", "cajlatland-switcher.service"])
`
        root.actionProc.running = false
        root.actionProc.command = ["python3", "-c", py]
        root.actionProc.running = true
    }

    function toggleService(): void {
        root.setPref("enabled", !root.running)
    }

    function togglePause(): void {
        root.actionProc.running = false
        root.actionProc.command = ["sh", "-c",
            `pipe="${root.runtimeDir}/cajlatland-switcher.shift"; `
            + `test -p "$pipe" && printf 'p' > "$pipe"`]
        root.actionProc.running = true
    }

    function isProtectedClass(cls: string): bool {
        const key = String(cls ?? "").toLowerCase()
        const guarded = ["term", "kitty", "foot", "alacritty", "wezterm", "password", "keepass", "bitwarden", "pinentry"]
        return guarded.some(part => key.includes(part))
    }

    function isClassExcluded(cls: string): bool {
        const key = String(cls ?? "").toLowerCase()
        return root.excludedClasses.some(item => item.toLowerCase() === key)
    }

    function setClassExcluded(cls: string, exclude: bool): void {
        const key = String(cls ?? "").trim().toLowerCase()
        if (!key)
            return
        const py = `
import sys; sys.path.insert(0, ${JSON.stringify(root.shareDir)})
import excluded
items = [i for i in excluded.load() if i.casefold() != ${JSON.stringify(key)}]
if ${exclude ? "True" : "False"}:
    items.append(${JSON.stringify(key)})
excluded.store(items)
`
        root.actionProc.running = false
        root.actionProc.command = ["python3", "-c", py]
        root.actionProc.running = true
    }

    function toggleExcludeFocused(): void {
        const cls = root.focusedClass.trim()
        if (!cls)
            return
        root.setClassExcluded(cls, !root.focusedExcluded)
    }

    function saveDictEntry(word: string, replacement: string): void {
        const w = String(word ?? "").trim().toLowerCase()
        const r = String(replacement ?? "").trim()
        if (!w)
            return
        const py = `
import os, pathlib, tempfile
cfg_dir = pathlib.Path(${JSON.stringify(root.configDir)})
cfg_dir.mkdir(parents=True, exist_ok=True)
p = cfg_dir / "user-dictionary.tsv"
entries = {}
if p.is_file():
    for raw in p.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"): continue
        if "\\t" in line:
            k, v = line.split("\\t", 1)
            entries[k.strip().lower()] = v.strip()
        else:
            entries[line.lower()] = ""
entries[${JSON.stringify(w)}] = "" if ${JSON.stringify(r)}.lower() == ${JSON.stringify(w)} else ${JSON.stringify(r)}
lines = ["# Cajlatland Switcher user dictionary (word  OR  word<TAB>replacement)"]
for k in sorted(entries):
    v = entries[k]
    lines.append(f"{k}\\t{v}" if v else k)
with tempfile.NamedTemporaryFile("w", dir=cfg_dir, delete=False, encoding="utf-8") as f:
    f.write("\\n".join(lines) + "\\n")
os.chmod(f.name, 0o600)
os.replace(f.name, p)
`
        root.actionProc.running = false
        root.actionProc.command = ["python3", "-c", py]
        root.actionProc.running = true
    }

    function deleteDictEntry(word: string): void {
        const w = String(word ?? "").trim().toLowerCase()
        if (!w)
            return
        const py = `
import os, pathlib, tempfile
cfg_dir = pathlib.Path(${JSON.stringify(root.configDir)})
p = cfg_dir / "user-dictionary.tsv"
if not p.is_file(): raise SystemExit(0)
lines = ["# Cajlatland Switcher user dictionary (word  OR  word<TAB>replacement)"]
for raw in p.read_text(encoding="utf-8").splitlines():
    line = raw.strip()
    if not line or line.startswith("#"): continue
    k = line.split("\\t", 1)[0].strip().lower()
    if k != ${JSON.stringify(w)}: lines.append(line)
with tempfile.NamedTemporaryFile("w", dir=cfg_dir, delete=False, encoding="utf-8") as f:
    f.write("\\n".join(lines) + "\\n")
os.chmod(f.name, 0o600)
os.replace(f.name, p)
`
        root.actionProc.running = false
        root.actionProc.command = ["python3", "-c", py]
        root.actionProc.running = true
    }

    function resetLearning(): void {
        const py = `
import pathlib, sqlite3, subprocess
state_db = pathlib.Path(${JSON.stringify(root.stateDir)}) / "exceptions.sqlite3"
if state_db.exists():
    with sqlite3.connect(state_db) as conn:
        for t in ("ignored", "rejections"):
            try: conn.execute(f"DELETE FROM {t}")
            except Exception: pass
engine = pathlib.Path(${JSON.stringify(root.engineBin)})
if engine.is_file():
    subprocess.run([str(engine), "ai-reset"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
`
        root.actionProc.running = false
        root.actionProc.command = ["python3", "-c", py]
        root.actionProc.running = true
    }

    function testConvert(text: string): void {
        const p = root.prefs.primary ?? "us"
        const s = root.prefs.secondary ?? "ru"
        const eng = (root.prefs.engine === "lite") ? "lite" : "lm"
        const flags = ["--primary", p, "--secondary", s, "--engine", eng]
        if (eng === "lm" && root.prefs.commas !== false)
            flags.push("--commas")
        if (root.prefs.mixed_caps === false)
            flags.push("--no-mixed-caps")
        if (root.prefs.spacing === false)
            flags.push("--no-spacing")
        if (root.prefs.grammar === false)
            flags.push("--no-grammar")
        root.testProc.running = false
        root.testProc.command = ["sh", "-c",
            `bin="$1"; txt="$2"; shift 2; printf '%s' "$txt" | "$bin" correct "$@"`,
            "_", root.engineBin, text].concat(flags)
        root.testProc.running = true
    }

    function inspectWord(word: string): void {
        const w = String(word ?? "").trim()
        if (!w) {
            root.lastInspect = null
            return
        }
        root.inspectProc.running = false
        root.inspectProc.command = [root.engineBin, "ai-inspect", w]
        root.inspectProc.running = true
    }

    function openGui(): void {
        Quickshell.execDetached([root.bin, "gui"])
    }
}
