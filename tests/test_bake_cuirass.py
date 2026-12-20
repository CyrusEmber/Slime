import unittest
from pathlib import Path

import numpy as np

from tools.bake_cuirass import SHELL, BATCH, WEAR, project, rebuild, sources
from tools.hero1_runtime import OUTPUT, decode, read_array
from tools.simplify_glb import boundary


class CuirassTest(unittest.TestCase):
    def test_projection_and_closed_front_shell(self):
        doc, raw = decode(Path('production/models/hero1/assembly/latest/center.glb').read_bytes())
        layers = sources(doc, raw)
        for t, _, _ in layers:
            uv = project(t)
            self.assertTrue(((uv > 0) & (uv < 1)).all())
        source = (OUTPUT/'assembly.glb').read_bytes()
        blob, counts, actual = rebuild(*decode(source), layers, 4200)
        for key, layer in zip([SHELL, BATCH, WEAR], layers):
            self.assertEqual(counts[key], len(layer[0]))
        self.assertLessEqual(actual, 4200)
        low, data = decode(blob)
        def indexed(model, binary, mesh):
            for p in mesh['primitives']:
                ids = read_array(model, binary, p['indices']).reshape(-1, 3)
                points = read_array(model, binary, p['attributes']['POSITION'])
                yield points[ids]

        original, src = decode(source)
        for before, after in zip(original['meshes'], low['meshes'], strict=True):
            name = before['name']
            self.assertEqual(name, after['name'])
            a = np.vstack(list(indexed(original, src, before)))
            b = np.vstack(list(indexed(low, data, after)))
            if name == SHELL:
                self.assertEqual(len(b), actual)
                _, ids = np.unique(b.reshape(-1, 3), axis=0, return_inverse=True)
                self.assertEqual(len(boundary(ids)), 0)
                np.testing.assert_allclose(a.min((0, 1)), b.min((0, 1)), atol=.0003)
                np.testing.assert_allclose(a.max((0, 1)), b.max((0, 1)), atol=.0003)
            elif name in counts:
                self.assertEqual(len(a)-len(b), counts[name])
            else:
                np.testing.assert_array_equal(a, b)
