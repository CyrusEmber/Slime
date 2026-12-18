"""Character-space review cameras shared by Blender and the publication checks."""
from math import isclose


STANDARD = ('Front', 'Back', 'Left', 'Right')
AXES = {
    'Front': (0, -1, 0),
    'Back': (0, 1, 0),
    'Left': (1, 0, 0),
    'Right': (-1, 0, 0),
    'Top': (0, 0, 1),
}


def review_views(capture, inherited=(), references=None):
    """Keep the standard views plus the part's own and registered review angles."""
    names = dict.fromkeys(STANDARD)
    for name in capture.get('extra_views', []):
        names[name] = None
    for name in inherited:
        names[name] = None
    for name, reference in (references or {}).items():
        if reference['visibility'] in ('visible', 'partial', 'occluded'):
            names[name.title()] = None
    unknown = names.keys() - AXES.keys()
    if unknown:
        raise ValueError(f'Unsupported review views: {sorted(unknown)}')
    return {name: AXES[name] for name in names}


def validate_poses(views, poses):
    missing = views.keys() - poses.keys()
    unexpected = poses.keys() - views.keys()
    if missing or unexpected:
        raise ValueError(f'Missing views {sorted(missing)}, unexpected views {sorted(unexpected)}')
    for name, axis in views.items():
        # Blender stores the camera's local +Z (towards the camera) in row 3.
        rows = poses[name]
        if len(rows) != 3 or any(len(row) != 3 for row in rows):
            raise ValueError(f'Invalid camera matrix for {name}')
        if not all(isclose(a, b, abs_tol=1e-5) for a, b in zip(rows[2], axis)):
            raise ValueError(f'Wrong camera direction for {name}')
        if name == 'Top' and not all(isclose(a, b, abs_tol=1e-5) for a, b in zip(rows[1], (0, 1, 0))):
            raise ValueError('Top must face up along character +Y')
