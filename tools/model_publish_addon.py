"""Optional Blender add-on. Publish the last saved working copy using project Python."""
bl_info = {'name':'Slime Model Publish','author':'SlimeGame','version':(1,0,0),
           'blender':(4,3,0),'category':'Import-Export'}

import bpy
from pathlib import Path
import subprocess


class SLIME_OT_publish(bpy.types.Operator):
    bl_idname = 'slime.publish_model'
    bl_label = 'Slime · 发布模型到本地看板'
    changes: bpy.props.StringProperty(name='版本说明')
    evidence: bpy.props.StringProperty(name='证据 ID（逗号分隔）')
    python: bpy.props.StringProperty(name='项目 Python', default='python')

    def invoke(self, context, event):
        return context.window_manager.invoke_props_dialog(self, width=520)

    def execute(self, context):
        path = Path(bpy.data.filepath)
        if not bpy.data.is_saved or bpy.data.is_dirty:
            self.report({'ERROR'}, '请先保存工程')
            return {'CANCELLED'}
        model = path.parent.parent.name
        part = path.parent.name
        if path.name!='draft.blend' or path.parents[2].name!='.local' or path.parents[3].name!='production':
            self.report({'ERROR'}, '请打开 production/.local/<模型>/<部件>/draft.blend')
            return {'CANCELLED'}
        root = path.parents[4]
        args = [self.python, 'tools/model.py','publish',model,part,'auto',path.relative_to(root).as_posix(),
                '--changes',self.changes,'--blender',bpy.app.binary_path]
        for ref in self.evidence.split(','):
            args.extend(['--evidence',ref.strip()])
        result = subprocess.run(args,cwd=root,capture_output=True,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
        if result.returncode:
            self.report({'ERROR'},result.stderr.decode('utf-8','replace')[-450:])
            return {'CANCELLED'}
        self.report({'INFO'},result.stdout.decode('utf-8','replace'))
        return {'FINISHED'}


def register():
    bpy.utils.register_class(SLIME_OT_publish)


def unregister():
    bpy.utils.unregister_class(SLIME_OT_publish)


if __name__=='__main__':
    register()
