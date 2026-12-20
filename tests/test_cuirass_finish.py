from pathlib import Path
import unittest

import numpy as np

from tools.cuirass_finish_trial import BATCH, SHELL, WEAR, tag, sources
from tools.hero1_runtime import OUTPUT, decode, read_array


class ChestFinishTest(unittest.TestCase):
    def test_tags_only_original_chest_samples(self):
        high = Path('production/models/hero1/assembly/latest/center.glb').read_bytes()
        blob = (OUTPUT/'assembly.glb').read_bytes()
        layers = sources(*decode(high))
        result, roles = tag(*decode(blob), layers)
        doc, raw = decode(blob)
        trial, data = decode(result)
        self.assertEqual(doc['materials'], trial['materials'])
        self.assertEqual(doc['nodes'], trial['nodes'])
        self.assertEqual(raw, data[:len(raw)])
        self.assertEqual(set(roles), {SHELL, BATCH, WEAR})
        counts = {}
        for src, dst in zip(doc['meshes'], trial['meshes'], strict=True):
            name = src['name']
            for a, b in zip(src['primitives'], dst['primitives'], strict=True):
                uv = b['attributes'].pop('TEXCOORD_0', None)
                self.assertEqual(a, b)
                if uv is None:
                    continue
                samples = read_array(trial, data, uv)
                self.assertTrue(((samples >= 0) & (samples <= 1)).all())
                faces = read_array(trial, data, b['indices']).reshape(-1, 3)
                mask = samples[faces, 0] > .5
                self.assertTrue((mask.min(1) == mask.max(1)).all())
                counts[name] = counts.get(name, 0) + int(mask[:, 0].sum())
        self.assertEqual(counts, {name: len(layer[0])
                                  for name, layer in zip([SHELL, BATCH, WEAR], layers)})
