"""Read external dependencies in a background Blender process."""
import json
import sys
from collections import Counter

import bpy

for source in sys.argv[sys.argv.index('--') + 1:]:
    result = bpy.ops.wm.open_mainfile(filepath=source, load_ui=False, use_scripts=False)
    if 'FINISHED' not in result:
        raise RuntimeError(source)
    # Blender also lists the origin of locally appended IDs. Count occurrences
    # so a real link to the same file cannot be hidden by an appended object.
    paths = Counter(bpy.utils.blend_paths(absolute=True, packed=False))
    weak = Counter(bpy.path.abspath(item.library_weak_reference.filepath)
                   for item in bpy.data.user_map() if item.library_weak_reference)
    linked = {bpy.path.abspath(lib.filepath) for lib in bpy.data.libraries}
    external = sorted(set(paths - weak) | linked)
    packed = sorted(set(bpy.utils.blend_paths(absolute=True, packed=True)) - paths.keys())
    print('MODEL_PATHS ' + json.dumps([source, external, packed, sorted(weak)]), flush=True)
