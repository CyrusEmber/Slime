import unittest
from tools.check_resources import forbidden


class ResourceGuardTest(unittest.TestCase):
    def test_tracking_rules(self):
        for name in ['build/test.pck','screenshots/a.png','tools/x.pyc','x.blend1',
                     'production/models/a/history/v2/version.json','production/models/a/model.glb',
                     'ref/models/a/registration/b/parts/c/front/registration.png']:
            self.assertTrue(forbidden(name),name)
        for name in ['ref/models/a/artwork/a.png','production/models/a/model.blend',
                     'production/runtime/hero1/assembly.glb','data/crest510/settings.json']:
            self.assertFalse(forbidden(name),name)
