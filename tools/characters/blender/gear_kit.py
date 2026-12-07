"""gear_kit.py - BOILER DOWN procedural tactical gear kit for the 5 squad operators (Blender 4.2 LTS).

API (called by tools/characters/blender/build_operators.py after body+clothes are skinned, before join/export):

    import gear_kit
    res = gear_kit.build_gear(variant, ctx)
    # ctx = {"armature": Rig, "body": body_obj, "clothes": [objs], "variant_spec": {...},
    #        "out_tex_dir": abs path to assets/models/characters/tex/gear, "collection": coll, ...}
    # res = {"base": [objs to join into Operator_Base],
    #        "cosmetics": {"cos_helmet_default": obj, "cos_helmet_<name>": obj, "cos_face_...": obj, ...},
    #        "stats": {...}}

All returned objects: parented to the armature with an Armature modifier, DEF-* vertex groups
(max 4 influences, normalised), single UV map "UVMap", custom (weighted) normals, modifiers applied.
Base gear materials: M_Gear (atlas) + M_Gold (+ M_Accent). M_Visor only on cos_* pieces.

Standalone preview on the UAL mannequin:
    .tools/blender/blender.exe -b --factory-startup -P tools/characters/blender/gear_kit.py -- --preview all
    (options: --preview <v>|all, --no-posed, --no-alts, --export, --force-atlas)
Renders go to build/characters_gear/renders/.
"""
import os
import sys
import math
import time

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
import importlib  # noqa: E402
import gear_lib as L  # noqa: E402
import gear_materials as GM  # noqa: E402
import gear_heads as GH  # noqa: E402
import gear_body as GB  # noqa: E402

for _m in (L, GM, GH, GB):
    importlib.reload(_m)

REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
CC0_DIR = os.path.join(REPO, ".tools", "cc0_cache", "flair", "cc0_materials")
DEFAULT_TEX_DIR = os.path.join(REPO, "assets", "models", "characters", "tex", "gear")
UAL_GLTF = os.path.join(REPO, "assets", "models", "characters", "ual", "AnimationLibrary_Godot_Standard.gltf")
OUT_DIR = os.path.join(REPO, "build", "characters_gear")

# ---------------------------------------------------------------------------------------------
# Variant table (CONTRACT.md squad variants)
# ---------------------------------------------------------------------------------------------
HELMETS = ["ballistic", "bump", "breacher", "ballcap"]
FACES = ["goggles", "respirator"]
VARIANTS = {
    0: {"callsign": "ANVIL", "helmet": "ballistic", "face": None, "back": None,
        "base": ["plate_carrier", "battle_belt", "knee_pads"]},
    1: {"callsign": "RELAY", "helmet": "bump", "face": None, "back": "antenna",
        "base": ["chest_rig"]},
    2: {"callsign": "KILN", "helmet": "breacher", "face": None, "back": None,
        "base": ["heavy_carrier", "battle_belt", "thigh_rig", "knee_pads"]},
    3: {"callsign": "VECTOR", "helmet": "ballcap", "face": "goggles", "back": None,
        "base": ["chest_rig_min"]},
    4: {"callsign": "PATCH", "helmet": None, "face": "respirator", "back": None,
        "base": ["med_kit", "knee_pads"]},
}


class Kit:
    pass


# garments that must not donate skin weights (hair cards, hood, eyes/brows/lashes: head-only, floaty)
SKIN_SRC_EXCLUDE = ("hair", "hood", "eye", "brow", "lash")


def _head_clothes(clothes):
    """Clothes that should be enclosed by helmets (hair yes, hoods no)."""
    out = []
    for c in clothes or []:
        n = c.name.lower()
        if "hood" in n:
            continue
        out.append(c)
    return out


def _make_kit(variant, ctx):
    K = Kit()
    K.variant = variant
    K.arm = ctx["armature"]
    K.body = ctx["body"]
    K.coll = ctx.get("collection") or bpy.context.scene.collection
    tex_dir = ctx.get("out_tex_dir") or DEFAULT_TEX_DIR
    K.m = GM.get_materials(tex_dir, CC0_DIR, force_atlas=ctx.get("force_atlas", False))
    clothes = [c for c in (ctx.get("clothes") or []) if c is not None and c.type == 'MESH']
    K.probe_all = L.Probe(K.arm, K.body, clothes)
    K.probe_body = L.Probe(K.arm, K.body, [])
    skin_src = [c for c in clothes if not any(k in c.name.lower() for k in SKIN_SRC_EXCLUDE)]
    K.probe_skin = L.Probe(K.arm, K.body, skin_src, weights_all=True) if skin_src else K.probe_body
    hc = _head_clothes(clothes)
    K.probe_head = K.probe_all if len(hc) == len(clothes) else L.Probe(K.arm, K.body, hc)
    K.hf = L.HeadFit(K.probe_head)
    return K


# ---------------------------------------------------------------------------------------------
def _apply_skin(K, ob, spec):
    kind = spec[0]
    if kind == "rigid":
        L.skin_rigid(ob, spec[1])
    elif kind == "transfer":
        _, allowed, remap, fb = spec[:4]
        bias = spec[4] if len(spec) > 4 else None
        L.skin_transfer(ob, K.probe_skin, allowed, remap, fallback=fb, smooth_iter=3, bias=bias)
    elif kind == "anchor":
        _, p, allowed, remap = spec
        ws = _weights_at(K, p, allowed, remap)
        L.clear_groups(ob)
        for b, w in ws.items():
            g = ob.vertex_groups.new(name=b)
            g.add(list(range(len(ob.data.vertices))), w, 'REPLACE')
    elif kind == "custom":
        spec[1](ob)
    else:
        raise ValueError(kind)


def _weights_at(K, p, allowed, remap):
    P = K.probe_skin
    loc, nrm, idx, dist = P.wbvh.find_nearest(p, 2.0)
    ws = {}
    if idx is not None:
        tw = 0.0
        for vi in P.wpolys[idx]:
            f = 1.0 / ((P.wverts[vi] - loc).length + 1e-4)
            tw += f
            for b, w in P.wgroups[vi].items():
                b2 = remap.get(b, b)
                if b2 in allowed:
                    ws[b2] = ws.get(b2, 0.0) + w * f
    ws = L._normalize_limit(ws, 4)
    if not ws:
        ws = {"DEF-spine.002": 1.0}
    return ws


def _finalize(K, objs_specs, name):
    objs = []
    for ob, spec in objs_specs:
        if ob is None:
            continue
        _apply_skin(K, ob, spec)
        objs.append(ob)
    if not objs:
        return None
    ob = L.join(objs, name)
    _cleanup(ob)
    L.bind_to_armature(ob, K.arm)
    return ob


def _cleanup(ob):
    me = ob.data
    # drop unused material slots
    used = set(p.material_index for p in me.polygons)
    for i in range(len(me.materials) - 1, -1, -1):
        if i not in used:
            me.materials.pop(index=i)
    # single UV map named UVMap
    while len(me.uv_layers) > 1:
        me.uv_layers.remove(me.uv_layers[-1])
    if me.uv_layers:
        me.uv_layers[0].name = "UVMap"
    # enforce max-4 normalised weights (joins can't exceed, but be safe)
    names = {g.index: g.name for g in ob.vertex_groups}
    for v in me.vertices:
        gs = sorted([(g.group, g.weight) for g in v.groups], key=lambda x: -x[1])
        keep = gs[:4]
        tot = sum(w for _, w in keep)
        for gi, w in gs[4:]:
            ob.vertex_groups[names[gi]].remove([v.index])
        if tot > 0:
            for gi, w in keep:
                ob.vertex_groups[names[gi]].add([v.index], w / tot, 'REPLACE')
    for g in list(ob.vertex_groups):
        if not any(gg.group == g.index for v in me.vertices for gg in v.groups):
            pass  # empty groups are harmless; keep for simplicity


# ---------------------------------------------------------------------------------------------
def _head_piece(K, key, name):
    if key == "ballistic":
        parts = GH.helmet_ballistic(K, name)
    elif key == "bump":
        parts = GH.helmet_bump(K, name)
    elif key == "breacher":
        parts = GH.helmet_breacher(K, name)
    elif key == "ballcap":
        parts = GH.ballcap(K, name)
    elif key == "goggles":
        parts = GH.goggles(K, name, style="wrap")
    elif key == "respirator":
        parts = GH.respirator(K, name) + GH.goggles(K, name + "_gg", style="sealed")
    else:
        raise ValueError(key)
    parts = [p for p in parts if p is not None]
    ob = L.join(parts, name)
    L.skin_rigid(ob, "DEF-head")
    _cleanup(ob)
    L.bind_to_armature(ob, K.arm)
    return ob


def _base_piece(K, key, state):
    v = K.variant
    if key == "plate_carrier":
        return [("gear_carrier", GB.plate_carrier(K, heavy=False, v=v))]
    if key == "heavy_carrier":
        return [("gear_carrier", GB.plate_carrier(K, heavy=True, v=v))]
    if key == "battle_belt":
        specs, info = GB.battle_belt(K)
        state["belt"] = info
        return [("gear_belt", specs)]
    if key == "thigh_rig":
        return [("gear_thigh", GB.thigh_rig(K, state.get("belt")))]
    if key == "knee_pads":
        return [("gear_knees", GB.knee_pads(K))]
    if key == "chest_rig":
        return [("gear_rig", GB.chest_rig(K, v, minimal=False))]
    if key == "chest_rig_min":
        return [("gear_rig", GB.chest_rig(K, v, minimal=True))]
    if key == "med_kit":
        return [("gear_med", GB.med_kit(K, v))]
    raise ValueError(key)


def build_gear(variant, ctx):
    """Build, fit and skin the gear kit for `variant` (0..4) on ctx body/armature. See module doc."""
    t0 = time.time()
    variant = int(variant)
    spec = VARIANTS[variant]
    arm = ctx["armature"]
    prev_pose = arm.data.pose_position
    arm.data.pose_position = 'REST'
    bpy.context.view_layer.update()
    want_alts = ctx.get("alternates", True)
    try:
        K = _make_kit(variant, ctx)
        state = {}
        base = []
        for key in spec["base"]:
            for name, specs in _base_piece(K, key, state):
                ob = _finalize(K, specs, "%s_v%d" % (name, variant))
                if ob is not None:
                    base.append(ob)
        cos = {}
        # helmet slot
        for key in HELMETS:
            is_def = (spec["helmet"] == key)
            if not is_def and not want_alts:
                continue
            nm = "cos_helmet_default" if is_def else "cos_helmet_%s" % key
            cos[nm] = _head_piece(K, key, nm)
        # face slot
        for key in FACES:
            is_def = (spec["face"] == key)
            if not is_def and not want_alts:
                continue
            nm = "cos_face_default" if is_def else "cos_face_%s" % key
            cos[nm] = _head_piece(K, key, nm)
        # back slot
        if spec["back"] == "antenna" or want_alts:
            nm = "cos_back_default" if spec["back"] == "antenna" else "cos_back_antenna"
            cos[nm] = _finalize(K, GB.antenna_pack(K, "ap"), nm)
        for nm, ob in cos.items():
            ob.name = nm
            ob.data.name = nm
        # sanity: base materials
        for ob in base:
            for m in ob.data.materials:
                assert m.name in ("M_Gear", "M_Gold", "M_Accent"), (ob.name, m.name)
        stats = {
            "variant": variant,
            "base_tris": sum(L.tri_count(o) for o in base),
            "default_cos_tris": sum(L.tri_count(o) for n, o in cos.items() if n.endswith("_default")),
            "pieces": {o.name: L.tri_count(o) for o in base},
            "cosmetics": {n: L.tri_count(o) for n, o in cos.items()},
            "materials": sorted({m.name for o in list(base) + [c for n, c in cos.items() if n.endswith("_default")]
                                 for m in o.data.materials}),
            "seconds": round(time.time() - t0, 1),
        }
        stats["kit_tris"] = stats["base_tris"] + stats["default_cos_tris"]
        return {"base": base, "cosmetics": cos, "stats": stats}
    finally:
        arm.data.pose_position = prev_pose
        bpy.context.view_layer.update()


# =============================================================================================
# Standalone preview
# =============================================================================================
def _parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = {"preview": None, "posed": True, "alts": True, "export": False, "force_atlas": False, "views": True}
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--preview":
            opts["preview"] = argv[i + 1]
            i += 1
        elif a == "--no-posed":
            opts["posed"] = False
        elif a == "--no-alts":
            opts["alts"] = False
        elif a == "--no-views":
            opts["views"] = False
        elif a == "--export":
            opts["export"] = True
        elif a == "--force-atlas":
            opts["force_atlas"] = True
        i += 1
    return opts


def _import_ual():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=UAL_GLTF)
    rig = bpy.data.objects.get("Rig")
    body = bpy.data.objects.get("Mannequin")
    for o in list(bpy.data.objects):
        if o.type == 'MESH' and o is not body:
            bpy.data.objects.remove(o)
    # neutral mannequin material
    for m in body.data.materials:
        if m.use_nodes:
            b = m.node_tree.nodes.get("Principled BSDF")
            if b:
                b.inputs['Base Color'].default_value = (0.32, 0.32, 0.33, 1) if m.name == "M_Main" else (0.12, 0.12, 0.13, 1)
                b.inputs['Roughness'].default_value = 0.55
                for l in list(b.inputs['Base Color'].links):
                    m.node_tree.links.remove(l)
    ad = rig.animation_data
    if ad:
        for tr in ad.nla_tracks:
            tr.mute = True
        ad.action = None
    rig.data.pose_position = 'REST'
    return rig, body


def _setup_scene():
    scn = bpy.context.scene
    try:
        scn.render.engine = 'BLENDER_EEVEE_NEXT'
    except TypeError:
        scn.render.engine = 'BLENDER_EEVEE'
    scn.eevee.taa_render_samples = 48
    try:
        scn.eevee.use_shadows = True
        scn.eevee.use_raytracing = True
    except Exception:
        pass
    scn.view_settings.view_transform = 'AgX'
    scn.view_settings.look = 'AgX - Medium High Contrast'
    w = bpy.data.worlds.new("PreviewWorld")
    scn.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes.get("Background")
    hdr = os.path.join(bpy.utils.system_resource('DATAFILES', path="studiolights/world"), "forest.exr")
    if os.path.exists(hdr):
        env = nt.nodes.new('ShaderNodeTexEnvironment')
        env.image = bpy.data.images.load(hdr)
        nt.links.new(env.outputs['Color'], bg.inputs['Color'])
        bg.inputs['Strength'].default_value = 0.55
    else:
        bg.inputs['Color'].default_value = (0.2, 0.2, 0.22, 1)
    # lights
    def light(name, kind, loc, rot, energy, size=1.0, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, kind)
        ld.energy = energy
        ld.color = color
        if kind == 'AREA':
            ld.size = size
        ob = bpy.data.objects.new(name, ld)
        ob.location = loc
        ob.rotation_euler = [math.radians(a) for a in rot]
        scn.collection.objects.link(ob)
        return ob
    light("Key", 'AREA', (-2.2, -2.6, 3.0), (52, 0, -40), 900, 2.0, (1.0, 0.96, 0.9))
    light("Fill", 'AREA', (2.6, -1.8, 1.6), (70, 0, 55), 260, 3.0, (0.85, 0.9, 1.0))
    light("Rim", 'AREA', (0.5, 3.0, 2.6), (-60, 0, 170), 700, 2.0)
    # floor
    me = bpy.data.meshes.new("Floor")
    me.from_pydata([(-6, -6, 0), (6, -6, 0), (6, 6, 0), (-6, 6, 0)], [], [(0, 1, 2, 3)])
    fl = bpy.data.objects.new("Floor", me)
    scn.collection.objects.link(fl)
    fm = bpy.data.materials.new("FloorMat")
    fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs['Base Color'].default_value = (0.06, 0.065, 0.07, 1)
    fm.node_tree.nodes["Principled BSDF"].inputs['Roughness'].default_value = 0.7
    me.materials.append(fm)
    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    scn.collection.objects.link(cam)
    scn.camera = cam
    return scn, cam


def _aim_cam(cam, target, az_deg, dist, el_deg=6.0, lens=70):
    cam.data.lens = lens
    az = math.radians(az_deg)
    el = math.radians(el_deg)
    # az 0 = in front of the character (character faces -Y)
    off = Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el))) * dist
    cam.location = target + off
    d = (target - cam.location).normalized()
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()


def _render_sheet(scn, cam, shots, path, res=(560, 900)):
    """shots: list of (target, az, dist, el, lens). Renders each and hstacks into one PNG."""
    import numpy as np
    scn.render.resolution_x, scn.render.resolution_y = res
    scn.render.resolution_percentage = 100
    scn.render.image_settings.file_format = 'PNG'
    tiles = []
    tmp = os.path.join(OUT_DIR, "renders", "_tmp.png")
    for (tgt, az, dist, el, lens) in shots:
        _aim_cam(cam, tgt, az, dist, el, lens)
        scn.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(tmp, check_existing=False)
        a = np.empty(res[0] * res[1] * 4, np.float32)
        img.pixels.foreach_get(a)
        bpy.data.images.remove(img)
        tiles.append(a.reshape(res[1], res[0], 4))
    sheet = np.concatenate(tiles, axis=1)
    h, w = sheet.shape[:2]
    out = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = path
    out.file_format = 'PNG'
    out.save()
    bpy.data.images.remove(out)
    try:
        os.remove(tmp)
    except Exception:
        pass
    print("[gear] wrote", path)


def _penetration(body, objs, tol=0.004):
    """Fraction of gear vertices inside the (evaluated, posed) body by more than tol."""
    from mathutils.bvhtree import BVHTree
    deps = bpy.context.evaluated_depsgraph_get()
    eb = body.evaluated_get(deps)
    me = eb.to_mesh()
    mw = eb.matrix_world
    verts = [mw @ v.co for v in me.vertices]
    polys = [list(p.vertices) for p in me.polygons]
    eb.to_mesh_clear()
    bvh = BVHTree.FromPolygons(verts, polys)
    res = {}
    for o in objs:
        eo = o.evaluated_get(deps)
        m2 = eo.to_mesh()
        mw2 = eo.matrix_world
        n_in = 0
        for v in m2.vertices:
            p = mw2 @ v.co
            loc, nrm, idx, dist = bvh.find_nearest(p, 0.2)
            if loc is not None and (p - loc).dot(nrm) < -tol:
                n_in += 1
        res[o.name] = round(100.0 * n_in / max(1, len(m2.vertices)), 2)
        eo.to_mesh_clear()
    return res


def _set_action(rig, name, frac=0.35):
    act = bpy.data.actions.get(name + "_Rig") or bpy.data.actions.get(name)
    if act is None:
        return False
    rig.animation_data_create()
    rig.animation_data.action = act
    f0, f1 = act.frame_range
    bpy.context.scene.frame_set(int(f0 + (f1 - f0) * frac))
    return True


def preview(opts):
    rig, body = _import_ual()
    scn, cam = _setup_scene()
    os.makedirs(os.path.join(OUT_DIR, "renders"), exist_ok=True)
    which = list(range(5)) if opts["preview"] in (None, "all") else [int(x) for x in opts["preview"].split(",")]
    report = {}
    for v in which:
        coll = bpy.data.collections.new("gear_v%d" % v)
        scn.collection.children.link(coll)
        ctx = {"armature": rig, "body": body, "clothes": [], "variant_spec": {"callsign": VARIANTS[v]["callsign"]},
               "out_tex_dir": DEFAULT_TEX_DIR, "collection": coll, "alternates": opts["alts"],
               "force_atlas": opts["force_atlas"]}
        res = build_gear(v, ctx)
        opts["force_atlas"] = False
        st = res["stats"]
        print("[gear] v%d stats:" % v, st)
        cos = res["cosmetics"]
        for n, o in cos.items():
            o.hide_render = not n.endswith("_default")
        shown = res["base"] + [o for n, o in cos.items() if n.endswith("_default")]
        rig.data.pose_position = 'REST'
        hf_c = Vector((0, 0, body.dimensions.z * 0.5 + 0.01))
        head_t = Vector((0, 0, 1.70))
        if opts["views"]:
            _render_sheet(scn, cam, [(hf_c, a, 4.6, 5, 70) for a in (0, 35, 90, 180)],
                          os.path.join(OUT_DIR, "renders", "v%d_kit.png" % v))
            _render_sheet(scn, cam, [(head_t, a, 1.05, 8, 70) for a in (0, 40, 90, 160)],
                          os.path.join(OUT_DIR, "renders", "v%d_head.png" % v), res=(560, 560))
            _render_sheet(scn, cam, [(Vector((0, 0, 1.2)), a, 2.3, 10, 70) for a in (20, 200)],
                          os.path.join(OUT_DIR, "renders", "v%d_torso.png" % v), res=(700, 700))
        if opts["alts"] and v == which[0]:
            # alternates on this head
            for n, o in cos.items():
                o.hide_render = True
            shots = []
            alt_names = [n for n in cos.keys()]
            for n in alt_names:
                for o2 in cos.values():
                    o2.hide_render = True
                cos[n].hide_render = False
                _render_sheet(scn, cam, [(head_t, a, 1.05, 8, 70) for a in (0, 50, 150)],
                              os.path.join(OUT_DIR, "renders", "alt_%s.png" % n.replace("cos_", "")), res=(420, 420))
            for n, o in cos.items():
                o.hide_render = not n.endswith("_default")
        pen = {}
        if opts["posed"]:
            rig.data.pose_position = 'POSE'
            shots_imgs = []
            for act in ("Sprint_Loop", "Crouch_Idle_Loop", "Sitting_Idle_Loop"):
                if not _set_action(rig, act):
                    continue
                pen[act] = _penetration(body, shown)
                _render_sheet(scn, cam, [(Vector((0, 0, 0.75 if "Sit" in act or "Crouch" in act else 0.95)), a,
                                          3.6, 8, 70) for a in (30, 100, 210)],
                              os.path.join(OUT_DIR, "renders", "v%d_posed_%s.png" % (v, act.split("_")[0].lower())),
                              res=(520, 760))
            rig.animation_data.action = None
            rig.data.pose_position = 'REST'
            scn.frame_set(1)
        report[v] = {"stats": st, "penetration_pct": pen}
        print("[gear] v%d penetration:" % v, pen)
        if opts["export"]:
            _export_test(v, rig, body, res)
        # tear down this variant
        for o in list(coll.objects):
            me = o.data
            bpy.data.objects.remove(o)
            if me and me.users == 0:
                bpy.data.meshes.remove(me)
        bpy.data.collections.remove(coll)
    import json
    with open(os.path.join(OUT_DIR, "preview_report.json"), "w") as f:
        json.dump(report, f, indent=1, default=str)
    print("[gear] REPORT", report)


def _export_test(v, rig, body, res):
    path = os.path.join(OUT_DIR, "gear_v%d_test.glb" % v)
    bpy.ops.object.select_all(action='DESELECT')
    for o in [rig, body] + res["base"] + list(res["cosmetics"].values()):
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_animations=False,
                              export_skins=True, export_apply=False)
    print("[gear] exported", path)


if __name__ == "__main__":
    o = _parse_args()
    if o["preview"] is not None:
        preview(o)
