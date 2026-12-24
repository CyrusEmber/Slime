import contextlib
import io
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import check_localization as lint


HEADER = 'msgid ""\nmsgstr ""\n"Language: en\\n"\n\n'


class LocalizationTests(unittest.TestCase):
    def test_continuations_and_spacing(self):
        po = HEADER + 'msgid " Camp"\n"fire\\n"\nmsgstr " Campfire\\n"\n'
        self.assertEqual(lint.parse_po(po, "en"), {" Campfire\n": " Campfire\n"})

    def test_catalog_errors(self):
        entry = 'msgid "Build"\nmsgstr "Build"\n'
        for body in (entry + entry, '#, fuzzy\n' + entry, 'msgid "Build"\n',
                     'msgid "Build"\nmsgstr "  "\n', 'msgid "Build"\nmsgstr ""\n'):
            with self.subTest(body=body), self.assertRaises(ValueError):
                lint.parse_po(HEADER + body, "en")
        with self.assertRaises(ValueError):
            lint.parse_po(HEADER + entry, "zh_CN")

    def test_detect_missing_in_one_or_both_languages(self):
        tables = {"en": {"Build": "Build"}, "zh_CN": {}}
        errors = list(lint.check(tables, [("panel.gd:5", "Next")]))
        self.assertEqual(len(errors), 2)
        self.assertIn("panel.gd:5", errors[0])
        self.assertIn("zh_CN.po", errors[1])

    def test_invalid_format_and_untranslated_source(self):
        key = "Item %s %02d%%"
        for value in ("物品 %s", "物品 %02d %s%%", "物品 %s %02d", key):
            with self.subTest(value=value):
                tables = {"en": {key: key}, "zh_CN": {key: value}}
                self.assertTrue(list(lint.check(tables, [])))

    def test_scan_controls_and_templates(self):
        source = '''# label.text = "Ignored"
label.text = "Build"
button.tooltip_text = "Inspect"
LocalizedText.bind_text(label, "%s %d", values)
tr("Home")
bag.add_item("stone", pos)
'''
        self.assertEqual(sorted(lint.script_keys(source)), [
            (2, "Build"), (3, "Inspect"), (4, "%s %d"), (5, "Home")])

    def test_new_missing_literal_fails_command(self):
        with patch.object(lint, "sources", return_value=[("new.gd:42", "UNTRANSLATED_TEST_MESSAGE")]):
            with contextlib.redirect_stdout(io.StringIO()) as stdout:
                self.assertEqual(lint.main(), 1)
            self.assertIn("new.gd:42", stdout.getvalue())
