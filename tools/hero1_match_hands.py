"""Run from Blender's Text Editor at either end of a handoff. No handlers."""
import bpy


def match(rig, side):
    pose = rig.pose.bones
    hand, grip = pose['IK.Hand.'+side], pose['Grip.'+side]
    # Convert from the weapon's space to the independent target under Root.
    # Write the underlying channels even while Copy Transforms is at 100%.
    target = rig.convert_space(pose_bone=hand, matrix=grip.matrix.copy(),
                               from_space='POSE', to_space='LOCAL')
    hand.location = target.translation
    hand.rotation_euler = target.to_euler('XYZ', hand.rotation_euler)
    if bpy.context.scene.tool_settings.use_keyframe_insert_auto:
        for channel in ('location', 'rotation_euler'):
            hand.keyframe_insert(channel, group=hand.name)


if __name__ == '__main__':
    rig = bpy.data.objects['Hero1.Rig']
    selected = [s for s in ('L','R') if rig.pose.bones['IK.Hand.'+s].select]
    for side in selected or ('L','R'):
        if selected or rig.pose.bones['Weapon']['Grip.'+side] == 1.:
            match(rig, side)
    bpy.context.view_layer.update()
