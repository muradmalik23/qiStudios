"""Accent piping ribbons, hood and sockets for operator bodies (mesh worker). Runs in Blender 4.2."""
from __future__ import annotations

import math
from typing import Any, Dict, List, Optional, Sequence, Tuple

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import body_lib as BL


def _ribbon_mesh(name: str, pts: Sequence[Vector], nrms: Sequence[Vector], width: float, offset: float,
                 closed: bool = False) -> Optional[Any]:
    n = len(pts)
    if n < 2:
        return None
    verts: List[Vector] = []
    uvs: List[Tuple[float, float]] = []
    for i in range(n):
        if closed:
            a, b = pts[(i - 1) % n], pts[(i + 1) % n]
        else:
            a, b = pts[max(0, i - 1)], pts[min(n - 1, i + 1)]
        t = (b - a)
        if t.length < 1e-6:
            t = Vector((1, 0, 0))
        t.normalize()
        nn = nrms[i].normalized()
        side = t.cross(nn)
        if side.length < 1e-6:
            side = Vector((0, 0, 1))
        side.normalize()
        p = pts[i] + nn * offset
        verts.append(p - side * width * 0.5)
        verts.append(p + side * width * 0.5)
    faces = []
    m = n if closed else n - 1
    for i in range(m):
        j = (i + 1) % n
        faces.append((2 * i, 2 * j, 2 * j + 1, 2 * i + 1))
    me = bpy.data.meshes.new(name + "_mesh")
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    uvl = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            uvl.data[li].uv = (0.5 + 0.4 * (vi % 2), 0.5)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    # orient faces outward (match normal)
    for poly in me.polygons:
        c = poly.center
        idx = poly.vertices[0] // 2
        if poly.normal.dot(nrms[idx]) < 0:
            poly.flip()
    me.update()
    return ob


def _resample(pts: List[Vector], nrms: List[Vector], step: float) -> Tuple[List[Vector], List[Vector]]:
    """Light smoothing of a polyline (removes jitter from raycasts)."""
    if len(pts) < 3:
        return pts, nrms
    out_p, out_n = [pts[0]], [nrms[0]]
    for i in range(1, len(pts) - 1):
        out_p.append((pts[i - 1] + pts[i] * 2 + pts[i + 1]) / 4.0)
        out_n.append((nrms[i - 1] + nrms[i] * 2 + nrms[i + 1]).normalized())
    out_p.append(pts[-1])
    out_n.append(nrms[-1])
    return out_p, out_n


def sleeve_top(host: Any, ual: Dict[str, Tuple[Vector, Vector]], side: str, width: float = 0.009) -> Optional[Any]:
    bvh = BL.bvh_of([host])
    sh = ual[f"DEF-upper_arm.{side}"][0]
    hd = ual[f"DEF-hand.{side}"][0]
    sgn = 1.0 if side == "L" else -1.0
    x0, x1 = sh.x - sgn * 0.02, hd.x - sgn * 0.035
    pts, nrms = [], []
    N = 40
    for i in range(N + 1):
        x = x0 + (x1 - x0) * i / N
        t = (x - sh.x) / (hd.x - sh.x)
        y = sh.y + (hd.y - sh.y) * t
        z = sh.z + (hd.z - sh.z) * t
        hit = bvh.ray_cast(Vector((x, y, z + 0.4)), Vector((0, 0, -1)), 0.6)
        if hit[0] is None or hit[0].z < z - 0.01:
            if pts:
                break
            continue
        pts.append(hit[0])
        nrms.append(hit[1])
    pts, nrms = _resample(pts, nrms, 0.01)
    return _ribbon_mesh(f"acc_sleeve_{side}", pts, nrms, width, 0.0022)


def pants_side(host: Any, ual: Dict[str, Tuple[Vector, Vector]], side: str, z_top: float, z_bot: float,
               width: float = 0.010) -> Optional[Any]:
    bvh = BL.bvh_of([host])
    sgn = 1.0 if side == "L" else -1.0
    th = ual[f"DEF-thigh.{side}"][0]
    ft = ual[f"DEF-foot.{side}"][0]
    pts, nrms = [], []
    N = 48
    for i in range(N + 1):
        z = z_top + (z_bot - z_top) * i / N
        t = (th.z - z) / (th.z - ft.z)
        y = th.y + (ft.y - th.y) * t
        xl = th.x + (ft.x - th.x) * t
        hit = bvh.ray_cast(Vector((xl + sgn * 0.45, y, z)), Vector((-sgn, 0, 0)), 0.45)
        if hit[0] is None:
            continue
        pts.append(hit[0])
        nrms.append(hit[1])
    pts, nrms = _resample(pts, nrms, 0.01)
    return _ribbon_mesh(f"acc_pants_{side}", pts, nrms, width, 0.0022)


def collar(host: Any, ual: Dict[str, Tuple[Vector, Vector]], width: float = 0.008) -> Optional[Any]:
    """Ring just below the neckline of the top garment (boundary loop near the neck)."""
    me = host.data
    mw = host.matrix_world
    neck = ual["DEF-neck"][0]
    bm = bmesh.new()
    bm.from_mesh(me)
    cand = []
    for e in bm.edges:
        if e.is_boundary:
            for v in e.verts:
                p = mw @ v.co
                if abs(p.x) < 0.13 and neck.z - 0.13 < p.z < neck.z + 0.06:
                    cand.append(v.index)
    bm.free()
    cand = sorted(set(cand))
    if len(cand) < 8:
        return None
    P = [mw @ me.vertices[i].co for i in cand]
    cy = sum(p.y for p in P) / len(P)
    ang = [math.atan2(p.x, p.y - cy) for p in P]
    order = np.argsort(ang)
    # bin into 48 angular sectors -> average (stable ring)
    bins: Dict[int, List[Vector]] = {}
    for k in order:
        b = int((ang[k] + math.pi) / (2 * math.pi) * 48) % 48
        bins.setdefault(b, []).append(P[k])
    bvh = BL.bvh_of([host])
    pts, nrms = [], []
    for b in sorted(bins):
        p = sum(bins[b], Vector()) / len(bins[b])
        p = p - Vector((0, 0, 0.009))
        loc, nrm, _, _ = bvh.find_nearest(p, 0.05)
        if loc is None:
            continue
        pts.append(loc)
        nrms.append(nrm)
    if len(pts) < 8:
        return None
    return _ribbon_mesh("acc_collar", pts, nrms, width, 0.0022, closed=True)


# ---------------------------------------------------------------------------
# Hood (v4): shell around head + neck with a face opening, built from the body head geometry
# ---------------------------------------------------------------------------
def make_hood(body: Any, hair: Optional[Any], ual: Dict[str, Tuple[Vector, Vector]], name: str = "hood") -> Any:
    neck = ual["DEF-neck"][0]
    head_h, head_t = ual["DEF-head"]
    me = body.data
    mw = body.matrix_world
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    z_cut = neck.z - 0.05
    keep_faces = [f for f in bm.faces if all((mw @ v.co).z > z_cut for v in f.verts)]
    # face opening: front faces between chin and brow
    hc = Vector((0.0, head_h.y, head_h.z + 0.05))
    out_faces = []
    for f in keep_faces:
        c = mw @ f.calc_center_median()
        d = c - hc
        front = d.y < -0.035
        if front and (head_h.z - 0.03) < c.z < (head_h.z + 0.115) and abs(c.x) < 0.075:
            continue
        out_faces.append(f)
    hb = bmesh.new()
    vmap = {}
    for f in out_faces:
        vs = []
        for v in f.verts:
            if v.index not in vmap:
                vmap[v.index] = hb.verts.new(mw @ v.co)
            vs.append(vmap[v.index])
        try:
            hb.faces.new(vs)
        except ValueError:
            pass
    bm.free()
    hb.normal_update()
    hbvh = BL.bvh_of([hair]) if hair is not None else None
    # offset outward: enclose hair, extra slack at the back/top (hood volume)
    new_co = {}
    for v in hb.verts:
        n = v.normal.normalized()
        off = 0.018
        if hbvh is not None:
            hit = hbvh.ray_cast(v.co + n * 0.001, n, 0.08)
            if hit[0] is not None:
                off = max(off, (hit[0] - v.co).length + 0.012)
        back = max(0.0, (v.co.y - head_h.y) / 0.1)
        top = max(0.0, (v.co.z - head_h.z) / 0.12)
        off += 0.012 * back + 0.006 * top
        nz = max(0.0, min(1.0, (neck.z + 0.04 - v.co.z) / 0.09))
        off += 0.018 * nz  # loose around the neck
        new_co[v] = v.co + n * off
    for v, c in new_co.items():
        v.co = c
    # relax
    for _ in range(4):
        acc = {}
        for v in hb.verts:
            nb = [e.other_vert(v).co for e in v.link_edges]
            if nb:
                acc[v] = v.co * 0.5 + (sum(nb, Vector()) / len(nb)) * 0.5
        for v, c in acc.items():
            v.co = c
    mesh = bpy.data.meshes.new(name + "_mesh")
    hb.to_mesh(mesh)
    hb.free()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    # cylindrical UVs
    uvl = mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            u = (math.atan2(co.x, co.y - head_h.y) / (2 * math.pi)) + 0.5
            v = (co.z - z_cut) / 0.35
            uvl.data[li].uv = (u, v)
    ntri = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    if ntri > 1500:
        dec = ob.modifiers.new("Dec", "DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = 1500.0 / ntri
    sol = ob.modifiers.new("Sol", "SOLIDIFY")
    sol.thickness = 0.005
    sol.offset = 1.0
    sol.use_rim = True
    BL.activate(ob)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)
    BL.shade_smooth(ob)
    return ob


# ---------------------------------------------------------------------------
# Sockets
# ---------------------------------------------------------------------------
def add_socket(rig: Any, name: str, bone: str, world_pos: Vector, coll: Any) -> Any:
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = "PLAIN_AXES"
    e.empty_display_size = 0.05
    coll.objects.link(e)
    e.parent = rig
    e.parent_type = "BONE"
    e.parent_bone = bone
    bpy.context.view_layer.update()
    e.matrix_world = Matrix.Translation(world_pos)
    return e
