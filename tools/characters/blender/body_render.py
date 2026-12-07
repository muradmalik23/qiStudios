"""Render turnaround + action sheets of exported operator GLBs (mesh worker). Blender 4.2, Eevee.

  .tools\\blender\\blender.exe -b --factory-startup -P tools/characters/blender/body_render.py -- --variants 0 [--face]
Output: build/characters/renders/op<v>_sheet.png (+ op<v>_face.png)
"""
from __future__ import annotations

import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

REPO = r"C:\Users\Murad\Documents\Projects\qiStudios"
UAL = os.path.join(REPO, "assets", "models", "characters", "ual", "AnimationLibrary_Godot_Standard.gltf")
OUT = os.path.join(REPO, "build", "characters", "renders")
ACTIONS = [("Idle_Loop", 0.3), ("Sprint_Loop", 0.25), ("Crouch_Fwd_Loop", 0.3), ("Sitting_Idle_Loop", 0.3),
           ("Driving_Loop", 0.3), ("Death01", 0.95), ("Fixing_Kneeling", 0.4), ("Pistol_Aim_Up", 0.5)]


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"variants": [0], "face": True, "alts": False, "glb": None, "tag": ""}
    i = 0
    while i < len(argv):
        if argv[i] == "--variants":
            o["variants"] = [int(x) for x in argv[i + 1].split(",")]
            i += 1
        elif argv[i] == "--alts":
            o["alts"] = True
        elif argv[i] == "--glb-dir":
            o["glb"] = argv[i + 1]
            i += 1
        elif argv[i] == "--tag":
            o["tag"] = argv[i + 1]
            i += 1
        i += 1
    return o


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for c in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.armatures, bpy.data.lights,
              bpy.data.cameras):
        for d in list(c):
            if d.users == 0:
                c.remove(d)


def load_actions():
    bpy.ops.import_scene.gltf(filepath=UAL)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for a in bpy.data.actions:
        a.use_fake_user = True


def find_action(prefix):
    for a in bpy.data.actions:
        if a.name.startswith(prefix):
            return a
    return None


def scene_setup():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT"
    try:
        sc.eevee.taa_render_samples = 32
        sc.eevee.use_shadows = True
    except Exception:
        pass
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.18, 0.185, 0.19, 1)
    bg.inputs[1].default_value = 0.6
    sc.world = w

    def light(name, loc, energy, size, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, "AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        sc.collection.objects.link(lo)
        lo.location = loc
        d = Vector((0, 0, 1.1)) - Vector(loc)
        lo.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        return lo

    light("Key", (-2.2, -2.6, 2.6), 900, 2.0, (1.0, 0.96, 0.9))
    light("Fill", (2.6, -2.0, 1.4), 300, 3.0, (0.85, 0.9, 1.0))
    light("Rim", (0.8, 3.0, 2.4), 700, 1.5)
    me = bpy.data.meshes.new("ground")
    me.from_pydata([(-8, -8, 0), (8, -8, 0), (8, 8, 0), (-8, 8, 0)], [], [(0, 1, 2, 3)])
    g = bpy.data.objects.new("ground", me)
    sc.collection.objects.link(g)
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.22, 0.22, 0.23, 1)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
    me.materials.append(gm)
    cd = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def aim(cam, target, az, dist, el=5.0, lens=60):
    cam.data.lens = lens
    a, e = math.radians(az), math.radians(el)
    # az 0 = front (character faces -Y)
    off = Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * dist
    cam.location = target + off
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()


def render_to(path, res):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.filepath = path
    sc.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)


def compose(paths, cols, out):
    imgs = []
    for p in paths:
        im = bpy.data.images.load(p)
        w, h = im.size
        a = np.empty(w * h * 4, np.float32)
        im.pixels.foreach_get(a)
        imgs.append(a.reshape(h, w, 4))
        bpy.data.images.remove(im)
    h, w = imgs[0].shape[:2]
    rows = int(math.ceil(len(imgs) / cols))
    sheet = np.ones((rows * h, cols * w, 4), np.float32) * 0.1
    for i, a in enumerate(imgs):
        r, c = i // cols, i % cols
        sheet[(rows - 1 - r) * h:(rows - r) * h, c * w:(c + 1) * w] = a
    img = bpy.data.images.new("sheet", cols * w, rows * h, alpha=True)
    img.pixels.foreach_set(sheet.ravel())
    img.filepath_raw = out
    img.file_format = "PNG"
    img.save()
    for p in paths:
        try:
            os.remove(p)
        except OSError:
            pass


def set_pose(rig, act_prefix, frac):
    sc = bpy.context.scene
    if rig.animation_data is None:
        rig.animation_data_create()
    if act_prefix is None:
        rig.animation_data.action = None
        for pb in rig.pose.bones:
            pb.matrix_basis.identity()
        sc.frame_set(1)
        return "Tpose"
    a = find_action(act_prefix)
    if a is None:
        return None
    rig.animation_data.action = a
    f0, f1 = a.frame_range
    sc.frame_set(int(round(f0 + (f1 - f0) * frac)))
    return a.name


def main():
    o = args()
    os.makedirs(OUT, exist_ok=True)
    for v in o["variants"]:
        clear()
        load_actions()
        cam = scene_setup()
        glb = os.path.join(o["glb"] or os.path.join(REPO, "assets", "models", "characters"), f"operator_{v}.glb")
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=glb)
        new = [x for x in bpy.data.objects if x not in before]
        rig = [x for x in new if x.type == "ARMATURE"][0]
        for x in new:
            if x.name.startswith("cos_") and not x.name.endswith("_default") and not o["alts"]:
                x.hide_render = True
        h = 1.9 * rig.scale.z
        tgt = Vector((0, 0, 0.93 * rig.scale.z))
        paths = []
        set_pose(rig, None, 0)
        for az in (0, 35, 90, 180):
            p = os.path.join(OUT, f"_tmp_{v}_t{az}.png")
            aim(cam, tgt, az, 4.6, 4, 60)
            render_to(p, (420, 720))
            paths.append(p)
        for name, frac in ACTIONS:
            if set_pose(rig, name, frac) is None:
                continue
            p = os.path.join(OUT, f"_tmp_{v}_{name}.png")
            aim(cam, Vector((0, 0, 0.8 * rig.scale.z)), 30, 4.6, 8, 60)
            # follow hips (root motion)
            hips = rig.matrix_world @ rig.pose.bones["DEF-hips"].head
            aim(cam, Vector((hips.x, hips.y, 0.8 * rig.scale.z)), 30, 4.6, 8, 60)
            render_to(p, (420, 720))
            paths.append(p)
        compose(paths, 6, os.path.join(OUT, f"op{v}_sheet{o['tag']}.png"))
        if o["face"]:
            for x in new:
                if x.name.startswith("cos_"):
                    x.hide_render = True
            set_pose(rig, "Idle_Loop", 0.3)
            head = rig.matrix_world @ rig.pose.bones["DEF-head"].head
            fp = []
            for az in (0, 35, 90):
                p = os.path.join(OUT, f"_tmp_{v}_f{az}.png")
                aim(cam, head + Vector((0, 0, 0.07 * rig.scale.z)), az, 1.1, 2, 85)
                render_to(p, (600, 700))
                fp.append(p)
            # hands close-up (T-pose)
            set_pose(rig, None, 0)
            hand = rig.matrix_world @ rig.pose.bones["DEF-hand.L"].head
            p = os.path.join(OUT, f"_tmp_{v}_hand.png")
            aim(cam, hand + Vector((0.06, 0, 0)), 20, 0.9, 30, 85)
            render_to(p, (600, 700))
            fp.append(p)
            compose(fp, 4, os.path.join(OUT, f"op{v}_face{o['tag']}.png"))
        print("[RENDER] done", v)


if __name__ == "__main__":
    main()
