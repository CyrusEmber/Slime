"""Verify the reversible overlay against the prepared engine."""
import unittest
from pathlib import Path

from patch import apply_local
from visibility import apply_visibility

ROOT = Path(__file__).resolve().parents[1] / ".build/godot-4.7.2-stable"


class LocalDepth(unittest.TestCase):
    def test_color_only(self):
        sources = {}
        apply_visibility(ROOT, sources, True)
        stock = sources.copy()
        apply_visibility(ROOT, sources, False)
        installed = sources.copy()
        self.assertTrue(any(b'SLIME_COLOR_PVS' in body for body in sources.values()))
        apply_visibility(ROOT, sources, False)
        self.assertEqual(installed, sources)
        apply_visibility(ROOT, sources, True)
        self.assertEqual(stock, sources)

    def test_round_trip(self):
        sources = {}
        apply_local(ROOT, sources, True)
        stock = sources.copy()
        apply_local(ROOT, sources, False)
        installed = sources.copy()
        apply_local(ROOT, sources, False)
        self.assertEqual(installed, sources)
        apply_local(ROOT, sources, True)
        self.assertEqual(stock, sources)
        self.assertFalse(any(b'SLIME_CUBE_BEGIN' in data for data in sources.values()))


if __name__ == '__main__':
    unittest.main()
