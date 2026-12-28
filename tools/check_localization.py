"""Check the project's singular PO catalogs and literal UI messages without Godot."""
import argparse
import ast
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOCALES = ("zh_CN", "en")
FORMAT = re.compile(r"%%|%[-+0#]*\d*(?:\.\d+)?[sdioxXfegGc]|\{(?:key\.)?\w+\}|%")
CJK = re.compile(r"[\u3400-\u9fff]")
LITERAL = r"""(?:"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*')"""
# Zero-based positions of display arguments in the project's UI helpers.
DISPLAY_ARGS = {
    "tr": (0,), "_notify": (0,), "_message": (0,), "_refresh": (0,), "_sign": (0,),
    "_note": (0,), "_area_slider": (0,), "_color_control": (0,), "_label": (0, 1),
    "_control": (0, 1), "_text": (1,), "_foam_slider": (1, 4), "_button": (1,),
    "_water_page": (0,), "_load_plan.bind": (1,), "_title": (0,),
    "_slider": (2,), "_option": (2,), "bind_text": (1,), "add_item": (0,),
    "set_item_text": (1,), "set_item_tooltip": (1,),
}
DISPLAY = re.compile(
    rf"(?P<skip>{LITERAL}|#.*)"
    r"|\.(?P<property>text|tooltip_text|title|placeholder_text)\s*\+?=(?!=)"
    r"|\b(?P<call>" + "|".join(map(re.escape, DISPLAY_ARGS)) + r"|_row|_add_field)\s*\("
)
TOKEN = re.compile(rf'&?{LITERAL}|#.*|\\\n|\n|\w+|[^\s]')
FIELDS = re.compile(r'^\s*(label|description|category|display_name)\s*=\s*(' + LITERAL + ')', re.M)
PRESET = re.compile(r'"(?:text|tooltip_text)"\s*:\s*(' + LITERAL + ')')
NEUTRAL = {"中文 / EN   ", "Crest 5.10", "Pierson-Moskowitz", "SSIL", "+ SDFGI", "%.1f dB",
           "%.1f N", "3D  %d×%d  ·  %d%%", "Crest", "M", "S"}
UI_TABLES = {
    "world_guide.gd": ("GROUPS", "FILTERS"),
    "build_menu.gd": ("TITLES", "USES"),
    "build_sites.gd": ("NEST_HINT",),
    "crest_panel.gd": ("PAGES", "CHANNELS"),
    "island_playground.gd": ("VIEWS",),
    "kingdom_tour.gd": ("VIEWS",),
    "poi_regions.gd": ("MODES", "KINDS"),
    "poi_editor.gd": ("ANIMAL_NAMES",),
    "slime_physics_menu.gd": ("BODY_PARAMETERS", "JUMP_PARAMETERS"),
    "volume_motion_editor.gd": ("ROWS",),
    "weather_panel.gd": ("LABELS",),
    "waypost_mesh.gd": ("TITLES",),
    "slime_gm.gd": ("FORMS",),
    "sound_mix.gd": ("GROUPS",),
    "mixer_panel.gd": ("LABELS",),
    "survival_journal.gd": ("STAGES", "GOALS"),
}
# Only these results flow into text controls or tr(). Other strings in the
# same scripts can be save IDs, scene paths or gameplay conditions.
UI_RETURNS = {
    "build_sites.gd": ("price", "problem"),
    "colony.gd": ("_hint",),
    "kingdom.gd": ("abbey_hint",),
    "player.gd": ("change_at_station",),
}
UI_ASSIGNMENTS = {
    "audio_editor.gd": ("mode",),
    "body_processing.gd": ("message",),
    "build_menu.gd": ("reason",),
    "crest_panel.gd": ("caption",),
    "island_course.gd": ("task",),
    "ocean_regions.gd": ("destinations",),
    "phase_one.gd": ("movement",),
    "player.gd": ("reason",),
    "poi_editor.gd": ("title_seed", "lock_status"),
    "poi_regions.gd": ("result.blocked",),
    "resonance.gd": ("prompt",),
    "slime_gm.gd": ("state",),
    "start_menu.gd": ("state", "summary"),
    "valley_key.gd": ("text",),
    "valley_map.gd": ("names",),
    "valley_plan.gd": ("result.blocked",),
    "weather_state.gd": ("preset",),
    "weather_wind.gd": ("source",),
}


def parse_po(text, locale):
    """Read msgid/msgstr pairs including continued strings. Reject unsupported forms."""
    entries = {}
    fields = {}
    current = None
    for line, raw in enumerate(text.splitlines() + [""], 1):
        value = raw.strip()
        if value.startswith("#,") and "fuzzy" in value:
            raise ValueError(f"line {line}: fuzzy translation")
        if value.startswith("#"):
            continue
        if fields and (not value or value.startswith("msgid ")):
            if set(fields) != {"msgid", "msgstr"}:
                raise ValueError(f"line {line}: incomplete entry {fields!r}")
            key, translation = fields["msgid"], fields["msgstr"]
            if key in entries:
                raise ValueError(f"line {line}: duplicate {key!r}")
            if not translation.strip():
                raise ValueError(f"line {line}: empty translation for {key!r}")
            entries[key] = translation
            fields = {}
            current = None
        if not value:
            continue
        if not value.startswith('"'):
            current, _, value = value.partition(" ")
            if current not in ("msgid", "msgstr") or current in fields:
                raise ValueError(f"line {line}: unexpected {raw!r}")
            fields[current] = ""
        if current is None or not value.lstrip().startswith('"'):
            raise ValueError(f"line {line}: invalid string {raw!r}")
        fields[current] += ast.literal_eval(value)
    header = entries.pop("", "")
    if f"Language: {locale}" not in header.splitlines():
        raise ValueError(f"missing Language: {locale} header")
    return entries


def arguments(source, start, *, assignment=False):
    """Yield top-level tokens of each argument, keeping nested calls opaque."""
    depth = 0
    tokens = []
    for token in TOKEN.finditer(source, start):
        value = token[0]
        if value.startswith("#") or value == "\\\n":
            continue
        if value == "\n" and not (assignment and depth == 0):
            continue
        if depth == 0:
            if value in ",)]};\n":
                yield tokens
                if value != "," or assignment:
                    return
                tokens = []
                continue
            tokens.append(token)
        if value in "([{":
            depth += 1
        elif value in ")]}":
            depth -= 1
    if tokens:
        yield tokens


def literal_branches(source, tokens, *, names_only=False, table=False):
    """Read literal results of a conditional, excluding its tests and nested IDs."""
    for i, token in enumerate(tokens):
        if i and tokens[i - 1][0] != "else":
            continue
        value = token[0]
        if value == "(":
            nested = next(arguments(source, token.end()), [])
            yield from literal_branches(source, nested, names_only=names_only)
        elif value in ("[", "{") and (table or (i + 1 < len(tokens) and tokens[i + 1][0] == "[")):
            for item in arguments(source, token.end()):
                if value == "{":
                    colon = next((n for n, t in enumerate(item) if t[0] == ":"), None)
                    if colon is None:
                        continue
                    item = item[colon + 1:]
                yield from literal_branches(source, item, names_only=names_only)
        elif names_only and value == "StringName" and i + 1 < len(tokens) and tokens[i + 1][0] == "(":
            nested = next(arguments(source, tokens[i + 1].end()), [])
            yield from literal_branches(source, nested)
        elif value.startswith(('&"', "&'")) or (not names_only and value[0] in "\"'"):
            yield source.count("\n", 0, token.start()) + 1, ast.literal_eval(value.removeprefix("&"))


def indirect_keys(source, filename):
    """Look only at registered assignments and the return expressions of UI helpers."""
    names = UI_ASSIGNMENTS.get(filename, ())
    functions = UI_RETURNS.get(filename, ())
    if not names and not functions:
        return
    patterns = [r"^(?:static )?func (?P<function>\w+)\("]
    if names:
        targets = "|".join(map(re.escape, names))
        patterns.append(rf"^[ \t]*(?:var )?(?:{targets})(?:: \w+)?\s*:?=(?!=)")
    if functions:
        patterns.append(r"^[ \t]+(?P<result>return)[ \t]+")
    current = None
    for match in re.finditer("|".join(patterns), source, re.M):
        if match["function"]:
            current = match["function"]
            continue
        if match.lastgroup == "result" and current not in functions:
            continue
        expression = next(arguments(source, match.end(), assignment=True), [])
        for line, key in literal_branches(source, expression, table=True):
            if key and re.search(r"[A-Za-z\u3400-\u9fff]", FORMAT.sub("", key)):
                yield line, display_name(key) if filename == "weather_state.gd" else key


def choice_keys(source, filename):
    # OptionButton entries built from a literal list and an optional prefix.
    choices = re.compile(
        r"^[ \t]*for (\w+) in (\[[^\]\n]*\]):\s*\n[ \t]*\w+\.add_item\("
        rf"(?:({LITERAL})\s*\+\s*)?\1\)", re.M)
    for match in choices.finditer(source):
        prefix = ast.literal_eval(match[3]) if match[3] else ""
        for label in re.findall(LITERAL, match[2]):
            value = ast.literal_eval(label)
            if re.search(r"[A-Za-z\u3400-\u9fff]", value):
                yield source.count("\n", 0, match.start()) + 1, prefix + value
    if filename == "crest_panel.gd":
        for match in re.finditer(r"^\s*for item in (\[\[.*?\]\]):", source, re.M | re.S):
            for title, _, _ in ast.literal_eval(match[1]):
                yield source.count("\n", 0, match.start(1)) + 1, title
    if filename == "homestead.gd":
        for match in re.finditer(r"^[ \t]*var dish := sites\.nearest\((\[[^\]]+\])", source, re.M):
            for kind in ast.literal_eval(match[1]):
                yield source.count("\n", 0, match.start()) + 1, display_name(kind)


def control_keys(source):
    """The playground joins entire help panels before assigning them to the label."""
    controls = re.search(r"^[ \t]*var controls := (\[.*?\])[ \t]*$", source, re.M | re.S)
    if controls and re.search(r'^[ \t]*_controls\s*=\s*_label\("\\n"\.join\(controls\)', source, re.M):
        base = "\n".join(ast.literal_eval(controls[1]))
        yield source.count("\n", 0, controls.start()) + 1, base
        for extra in re.finditer(rf"^[ \t]*controls\.append\(({LITERAL})\)", source, re.M):
            yield source.count("\n", 0, extra.start()) + 1, base + "\n" + ast.literal_eval(extra[1])
    for match in re.finditer(r'^[ \t]*_controls\.text\s*=\s*"\\n"\.join\((\[.*?\])\)', source, re.M | re.S):
        yield source.count("\n", 0, match.start()) + 1, "\n".join(ast.literal_eval(match[1]))


def script_keys(source, filename=""):
    positions = DISPLAY_ARGS.copy()
    if re.search(r"^func _button\(title:", source, re.M):
        positions["_button"] = (0,)
    elif re.search(r"^func _button\([^,]+,\s*(?:id|key):", source, re.M):
        positions["_button"] = (2,)
    if filename == "volume_motion_editor.gd":
        positions["_button"] = (2,)
    if filename == "slime_force_debug.gd":
        positions.update(_text=(2,), _row=(1,))
    if re.search(r"^func _slider\(title:", source, re.M):
        positions["_slider"] = (0,)
    if filename == "slime_physics_menu.gd":
        positions["_add_field"] = (2, 3)
    for match in DISPLAY.finditer(source):
        if match["skip"]:
            continue
        call = match["call"]
        if call == "add_item" and source.endswith(("bag.", "resources."), 0, match.start()):
            continue
        indexes = (0,) if match["property"] else positions.get(call, ())
        if not indexes:
            continue
        last = 2 if call == "bind_text" else max(indexes)
        args = arguments(source, match.end(), assignment=bool(match["property"]))
        for i, tokens in enumerate(args):
            if i in indexes:
                if call == "add_item" and any(t[0] == "+" for t in tokens):
                    break
                if call == "_add_field" and i == 2 and tokens and tokens[0][0] == "[":
                    tokens = next(arguments(source, tokens[0].end()), [])
                for line, key in literal_branches(source, tokens):
                    explicit = call in ("tr", "bind_text")
                    visible = re.search(r"[A-Za-z\u3400-\u9fff]", FORMAT.sub("", key))
                    if key and key not in NEUTRAL and (explicit or visible):
                        yield line, key
            if call == "bind_text" and i == 2 and tokens and tokens[0][0] == "[":
                for item in arguments(source, tokens[0].end()):
                    yield from literal_branches(source, item, names_only=True)
            if i == last:
                break
    yield from indirect_keys(source, filename)
    yield from choice_keys(source, filename)
    if filename == "island_playground.gd":
        yield from control_keys(source)
    yield from table_keys(source, filename)


def table_keys(source, filename):
    for name in UI_TABLES.get(filename, ()):
        match = re.search(rf"^const {name}\s*:?=\s*(.*?)(?=\n\w|\Z)", source, re.M | re.S)
        if not match:
            raise ValueError(f"{filename}: expected UI table {name}")
        line = source.count("\n", 0, match.start()) + 1
        if filename == "kingdom_tour.gd":
            # Nested dictionary keys are district and site labels. Never evaluate camera data.
            views = ast.parse(match[1].strip(), mode="eval").body
            for area, sites in zip(views.keys, views.values):
                for key in (area, *sites.keys):
                    yield line + key.lineno - 1, ast.literal_eval(key)
            continue
        table = ast.literal_eval(match[1].strip())
        if filename == "crest_panel.gd" and name == "CHANNELS":
            for layer in table:
                yield line, layer
        if filename == "slime_physics_menu.gd":
            # Each row contains a label, numeric limits, a preset or unit, and help.
            table = [(row[0], row[5]) for row in table.values()]
        if filename == "volume_motion_editor.gd":
            table = [row[0] for row in table.values()]
        for key in messages(table):
            yield line, key


def messages(table):
    if isinstance(table, str):
        yield table
    else:
        for value in table.values() if isinstance(table, dict) else table:
            yield from messages(value)


def display_name(identifier):
    """Godot capitalize() for the lowercase snake_case IDs in these tables."""
    return " ".join(word.capitalize() for word in identifier.split("_"))


def weather_keys(settings):
    for identifier in sorted(settings["conditions"].keys() | settings["weather_routes"].keys()):
        yield display_name(identifier)


def harvest_keys(harvest, labels):
    # survival_crops.gd spawns the primary output first, then the others by ID.
    # Keep both catalog orders covered for two-item signs.
    if len(harvest["outputs"]) < 2:
        return
    primary = harvest["primary_item_id"]
    kinds = [primary, *sorted(harvest["outputs"].keys() - {primary})]
    names = [labels[kind] for kind in kinds]
    yield " + ".join(names)
    if len(names) == 2:
        yield " + ".join(reversed(names))


def data_keys(root, labels):
    """Read only the string and output fields used for translation coverage."""
    def text(path):
        return (root / path).read_text(encoding="utf-8-sig")

    def strings(source, field):
        for value in re.findall(rf'^{field} = (".*")$', source, re.M):
            yield json.loads(value)

    path = "data/environment/render.tres"
    names = re.findall(r"^(?:conditions|weather_routes)__(\w+?)__", text(path), re.M)
    for name in sorted(set(names)):
        yield path, display_name(name)
    path = "data/environment/environment.tres"
    for name in strings(text(path), "material"):
        yield path, name
    for table, field in (("recipes", "process"), ("structures", "id")):
        path = f"data/tables/{table}.tres"
        for name in strings(text(path), field):
            yield path, display_name(name)
    path = "data/tables/harvests.tres"
    for block in text(path).split("[sub_resource ")[1:]:
        outputs = re.search(r"^outputs = (\{[^}]*\})", block, re.M)
        if not outputs:
            raise ValueError(f"Missing outputs in {path}")
        row = {"outputs": json.loads(outputs[1]),
               "primary_item_id": next(strings(block, "primary_item_id"), None)}
        for key in harvest_keys(row, labels):
            yield path, key


def sources(root):
    for path in sorted((root / "scripts").rglob("*.gd")):
        source = path.read_text(encoding="utf-8")
        for line, key in script_keys(source, path.name):
            yield f"{path.relative_to(root)}:{line}", key
    labels = {}
    for path in [*sorted((root / "data/items").rglob("*.tres")), root / "data/SlimeFormTable.tres"]:
        resource = path.read_text(encoding="utf-8")
        item = re.search(r"^id\s*=\s*(" + LITERAL + ")", resource, re.M)
        for field, raw in FIELDS.findall(resource):
            key = ast.literal_eval(raw)
            if key:
                if field == "label" and item:
                    labels[ast.literal_eval(item[1])] = key
                yield str(path.relative_to(root)), key.upper() if field == "category" else key
    yield from data_keys(root, labels)
    for path in sorted((root / "data/presets").glob("*.json")):
        for raw in PRESET.findall(path.read_text(encoding="utf-8")):
            if key := ast.literal_eval(raw):
                yield str(path.relative_to(root)), key


def line_structure(text):
    # Preserve joined fragments and per-line readouts. Prose can reflow by locale.
    lines = text.split("\n")
    return (text.startswith("\n"), text.endswith("\n"),
            [FORMAT.findall(line) for line in lines] if FORMAT.search(text) else [])


def check(tables, references):
    keys = set.union(*(set(table) for table in tables.values()))
    for location, key in references:
        if key not in keys:
            yield f"{location}: missing UI message {key!r}"
    for key in sorted(keys):
        for locale, table in tables.items():
            if key not in table:
                yield f"{locale}.po: missing {key!r}"
            elif FORMAT.findall(key) != FORMAT.findall(table[key]):
                yield f"{locale}.po: placeholder mismatch for {key!r}: {table[key]!r}"
            elif line_structure(key) != line_structure(table[key]):
                yield f"{locale}.po: line break mismatch for {key!r}: {table[key]!r}"
        if all(key in table for table in tables.values()):
            en, zh = tables["en"][key], tables["zh_CN"][key]
            if CJK.search(en) or (not CJK.search(zh) and re.search("[a-zA-Z]", FORMAT.sub("", key))):
                yield f"untranslated {key!r}: {en!r} / {zh!r}"


def check_settings(settings):
    section = re.search(r"^\[internationalization\]\s*$(.*?)(?=^\[|\Z)", settings, re.M | re.S)
    if not section:
        yield "project.godot: missing [internationalization] section"
        return
    # Godot 4.7.2 omits settings equal to their built-in defaults when saving.
    fallbacks = re.findall(r'^[ \t]*locale/fallback[ \t]*=(.*)$', section[1], re.M)
    if any(value.strip() != '"en"' for value in fallbacks):
        yield "project.godot: expected English locale fallback"
    registered = re.search(r"^locale/translations\s*=\s*PackedStringArray\(([^)]*)\)", section[1], re.M)
    for locale in LOCALES:
        if not registered or f'"res://localization/{locale}.po"' not in registered[1]:
            yield f"project.godot: {locale}.po is not registered"


def main(argv=()):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--unreferenced", action="store_true",
                        help="list catalog keys without a static reference, including dynamic keys")
    args = parser.parse_args(argv)
    tables = {}
    for locale in LOCALES:
        path = ROOT / "localization" / f"{locale}.po"
        try:
            tables[locale] = parse_po(path.read_text(encoding="utf-8-sig"), locale)
        except (OSError, SyntaxError, ValueError) as error:
            print(f"{path.name}: {error}")
            return 1
    references = list(sources(ROOT))
    errors = list(check(tables, references))
    settings = (ROOT / "project.godot").read_text(encoding="utf-8")
    errors.extend(check_settings(settings))
    for error in errors:
        print(error)
    catalog = tables["en"].keys() | tables["zh_CN"].keys()
    referenced = {key for _, key in references}
    remaining = sorted(catalog - referenced)
    # A dynamic lookup may be intentional. Surface lost references for review.
    shown = remaining if args.unreferenced else remaining[:5]
    for key in shown:
        print(f"No static reference: {key!r}")
    if len(shown) < len(remaining):
        print(f"{len(remaining) - len(shown)} more. Use --unreferenced for the full list.")
    print(f"Localization: {len(catalog)} messages, {len(catalog & referenced)} static keys, "
          f"{len(remaining)} without static references, {len(errors)} errors")
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
