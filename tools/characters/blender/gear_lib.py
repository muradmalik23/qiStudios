"""gear_lib.py - shared helpers for the BOILER DOWN tactical gear kit (Blender 4.2).

Body probing (BVH ray casts against the variant body + clothes), procedural mesh builders
(rounded boxes, sweeps, lofted grids), modifier application, UV helpers, skinning helpers.
Everything works in WORLD space of the rest pose; character faces -Y, +X = character left (.L).
"""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

V = Vector
ARM_BONES_PREFIX = ("DEF-upper_arm", "DEF-forearm", "DEF-hand", "DEF-f_", "DEF-thumb")


TRI_DEBUG = bool(os.environ.get("GEAR_TRI_DEBUG"))


def clamp(x, a, b):
    return a if x < a else (b if x > b else x)


def lerp(a, b, t):
    return a + (b - a) * t


def smoothstep(a, b, x):
    t = clamp((x - a) / (b - a), 0.0, 1.0) if b != a else 0.0
    return t * t * (3 - 2 * t)


# --------------------------------------------------------------------------------------------
# Body probe
# --------------------------------------------------------------------------------------------
class Probe:
    """Ray/nearest queries against body (+clothes) in rest pose, with per-face dominant bone."""

    def __init__(self, arm, body, clothes=(), weights_all=False):
        self.arm = arm
        self.body = body
        deps = bpy.context.evaluated_depsgraph_get()
        verts, polys, owners = [], [], []
        self.wverts, self.wpolys, self.wgroups = [], [], []  # body only (for weight transfer)
        for oi, ob in enumerate([body] + [c for c in clothes if c is not None and c.type == 'MESH']):
            eo = ob.evaluated_get(deps)
            me = eo.to_mesh()
            mw = eo.matrix_world.copy()
            names = {g.index: g.name for g in ob.vertex_groups}
            base = len(verts)
            vdom = []
            vw = []
            for v in me.vertices:
                verts.append(mw @ v.co)
                best, bw = None, -1.0
                ws = {}
                for g in v.groups:
                    n = names.get(g.group)
                    if n is None or g.weight <= 0.0:
                        continue
                    ws[n] = ws.get(n, 0.0) + g.weight
                    if g.weight > bw:
                        best, bw = n, g.weight
                vdom.append(best)
                vw.append(ws)
            for p in me.polygons:
                idx = [base + i for i in p.vertices]
                polys.append(idx)
                # dominant owner = most common dominant bone of its verts
                cnt = {}
                for i in p.vertices:
                    b = vdom[i]
                    cnt[b] = cnt.get(b, 0) + 1
                owners.append(max(cnt.items(), key=lambda kv: kv[1])[0])
            if oi == 0 or weights_all:
                # weight source: body only, or body + every skinned garment (real operator bodies are
                # split: body_v* is just the exposed skin, the torso/legs are covered by top/pants)
                wb = len(self.wverts)
                self.wverts += [verts[base + i] for i in range(len(me.vertices))]
                self.wpolys += [[wb + i for i in p.vertices] for p in me.polygons]
                self.wgroups += vw
            eo.to_mesh_clear()
        self.verts, self.polys, self.owners = verts, polys, owners
        self.bvh = BVHTree.FromPolygons(verts, polys)
        self.wbvh = BVHTree.FromPolygons(self.wverts, self.wpolys) if self.wpolys else self.bvh
        mw = arm.matrix_world
        self.bones = {b.name: (mw @ b.head_local, mw @ b.tail_local) for b in arm.data.bones}
        # quick global extents
        zs = [v.z for v in verts]
        self.zmin, self.zmax = min(zs), max(zs)

    # ---- bones
    def head(self, name):
        return self.bones[name][0].copy()

    def tail(self, name):
        return self.bones[name][1].copy()

    # ---- rays
    def cast_in(self, center, d, far=0.5, reject_arms=False, reject=None):
        """Distance from `center` along unit `d` to the OUTERMOST surface hit when casting from
        center+d*far back toward center. Returns None if nothing hit."""
        d = d.normalized()
        origin = center + d * far
        dist_left = far
        travelled = 0.0
        for _ in range(8):
            loc, nrm, idx, dist = self.bvh.ray_cast(origin, -d, dist_left)
            if loc is None:
                return None
            own = self.owners[idx]
            bad = False
            if reject_arms and own is not None and own.startswith(ARM_BONES_PREFIX):
                bad = True
            if reject and own in reject:
                bad = True
            if not bad:
                return (loc - center).dot(d)
            step = dist + 1e-4
            origin = origin - d * step
            dist_left -= step
            travelled += step
            if dist_left <= 0:
                return None
        return None

    def first_hit(self, origin, d, far=1.2, reject_arms=False, reject=None, only=None):
        """First surface hit along a ray (location, normal, owner) skipping rejected owners."""
        d = d.normalized()
        o = origin.copy()
        left = far
        for _ in range(10):
            loc, nrm, idx, dist = self.bvh.ray_cast(o, d, left)
            if loc is None:
                return None
            own = self.owners[idx]
            bad = False
            if reject_arms and own is not None and own.startswith(ARM_BONES_PREFIX):
                bad = True
            if reject and own in reject:
                bad = True
            if only is not None and own not in only:
                bad = True
            if not bad:
                return loc, nrm, own
            o = loc + d * 1e-4
            left -= dist + 1e-4
            if left <= 0:
                return None
        return None

    def cast_dir(self, origin, d, far=1.0):
        loc, nrm, idx, dist = self.bvh.ray_cast(origin, d.normalized(), far)
        return loc, nrm, idx, dist

    def nearest(self, p, far=1.0):
        return self.bvh.find_nearest(p, far)

    # ---- torso rings (theta=0 -> front(-Y), +90deg -> +X/left)
    @staticmethod
    def tdir(theta):
        return V((math.sin(theta), -math.cos(theta), 0.0))

    def torso_center(self, z):
        """Cross-section centre at height z (x from left/right extents, y from front/back)."""
        c0 = V((0.0, self.spine_y(z), z))
        f = self.cast_in(c0, V((0, -1, 0)), 0.5, reject_arms=True) or 0.12
        b = self.cast_in(c0, V((0, 1, 0)), 0.5, reject_arms=True) or 0.12
        return V((0.0, c0.y + (b - f) * 0.5, z))

    def spine_y(self, z):
        chain = ["DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck"]
        pts = []
        for n in chain:
            if n in self.bones:
                pts.append(self.bones[n][0])
        pts.append(self.bones["DEF-neck"][1])
        pts.sort(key=lambda p: p.z)
        if z <= pts[0].z:
            return pts[0].y
        for a, b in zip(pts, pts[1:]):
            if a.z <= z <= b.z:
                t = (z - a.z) / max(1e-6, b.z - a.z)
                return lerp(a.y, b.y, t)
        return pts[-1].y

    def ring(self, z, n=48, center=None, reject_arms=True, far=0.5):
        c = center if center is not None else self.torso_center(z)
        rs = []
        for i in range(n):
            th = 2 * math.pi * i / n
            rs.append(self.cast_in(c, self.tdir(th), far, reject_arms=reject_arms))
        # fill gaps by circular interpolation
        good = [i for i, r in enumerate(rs) if r is not None]
        if not good:
            return c, [0.12] * n
        out = list(rs)
        for i in range(n):
            if out[i] is None:
                # nearest good on both sides
                for k in range(1, n):
                    a = rs[(i - k) % n]
                    if a is not None:
                        ka = k
                        break
                for k in range(1, n):
                    b = rs[(i + k) % n]
                    if b is not None:
                        kb = k
                        break
                out[i] = lerp(a, b, ka / (ka + kb))
        return c, out


def ring_sample(rs, theta):
    n = len(rs)
    t = (theta % (2 * math.pi)) / (2 * math.pi) * n
    i0 = int(math.floor(t)) % n
    f = t - math.floor(t)
    return lerp(rs[i0], rs[(i0 + 1) % n], f)


def smooth_ring(rs, it=2):
    n = len(rs)
    for _ in range(it):
        rs = [(rs[(i - 1) % n] + 2 * rs[i] + rs[(i + 1) % n]) * 0.25 for i in range(n)]
    return rs


# --------------------------------------------------------------------------------------------
# Head measurement -> egg-shaped ellipsoid enclosing head (+hair)
# --------------------------------------------------------------------------------------------
class HeadFit:
    def __init__(self, probe):
        self.p = probe
        hb, ht = probe.head("DEF-head"), probe.tail("DEF-head")
        x0, y0 = hb.x, hb.y
        # top of head: cast down from above
        top = None
        for dy in (0.0, 0.02, -0.02, 0.04):
            loc, n, i, d = probe.cast_dir(V((x0, y0 + dy, probe.zmax + 0.3)), V((0, 0, -1)), 1.0)
            if loc is not None:
                top = max(top or -1, loc.z)
        if top is None:
            top = ht.z + 0.17
        self.top = top
        # head height ~ 0.235 m for adults; centre of the cranium sphere ~ 0.105 below top
        zc = top - 0.105
        c = V((x0, y0, zc))
        f = probe.cast_in(c, V((0, -1, 0)), 0.4) or 0.10
        b = probe.cast_in(c, V((0, 1, 0)), 0.4) or 0.10
        l = probe.cast_in(c, V((1, 0, 0)), 0.4) or 0.08
        r = probe.cast_in(c, V((-1, 0, 0)), 0.4) or 0.08
        c = V((x0 + (l - r) * 0.5, y0 + (b - f) * 0.5, zc))
        self.c = c
        self.ax = (l + r) * 0.5
        self.ay = (f + b) * 0.5
        self.az = top - zc
        # egg asymmetry: back usually larger; keep symmetric about c after re-centre
        # enclose probe samples in upper region (hair, ears) -> scale factor
        k = 1.0
        self.samples = {}
        for ie in range(-2, 9):
            e = math.radians(ie * 10)
            for ia in range(0, 36):
                a = math.radians(ia * 10)
                d = self.dir(a, e)
                rr = probe.cast_in(c, d, 0.35)
                if rr is None:
                    continue
                self.samples[(ia, ie)] = rr
                if e > math.radians(-5):
                    k = max(k, rr / self.ell(d))
        self.k = k
        # face front: nose tip distance at eye/nose height
        self.face_front = {}
        for ie in range(-8, 3):
            e = math.radians(ie * 5)
            best = 0.0
            for ia in range(-6, 7):
                a = math.radians(ia * 5)
                rr = probe.cast_in(c, self.dir(a, e), 0.35)
                if rr:
                    best = max(best, rr / self.ell(self.dir(a, e)))
            self.face_front[ie] = best
        # ear side position
        self.ear_l = c + V((self.ax * k, 0, -0.035))
        self.ear_r = c + V((-self.ax * k, 0, -0.035))

    @staticmethod
    def dir(az, el):
        """az: 0 = front (-Y), +90deg = left (+X). el: elevation."""
        ce = math.cos(el)
        return V((math.sin(az) * ce, -math.cos(az) * ce, math.sin(el)))

    def ell(self, d):
        d = d.normalized()
        q = (d.x / self.ax) ** 2 + (d.y / self.ay) ** 2 + (d.z / self.az) ** 2
        return 1.0 / math.sqrt(q)

    def shell_r(self, d, extra=0.0, scale=1.0):
        return self.ell(d) * self.k * scale + extra

    def point(self, az, el, extra=0.0, scale=1.0):
        d = self.dir(az, el)
        return self.c + d * self.shell_r(d, extra, scale)

    def face_r(self, az, el, clearance):
        """Radius needed to clear the face (probe) in a front direction."""
        d = self.dir(az, el)
        rr = self.p.cast_in(self.c, d, 0.35)
        return max(self.ell(d) * self.k, (rr or 0.0)) + clearance


# --------------------------------------------------------------------------------------------
# Mesh building
# --------------------------------------------------------------------------------------------
def new_obj(name, coll, me=None):
    if me is None:
        me = bpy.data.meshes.new(name)
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    return ob


def obj_from_bm(name, bm, coll, mats=()):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    return new_obj(name, coll, me)


def obj_from_pydata(name, verts, faces, coll, mat=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    if mat is not None:
        me.materials.append(mat)
    return new_obj(name, coll, me)


def apply_mods(ob):
    deps = bpy.context.evaluated_depsgraph_get()
    eo = ob.evaluated_get(deps)
    me = bpy.data.meshes.new_from_object(eo, preserve_all_data_layers=True, depsgraph=deps)
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    me.name = old.name
    if old.users == 0:
        bpy.data.meshes.remove(old)
    return ob


def finish(ob, bevel=0.0, segs=2, angle=35.0, solidify=0.0, sol_offset=1.0, subsurf=0, weighted=True,
           smooth=True, bevel_limit='ANGLE', harden=True):
    """Add the usual hard-surface stack then apply: Solidify -> Subsurf -> Bevel -> WeightedNormal."""
    if smooth:
        ob.data.shade_smooth()
    if solidify:
        m = ob.modifiers.new("sol", 'SOLIDIFY')
        m.thickness = solidify
        m.offset = sol_offset
        m.use_even_offset = True
        m.use_quality_normals = True
    if subsurf:
        m = ob.modifiers.new("sub", 'SUBSURF')
        m.levels = subsurf
        m.render_levels = subsurf
    if bevel > 0:
        m = ob.modifiers.new("bev", 'BEVEL')
        m.width = bevel
        m.segments = segs
        m.limit_method = bevel_limit
        m.angle_limit = math.radians(angle)
        m.harden_normals = harden
        m.miter_outer = 'MITER_ARC'
        m.use_clamp_overlap = True
    if weighted:
        m = ob.modifiers.new("wn", 'WEIGHTED_NORMAL')
        m.keep_sharp = True
        m.weight = 50
    apply_mods(ob)
    return ob


def set_mat(ob, mat):
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.material_index = 0
    return ob


def join(objs, name):
    objs = [o for o in objs if o is not None]
    if not objs:
        return None
    if len(objs) == 1:
        objs[0].name = name
        objs[0].data.name = name
        return objs[0]
    if TRI_DEBUG:
        print("[tri] join %s: %s" % (name, ", ".join("%s=%d" % (o.name, tri_count(o)) for o in objs)))
    # manual join via bmesh-free approach: use operator with temp override
    ctx = bpy.context.copy()
    target = objs[0]
    with bpy.context.temp_override(active_object=target, selected_editable_objects=objs,
                                   selected_objects=objs, object=target):
        bpy.ops.object.join()
    target.name = name
    target.data.name = name
    return target


def tri_count(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def transform_obj_data(ob, M):
    ob.data.transform(M)
    ob.data.update()


def frame_matrix(origin, x, y, z):
    """Matrix with columns x,y,z (orthonormalised, z primary, y secondary)."""
    z = z.normalized()
    x = y.cross(z).normalized() if x is None else (x - z * x.dot(z)).normalized()
    y = z.cross(x).normalized()
    M = Matrix((
        (x.x, y.x, z.x, origin.x),
        (x.y, y.y, z.y, origin.y),
        (x.z, y.z, z.z, origin.z),
        (0, 0, 0, 1)))
    return M


# ---- primitives (local space, then placed with a frame matrix)
def rbox(name, coll, sx, sy, sz, r=0.004, segs=2, mat=None, taper=0.0, M=None, bulge=0.0):
    if max(sx, sy, sz) < 0.10:
        segs = min(segs, 1)
    """Rounded box centred at origin, size sx,sy,sz. `taper` shrinks the +Z face in X/Y (pouch lids),
    `bulge` pushes the +Z face centre outward (pillowy fabric)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
        if taper and v.co.z > 0:
            v.co.x *= (1 - taper)
            v.co.y *= (1 - taper)
    r = min(r, sx * 0.49, sy * 0.49, sz * 0.49)
    if r > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=r, segments=segs, profile=0.5, affect='EDGES',
                        clamp_overlap=True)
    if bulge:
        for v in bm.verts:
            if v.co.z > 0:
                fx = 1 - (2 * v.co.x / sx) ** 2
                fy = 1 - (2 * v.co.y / sy) ** 2
                v.co.z += bulge * max(0, fx) * max(0, fy)
    ob = obj_from_bm(name, bm, coll, [mat] if mat else [])
    ob.data.shade_smooth()
    if M is not None:
        transform_obj_data(ob, M)
    return ob


def cyl(name, coll, radius, depth, verts=16, r=0.002, segs=2, mat=None, M=None, cap_r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=radius,
                          radius2=cap_r2 if cap_r2 is not None else radius, depth=depth)
    if r > 0:
        edges = [e for e in bm.edges if not e.is_manifold or
                 abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-6 and abs(abs(e.verts[0].co.z) - depth / 2) < 1e-5]
        bmesh.ops.bevel(bm, geom=edges, offset=min(r, depth * 0.45), segments=segs, profile=0.5,
                        affect='EDGES', clamp_overlap=True)
    ob = obj_from_bm(name, bm, coll, [mat] if mat else [])
    ob.data.shade_smooth()
    if M is not None:
        transform_obj_data(ob, M)
    return ob


def rounded_rect_profile(w, h, rad, k=2):
    """Closed CCW profile (list of (x,y)) for a rounded rectangle centred at origin."""
    rad = min(rad, w * 0.5 - 1e-5, h * 0.5 - 1e-5)
    pts = []
    corners = [(w / 2 - rad, h / 2 - rad, 0), (-w / 2 + rad, h / 2 - rad, 90),
               (-w / 2 + rad, -h / 2 + rad, 180), (w / 2 - rad, -h / 2 + rad, 270)]
    for cx, cy, a0 in corners:
        for i in range(k + 1):
            a = math.radians(a0 + 90.0 * i / k)
            pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    return pts


def circle_profile(r, n=6):
    return [(r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n)) for i in range(n)]


def sweep(name, coll, pts, ups, profile, mat=None, closed=False, caps=True, scale=None):
    """Sweep a 2D profile (x along binormal, y along `up`) along polyline pts with up vectors."""
    n = len(pts)
    verts, faces = [], []
    m = len(profile)
    for i in range(n):
        if closed:
            t = pts[(i + 1) % n] - pts[(i - 1) % n]
        else:
            t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        t.normalize()
        u = ups[i] - t * ups[i].dot(t)
        if u.length < 1e-8:
            u = V((0, 0, 1))
        u.normalize()
        b = t.cross(u).normalized()
        s = scale[i] if scale else 1.0
        for (px, py) in profile:
            verts.append(pts[i] + b * px * s + u * py * s)
    rings = n if closed else n - 1
    for i in range(rings):
        a = i * m
        bb = ((i + 1) % n) * m
        for j in range(m):
            faces.append((a + j, a + (j + 1) % m, bb + (j + 1) % m, bb + j))
    if caps and not closed:
        faces.append(tuple(range(m - 1, -1, -1)))
        faces.append(tuple((n - 1) * m + j for j in range(m)))
    ob = obj_from_pydata(name, verts, faces, coll, mat)
    me = ob.data
    # make normals consistent outward
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if caps and not closed:
        ngons = [f for f in bm.faces if len(f.verts) > 4]
        bmesh.ops.triangulate(bm, faces=ngons, quad_method='BEAUTY', ngon_method='BEAUTY')
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    return ob


def grid_obj(name, coll, P, mat=None, closed_u=False):
    """P[row][col] -> quad grid mesh (rows along v, cols along u)."""
    rows, cols = len(P), len(P[0])
    verts = [P[r][c] for r in range(rows) for c in range(cols)]
    faces = []
    cu = cols if closed_u else cols - 1
    for r in range(rows - 1):
        for c in range(cu):
            c2 = (c + 1) % cols
            faces.append((r * cols + c, r * cols + c2, (r + 1) * cols + c2, (r + 1) * cols + c))
    ob = obj_from_pydata(name, verts, faces, coll, mat)
    return ob


def fix_normals_outward(ob, center):
    """Flip faces whose normal points toward `center` (for shells around a body point)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.faces.ensure_lookup_table()
    tot = 0.0
    for f in bm.faces:
        tot += (f.calc_center_median() - center).dot(f.normal) * f.calc_area()
    if tot < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


def orient_grid_outward(ob, center):
    """For open grids (no volume): ensure normals point away from center."""
    me = ob.data
    tot = 0.0
    for p in me.polygons:
        tot += (p.center - center).dot(p.normal)
    if tot < 0:
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()


# --------------------------------------------------------------------------------------------
# UVs into the gear atlas
# --------------------------------------------------------------------------------------------
# Atlas layout (UV space, v up):
#   FABRIC  u[0.00,0.50] v[0.00,1.00]  cordura weave (charcoal)
#   MOLLE   u[0.50,1.00] v[0.50,1.00]  cordura with MOLLE webbing rows
#   tiles   u[0.50,1.00] v[0.00,0.50]  4x4 tiles of 0.125
REG_FABRIC = (0.0, 0.0, 0.5, 1.0)
REG_MOLLE = (0.5, 0.5, 1.0, 1.0)
TILES = {  # name -> (col,row) in the 4x4 tile block
    "polymer": (0, 0), "graphite": (1, 0), "gunmetal": (2, 0), "rubber": (3, 0),
    "coyote": (0, 1), "velcro": (1, 1), "white": (2, 1), "steel": (3, 1),
}
# multi-tile rects (u0,v0,u1,v1)
REG_INSIGNIA = (0.5, 0.25, 0.75, 0.5)
REG_TAPES = (0.75, 0.25, 1.0, 0.5)  # 5 callsign tapes stacked (variant 0 at top)


def tile_rect(name):
    c, r = TILES[name]
    u0 = 0.5 + c * 0.125
    v0 = 0.0 + r * 0.125
    return (u0, v0, u0 + 0.125, v0 + 0.125)


def tape_rect(v):
    u0, v0, u1, v1 = REG_TAPES
    h = (v1 - v0) / 5.0
    top = v1 - v * h
    return (u0, top - h, u1, top)


def ensure_uv(me):
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    return me.uv_layers.active


def uv_solid(ob, tile, poly_filter=None):
    """Collapse UVs of (filtered) faces into the centre of a solid tile."""
    me = ob.data
    uv = ensure_uv(me)
    u0, v0, u1, v1 = tile_rect(tile) if isinstance(tile, str) else tile
    cu, cv = (u0 + u1) * 0.5, (v0 + v1) * 0.5
    jit = (u1 - u0) * 0.3
    for p in me.polygons:
        if poly_filter and not poly_filter(p):
            continue
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            # tiny jitter keeps mip/compress sane while staying inside the flat tile
            uv.data[li].uv = (cu + jit * math.sin(co.x * 40.0), cv + jit * math.sin(co.y * 40.0 + co.z * 31.0))


def uv_box(ob, region, world=0.32, poly_filter=None, margin=0.06):
    """Per-face box projection, world-scaled (world metres per region), wrapped into region."""
    me = ob.data
    uv = ensure_uv(me)
    u0, v0, u1, v1 = region
    w, h = (u1 - u0), (v1 - v0)
    iw, ih = w * (1 - 2 * margin), h * (1 - 2 * margin)
    aspect = h / w
    for p in me.polygons:
        if poly_filter and not poly_filter(p):
            continue
        n = p.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        coords = []
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if ax == 0:
                s, t = co.y, co.z
            elif ax == 1:
                s, t = co.x, co.z
            else:
                s, t = co.x, co.y
            coords.append((s / world, t / (world * aspect)))
        ms = math.floor(min(c[0] for c in coords))
        mt = math.floor(min(c[1] for c in coords))
        for li, (s, t) in zip(p.loop_indices, coords):
            s -= ms
            t -= mt
            uv.data[li].uv = (u0 + w * margin + clamp(s, 0, 1.15) * iw * 0.87,
                              v0 + h * margin + clamp(t, 0, 1.15) * ih * 0.87)


def uv_planar_rect(ob, rect, origin, ax_u, ax_v, size_u, size_v, poly_filter=None):
    """Planar projection of faces onto a rect (decals: insignia, tapes)."""
    me = ob.data
    uv = ensure_uv(me)
    u0, v0, u1, v1 = rect
    for p in me.polygons:
        if poly_filter and not poly_filter(p):
            continue
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co - origin
            s = clamp(co.dot(ax_u) / size_u + 0.5, 0.0, 1.0)
            t = clamp(co.dot(ax_v) / size_v + 0.5, 0.0, 1.0)
            uv.data[li].uv = (lerp(u0, u1, s), lerp(v0, v1, t))


def uv_strip(ob):
    """For accent/visor/gold (non-textured) materials: simple box UVs in 0..1."""
    me = ob.data
    uv = ensure_uv(me)
    for p in me.polygons:
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = ((co.x + co.y) * 3.0 % 1.0, co.z * 3.0 % 1.0)


# --------------------------------------------------------------------------------------------
# Skinning
# --------------------------------------------------------------------------------------------
def clear_groups(ob):
    ob.vertex_groups.clear()


def skin_rigid(ob, bone):
    clear_groups(ob)
    g = ob.vertex_groups.new(name=bone)
    g.add(list(range(len(ob.data.vertices))), 1.0, 'REPLACE')


def _normalize_limit(ws, limit=4):
    items = sorted(((b, w) for b, w in ws.items() if w > 1e-4), key=lambda kv: -kv[1])[:limit]
    tot = sum(w for _, w in items)
    if tot <= 0:
        return {}
    return {b: w / tot for b, w in items}


def skin_transfer(ob, probe, allowed, remap=None, fallback="DEF-spine.002", smooth_iter=2, limit=4,
                  bias=None):
    """Copy weights from the nearest body surface (barycentric over nearest face), remap/filter to
    `allowed` bones, optionally smooth over gear connectivity, limit 4, normalise.
    bias: optional callable(world_co, weights)->weights for per-piece tweaks."""
    remap = remap or {}
    me = ob.data
    mw = ob.matrix_world
    out = []
    for v in me.vertices:
        p = mw @ v.co
        loc, nrm, idx, dist = probe.wbvh.find_nearest(p, 2.0)
        ws = {}
        if idx is not None:
            poly = probe.wpolys[idx]
            # inverse distance weights over face verts
            tw = 0.0
            for vi in poly:
                d = (probe.wverts[vi] - loc).length + 1e-4
                f = 1.0 / d
                tw += f
                for b, w in probe.wgroups[vi].items():
                    ws[b] = ws.get(b, 0.0) + w * f
            for b in ws:
                ws[b] /= tw
        r = {}
        for b, w in ws.items():
            b2 = remap.get(b, b)
            if b2 in allowed:
                r[b2] = r.get(b2, 0.0) + w
        if bias:
            r = bias(p, r)
        if sum(r.values()) <= 1e-6:
            r = {fallback: 1.0}
        out.append(r)
    # smoothing over edges
    if smooth_iter:
        nb = [[] for _ in me.vertices]
        for e in me.edges:
            a, b = e.vertices
            nb[a].append(b)
            nb[b].append(a)
        for _ in range(smooth_iter):
            new = []
            for i, ws in enumerate(out):
                acc = dict((k, v * 2.0) for k, v in ws.items())
                for j in nb[i]:
                    for k, v in out[j].items():
                        acc[k] = acc.get(k, 0.0) + v
                tot = 2.0 + len(nb[i])
                new.append({k: v / tot for k, v in acc.items()})
            out = new
    clear_groups(ob)
    groups = {}
    for i, ws in enumerate(out):
        for b, w in _normalize_limit(ws, limit).items():
            g = groups.get(b)
            if g is None:
                g = groups[b] = ob.vertex_groups.new(name=b)
            g.add([i], w, 'REPLACE')


def skin_blend_z(ob, bands):
    """Procedural weights by world Z: bands = [(z, bone), ...] ascending; linear blend between."""
    clear_groups(ob)
    groups = {}
    mw = ob.matrix_world
    for i, v in enumerate(ob.data.vertices):
        z = (mw @ v.co).z
        ws = {}
        if z <= bands[0][0]:
            ws[bands[0][1]] = 1.0
        elif z >= bands[-1][0]:
            ws[bands[-1][1]] = 1.0
        else:
            for (za, ba), (zb, bb) in zip(bands, bands[1:]):
                if za <= z <= zb:
                    t = smoothstep(za, zb, z)
                    ws[ba] = ws.get(ba, 0) + 1 - t
                    ws[bb] = ws.get(bb, 0) + t
                    break
        for b, w in _normalize_limit(ws).items():
            g = groups.get(b) or ob.vertex_groups.new(name=b)
            groups[b] = g
            g.add([i], w, 'REPLACE')


def bind_to_armature(ob, arm):
    mw = ob.matrix_world.copy()
    ob.parent = arm
    ob.matrix_world = mw
    m = ob.modifiers.new("Armature", 'ARMATURE')
    m.object = arm
    m.use_vertex_groups = True
    m.use_deform_preserve_volume = False
