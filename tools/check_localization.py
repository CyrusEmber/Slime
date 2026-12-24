"""Check the project's singular PO catalogs and literal UI messages without Godot."""
import ast
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOCALES = ("zh_CN", "en")
FORMAT = re.compile(r"%%|%[-+0#]*\d*(?:\.\d+)?[sdioxXfegGc]|\{\w+\}")
CJK = re.compile(r"[\u3400-\u9fff]")
LITERAL = r"""(?:"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*')"""
# Capture only display arguments, never node names, paths or option IDs.
DISPLAY = re.compile(
    r"(?:\b(?:tr|_notify|_message|_refresh|_sign|_note)\(\s*"
    r"|(?<!bag)(?<!resources)\.add_item\(\s*"
    r"|\bbind_text\([^,\n]+,\s*"
    r"|\.(?:text|tooltip_text|title)\s*\+?=\s*"
    r"|\b(?:_label|_control|_area_slider|_color_control)\(\s*"
    r"|\b(?:_text|_label|_foam_slider|_control)\([^,\n]+,\s*"
    r"|\b(?:_slider|_option)\([^,\n]+,[^,\n]+,\s*)"
    r"&?(" + LITERAL + r")"
)
FIELDS = re.compile(r'^\s*(label|description|category|display_name)\s*=\s*(' + LITERAL + ')', re.M)
PRESET = re.compile(r'"(?:text|tooltip_text)"\s*:\s*(' + LITERAL + ')')
NEUTRAL = {"中文 / EN   F10", "Crest 5.10", "Pierson-Moskowitz", "SSIL", "+ SDFGI", "%.1f dB"}
UI_TABLES = {
    "build_menu.gd": ("TITLES", "USES"),
    "weather_panel.gd": ("LABELS",),
    "valley_waypost.gd": ("TITLES",),
    "slime_gm.gd": ("FORMS",),
    "sound_mix.gd": ("GROUPS",),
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


def script_keys(source, filename=""):
    # Audio and GM button factories take a node ID before the visible title.
    has_id = re.search(r"func _button\([^,]+,\s*(?:id|key):", source)
    button = re.compile(r"\b_button\(" + r"[^,\n]+,\s*" * (2 if has_id else 1) + "(" + LITERAL + ")")
    for match in (*DISPLAY.finditer(source), *button.finditer(source)):
        start = source.rfind("\n", 0, match.start()) + 1
        if source[start:match.start()].lstrip().startswith("#"):
            continue
        key = ast.literal_eval(match[1])
        if source[match.end():].lstrip().startswith("+") and ".add_item(" in match[0]:
            continue
        explicit = match[0].startswith(("tr(", "bind_text("))
        if key and key not in NEUTRAL and (explicit or re.search(r"[A-Za-z\u3400-\u9fff]", FORMAT.sub("", key))):
            yield source.count("\n", 0, match.start()) + 1, key
    for name in UI_TABLES.get(filename, ()):
        match = re.search(rf"^const {name}\s*:?=\s*(.*?)(?=\n\w|\Z)", source, re.M | re.S)
        if not match:
            raise ValueError(f"{filename}: expected UI table {name}")
        table = ast.literal_eval(match[1].strip())
        line = source.count("\n", 0, match.start()) + 1
        for key in messages(table):
            yield line, key


def messages(table):
    if isinstance(table, str):
        yield table
    else:
        for value in table.values() if isinstance(table, dict) else table:
            yield from messages(value)


def sources(root):
    for path in sorted((root / "scripts").rglob("*.gd")):
        source = path.read_text(encoding="utf-8")
        for line, key in script_keys(source, path.name):
            yield f"{path.relative_to(root)}:{line}", key
    for path in [*sorted((root / "data/items").rglob("*.tres")), root / "data/SlimeFormTable.tres"]:
        for field, raw in FIELDS.findall(path.read_text(encoding="utf-8")):
            key = ast.literal_eval(raw)
            if key:
                yield str(path.relative_to(root)), key.upper() if field == "category" else key
    for path in sorted((root / "data/presets").glob("*.json")):
        for raw in PRESET.findall(path.read_text(encoding="utf-8")):
            if key := ast.literal_eval(raw):
                yield str(path.relative_to(root)), key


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
        if all(key in table for table in tables.values()):
            en, zh = tables["en"][key], tables["zh_CN"][key]
            if CJK.search(en) or (not CJK.search(zh) and re.search("[a-zA-Z]", FORMAT.sub("", key))):
                yield f"untranslated {key!r}: {en!r} / {zh!r}"


def main():
    tables = {}
    for locale in LOCALES:
        path = ROOT / "localization" / f"{locale}.po"
        try:
            tables[locale] = parse_po(path.read_text(encoding="utf-8-sig"), locale)
        except (OSError, SyntaxError, ValueError) as error:
            print(f"{path.name}: {error}")
            return 1
    errors = list(check(tables, sources(ROOT)))
    settings = (ROOT / "project.godot").read_text(encoding="utf-8")
    registered = re.search(r"^locale/translations=.*$", settings, re.M)
    for locale in LOCALES:
        if not registered or f'"res://localization/{locale}.po"' not in registered[0]:
            errors.append(f"project.godot: {locale}.po is not registered")
    for error in errors:
        print(error)
    print(f"Localization: {len(tables['en'])} messages, {len(errors)} errors")
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
