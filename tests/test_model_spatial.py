import unittest
from pathlib import Path

import numpy as np

from tools.model_spatial import Surface, analyze, hierarchy, transform, accessor
from tools.model_sections import plane_axes, sections
from tools.model_records import Model
from tools.model_body import anchor, body, correct
from tools.model_projection import camera, rasterize


class SpatialTest(unittest.TestCase):
    def test_parent_trs_child_matrix_active_scene(self):
        child = np.eye(4)
        child[:3, 3] = [2, 1, 0]
        doc = dict(scene=1, scenes=[{'nodes': [2]}, {'nodes': [0]}], nodes=[
            dict(translation=[1, 2, 3], scale=[2, 3, 4], rotation=[0, 0, 2**-.5, 2**-.5], children=[1]),
            dict(matrix=child.T.ravel().tolist(), mesh=0), dict(mesh=1)])
        parent, mesh = hierarchy(doc)
        self.assertEqual(mesh['parent'], parent['node'])
        point = transform(np.array(mesh['world']), np.array([1, 2, 3]))
        np.testing.assert_allclose(point, [-8, 8, 15])

    def test_interleaved_position(self):
        data = np.arange(10, dtype='<f4').tobytes()
        doc = dict(accessors=[dict(bufferView=0, byteOffset=4, count=2, componentType=5126, type='VEC3')],
                   bufferViews=[dict(buffer=0, byteOffset=4, byteStride=16)])
        np.testing.assert_array_equal(accessor(doc, data, 0), [[2, 3, 4], [6, 7, 8]])

    def test_tilted_sections_holes_and_disconnected_plate(self):
        axes = plane_axes([0, 1, 1])
        points, faces = [], []
        for center, width, height in [(0, 4, 2), (0, 2, 1), (6, 1, 1)]:
            base = len(points)
            for z in [-6, 6]:
                for x, y in [(-1, -1), (1, -1), (1, 1), (-1, 1)]:
                    points.append([center+x*width/2, y*height/2, z])
            for i in range(4):
                a, b = base+i, base+(i+1)%4
                faces.extend([[a, b, b+4], [a, b+4, a+4]])
        surface = Surface(0, 0, np.array(points) @ axes, np.array(faces))
        rows = sections(surface, -5, 5, normal=axes[2], seed=[1.5, 0])['rows']
        self.assertEqual(len(rows), 3)
        for row in rows:
            self.assertEqual(row['selected'], 0)
            outer, hole, plate = row['components']
            self.assertTrue(hole['hole'])
            self.assertEqual(outer['holes'], [1])
            self.assertIsNone(plate['metrics']['principal_deg'])
            np.testing.assert_allclose(outer['metrics']['centroid_mm'], [0, 0], atol=1e-8)
            self.assertAlmostEqual(outer['metrics']['area_mm2'], 6)
            self.assertGreaterEqual(len(outer['profile_mm']), 160)
            self.assertEqual(len(outer['face_normals']), len(outer['face_ids']))
            np.testing.assert_allclose(np.array(outer['raw_mm']) @ axes[2], row['offset_mm'], atol=1e-8)
        self.assertAlmostEqual(rows[1]['components'][0]['metrics']['twist_deg'], 0)
        self.assertIsNone(sections(surface, 0, 0, normal=axes[2])['rows'][0]['selected'])
        self.assertIsNone(sections(surface, 0, 0, normal=axes[2], seed=[0, 0])['rows'][0]['selected'])
        surface.faces = surface.faces[:6]
        row = sections(surface, 0, 0, normal=axes[2])['rows'][0]
        self.assertIsNone(row['selected'])
        self.assertIsNone(row['components'][0]['metrics'])
        self.assertEqual(row['components'][0]['reason'], 'open section')
        self.assertEqual(len(row['components'][0]['raw_mm']), 7)

    def test_originals(self):
        root = Path(__file__).resolve().parents[1]
        for name, count, height in [('hero1', 1, 1137.5914), ('ashen_dawn', 19, 1534.2176)]:
            source = Model.load(root, name).sources['original']
            with self.subTest(model=name):
                if not (root / source['path']).exists():
                    self.skipTest(f'Local original unavailable: {name}')
                report, surfaces = analyze(root, name)
                self.assertEqual(len(surfaces), count)
                self.assertAlmostEqual(report['height_mm'], height, places=3)
                for mesh in report['meshes']:
                    self.assertLessEqual(mesh['round_trip_error_mm'], report['tolerance_mm'])
                record = body(report, surfaces)
                self.assertEqual(len(record['estimates']), 12)
                self.assertEqual(anchor(record, 'ankle_l')['parent'], 'knee_l')
                updated = correct(record, 'ankle_l', [100, 10, 120], np.eye(3), 'fixture decision')
                self.assertEqual(updated['parent'], record['id'])
                self.assertEqual(updated['estimates'], record['estimates'])
                self.assertEqual(updated['affected'], ['greave_l.attachment', 'greave_l.fit', 'greave_l.local_sections'])
                self.assertEqual(anchor(record, 'ankle_l')['state'], 'estimated')
                self.assertEqual(anchor(updated, 'ankle_l')['state'], 'confirmed')
                self.assertEqual(anchor(updated, 'ankle_r'), anchor(record, 'ankle_r'))
                if name == 'ashen_dawn':
                    np.testing.assert_allclose(anchor(record, 'knee_l')['center_mm'], [97.0788, -21.7716, 530], atol=.001)
                    np.testing.assert_allclose(anchor(record, 'ankle_l')['center_mm'], [123.5464, 22.645, 195], atol=.001)
                    leg = next(s for s in surfaces if s.node == 1)
                    profile = camera(name, 'front') | {'size': [48, 96]}
                    isolated, _, _ = rasterize([leg], profile)
                    depth, normals, sources = rasterize(surfaces, profile)
                    valid = np.isfinite(depth)
                    self.assertGreater((sources[:, :, 0] == 1).sum(), 1000)
                    self.assertTrue((normals[valid, 1] < 0).all())
                    self.assertEqual(sources[93, 18, 0], 8)
                    self.assertLess(depth[93, 18], isolated[93, 18])
                    self.assertEqual(report['meshes'][1]['side'], 'left')
                    self.assertEqual(report['meshes'][2]['side'], 'right')
                    self.assertAlmostEqual(report['grounding_error_mm'], -.177289, places=5)
                    x, y, z = report['meshes'][1]['world_landmarks'][0]
                    np.testing.assert_allclose(report['meshes'][1]['landmarks_mm'][0],
                                               [-1564*z, 1564*x, 1545-(778-1564*y)])
                else:
                    self.assertEqual(report['grounding_error_mm'], 0)
                    np.testing.assert_allclose(transform(np.array(report['world_to_mm']), [.1, .38, .115]),
                                               [100, -115, 380])
