import json
from pathlib import Path
import re
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
LANGS = ("en", "ru", "fr", "de", "es")
LOCALE_LANGS = ("ru", "fr", "de", "es")


def placeholders(text):
    return re.findall(r"%\d+|\{[a-zA-Z0-9_]+\}", text)


class I18nTests(unittest.TestCase):
    def test_quickshell_locales_complete_and_valid(self):
        locales_dir = ROOT / "home/.config/quickshell/theme/locales"
        tables = {}
        for lang in LOCALE_LANGS:
            path = locales_dir / f"{lang}.json"
            self.assertTrue(path.is_file(), f"Missing locale file: {path}")
            data = json.loads(path.read_text(encoding="utf-8"))
            self.assertIsInstance(data, dict)
            for key, value in data.items():
                self.assertIsInstance(value, str)
                self.assertTrue(value.strip(), f"Empty translation in {lang}.json for {key!r}")
                base_key = key.split("|", 1)[1] if "|" in key else key
                self.assertEqual(
                    placeholders(base_key),
                    placeholders(value),
                    f"Placeholder mismatch in {lang}.json for {key!r}",
                )
            initials = data.get("M T W T F S S", "").split()
            self.assertEqual(len(initials), 7, f"{lang}.json weekday initials must have 7 entries")
            tables[lang] = data

        # Every static Tr.t / Tr.tIn / Tr.count literal in QML must exist in all 4 locale JSONs.
        used_keys = set()
        for qml in sorted((ROOT / "home/.config/quickshell").rglob("*.qml")):
            if qml.name == "Tr.qml":
                continue
            text = qml.read_text(encoding="utf-8")
            for match in re.finditer(r'\bTr\.t\(\s*"((?:\\.|[^"\\])*)"', text):
                used_keys.add(json.loads(f'"{match.group(1)}"'))
            for match in re.finditer(
                r'\bTr\.tIn\(\s*"((?:\\.|[^"\\])*)"\s*,\s*"((?:\\.|[^"\\])*)"', text
            ):
                room = json.loads(f'"{match.group(1)}"')
                word = json.loads(f'"{match.group(2)}"')
                used_keys.add(f"{room}|{word}")
                used_keys.add(word)
            for match in re.finditer(
                r'\bTr\.count\([^,]+,\s*"((?:\\.|[^"\\])*)"\s*,\s*"((?:\\.|[^"\\])*)"', text
            ):
                used_keys.add(json.loads(f'"{match.group(1)}"'))
                used_keys.add(json.loads(f'"{match.group(2)}"'))

        self.assertGreater(len(used_keys), 1000)
        for lang, table in tables.items():
            missing = sorted(k for k in used_keys if k not in table)
            self.assertEqual(missing, [], f"Keys missing in {lang}.json: {missing[:10]}")

    def test_no_stray_cyrillic_in_qml_or_lua(self):
        for qml in sorted((ROOT / "home/.config/quickshell").rglob("*.qml")):
            if qml.name == "Tr.qml":
                continue
            for lineno, line in enumerate(qml.read_text(encoding="utf-8").splitlines(), 1):
                if qml.name == "SettingsPanel.qml" and "keywords:" in line:
                    continue
                self.assertIsNone(
                    re.search(r"[А-Яа-яЁё]", line),
                    f"Hardcoded Cyrillic in {qml.relative_to(ROOT)}:{lineno}: {line.strip()}",
                )

        for lua in sorted((ROOT / "home/.config/hypr").rglob("*.lua")):
            for lineno, line in enumerate(lua.read_text(encoding="utf-8").splitlines(), 1):
                if lua.name == "windowrules.lua" and ("title" in line):
                    continue
                self.assertIsNone(
                    re.search(r"[А-Яа-яЁё]", line),
                    f"Hardcoded Cyrillic in {lua.relative_to(ROOT)}:{lineno}: {line.strip()}",
                )

    def test_switcher_editor_and_excluded_have_all_five_languages(self):
        import importlib.util

        excluded_spec = importlib.util.spec_from_file_location(
            "switcher_excluded", ROOT / "home/.local/share/cajlatland-switcher/excluded.py"
        )
        excluded_mod = importlib.util.module_from_spec(excluded_spec)
        excluded_spec.loader.exec_module(excluded_mod)
        for lang in LANGS:
            labels = excluded_mod.default_labels(lang)
            self.assertTrue(labels["jetbrains-*"].strip())

        editor_src = (ROOT / "home/.local/share/cajlatland-switcher/editor.py").read_text(encoding="utf-8")
        ns = {}
        # Extract STRINGS and LANGUAGES safely via AST
        import ast
        tree = ast.parse(editor_src)
        for node in tree.body:
            if isinstance(node, ast.Assign):
                for target in node.targets:
                    if isinstance(target, ast.Name) and target.id in ("LANGUAGES", "STRINGS"):
                        ns[target.id] = ast.literal_eval(node.value)
        self.assertEqual([c for c, _, _ in ns["LANGUAGES"]], list(LANGS))
        en_keys = set(ns["STRINGS"]["en"].keys())
        for lang in LANGS:
            self.assertEqual(set(ns["STRINGS"][lang].keys()), en_keys, f"Switcher STRINGS mismatch for {lang}")
            for k, v in ns["STRINGS"][lang].items():
                self.assertTrue(v.strip(), f"Empty Switcher string {lang}.{k}")
                self.assertEqual(placeholders(ns["STRINGS"]["en"][k]), placeholders(v))

    def test_scripts_and_extensions_have_all_five_languages(self):
        import ast

        targets = [
            (ROOT / "home/.local/share/nautilus-python/extensions/cajlatland_files.py", "STRINGS"),
            (ROOT / "home/.local/share/nautilus-python/extensions/cajlatland-archive", "MESSAGES"),
            (ROOT / "home/.config/quickshell/scripts/import_wallpaper.py", "MESSAGES"),
            (ROOT / "home/.config/quickshell/scripts/locale_time.py", "ERRORS"),
        ]
        for path, var_name in targets:
            tree = ast.parse(path.read_text(encoding="utf-8"))
            table = None
            for node in tree.body:
                if isinstance(node, ast.Assign) and any(
                    isinstance(t, ast.Name) and t.id == var_name for t in node.targets
                ):
                    table = ast.literal_eval(node.value)
                    break
            self.assertIsNotNone(table, f"{var_name} missing in {path}")
            en_keys = set(table["en"].keys())
            for lang in LANGS:
                self.assertIn(lang, table, f"{lang} missing in {path}")
                self.assertEqual(set(table[lang].keys()), en_keys)
                for k, v in table[lang].items():
                    self.assertTrue(v.strip())
                    self.assertEqual(placeholders(table["en"][k]), placeholders(v))

    def test_desktop_polkit_and_sddm_translations(self):
        for desktop in (
            ROOT / "home/.local/share/applications/cajlatland-settings.desktop",
            ROOT / "home/.local/share/applications/cajlatland-switcher.desktop",
        ):
            content = desktop.read_text(encoding="utf-8")
            for lang in LOCALE_LANGS:
                self.assertIn(f"Name[{lang}]=", content)
                self.assertIn(f"Comment[{lang}]=", content)
                self.assertIn(f"Keywords[{lang}]=", content)

        for policy in (ROOT / "system/usr/share/polkit-1/actions").glob("*.policy"):
            tree = ET.parse(policy)
            for action in tree.findall("action"):
                descs = {el.attrib.get("{http://www.w3.org/XML/1998/namespace}lang", "en"): el.text
                         for el in action.findall("description")}
                msgs = {el.attrib.get("{http://www.w3.org/XML/1998/namespace}lang", "en"): el.text
                        for el in action.findall("message")}
                for lang in LANGS:
                    self.assertTrue(descs.get(lang), f"Missing {lang} description in {policy.name}")
                    self.assertTrue(msgs.get(lang), f"Missing {lang} message in {policy.name}")

        trans_dir = ROOT / "system/usr/share/sddm/themes/cajlatland/translations"
        for lang in LOCALE_LANGS:
            self.assertTrue((trans_dir / f"{lang}.ts").is_file())
            qm = trans_dir / f"{lang}.qm"
            self.assertTrue(qm.is_file() and qm.stat().st_size > 0)


if __name__ == "__main__":
    unittest.main()
