"""Character-space review cameras shared by Blender and the publication checks."""
from math import cos, hypot, isclose, radians, sin


STANDARD = ('Front', 'Back', 'Left', 'Right')
PART_STUDIO = 'hero1_part_studio'
STUDIOS = ('hero1_studio', PART_STUDIO)
AXES = {
    'Front': (0, -1, 0),
    'Back': (0, 1, 0),
    'Left': (1, 0, 0),
    'Right': (-1, 0, 0),
    # Preserve the two inherited Ashen Dawn review angles. The old camera
    # records stored the forward vector, Blender tracks local -Z to the model.
    'ThreeQuarter': tuple(v / hypot(.7, 1) for v in (-.7, -1, 0)),
    'Oblique': tuple(v / hypot(1, 1) for v in (1, -1, 0)),
    'Right12': (-cos(radians(12))*cos(radians(4)), -sin(radians(12))*cos(radians(4)), sin(radians(4))),
    'Top': (0, 0, 1),
    'Detail': tuple(v / hypot(.68, 1, .12) for v in (.68, -1, .12)),
}


def camera_settings(capture, view):
    _, center = view_target(capture, view)
    settings = dict(center_mm=center, size=capture.get('size', [640, 640]))
    if capture.get('lighting') in STUDIOS:
        settings.update(samples=capture['samples'], exposure=capture['exposure'])
        if 'inner_fill_w' in capture:
            settings['inner_fill_w'] = capture['inner_fill_w']
    return settings


def view_target(capture, view):
    """A paired part can show the outside of each limb in its lateral view."""
    if view == capture.get('opposite_view') and not capture.get('video'):
        x, y, z = capture['center_mm']
        return {'left': 'right', 'right': 'left'}[capture['side']], [-x, y, z]
    return capture['side'], capture['center_mm']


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
