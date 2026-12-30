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
from tools.model_context import assembly_records, context, read, references, resolve, working_context
from tools.model_projection import projection
from tools.model_records import Model, PRODUCTION, Revision, digest, section_path
from tools.model_spatial import Surface


class ModelEvidenceTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))

    def test_original_without_release(self):
        folder = self.root / 'ref/models/hero1/originals/shoulder_r'
        folder.mkdir(parents=True)
        source = folder / 'new.glb'
        source.write_bytes(b'incomplete')
        args = self.root, 'hero1', 'shoulder_r', 'current', ['front'], ['silhouette']
        result = working_context(*args)
        self.assertIsNone(result['revision'])
        self.assertEqual(result['originals'][0]['status'], 'new')
        self.assertEqual(result['originals'][0]['geometry'], 'unavailable')
        record = dict(path=source.relative_to(self.root).as_posix(), sha256=digest(source))
        (folder.parents[1]/'reference.json').write_text(json.dumps(dict(files=[record])))
        self.assertEqual(working_context(*args)['originals'][0]['status'], 'registered')
        source.write_bytes(b'replacement')
        self.assertEqual(working_context(*args)['originals'][0]['status'], 'changed')
        source.unlink()
        self.assertEqual(working_context(*args)['originals'][0]['status'], 'missing')

    def test_known_defect_prevents_original_reads(self):
        from tools.model_records import Model
        from tools.model_spatial import inspect_glb
        folder = self.root / 'ref/models/hero1/originals/shoulder_r'
        folder.mkdir(parents=True)
        source = folder / 'broken.glb'
        source.write_bytes(b'never read')
        (folder / 'delivery.zip').write_bytes(b'archive')
        record = dict(path=source.relative_to(self.root).as_posix(), sha256='unused',
                      known_defect='incorrect geometry')
        (folder.parents[1]/'reference.json').write_text(json.dumps(dict(files=[record])))
        with (
            patch('tools.model_context.digest', side_effect=AssertionError),
            patch('tools.model_context.glb_summary', side_effect=AssertionError),
            patch('tools.model_records.digest', side_effect=AssertionError),
        ):
            data = working_context(self.root,'hero1','shoulder_r','current',['front'],['silhouette'])
            self.assertEqual(data['originals'], [dict(path=record['path'],status='excluded',
                                                      reason='incorrect geometry')])
            with self.assertRaisesRegex(ValueError, 'incorrect geometry'):
                inspect_glb(source)
            with self.assertRaisesRegex(ValueError, 'incorrect geometry'):
                Model('hero1','Hero',{'original':record}).source(self.root,'original')

    def test_original_geometry(self):
        from tools.model_spatial import glb_summary
        doc = dict(scenes=[dict(nodes=[0])], nodes=[dict(mesh=0, scale=[2,3,1])],
                   meshes=[dict(primitives=[dict(attributes=dict(POSITION=0), material=0)])],
                   materials=[dict(name='silver')], bufferViews=[dict(buffer=0)],
                   accessors=[dict(bufferView=0, type='VEC3', componentType=5126, count=3)])
        data = np.eye(3, dtype='<f4').tobytes()
        with patch('tools.model_spatial.read_glb', return_value=(doc,data)):
            self.assertEqual(glb_summary(None), dict(vertices=3, triangles=1, materials=['silver'],
                                                     gltf_size_xyz_m=[2,3,1]))

    def test_exact_weld_and_edge_counts(self):
        from tools.model_spatial import topology_counts
        points = np.array([[0,0,0], [1,0,0], [0,1,0], [0,0,1], [0,0,0]], dtype=float)
        faces = np.array([[0,1,2], [4,3,1], [1,3,2], [2,3,0], [0,4,1]])
        self.assertEqual(topology_counts(points, faces), dict(
            distinct_positions=4, zero_area_faces=1, boundary_edges=0, edges_over_two_faces=0))
        self.assertEqual(topology_counts(points, faces[:2])['boundary_edges'], 4)
        repeated = np.vstack([faces, faces[0]])
        self.assertEqual(topology_counts(points, repeated)['edges_over_two_faces'], 3)

    def test_art_identity_and_stale_input(self):
        master = Path('drawing.png')
        image = Image.new('RGB', (18, 20), 'white')
        image.putpixel((4, 3), (10, 20, 30))
        image.save(self.root / master)
        args = self.root, 'hero1', 'knee_hd', 'knee_l', 'left'
        options = dict(master=master, box=[4, 3, 12, 15], mirrored=True, dedicated=True)
        row = register_view(*args, options)
        dest = self.root / 'temp/model-art' / row['id']
        self.assertTrue(row['dedicated'])
        self.assertEqual(row['source_side'], 'right')
        self.assertEqual(Image.open(dest / 'crop.png').getpixel((0, 0)), (10, 20, 30))
        self.assertEqual(Image.open(dest / 'registered.png').getpixel((7, 0)), (10, 20, 30))
        with patch.object(Image.Image, 'save', side_effect=AssertionError('unexpected capture')):
            self.assertEqual(register_view(*args, options), row)
        self.assertEqual(register_view(*args, None)['visibility'], 'missing')
        hidden = register_view(*args, options | {'occluded': True})
        self.assertEqual(hidden['visibility'], 'occluded')
        self.assertIsNone(Image.open(self.root / 'temp/model-art' / hidden['id'] / 'mask.png').getbbox())
        index = dict(model='hero1', design='knee_hd', views=[row])
        index['id'] = key(index)
        path = self.root / 'ref/models/hero1/registration/knee_hd/registered' / (index['id']+'.json')
        path.parent.mkdir(parents=True)
        path.write_text(json.dumps(index), encoding='utf-8')
        from types import SimpleNamespace
        revision = SimpleNamespace(model='hero1', design='knee_hd', part='knee_l', inputs={'registration': index['id']})
        profile = self.root / PRODUCTION / 'hero1/parts/knee_l/part.json'
        profile.parent.mkdir(parents=True)
        profile.write_text(json.dumps(dict(design='knee_hd', inputs=revision.inputs)), encoding='utf-8')
        unpinned = SimpleNamespace(**(vars(revision) | {'inputs': {}}))
        row = dict(row, directory=dest.relative_to(self.root).as_posix())
        (dest/'registered.png').unlink()
        self.assertEqual(references(self.root, unpinned), {'left': row})
        self.assertTrue((dest/'registered.png').exists())
        self.assertFalse(unpinned.inputs)
        unpinned.design = 'tripo_v5'
        self.assertEqual(references(self.root, unpinned), {})
        # Updating a part's brief must not redirect its old unpinned renders.
        profile.write_text(json.dumps(dict(design='tripo_v5', inputs={'registration': 'new'},
                                           prior_registrations={'knee_hd': index['id']})), encoding='utf-8')
        unpinned.design = 'knee_hd'
        self.assertEqual(references(self.root, unpinned), {'left': row})
        self.assertFalse(unpinned.inputs)
        profile.write_text(json.dumps(dict(design='knee_hd', inputs={'registration':'other'})), encoding='utf-8')
        self.assertEqual(references(self.root, revision), {'left': row})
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
        history = root / PRODUCTION / 'ashen_dawn/parts/greave_l/history'
        if not (history/'v4/legacy/ashen_dawn_04/04-Back.png').is_file():
            self.skipTest('Legacy snapshots not staged locally')
        v4 = resolve(root, 'ashen_dawn', 'greave_l', 'v4')
        v2 = resolve(root, 'ashen_dawn', 'greave_l', 'v2')
        self.assertEqual(v4.inputs['projections'], v2.inputs['projections'])
        self.assertNotEqual(v4.design, v2.design)
        result = context(root, v4.model, v4.part, v4.version, ['front', 'left'], ['fit'], [190, 200], feature='front')
        self.assertEqual(len(result['images']), 8)
        self.assertEqual(result['design'], 'silver_hd')
        missing = set()
        source = Model.load(root, v4.model).sources[v4.source]['path']
        if not (root / source).is_file():
            missing.add(source)
        if not section_path(root, v4, v4.inputs['sections']['world']['path']).is_file():
            missing.add('world sections')
        self.assertEqual({g['input'] for g in result['gaps'] if g['state'] == 'missing'}, missing)
        self.assertEqual([g['state'] for g in result['gaps'] if g['state'] != 'missing'], ['partial'])
        pinned = references(root, v4, ['front', 'left'])
        art = [i for i in result['images'] if i['role'] in ('art', 'context')]
        self.assertEqual({(i['role'], i['view']) for i in art},
                         {(role, view) for role in ('art', 'context') for view in ('front', 'left')})
        for image in art:
            row = pinned[image['view']]
            self.assertEqual((row['design'], row['part']), ('silver_hd', 'greave_l'))
            self.assertEqual((image['id'], image['master']), (row['id'], row['master_sha256']))
            name = 'registered.png' if image['role'] == 'art' else 'context.png'
            self.assertEqual(Path(image['path']), Path(row['directory']) / name)
        with self.assertRaises(ValueError):
            annotations('ashen_dawn', 'tripo_v5')
        expected = [] if 'world sections' in missing else [190, 195, 200]
        self.assertEqual([r['offset_mm'] for r in result['sections']], expected)
        bad = context(root, v4.model, v4.part, v4.version, ['top'], ['fit'], design=v4.design)
        self.assertEqual(bad['anchors'], result['anchors'])
        self.assertEqual({g['state'] for g in bad['gaps']}, {'missing', 'conflict'})
        self.assertFalse(bad['images'])
        with self.assertRaises(ValueError):
            resolve(root, 'unknown', 'part', 'latest')
        with self.assertRaises(ValueError):
            resolve(root, 'ashen_dawn', 'greave_l', 'v99999')
        for revision in (v2, v4):
            # The portable checkout retains the verified trial and its input
            # digests. Numbered Blender projects live only in the local store.
            trials = [a for a in assembly_records(root, revision) if a['mode'] == 'trial']
            self.assertTrue(trials)
            for trial in trials:
                pinned = read(root / trial['path'] / 'composition.json')
                self.assertEqual(pinned['hashes']['greave'], revision.inputs['blend_sha256'])
            project = root / revision.inputs['blend']
            if project.exists():
                self.assertEqual(digest(project), revision.inputs['blend_sha256'])
