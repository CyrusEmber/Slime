"""Exercise all overlays together without writing the prepared Godot tree."""
import contextlib
import io
from pathlib import Path
import unittest
from unittest.mock import patch

import patch as overlay


class EngineOverlay(unittest.TestCase):
    def test_cycle(self):
        originals = {}
        data = {}
        raw = Path.read_bytes

        def read(path):
            if path not in data:
                originals[path] = data[path] = raw(path)
            return data[path]

        def write(path, body):
            self.assertIn(path, originals)
            data[path] = body
            return len(body)

        with patch.object(Path, "read_bytes", read), patch.object(Path, "write_bytes", write), \
                contextlib.redirect_stdout(io.StringIO()):
            overlay.apply(True)
            stock = data.copy()
            self.assertNotIn(b"slime_take_initial_buffer", stock[overlay.soft_node])
            self.assertNotIn(b"slime_rest_surface", stock[overlay.adapter])
            self.assertNotIn(b"slime_cage_template", stock[overlay.space.with_suffix(".h")])
            self.assertNotIn(b"SlimeAirView", stock[overlay.forward])
            self.assertNotIn(b"SlimeTemporal", stock[overlay.forward])
            self.assertNotIn(b"SLIME_BACKBUFFER_", stock[overlay.forward])
            self.assertNotIn(b"if (!slime_color", stock[overlay.forward])
            self.assertNotIn(b"if (!slime_depth", stock[overlay.forward])
            self.assertEqual(stock[overlay.adapter].count(b"settings->CreateConstraints("), 1)
            overlay.apply(False)
            installed = data.copy()
            self.assertEqual(data[overlay.adapter].count(b"native/cage.inc"), 1)
            self.assertEqual(data[overlay.space.with_suffix(".h")].count(b"native/cage_template.h"), 1)
            self.assertEqual(data[overlay.space.with_suffix(".h")].count(b"SlimeCageTemplate slime_cage_template;"), 1)
            self.assertNotIn(b"settings->CreateConstraints(", data[overlay.adapter])
            self.assertEqual(data[overlay.forward].count(b"slime_air_view.h"), 1)
            self.assertEqual(data[overlay.forward].count(b"SlimeTemporal::consume"), 1)
            self.assertEqual(data[overlay.forward].count(b"SLIME_BACKBUFFER_BEGIN"), 1)
            self.assertEqual(data[overlay.forward].count(b"if (!slime_color"), 2)
            self.assertEqual(data[overlay.forward].count(b"if (!slime_depth"), 2)
            self.assertEqual(data[overlay.soft_node].count(b"if (slime_claim_surface"), 1)
            overlay.apply(False)
            for file in data:
                self.assertTrue(data[file] == installed[file], str(file))
            overlay.apply(True)
            for file in data:
                self.assertTrue(data[file] == stock[file], str(file))


if __name__ == "__main__":
    unittest.main()
