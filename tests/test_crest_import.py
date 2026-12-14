"""Prefab override checks that need no Unity archive."""
import importlib.util
import unittest

if importlib.util.find_spec("yaml"):
    from tools.import_crest_data import preserve_ids, resolve_instances


@unittest.skipUnless(importlib.util.find_spec("yaml"), "PyYAML is required for the importer")
class CrestImportTests(unittest.TestCase):
    def test_renderer_override_is_instance_local(self):
        record = {
            "id": 12, "game_object": {"fileID": 7}, "class": "WaterRenderer",
            "managed_keys": {"1004": "_DynamicWavesLod"},
            "settings": {"_DynamicWavesLod": {"_Enabled": 0, "_Settings": {"fileID": 0}}},
        }
        target = {"guid": "base", "fileID": 12}
        assignment = {"fileID": 9007199254740993, "guid": "dynamic"}
        edits = [
            {"target": target, "propertyPath": "managedReferences[1004]._Enabled", "value": 1},
            {"target": target, "propertyPath": "managedReferences[1004]._Settings",
             "value": None, "objectReference": assignment},
        ]
        instances = {"scene": [
            {"source": "base", "id": i, "edits": edits if i == 1 else [], "parent": 0, "removed": []}
            for i in (1, 2)
        ]}
        rows = resolve_instances({"base": [record]}, instances, {"scene": {}})["scene"]
        first, second = [row["settings"]["_DynamicWavesLod"] for row in rows]
        self.assertEqual(first["_Enabled"], 1)
        self.assertEqual(preserve_ids(first)["_Settings"]["fileID"], "9007199254740993")
        self.assertEqual(second, {"_Enabled": 0, "_Settings": {"fileID": 0}})
        self.assertEqual(record["settings"]["_DynamicWavesLod"], second)

    def test_cycle_reports_the_offending_prefab(self):
        with self.assertRaisesRegex(ValueError, "Prefab dependency cycle at scene"):
            resolve_instances({}, {"scene": [{"source": "scene"}]}, {})
