"""Inspect packed dependencies in background Blender without saving any source."""
import bpy
import json
from pathlib import Path
import sys
import hashlib

def inspect(path):
    bpy.ops.wm.open_mainfile(filepath=str(path.resolve()), load_ui=False, use_scripts=False)
    weak={i.library_weak_reference.filepath for i in bpy.data.user_map() if i.library_weak_reference}
    return dict(external=sorted(set(bpy.utils.blend_paths(absolute=False, packed=False))-weak),
                collections=[c.name for c in bpy.data.collections])

if __name__ == '__main__':
    out = Path(sys.argv[-1])
    results = {}
    for prefix in sys.argv[sys.argv.index('--')+1:-1]:
        for path in Path(prefix).rglob('*.blend'):
            key = hashlib.sha256(path.read_bytes()).hexdigest()
            if key not in results:
                results[key] = dict(path=path.as_posix(), **inspect(path))
                out.write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding='utf8')
