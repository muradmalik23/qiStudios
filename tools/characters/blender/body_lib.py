"""Operator body pipeline library (mesh worker). Runs inside Blender 4.2 (bpy).

Pipeline per variant:
  MPFB2 human (+CC0 clothes) -> pose MPFB game_engine rig so every joint lands on the matching UAL joint
  (T-pose, UAL proportions) -> bake -> remap vertex groups to UAL DEF-* names -> skin to the imported UAL `Rig`
  (armature untouched; uniform object scale only) -> cull hidden body, decimate -> atlas materials -> gear hook
  -> join `Operator_Base` -> export GLB.
"""
from __future__ import annotations

import json
import math
import os
import sys
from typing import Any, Dict, List, Optional, Sequence, Tuple

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

REPO = r"C:\Users\Murad\Documents\Projects\qiStudios"
sys.path.insert(0, os.path.join(REPO, ".tools", "blender_scripts"))
import build_remaster_humans_common as lib  # noqa: E402

MPFB_DATA = os.path.join(REPO, ".tools", "cc0_cache", "humans", "mpfb_data")
UAL_GLTF = os.path.join(REPO, "assets", "models", "characters", "ual", "AnimationLibrary_Godot_Standard.gltf")
OUT_DIR = os.path.join(REPO, "assets", "models", "characters")
TEX_DIR = os.path.join(OUT_DIR, "tex", "body")
BUILD_DIR = os.path.join(REPO, "build", "characters")

LOG: List[str] = []


def log(*a: Any) -> None:
    s = " ".join(str(x) for x in a)
    LOG.append(s)
    print("[OPS]", s, flush=True)


# ---------------------------------------------------------------------------
# Bone mapping MPFB game_engine -> UAL
# ---------------------------------------------------------------------------
def _side_map() -> Dict[str, str]:
    m = {
        "Root": "root", "pelvis": "DEF-hips", "spine_01": "DEF-spine.001", "spine_02": "DEF-spine.002",
        "spine_03": "DEF-spine.003", "neck_01": "DEF-neck", "head": "DEF-head",
    }
    for s, S in (("l", "L"), ("r", "R")):
        m[f"clavicle_{s}"] = f"DEF-shoulder.{S}"
        m[f"upperarm_{s}"] = f"DEF-upper_arm.{S}"
        m[f"lowerarm_{s}"] = f"DEF-forearm.{S}"
        m[f"hand_{s}"] = f"DEF-hand.{S}"
        for f_m, f_u in (("index", "f_index"), ("middle", "f_middle"), ("ring", "f_ring"), ("pinky", "f_pinky"),
                         ("thumb", "thumb")):
            for k in (1, 2, 3):
                m[f"{f_m}_0{k}_{s}"] = f"DEF-{f_u}.0{k}.{S}"
        m[f"thigh_{s}"] = f"DEF-thigh.{S}"
        m[f"calf_{s}"] = f"DEF-shin.{S}"
        m[f"foot_{s}"] = f"DEF-foot.{S}"
        m[f"ball_{s}"] = f"DEF-toe.{S}"
    return m


MPFB2UAL = _side_map()


# ---------------------------------------------------------------------------
# MakeHuman file helpers
# ---------------------------------------------------------------------------
def parse_kv_file(path: str) -> Dict[str, str]:
    out: Dict[str, str] = {}
    with open(path, "r", encoding="utf-8", errors="ignore") as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#"):
                if line.lower().startswith("# author") or line.lower().startswith("# license"):
                    k, _, v = line[1:].strip().partition(" ")
                    out.setdefault(k.lower(), v.strip())
                continue
            k, _, v = line.partition(" ")
            if k in ("verts", "weights", "delete_verts"):
                break
            out.setdefault(k, v.strip())
    return out


def mhclo_material_info(mhclo_rel: str) -> Dict[str, Any]:
    p = os.path.join(MPFB_DATA, mhclo_rel)
    kv = parse_kv_file(p)
    d = os.path.dirname(p)
    mat = kv.get("material")
    info = {"mhclo": p, "name": kv.get("name", os.path.basename(p)), "author": kv.get("author", ""),
            "license": kv.get("license", "CC0")}
    if mat:
        mp = os.path.join(d, mat)
        info.update(mhmat_textures(mp))
    return info


def mhmat_textures(mhmat_path: str) -> Dict[str, Any]:
    kv = parse_kv_file(mhmat_path)
    d = os.path.dirname(mhmat_path)
    out: Dict[str, Any] = {"mhmat": mhmat_path}
    for k_src, k_dst in (("diffuseTexture", "diffuse"), ("normalmapTexture", "normal"), ("aomapTexture", "ao"),
                         ("transparencymapTexture", "alpha"), ("bumpmapTexture", "bump")):
        if k_src in kv:
            t = kv[k_src]
            cands = [os.path.join(d, t), os.path.join(MPFB_DATA, t), os.path.join(d, os.path.basename(t))]
            for c in cands:
                if os.path.isfile(c):
                    out[k_dst] = c
                    break
    if "diffuseColor" in kv:
        try:
            out["diffuseColor"] = tuple(float(x) for x in kv["diffuseColor"].split()[:3])
        except Exception:
            pass
    return out


def author_from_path(rel: str, kv_author: str) -> str:
    if kv_author:
        return kv_author
    base = rel.replace("\\", "/").split("/")[1]
    pref = base.split("_")[0]
    known = {"culturalibre": "culturalibre", "cortu": "Cortu", "toigo": "Toigo", "elvs": "Elvs",
             "mindfront": "Mindfront", "bobby": "Bobby", "joepal": "Joepal"}
    return known.get(pref, "MakeHuman Community (Data Collection AB / Joel Palmius / Jonas Hauquier)")


# ---------------------------------------------------------------------------
# Scene helpers
# ---------------------------------------------------------------------------
def deselect_all() -> None:
    bpy.context.view_layer.update()
    for o in bpy.context.scene.objects:
        if o is not None:
            o.select_set(False)


def activate(obj: Any) -> None:
    deselect_all()
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def tri_count(obj: Any) -> int:
    return sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)


def import_ual() -> Any:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=UAL_GLTF)
    new = [o for o in bpy.data.objects if o not in before]
    rig = None
    for o in new:
        if o.type == "ARMATURE":
            rig = o
    for o in new:
        if o.type == "MESH":
            if o.name.startswith("Mannequin"):
                o.name = "UAL_Mannequin"
                o.hide_render = True
                o.hide_viewport = True
            else:
                bpy.data.objects.remove(o, do_unlink=True)
    rig.name = "Rig"
    rig.data.name = "Rig"
    if rig.animation_data:
        rig.animation_data.action = None
        for t in list(rig.animation_data.nla_tracks):
            rig.animation_data.nla_tracks.remove(t)
    for pb in rig.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.rotation_euler = (0, 0, 0)
        pb.scale = (1, 1, 1)
    bpy.context.view_layer.update()
    log("UAL rig imported:", rig.name, len(rig.data.bones), "bones; actions:", len(bpy.data.actions))
    return rig


def ual_joints(rig: Any) -> Dict[str, Tuple[Vector, Vector]]:
    mw = rig.matrix_world
    return {b.name: (mw @ b.head_local, mw @ b.tail_local) for b in rig.data.bones}


# ---------------------------------------------------------------------------
# Fit MPFB human onto the UAL skeleton
# ---------------------------------------------------------------------------
def _min_rot(a: Vector, b: Vector) -> Matrix:
    a = a.normalized()
    b = b.normalized()
    return a.rotation_difference(b).to_matrix()


def _frame(primary: Vector, secondary: Vector) -> Matrix:
    p = primary.normalized()
    s = (secondary - p * secondary.dot(p)).normalized()
    t = p.cross(s)
    m = Matrix((p, s, t)).transposed()  # columns
    return m


def _frame_rot(pm: Vector, sm: Vector, pt: Vector, st: Vector) -> Matrix:
    Fm = _frame(pm, sm)
    Ft = _frame(pt, st)
    return Ft @ Fm.transposed()


def _twist_angle(R: Matrix, axis: Vector) -> float:
    q = R.to_quaternion()
    a = axis.normalized()
    v = Vector((q.x, q.y, q.z))
    return 2.0 * math.atan2(v.dot(a), q.w)


def fit_human_to_ual(h: Dict[str, Any], ual: Dict[str, Tuple[Vector, Vector]]) -> Dict[str, Any]:
    """Pose the MPFB rig (unparented bones) so the body lands on the UAL joints. Returns diagnostics."""
    mrig = h["rig"]
    activate(mrig)
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in mrig.data.edit_bones:
        eb.use_connect = False
    for eb in mrig.data.edit_bones:
        eb.parent = None
    bpy.ops.object.mode_set(mode="OBJECT")
    B = mrig.data.bones
    mw = mrig.matrix_world

    def H(n: str) -> Vector:
        return mw @ B[n].head_local

    def T_(n: str) -> Vector:
        return mw @ B[n].tail_local

    U = {k: (v[0].copy(), v[1].copy()) for k, v in ual.items()}
    zsM = (H("upperarm_l").z + H("upperarm_r").z) * 0.5
    zsU = U["DEF-upper_arm.L"][0].z
    s = zsU / zsM

    def S(p: Vector) -> Vector:
        return p * s

    zhM = s * (H("thigh_l").z + H("thigh_r").z) * 0.5
    zhU = U["DEF-thigh.L"][0].z
    zsMs = s * zsM
    k = (zsU - zhU) / (zsMs - zhM)
    dy_h = U["DEF-thigh.L"][0].y - s * H("thigh_l").y
    dy_s = U["DEF-upper_arm.L"][0].y - s * H("upperarm_l").y

    def trunk(p: Vector) -> Vector:
        if p.z <= zsMs:
            z = zhU + (p.z - zhM) * k
            t = min(1.0, max(0.0, (p.z - zhM) / (zsMs - zhM)))
        else:
            z = zsU + (p.z - zsMs)
            t = 1.0
        return Vector((p.x, p.y + dy_h + (dy_s - dy_h) * t, z))

    lat = {"l": s * H("thigh_l").x - U["DEF-thigh.L"][0].x, "r": s * H("thigh_r").x - U["DEF-thigh.R"][0].x}
    diag = {"scale": s, "trunk_k": k, "dy_hip": dy_h, "dy_sh": dy_s, "leg_lat": lat}

    poses: Dict[str, Tuple[Vector, Matrix, float]] = {}  # bone -> (head_t, R, sy)

    def put(bm: str, head_t: Vector, R: Matrix, vec_m: Optional[Vector] = None, vec_t: Optional[Vector] = None,
            rigid: bool = False) -> None:
        sy = 1.0
        if not rigid and vec_m is not None and vec_t is not None and vec_m.length > 1e-6:
            sy = vec_t.length / vec_m.length
        poses[bm] = (head_t, R, sy)

    I3 = Matrix.Identity(3)
    # trunk
    for bm in ("pelvis", "spine_01", "spine_02", "spine_03"):
        hm, tm = S(H(bm)), S(T_(bm))
        ht, tt = trunk(hm), trunk(tm)
        put(bm, ht, _min_rot(tm - hm, tt - ht), tm - hm, tt - ht)
    hm, tm = S(H("neck_01")), S(H("head"))
    put("neck_01", trunk(hm), I3, rigid=True)
    put("head", trunk(S(H("head"))), I3, rigid=True)
    put("Root", Vector((0, 0, 0)), I3, rigid=True)

    for s_m, S_u in (("l", "L"), ("r", "R")):
        # clavicle: keep its own head (trunk-mapped), tip lands on UAL shoulder joint
        ch = trunk(S(H(f"clavicle_{s_m}")))
        vec_m = S(H(f"upperarm_{s_m}")) - S(H(f"clavicle_{s_m}"))
        vec_t = U[f"DEF-upper_arm.{S_u}"][0] - ch
        put(f"clavicle_{s_m}", ch, _min_rot(vec_m, vec_t), vec_m, vec_t)
        # arm
        ua_m = S(H(f"lowerarm_{s_m}")) - S(H(f"upperarm_{s_m}"))
        ua_t = U[f"DEF-forearm.{S_u}"][0] - U[f"DEF-upper_arm.{S_u}"][0]
        R_ua = _min_rot(ua_m, ua_t)
        fa_m = S(H(f"hand_{s_m}")) - S(H(f"lowerarm_{s_m}"))
        fa_t = U[f"DEF-hand.{S_u}"][0] - U[f"DEF-forearm.{S_u}"][0]
        R_fa = _min_rot(fa_m, fa_t)
        hp_m = S(H(f"middle_01_{s_m}")) - S(H(f"hand_{s_m}"))
        hs_m = S(H(f"index_01_{s_m}")) - S(H(f"pinky_01_{s_m}"))
        hp_t = U[f"DEF-f_middle.01.{S_u}"][0] - U[f"DEF-hand.{S_u}"][0]
        hs_t = U[f"DEF-f_index.01.{S_u}"][0] - U[f"DEF-f_pinky.01.{S_u}"][0]
        R_h = _frame_rot(hp_m, hs_m, hp_t, hs_t)
        tw = _twist_angle(R_fa.transposed() @ R_h, fa_m)
        R_fa2 = R_fa @ Matrix.Rotation(tw * 0.5, 3, fa_m.normalized())
        diag[f"wrist_twist_{s_m}_deg"] = math.degrees(tw)
        put(f"upperarm_{s_m}", U[f"DEF-upper_arm.{S_u}"][0], R_ua, ua_m, ua_t)
        put(f"lowerarm_{s_m}", U[f"DEF-forearm.{S_u}"][0], R_fa2, fa_m, fa_t)
        hand_scale = hp_t.length / hp_m.length
        diag[f"hand_len_ratio_{s_m}"] = hand_scale
        put(f"hand_{s_m}", U[f"DEF-hand.{S_u}"][0], R_h, rigid=True)
        for f_m, f_u in (("index", "f_index"), ("middle", "f_middle"), ("ring", "f_ring"), ("pinky", "f_pinky"),
                         ("thumb", "thumb")):
            for kk in (1, 2, 3):
                bm = f"{f_m}_0{kk}_{s_m}"
                bu = f"DEF-{f_u}.0{kk}.{S_u}"
                vm = S(T_(bm)) - S(H(bm))
                vt = U[bu][1] - U[bu][0]
                R_f = _min_rot(R_h @ vm, vt) @ R_h
                put(bm, U[bu][0], R_f, vm, vt)
        # leg (keep MPFB hip width: lateral offset)
        off = Vector((lat[s_m], 0.0, 0.0))
        th_m = S(H(f"calf_{s_m}")) - S(H(f"thigh_{s_m}"))
        th_t = U[f"DEF-shin.{S_u}"][0] - U[f"DEF-thigh.{S_u}"][0]
        put(f"thigh_{s_m}", U[f"DEF-thigh.{S_u}"][0] + off, _min_rot(th_m, th_t), th_m, th_t)
        sh_m = S(H(f"foot_{s_m}")) - S(H(f"calf_{s_m}"))
        sh_t = U[f"DEF-foot.{S_u}"][0] - U[f"DEF-shin.{S_u}"][0]
        put(f"calf_{s_m}", U[f"DEF-shin.{S_u}"][0] + off, _min_rot(sh_m, sh_t), sh_m, sh_t)
        ft_m = S(H(f"ball_{s_m}")) - S(H(f"foot_{s_m}"))
        ft_t = U[f"DEF-toe.{S_u}"][0] - U[f"DEF-foot.{S_u}"][0]
        R_ft = _frame_rot(ft_m, Vector((1, 0, 0)), ft_t, Vector((1, 0, 0)))
        put(f"foot_{s_m}", U[f"DEF-foot.{S_u}"][0] + off, R_ft, rigid=True)
        diag[f"foot_len_ratio_{s_m}"] = ft_t.length / ft_m.length
        bl_m = S(T_(f"ball_{s_m}")) - S(H(f"ball_{s_m}"))
        bl_t = U[f"DEF-toe.{S_u}"][1] - U[f"DEF-toe.{S_u}"][0]
        put(f"ball_{s_m}", U[f"DEF-toe.{S_u}"][0] + off, _min_rot(R_ft @ bl_m, bl_t) @ R_ft, rigid=True)
        diag[f"upperarm_ratio_{s_m}"] = ua_t.length / ua_m.length
        diag[f"forearm_ratio_{s_m}"] = fa_t.length / fa_m.length
        diag[f"thigh_ratio_{s_m}"] = th_t.length / th_m.length
        diag[f"shin_ratio_{s_m}"] = sh_t.length / sh_m.length

    # apply as matrix_basis on unparented bones
    for pb in mrig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        if pb.name not in poses:
            # unknown bone (twist etc.) -> follow nothing; leave at rest scaled
            continue
        head_t, R, sy = poses[pb.name]
        Mr = B[pb.name].matrix_local
        Mr_rot = Mr.to_3x3()
        rot = R @ Mr_rot
        Sm = Matrix.Diagonal((s, s * sy, s))
        M3 = rot @ Sm
        Mp = M3.to_4x4()
        Mp.translation = mw.inverted() @ head_t
        pb.matrix_basis = Mr.inverted() @ Mp
    bpy.context.view_layer.update()
    for kk, vv in diag.items():
        log(f"  fit {kk} = {vv}")
    return diag


# ---------------------------------------------------------------------------
# Bake evaluated meshes (pose + masks + shape keys + subdiv) into static meshes
# ---------------------------------------------------------------------------
def bake_object(obj: Any, name: str) -> Any:
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
    me.name = name + "_mesh"
    new = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(new)
    new.matrix_world = obj.matrix_world.copy()
    # vertex group names
    if len(new.vertex_groups) == 0 and len(obj.vertex_groups) > 0:
        for g in obj.vertex_groups:
            new.vertex_groups.new(name=g.name)
    for m in obj.data.materials:
        pass
    return new


def apply_transform(obj: Any) -> None:
    activate(obj)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


# ---------------------------------------------------------------------------
# Weights
# ---------------------------------------------------------------------------
def remap_weights_to_ual(obj: Any, ual_bones: Sequence[str], max_infl: int = 4) -> Dict[str, Any]:
    idx2name = {g.index: g.name for g in obj.vertex_groups}
    nv = len(obj.data.vertices)
    per_vert: List[Dict[str, float]] = []
    for v in obj.data.vertices:
        d: Dict[str, float] = {}
        for g in v.groups:
            n = idx2name.get(g.group)
            u = MPFB2UAL.get(n) if n else None
            if u and u != "root" and g.weight > 1e-5:
                d[u] = d.get(u, 0.0) + g.weight
        per_vert.append(d)
    # fill empties from nearest weighted vertex
    empties = [i for i, d in enumerate(per_vert) if not d]
    if empties and len(empties) < nv:
        kd = KDTree(nv - len(empties))
        cnt = 0
        for i, d in enumerate(per_vert):
            if d:
                kd.insert(obj.data.vertices[i].co, i)
                cnt += 1
        kd.balance()
        for i in empties:
            _, j, _ = kd.find(obj.data.vertices[i].co)
            per_vert[i] = dict(per_vert[j])
    elif empties:
        for i in empties:
            per_vert[i] = {"DEF-hips": 1.0}
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    groups = {n: obj.vertex_groups.new(name=n) for n in ual_bones if n != "root"}
    buckets: Dict[Tuple[str, float], List[int]] = {}
    for i, d in enumerate(per_vert):
        items = sorted(d.items(), key=lambda kv: -kv[1])[:max_infl]
        tot = sum(w for _, w in items)
        if tot <= 0:
            items, tot = [("DEF-hips", 1.0)], 1.0
        for n, w in items:
            groups[n].add([i], w / tot, "REPLACE")
    return {"empties": len(empties)}


def limit_normalize(obj: Any, limit: int = 4) -> None:
    activate(obj)
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_clean(group_select_mode="ALL", limit=0.01, keep_single=True)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=limit)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def transfer_weights(src: Any, dst: Any) -> None:
    """Copy skin weights from body onto a garment (nearest face interpolated) so cloth follows skin exactly."""
    for g in list(dst.vertex_groups):
        dst.vertex_groups.remove(g)
    for g in src.vertex_groups:
        dst.vertex_groups.new(name=g.name)
    mod = dst.modifiers.new("WT", "DATA_TRANSFER")
    mod.object = src
    mod.use_vert_data = True
    mod.data_types_verts = {"VGROUP_WEIGHTS"}
    mod.vert_mapping = "POLYINTERP_NEAREST"
    mod.layers_vgroup_select_src = "ALL"
    mod.layers_vgroup_select_dst = "NAME"
    activate(dst)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def bind_to_rig(obj: Any, rig: Any) -> None:
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    for m in list(obj.modifiers):
        if m.type == "ARMATURE":
            obj.modifiers.remove(m)
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    mod.use_vertex_groups = True


# ---------------------------------------------------------------------------
# Geometry ops
# ---------------------------------------------------------------------------
def delete_faces(obj: Any, face_mask: np.ndarray) -> int:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    dels = [f for f in bm.faces if face_mask[f.index]]
    if dels:
        bmesh.ops.delete(bm, geom=dels, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    return len(dels)


def keep_upper_shells(obj: Any, waist_z: float) -> int:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    seen = set()
    islands = []
    for f in bm.faces:
        if f.index in seen:
            continue
        st = [f]
        comp = []
        seen.add(f.index)
        while st:
            c = st.pop()
            comp.append(c.index)
            for e in c.edges:
                for nf in e.link_faces:
                    if nf.index not in seen:
                        seen.add(nf.index)
                        st.append(nf)
        islands.append(comp)
    bm.free()
    mask = np.zeros(len(obj.data.polygons), dtype=bool)
    for comp in islands:
        zs = np.array([obj.data.polygons[i].center.z for i in comp])
        if (zs > waist_z + 0.15).mean() > 0.2:
            # one-piece suit spanning torso and legs: cut faces below the waist
            mask[np.array(comp)[zs < waist_z]] = True
        elif zs.mean() < waist_z:
            mask[comp] = True
    log(f"  {obj.name}: {len(islands)} shells, dropping {int(mask.sum())} lower faces")
    return delete_faces(obj, mask)


def bvh_of(objs: Sequence[Any]) -> BVHTree:
    verts: List[Vector] = []
    polys: List[List[int]] = []
    for o in objs:
        mw = o.matrix_world
        base = len(verts)
        verts.extend(mw @ v.co for v in o.data.vertices)
        polys.extend([base + i for i in p.vertices] for p in o.data.polygons)
    return BVHTree.FromPolygons(verts, polys, all_triangles=False, epsilon=0.0)


def tuck_under(inner: Any, outer: Any, gap: float = 0.005, reach: float = 0.03) -> int:
    """Move vertices of `inner` that lie outside / too close to `outer` inward along their normal."""
    bvh = bvh_of([outer])
    mw = inner.matrix_world
    mwi = mw.inverted()
    nm = mw.to_3x3().inverted().transposed()
    moved = 0
    for v in inner.data.vertices:
        p = mw @ v.co
        n = (nm @ v.normal).normalized()
        start = p - n * reach
        hit = bvh.ray_cast(start, n, reach * 2.0)
        if hit[0] is None:
            continue
        # only treat as covering if the outer surface faces the same way
        if hit[1] is not None and hit[1].dot(n) < 0.3:
            continue
        s = hit[3] - reach  # signed distance of outer surface from p along n
        if s < gap:
            v.co = mwi @ (p + n * (s - gap))
            moved += 1
    # second pass: nearest-point test (catches verts near the outer garment's hem/edges)
    for v in inner.data.vertices:
        p = mw @ v.co
        q, qn, _i, d = bvh.find_nearest(p, reach)
        if q is None:
            continue
        qn = qn.normalized()
        dp = p - q
        h = dp.dot(qn)  # >0: outside the outer surface
        lateral = (dp - qn * h).length
        if h > -gap and lateral < 0.006:
            v.co = mwi @ (p - qn * (h + gap))
            moved += 1
    log(f"  tuck {inner.name} under {outer.name}: moved {moved} verts")
    return moved


def hug_under(inner: Any, outer: Any, body: Any, gap: float = 0.006, band: float = 0.02) -> int:
    """Shrink-wrap the part of `inner` that lies above the hem of `outer` onto the body
    (e.g. trouser waistband under a sweater), blending over `band` metres below the hem."""
    omw = outer.matrix_world
    zmin = min((omw @ v.co).z for v in outer.data.vertices)
    bvh = bvh_of([body])
    mw = inner.matrix_world
    mwi = mw.inverted()
    z1 = zmin - 0.012
    z0 = z1 - band
    n = 0
    for v in inner.data.vertices:
        p = mw @ v.co
        if p.z <= z0:
            continue
        q, qn, _i, d = bvh.find_nearest(p, 0.10)
        if q is None:
            continue
        tgt = q + qn.normalized() * gap
        # only pull inward (never push the garment outward)
        if (p - q).dot(qn) <= gap:
            continue
        w = 1.0 if p.z >= z1 else (p.z - z0) / (z1 - z0)
        v.co = mwi @ p.lerp(tgt, w)
        n += 1
    log(f"  hug {inner.name} under {outer.name} (hem z {zmin:.3f}): {n} verts")
    return n


def cull_by_bones(obj: Any, prefixes: Sequence[str], thr: float = 0.6) -> int:
    """Delete faces whose verts are all dominated (summed weight > thr) by bones matching prefixes."""
    gidx = {g.index for g in obj.vertex_groups if any(g.name.startswith(p) for p in prefixes)}
    if not gidx:
        return 0
    dom = np.zeros(len(obj.data.vertices), dtype=bool)
    for v in obj.data.vertices:
        s = sum(ge.weight for ge in v.groups if ge.group in gidx)
        dom[v.index] = s > thr
    fmask = np.array([all(dom[i] for i in p.vertices) for p in obj.data.polygons], dtype=bool)
    n = delete_faces(obj, fmask)
    log(f"  culled {n} faces of {obj.name} under {prefixes}")
    return n


def cull_covered(body: Any, covers: Sequence[Any], max_dist: float = 0.05) -> int:
    """Delete body faces fully hidden under garments (ray along normal hits a garment)."""
    if not covers:
        return 0
    bvh = bvh_of(covers)
    mw = body.matrix_world
    nm = mw.to_3x3().inverted().transposed()
    covered = np.zeros(len(body.data.vertices), dtype=bool)
    for v in body.data.vertices:
        p = mw @ v.co
        n = (nm @ v.normal).normalized()
        hit = bvh.ray_cast(p - n * 0.002, n, max_dist)
        if hit[0] is not None:
            # also require coverage slightly off-normal (avoid edges)
            covered[v.index] = True
    # erode: a vertex counts only if all its neighbours are covered too (keep 1 ring under garment edges)
    me = body.data
    edges = np.array([e.vertices[:] for e in me.edges], dtype=np.int64)
    cov2 = covered.copy()
    if len(edges):
        bad = ~covered
        nb_bad = np.zeros_like(covered)
        nb_bad[edges[:, 0]] |= bad[edges[:, 1]]
        nb_bad[edges[:, 1]] |= bad[edges[:, 0]]
        cov2 = covered & ~nb_bad
    fmask = np.array([all(cov2[i] for i in p.vertices) for p in me.polygons], dtype=bool)
    n = delete_faces(body, fmask)
    log(f"  culled {n} covered body faces")
    return n


def decimate_to(obj: Any, target_tris: int, protect_group: Optional[str] = None) -> None:
    t0 = tri_count(obj)
    if t0 <= target_tris:
        return
    ratio = max(0.05, target_tris / float(t0))
    mod = obj.modifiers.new("Dec", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = False
    if protect_group and protect_group in obj.vertex_groups:
        mod.vertex_group = protect_group
        mod.invert_vertex_group = True
        mod.vertex_group_factor = 0.85
    activate(obj)
    # Armature modifier (if any) must not be applied: move decimate first
    while obj.modifiers.find(mod.name) > 0:
        bpy.ops.object.modifier_move_up(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    log(f"  decimated {obj.name}: {t0} -> {tri_count(obj)} tris")


def make_group_by_z(obj: Any, name: str, z0: float, z1: float, band: bool = False) -> None:
    g = obj.vertex_groups.new(name=name)
    mw = obj.matrix_world
    for v in obj.data.vertices:
        z = (mw @ v.co).z
        if band:
            w = 1.0 if z0 <= z <= z1 else 0.0
        else:
            w = min(1.0, max(0.0, (z - z0) / (z1 - z0)))
        if w > 0:
            g.add([v.index], w, "REPLACE")


def shade_smooth(obj: Any) -> None:
    for p in obj.data.polygons:
        p.use_smooth = True


def mesh_bounds(objs: Sequence[Any]) -> Tuple[Vector, Vector]:
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        mw = o.matrix_world
        for v in me.vertices:
            p = mw @ v.co
            mn = Vector((min(mn.x, p.x), min(mn.y, p.y), min(mn.z, p.z)))
            mx = Vector((max(mx.x, p.x), max(mx.y, p.y), max(mx.z, p.z)))
        ev.to_mesh_clear()
    return mn, mx
