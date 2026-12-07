"""gear_body.py - torso / belt / leg / arm gear fitted to the body by ray probing.

Plates are analytic single-curvature surfaces fitted so they enclose the body (rigid look), soft parts
(cummerbund, belt, straps) follow the measured surface. Every builder returns a list of
(obj, skin_spec) where skin_spec is one of:
  ("transfer", allowed_set, remap_dict, fallback)  smooth copy from body
  ("anchor", world_point, allowed_set, remap)        uniform weights of the body at a point (rigid ride)
  ("rigid", bone)
  ("custom", callable(obj))
"""
import math
from mathutils import Vector, Matrix
import gear_lib as L

V = Vector
R = math.radians

TORSO = {"DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-shoulder.L", "DEF-shoulder.R"}
TORSO_REMAP = {"DEF-neck": "DEF-spine.003", "DEF-head": "DEF-spine.003", "DEF-hips": "DEF-spine.001",
               "DEF-upper_arm.L": "DEF-shoulder.L", "DEF-upper_arm.R": "DEF-shoulder.R",
               "DEF-thigh.L": "DEF-spine.001", "DEF-thigh.R": "DEF-spine.001"}
CHEST = {"DEF-spine.002", "DEF-spine.003"}
CHEST_REMAP = {"DEF-spine.001": "DEF-spine.002", "DEF-neck": "DEF-spine.003", "DEF-shoulder.L": "DEF-spine.003",
               "DEF-shoulder.R": "DEF-spine.003", "DEF-upper_arm.L": "DEF-spine.003",
               "DEF-upper_arm.R": "DEF-spine.003", "DEF-hips": "DEF-spine.002"}
HIPS = {"DEF-hips", "DEF-spine.001"}
HIPS_REMAP = {"DEF-thigh.L": "DEF-hips", "DEF-thigh.R": "DEF-hips", "DEF-spine.002": "DEF-spine.001"}


def _belt_bias(p, r):
    # keep a little thigh influence on the belt so the front/side band follows the hip crease when
    # the legs fold (crouch/sit) instead of sinking into the thighs; the rest goes to the pelvis
    out = {}
    for b, w in r.items():
        if b.startswith("DEF-thigh"):
            out[b] = out.get(b, 0.0) + w * 0.4
            out["DEF-hips"] = out.get("DEF-hips", 0.0) + w * 0.6
        else:
            out[b] = out.get(b, 0.0) + w
    return out


BELT_SKIN = ("transfer", HIPS | {"DEF-thigh.L", "DEF-thigh.R"}, {"DEF-spine.002": "DEF-spine.001"}, "DEF-hips",
             _belt_bias)

def T(ob, spec):
    return (ob, spec)


# =============================================================================================
# Plate fitting
# =============================================================================================
class Plate:
    """Outward surface o(x,z) = A - B x^2 + Tz (z - zm) for front (side=-1, outward = -Y) or back (+1)."""

    def __init__(self, P, side, half_w, z0, z1, clearance, thick, top_cut=0.0, corner=0.03, nx=9, nz=7,
                 B_range=(0.6, 3.5)):
        self.P, self.side, self.W, self.z0, self.z1 = P, side, half_w, z0, z1
        self.zm = (z0 + z1) * 0.5
        self.thick = thick
        self.top_cut, self.corner = top_cut, corner
        self.nx, self.nz = nx, nz
        samples = []
        xs = [half_w * (2 * i / (nx - 1) - 1) * 1.05 for i in range(nx)]
        zs = [z0 + (z1 - z0) * j / (nz - 1) for j in range(nz)]
        for x in xs:
            for z in zs:
                origin = V((x, side * 0.7, z))
                h = P.first_hit(origin, V((0, -side, 0)), 1.4, reject_arms=True)
                if h is None:
                    continue
                o = h[0].y * side  # outward coordinate
                samples.append((x, z, o))
        self.samples = samples
        # B from column maxima
        cols = {}
        for x, z, o in samples:
            cols[x] = max(cols.get(x, -9), o)
        xs_ = list(cols.keys())
        if len(xs_) >= 3:
            n = len(xs_)
            sx2 = sum(x * x for x in xs_)
            sx4 = sum(x ** 4 for x in xs_)
            so = sum(cols[x] for x in xs_)
            sox2 = sum(cols[x] * x * x for x in xs_)
            det = n * sx4 - sx2 * sx2
            B = -(n * sox2 - sx2 * so) / det if abs(det) > 1e-12 else 1.5
        else:
            B = 1.5
        self.B = L.clamp(B, *B_range)
        best = None
        for ci in range(0, 7):
            Cz = ci * 0.5
            for k in range(-20, 21):
                tz = k * 0.025
                A = max(o + self.B * x * x - tz * (z - self.zm) + Cz * (z - self.zm) ** 2
                        for x, z, o in samples) + clearance
                cost = sum(A - self.B * x * x + tz * (z - self.zm) - Cz * (z - self.zm) ** 2 - o
                           for x, z, o in samples)
                if best is None or cost < best[0]:
                    best = (cost, tz, A, Cz)
        _, self.tz, self.A, self.Cz = best

    def o(self, x, z):
        return self.A - self.B * x * x + self.tz * (z - self.zm) - self.Cz * (z - self.zm) ** 2

    def point(self, x, z, lift=0.0):
        """World point on the INNER surface (lift>0 moves outward along normal)."""
        p = V((x, self.side * self.o(x, z), z))
        return p + self.normal(x, z) * lift

    def normal(self, x, z):
        tx = V((1, self.side * (-2 * self.B * x), 0))
        tzv = V((0, self.side * (self.tz - 2 * self.Cz * (z - self.zm)), 1))
        n = tzv.cross(tx).normalized()
        if n.y * self.side < 0:
            n = -n
        return n

    def frame(self, x, z, lift=0.0):
        """x axis = across (character's left for front... we use +X world), y = up, z = outward."""
        n = self.normal(x, z)
        p = self.point(x, z, lift)
        return L.frame_matrix(p, V((1, 0, 0)), V((0, 0, 1)), n)

    def half_width(self, z):
        W, c = self.W, self.corner
        w = W
        # top shooter cut
        if self.top_cut > 0:
            zt = self.z1 - 0.06
            if z > zt:
                w -= self.top_cut * L.smoothstep(zt, self.z1, z)
        # rounded corners
        dz_top = self.z1 - z
        dz_bot = z - self.z0
        dz = min(dz_top, dz_bot)
        if dz < c:
            w -= c - math.sqrt(max(0.0, c * c - (c - dz) ** 2))
        return w

    def build(self, K, name, mat, bevel=0.006, segs=2):
        rows = []
        for j in range(self.nz):
            z = self.z0 + (self.z1 - self.z0) * j / (self.nz - 1)
            w = self.half_width(z)
            rows.append([self.point(w * (2 * i / (self.nx - 1) - 1), z) for i in range(self.nx)])
        ob = L.grid_obj(name, K.coll, rows, mat)
        L.orient_grid_outward(ob, V((0, 0, self.zm)))
        L.finish(ob, bevel=bevel, segs=segs, angle=40, solidify=self.thick, sol_offset=1.0)
        return ob, rows


# =============================================================================================
# generic soft bands / straps
# =============================================================================================
def ring_band(K, name, zs, offset, thick, mat, th0=0.0, th1=360.0, n=40, stiff=True, center=None,
              extra_fn=None):
    """Band around the torso between heights zs (list ascending). If stiff, radius = max over rows."""
    P = K.probe_all
    rings = []
    for z in zs:
        c, rs = P.ring(z, n=64, center=center)
        rings.append((c, L.smooth_ring(rs, 3)))
    if stiff:
        mx = [max(r[1][i] for r in rings) for i in range(64)]
        mx = L.smooth_ring(mx, 2)
        rings = [(c, mx) for c, _ in rings]
    closed = (th1 - th0) >= 359.9
    cols = n if closed else n + 1
    rows = []
    for (c, rs), z in zip(rings, zs):
        row = []
        for i in range(cols):
            th = R(th0 + (th1 - th0) * i / n)
            rr = L.ring_sample(rs, th) + offset + (extra_fn(th, z) if extra_fn else 0.0)
            row.append(V((c.x, c.y, z)) + P.tdir(th) * rr)
        rows.append(row)
    ob = L.grid_obj(name, K.coll, rows, mat, closed_u=closed)
    L.orient_grid_outward(ob, V((rings[0][0].x, rings[0][0].y, zs[0])))
    L.finish(ob, bevel=0.003, segs=1, angle=40, solidify=thick, sol_offset=1.0)
    return ob, rings


def band_point(K, rings_c, rs, th, z, lift):
    c = rings_c
    P = K.probe_all
    r = L.ring_sample(rs, th) + lift
    p = V((c.x, c.y, z)) + P.tdir(th) * r
    # outward normal from ring tangent
    p2 = V((c.x, c.y, z)) + P.tdir(th + 0.01) * (L.ring_sample(rs, th + 0.01) + lift)
    t = (p2 - p).normalized()
    n = t.cross(V((0, 0, 1))).normalized()
    if n.dot(P.tdir(th)) < 0:
        n = -n
    return p, n, t


def surface_path(K, guesses, offset, smooth=2, probe=None, resample=None):
    """Project guess points onto the body surface (+offset along the surface normal)."""
    P = probe or K.probe_all
    pts, nrms = [], []
    for g in guesses:
        loc, nrm, idx, dist = P.nearest(g, 1.0)
        if loc is None:
            pts.append(g)
            nrms.append(V((0, 0, 1)))
            continue
        if nrm.dot(g - loc) < 0 and dist > 1e-4:
            nrm = (g - loc).normalized() if (g - loc).length > 1e-5 else nrm
        pts.append(loc + nrm * offset)
        nrms.append(nrm)
    for _ in range(smooth):
        pts = [pts[0]] + [(pts[i - 1] + pts[i] * 2 + pts[i + 1]) * 0.25 for i in range(1, len(pts) - 1)] + [pts[-1]]
        nrms = [nrms[0]] + [(nrms[i - 1] + nrms[i] * 2 + nrms[i + 1]).normalized() for i in range(1, len(nrms) - 1)] + [nrms[-1]]
    return pts, nrms


def strap(K, name, pts, ups, w, h, mat, tile=None, region=None, closed=False):
    prof = [(x, y + h * 0.5) for x, y in L.rounded_rect_profile(w, h, min(0.003, h * 0.45), 1)]
    ob = L.sweep(name, K.coll, pts, ups, prof, mat, closed=closed)
    L.finish(ob, weighted=True)
    if tile:
        L.uv_solid(ob, tile)
    else:
        L.uv_box(ob, region or L.REG_FABRIC, world=0.3)
    return ob


def pouch(K, name, M, w, h, d, flap=True, mag_tops=0, molle=True, lid_tile=None, bulge=0.006):
    """Pouch on a frame (z out of the panel); returns list of objects."""
    parts = []
    body = L.rbox(name, K.coll, w, h, d, r=0.007, segs=2, mat=K.m["gear"], bulge=bulge,
                  M=M @ Matrix.Translation((0, 0, d * 0.5)))
    L.uv_box(body, L.REG_MOLLE if molle else L.REG_FABRIC, world=0.26)
    parts.append(body)
    if flap:
        fl = L.rbox(name + "_flap", K.coll, w + 0.004, h * 0.36, d * 0.16, r=0.004, segs=2, mat=K.m["gear"],
                    M=M @ Matrix.Translation((0, h * 0.5 - h * 0.15, d + 0.002)) @ Matrix.Rotation(R(-8), 4, 'X'))
        L.uv_box(fl, L.REG_FABRIC, world=0.26)
        tab = L.rbox(name + "_tab", K.coll, 0.016, 0.012, 0.004, r=0.0018, segs=1, mat=K.m["gear"],
                     M=M @ Matrix.Translation((0, h * 0.5 - h * 0.36, d + 0.008)))
        L.uv_solid(tab, lid_tile or "rubber")
        parts += [fl, tab]
    if mag_tops:
        # magazines inserted base-plate up: gold anodised base plates + polymer bodies peeking out
        for k in range(mag_tops):
            ox = (k - (mag_tops - 1) * 0.5) * (w / max(1, mag_tops))
            mg = L.rbox(name + "_mag%d" % k, K.coll, min(0.026, w * 0.8 / mag_tops + 0.01), 0.030, 0.062 * d / 0.04,
                        r=0.004, segs=1, mat=K.m["gear"],
                        M=M @ Matrix.Translation((ox, h * 0.5 + 0.008, d * 0.5)) @ Matrix.Rotation(R(90), 4, 'X'))
            L.uv_solid(mg, "polymer")
            bp = L.rbox(name + "_bp%d" % k, K.coll, min(0.030, w * 0.8 / mag_tops + 0.014), 0.007,
                        0.066 * d / 0.04, r=0.0025, segs=1, mat=K.m["gold"],
                        M=M @ Matrix.Translation((ox, h * 0.5 + 0.024, d * 0.5)) @ Matrix.Rotation(R(90), 4, 'X'))
            L.uv_strip(bp)
            parts += [mg, bp]
        # bungee retention across the top
        bg = L.rbox(name + "_bungee", K.coll, w + 0.002, 0.005, d + 0.004, r=0.0022, segs=1, mat=K.m["gear"],
                    M=M @ Matrix.Translation((0, h * 0.5 - 0.012, d * 0.5)))
        L.uv_solid(bg, "rubber")
        parts.append(bg)
    return parts


def patch_on(K, name, M, w, h, region=None, tile=None, lift=0.0):
    ob = L.rbox(name, K.coll, w, h, 0.0025, r=0.0012, segs=1, mat=K.m["gear"],
                M=M @ Matrix.Translation((0, 0, 0.00125 + lift)))
    if region:
        L.uv_planar_rect(ob, region, (M @ Matrix.Translation((0, 0, lift))).to_translation(),
                         M.col[0].to_3d().normalized(), M.col[1].to_3d().normalized(), w, h)
    else:
        L.uv_solid(ob, tile or "velcro")
    return ob


def buckle(K, name, M, w=0.030, h=0.022, gold=True):
    ob = L.rbox(name, K.coll, w, h, 0.007, r=0.0025, segs=1, mat=K.m["gold"] if gold else K.m["gear"],
                M=M @ Matrix.Translation((0, 0, 0.0035)))
    if gold:
        L.uv_strip(ob)
    else:
        L.uv_solid(ob, "polymer")
    return ob


def accent_bar(K, name, pts, ups, w=0.006, h=0.003):
    prof = [(x, y + h * 0.5) for x, y in L.rounded_rect_profile(w, h, 0.0012, 1)]
    ob = L.sweep(name, K.coll, pts, ups, prof, K.m["accent"])
    L.uv_strip(ob)
    return ob


# =============================================================================================
# Carriers
# =============================================================================================
def torso_levels(K):
    P = K.probe_all
    return {
        "hips": P.head("DEF-hips").z,
        "s1": P.head("DEF-spine.001").z,
        "s2": P.head("DEF-spine.002").z,
        "s3": P.head("DEF-spine.003").z,
        "neck": P.head("DEF-neck").z,
        "arm": P.head("DEF-upper_arm.L").z,
        "sh_x": P.head("DEF-upper_arm.L").x,
    }


def shoulder_strap_path(K, x, y_front, z_front, y_back, z_back, offset, n=14):
    """Over-the-shoulder path from (x,y_front,z_front) to (x,y_back,z_back) hugging the trapezius."""
    # Polar profile in the sagittal plane x=const: cast inward from outside toward a centre inside the
    # shoulder, for angles phi 0 (front, -Y) .. 180 (back, +Y) through straight up. Outermost hit => the
    # strap always rides on top of the surface; a convex envelope keeps it from dipping into gaps.
    P = K.probe_all
    yc = (y_front + y_back) * 0.5
    zc = (z_front + z_back) * 0.5 - 0.035
    C = V((x, yc, zc))
    N = 36
    raw = []
    for i in range(N + 1):
        ph = math.pi * i / N
        d = V((0.0, -math.cos(ph), math.sin(ph)))
        r = P.cast_in(C, d, 0.45, reject_arms=True, reject={"DEF-head"})
        raw.append(r)
    good = [r for r in raw if r]
    fill = sum(good) / len(good) if good else 0.12
    rs = [r if r else fill for r in raw]
    for _ in range(4):
        sm = [rs[0]] + [(rs[i - 1] + 2 * rs[i] + rs[i + 1]) * 0.25 for i in range(1, N)] + [rs[-1]]
        rs = [max(a, b) for a, b in zip(rs, sm)]
    for _ in range(2):
        rs = [rs[0]] + [(rs[i - 1] + 2 * rs[i] + rs[i + 1]) * 0.25 for i in range(1, N)] + [rs[-1]]
    pts = []
    for k in range(n + 1):
        f = k * N / n
        i0 = min(int(f), N - 1)
        tt = f - i0
        r = rs[i0] * (1 - tt) + rs[i0 + 1] * tt
        ph = math.pi * f / N
        d = V((0.0, -math.cos(ph), math.sin(ph)))
        pts.append(C + d * (r + offset))
    nrms = []
    for k in range(n + 1):
        a = pts[max(0, k - 1)]
        b = pts[min(n, k + 1)]
        t = (b - a).normalized()
        nn = t.cross(V((1, 0, 0))).normalized()
        if nn.dot(pts[k] - C) < 0:
            nn = -nn
        nrms.append(nn)
    return pts, nrms


def plate_carrier(K, heavy=False, v=0):
    """v0 plate carrier / v2 heavy carrier."""
    out = []
    lv = torso_levels(K)
    m = K.m
    W = 0.150 if heavy else 0.128
    thick = 0.036 if heavy else 0.028
    z_bot = lv["s2"] - (0.075 if heavy else 0.045)
    z_top = lv["s3"] + (0.115 if heavy else 0.095)
    clear = 0.016
    front = Plate(K.probe_all, -1, W, z_bot, z_top, clear, thick, top_cut=0.035, corner=0.035)
    back = Plate(K.probe_all, 1, W + 0.004, z_bot + 0.01, z_top + 0.005, clear * 0.7, thick * 0.8, top_cut=0.02,
                 corner=0.03)
    fo, frows = front.build(K, "pc_front", m["gear"], bevel=0.007)
    bo, brows = back.build(K, "pc_back", m["gear"], bevel=0.007)
    # outer faces MOLLE, rest fabric
    for ob, side in ((fo, -1), (bo, 1)):
        L.uv_box(ob, L.REG_MOLLE, world=0.26, poly_filter=lambda p, s=side: p.normal.y * s > 0.6)
        L.uv_box(ob, L.REG_FABRIC, world=0.3, poly_filter=lambda p, s=side: p.normal.y * s <= 0.6)
    out += [T(fo, ("transfer", TORSO, TORSO_REMAP, "DEF-spine.002")),
            T(bo, ("transfer", TORSO, TORSO_REMAP, "DEF-spine.002"))]
    # cummerbund (sides) - overlaps under plates
    cz = [z_bot + 0.012 + k * ((0.19 if heavy else 0.16) / 3.0) for k in range(4)]
    czb = [cz[0], (cz[1] + cz[2]) * 0.5, cz[3]]
    for s, (a0, a1) in ((1, (28, 152)), (-1, (-152, -28))):
        cb, rings = ring_band(K, "pc_cumm%d" % s, czb, 0.006, 0.014 if heavy else 0.011, m["gear"],
                              th0=a0, th1=a1, n=10, stiff=False)
        L.uv_box(cb, L.REG_MOLLE, world=0.24)
        out.append(T(cb, ("transfer", TORSO, TORSO_REMAP, "DEF-spine.002")))
        # gold buckle where the cummerbund meets the front plate
        th = R(34 * s)
        p, n, t = band_point(K, rings[1][0], rings[1][1], th, (cz[1] + cz[2]) * 0.5, 0.006 + 0.012)
        Mb = L.frame_matrix(p, V((0, 0, 1)).cross(n), V((0, 0, 1)), n)
        bk = buckle(K, "pc_buckle%d" % s, Mb, 0.026, 0.034)
        out.append(T(bk, ("anchor", p, TORSO, TORSO_REMAP)))
        if heavy:
            # side plate pocket
            p2, n2, _ = band_point(K, rings[1][0], rings[1][1], R(90 * s), (cz[0] + cz[3]) * 0.5, 0.018)
            Ms = L.frame_matrix(p2, V((0, 0, 1)).cross(n2), V((0, 0, 1)), n2)
            sp = L.rbox("pc_side%d" % s, K.coll, 0.13, 0.15, 0.022, r=0.008, segs=2, mat=m["gear"], bulge=0.004,
                        M=Ms @ Matrix.Translation((0, 0, 0.011)))
            L.uv_box(sp, L.REG_MOLLE, world=0.26)
            out.append(T(sp, ("anchor", p2, TORSO, TORSO_REMAP)))
    # shoulder straps
    for s in (1, -1):
        x = s * (0.085 if not heavy else 0.092)
        yf = front.point(x, z_top - 0.01).y
        yb = back.point(x, z_top + 0.01).y
        pts, nrms = shoulder_strap_path(K, x, yf + 0.004, z_top - 0.03, yb - 0.004, z_top - 0.01,
                                        0.006, n=12)
        sw = 0.060 if heavy else 0.050
        st = strap(K, "pc_strap%d" % s, pts, nrms, sw, 0.010, m["gear"])
        out.append(T(st, ("transfer", TORSO, TORSO_REMAP, "DEF-spine.003")))
        # shoulder pad on the top section
        mid = len(pts) // 2
        seg = slice(mid - 3, mid + 4)
        pad = strap(K, "pc_spad%d" % s, pts[seg], nrms[seg], sw + 0.008, 0.020, m["gear"])
        out.append(T(pad, ("transfer", TORSO, TORSO_REMAP, "DEF-spine.003")))
        # front strap buckle (gold)
        Mq = L.frame_matrix(pts[1] + nrms[1] * 0.010, V((1, 0, 0)), (pts[2] - pts[0]).normalized(), nrms[1])
        out.append(T(buckle(K, "pc_sbuck%d" % s, Mq, sw * 0.7, 0.02), ("anchor", pts[1], TORSO, TORSO_REMAP)))
        if s == 1:
            # comms cable run along the left strap
            cab = [p + n * 0.017 + V((0.016, 0, 0)) for p, n in zip(pts[2:-2], nrms[2:-2])]
            cb = L.sweep("pc_cable", K.coll, cab, nrms[2:-2], L.circle_profile(0.0035, 6), m["gear"])
            L.uv_solid(cb, "rubber")
            out.append(T(cb, ("transfer", TORSO, TORSO_REMAP, "DEF-spine.003")))
    # top-edge glow strip on the front plate
    zt = z_top - 0.012
    wt = front.half_width(zt) - 0.012
    gp = [front.point(-wt + 2 * wt * i / 6.0, zt, thick + 0.001) for i in range(7)]
    gu = [front.normal(-wt + 2 * wt * i / 6.0, zt) for i in range(7)]
    out.append(T(accent_bar(K, "pc_glow", gp, gu, 0.008, 0.003), ("transfer", TORSO, TORSO_REMAP, "DEF-spine.003")))
    # pouches: triple mag (base plates up, gold)
    mag_h = 0.115
    zc = z_bot + 0.012 + mag_h * 0.5
    nmag = 3
    mw = 0.068 if not heavy else 0.074
    for k in range(nmag):
        x = (k - 1) * (mw + 0.006)
        M = front.frame(x, zc, thick)
        out.append(T(pouch_join(K, "pc_mag%d" % k, M, mw, mag_h, 0.042, flap=False, mag_tops=1),
                     ("anchor", front.point(x, zc), TORSO, TORSO_REMAP)))
    # admin panel + velcro + insignia above the mags
    za = zc + mag_h * 0.5 + 0.045
    M = front.frame(0, za, thick)
    adm = L.rbox("pc_admin", K.coll, 0.18 if not heavy else 0.20, 0.072, 0.020, r=0.007, segs=2, mat=m["gear"],
                 bulge=0.004, M=M @ Matrix.Translation((0, 0, 0.010)))
    L.uv_box(adm, L.REG_FABRIC, world=0.26)
    Mv = M @ Matrix.Translation((0, 0, 0.022))
    vel = patch_on(K, "pc_vel", Mv, 0.13, 0.055, tile="velcro")
    ins = patch_on(K, "pc_ins", Mv @ Matrix.Translation((-0.035, 0, 0.0)), 0.050, 0.050, region=L.REG_INSIGNIA,
                   lift=0.0026)
    tape = patch_on(K, "pc_tape", Mv @ Matrix.Translation((0.030, 0.0, 0.0)), 0.064, 0.016,
                    region=L.tape_rect(v), lift=0.0026)
    # zip pulls (gold)
    zp = L.rbox("pc_zip", K.coll, 0.006, 0.018, 0.004, r=0.0015, segs=1, mat=m["gold"],
                M=M @ Matrix.Translation((0.075, 0.028, 0.022)))
    L.uv_strip(zp)
    out.append(T(L.join([adm, vel, ins, tape, zp], "pc_adminj"), ("anchor", front.point(0, za), TORSO, TORSO_REMAP)))
    # back: drag handle, callsign tape, glow strip, (heavy) breaching tool / zip panel
    zh = z_top - 0.02
    Mh = back.frame(0, zh, thick * 0.8)
    pts = []
    for i in range(7):
        t = i / 6.0
        pts.append((Mh @ V((-0.05 + 0.1 * t, 0.0, 0.004 + 0.022 * math.sin(math.pi * t)))))
    hd = strap(K, "pc_drag", pts, [Mh.col[2].to_3d()] * 7, 0.022, 0.008, m["gear"], tile="polymer")
    out.append(T(hd, ("anchor", back.point(0, zh), TORSO, TORSO_REMAP)))
    Mt = back.frame(0, zh - 0.055, thick * 0.8)
    # back frame: x axis points to +X but viewed from behind; flip x so text reads correctly
    Mt = Mt @ Matrix.Rotation(R(180), 4, 'Z') @ Matrix.Rotation(R(180), 4, 'Y') @ Matrix.Rotation(R(180), 4, 'Z')
    Mt = L.frame_matrix(Mt.to_translation(), V((-1, 0, 0)), V((0, 0, 1)), back.normal(0, zh - 0.055))
    tb = patch_on(K, "pc_btape", Mt, 0.11, 0.028, region=L.tape_rect(v))
    out.append(T(tb, ("anchor", back.point(0, zh - 0.055), TORSO, TORSO_REMAP)))
    zg = zh - 0.085
    wg = back.half_width(zg) - 0.02
    gp = [back.point(-wg + 2 * wg * i / 6.0, zg, thick * 0.8 + 0.001) for i in range(7)]
    gu = [back.normal(-wg + 2 * wg * i / 6.0, zg) for i in range(7)]
    out.append(T(accent_bar(K, "pc_bglow", gp, gu, 0.010, 0.003), ("transfer", TORSO, TORSO_REMAP, "DEF-spine.003")))
    # back pack panel (hydration / zip-on)
    zp_ = (z_bot + zg) * 0.5 - 0.01
    Mp = back.frame(0, zp_, thick * 0.8)
    bp = L.rbox("pc_bpack", K.coll, 0.20 if not heavy else 0.22, (zg - z_bot) * 0.78, 0.035, r=0.012, segs=2,
                mat=m["gear"], bulge=0.010, M=Mp @ Matrix.Translation((0, 0, 0.0175)))
    L.uv_box(bp, L.REG_MOLLE, world=0.26)
    out.append(T(bp, ("anchor", back.point(0, zp_), TORSO, TORSO_REMAP)))
    # radio pouch on the left rear cummerbund with antenna stub
    th = R(118)
    c, rs = K.probe_all.ring(cz[1], n=64)
    rs = L.smooth_ring(rs, 3)
    p, n, t = band_point(K, c, rs, th, cz[1] + 0.05, 0.006 + 0.014)
    Mr = L.frame_matrix(p, V((0, 0, 1)).cross(n), V((0, 0, 1)), n)
    rp = pouch(K, "pc_radio", Mr, 0.065, 0.12, 0.034, flap=True)
    ant = L.cyl("pc_ant", K.coll, 0.004, 0.11, verts=8, r=0.0015, segs=1, mat=m["gear"],
                M=Mr @ Matrix.Translation((0.018, 0.10, 0.017)) @ Matrix.Rotation(R(-90), 4, 'X'))
    L.uv_solid(ant, "rubber")
    antb = L.cyl("pc_antb", K.coll, 0.007, 0.012, verts=10, r=0.0015, segs=1, mat=m["gold"],
                 M=Mr @ Matrix.Translation((0.018, 0.065, 0.017)) @ Matrix.Rotation(R(-90), 4, 'X'))
    L.uv_strip(antb)
    out.append(T(L.join(rp + [ant, antb], "pc_radioj"), ("anchor", p, TORSO, TORSO_REMAP)))
    if heavy:
        out += shoulder_pads(K)
        out += groin_flap(K, front, z_bot)
        # grenade / breaching charge pouches on the cummerbund front-left
        for k, thd in enumerate((52, 66)):
            p, n, t = band_point(K, c, rs, R(thd), cz[1] + 0.03, 0.006 + 0.014)
            Mg = L.frame_matrix(p, V((0, 0, 1)).cross(n), V((0, 0, 1)), n)
            gp_ = pouch(K, "pc_gren%d" % k, Mg, 0.050, 0.080, 0.040, flap=True, lid_tile="steel")
            out.append(T(L.join(gp_, "pc_grenj%d" % k), ("anchor", p, TORSO, TORSO_REMAP)))
    return out


def pouch_join(K, name, M, w, h, d, **kw):
    return L.join(pouch(K, name, M, w, h, d, **kw), name + "_j")


def shoulder_pads(K):
    """Heavy carrier deltoid armour: two overlapping lames over each upper arm."""
    out = []
    P = K.probe_all
    for s in (1, -1):
        sfx = ".L" if s > 0 else ".R"
        a0 = P.head("DEF-upper_arm" + sfx)
        a1 = P.tail("DEF-upper_arm" + sfx)
        axis = (a1 - a0).normalized()
        # measure arm radius around the axis at a few stations
        rr = []
        for k in range(5):
            c = a0 + axis * (0.02 + 0.03 * k)
            for ph in range(-90, 91, 30):
                d = (V((0, 0, 1)) * math.cos(R(ph)) + V((0, -1, 0)) * math.sin(R(ph))).normalized()
                r = P.cast_in(c, d, 0.25, reject={"DEF-spine.003", "DEF-neck", "DEF-head", "DEF-spine.002"})
                if r:
                    rr.append(r)
        rr.sort()
        rad = (rr[int(len(rr) * 0.75)] if rr else 0.06) + 0.010
        lames = []
        for li, (s0, s1, extra) in enumerate(((-0.01, 0.075, 0.0), (0.055, 0.135, -0.006))):
            rows = []
            for j in range(4):
                ss = s0 + (s1 - s0) * j / 3.0
                row = []
                for i in range(7):
                    ph = R(-105 + 210 * i / 6.0)
                    flare = 0.010 * (j / 3.0) ** 2
                    rrr = rad + extra + flare + li * 0.006
                    d = V((0, 0, 1)) * math.cos(ph) + V((0, -1, 0)) * math.sin(ph)
                    row.append(a0 + axis * ss + d * rrr)
                rows.append(row)
            ob = L.grid_obj("pc_delt%d_%d" % (s, li), K.coll, rows, K.m["gear"])
            L.orient_grid_outward(ob, a0 + axis * 0.06)
            L.finish(ob, bevel=0.004, segs=1, angle=40, solidify=0.010, sol_offset=1.0)
            L.uv_box(ob, L.REG_FABRIC, world=0.3)
            lames.append(ob)
        # gold edge trim on the outer lame
        edge = [a0 + axis * 0.135 + (V((0, 0, 1)) * math.cos(R(-100 + 200 * i / 6.0)) +
                                     V((0, -1, 0)) * math.sin(R(-100 + 200 * i / 6.0))) * (rad + 0.016)
                for i in range(7)]
        ups = [axis] * 7
        tr = L.sweep("pc_deltg%d" % s, K.coll, edge, ups, L.rounded_rect_profile(0.008, 0.008, 0.003, 1), K.m["gold"])
        L.uv_strip(tr)
        ob = L.join(lames + [tr], "pc_delt%d" % s)
        bone_u = "DEF-upper_arm" + sfx
        bone_s = "DEF-shoulder" + sfx

        def fn(o, a0=a0.copy(), axis=axis.copy(), bu=bone_u, bs=bone_s):
            L.clear_groups(o)
            gu = o.vertex_groups.new(name=bu)
            gs = o.vertex_groups.new(name=bs)
            for vtx in o.data.vertices:
                t = L.clamp(((o.matrix_world @ vtx.co) - a0).dot(axis) / 0.12, 0, 1)
                wu = 0.55 + 0.45 * t
                gu.add([vtx.index], wu, 'REPLACE')
                gs.add([vtx.index], 1 - wu, 'REPLACE')
        out.append(T(ob, ("custom", fn)))
    return out


def groin_flap(K, front, z_bot):
    rows = []
    P = K.probe_all
    for j in range(6):
        t = j / 5.0
        z = z_bot + 0.01 - 0.16 * t
        w = 0.085 - 0.03 * t
        row = []
        for i in range(7):
            x = w * (2 * i / 6.0 - 1)
            h = P.first_hit(V((x, -0.7, z)), V((0, 1, 0)), 1.4, reject_arms=True)
            y = (h[0].y if h else front.point(x, z_bot).y + 0.02) - 0.03 - 0.02 * t
            y = min(y, front.point(x, z_bot).y + 0.01 + 0.03 * t * 0)
            row.append(V((x, y, z)))
        rows.append(row)
    # stiff: smooth rows
    ob = L.grid_obj("pc_groin", K.coll, rows, K.m["gear"])
    L.orient_grid_outward(ob, V((0, 0.1, z_bot - 0.08)))
    L.finish(ob, bevel=0.005, segs=2, angle=40, solidify=0.016, sol_offset=1.0)
    L.uv_box(ob, L.REG_FABRIC, world=0.3)
    zt = z_bot - 0.01

    def fn(o, zt=zt):
        L.clear_groups(o)
        gh = o.vertex_groups.new(name="DEF-hips")
        gl = o.vertex_groups.new(name="DEF-thigh.L")
        gr = o.vertex_groups.new(name="DEF-thigh.R")
        for vtx in o.data.vertices:
            z = (o.matrix_world @ vtx.co).z
            t = L.clamp((zt - z) / 0.16, 0, 1) ** 1.3
            wt = 0.28 * t
            gh.add([vtx.index], 1 - 2 * wt, 'REPLACE')
            gl.add([vtx.index], wt, 'REPLACE')
            gr.add([vtx.index], wt, 'REPLACE')
    return [T(ob, ("custom", fn))]


# ---------------------------------------------------------------------------------------------
def chest_rig(K, v, minimal=False):
    """v1 light chest rig (with chest-mounted tablet) / v3 minimalist rig. H-harness + side strap."""
    out = []
    lv = torso_levels(K)
    m = K.m
    W = 0.115 if not minimal else 0.095
    z0 = lv["s2"] + (0.005 if not minimal else 0.03)
    z1 = z0 + (0.17 if not minimal else 0.12)
    pl = Plate(K.probe_all, -1, W, z0, z1, 0.010, 0.016, corner=0.025, nx=9, nz=6)
    po, rows = pl.build(K, "cr_panel", m["gear"], bevel=0.005)
    L.uv_box(po, L.REG_FABRIC, world=0.3)
    out.append(T(po, ("transfer", CHEST, CHEST_REMAP, "DEF-spine.002")))
    # pouches
    if not minimal:
        for k, x in enumerate((-0.072, 0.0, 0.072)):
            M = pl.frame(x, z0 + 0.06, 0.016)
            out.append(T(pouch_join(K, "cr_mag%d" % k, M, 0.062, 0.10, 0.034, flap=False, mag_tops=1),
                         ("anchor", pl.point(x, z0 + 0.06), CHEST, CHEST_REMAP)))
        # chest tablet (EUD) folded down: screen glows with the slot accent
        M = pl.frame(0, z1 - 0.010, 0.016) @ Matrix.Translation((0, 0.035, 0.0))
        tb = L.rbox("cr_tab", K.coll, 0.15, 0.090, 0.014, r=0.006, segs=2, mat=m["gear"],
                    M=M @ Matrix.Translation((0, 0, 0.007)) @ Matrix.Rotation(R(18), 4, 'X'))
        L.uv_solid(tb, "polymer")
        scr = L.rbox("cr_scr", K.coll, 0.125, 0.068, 0.003, r=0.002, segs=1, mat=m["accent"],
                     M=M @ Matrix.Translation((0, 0, 0.0145)) @ Matrix.Rotation(R(18), 4, 'X'))
        L.uv_strip(scr)
        bez = L.rbox("cr_bez", K.coll, 0.155, 0.012, 0.018, r=0.004, segs=2, mat=m["gold"],
                     M=M @ Matrix.Translation((0, -0.046, 0.002)) @ Matrix.Rotation(R(18), 4, 'X'))
        L.uv_strip(bez)
        out.append(T(L.join([tb, scr, bez], "cr_tabj"), ("anchor", pl.point(0, z1), CHEST, CHEST_REMAP)))
    else:
        for k, x in enumerate((-0.04, 0.04)):
            M = pl.frame(x, z0 + 0.052, 0.016)
            out.append(T(pouch_join(K, "cr_mag%d" % k, M, 0.066, 0.092, 0.030, flap=False, mag_tops=1),
                         ("anchor", pl.point(x, z0 + 0.052), CHEST, CHEST_REMAP)))
        M = pl.frame(0, z1 - 0.005, 0.016)
        out.append(T(L.join([patch_on(K, "cr_ins", M, 0.040, 0.040, region=L.REG_INSIGNIA)], "cr_insj"),
                     ("anchor", pl.point(0, z1), CHEST, CHEST_REMAP)))
    # accent stitch line along the bottom
    zb = z0 + 0.008
    wb = pl.half_width(zb) - 0.012
    gp = [pl.point(-wb + 2 * wb * i / 8.0, zb, 0.0165) for i in range(9)]
    gu = [pl.normal(-wb + 2 * wb * i / 8.0, zb) for i in range(9)]
    out.append(T(accent_bar(K, "cr_glow", gp, gu, 0.006, 0.0025), ("transfer", CHEST, CHEST_REMAP, "DEF-spine.002")))
    # H harness: shoulder straps from panel top corners over shoulders down the back to the side strap
    P = K.probe_all
    zs = z0 + 0.03  # side strap height
    for s in (1, -1):
        x = s * (W - 0.03)
        yf = pl.point(x, z1).y
        bh = P.first_hit(V((x * 0.8, 0.7, lv["s3"])), V((0, -1, 0)), 1.4, reject_arms=True)
        yb = bh[0].y if bh else 0.1
        pts, nrms = shoulder_strap_path(K, x * 0.85, yf + 0.004, z1 - 0.01, yb, lv["s3"] + 0.04, 0.004, n=12)
        # continue down the back
        guesses = [V((x * 0.75, yb + 0.02, L.lerp(lv["s3"] + 0.02, zs + 0.01, t))) for t in (0.25, 0.5, 0.75, 1.0)]
        p2, n2 = surface_path(K, guesses, 0.004, smooth=0)
        pts2, nrms2 = pts + p2, nrms + n2
        for _ in range(2):
            pts2 = [pts2[0]] + [(pts2[i - 1] + pts2[i] * 2 + pts2[i + 1]) * 0.25 for i in range(1, len(pts2) - 1)] + [pts2[-1]]
        out.append(T(strap(K, "cr_h%d" % s, pts2, nrms2, 0.036 if not minimal else 0.028, 0.006, m["gear"]),
                     ("transfer", TORSO, TORSO_REMAP, "DEF-spine.003")))
        bq = L.frame_matrix(pts[1] + nrms[1] * 0.008, V((1, 0, 0)), (pts[2] - pts[0]).normalized(), nrms[1])
        out.append(T(buckle(K, "cr_buck%d" % s, bq, 0.026, 0.018), ("anchor", pts[1], TORSO, TORSO_REMAP)))
    # side/back strap ring (thin)
    sb, rings = ring_band(K, "cr_side", [zs - 0.012, zs + 0.012], 0.004, 0.005, m["gear"], th0=20, th1=340, n=30,
                          stiff=False)
    L.uv_box(sb, L.REG_FABRIC, world=0.3)
    out.append(T(sb, ("transfer", CHEST, CHEST_REMAP, "DEF-spine.002")))
    # back X-cross pad
    bh = P.first_hit(V((0, 0.7, (lv["s3"] + zs) * 0.5)), V((0, -1, 0)), 1.4, reject_arms=True)
    if bh:
        Mx = L.frame_matrix(bh[0] + bh[1] * 0.006, V((-1, 0, 0)), V((0, 0, 1)), bh[1])
        xp = L.rbox("cr_xpad", K.coll, 0.07, 0.07, 0.008, r=0.004, segs=2, mat=m["gear"],
                    M=Mx @ Matrix.Translation((0, 0, 0.004)) @ Matrix.Rotation(R(45), 4, 'Z'))
        L.uv_solid(xp, "polymer")
        out.append(T(xp, ("anchor", bh[0], TORSO, TORSO_REMAP)))
    return out


# ---------------------------------------------------------------------------------------------
def battle_belt(K, heavy=False, slim=False):
    out = []
    m = K.m
    P = K.probe_all
    lv = torso_levels(K)
    zb = lv["hips"] + (0.055 if not slim else 0.045)
    hh = 0.055 if not slim else 0.040
    zs = [zb - hh * 0.5, zb, zb + hh * 0.5]
    belt, rings = ring_band(K, "bb_belt", zs, 0.006, 0.014 if not slim else 0.008, m["gear"], n=30, stiff=True)
    L.uv_box(belt, L.REG_MOLLE if not slim else L.REG_FABRIC, world=0.24)
    out.append(T(belt, BELT_SKIN))
    c, rs = rings[1]
    thick = 0.014 if not slim else 0.008
    # inner/upper edge piping in gold? -> keep belt edge gold stitch line at top (thin)
    edge_pts, edge_up = [], []
    for i in range(31):
        th = 2 * math.pi * i / 30
        p, n, t = band_point(K, c, rs, th, zs[-1] - 0.004, 0.006 + thick + 0.0005)
        edge_pts.append(p)
        edge_up.append(n)
    if not slim:
        ed = L.sweep("bb_edge", K.coll, edge_pts[:-1], edge_up[:-1], [(0.002, 0.0), (0.002, 0.0025), (-0.002, 0.0025), (-0.002, 0.0)],
                     m["gold"], closed=True)
        L.uv_strip(ed)
        out.append(T(ed, BELT_SKIN))
    # cobra buckle front
    p, n, t = band_point(K, c, rs, 0.0, zb, 0.006 + thick)
    Mb = L.frame_matrix(p, V((1, 0, 0)), V((0, 0, 1)), n)
    bk = L.rbox("bb_buckle", K.coll, 0.055, 0.044 if not slim else 0.034, 0.010, r=0.004, segs=2, mat=m["gold"],
                M=Mb @ Matrix.Translation((0, 0, 0.005)))
    L.uv_strip(bk)
    bk2 = L.rbox("bb_buckle2", K.coll, 0.022, 0.030 if not slim else 0.022, 0.006, r=0.002, segs=1, mat=m["gear"],
                 M=Mb @ Matrix.Translation((0, 0, 0.011)))
    L.uv_solid(bk2, "gunmetal")
    out.append(T(L.join([bk, bk2], "bb_buckj"), ("rigid", "DEF-hips")))

    def frame_at(thd, dz=0.0, lift=0.0):
        p, n, t = band_point(K, c, rs, R(thd), zb + dz, 0.006 + thick + lift)
        return L.frame_matrix(p, V((0, 0, 1)).cross(n), V((0, 0, 1)), n), p

    if slim:
        return out, (c, rs, zb, thick)
    # pistol mag pouches front-left (base plates up)
    for k, thd in enumerate((38, 52)):
        M, p = frame_at(thd, -0.012)
        out.append(T(pouch_join(K, "bb_pmag%d" % k, M, 0.040, 0.075, 0.026, flap=False, mag_tops=1, molle=False),
                     ("rigid", "DEF-hips")))
    # holster right hip (polymer shell + pistol grip)
    M, p = frame_at(-96, -0.035)
    hol = L.rbox("bb_hol", K.coll, 0.050, 0.17, 0.040, r=0.012, segs=2, mat=m["gear"], taper=0.05,
                 M=M @ Matrix.Translation((0.0, -0.035, 0.020)) @ Matrix.Rotation(R(-8), 4, 'Z'))
    L.uv_solid(hol, "polymer")
    grip = L.rbox("bb_grip", K.coll, 0.032, 0.085, 0.030, r=0.008, segs=2, mat=m["gear"],
                  M=M @ Matrix.Translation((0.028, 0.065, 0.020)) @ Matrix.Rotation(R(-24), 4, 'Z'))
    L.uv_solid(grip, "graphite")
    hood = L.rbox("bb_hood", K.coll, 0.046, 0.022, 0.046, r=0.008, segs=2, mat=m["gear"],
                  M=M @ Matrix.Translation((0.0, 0.050, 0.022)))
    L.uv_solid(hood, "gunmetal")
    pl = L.rbox("bb_hplate", K.coll, 0.010, 0.020, 0.006, r=0.002, segs=1, mat=m["gold"],
                M=M @ Matrix.Translation((0.0, 0.040, 0.046)))
    L.uv_strip(pl)
    hj = L.join([hol, grip, hood, pl], "bb_holj")

    def hol_fn(o, ztop=zb):
        L.clear_groups(o)
        gh = o.vertex_groups.new(name="DEF-hips")
        gt = o.vertex_groups.new(name="DEF-thigh.R")
        for vtx in o.data.vertices:
            z = (o.matrix_world @ vtx.co).z
            t = L.clamp((ztop - 0.03 - z) / 0.15, 0, 1)
            wt = 0.35 * t
            gh.add([vtx.index], 1 - wt, 'REPLACE')
            gt.add([vtx.index], wt, 'REPLACE')
    out.append(T(hj, ("custom", hol_fn)))
    # dump pouch back-left, IFAK back-right (accent cross), tourniquet holder
    M, p = frame_at(150, -0.02)
    dp = L.rbox("bb_dump", K.coll, 0.11, 0.09, 0.040, r=0.014, segs=2, mat=m["gear"], bulge=0.012,
                M=M @ Matrix.Translation((0, -0.01, 0.02)))
    L.uv_box(dp, L.REG_FABRIC, world=0.26)
    out.append(T(dp, ("rigid", "DEF-hips")))
    M, p = frame_at(-150, -0.012)
    ifk = pouch(K, "bb_ifak", M, 0.12, 0.075, 0.045, flap=True)
    cr1 = L.rbox("bb_cross1", K.coll, 0.030, 0.008, 0.003, r=0.001, segs=1, mat=m["accent"],
                 M=M @ Matrix.Translation((0, -0.008, 0.047)))
    cr2 = L.rbox("bb_cross2", K.coll, 0.008, 0.030, 0.003, r=0.001, segs=1, mat=m["accent"],
                 M=M @ Matrix.Translation((0, -0.008, 0.047)))
    L.uv_strip(cr1)
    L.uv_strip(cr2)
    out.append(T(L.join(ifk + [cr1, cr2], "bb_ifakj"), ("rigid", "DEF-hips")))
    M, p = frame_at(-62, -0.01)
    tq = L.rbox("bb_tq", K.coll, 0.036, 0.085, 0.032, r=0.008, segs=2, mat=m["gear"],
                M=M @ Matrix.Translation((0, -0.01, 0.016)))
    L.uv_solid(tq, "polymer")
    tqb = L.rbox("bb_tqb", K.coll, 0.040, 0.010, 0.036, r=0.003, segs=1, mat=m["gear"],
                 M=M @ Matrix.Translation((0, 0.012, 0.016)))
    L.uv_solid(tqb, "rubber")
    out.append(T(L.join([tq, tqb], "bb_tqj"), ("rigid", "DEF-hips")))
    return out, (c, rs, zb, thick)


# ---------------------------------------------------------------------------------------------
def limb_ring(K, bone, t, offset, n=24, only=None):
    """Radii around a limb bone at fraction t along it. Returns (center, axis, basis u, basis w, radii)."""
    P = K.probe_all
    a0, a1 = P.head(bone), P.tail(bone)
    axis = (a1 - a0).normalized()
    c = a0.lerp(a1, t)
    u = V((0, -1, 0)) if abs(axis.y) < 0.9 else V((0, 0, 1))
    u = (u - axis * u.dot(axis)).normalized()  # front
    w = axis.cross(u).normalized()
    rs = []
    for i in range(n):
        ph = 2 * math.pi * i / n
        d = u * math.cos(ph) + w * math.sin(ph)
        r = P.cast_in(c, d, 0.2, reject=None if only is None else None)
        if only is not None:
            h = P.first_hit(c + d * 0.2, -d, 0.2, only=only)
            r = (h[0] - c).dot(d) if h else None
        rs.append(r)
    good = [r for r in rs if r]
    avg = sum(good) / len(good) if good else 0.06
    rs = [r if r else avg for r in rs]
    return c, axis, u, w, L.smooth_ring(rs, 2)


def limb_band(K, name, bone, t0, t1, offset, thick, mat, only=None, nrows=2, n=14):
    rows = []
    for j in range(nrows):
        t = t0 + (t1 - t0) * j / max(1, nrows - 1)
        c, axis, u, w, rs = limb_ring(K, bone, t, offset, n=n, only=only)
        row = []
        for i in range(n):
            ph = 2 * math.pi * i / n
            d = u * math.cos(ph) + w * math.sin(ph)
            row.append(c + d * (rs[i] + offset))
        rows.append(row)
    ob = L.grid_obj(name, K.coll, rows, mat, closed_u=True)
    c0 = K.probe_all.head(bone).lerp(K.probe_all.tail(bone), (t0 + t1) * 0.5)
    L.orient_grid_outward(ob, c0)
    L.finish(ob, bevel=0.002, segs=1, angle=40, solidify=thick, sol_offset=1.0)
    return ob


def knee_pads(K):
    out = []
    P = K.probe_all
    for s in (1, -1):
        sfx = ".L" if s > 0 else ".R"
        knee = P.head("DEF-shin" + sfx)
        shin_axis = (P.tail("DEF-shin" + sfx) - knee).normalized()
        only = {"DEF-shin" + sfx, "DEF-thigh" + sfx}
        # sample the front of the knee, then make a rigid ellipsoidal cap enclosing it
        samples = []
        for j in range(7):
            dz = -0.075 + 0.15 * j / 6.0
            c = knee + V((0, 0, dz))
            for i in range(9):
                ph = R(-80 + 160 * i / 8.0)
                d = V((math.sin(ph) * s * 0 + math.sin(ph), -math.cos(ph), 0))
                h = P.first_hit(c + d * 0.25, -d, 0.25, only=only)
                if h:
                    samples.append((dz, ph, (h[0] - c).dot(d)))
        rmax = max(x[2] for x in samples) if samples else 0.06
        rows = []
        NJ, NI = 6, 7
        for j in range(NJ):
            dz = -0.055 + 0.115 * j / (NJ - 1)
            row = []
            for i in range(NI):
                ph = R(-62 + 124 * i / (NI - 1))
                d = V((math.sin(ph), -math.cos(ph), 0))
                loc = [x[2] for x in samples if abs(x[0] - dz) < 0.03 and abs(x[1] - ph) < R(25)]
                r = max(loc) if loc else rmax
                dome = 0.007 * math.cos(math.pi * (dz - 0.0025) / 0.13) * math.cos(ph * 0.8)
                row.append(knee + V((0, 0, dz)) + d * (max(r, rmax * 0.9) + 0.005 + dome))
            rows.append(row)
        # smooth rows/cols for rigid cap look
        for _ in range(2):
            rows = [[(rows[j][i] * 4 + rows[max(0, j - 1)][i] + rows[min(NJ - 1, j + 1)][i] + rows[j][max(0, i - 1)] +
                      rows[j][min(NI - 1, i + 1)]) / 8.0 for i in range(NI)] for j in range(NJ)]
        cap = L.grid_obj("kp_cap%d" % s, K.coll, rows, K.m["gear"])
        L.orient_grid_outward(cap, knee + V((0, 0.05, 0)))
        L.finish(cap, bevel=0.004, segs=2, angle=35, solidify=0.012, sol_offset=1.0)
        L.uv_solid(cap, "polymer")
        # gold logo plate + accent strip
        mid = rows[2][3]
        n = (mid - (knee + V((0, 0.0, 0)))).normalized()
        n = V((n.x, n.y, 0)).normalized()
        Ml = L.frame_matrix(mid + n * 0.0135, V((1, 0, 0)), V((0, 0, 1)), n)
        lg = L.rbox("kp_logo%d" % s, K.coll, 0.030, 0.012, 0.003, r=0.0012, segs=1, mat=K.m["gold"],
                    M=Ml @ Matrix.Translation((0, 0.022, 0.0)))
        L.uv_strip(lg)
        ac = L.rbox("kp_acc%d" % s, K.coll, 0.040, 0.004, 0.003, r=0.001, segs=1, mat=K.m["accent"],
                    M=Ml @ Matrix.Translation((0, -0.024, 0.0)))
        L.uv_strip(ac)
        # padded fabric backing ring + lower strap on shin
        lo = limb_band(K, "kp_strap%d" % s, "DEF-shin" + sfx, 0.14, 0.20, 0.004, 0.005, K.m["gear"],
                       only={"DEF-shin" + sfx})
        L.uv_box(lo, L.REG_FABRIC, world=0.3)
        # cap follows the body's own knee-front blend (thigh/shin) so it tracks the kneecap when
        # the leg folds instead of standing off it (rigid-on-shin floated in Sitting/Crouch)
        out.append(T(L.join([cap, lg, ac], "kp%d" % s),
                     ("anchor", mid.copy(), {"DEF-shin" + sfx, "DEF-thigh" + sfx}, {})))
        out.append(T(lo, ("rigid", "DEF-shin" + sfx)))
        up = limb_band(K, "kp_ustrap%d" % s, "DEF-thigh" + sfx, 0.80, 0.86, 0.004, 0.005, K.m["gear"],
                       only={"DEF-thigh" + sfx})
        L.uv_box(up, L.REG_FABRIC, world=0.3)
        out.append(T(up, ("rigid", "DEF-thigh" + sfx)))
    return out


def thigh_rig(K, belt_info=None):
    """v2: right drop-leg platform with two mag pouches, thigh straps, belt hanger."""
    out = []
    P = K.probe_all
    bone = "DEF-thigh.R"
    only = {bone, "DEF-hips"}
    a0, a1 = P.head(bone), P.tail(bone)
    rows = []
    for j in range(6):
        t = 0.22 + 0.30 * j / 5.0
        c, axis, u, w, rs = limb_ring(K, bone, t, 0.0, n=32, only={bone})
        row = []
        for i in range(7):
            # outer side of right thigh: around -X (w points?) -> choose directions spanning outer/front
            ph = R(-95 + 70 * i / 6.0)  # relative to front u, toward -X side
            d = u * math.cos(ph) + (-V((1, 0, 0))) * -math.sin(ph) * -1
            d = (u * math.cos(ph) + V((1, 0, 0)) * math.sin(ph)).normalized()
            h = P.first_hit(c + d * 0.25, -d, 0.25, only={bone})
            r = (h[0] - c).dot(d) if h else 0.08
            row.append((c, d, r))
        rows.append(row)
    rmax = max(r for row in rows for (_, _, r) in row)
    grid = [[c + d * (max(r, rmax * 0.9) + 0.010) for (c, d, r) in row] for row in rows]
    pl = L.grid_obj("tr_plat", K.coll, grid, K.m["gear"])
    L.orient_grid_outward(pl, a0.lerp(a1, 0.37))
    L.finish(pl, bevel=0.004, segs=1, angle=40, solidify=0.012, sol_offset=1.0)
    L.uv_box(pl, L.REG_MOLLE, world=0.26)
    parts = [pl]
    # pouches on the platform
    for k, (jj, ii) in enumerate(((3, 2), (3, 5))):
        p = grid[jj][ii]
        c = rows[jj][ii][0]
        n = (p - c).normalized()
        M = L.frame_matrix(p + n * 0.012, n.cross(V((0, 0, 1))) * -1, V((0, 0, 1)), n)
        parts += pouch(K, "tr_mag%d" % k, M, 0.060, 0.11, 0.034, flap=True)
    straps = []
    for k, t in enumerate((0.26, 0.48)):
        sb = limb_band(K, "tr_strap%d" % k, bone, t, t + 0.06, 0.004, 0.005, K.m["gear"], only={bone})
        L.uv_box(sb, L.REG_FABRIC, world=0.3)
        straps.append(sb)
        # gold buckle on the inner front
        c, axis, u, w, rs = limb_ring(K, bone, t + 0.03, 0.0, n=24, only={bone})
        p = c + u * (rs[0] + 0.009)
        Mb = L.frame_matrix(p, V((1, 0, 0)), V((0, 0, 1)), u)
        straps.append(buckle(K, "tr_buck%d" % k, Mb, 0.024, 0.020))
    pj = L.join(parts + straps, "tr_rig")
    out.append(T(pj, ("transfer", {bone, "DEF-hips"}, {"DEF-shin.R": bone}, bone)))
    # hanger strap from belt down to the platform top
    top = grid[-1][3]
    lv = torso_levels(K)
    zb = belt_info[2] if belt_info else lv["hips"] + 0.05
    g0 = V((top.x, top.y, zb - 0.02))
    pts, nrms = surface_path(K, [g0.lerp(top + V((0, 0, 0.01)), t) for t in (0, 0.25, 0.5, 0.75, 1.0)], 0.006,
                             smooth=1)
    hs = strap(K, "tr_hanger", pts, nrms, 0.040, 0.006, K.m["gear"])
    out.append(T(hs, ("transfer", {bone, "DEF-hips"}, {"DEF-shin.R": bone, "DEF-spine.001": "DEF-hips"}, "DEF-hips")))
    return out


# ---------------------------------------------------------------------------------------------
def antenna_pack(K, name="ap"):
    """v1 back comms pack with two whip antennas (rigid on DEF-spine.003)."""
    P = K.probe_all
    lv = torso_levels(K)
    z = lv["s3"] + 0.035
    h = P.first_hit(V((0, 0.7, z)), V((0, -1, 0)), 1.4, reject_arms=True)
    p = h[0] if h else V((0, 0.15, z))
    n = V((0, 1, 0))
    M = L.frame_matrix(p + n * 0.018, V((-1, 0, 0)), V((0, 0, 1)), n)
    parts = []
    body = L.rbox(name + "_body", K.coll, 0.19, 0.22, 0.070, r=0.016, segs=3, mat=K.m["gear"], bulge=0.006,
                  M=M @ Matrix.Translation((0, 0, 0.035)))
    L.uv_box(body, L.REG_MOLLE, world=0.24)
    lid = L.rbox(name + "_lid", K.coll, 0.18, 0.055, 0.074, r=0.014, segs=2, mat=K.m["gear"],
                 M=M @ Matrix.Translation((0, 0.085, 0.037)))
    L.uv_solid(lid, "graphite")
    parts += [body, lid]
    led = L.rbox(name + "_led", K.coll, 0.12, 0.006, 0.004, r=0.0015, segs=1, mat=K.m["accent"],
                 M=M @ Matrix.Translation((0, 0.05, 0.073)))
    L.uv_strip(led)
    parts.append(led)
    ins = patch_on(K, name + "_ins", M @ Matrix.Translation((0, -0.03, 0.072)), 0.06, 0.06, region=L.REG_INSIGNIA)
    parts.append(ins)
    tips = []
    for s in (1, -1):
        base = M @ V((s * 0.065, 0.112, 0.045))
        gb = L.cyl(name + "_ab%d" % s, K.coll, 0.010, 0.018, verts=12, r=0.002, segs=1, mat=K.m["gold"],
                   M=L.frame_matrix(base, V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))))
        L.uv_strip(gb)
        parts.append(gb)
        pts = []
        L_ = 0.36 if s > 0 else 0.30
        for i in range(9):
            t = i / 8.0
            pts.append(base + V((s * 0.02 * t, 0.06 * t * t + 0.02 * t, L_ * t)))
        a = L.sweep(name + "_whip%d" % s, K.coll, pts, [V((0, 1, 0))] * 9,
                    L.circle_profile(0.0045, 6), K.m["gear"], scale=[1.0 - 0.55 * i / 8.0 for i in range(9)])
        L.uv_solid(a, "rubber")
        tip = L.cyl(name + "_tip%d" % s, K.coll, 0.005, 0.012, verts=8, r=0.002, segs=1, mat=K.m["accent"],
                    M=L.frame_matrix(pts[-1], V((1, 0, 0)), V((0, 1, 0)), (pts[-1] - pts[-2]).normalized()))
        L.uv_strip(tip)
        parts += [a, tip]
    # cable to the left shoulder
    s_top = M @ V((-0.08, 0.06, 0.03))
    lv_ = torso_levels(K)
    cg = [s_top, V((0.11, 0.07, lv_["neck"] - 0.005)), V((0.12, -0.02, lv_["neck"] + 0.005)),
          V((0.11, -0.10, lv_["s3"] + 0.08))]
    guesses = [cg[0].lerp(cg[1], t) for t in (0, 0.5)] + [cg[1].lerp(cg[2], t) for t in (0, 0.5)] + \
              [cg[2].lerp(cg[3], t) for t in (0, 0.5, 1.0)]
    pts, nrms = surface_path(K, guesses, 0.022, smooth=2)
    pts[0] = s_top
    cb = L.sweep(name + "_cable", K.coll, pts, nrms, L.circle_profile(0.004, 6), K.m["gear"])
    L.uv_solid(cb, "rubber")
    obj = L.join(parts, name)
    return [T(obj, ("rigid", "DEF-spine.003")), T(cb, ("transfer", TORSO, TORSO_REMAP, "DEF-spine.003"))]


def med_kit(K, v):
    """v4: sling med bag (right shoulder -> left hip), trauma pouches on the sling, armband (left arm)."""
    out = []
    P = K.probe_all
    lv = torso_levels(K)
    # sling path: from right shoulder top, diagonally across chest to left hip, around the back
    xs = -0.09
    top_h = P.first_hit(V((xs, 0.0, lv["neck"] + 0.4)), V((0, 0, -1)), 0.8, reject_arms=True,
                        reject={"DEF-head", "DEF-neck"})
    top = top_h[0] if top_h else V((xs, 0.0, lv["neck"]))
    hipL = V((0.17, 0.0, lv["hips"] + 0.06))
    fr = []
    for i in range(13):
        t = i / 12.0
        x = L.lerp(xs, 0.15, t)
        z = L.lerp(top.z, lv["hips"] + 0.08, t)
        h = P.first_hit(V((x, -0.7, z)), V((0, 1, 0)), 1.4, reject_arms=True)
        fr.append(h[0] if h else V((x, -0.12, z)))
    bk = []
    for i in range(1, 12):
        t = i / 12.0
        x = L.lerp(0.15, xs, t)
        z = L.lerp(lv["hips"] + 0.08, top.z, t)
        h = P.first_hit(V((x, 0.7, z)), V((0, -1, 0)), 1.4, reject_arms=True)
        bk.append(h[0] if h else V((x, 0.12, z)))
    guesses = [top + V((0, 0, 0.01))] + fr + [hipL + V((0.03, 0, 0))] + bk
    pts, nrms = surface_path(K, guesses, 0.008, smooth=3)
    pts.append(pts[0])
    nrms.append(nrms[0])
    sl = strap(K, "mk_sling", pts[:-1], nrms[:-1], 0.040, 0.007, K.m["gear"], closed=True)
    out.append(T(sl, ("transfer", TORSO | {"DEF-hips"}, dict(TORSO_REMAP, **{"DEF-hips": "DEF-hips"}),
                      "DEF-spine.002")))
    # gold slider buckle at chest
    k = 4
    Mq = L.frame_matrix(pts[k] + nrms[k] * 0.012, (pts[k + 1] - pts[k - 1]).normalized().cross(nrms[k]),
                        (pts[k + 1] - pts[k - 1]).normalized(), nrms[k])
    out.append(T(buckle(K, "mk_buck", Mq, 0.046, 0.022), ("anchor", pts[k], TORSO, TORSO_REMAP)))
    # trauma pouches on the sling (chest)
    for j, k in enumerate((6, 9)):
        t_ = (pts[k + 1] - pts[k - 1]).normalized()
        Mt = L.frame_matrix(pts[k] + nrms[k] * 0.014, t_.cross(nrms[k]), t_, nrms[k])
        tp = pouch(K, "mk_tp%d" % j, Mt @ Matrix.Rotation(R(90), 4, 'Z'), 0.075, 0.045, 0.030, flap=True,
                   molle=False)
        c1 = L.rbox("mk_tc1%d" % j, K.coll, 0.018, 0.005, 0.002, r=0.0008, segs=1, mat=K.m["accent"],
                    M=Mt @ Matrix.Rotation(R(90), 4, 'Z') @ Matrix.Translation((0, -0.004, 0.031)))
        c2 = L.rbox("mk_tc2%d" % j, K.coll, 0.005, 0.018, 0.002, r=0.0008, segs=1, mat=K.m["accent"],
                    M=Mt @ Matrix.Rotation(R(90), 4, 'Z') @ Matrix.Translation((0, -0.004, 0.031)))
        L.uv_strip(c1)
        L.uv_strip(c2)
        out.append(T(L.join(tp + [c1, c2], "mk_tpj%d" % j), ("anchor", pts[k], TORSO, TORSO_REMAP)))
    # bag on the left hip, slightly back
    c, rs = P.ring(lv["hips"] + 0.03, n=64)
    rs = L.smooth_ring(rs, 3)
    p, n, t = band_point(K, c, rs, R(105), lv["hips"] - 0.01, 0.012)
    Mb = L.frame_matrix(p, V((0, 0, 1)).cross(n), V((0, 0, 1)), n)
    bag = L.rbox("mk_bag", K.coll, 0.24, 0.17, 0.10, r=0.03, segs=3, mat=K.m["gear"], bulge=0.012,
                 M=Mb @ Matrix.Translation((0, 0, 0.05)))
    L.uv_box(bag, L.REG_FABRIC, world=0.28)
    lid = L.rbox("mk_lid", K.coll, 0.245, 0.06, 0.104, r=0.025, segs=2, mat=K.m["gear"],
                 M=Mb @ Matrix.Translation((0, 0.06, 0.053)))
    L.uv_box(lid, L.REG_MOLLE, world=0.26)
    cr1 = L.rbox("mk_bc1", K.coll, 0.060, 0.018, 0.004, r=0.0015, segs=1, mat=K.m["accent"],
                 M=Mb @ Matrix.Translation((0, -0.025, 0.1035)))
    cr2 = L.rbox("mk_bc2", K.coll, 0.018, 0.060, 0.004, r=0.0015, segs=1, mat=K.m["accent"],
                 M=Mb @ Matrix.Translation((0, -0.025, 0.1035)))
    L.uv_strip(cr1)
    L.uv_strip(cr2)
    zips = []
    for s in (1, -1):
        z = L.rbox("mk_zip%d" % s, K.coll, 0.007, 0.022, 0.004, r=0.0015, segs=1, mat=K.m["gold"],
                   M=Mb @ Matrix.Translation((s * 0.10, 0.02, 0.105)))
        L.uv_strip(z)
        zips.append(z)
    bj = L.join([bag, lid, cr1, cr2] + zips, "mk_bagj")

    def bag_fn(o):
        L.clear_groups(o)
        gh = o.vertex_groups.new(name="DEF-hips")
        gt = o.vertex_groups.new(name="DEF-thigh.L")
        for vtx in o.data.vertices:
            gh.add([vtx.index], 0.85, 'REPLACE')
            gt.add([vtx.index], 0.15, 'REPLACE')
    out.append(T(bj, ("custom", bag_fn)))
    # armband on the left upper arm (accent cross)
    ab = limb_band(K, "mk_arm", "DEF-upper_arm.L", 0.30, 0.52, 0.004, 0.004, K.m["gear"],
                   only={"DEF-upper_arm.L", "DEF-shoulder.L"}, nrows=3)
    L.uv_box(ab, L.REG_FABRIC, world=0.3)
    c0, axis, u, w, rs = limb_ring(K, "DEF-upper_arm.L", 0.41, 0.0, n=24, only={"DEF-upper_arm.L", "DEF-shoulder.L"})
    # patch on the outer-front side (up = -Y front?) put it on the side facing front-down... use u (front)
    rr = max(rs) + 0.009
    pz = c0 + u * rr
    Ma = L.frame_matrix(pz, axis, V((0, 0, 1)).cross(axis) if abs(axis.z) < 0.9 else V((1, 0, 0)), u)
    Ma = L.frame_matrix(pz, axis, axis.cross(u), u)
    pa = L.rbox("mk_apatch", K.coll, 0.05, 0.05, 0.003, r=0.0015, segs=1, mat=K.m["gear"],
                M=Ma @ Matrix.Translation((0, 0, 0.0015)))
    L.uv_solid(pa, "white")
    a1 = L.rbox("mk_ac1", K.coll, 0.034, 0.010, 0.002, r=0.0008, segs=1, mat=K.m["accent"],
                M=Ma @ Matrix.Translation((0, 0, 0.0035)))
    a2 = L.rbox("mk_ac2", K.coll, 0.010, 0.034, 0.002, r=0.0008, segs=1, mat=K.m["accent"],
                M=Ma @ Matrix.Translation((0, 0, 0.0035)))
    L.uv_strip(a1)
    L.uv_strip(a2)
    out.append(T(L.join([ab, pa, a1, a2], "mk_armband"), ("rigid", "DEF-upper_arm.L")))
    return out
