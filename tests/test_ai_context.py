import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from tools.ai_context import cue_settings, model_status


class ContextTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))

    def only(self, *files):
        original = Path.open
        allowed = {self.root / name for name in files}

        def check(path, mode='r', *args, **kwargs):
            self.assertIn(path, allowed)
            self.assertEqual(mode, 'r')
            return original(path, mode, *args, **kwargs)

        return patch.object(Path, 'open', check)

    def test_part_reads_one_profile(self):
        folder = self.root / 'production/models/sample/parts/arm'
        folder.mkdir(parents=True)
        profile = folder / 'part.json'
        profile.write_text(json.dumps(dict(current='v3', design='arm', history=['other'])))
        (folder / 'model.blend').touch()
        with self.only(profile):
            result = model_status(self.root, 'sample', 'arm')
        self.assertEqual(result, dict(current='v3', design='arm',
                         project='production/models/sample/parts/arm/model.blend'))
        with self.assertRaises(ValueError):
            model_status(self.root, 'sample', '..')

    def test_single_cue(self):
        resource = self.root / 'data/GameAudio.tres'
        defaults = self.root / 'scripts/audio/game_audio.gd'
        for path in (resource, defaults):
            path.parent.mkdir(parents=True)
        resource.write_text('surf = ExtResource("surf")\nsurf_alt = ExtResource("surf_alt")')
        defaults.write_text('@export var surf_db := -10.0\n@export var surf_alt_db := -2.0')
        with self.only(resource, defaults):
            result = cue_settings(self.root, 'surf')
            self.assertIn('surf_db', str(result))
            self.assertNotIn('surf_alt', str(result))
            with self.assertRaises(ValueError):
                cue_settings(self.root, '.*')
