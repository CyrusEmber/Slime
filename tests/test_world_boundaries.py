"""Quick checks for the project-specific GDScript entry points in docs/ai/ecs.md."""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
RESOURCES = "slime_forms/resources.gd"
MEADOW = "biomes/meadow/runtime.gd"
TREE = "biomes/meadow/tree.gd"
# Direct writes to shared fields are reserved for the corresponding owner.
WRITERS = {
    "view": {MEADOW, "slime_forms/player.gd"},
    "region": set(),
    "scheduled": set(),
    "order_left": set(),
    "order_elapsed": set(),
    "regrow": {MEADOW, TREE},
    "tree_shake": {MEADOW, TREE},
    "tree_order": {MEADOW},
    "tree_position": {MEADOW},
    "spent": {"biomes/volcano/region.gd"},
    "SlimePhysics.motor": {"slime_forms/physics_lod.gd"},
    "SlimePhysics.center": {"slime_forms/colony_motion.gd"},
    "SlimePhysics.velocity": {"slime_forms/colony_motion.gd"},
    "SlimeMotionIntent.direction": {"slime_forms/colony_motion.gd"},
}
FIELD = re.compile(r"""\.write(?:_many)?\s*\([^,]+,\s*&?["']([\w.]+)["']""")
CUSTODY = re.compile(
    r"\._(?:holder|in_transfer)\s*=(?!=)|\._(?:publish|withdraw)_loose\s*\("
    r"|(?:\b_storage\(\)|\.(?:storage|carried|branches))\s*\.(?:erase|clear|pop_back|remove_at|append)\s*\("
)
HEAT = re.compile(
    r"""\.call_group(?:_flags)?\s*\([^)]*(?:\b(?:Heat|HeatField)\.(?:GROUP|RECEIVERS)\b|["'](?:slime_heat_sources|heat_receivers)["'])"""
)


def violations(path, source):
    for number, line in enumerate(source.splitlines(), 1):
        code = line.partition("#")[0]
        if ".flush_changes(" in code:
            yield number, "regional flush of the shared ECS queue"
        for field in FIELD.findall(code):
            if field in WRITERS and path not in WRITERS[field]:
                yield number, f"unowned ECS write to {field}"
        if path != RESOURCES and CUSTODY.search(code):
            yield number, "use Resources to change custody"
        if HEAT.search(code):
            yield number, "scope heat dispatch to the current Activity"
        if ".edible_berry(" in code:
            yield number, "use WildFood.berry for the shared diet"
        if path == RESOURCES and "Input.is_action_" in code:
            yield number, "route player actions through CargoInput"


class WorldBoundariesTest(unittest.TestCase):
    def test_guards_and_allowed_paths(self):
        bad = """
store.flush_changes()
world.entities.write(id, &"view", node)
store.write_many(ids, "regrow", times)
item._holder = courier
bag._withdraw_loose(item, self)
_storage().erase(berry)
get_tree().call_group(HeatField.GROUP, "emit_heat", field)
get_tree().call_group(&"heat_receivers", "sample_heat", field, dt)
Meadow.Encounter.edible_berry(item, bag)
"""
        self.assertEqual([n for n, _ in violations("ai/test.gd", bad)], list(range(2, 11)))
        self.assertEqual(list(violations(MEADOW, 'store.write(id, &"view", node)')), [])
        self.assertEqual(list(violations(RESOURCES, "item._holder = storage")), [])
        self.assertEqual(list(violations("ai/test.gd", 'store.read(id, &"view") # store.flush_changes()')), [])
        self.assertEqual(list(violations("ai/test.gd", "if item._holder == owner:")), [])
        self.assertTrue(list(violations(RESOURCES, 'Input.is_action_just_pressed("cargo_eat")')))

    def test_gameplay_scripts(self):
        errors = []
        for script in sorted((ROOT / "scripts").rglob("*.gd")):
            path = script.relative_to(ROOT / "scripts").as_posix()
            errors.extend(f"scripts/{path}:{n} {message}"
                          for n, message in violations(path, script.read_text(encoding="utf-8")))
        self.assertFalse(errors, "\n".join(errors))

    def test_native_rest_uses_batch_parameter(self):
        native = (ROOT / "engine/modules/slime_jolt/slime_activity_steps.cpp").read_text(encoding="utf-8")
        refresh = native.split("bool refresh_pickup(", 1)[1].split("\n}", 1)[0]
        self.assertIn('SNAME("player_distance_sq")', refresh)
        self.assertNotRegex(refresh, r"\b24(?:\.0+)?\s*\*\s*24\b")
