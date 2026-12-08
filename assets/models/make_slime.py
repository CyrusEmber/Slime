import bpy
import sys

out = sys.argv[-1]

bpy.ops.wm.read_factory_settings(use_empty=True)

bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=5, radius=0.5)
obj = bpy.context.active_object
obj.name = "SlimeBall"
bpy.ops.object.shade_smooth()

bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True)
bpy.ops.wm.obj_export(filepath=out.rsplit('.', 1)[0] + '.obj', export_selected_objects=True)
print("verts:", len(obj.data.vertices))
