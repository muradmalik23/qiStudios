"""Build the 5 squad operator characters (mesh worker).

Run (Blender 4.2 headless, MPFB2 user env):
  $env:BLENDER_USER_RESOURCES="$PWD\\.tools\\blender_addons\\mpfb\\user_env_ops"
  .tools\\blender\\blender.exe -b --factory-startup -P tools/characters/blender/build_operators.py -- --variants 0,1,2,3,4

Options after `--`:  --variants 0,2   --no-gear   --no-alts   --save-blend

Output: assets/models/characters/operator_<v>.glb (Rig + Operator_Base + cos_* + sock_*),
        assets/models/characters/tex/body/op<v>_*.png, build/characters/stats_v<v>.json, build/characters/credits.json
"""
from __future__ import annotations

import importlib
import json
import math
import os
import sys
import time
import traceback

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

import body_lib as BL  # noqa: E402
import body_materials as BM  # noqa: E402
import body_variants as BV  # noqa: E402
import body_accents as BA  # noqa: E402

for _m in (BL, BM, BV, BA):
    importlib.reload(_m)

lib = BL.lib
REPO = BL.REPO
FABRIC_N = os.path.join(REPO, ".tools", "cc0_cache", "flair", "cc0_materials", "ambientcg_Fabric004",
                        "Fabric004_2K-PNG_NormalGL.png")
FABRIC_C = os.path.join(REPO, ".tools", "cc0_cache", "flair", "cc0_materials", "ambientcg_Fabric004",
                        "Fabric004_2K-PNG_Color.png")
GEAR_TEX = os.path.join(BL.OUT_DIR, "tex", "gear")

BUDGET = {"body": 6400, "hair": 2000, "top": 3000, "pants": 2200, "boots": 1300, "gloves": 1700,
          "eyes": 600, "eyebrows": 400, "eyelashes": 400}

CLOTH_RECTS = {"top": (0, 0, 1024, 1024), "pants": (1024, 0, 1024, 1024), "boots": (0, 1024, 1024, 1024),
               "gloves": (1024, 1024, 512, 512), "eyes": (1536, 1024, 512, 512)}
HAIR_RECTS = {"hair": (0, 0, 1024, 1024), "eyebrows": (1024, 512, 1024, 512), "eyelashes": (1024, 0, 1024, 512)}


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"variants": [0, 1, 2, 3, 4], "gear": True, "alts": True, "save_blend": False}
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--variants":
            o["variants"] = [int(x) for x in argv[i + 1].split(",") if x.strip()]
            i += 1
        elif a == "--no-gear":
            o["gear"] = False
        elif a == "--no-alts":
            o["alts"] = False
        elif a == "--out-dir":
            o["out_dir"] = argv[i + 1]
            i += 1
        elif a == "--save-blend":
            o["save_blend"] = True
        i += 1
    return o


# ---------------------------------------------------------------------------
# texture helpers
# ---------------------------------------------------------------------------
_FAB_CACHE = {}


def fabric_normal_tiled(w, h, reps):
    key = (w, h, reps)
    if key not in _FAB_CACHE:
        tw, th = max(8, w // reps), max(8, h // reps)
        n = BM.load_np(FABRIC_N, size=(tw, th))
        t = np.tile(n, (int(math.ceil(h / th)), int(math.ceil(w / tw)), 1))[:h, :w]
        _FAB_CACHE[key] = t
    return _FAB_CACHE[key]


def blend_normals(base, detail, k=0.6):
    b = base[..., :3] * 2 - 1
    d = detail[..., :3] * 2 - 1
    d[..., :2] *= k
    n = np.stack([b[..., 0] + d[..., 0], b[..., 1] + d[..., 1], b[..., 2] * d[..., 2]], axis=-1)
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)
    out = np.ones(base.shape, np.float32)
    out[..., :3] = n * 0.5 + 0.5
    return out


def recolor_alpha_safe(alb, color, **kw):
    out = BM.recolor(alb, color, **kw)
    m = alb[..., 3] < 0.5
    if m.any():
        out[m, :3] = np.array(color, np.float32) * 0.8
    return out


# ---------------------------------------------------------------------------
# per-variant build
# ---------------------------------------------------------------------------
def build_variant(v, opts, credits):
    t0 = time.time()
    spec = BV.get_variant(v)
    BL.LOG.clear()
    BL.log(f"===== variant {v} {spec['callsign']} =====")
    lib.clear_scene()
    for img in list(bpy.data.images):
        bpy.data.images.remove(img)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)
    rig = BL.import_ual()
    ual = BL.ual_joints(rig)
    ual_bones = [b.name for b in rig.data.bones]
    coll = bpy.context.scene.collection

    garments = spec["garments"]
    clothes_specs = []
    for g in garments:
        clothes_specs.append({"path": g["path"], "subdiv_levels": g.get("subdiv", 0)})
    h = lib.create_mpfb_human(
        f"op{v}", **spec["macro"], targets=spec["targets"], rig_name="game_engine", skin=spec["skin"],
        skin_type="GAMEENGINE", eyes="eyes/low-poly/low-poly.mhclo", eyes_mhmat=spec["eyes_mhmat"],
        eyebrows=spec["eyebrows"], eyelashes=spec["eyelashes"], hair=spec["hair"], clothes=clothes_specs,
        enable_delete_groups=True)
    BL.log("MPFB human:", [o.name for o in h["all_meshes"]])

    # ---- fit to UAL joints, bake
    diag = BL.fit_human_to_ual(h, ual)
    parts = {}
    parts["body"] = BL.bake_object(h["body_mesh"], f"body_v{v}")
    for k in ("eyes", "eyebrows", "eyelashes", "hair"):
        if h.get(k) is not None:
            parts[k] = BL.bake_object(h[k], f"{k}_v{v}")
    for g, cobj in zip(garments, h["clothes"]):
        parts[g["role"]] = BL.bake_object(cobj, f"{g['role']}_v{v}")
    # remove MPFB originals
    names = set()
    for o in list(h["all_meshes"]) + [h["basemesh"], h["rig"]]:
        if o is not None:
            names.add(o.name)
    for nm in names:
        o = bpy.data.objects.get(nm)
        if o is not None:
            bpy.data.objects.remove(o, do_unlink=True)
    for k, o in parts.items():
        o.modifiers.clear()
        o.shape_key_clear() if o.data.shape_keys else None
        BL.log(f"  baked {k}: {len(o.data.vertices)} v, {BL.tri_count(o)} tris, {len(o.vertex_groups)} vgroups")

    # ---- garment shells
    waist_z = ual["DEF-thigh.L"][0].z + 0.04
    for g in garments:
        if g.get("keep") == "upper":
            BL.keep_upper_shells(parts[g["role"]], waist_z)

    # ---- weights -> UAL names
    for k, o in parts.items():
        r = BL.remap_weights_to_ual(o, ual_bones)
        if r["empties"]:
            BL.log(f"  {k}: filled {r['empties']} unweighted verts")

    # ---- push inner layers under outer ones (no poke-through)
    if "pants" in parts and "top" in parts:
        BL.hug_under(parts["pants"], parts["top"], parts["body"])
    for inner, outer in (("body", "pants"), ("body", "top"), ("pants", "top"), ("pants", "boots"),
                         ("top", "gloves"), ("body", "boots"), ("body", "gloves")):
        if inner in parts and outer in parts:
            BL.tuck_under(parts[inner], parts[outer])

    # ---- cull hidden body, decimate
    if "gloves" in parts:  # full gloves: no skin inside (would poke through when fingers curl)
        BL.cull_by_bones(parts["body"], ("DEF-f_", "DEF-thumb"), thr=0.5)
    covers = [parts[r] for r in ("top", "pants", "boots", "gloves") if r in parts]
    BL.cull_covered(parts["body"], covers)
    neck_z = ual["DEF-neck"][0].z
    BL.make_group_by_z(parts["body"], "protect", neck_z - 0.03, neck_z + 0.03, band=True)
    for k, o in parts.items():
        BL.decimate_to(o, BUDGET.get(k, 3000), protect_group="protect" if k == "body" else None)
    if "protect" in parts["body"].vertex_groups:
        parts["body"].vertex_groups.remove(parts["body"].vertex_groups["protect"])
    # second layering pass on the decimated meshes (decimation moves hems/silhouettes)
    if "pants" in parts and "top" in parts:
        BL.hug_under(parts["pants"], parts["top"], parts["body"])
    for inner, outer in (("body", "pants"), ("body", "top"), ("pants", "top"), ("pants", "boots"),
                         ("top", "gloves"), ("body", "boots"), ("body", "gloves")):
        if inner in parts and outer in parts:
            BL.tuck_under(parts[inner], parts[outer], gap=0.007)

    # ---- materials / atlases
    # intermediates live in build/ (the GLB embeds the images; nothing to import in assets/)
    tex = os.path.join(BL.BUILD_DIR, "tex")
    os.makedirs(tex, exist_ok=True)
    mats = {}
    # skin
    skin_info = BL.mhmat_textures(os.path.join(BL.MPFB_DATA, spec["skin"]))
    salb = BM.load_np(skin_info["diffuse"])
    if salb.shape[0] > 2048:
        salb = BM.resize_np(salb, 2048, 2048)
    tint = np.array(spec.get("skin_tint", (1, 1, 1)) + (1.0,), np.float32)
    salb = np.clip(salb * tint[None, None, :], 0, 1)
    rgb = np.power(salb[..., :3], spec.get("skin_gamma", 1.15))
    lum_ = rgb.mean(axis=2, keepdims=True)
    salb[..., :3] = np.clip(lum_ + (rgb - lum_) * 1.18, 0, 1)
    salb[..., 3] = 1.0
    i_salb = BM.save_np(salb, os.path.join(tex, f"op{v}_skin_albedo.png"))
    i_snrm = BM.save_np(BM.skin_detail_normal(1024, seed=11 + v), os.path.join(tex, f"op{v}_skin_normal.png"),
                        colorspace="Non-Color")
    mats["skin"] = BM.make_material("M_Skin", i_salb, i_snrm, None, rough=0.52, normal_strength=0.5)
    _skin_sss(mats["skin"], spec)
    credits.append({"asset": os.path.basename(spec["skin"]), "path": spec["skin"],
                    "author": BL.author_from_path(spec["skin"], ""), "license": "CC0", "variant": v})

    # hair atlas
    ha = BM.Atlas(2048, 1024, has_alpha=True)
    for k, path_key, col in (("hair", "hair", spec["hair_color"]), ("eyebrows", "eyebrows", spec["brow_color"]),
                             ("eyelashes", "eyelashes", (0.02, 0.02, 0.02))):
        if k not in parts:
            continue
        info = BL.mhclo_material_info(spec[path_key])
        credits.append({"asset": info["name"], "path": spec[path_key],
                        "author": BL.author_from_path(spec[path_key], info["author"]),
                        "license": info.get("license") or "CC0 (MakeHuman system asset)", "variant": v})
        if "diffuse" in info:
            a = BM.load_np(info["diffuse"])
            if "alpha" in info:
                al = BM.load_np(info["alpha"], size=(a.shape[1], a.shape[0]))
                a[..., 3] = BM.lum(al)
        else:
            a = np.ones((256, 256, 4), np.float32)
        a = recolor_alpha_safe(a, col, detail_gain=1.0, hp_radius=6, keep_lowfreq=0.6)
        nrm = BM.load_np(info["normal"]) if "normal" in info else None
        ha.put(HAIR_RECTS[k], a, nrm, rough=0.62 if k == "hair" else 0.7)
        rng = BM.remap_uvs(parts[k], ha.uv_rect(HAIR_RECTS[k]))
        BL.log(f"  uv {k} range {rng}")
    i_ha = BM.save_np(ha.alb, os.path.join(tex, f"op{v}_hair_albedo.png"))
    i_hn = BM.save_np(ha.nrm, os.path.join(tex, f"op{v}_hair_normal.png"), colorspace="Non-Color")
    i_ho = BM.save_np(ha.orm, os.path.join(tex, f"op{v}_hair_orm.png"), colorspace="Non-Color")
    mats["hair"] = BM.make_material("M_Hair", i_ha, i_hn, i_ho, alpha_clip=True, double_sided=True)

    # cloth atlas (garments + eyes)
    ca = BM.Atlas(2048, 2048)
    for g in garments:
        k = g["role"]
        info = BL.mhclo_material_info(g["path"])
        credits.append({"asset": info["name"], "path": g["path"], "author": BL.author_from_path(g["path"], info["author"]),
                        "license": info.get("license") or "CC0 (MakeHuman system asset)", "variant": v})
        rect = CLOTH_RECTS[k]
        w, hh = rect[2], rect[3]
        if "diffuse" in info:
            a = BM.load_np(info["diffuse"])
            a = BM.resize_np(a, w, hh)
        else:
            a = np.ones((hh, w, 4), np.float32) * 0.6
        ao = BM.resize_np(BM.load_np(info["ao"]), w, hh) if "ao" in info else None
        a[..., 3] = 1.0
        a = BM.recolor(a, g["color"], ao=ao, detail_gain=g.get("detail_gain", 0.9), hp_radius=8, keep_lowfreq=0.35)
        nrm = BM.resize_np(BM.load_np(info["normal"]), w, hh) if "normal" in info else BM.flat_normal(w, hh)
        if k in ("top", "pants"):
            nrm = blend_normals(nrm, fabric_normal_tiled(w, hh, 28), k=0.3)
        ca.put(rect, a, nrm, rough=g.get("rough", 0.8))
        rng = BM.remap_uvs(parts[k], ca.uv_rect(rect))
        BL.log(f"  uv {k} range {rng}")
    if "eyes" in parts:
        info = BL.mhmat_textures(os.path.join(BL.MPFB_DATA, spec["eyes_mhmat"]))
        credits.append({"asset": "low-poly eyes + " + os.path.basename(spec["eyes_mhmat"]),
                        "path": "eyes/low-poly, " + spec["eyes_mhmat"],
                        "author": "MakeHuman Community (Data Collection AB)", "license": "CC0", "variant": v})
        a = BM.load_np(info["diffuse"]) if "diffuse" in info else np.ones((64, 64, 4), np.float32)
        a[..., 3] = 1.0
        ca.put(CLOTH_RECTS["eyes"], a, None, rough=0.12)
        BM.remap_uvs(parts["eyes"], ca.uv_rect(CLOTH_RECTS["eyes"]))
    i_ca = BM.save_np(ca.alb, os.path.join(tex, f"op{v}_cloth_albedo.png"))
    i_cn = BM.save_np(ca.nrm, os.path.join(tex, f"op{v}_cloth_normal.png"), colorspace="Non-Color")
    i_co = BM.save_np(ca.orm, os.path.join(tex, f"op{v}_cloth_orm.png"), colorspace="Non-Color")
    mats["cloth"] = BM.make_material("M_Cloth", i_ca, i_cn, i_co)
    acc_lin = BM.srgb_to_lin(spec["accent"])
    mats["accent"] = BM.make_material("M_Accent", base_color=acc_lin, rough=0.35, emission=acc_lin,
                                      emission_strength=2.5)

    # ---- assign materials, UV names
    mat_of = {"body": "skin", "hair": "hair", "eyebrows": "hair", "eyelashes": "hair"}
    for k, o in parts.items():
        me = o.data
        me.materials.clear()
        me.materials.append(mats[mat_of.get(k, "cloth")])
        for p in me.polygons:
            p.material_index = 0
        while len(me.uv_layers) > 1:
            me.uv_layers.remove(me.uv_layers[-1])
        if me.uv_layers:
            me.uv_layers[0].name = "UVMap"
        BL.shade_smooth(o)

    # ---- accent piping
    ribbons = []
    host_top = parts.get("top")
    host_legs = parts.get("pants") or parts.get("top")
    for kind in spec.get("piping", []):
        made = []
        if kind == "sleeve_top" and host_top is not None:
            made = [(BA.sleeve_top(host_top, ual, "L"), host_top), (BA.sleeve_top(host_top, ual, "R"), host_top)]
        elif kind == "pants_side" and host_legs is not None:
            z_bot = ual["DEF-foot.L"][0].z + 0.17
            made = [(BA.pants_side(host_legs, ual, "L", waist_z - 0.06, z_bot), host_legs),
                    (BA.pants_side(host_legs, ual, "R", waist_z - 0.06, z_bot), host_legs)]
        elif kind == "collar" and host_top is not None:
            made = [(BA.collar(host_top, ual), host_top)]
        for rb, host in made:
            if rb is None:
                BL.log(f"  piping {kind}: none")
                continue
            BL.transfer_weights(host, rb)
            rb["pipe_kind"] = kind
            rb.data.materials.append(mats["accent"])
            ribbons.append(rb)
            BL.log(f"  piping {rb.name}: {BL.tri_count(rb)} tris")

    # ---- bind everything to the UAL rig
    for o in list(parts.values()) + ribbons:
        BL.limit_normalize(o, 4)
        BL.bind_to_rig(o, rig)

    # ---- hood (v4 default head piece)
    hood = None
    if v == 4:
        hood = BA.make_hood(parts["body"], parts.get("hair"), ual, name="hood_v4")
        fab = BM.load_np(FABRIC_C, size=(512, 512))
        fab[..., 3] = 1.0
        hc = garments[0]["color"]
        hal = BM.recolor(fab, hc, detail_gain=1.0, hp_radius=6, keep_lowfreq=0.3)
        hn = BM.load_np(FABRIC_N, size=(512, 512))
        i1 = BM.save_np(hal, os.path.join(tex, f"op{v}_hood_albedo.png"))
        i2 = BM.save_np(hn, os.path.join(tex, f"op{v}_hood_normal.png"), colorspace="Non-Color")
        mats["hood"] = BM.make_material("M_ClothHood", i1, i2, None, rough=0.85, normal_strength=0.6)
        hood.data.materials.append(mats["hood"])
        # tile UVs
        uvl = hood.data.uv_layers[0]
        arr = np.empty(len(uvl.data) * 2, np.float32)
        uvl.data.foreach_get("uv", arr)
        uvl.data.foreach_set("uv", arr * 4.0)
        BL.transfer_weights(parts["body"], hood)
        BL.limit_normalize(hood, 4)
        BL.bind_to_rig(hood, rig)
        BL.log(f"  hood: {BL.tri_count(hood)} tris")

    body_top = BL.mesh_bounds([parts["body"]])[1].z
    hair_top = BL.mesh_bounds([parts["hair"]])[1].z if "hair" in parts else body_top
    BL.log(f"  body top z {body_top:.4f}, hair top {hair_top:.4f}")

    # ---- gear
    gear_res = None
    gear_err = None
    if opts["save_blend"]:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BL.BUILD_DIR, f"operator_{v}_pregear.blend"), copy=True)
    if opts["gear"]:
        try:
            import gear_kit
            importlib.reload(gear_kit)
            clothes_list = [o for k, o in parts.items() if k not in ("body", "eyes", "eyebrows", "eyelashes")]
            if hood is not None:
                clothes_list.append(hood)
            ctx = {"armature": rig, "body": parts["body"], "clothes": clothes_list, "variant_spec": spec,
                   "out_tex_dir": GEAR_TEX, "collection": coll, "bone_heads": {k: v_[0] for k, v_ in ual.items()},
                   "rig_scale": 1.0, "alternates": opts["alts"]}
            gear_res = gear_kit.build_gear(v, ctx)
            BL.log("  gear stats:", json.dumps(gear_res.get("stats", {})))
        except Exception as e:  # keep building without gear
            gear_err = f"{type(e).__name__}: {e}"
            BL.log("  GEAR FAILED:", gear_err)
            traceback.print_exc()

    # ---- gold team trim (M_Gold is shared with gear; create it only if gear didn't)
    gold_kinds = set(spec.get("gold_piping", ["collar"]))
    gold_rbs = [rb for rb in ribbons if rb.get("pipe_kind") in gold_kinds]
    if gold_rbs:
        m_gold = bpy.data.materials.get("M_Gold") or BM.make_material(
            "M_Gold", base_color=BM.srgb_to_lin((0.812, 0.725, 0.569)), rough=0.3, metal=0.85)
        for rb in gold_rbs:
            rb.data.materials.clear()
            rb.data.materials.append(m_gold)
            BL.log(f"  gold trim {rb.name}")

    # ---- licence gate (hard fail)
    check_licences(credits)

    # ---- join Operator_Base
    base_objs = [parts["body"]] + [o for k, o in parts.items() if k != "body"] + ribbons
    if gear_res:
        base_objs += list(gear_res["base"])
    for o in base_objs:
        me = o.data
        while len(me.uv_layers) > 1:
            me.uv_layers.remove(me.uv_layers[-1])
        if me.uv_layers:
            me.uv_layers[0].name = "UVMap"
        else:
            me.uv_layers.new(name="UVMap")
    BL.deselect_all()
    for o in base_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts["body"]
    bpy.ops.object.join()
    base = parts["body"]
    base.name = "Operator_Base"
    base.data.name = "Operator_Base"
    BL.limit_normalize(base, 4)
    # drop empty vertex groups? keep all UAL groups (harmless)
    cos = {}
    if gear_res:
        cos.update({n: o for n, o in gear_res["cosmetics"].items() if o is not None})
    if hood is not None:
        hood.name = "cos_helmet_default"
        hood.data.name = "cos_helmet_default"
        cos["cos_helmet_default"] = hood
    for n, o in cos.items():
        o.name = n

    # ---- sockets
    hh = ual["DEF-head"]
    socks = [
        BA.add_socket(rig, "sock_head_top", "DEF-head", Vector((0, hh[0].y, hair_top + 0.005)), coll),
        BA.add_socket(rig, "sock_back_weapon", "DEF-spine.003",
                      Vector((0, ual["DEF-spine.003"][0].y + 0.20, ual["DEF-spine.003"][0].z + 0.02)), coll),
        BA.add_socket(rig, "sock_hip_holster", "DEF-hips",
                      Vector((-0.20, ual["DEF-thigh.R"][0].y, ual["DEF-thigh.R"][0].z - 0.06)), coll),
    ]

    # ---- height via uniform rig scale
    k = spec["height_m"] / body_top
    rig.scale = (k, k, k)
    bpy.context.view_layer.update()
    BL.log(f"  rig scale {k:.4f} (target {spec['height_m']} m)")

    # remove UAL mannequin
    man = bpy.data.objects.get("UAL_Mannequin")
    if man:
        bpy.data.objects.remove(man, do_unlink=True)

    # ---- stats
    mats_base = [m.name for m in base.data.materials]
    stats = {
        "variant": v, "callsign": spec["callsign"], "rig_scale": k, "body_top_unscaled": body_top,
        "operator_base_tris": BL.tri_count(base), "operator_base_materials": mats_base,
        "n_materials": len(mats_base),
        "cosmetics": {n: {"tris": BL.tri_count(o), "materials": [m.name for m in o.data.materials]}
                      for n, o in cos.items()},
        "default_total_tris": BL.tri_count(base) + sum(BL.tri_count(o) for n, o in cos.items()
                                                       if n.endswith("_default")),
        "gear_error": gear_err, "fit": {kk: (vv if not isinstance(vv, dict) else vv) for kk, vv in diag.items()},
        "seconds": round(time.time() - t0, 1),
    }
    BL.log("  STATS", json.dumps({k_: stats[k_] for k_ in ("operator_base_tris", "n_materials", "default_total_tris")}))

    # ---- export
    out = os.path.join(opts.get("out_dir") or BL.OUT_DIR, f"operator_{v}.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    BL.deselect_all()
    for o in [rig, base] + list(cos.values()) + socks:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    if rig.animation_data:
        rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.matrix_basis.identity()
    bpy.ops.export_scene.gltf(
        filepath=out, export_format="GLB", use_selection=True, export_skins=True, export_animations=False,
        export_morph=False, export_apply=True, export_yup=True, export_def_bones=False, export_influence_nb=4,
        export_materials="EXPORT", export_image_format="WEBP", export_image_quality=90, export_extras=False, export_cameras=False,
        export_lights=False)
    stats["glb"] = out
    stats["hidden_nodes"] = patch_glb_hidden(out, {n for n in cos if not n.endswith("_default")})
    stats["glb_bytes"] = os.path.getsize(out)
    BL.log(f"  exported {out} ({stats['glb_bytes'] / 1e6:.1f} MB)")
    if opts["save_blend"]:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BL.BUILD_DIR, f"operator_{v}.blend"), copy=True)
    with open(os.path.join(BL.BUILD_DIR, f"stats_v{v}.json"), "w") as fh:
        json.dump(stats, fh, indent=1, default=str)
    with open(os.path.join(BL.BUILD_DIR, f"build_v{v}.log"), "w") as fh:
        fh.write("\n".join(BL.LOG))
    return stats


ALLOWED_LICENCE_PREFIXES = ("CC0", "CCBY")


def check_licences(entries):
    """Fail the build if any recorded asset isn't CC0 / CC-0 / CC-BY (AGPL, GPL, CC-BY-SA, NC... are rejected)."""
    bad = []
    for c in entries:
        lic = str(c.get("license") or "").upper()
        norm = lic.replace("-", "").replace("_", "").replace(" ", "")
        ok = norm.startswith(ALLOWED_LICENCE_PREFIXES) and "GPL" not in norm
        if norm.startswith("CCBY") and any(x in norm[4:8] for x in ("SA", "NC", "ND")):
            ok = False
        if not ok:
            bad.append(f"{c.get('asset')} [{c.get('license')}] ({c.get('path')})")
    if bad:
        raise RuntimeError("LICENCE GATE: disallowed asset licence(s): " + "; ".join(bad))


def _skin_sss(mat, spec):
    """Light subsurface for the Blender renders (glTF/Godot ignore it; albedo carries the tone)."""
    try:
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Subsurface Weight"].default_value = spec.get("skin_sss", 0.12)
        bsdf.inputs["Subsurface Radius"].default_value = (1.0, 0.35, 0.18)
        bsdf.inputs["Subsurface Scale"].default_value = 0.012
    except Exception as e:  # noqa: BLE001
        BL.log("  skin sss skipped:", e)


def patch_glb_hidden(path, hidden):
    """Mark nodes hidden via KHR_node_visibility (Godot imports it as visible=false)."""
    import struct
    with open(path, "rb") as f:
        data = f.read()
    magic, ver, total = struct.unpack_from("<III", data, 0)
    jlen, jtyp = struct.unpack_from("<II", data, 12)
    js = json.loads(data[20:20 + jlen])
    rest = data[20 + jlen:]
    n = 0
    for node in js.get("nodes", []):
        if node.get("name") in hidden:
            node.setdefault("extensions", {})["KHR_node_visibility"] = {"visible": False}
            n += 1
    if n:
        used = js.setdefault("extensionsUsed", [])
        if "KHR_node_visibility" not in used:
            used.append("KHR_node_visibility")
    jb = json.dumps(js, separators=(",", ":")).encode("utf-8")
    jb += b" " * ((4 - len(jb) % 4) % 4)
    out = struct.pack("<III", magic, ver, 12 + 8 + len(jb) + len(rest)) + struct.pack("<II", len(jb), jtyp) + jb + rest
    with open(path, "wb") as f:
        f.write(out)
    return n


def main():
    opts = parse_args()
    os.makedirs(BL.BUILD_DIR, exist_ok=True)
    lib.init_mpfb(verify_packs=True)
    cred_path = os.path.join(BL.BUILD_DIR, "credits.json")
    allc = []
    if os.path.isfile(cred_path):
        try:
            allc = [c for c in json.load(open(cred_path)) if c.get("variant") not in opts["variants"]]
        except Exception:
            allc = []
    results = {}
    for v in opts["variants"]:
        cr = []
        try:
            results[v] = build_variant(v, opts, cr)
        except Exception:
            traceback.print_exc()
            results[v] = {"error": traceback.format_exc()}
            with open(os.path.join(BL.BUILD_DIR, f"build_v{v}.log"), "w") as fh:
                fh.write("\n".join(BL.LOG) + "\n" + traceback.format_exc())
        allc.extend(cr)
    allc.append({"asset": "Fabric004 (weave normal / hood fabric)", "path": "ambientcg_Fabric004",
                 "author": "ambientCG (Lennart Demes)", "license": "CC0", "variant": "all"})
    allc.append({"asset": "MPFB2 / MakeHuman base mesh + game_engine weights", "path": "mpfb",
                 "author": "MakeHuman Community (Data Collection AB)", "license": "CC0 (assets)", "variant": "all"})
    # dedupe
    seen = set()
    ded = []
    for c in allc:
        key = (c["path"], str(c["variant"]))
        if key not in seen:
            seen.add(key)
            ded.append(c)
    with open(cred_path, "w") as fh:
        json.dump(ded, fh, indent=1)
    print("[OPS] RESULTS", json.dumps({k: (r.get("operator_base_tris"), r.get("n_materials"), r.get("error", "")[:200])
                                      for k, r in results.items()}))


if __name__ == "__main__":
    main()
