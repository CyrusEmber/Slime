import json
import tempfile
import unittest
from dataclasses import replace
from pathlib import Path
from unittest.mock import patch

import numpy as np
from PIL import Image

from tools.model_art import annotations, register_view
from tools.model_body import key
from tools.model_context import context, references, resolve
from tools.model_pilot import restore_pilot
from tools.model_projection import projection
from tools.model_records import PRODUCTION, Revision, digest
from tools.model_spatial import Surface


class ModelEvidenceTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))

    def test_art_identity_and_stale_input(self):
        master = Path('drawing.png')
        image = Image.new('RGB', (18, 20), 'white')
        image.putpixel((4, 3), (10, 20, 30))
        image.save(self.root / master)
        args = self.root, 'hero1', 'knee_hd', 'knee_l', 'left'
        options = dict(master=master, box=[4, 3, 12, 15], mirrored=True, dedicated=True)
        row = register_view(*args, options)
        dest = self.root / row['directory']
        self.assertTrue(row['dedicated'])
        self.assertEqual(row['source_side'], 'right')
        self.assertEqual(Image.open(dest / 'crop.png').getpixel((0, 0)), (10, 20, 30))
        self.assertEqual(Image.open(dest / 'registered.png').getpixel((7, 0)), (10, 20, 30))
        with patch.object(Image.Image, 'save', side_effect=AssertionError('unexpected capture')):
            self.assertEqual(register_view(*args, options), row)
        self.assertEqual(register_view(*args, None)['visibility'], 'missing')
        hidden = register_view(*args, options | {'occluded': True})
        self.assertEqual(hidden['visibility'], 'occluded')
        self.assertIsNone(Image.open(self.root / hidden['directory'] / 'mask.png').getbbox())
        index = dict(model='hero1', design='knee_hd', views=[row])
        index['id'] = key(index)
        path = self.root / PRODUCTION / 'hero1/reference/knee_hd/registered' / (index['id']+'.json')
        path.parent.mkdir(parents=True)
        path.write_text(json.dumps(index), encoding='utf-8')
        from types import SimpleNamespace
        revision = SimpleNamespace(model='hero1', design='knee_hd', part='knee_l', inputs={'registration': index['id']})
        (self.root / master).write_bytes(b'changed')
        self.assertEqual(references(self.root, revision)['left']['visibility'], 'stale')
        self.assertTrue(annotations('hero1', 'pauldron_v5_05')['shoulder_r', 'front']['dedicated'])

    def test_projection_reuse(self):
        report = dict(id='fixture', model='hero1')
        joints = dict(estimates={k: dict(center_mm=[115, 0, 250], state='estimated')
                                 for k in ('knee_l', 'ankle_l')}, corrections={})
        surface = Surface(0, 0, np.array([[100, 0, 200], [140, 0, 200], [115, 0, 300]]), np.array([[0, 1, 2]]))
        first = projection(self.root, report, joints, [surface], 'front')
        with patch('tools.model_projection.rasterize', side_effect=AssertionError('unexpected recapture')):
            self.assertEqual(projection(self.root, report, joints, [surface], 'front'), first)
            joints['estimates']['ankle_l']['center_mm'][2] = 220
            changed = projection(self.root, report, joints, [surface], 'front')
            self.assertEqual(changed['id'], first['id'])
            self.assertNotEqual(changed['landmarks'], first['landmarks'])

    def test_pilot_context_and_rollback(self):
        root = Path(__file__).resolve().parents[1]
        if not (root / PRODUCTION / 'ashen_dawn/parts/greave_l/v4/version.json').exists():
            self.skipTest('Legacy snapshots not staged locally')
        v4 = resolve(root, 'ashen_dawn', 'greave_l', 'v4')
        v2 = resolve(root, 'ashen_dawn', 'greave_l', 'v2')
        self.assertEqual(v4.inputs['projections'], v2.inputs['projections'])
        self.assertNotEqual(v4.design, v2.design)
        result = context(root, v4.model, v4.part, v4.version, ['front', 'left'], ['fit'], [190, 200], feature='front')
        self.assertEqual(len(result['images']), 8)
        self.assertEqual(result['design'], 'silver_hd')
        self.assertEqual([g['state'] for g in result['gaps']], ['partial'])
        self.assertTrue(all('/silver_hd/' in i['path'] for i in result['images'] if i['role'] in ('art', 'context')))
        with self.assertRaises(ValueError):
            annotations('ashen_dawn', 'tripo_v5')
        self.assertEqual([r['offset_mm'] for r in result['sections']], [190, 195, 200])
        bad = context(root, v4.model, v4.part, v4.version, ['top'], ['fit'], design=v4.design)
        self.assertEqual(bad['anchors'], result['anchors'])
        self.assertEqual({g['state'] for g in bad['gaps']}, {'missing', 'conflict'})
        self.assertFalse(bad['images'])
        with self.assertRaises(ValueError):
            resolve(root, 'unknown', 'part', 'latest')
        with self.assertRaises(ValueError):
            resolve(root, 'ashen_dawn', 'greave_l', 'v99999')
        count = restore_pilot(root, self.root)
        self.assertGreater(count, 0)
        conflict = self.root / next(iter(v4.inputs['rollback']))
        conflict.write_bytes(b'owner edit')
        with self.assertRaisesRegex(ValueError, 'Conflicting rollback'):
            restore_pilot(root, self.root)
        self.assertEqual(conflict.read_bytes(), b'owner edit')
