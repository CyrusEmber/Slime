"""End-to-end checks on staged review evidence, without changing review decisions."""
import json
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
from tools.model_art import SILVER_PARTS
from tools.model_board import ROOT, board_data, scan, server
from tools.model_board_index import Inputs
from tools.model_body import key
from tools.model_compare import compare, flatten, layer, paired_layers, pair_files, spatial_metrics
from tools.model_context import assembly_records, references, resolve, verified_checks, read, context, section_profile
from tools.model_progress import review
from tools.model_records import PRODUCTION, LOCAL, digest, section_path

MODEL = 'ashen_dawn'
PART = 'greave_l'
BASE = PRODUCTION / MODEL


def staged(part, version):
    home = ROOT/BASE/('assembly' if part=='assembly' else 'parts/'+part)/'history'/version
    record = home/'version.json'
    return record.is_file() and all((home/m['path']).is_file() for m in read(record).get('media', []))


def check_registered_art(case, part, version, view, image):
    # The disposable directory is keyed by the registered view. Check the
    # pinned identity and bytes instead of inferring them from parent names.
    revision = resolve(ROOT, MODEL, part, version)
    row = references(ROOT, revision, [view.lower()])[view.lower()]
    case.assertEqual((row['model'], row['design'], row['part'], row['view']),
                     (MODEL, 'silver_hd', part, view.lower()))
    case.assertEqual(image, ROOT / row['directory'] / 'registered.png')
    case.assertEqual(image.parent.name, row['id'])
    case.assertEqual(digest(image), read(image.parent / 'cache.json')['registered.png'])


class LocalEvidenceTest(unittest.TestCase):
    @unittest.skipUnless(staged('assembly', 'v6') and staged('assembly', 'v5'), 'No paired couters')
    def test_couters_have_separate_art_and_match_their_assembly_round(self):
        for side, lateral in (('l', 'Left'), ('r', 'Right')):
            part = 'elbow_' + side
            query = dict(model=[MODEL], part=[part], key=['v1', 'v2'])
            detail, files = board_data(ROOT, '/api/detail', query, Inputs())
            first, second = [detail['rows'][v] for v in query['key']]
            self.assertEqual(first['refs'], second['refs'])
            self.assertEqual(set(first['refs']), {'Front', lateral, 'Back'})
            for view, (image, _) in first['refs'].items():
                check_registered_art(self, part, 'v1', view, files[image])
            for index, row in enumerate((first, second), 5):
                self.assertEqual(row['mirrored'], ['Left'] if side == 'l' else [])
                self.assertEqual(set(row['partial']), set(row['refs']))
                self.assertTrue(set(row['refs']) <= row['views'].keys())
                self.assertIn(row['id'], resolve(ROOT, MODEL, 'assembly', f'v{index}').evidence)

    @unittest.skipUnless(staged('assembly', 'v4') and staged('assembly', 'v3'), 'No clay assemblies')
    def test_clay_assemblies_pin_each_round_and_keep_the_same_b_cuirass(self):
        parts = (set(SILVER_PARTS) | {'greave_l'}) - {'cuirass'}
        self.assertEqual(len(parts), 21)
        chest = resolve(ROOT, MODEL, 'cuirass', 'v6')
        self.assertEqual(chest.design, 'cuirass_b')
        for stage in (1, 2):
            versions = {part: f'v{stage + (8 if part == PART else 2)}' for part in parts}
            expected = {part: f'{MODEL}/{part}/{v}' for part, v in versions.items()}
            for group, offset in (('assembly', 2), ('whole', 1), ('leg_l', 3)):
                with self.subTest(stage=stage, group=group):
                    revision = resolve(ROOT, MODEL, group, f'v{stage + offset}')
                    if group == 'leg_l':
                        required = {expected[k] for k in ('cuisse_l', 'knee_l', 'greave_l', 'boot_l')}
                    else:
                        required = set(expected.values()) | {chest.id}
                    self.assertTrue(required <= set(revision.evidence))
        for part in sorted(parts | {'whole', 'leg_l'}):
            with self.subTest(part=part):
                offset = {PART: 8, 'whole': 1, 'leg_l': 3}.get(part, 2)
                query = dict(model=[MODEL], part=[part], key=[f'v{offset+1}', f'v{offset+2}'])
                detail, _ = board_data(ROOT, '/api/detail', query, Inputs())
                a, b = [detail['rows'][v] for v in query['key']]
                self.assertEqual(a['refs'], b['refs'])
                self.assertTrue({'Front', 'Back'} <= a['refs'].keys())
                self.assertEqual(a['views'].keys(), b['views'].keys())
                self.assertNotEqual(a['views']['Front'], b['views']['Front'])

    @unittest.skipUnless(staged('assembly', 'v4') and staged('assembly', 'v3'), 'No clay assemblies')
    def test_numbered_assembly_compares_the_board_drawing_and_both_clay_rounds(self):
        args = (ROOT, MODEL, 'assembly')
        revision = resolve(*args, 'v4')
        expected = references(ROOT, revision, ['front'])['front']
        self.assertEqual(expected['design'], 'silver_hd')
        self.assertEqual(expected['id'], references(ROOT, resolve(*args, 'v3'), ['front'])['front']['id'])
        report, png = compare(*args, 'v3', 'v4', 'front', 'three')
        self.assertEqual([i['id'] for i in report['layers']],
                         [expected['id'], 'ashen_dawn/assembly/v3', 'ashen_dawn/assembly/v4'])
        self.assertEqual(report['spatial']['assemblies'], [])
        self.assertEqual(Image.open(BytesIO(png)).size, (2880, 1680))
        with patch('tools.model_context.digest', return_value='changed'):
            with self.assertRaisesRegex(ValueError, 'Unavailable reference'):
                layer(ROOT, revision, 'front', 'ref')
        # Older assembly profiles used the full drawing without registration.
        direct = dict(path=expected['master'], sha256=expected['master_sha256'])
        profile = dict(design=expected['design'], references={'Front': direct})
        with (patch('tools.model_compare.references', return_value={}),
              patch('tools.model_compare.read', return_value=profile),
              patch('tools.model_compare.digest', return_value='changed')):
            with self.assertRaisesRegex(ValueError, 'Stale assembly reference'):
                layer(ROOT, revision, 'front', 'ref')

    @unittest.skipUnless(staged('helmet', 'v1') and staged('helmet', 'v2'), 'Armor rounds not staged')
    def test_both_armor_rounds_have_the_same_part_art(self):
        parts = set(SILVER_PARTS) | {'greave_l'}
        self.assertEqual(len(parts), 22)
        for part in sorted(parts):
            with self.subTest(part=part):
                pair = ['v7', 'v8'] if part == 'greave_l' else ['v1', 'v2']
                query = dict(model=[MODEL], part=[part])
                history, _ = board_data(ROOT, '/api/history', query, Inputs())
                available = {r['token'] for r in history['versions'] if r.get('hasRefs')}
                self.assertTrue(set(pair) <= available)
                detail, files = board_data(ROOT, '/api/detail', dict(query, key=pair), Inputs())
                a, b = [detail['rows'][v] for v in pair]
                self.assertEqual(a['refs'], b['refs'])
                expected = {'Front', 'Back'}
                if part != 'shoulder_l':
                    expected.add('Left' if part.endswith('_l') else 'Right')
                for row in (a, b):
                    self.assertEqual(row['art_design'], 'silver_hd')
                    self.assertEqual(set(row['refs']), expected)
                    self.assertTrue(expected <= row['views'].keys())
                    self.assertEqual(row['mirrored'], ['Left'] if 'Left' in expected else [])
                    self.assertEqual(row['occluded'], ['Right'] if part == 'gorget' else [])
                for view, (image, _) in a['refs'].items():
                    check_registered_art(self, part, pair[0], view, files[image])

    @unittest.skipUnless(staged('cuirass', 'v3'), 'No Morning Wings study')
    def test_cuirass_clay_matches_selected_b_sheet(self):
        query = dict(model=[MODEL], part=['cuirass'], key=['v3', 'sheet-2'])
        detail, files = board_data(ROOT, '/api/detail', query, Inputs())
        clay, sheet = (detail['rows'][token] for token in query['key'])
        self.assertEqual(clay['art_design'], 'cuirass_b')
        self.assertEqual(set(clay['refs']), {'Front', 'Right', 'Back'})
        self.assertFalse(clay['mirrored'])
        self.assertEqual(set(clay['views']), {'Front', 'Right', 'Back', 'Left', 'Detail'})
        for view, (key, _) in clay['refs'].items():
            with self.subTest(view=view):
                master, (x, y, width, height) = sheet['views'][view]
                self.assertEqual(files[master].name, 'B-wings.png')
                with Image.open(files[master]) as source, Image.open(files[key]) as registered:
                    crop = source.crop((x, y, x+width, y+height))
                    self.assertEqual(registered.size, crop.size)
                    self.assertEqual(registered.convert('RGB').tobytes(), crop.convert('RGB').tobytes())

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


@unittest.skipUnless(staged(PART, 'v4') and staged(PART, 'v2'), 'Pilot not staged')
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
            check_registered_art(self, PART, version['version'], 'Front', images[version['refs']['Front'][0]])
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
        # Migrated arm crops use the V3 fitting, not the newest presentation sheet.
        whole = next(row for row in parts['whole'] if row['label'] == '试装 V3')['projections']
        self.assertEqual(set(whole), {'Front', 'Back'})
        for version in parts['arms']:
            # Standalone captures have their own full frames and registered art.
            # Only the migrated contact sheets use crops and whole-body projections.
            folder = ROOT/PRODUCTION/'hero1/parts/arms/history'/version['revision']
            capture = read(folder/'version.json')['inputs'].get('capture')
            if capture:
                for view in ('Front', 'Back', 'Left', 'Right', 'Top', 'Detail'):
                    image, box = version['views'][view]
                    self.assertIsNone(box)
                    self.assertEqual(images[image], folder/(view+'.png'))
                    with Image.open(images[image]) as frame:
                        self.assertEqual(list(frame.size), capture['size'])
                        x, y, right, bottom = frame.getchannel('A').getbbox()
                        self.assertTrue(0 < x < right < frame.width and 0 < y < bottom < frame.height)
                    if view != 'Detail':
                        art, crop = version['refs'][view]
                        self.assertIsNone(crop)
                        self.assertEqual(images[art].name, 'registered.png')
                continue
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
        entry = self.new.inputs['sections']['world']
        if section_path(ROOT, self.new, entry['path']).is_file():
            self.assertGreater(report['spatial']['source_sections']['count'], 0)
        else:
            self.assertTrue(any(entry['path'] in w for w in report['warnings']))
            self.assertNotIn('source_sections', report['spatial'])
        projection = ROOT / BASE / 'spatial' / self.new.baseline / self.new.inputs['projections']['front']['path']
        if projection.with_name('surface.npz').is_file():
            self.assertIn('depth_range_mm', report['spatial']['source_surface'])
        else:
            self.assertTrue(any('surface.npz' in w for w in report['warnings']))
            self.assertNotIn('source_surface', report['spatial'])

    def portable_checkout(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        dest = root / BASE
        for part in ('whole', 'leg_l', PART):
            shutil.copytree(ROOT / BASE / 'parts' / part, dest / 'parts' / part,
                            ignore=shutil.ignore_patterns('review.json'))
        shutil.copyfile(ROOT / BASE / 'model.json', dest / 'model.json')
        body = BASE / 'spatial' / self.new.baseline / (self.new.inputs['body']+'.json')
        (root / body).parent.mkdir(parents=True)
        shutil.copyfile(ROOT / body, root / body)
        return root

    def test_pinned_trial_and_confirmed(self):
        root = self.portable_checkout()
        with self.assertRaisesRegex(ValueError, 'No accepted'):
            composition(root, 'latest', True)
        for part, version in [('whole', 'v1'), ('leg_l', 'v3'), (PART, 'v2')]:
            review(root, MODEL, part, version, 'accepted')
        confirmed = composition(root, 'latest', True)
        # V5 exercises a missing numbered snapshot. The latest portable pair now
        # uses the same left plate collection for the separately reviewed studies.
        trial = composition(root, 'v5', False)
        latest = composition(root, 'latest', False)
        marker = read(root / BASE / 'parts/greave_l/latest/revision.json')['version']
        self.assertEqual(latest['revisions'][PART], marker)
        self.assertEqual(latest, composition(root, marker, False))
        for version in ('v7', 'v8'):
            self.assertEqual(composition(root, version, False)['revisions'][PART], version)
        self.assertEqual(Path(latest['greave']), BASE / 'parts/greave_l/latest/model.blend')
        self.assertEqual(digest(root / latest['greave']), latest['hashes']['greave'])
        self.assertEqual(confirmed['revisions'][PART], 'v2')
        self.assertEqual(trial['revisions'][PART], 'v5')
        self.assertEqual(composition(root, 'v4', False)['revisions'][PART], 'v4')
        self.assertNotEqual(key(trial), key(confirmed))
        self.assertEqual(composition(root, 'latest', True), confirmed)
        for name, part, pinned in (('leg', 'leg_l', 'v3'), ('whole', 'whole', 'v1')):
            home = BASE / 'parts' / part
            self.assertEqual(trial['revisions'][part], pinned)
            latest_marker = read(root / home / 'latest/revision.json')['version']
            source = home / 'latest' if latest_marker == pinned else home
            self.assertEqual(Path(trial[name]), source / 'model.blend')
            self.assertEqual(digest(root / trial[name]), trial['hashes'][name])
        self.assertEqual(Path(trial['greave']), LOCAL / MODEL / PART / 'v5/model.blend')
        result = assemble(root, 'blender', 'v5')
        self.assertEqual(result['status'], 'skipped')
        self.assertEqual(result['warnings'], ['Missing project: ' + trial['greave']])
        self.assertFalse((root / BASE / 'assembly').exists())
        stale = root / trial['greave']
        stale.parent.mkdir(parents=True)
        stale.write_bytes(b'wrong snapshot')
        with self.assertRaisesRegex(ValueError, 'Stale blend'):
            composition(root, 'v5', False)
        record = root / BASE / 'parts/greave_l/history' / marker / 'version.json'
        invalid = read(record)
        invalid['inputs']['preview']['objects']['left']['collection'] = 'Wrong part'
        record.write_text(json.dumps(invalid), encoding='utf8')
        with self.assertRaisesRegex(ValueError, 'No verified collection mapping'):
            composition(root, 'latest', False)

    def test_local_sections_must_match_pinned_digest(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        inputs = dict(geometry=self.new.baseline, node=1)
        name = f'greave_l_world_{key(inputs)}.json'
        entry = dict(path=name, count=1)
        raw = root / LOCAL / MODEL / 'spatial' / self.new.baseline / name
        raw.parent.mkdir(parents=True)
        loop = dict(raw_mm=[[0, 0, 135], [12, 0, 135], [0, 7, 135], [0, 0, 135]],
                    face_ids=[0, 1, 2], metrics=dict(area_mm2=42))
        row = dict(offset_mm=135, origin_mm=[0, 0, 135], selected=0, components=[loop])
        profile = dict(inputs=inputs, rows=[row])
        raw.write_text(json.dumps(profile), encoding='utf8')
        manifest = root / BASE / 'spatial' / self.new.baseline / 'sections.sha256.json'
        manifest.parent.mkdir(parents=True)
        manifest.write_text(json.dumps({name: digest(raw)}), encoding='utf8')
        self.assertEqual(section_profile(root, self.new, entry)[1], profile)
        loop['metrics']['area_mm2'] = 17
        raw.write_text(json.dumps(profile), encoding='utf8')
        with self.assertRaisesRegex(ValueError, 'Stale sections'):
            section_profile(root, self.new, entry)


    def test_compare_verifies_each_matching_assembly_once(self):
        with patch('tools.model_context.verified_checks', wraps=verified_checks) as checks:
            report, _ = compare(ROOT, MODEL, PART, 'v4', 'v2', 'front')
        records = report['spatial']['assemblies']
        versions = [item['revisions'][PART] for item in records]
        self.assertEqual(list(dict.fromkeys(versions)), ['v4', 'v2'])
        self.assertEqual(len(records), len({item['id'] for item in records}))
        self.assertCountEqual([call.args[0].name for call in checks.call_args_list],
                              [item['id'] for item in records])

    def test_missing_spatial_inputs_warn_but_corruption_fails(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        base = BASE / 'spatial' / self.new.baseline
        projection = base / self.new.inputs['projections']['front']['path']
        (root / projection).parent.mkdir(parents=True)
        shutil.copyfile(ROOT / BASE / 'model.json', root / BASE / 'model.json')
        shutil.copyfile(ROOT / projection, root / projection)
        result = spatial_metrics(root, self.new, 'front')
        self.assertEqual(set(result), {'warnings'})
        source = read(root / BASE / 'model.json')['sources'][self.new.source]['path']
        for name in (source, self.new.inputs['sections']['world']['path'], 'surface.npz'):
            self.assertTrue(any(name in w for w in result['warnings']))
        (root / projection.parent / 'surface.npz').write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError, 'Stale projection'):
            spatial_metrics(root, self.new, 'front')
        (root / source).parent.mkdir(parents=True)
        (root / source).write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError, 'Stale source'):
            spatial_metrics(root, self.new, 'front')

    def test_assembly_views_and_clearance(self):
        root = self.portable_checkout()
        old, new = [next(a for a in assembly_records(ROOT, revision) if a['mode'] == 'trial')
                    for revision in (self.old, self.new)]
        for record in (old, new):
            shutil.copytree(ROOT / record['path'], root / record['path'])
        with patch('tools.model_assembly.subprocess.run', side_effect=AssertionError('unexpected render')):
            result = assemble(root, 'blender', 'v4')
        self.assertEqual(result['status'], 'skipped')
        self.assertNotIn('id', result)
        self.assertFalse(old['issues'])
        self.assertEqual({(i['degrees'], i['interface']) for i in new['issues']}, {(0, 'boot_shin'), (90, 'thigh_shin')})
        self.assertEqual(new['poses'], list(range(0, 91, 15)))
        self.assertIn('independent ankle motion', new['untested'])
        with patch('tools.model_context.verified_checks', wraps=verified_checks) as checks:
            report, _ = compare(root, MODEL, 'assembly', old['id'], new['id'], 'front')
        self.assertCountEqual([call.args[0].name for call in checks.call_args_list], [old['id'], new['id']])
        self.assertFalse(report['limits'])
        self.assertGreater(report['metrics']['silhouette_iou'], 0)
        self.assertGreater(report['metrics']['surface_mm'][old['id']]['boot_shin'], 0)
        self.assertEqual(report['metrics']['joint_mm'][new['id']]['knee']['state'], 'estimated')
        config = read(root / new['path'] / 'composition.json')
        with self.assertRaisesRegex(ValueError, 'Missing poses'):
            verified_checks(root / new['path'], dict(config, poses=[0]))
        checks_path = root / new['path'] / 'checks.json'
        original = checks_path.read_bytes()
        for part, token in [(PART, 'v4'), ('assembly', new['id'])]:
            with self.subTest(part=part):
                inputs = Inputs()
                query = dict(model=[MODEL], part=[part], key=[token])
                board_data(root, '/api/detail', query, inputs)
                self.assertFalse(inputs.changed())
                checks_path.write_bytes(b'changed')
                self.assertTrue(inputs.changed())
                with self.assertRaisesRegex(ValueError, 'Stale assembly'):
                    board_data(root, '/api/detail', query, Inputs())
            checks_path.write_bytes(original)
        (root / new['path'] / 'Front.png').write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError, 'Stale assembly'):
            compare(root, MODEL, 'assembly', old['id'], new['id'], 'front')
