import json
from pathlib import Path
import unittest

from tools.model_publish import capture_plan
from tools.model_views import review_views, validate_poses, view_target


class ReviewViewsTest(unittest.TestCase):
    def test_vambraces_show_both_outer_faces_and_detail(self):
        root = Path(__file__).resolve().parents[1]
        home = root/'production/models/hero1/parts/arms'
        config = json.loads((home/'part.json').read_text(encoding='utf-8'))
        settings, plan = capture_plan(root, home, 'hero1', 'arms', config, config['current'])
        self.assertTrue({'Front', 'Back', 'Left', 'Right', 'Top', 'Detail'} <= set(plan))
        x, y, z = settings['center_mm']
        self.assertGreater(x, 0)
        self.assertEqual(view_target(settings, 'Left'), ('left', [x, y, z]))
        self.assertEqual(view_target(settings, 'Right'), ('right', [-x, y, z]))
        self.assertEqual(view_target(settings, 'Detail'), ('left', [x, y, z]))
        self.assertAlmostEqual(sum(v*v for v in plan['Detail']), 1)
        self.assertEqual(view_target(dict(settings, video=True), 'Right'), ('left', [x, y, z]))

    def test_default_views_and_extra_sources(self):
        default = {'Front', 'Back', 'Left', 'Right'}
        self.assertEqual(set(review_views({})), default)
        self.assertEqual(set(review_views({}, references={'top': {'visibility': 'missing'}})), default)
        for plan in (review_views({'extra_views': ['Top']}),
                     review_views({}, inherited=['Top']),
                     review_views({}, references={'top': {'visibility': 'visible'}})):
            self.assertEqual(set(plan), default | {'Top'})
        with self.assertRaisesRegex(ValueError, 'UnknownAngle'):
            review_views({'extra_views': ['UnknownAngle']})

    def test_shoulder_top_is_required_and_upright(self):
        root = Path(__file__).resolve().parents[1]
        home = root/'production/models/hero1/parts/shoulder_r'
        config = json.loads((home/'part.json').read_text(encoding='utf-8'))
        settings, plan = capture_plan(root, home, 'hero1', 'shoulder_r', config, config['current'])
        self.assertEqual(review_views(settings), plan)
        self.assertEqual(set(plan), {'Front', 'Back', 'Left', 'Right', 'Top'})
        poses = {
            'Front': [[1,0,0], [0,0,1], [0,-1,0]],
            'Back': [[-1,0,0], [0,0,1], [0,1,0]],
            'Left': [[0,1,0], [0,0,1], [1,0,0]],
            'Right': [[0,-1,0], [0,0,1], [-1,0,0]],
        }
        with self.assertRaisesRegex(ValueError, 'Missing views.*Top'):
            validate_poses(plan, poses)
        with self.assertRaisesRegex(ValueError, 'direction.*Top'):
            validate_poses(plan, dict(poses, Top=poses['Front']))
        with self.assertRaisesRegex(ValueError, 'Top must face up'):
            validate_poses(plan, dict(poses, Top=[[-1,0,0], [0,-1,0], [0,0,1]]))
        validate_poses(plan, dict(poses, Top=[[1,0,0], [0,1,0], [0,0,1]]))
