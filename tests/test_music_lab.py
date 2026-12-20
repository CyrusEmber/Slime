import json
import tempfile
import unittest
from pathlib import Path

from tools import model_board as board


class MusicLabTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.mix = dict(scene=[True, True, False, False], pace='walk', volume=75,
                        tracks=[[None, False, False] for _ in range(12)])

    def test_saved_mix_preserves_auto_and_manual_controls(self):
        self.mix['tracks'][3] = [93, True, False]
        self.mix['tracks'][5] = [None, False, True]
        board.mixes(self.root, dict(name='夜海', mix=self.mix))
        self.assertEqual(json.loads(board.mixes(self.root)), {'夜海': self.mix})
        board.mixes(self.root, dict(name='夜海', mix=None))
        self.assertEqual(json.loads(board.mixes(self.root)), {})

    def test_invalid_updates_preserve_saved_mix(self):
        original = board.mixes(self.root, dict(name='原野', mix=self.mix))
        for changes in [dict(tempo=88), dict(volume=101), dict(pace='jump'),
                        dict(scene=[True]), dict(tracks=[[151, False, False]] * 12),
                        dict(tracks=self.mix['tracks'][:-1])]:
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                board.mixes(self.root, dict(name='原野', mix=self.mix | changes))
            self.assertEqual(board.mixes(self.root), original)
