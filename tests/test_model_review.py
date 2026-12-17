"""End-to-end checks on staged review evidence, without changing review decisions."""
import shutil
import tempfile
import threading
import unittest
from dataclasses import replace
from io import BytesIO
from pathlib import Path
from unittest.mock import patch
from urllib.request import urlopen

from PIL import Image

from tools.model_assembly import assemble, composition
from tools.model_board import ROOT, scan, server
from tools.model_body import key
from tools.model_compare import compare, flatten, paired_layers
from tools.model_context import resolve, verified_checks
from tools.model_progress import review
from tools.model_records import PRODUCTION

MODEL = 'ashen_dawn'
PART = 'greave_l'
BASE = PRODUCTION / MODEL


@unittest.skipUnless((ROOT / BASE / 'parts/greave_l/v4/version.json').exists(), 'Pilot not staged')
class ReviewTest(unittest.TestCase):
    def setUp(self):
        self.old, self.new = [resolve(ROOT, MODEL, PART, v) for v in ('v2', 'v4')]

    def test_matched_captures_and_design_identity(self):
        data, images = scan(ROOT)
        model = next(m for m in data['models'] if m['id'] == MODEL)
        versions = next(p['versions'] for p in model['parts'] if p['id'] == PART)
        old = next(v for v in versions if v.get('version') == 'v2')
        new = next(v for v in versions if v.get('version') == 'v4')
        self.assertFalse(any(v['label'] == 'V3 留图' for v in versions))
        for version, design in [(old, 'silver_hd'), (new, 'tripo_v5')]:
            self.assertEqual(version['design'], design)
            self.assertIn('silver_hd', images[version['refs']['Front'][0]].parts)
            self.assertEqual(version['mirrored'], ['Left'])
            self.assertNotIn('Right', version['refs'])
        self.assertEqual(old['refs'], new['refs'])
        for view in ('Front', 'Back', 'Left', 'Right', 'Oblique'):
            a, b = paired_layers(ROOT, self.old, self.new, view.lower())
            self.assertEqual(a['path'], images[old['matched']['v4'][view][0]])
            self.assertEqual(b['path'], images[new['views'][view][0]])
            self.assertEqual(a['path'].name, '03-'+view+'.png')
            self.assertEqual(b['path'].name, '04-'+view+'.png')
            self.assertEqual(paired_layers(ROOT, self.new, self.old, view.lower()), (b, a))
        changed = replace(self.new, cameras=[replace(c, pose='bent') for c in self.new.cameras])
        self.assertNotIn('host', paired_layers(ROOT, self.old, changed, 'front')[0])

    def test_export_equivalence(self):
        args = ROOT, MODEL, PART, 'v2', 'v4', 'front'
        left, right = [flatten(item)[0] for item in paired_layers(ROOT, self.old, self.new, 'front')]
        with server(ROOT) as http:
            threading.Thread(target=http.serve_forever, daemon=True).start()
            try:
                url = f'http://127.0.0.1:{http.server_port}/export?model=ashen_dawn&part=greave_l&a=v2&b=v4&view=front'
                for opacity in (0, .5, 1):
                    report, png = compare(*args, 'overlay', opacity)
                    self.assertIn('Different designs', report['limits'][0])
                    self.assertTrue(all(v is None for v in report['metrics'].values()))
                    self.assertEqual(Image.open(BytesIO(png)).tobytes(), Image.blend(left, right, opacity).tobytes())
                    with urlopen(url+f'&mode=overlay&opacity={opacity}', timeout=10) as response:
                        self.assertEqual(response.read(), png)
            finally:
                http.shutdown()
        report, png = compare(*args, 'three')
        self.assertEqual(report['layers'][0]['design'], 'silver_hd')
        self.assertEqual(Image.open(BytesIO(png)).size, (1440, 960))
        self.assertEqual(Image.open(BytesIO(compare(*args, 'contour')[1])).size, (480, 960))
        self.assertGreater(report['spatial']['source_sections']['count'], 0)
        self.assertIn('depth_range_mm', report['spatial']['source_surface'])

    def test_pinned_trial_and_confirmed(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        dest = root / BASE
        shutil.copytree(ROOT / BASE / 'parts', dest / 'parts', ignore=shutil.ignore_patterns('review.json'))
        shutil.copyfile(ROOT / BASE / 'model.json', dest / 'model.json')
        body = BASE / 'spatial' / self.new.baseline / (self.new.inputs['body']+'.json')
        (root / body).parent.mkdir(parents=True)
        shutil.copyfile(ROOT / body, root / body)
        with self.assertRaisesRegex(ValueError, 'No accepted'):
            composition(root, 'latest', True)
        for part, version in [('whole', 'v1'), ('leg_l', 'v3'), (PART, 'v2')]:
            review(root, MODEL, part, version, 'accepted')
        confirmed = composition(root, 'latest', True)
        trial = composition(root, 'latest', False)
        self.assertEqual(confirmed['revisions'][PART], 'v2')
        self.assertEqual(trial['revisions'][PART], 'v4')
        self.assertNotEqual(key(trial), key(confirmed))
        self.assertEqual(composition(root, 'latest', True), confirmed)

    def test_assembly_views_and_clearance(self):
        configs = [composition(ROOT, v, False) for v in ('v2', 'v4')]
        if not all((ROOT / BASE / 'assembly' / key(c) / 'result.json').exists() for c in configs):
            self.skipTest('Assembly captures not staged')
        with patch('tools.model_assembly.subprocess.run', side_effect=AssertionError('unexpected render')):
            old, new = [assemble(ROOT, 'blender', c['version']) for c in configs]
        self.assertFalse(old['issues'])
        self.assertEqual({(a, i) for a, i, _ in new['issues']}, {(0, 'boot_shin'), (90, 'thigh_shin')})
        self.assertEqual([row['angle'] for row in new['motion']], list(range(15, 91, 15)))
        self.assertIn('independent ankle motion', new['untested'])
        report, _ = compare(ROOT, MODEL, 'assembly', old['id'], new['id'], 'front')
        self.assertFalse(report['limits'])
        self.assertGreater(report['metrics']['silhouette_iou'], 0)
        self.assertGreater(report['metrics']['surface_mm'][old['id']]['boot_shin'], 0)
        self.assertEqual(report['metrics']['joint_mm'][new['id']]['knee']['state'], 'estimated')
        with self.assertRaisesRegex(ValueError, 'Missing poses'):
            verified_checks(ROOT / new['path'], dict(configs[1], poses=[0]))
