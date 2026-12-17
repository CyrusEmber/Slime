"""Read external dependencies in a background Blender process."""
import json
import sys

import bpy

for source in sys.argv[sys.argv.index('--') + 1:]:
    result = bpy.ops.wm.open_mainfile(filepath=source, load_ui=False, use_scripts=False)
    if 'FINISHED' not in result:
        raise RuntimeError(source)
    external = sorted(set(bpy.utils.blend_paths(absolute=True, packed=False)))
    packed = sorted(set(bpy.utils.blend_paths(absolute=True, packed=True)) - set(external))
    print('MODEL_PATHS ' + json.dumps([source, external, packed]), flush=True)
