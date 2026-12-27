"""IBus adapter for plain editable fields. No key history or clipboard access."""
import configparser
import os
from pathlib import Path
import re
import signal
from manual import convert, previous_layout
import subprocess
import sys
import time

import gi
gi.require_version("IBus", "1.0")
from gi.repository import GLib, IBus

import excluded
from app_scope import query, set_group

NAME = "cajlatland-switcher"
BASE = Path(excluded.__file__).parent
ENGINE = Path(os.environ.get("XDG_CACHE_HOME", Path.home()/".cache"))/"cajlatland-switcher/build/release/cajlatland-switcher"
PRIVATE = int(IBus.InputHints.PRIVATE | IBus.InputHints.HIDDEN_TEXT | IBus.InputHints.NO_SPELLCHECK)
def uses_preedit(ident):
    low = ident.casefold()
    return low in {"code", "code-oss", "code-insiders", "vscodium", "codium"} or low.startswith((
        "yandex-browser",
        "ru.yandex.desktop.browser",
        "chromium",
        "google-chrome",
        "brave",
        "vivaldi",
        "opera",
        "electron",
    ))


SPACE_KEYS = {IBus.KEY_space}
PASS_BOUNDARY_KEYS = {IBus.KEY_Return, IBus.KEY_KP_Enter, IBus.KEY_Tab}
BOUNDARY_KEYS = SPACE_KEYS | PASS_BOUNDARY_KEYS
COMPOSE_PUNCT = set("[]{}'\"<>,.;:-!?`~")
FRAGMENT_PUNCT = set("/@_#=$\\")


def text_group(text):
    for ch in text:
        if ch.isalpha():
            return "us" if ch.isascii() else "ru"
    return None


class Switcher(IBus.Engine):
    __gtype_name__ = "CajlatlandSwitcherInputEngine"

    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.trusted_client = False
        self.word = ""
        self.browser = None
        self.token_fragment = False
        self.session_ignored = set()
        self.undo = None

    def do_focus_in_id(self, object_path, client):
        # GTK's IBus module only sends SetContentType for non-default purposes.
        # Restrict the default case to toolkits that implement that contract.
        self.trusted_client = client.split(":", 1)[0] in {"gtk3-im", "gtk4-im", "qt", "QIBusInputContext"}
        self.word = ""
        self.browser = None
        self.token_fragment = False
        self.undo = None
        if self.trusted_client:
            self.get_surrounding_text()

    def do_focus_out_id(self, object_path):
        self.trusted_client = False
        self.word = ""
        self.browser = None
        self.token_fragment = False
        self.undo = None

    def do_reset(self):
        self.word = ""
        self.token_fragment = False
        self.undo = None

    def preedit(self):
        self.update_preedit_text_with_mode(
            IBus.Text.new_from_string(self.word),
            len(self.word),
            bool(self.word),
            IBus.PreeditFocusMode.COMMIT,
        )

    def flush(self):
        word = self.word
        self.word = ""
        self.preedit()
        if word:
            self.commit_text(IBus.Text.new_from_string(word))

    def do_set_content_type(self, purpose, hints):
        if purpose not in (IBus.InputPurpose.FREE_FORM, IBus.InputPurpose.ALPHA) or hints & PRIVATE:
            self.undo = None
            if self.word:
                self.word = ""
                self.preedit()
        elif self.trusted_client:
            self.get_surrounding_text()

    def record_rejection(self, orig):
        if not orig:
            return
        self.session_ignored.add(orig.casefold())
        tail = orig.split()[-1] if orig.split() else ""
        if tail and tail != orig:
            self.session_ignored.add(tail.casefold())
        try:
            subprocess.run([sys.executable, BASE / "learning.py", "reject"], input=orig, text=True, capture_output=True, timeout=.4)
            if tail and tail != orig:
                subprocess.run([sys.executable, BASE / "learning.py", "reject"], input=tail, text=True, capture_output=True, timeout=.4)
        except (OSError, subprocess.SubprocessError):
            pass

    def perform_undo(self, restore_delim):
        info = self.undo
        if not info:
            return False
        try:
            window = query("activewindow")
            if window.get("address") != info["addr"]:
                self.undo = None
                return False
        except (OSError, ValueError, subprocess.SubprocessError):
            self.undo = None
            return False
        has_delim = not info["delim_erased"] and info["delim"] == " "
        expected = info["repl"] + (" " if has_delim else "")
        replacement = info["orig"] + (" " if (restore_delim and has_delim) else "")
        context, cursor, anchor = self.get_surrounding_text()
        if not context or cursor != anchor:
            return False
        text = context.get_text()[:cursor]
        if not text.endswith(expected):
            return False
        self.delete_surrounding_text(-len(expected), len(expected))
        self.commit_text(IBus.Text.new_from_string(replacement))
        if info["orig_group"]:
            try:
                set_group(query("devices")["keyboards"], info["orig_group"])
            except (OSError, ValueError, subprocess.SubprocessError):
                pass
        self.record_rejection(info["orig"])
        self.undo = None
        return True

    def do_process_key_event(self, key, code, modifiers):
        purpose, hints = self.get_content_type()
        if not self.trusted_client or modifiers & IBus.ModifierType.RELEASE_MASK:
            return False
        if purpose not in (IBus.InputPurpose.FREE_FORM, IBus.InputPurpose.ALPHA) or hints & PRIVATE:
            self.word = ""
            self.undo = None
            return False
        if key in (IBus.KEY_Shift_L, IBus.KEY_Shift_R):
            return False
        shortcut = modifiers & (IBus.ModifierType.CONTROL_MASK | IBus.ModifierType.MOD1_MASK | IBus.ModifierType.SUPER_MASK)
        if self.browser is None:
            try:
                window = query("activewindow")
                ident = window.get("class", "")
                if not ident or excluded.blocked(window) or excluded.protected(ident):
                    return False
                self.browser = uses_preedit(ident)
            except (OSError, ValueError, subprocess.SubprocessError):
                return False
        if shortcut:
            self.undo = None
            if self.word:
                self.flush()
            self.token_fragment = False
            return False
        now = time.monotonic()
        if key == IBus.KEY_Escape:
            if not self.word and self.undo and now - self.undo["when"] <= 5.0 and self.perform_undo(True):
                return True
            self.undo = None
            if self.word:
                self.flush()
            self.token_fragment = False
            return False
        if key == IBus.KEY_BackSpace:
            if self.browser and self.word:
                self.undo = None
                self.word = self.word[:-1]
                self.preedit()
                return True
            if not self.word and self.undo and now - self.undo["when"] <= 3.5:
                if not self.undo["delim_erased"] and self.undo["delim"] == " ":
                    self.undo["delim_erased"] = True
                    return False
                if self.perform_undo(False):
                    return True
            self.undo = None
            return False
        self.undo = None
        char = IBus.keyval_to_unicode(key)
        is_boundary = key in BOUNDARY_KEYS
        if self.browser and not self.token_fragment and not is_boundary and char and (char.isalpha() or char in COMPOSE_PUNCT):
            if len(self.word) >= 192:
                self.flush()
                self.token_fragment = True
                return False
            if not self.word:
                try:
                    current = query("activewindow")
                    if excluded.blocked(current) or not uses_preedit(current.get("class", "")):
                        return False
                except (OSError, ValueError, subprocess.SubprocessError):
                    return False
            self.word += char
            self.preedit()
            return True
        if not is_boundary or self.token_fragment:
            if self.word:
                self.flush()
            if is_boundary:
                self.token_fragment = False
            elif char and not char.isspace() and (char.isdigit() or char in FRAGMENT_PUNCT):
                self.token_fragment = True
            elif not char or char.isspace():
                self.token_fragment = False
            return False
        if self.browser and not self.word:
            return False
        try:
            handled = self.correct_boundary(key)
        except (OSError, KeyError, ValueError, GLib.Error, subprocess.SubprocessError, configparser.Error):
            handled = False
        if not handled and self.word:
            self.flush()
        return handled

    def manual_switch(self):
        purpose, hints = self.get_content_type()
        if not self.trusted_client or purpose not in (IBus.InputPurpose.FREE_FORM, IBus.InputPurpose.ALPHA) or hints & PRIVATE:
            return
        cfg = configparser.ConfigParser()
        cfg.read(excluded.location().with_name("switcher.ini"))
        if not all(cfg.getboolean("Switcher", key, fallback=True) for key in ("enabled", "double")):
            return
        window = query("activewindow")
        ident = window.get("class", "")
        if not ident or excluded.blocked(window) or excluded.protected(ident):
            return
        if not self.word and self.undo and time.monotonic() - self.undo["when"] <= 5.0 and self.perform_undo(True):
            return
        self.undo = None
        context, cursor, anchor = self.get_surrounding_text()
        selection = ""
        if context and cursor != anchor:
            start, end = sorted((cursor, anchor))
            selection = context.get_text()[start:end]
            if len(selection) > 2000:
                return
        if not selection and uses_preedit(ident):
            selection = subprocess.run(
                [sys.executable, BASE / "selected_text.py", str(window["pid"])],
                capture_output=True, text=True, timeout=.8,
            ).stdout
        source = None
        candidate = selection or self.word or (context.get_text()[:cursor] if context else "")
        if not any(ch.isalpha() for ch in candidate):
            source = previous_layout(query("devices")["keyboards"])
        if selection:
            if query("activewindow").get("address") != window.get("address"):
                return
            converted = convert(selection, source)
            if selection == converted:
                return
            self.word = ""
            self.commit_text(IBus.Text.new_from_string(converted))
        elif self.word:
            converted = convert(self.word, source)
            self.word = converted
            self.flush()
        else:
            context, cursor, anchor = self.get_surrounding_text()
            if not context:
                return
            text = context.get_text()
            start, end = sorted((cursor, anchor))
            if start == end:
                match = re.search(r"[^\s]+[ \t]*$", text[:cursor])
                if not match:
                    return
                start = match.start()
            original = text[start:end]
            if not original or len(original) > 2000:
                return
            converted = convert(original, source)
            if converted == original:
                return
            if cursor == anchor:
                self.delete_surrounding_text(start - cursor, end - start)
            self.commit_text(IBus.Text.new_from_string(converted))
        letter = next((ch for ch in converted if ch.isalpha()), None)
        if letter and query("activewindow").get("address") == window.get("address"):
            set_group(query("devices")["keyboards"], "us" if letter.isascii() else "ru")

    def correct_boundary(self, key):
        try:
            window = query("activewindow")
            ident = window.get("class", "")
            if not ident or excluded.blocked(window) or excluded.protected(ident):
                return False
            cfg = configparser.ConfigParser()
            cfg.read(excluded.location().with_name("switcher.ini"))
            if not cfg.getboolean("Switcher", "enabled", fallback=False):
                return False
            layout = cfg.getboolean("Switcher", "layout", fallback=True) and not (
                Path(os.environ["XDG_RUNTIME_DIR"]) / "cajlatland-switcher.paused"
            ).exists()
            typos = cfg.getboolean("Switcher", "typos", fallback=True)
            if not (layout or typos):
                return False
            context, cursor, anchor = self.get_surrounding_text()
            if not self.word and (cursor != anchor or not context):
                return False
            prefix = self.word or context.get_text()[max(0, cursor - 220):cursor]
            line = prefix.rsplit("\n", 1)[-1].rsplit("\r", 1)[-1]
            match = re.search(r"(?:^|\s)([^\s]{1,64})$", line)
            if not match:
                return False
            word = match[1]
            if word.casefold() in self.session_ignored:
                return False
            flags = [] if layout and typos else ["--no-layout" if typos else "--no-typos"]
            out = subprocess.run([ENGINE, "correct", *flags], input=word, text=True, capture_output=True, check=True, timeout=.3).stdout
            if not out or out == word:
                return False
            if subprocess.run(
                [sys.executable, BASE / "learning.py", "check"],
                input=word,
                text=True,
                capture_output=True,
                timeout=.4,
            ).stdout != "ok":
                return False
            if query("activewindow").get("address") != window.get("address"):
                return False
            is_space = key in SPACE_KEYS
            if self.word:
                self.word = ""
                self.preedit()
            else:
                self.delete_surrounding_text(-len(word), len(word))
            self.commit_text(IBus.Text.new_from_string(out + (" " if is_space else "")))
            target_group = text_group(out)
            source_group = text_group(word)
            if not source_group and target_group:
                source_group = "us" if target_group == "ru" else "ru"
            switched = bool(layout and target_group and target_group != source_group)
            if switched:
                try:
                    set_group(query("devices")["keyboards"], target_group)
                except (OSError, ValueError, subprocess.SubprocessError):
                    pass  # The text transaction has already committed.
            self.undo = {
                "orig": word,
                "repl": out,
                "orig_group": source_group if switched else "",
                "delim": " " if is_space else "",
                "when": time.monotonic(),
                "addr": window.get("address", ""),
                "delim_erased": False,
            }
            return is_space
        except (OSError, KeyError, ValueError, GLib.Error, subprocess.SubprocessError, configparser.Error):
            return False


def main():
    IBus.init()
    if subprocess.run(["ibus","list-engine"],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode:
        subprocess.run(["ibus-daemon","--daemonize","--panel=disable","--emoji-extension=disable","--config=disable"],check=True,timeout=6)
        for _ in range(20):
            if not subprocess.run(["ibus","list-engine"],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode:
                break
            time.sleep(.1)
    bus=IBus.Bus()
    if not bus.is_connected():
        return 1
    registry=IBus.Component.new("org.cajlatland.Switcher.Input","Cajlatland Switcher","0.1","MIT","cajlat1kk","","","")
    registry.add_engine(IBus.EngineDesc.new(NAME,"Cajlatland Switcher","Local layout correction","en","MIT","cajlat1kk","cajlatland-switcher","default"))
    factory=IBus.Factory.new(bus.get_connection())
    engines=[]
    serial=0
    def create_engine(factory,name):
        nonlocal serial
        if name!=NAME:
            return None
        serial+=1
        engine=Switcher(engine_name=NAME,object_path=f"/org/cajlatland/Input/{serial}",connection=bus.get_connection(),has_focus_id=True,active_surrounding_text=True)
        engines.append(engine)
        engine.connect("destroy",lambda obj:engines.remove(obj) if obj in engines else None)
        return engine
    factory.connect("create-engine",create_engine)
    prev=bus.get_global_engine()
    if not bus.register_component(registry):
        return 1
    if prev is None or prev.get_name().startswith("xkb:") or prev.get_name()==NAME:
        subprocess.Popen(["ibus","engine",NAME],stdout=subprocess.DEVNULL)
    loop=GLib.MainLoop()
    bus.connect("disconnected",lambda *_:loop.quit())
    def manual_request():
        for engine in reversed(engines):
            if engine.trusted_client:
                try:
                    engine.manual_switch()
                except (OSError,ValueError,KeyError,GLib.Error,subprocess.SubprocessError,configparser.Error):
                    pass
                break
        return GLib.SOURCE_CONTINUE
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT,signal.SIGUSR1,manual_request)
    loop.run()

if __name__=="__main__":
    sys.exit(main())
