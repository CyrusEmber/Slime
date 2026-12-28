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

    def test_key_hint_must_keep_the_same_action_in_both_languages(self):
        key = "Press {key.cargo_collect} to pick up"
        for value in ("按 E 拾取", "按 {key.cargo_release} 拾取"):
            tables = {"en": {key: key}, "zh_CN": {key: value}}
            self.assertTrue(any("placeholder mismatch" in issue for issue in lint.check(tables, [])))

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

    def test_display_branches_ignore_conditions_ids_and_comments(self):
        source = '''button.tooltip_text = "" if forms.has("water") else "Unlock"
label.text = file.get_name() if file else "Generated" # tr("Ignored")
_button(row, "Save" if can_save("draft", id) else ("Retry" if failed else "Cancel"), callback)
tr("Saved" if exists else "Empty")
var sample = 'label.text = "Ignored"'
if state == "internal": pass
'''
        self.assertEqual(list(lint.script_keys(source)), [
            (1, "Unlock"), (2, "Generated"), (3, "Save"), (3, "Retry"), (3, "Cancel"),
            (4, "Saved"), (4, "Empty")])

    def test_binding_translates_only_string_names(self):
        source = '''LocalizedText.bind_text(find_label("id", 1),
    "%s %s %s %s", [
        &"Kilns", "filename", StringName("Build"),
        &"Full" if bag.has(&"stone") else &"Empty",
    ])
LocalizedText.bind_text(label, template, [&"Title", data.get(&"id")])
'''
        self.assertEqual(list(lint.script_keys(source)), [
            (2, "%s %s %s %s"), (3, "Kilns"), (3, "Build"), (4, "Full"), (4, "Empty"),
            (6, "Title")])

    def test_debug_labels_and_option_text(self):
        source = '''_text(20, 104, "Grounded" if grounded else "Floating", color)
_row(66, "Slope", "%.2f kg" % mass)
options.set_item_text(index, "Saved")
'''
        self.assertEqual(list(lint.script_keys(source, "slime_force_debug.gd")), [
            (1, "Grounded"), (1, "Floating"), (2, "Slope"), (3, "Saved")])

    def test_translation_preserves_line_breaks_and_escaped_percent(self):
        key = "Load %d%%\nReady"
        for value in ("加载 %d%% 就绪", "加载 %d%%%\n就绪", "加载\n%d%% 就绪"):
            with self.subTest(value=value):
                tables = {"en": {key: key}, "zh_CN": {key: value}}
                self.assertTrue(list(lint.check(tables, [])))

    def test_prose_can_reflow_but_joined_fragments_keep_newlines(self):
        key = "Lower mass.\nMove faster."
        tables = {"en": {key: key}, "zh_CN": {key: "质量越小，移动越快。"}}
        self.assertEqual(list(lint.check(tables, [])), [])
        tables["en"]["\nEmpty"] = "\nEmpty"
        tables["zh_CN"]["\nEmpty"] = "空"
        self.assertIn("line break mismatch", next(lint.check(tables, [])))

    def test_parameter_tables_only_expose_captions_and_help(self):
        source = '''const BODY_PARAMETERS := {"mass": ["Mass", 1, 2, 1, 1, "Total mass"]}
const JUMP_PARAMETERS := {"time": ["Time", 1, 2, 1, "s", "Charge time"]}
'''
        self.assertEqual(list(lint.script_keys(source, "slime_physics_menu.gd")), [
            (1, "Mass"), (1, "Total mass"), (2, "Time"), (2, "Charge time")])

    def test_hints_and_returns_are_scoped_to_their_source(self):
        source = '''func change_at_station() -> String:
    return "Carry food" if items.has("berry") else "Wait"
func form_id() -> String:
    return "internal"
func form_quote() -> Dictionary:
    var reason := "Needs gel"
    return {"reason": reason, "id": "stone"}
'''
        self.assertEqual(list(lint.script_keys(source, "player.gd")),
                         [(2, "Carry food"), (2, "Wait"), (6, "Needs gel")])
        self.assertEqual(list(lint.script_keys(source, "other.gd")), [])
        prompt = 'var prompt := ""\nprompt = "Found" if id == "pod" else "Search"'
        self.assertEqual(list(lint.script_keys(prompt, "resonance.gd")), [(2, "Found"), (2, "Search")])

    def test_navigation_keys_and_journal_buttons(self):
        source = '''const VIEWS := {
    "District": {"View": [Vector3(0, 1, 2), Vector3.ZERO]},
}
'''
        self.assertEqual(list(lint.script_keys(source, "kingdom_tour.gd")), [(2, "District"), (2, "View")])
        source = '''const STAGES := ["Stage"]
const GOALS := ["Task"]
func _button(title: String, action: Callable) -> void:
    pass
_button("Continue", _resume)
'''
        self.assertCountEqual(list(lint.script_keys(source, "survival_journal.gd")),
                              [(1, "Stage"), (2, "Task"), (5, "Continue")])

    def test_option_lists_and_prefixes(self):
        source = '''for label in ["Off", "2×"]:
    options.add_item("MSAA  " + label)
for label in ["Low", "High"]:
    options.add_item("Quality  " + label)
mode.add_item({0: "Circle", 3: "Rectangle"}[id], id)
_area_slider(["Center X", "Center Z"][axis], value)
'''
        self.assertCountEqual([key for _, key in lint.script_keys(source)],
                              ["MSAA  Off", "Quality  Low", "Quality  High", "Circle",
                               "Rectangle", "Center X", "Center Z"])

    def test_start_menu_titles_and_bound_slot_summaries(self):
        source = '''func _slider(title: String, value: int, low: int) -> void:
    pass
_title("Settings")
_slider("Volume", value, 0)
var state := &"Unreadable" if slot.exists() else &"Empty"
var summary := &"Slot %d"
'''
        self.assertEqual(list(lint.script_keys(source, "start_menu.gd")), [
            (3, "Settings"), (4, "Volume"), (5, "Unreadable"), (5, "Empty"), (6, "Slot %d")])

    def test_joined_controls_include_both_cargo_states(self):
        source = '''const VIEWS := ["Follow"]
var controls := ["Move", "Jump"]
# controls.append("Obsolete")
if cargo:
    controls.append("Carry")
_controls = _label("\\n".join(controls), 14, color)
_controls.text = "\\n".join(["Dive", "Float"])
'''
        self.assertCountEqual([key for _, key in lint.script_keys(source, "island_playground.gd")],
                              ["Follow", "Move\nJump", "Move\nJump\nCarry", "Dive\nFloat"])

    def test_generated_labels_follow_source_data(self):
        render = {"conditions": {"clear": {}}, "weather_routes": {"cold_clear": {}}}
        self.assertCountEqual(lint.weather_keys(render), ["Clear", "Cold Clear"])
        self.assertEqual(list(lint.script_keys('preset = "custom"', "weather_state.gd")), [(1, "Custom")])
        dish = 'var dish := sites.nearest(["bowl", "nutrient_pool"], center, radius)'
        self.assertCountEqual([key for _, key in lint.script_keys(dish, "homestead.gd")],
                              ["Bowl", "Nutrient Pool"])
        labels = {"a": "Apple", "b": "Blueberry"}
        harvest = {"primary_item_id": "b", "outputs": {"a": 2, "b": 1}}
        self.assertCountEqual(lint.harvest_keys(harvest, labels),
                              ["Blueberry + Apple", "Apple + Blueberry"])

    def test_missing_in_both_catalogs_cannot_hide_indirect_messages(self):
        references = list(lint.sources(lint.ROOT))
        tables = {locale: lint.parse_po((lint.ROOT / "localization" / f"{locale}.po").read_text(
            encoding="utf-8-sig"), locale) for locale in lint.LOCALES}
        keys = ["Too close to you", "王宫", "Cold Clear", "Storage Sac", "Soak", "Wood",
                "Home", "Lake", "Elastic", "TREASURE", "Mist", "Blizzard", "Storm",
                "Armored Stone", "Solid Rock", "Form station", "Unreadable save",
                "Shadows  High", "Mushroom + Mycelium", "循环", "Through the gap to clay  /  {key.cargo_collect} Collect"]
        for key in keys:
            for table in tables.values():
                table.pop(key)
        errors = list(lint.check(tables, references))
        for key in keys:
            with self.subTest(key=key):
                self.assertTrue(any(f"missing UI message {key!r}" in error for error in errors))

    def test_internal_names_do_not_keep_obsolete_translations_alive(self):
        source = '''selector.name = "Spectra"
var kiln := get_node("Kiln")
var start := score.sections["展开"]
@export_group("地面移动")
label.text = "Visible"
'''
        self.assertEqual(list(lint.script_keys(source)), [(5, "Visible")])

    def test_default_check_reports_unreferenced_keys_without_deleting_or_failing(self):
        keys = [f"Retired {i}" for i in range(6)]
        tables = [dict.fromkeys(keys, "旧文案"), {k: k for k in keys}]
        with patch.object(lint, "parse_po", side_effect=tables), \
                patch.object(lint, "sources", return_value=[]), \
                contextlib.redirect_stdout(io.StringIO()) as stdout:
            self.assertEqual(lint.main(), 0)
        self.assertIn("No static reference: 'Retired 0'", stdout.getvalue())
        self.assertNotIn("Retired 5", stdout.getvalue())
        self.assertIn("--unreferenced", stdout.getvalue())

    def test_unreferenced_report_separates_unseen_keys_from_missing_translations(self):
        tables = [{"Seen": "已见", "Dynamic": "动态"}, {"Seen": "Seen", "Dynamic": "Dynamic"}]
        with patch.object(lint, "parse_po", side_effect=tables), \
                patch.object(lint, "sources", return_value=[("panel.gd:1", "Seen")]), \
                contextlib.redirect_stdout(io.StringIO()) as stdout:
            self.assertEqual(lint.main(["--unreferenced"]), 0)
        self.assertIn("No static reference: 'Dynamic'", stdout.getvalue())
        self.assertNotIn("No static reference: 'Seen'", stdout.getvalue())

    def test_project_requires_english_fallback_and_both_catalogs_in_correct_section(self):
        paths = 'locale/translations=PackedStringArray("res://localization/en.po", "res://localization/zh_CN.po")'
        settings = '[internationalization]\nlocale/fallback="en"\n' + paths
        self.assertEqual(list(lint.check_settings(settings)), [])
        self.assertEqual(list(lint.check_settings('[internationalization]\n' + paths)), [])
        for broken in (settings.replace('"en"', '"zh_CN"'), settings.replace("en.po", "other.po"),
                       settings.replace('"en"', '""'), settings.replace('"en"', '"en"\nlocale/fallback="fr"'),
                       settings.replace("[internationalization]", "[other]")):
            with self.subTest(broken=broken):
                self.assertTrue(list(lint.check_settings(broken)))

    def test_new_missing_literal_fails_command(self):
        with patch.object(lint, "sources", return_value=[("new.gd:42", "UNTRANSLATED_TEST_MESSAGE")]):
            with contextlib.redirect_stdout(io.StringIO()) as stdout:
                self.assertEqual(lint.main(), 1)
            self.assertIn("new.gd:42", stdout.getvalue())
