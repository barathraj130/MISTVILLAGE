"""
A standing street figure (godot/assets/people/street_*.glb: the city's still people, city_streamer.gd merges each
file's meshes as they are) from a rigged crowd model: posed by its own Idle clip, the pose baked into the meshes,
the rig left out. The user, 2026-12-07: the three street women in sarees stand in their churidar now (the crowd's
w2, w1, w3 after crowd_cast.py), under their old names so the city's data keeps them.

    Blender -b --factory-startup --python tools/humans/bake_statue.py -- crowd_w2.glb street_woman_saree_red.glb [...]
"""
import os
import sys

import bpy

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "godot", "assets", "people")


def bake(src, dst):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(DIR, src))
    arm = next((o for o in bpy.data.objects if o.type == 'ARMATURE'), None)
    if arm is not None and arm.animation_data is not None:
        idle = next((a for a in bpy.data.actions if a.name.split("|")[-1].lower().startswith("idle")), None)
        if idle is not None:
            arm.animation_data.action = idle
        bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    for o in meshes:                                       # (the pose into the mesh: the armature applied)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        if o.data.shape_keys:
            bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
        for m in list(o.modifiers):
            if m.type == 'ARMATURE':
                bpy.ops.object.modifier_apply(modifier=m.name)
    for o in meshes:                                       # (off the rig, where it stands)
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
        o.vertex_groups.clear()
    for o in list(bpy.data.objects):
        if o.type != 'MESH':
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=os.path.join(DIR, dst), export_format='GLB', use_selection=True,
                              export_skins=False, export_animations=False, export_apply=True)
    print("STATUE %s → %s (%d meshes)" % (src, dst, len(meshes)), flush=True)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    for i in range(0, len(a), 2):
        bake(a[i], a[i + 1])
