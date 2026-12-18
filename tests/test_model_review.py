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
from tools.model_compare import compare, flatten, paired_layers, pair_files
from tools.model_context import resolve, verified_checks, read, context
from tools.model_progress import review
from tools.model_records import PRODUCTION, LOCAL

MODEL = 'ashen_dawn'
PART = 'greave_l'
BASE = PRODUCTION / MODEL


class LocalEvidenceTest(unittest.TestCase):
    def test_crop_per_panel(self):
        with tempfile.TemporaryDirectory() as folder:
            a, b, out = [Path(folder)/name for name in ('a.png', 'b.png', 'pair.png')]
            for path, color in [(a, 'red'), (b, 'blue')]:
                image = Image.new('RGB', (8, 6), color)
                image.putpixel((2, 1), (1, 2, 3))
                image.save(path)
            with self.assertRaises(ValueError):
                pair_files(a, b, out, [3, 1, 6, 2])
            pair_files(a, b, out, [2, 1, 4, 3])
            with Image.open(out) as pair:
                self.assertEqual(pair.size, (8, 3))
                for x in (0, 4):
                    self.assertEqual(pair.getpixel((x, 0)), (1, 2, 3))
                self.assertEqual(pair.getpixel((7, 2)), (0, 0, 255))

    @unittest.skipUnless((ROOT/BASE/'parts/greave_l/evidence/v6/index.json').is_file(), 'No v6 index')
    def test_indexed_front(self):
        args = ROOT, MODEL, PART, 'v6'
        data = context(*args, ['front'], ['silhouette'], brief=True)
        self.assertEqual({(i['role'], i['view']) for i in data['images']}, {('art','front'), ('render','front')})
        self.assertEqual(data['art_from'], 'v5')
        report, png = compare(ROOT, MODEL, PART, 'ref', 'v6', 'front', crop=[90,20,300,230])
        self.assertTrue(report['limits'])
        self.assertEqual(Image.open(BytesIO(png)).size, (600,230))
        with patch('tools.model_context.digest', return_value='changed'):
            stale = context(*args, ['front'], ['silhouette'], brief=True)
        self.assertFalse(stale['images'])
        self.assertTrue(any(gap['state'] == 'stale' for gap in stale['gaps']))


@unittest.skipUnless((ROOT / BASE / 'parts/greave_l/history/v4/version.json').exists(), 'Pilot not staged')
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

    def test_hero_source_and_arm_framing(self):
        data, images = scan(ROOT)
        hero = next(m for m in data['models'] if m['id'] == 'hero1')
        parts = {p['id']: p['versions'] for p in hero['parts']}
        whole = parts['whole'][0]['projections']
        self.assertEqual(set(whole), {'Front', 'Back'})
        for version in parts['arms']:
            for view in ('Front', 'Back', 'Left', 'Right', 'Top'):
                for layer in ('views', 'refs'):
                    image, box = version[layer][view]
                    x, y, w, h = box
                    with Image.open(images[image]) as frame:
                        self.assertLessEqual(x+w, frame.width)
                        self.assertLessEqual(y+h, frame.height)
                        self.assertLess(w, frame.width*.6)
            for view in whole:
                image, box = version['projections'][view]
                self.assertEqual(image, whole[view][0])
                self.assertLess(box[2], 500)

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
        for path in (ROOT / LOCAL / MODEL).glob('*/v*/model.blend'):
            target = root / path.relative_to(ROOT)
            target.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(path,target)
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
        self.assertEqual(trial['revisions'][PART], 'v5')
        self.assertEqual(composition(root, 'v4', False)['revisions'][PART], 'v4')
        self.assertNotEqual(key(trial), key(confirmed))
        self.assertEqual(composition(root, 'latest', True), confirmed)

    def test_assembly_views_and_clearance(self):
        configs = [composition(ROOT, v, False) for v in ('v2', 'v4')]
        # Historical renders pin their original renderer and pre-migration source paths.
        pinned = [read(p) for p in (ROOT/BASE/'assembly').glob('*/composition.json')]
        def archived(root, selector, confirmed):
            live = next(c for c in configs if c['version']==selector)
            return next(c for c in pinned if c['revisions']==live['revisions'] and c['hashes']==live['hashes']
                        and c['baseline']==live['baseline'] and c['mode']==live['mode'])
        with patch('tools.model_assembly.composition',side_effect=archived), \
             patch('tools.model_assembly.subprocess.run', side_effect=AssertionError('unexpected render')):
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
