"""Keep loose pickup writes in Resources, including aliases used by probes."""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
OWNER = ROOT / "scripts/slime_forms/resources.gd"
LOOSE = r"""(?:\.loose\b|\.get\(&?["']loose["']\)|\[&?["']loose["']\])"""
ASSIGN = re.compile(r"^(?:var\s+)?(\w+)(?:\s*:\s*[\w\[\]]+)?\s*:?=\s*(.+)$")
MUTATION = re.compile(
    r"\s*(?:\.(?:append(?:_array)?|assign|clear|erase|fill|insert|make_read_only|"
    r"pop_(?:at|back|front)|push_(?:back|front)|remove_at|resize|reverse|set|shuffle|sort(?:_custom)?)\s*\("
    r"|(?:\[[^]]+\])?\s*[-+*/]?=(?!=))"
)


def loose_writes(source):
    lines = [(num, line.partition("#")[0].strip()) for num, line in enumerate(source.splitlines(), 1)]
    # Member aliases can be assigned in setup and edited from another method.
    aliases = set()
    subject = re.compile(LOOSE)
    while True:
        before = len(aliases)
        for _, line in lines:
            assignment = ASSIGN.match(line)
            if not assignment:
                continue
            name, value = assignment.groups()
            value = value.partition(" as ")[0].strip()
            if value in aliases or re.fullmatch(r"[\w.]+" + LOOSE, value):
                aliases.add(name)
        if len(aliases) == before:
            break
    if aliases:
        subject = re.compile(LOOSE + r"|\b(?:" + "|".join(map(re.escape, aliases)) + r")\b")
    for num, line in lines:
        if re.search(r"""\.set\(&?["']loose["']\s*,""", line):
            yield num
            continue
        assignment = ASSIGN.match(line)
        for match in subject.finditer(line):
            if assignment and match.start() == assignment.start(1):
                continue  # Rebinding the local variable is not a collection edit.
            if MUTATION.match(line, match.end()):
                yield num
                break


class PickupOwnershipTest(unittest.TestCase):
    def test_direct_and_aliased_writes(self):
        code = """var items: Array = bag.loose
var second := items
second.reverse()
bag.loose[1] = fruit
bag.loose.append(berry)
bag.get("loose").clear()
bag.loose = []
bag.loose.duplicate().reverse()
var copy := bag.loose.duplicate()
copy.erase(berry)
if bag.loose[0] == berry:
    items = []
var more = bag.loose
more += [berry]
bag[&"loose"].remove_at(2)
bag.set("loose", [])
"""
        self.assertEqual(list(loose_writes(code)), [3, 4, 5, 6, 7, 14, 15, 16])

    def test_only_resources_edits_loose_pickups(self):
        edits = []
        for directory in ("scripts", "tools", "tests"):
            for path in (ROOT / directory).rglob("*.gd"):
                if path == OWNER:
                    continue
                source = path.read_text(encoding="utf-8")
                if "loose" in source:
                    edits.extend(f"{path.relative_to(ROOT)}:{n}" for n in loose_writes(source))
        self.assertEqual(edits, [])
