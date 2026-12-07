"""gear_heads.py - procedural head gear fitted to a HeadFit (egg ellipsoid enclosing head + hair).

Each builder returns ONE joined, skinned-ready object (vertex group DEF-head = 1.0 applied by caller).
Azimuth a: 0 = front (-Y), +90 = character left (+X). Elevation e in degrees.
"""
import math
from mathutils import Vector, Matrix
import gear_lib as L

V = Vector
R = math.radians


def keyed(keys, x):
    """Smooth (cosine) interpolation over sorted (x, y) keys."""
    if x <= keys[0][0]:
        return keys[0][1]
    for (x0, y0), (x1, y1) in zip(keys, keys[1:]):
        if x0 <= x <= x1:
            t = (x - x0) / (x1 - x0)
            t = 0.5 - 0.5 * math.cos(math.pi * t)
            return y0 + (y1 - y0) * t
    return keys[-1][1]


def emin_from_keys(keys):
    return lambda adeg: keyed(keys, abs(((adeg + 180) % 360) - 180))


# ---------------------------------------------------------------------------------------------
def shell(K, name, emin_fn, mat, extra=0.012, thick=0.008, na=32, nr=8, e_top=86.0, scale=1.0,
          bevel=0.0025, rim_trim=None, trim_tile="rubber", t_pow=1.0):
    """Dome shell from the cut line emin_fn(a_deg) to the top; returns (shell_obj, trim_obj, rim_pts)."""
    hf = K.hf
    na = min(na, 28)
    nr = min(nr, 7)
    verts, faces = [], []
    for r in range(nr + 1):
        t = (r / nr) ** t_pow
        for i in range(na):
            adeg = 360.0 * i / na
            if adeg > 180:
                adeg -= 360
            e0 = emin_fn(adeg)
            e = e0 + (e_top - e0) * t
            verts.append(hf.point(R(adeg), R(e), extra, scale))
    for r in range(nr):
        for i in range(na):
            j = (i + 1) % na
            faces.append((r * na + i, r * na + j, (r + 1) * na + j, (r + 1) * na + i))
    pole = len(verts)
    verts.append(hf.point(0.0, R(90), extra, scale))
    top = nr * na
    for i in range(na):
        faces.append((top + i, top + (i + 1) % na, pole))
    ob = L.obj_from_pydata(name, verts, faces, K.coll, mat)
    L.orient_grid_outward(ob, hf.c)
    L.finish(ob, bevel=bevel, segs=1, angle=50, solidify=thick, sol_offset=1.0)
    rim = [V(verts[i]) for i in range(na)]
    trim = None
    if rim_trim:
        ups = [(p - hf.c).normalized() for p in rim]
        prof = L.rounded_rect_profile(rim_trim[0], thick + rim_trim[1], 0.003, 1)
        prof = [(x, y + thick * 0.5) for x, y in prof]
        trim = L.sweep(name + "_trim", K.coll, rim, ups, prof, K.m["gear"], closed=True)
        L.finish(trim, bevel=0, weighted=True)
        L.uv_solid(trim, trim_tile)
    return ob, trim, rim


def patch(K, name, a0, a1, e0, e1, na, ne, rad_fn, mat):
    """Grid patch on the head: point = c + dir(a,e) * rad_fn(a_deg, e_deg)."""
    hf = K.hf
    P = []
    for j in range(ne + 1):
        e = e0 + (e1 - e0) * j / ne
        row = []
        for i in range(na + 1):
            a = a0 + (a1 - a0) * i / na
            d = hf.dir(R(a), R(e))
            row.append(hf.c + d * rad_fn(a, e))
        P.append(row)
    ob = L.grid_obj(name, K.coll, P, mat)
    L.orient_grid_outward(ob, hf.c)
    return ob, P


def surf_frame(K, a, e, extra, scale=1.0, lift=0.0):
    """Frame on the shell surface: x = tangent along +azimuth, y = up-ish, z = outward normal."""
    hf = K.hf
    p = hf.point(R(a), R(e), extra + lift, scale)
    pa = hf.point(R(a + 1), R(e), extra + lift, scale)
    pe = hf.point(R(a), R(e + 1), extra + lift, scale)
    tx = (pa - p).normalized()
    ty = (pe - p).normalized()
    n = tx.cross(ty).normalized()
    if n.dot(p - hf.c) < 0:
        n = -n
    return L.frame_matrix(p, tx, ty, n)


def on_shell_sweep(K, name, pts_ae, extra, prof, mat, closed=False, scale=1.0):
    hf = K.hf
    pts, ups = [], []
    for a, e in pts_ae:
        d = hf.dir(R(a), R(e))
        pts.append(hf.c + d * hf.shell_r(d, extra, scale))
        ups.append(d)
    return L.sweep(name, K.coll, pts, ups, prof, mat, closed=closed)


def rail(K, side, e_mid, a0, a1, extra, name):
    s = 1 if side > 0 else -1
    pts = [(s * (a0 + (a1 - a0) * i / 10.0), e_mid + 3.0 * math.sin(math.pi * i / 10.0)) for i in range(11)]
    prof = L.rounded_rect_profile(0.016, 0.009, 0.003, 1)
    prof = [(x, y + 0.0045) for x, y in prof]
    ob = on_shell_sweep(K, name, pts, extra, prof, K.m["gear"])
    L.finish(ob, weighted=True)
    L.uv_solid(ob, "graphite")
    parts = [ob]
    # three rail stops / screws (gold)
    for i, f in enumerate((0.15, 0.5, 0.85)):
        a = s * (a0 + (a1 - a0) * f)
        M = surf_frame(K, a, e_mid + 3.0 * math.sin(math.pi * f), extra, lift=0.0095)
        c = L.cyl(name + "_scr%d" % i, K.coll, 0.0035, 0.003, verts=6, r=0.0, segs=1, mat=K.m["gold"], M=M)
        L.uv_strip(c)
        parts.append(c)
    return parts


def mount_box(K, name, a, e, extra, w, h, d, mat, tile=None, r=0.004, lift=0.0, tilt=0.0, taper=0.0):
    M = surf_frame(K, a, e, extra)
    M = M @ Matrix.Translation((0, 0, d * 0.5 + lift)) @ Matrix.Rotation(R(tilt), 4, 'X')
    ob = L.rbox(name, K.coll, w, h, d, r=r, segs=2, mat=mat, M=M, taper=taper)
    L.finish(ob, weighted=True)
    if tile:
        L.uv_solid(ob, tile)
    else:
        L.uv_strip(ob)
    return ob


def shell_patch(K, name, a_c, e_c, a_half, e_half, extra, tile="velcro", thick=0.0025):
    """Conformal velcro/loop patch lying on the shell (follows its curvature)."""
    hf = K.hf

    def rad(a, e):
        d = hf.dir(R(a), R(e))
        return hf.shell_r(d, extra + 0.0006)

    ob, P = patch(K, name, a_c - a_half, a_c + a_half, e_c - e_half, e_c + e_half, 4, 3, rad, K.m["gear"])
    L.finish(ob, bevel=0.0012, segs=1, angle=50, solidify=thick, sol_offset=1.0)
    L.uv_solid(ob, tile)
    return ob


def emissive_strip(K, name, pts_ae, extra, w=0.006, h=0.003):
    prof = L.rounded_rect_profile(w, h, 0.0012, 1)
    prof = [(x, y + h * 0.5) for x, y in prof]
    ob = on_shell_sweep(K, name, pts_ae, extra, prof, K.m["accent"])
    L.uv_strip(ob)
    return ob


# ---------------------------------------------------------------------------------------------
# Visors / lenses
# ---------------------------------------------------------------------------------------------
def face_scale(K, e_lo, e_hi):
    """Ratio (vs head ellipsoid) needed to clear the face between elevations e_lo..e_hi."""
    best = K.hf.k
    for ie, rr in K.hf.face_front.items():
        e = ie * 5
        if e_lo - 5 <= e <= e_hi + 5:
            best = max(best, rr)
    return best


def visor_sheet(K, name, a_half, e0, e1, clearance, thick=0.003, na=16, ne=7, bulge=0.0):
    hf = K.hf
    s = face_scale(K, e0, e1)

    def rad(a, e):
        d = hf.dir(R(a), R(e))
        f = math.cos(R(a) * 0.5) ** 2 * math.cos(R((e - (e0 + e1) * 0.5) * 1.2))
        return hf.ell(d) * s + clearance + bulge * f

    ob, P = patch(K, name, -a_half, a_half, e0, e1, na, ne, rad, K.m["visor"])
    L.finish(ob, bevel=0.0012, segs=1, angle=50, solidify=thick, sol_offset=1.0)
    L.uv_strip(ob)
    return ob, P, rad


# ---------------------------------------------------------------------------------------------
# Headset
# ---------------------------------------------------------------------------------------------
def headset(K, name, band="over", band_extra=0.02, cup_r=0.040, mic_side=1, band_e=None):
    hf = K.hf
    parts = []
    for s in (1, -1):
        # cup centre over the ear, slightly outside head ellipsoid
        d = hf.dir(R(90 * s), R(-14))
        base = hf.c + d * (hf.shell_r(d, 0.010))
        out = V((s, 0, 0))
        M = L.frame_matrix(base + out * 0.016, V((0, -1, 0)), V((0, 0, 1)), out)
        cup = L.cyl(name + "_cup%d" % s, K.coll, cup_r, 0.030, verts=16, r=0.008, segs=2, mat=K.m["gear"], M=M)
        L.finish(cup, weighted=True)
        L.uv_solid(cup, "polymer")
        seal = L.cyl(name + "_seal%d" % s, K.coll, cup_r * 0.96, 0.016, verts=16, r=0.007, segs=1,
                     mat=K.m["gear"], M=L.frame_matrix(base + out * 0.002, V((0, -1, 0)), V((0, 0, 1)), out))
        L.finish(seal, weighted=True)
        L.uv_solid(seal, "rubber")
        cap = L.cyl(name + "_cap%d" % s, K.coll, cup_r * 0.62, 0.008, verts=16, r=0.0025, segs=1,
                    mat=K.m["gear"], M=L.frame_matrix(base + out * 0.034, V((0, -1, 0)), V((0, 0, 1)), out))
        L.uv_solid(cap, "graphite")
        ring = L.cyl(name + "_ring%d" % s, K.coll, cup_r * 0.70, 0.004, verts=16, r=0.0, segs=1,
                     mat=K.m["accent"], M=L.frame_matrix(base + out * 0.0315, V((0, -1, 0)), V((0, 0, 1)), out))
        L.uv_strip(ring)
        # volume knob
        knob = L.cyl(name + "_knob%d" % s, K.coll, 0.006, 0.010, verts=10, r=0.0015, segs=1, mat=K.m["gold"],
                     M=L.frame_matrix(base + out * 0.02 + V((0, 0.012, 0.03)), V((1, 0, 0)), V((0, 1, 0)),
                                      V((0, 0, 1))))
        L.uv_strip(knob)
        parts += [cup, seal, cap, ring, knob]
    if band == "over":
        pts = []
        for i in range(13):
            a = -90 + 180 * i / 12.0
            pts.append((a, keyed([(0, band_e if band_e is not None else 80), (60, 40), (90, 2)], abs(a))))
        pts_w, ups = [], []
        for a, e in pts:
            d = hf.dir(R(a), R(e))
            pts_w.append(hf.c + d * hf.shell_r(d, band_extra))
            ups.append(d)
        # pull ends down into the cups
        pts_w[0] = pts_w[0] + V((0.014, 0, -0.03))
        pts_w[-1] = pts_w[-1] + V((-0.014, 0, -0.03))
        # sweep along azimuth -> rotate profile: band is wide along front/back direction
        prof = L.rounded_rect_profile(0.022, 0.007, 0.0025, 1)
        b = L.sweep(name + "_band", K.coll, pts_w, ups, prof, K.m["gear"])
        L.finish(b, weighted=True)
        L.uv_solid(b, "polymer")
        parts.append(b)
    elif band == "rail":
        # arms from cups up to helmet rails
        for s in (1, -1):
            d0 = hf.dir(R(90 * s), R(-14))
            p0 = hf.c + d0 * hf.shell_r(d0, 0.03)
            d1 = hf.dir(R(90 * s), R(18))
            p1 = hf.c + d1 * hf.shell_r(d1, band_extra)
            pts = [p0.lerp(p1, t) + V((0.006 * s * math.sin(math.pi * t), 0, 0)) for t in (0, 0.33, 0.66, 1.0)]
            ups = [V((s, 0, 0))] * 4
            arm = L.sweep(name + "_arm%d" % s, K.coll, pts, ups, L.rounded_rect_profile(0.012, 0.005, 0.002, 1),
                          K.m["gear"])
            L.finish(arm, weighted=True)
            L.uv_solid(arm, "graphite")
            parts.append(arm)
    # mic boom
    s = mic_side
    d = hf.dir(R(90 * s), R(-14))
    p0 = hf.c + d * hf.shell_r(d, 0.03) + V((0, -0.02, -0.01))
    mouth_d = hf.dir(R(12 * s), R(-48))
    mouth = hf.c + mouth_d * (hf.face_r(12 * s, -48, 0.03))
    mid_d = hf.dir(R(55 * s), R(-40))
    mid = hf.c + mid_d * hf.face_r(55 * s, -40, 0.03)
    pts = [p0, p0.lerp(mid, 0.5) + V((0.008 * s, 0, -0.006)), mid, mid.lerp(mouth, 0.6), mouth]
    ups = [V((0, 0, 1))] * len(pts)
    boom = L.sweep(name + "_boom", K.coll, pts, ups, L.circle_profile(0.0028, 6), K.m["gear"])
    L.uv_solid(boom, "rubber")
    tip = L.cyl(name + "_mic", K.coll, 0.0075, 0.02, verts=10, r=0.004, segs=2, mat=K.m["gear"],
                M=L.frame_matrix(mouth, V((0, 0, 1)), V((0, 1, 0)), (mouth - mid).normalized()))
    L.uv_solid(tip, "rubber")
    parts += [boom, tip]
    return parts


# ---------------------------------------------------------------------------------------------
# NVG shroud + monocular
# ---------------------------------------------------------------------------------------------
def shroud(K, name, e, extra, w=0.062, h=0.040):
    parts = []
    M = surf_frame(K, 0, e, extra)
    base = L.rbox(name, K.coll, w, h, 0.010, r=0.0045, segs=2, mat=K.m["gear"],
                  M=M @ Matrix.Translation((0, 0, 0.004)))
    L.finish(base, weighted=True)
    L.uv_solid(base, "graphite")
    parts.append(base)
    # receiver slot (gunmetal) + gold release button
    rec = L.rbox(name + "_rcv", K.coll, w * 0.55, h * 0.45, 0.010, r=0.003, segs=2, mat=K.m["gear"],
                 M=M @ Matrix.Translation((0, -h * 0.12, 0.011)))
    L.uv_solid(rec, "gunmetal")
    btn = L.cyl(name + "_btn", K.coll, 0.0045, 0.006, verts=10, r=0.0012, segs=1, mat=K.m["gold"],
                M=M @ Matrix.Translation((0, h * 0.30, 0.012)))
    L.uv_strip(btn)
    parts += [rec, btn]
    return parts, M


def monocular_up(K, name, Mshroud):
    """Flipped-up monocular on a short arm above the shroud."""
    parts = []
    M = Mshroud @ Matrix.Translation((0.0, 0.0, 0.022))
    arm = L.rbox(name + "_arm", K.coll, 0.026, 0.020, 0.024, r=0.004, segs=2, mat=K.m["gear"], M=M)
    L.finish(arm, weighted=True)
    L.uv_solid(arm, "gunmetal")
    # tube pointing up and slightly forward (flipped)
    Mt = M @ Matrix.Translation((0.012, 0.040, 0.018)) @ Matrix.Rotation(R(-75), 4, 'X')
    tube = L.cyl(name + "_tube", K.coll, 0.017, 0.075, verts=16, r=0.004, segs=2, mat=K.m["gear"], M=Mt)
    L.finish(tube, weighted=True)
    L.uv_solid(tube, "polymer")
    eye = L.cyl(name + "_eyecup", K.coll, 0.019, 0.016, verts=16, r=0.005, segs=2, mat=K.m["gear"],
                M=Mt @ Matrix.Translation((0, 0, -0.042)))
    L.uv_solid(eye, "rubber")
    lens = L.cyl(name + "_lens", K.coll, 0.0135, 0.004, verts=16, r=0.0, segs=1, mat=K.m["visor"],
                 M=Mt @ Matrix.Translation((0, 0, 0.039)))
    L.uv_strip(lens)
    ring = L.cyl(name + "_lring", K.coll, 0.0175, 0.006, verts=16, r=0.001, segs=1, mat=K.m["accent"],
                 M=Mt @ Matrix.Translation((0, 0, 0.034)))
    L.uv_strip(ring)
    parts += [arm, tube, eye, lens, ring]
    return parts


# ---------------------------------------------------------------------------------------------
# Head pieces
# ---------------------------------------------------------------------------------------------
HIGHCUT = [(0, 9.0), (35, 8.0), (62, 16.0), (100, 18.0), (128, -4.0), (180, -20.0)]


def helmet_ballistic(K, name):
    """v0: high-cut ballistic helmet, gold anodised shell, rails, NVG shroud, flip-down tinted visor."""
    emin = emin_from_keys(HIGHCUT)
    sh, trim, rim = shell(K, name + "_shell", emin, K.m["gold"], extra=0.013, thick=0.008, na=30, nr=8,
                          rim_trim=(0.010, 0.004), bevel=0.002)
    L.uv_strip(sh)
    parts = [sh, trim]
    ex = 0.013 + 0.008
    for s in (1, -1):
        parts += rail(K, s, 30.0, 52.0, 122.0, ex, name + "_rail%d" % s)
    sp, Ms = shroud(K, name + "_shroud", 17.0, ex)
    parts += sp
    # velcro patches (top + back) and back accent strip / IR light
    parts.append(shell_patch(K, name + "_velT", 0, 60, 24, 14, ex))
    parts.append(shell_patch(K, name + "_velB", 180, 28, 22, 10, ex))
    parts.append(emissive_strip(K, name + "_glow", [(180 + a, 10 + 0.0 * a) for a in range(-28, 29, 7)], ex + 0.001))
    ir = mount_box(K, name + "_ir", 180, 44, ex, 0.026, 0.018, 0.012, K.m["gear"], tile="polymer", r=0.004)
    irl = mount_box(K, name + "_irl", 180, 44, ex, 0.014, 0.008, 0.016, K.m["accent"], r=0.002)
    parts += [ir, irl]
    # counterweight-less retention: chin strap stubs (fabric) from rim down
    # flip-down visor: hinge discs on the sides + tinted wrap visor
    vs, P, rad = visor_sheet(K, name + "_visor", 70, -30, 12, 0.012, thick=0.0035, na=12, ne=6, bulge=0.004)
    parts.append(vs)
    # visor frame on top edge (polymer)
    top = P[-1]
    ups = [(p - K.hf.c).normalized() for p in top]
    fr = L.sweep(name + "_vframe", K.coll, top, ups, L.rounded_rect_profile(0.012, 0.009, 0.003, 1), K.m["gear"])
    L.finish(fr, weighted=True)
    L.uv_solid(fr, "polymer")
    parts.append(fr)
    for s in (1, -1):
        hp = top[0 if s < 0 else -1]
        out = V((s, 0, 0))
        hinge = L.cyl(name + "_hinge%d" % s, K.coll, 0.014, 0.010, verts=16, r=0.003, segs=2, mat=K.m["gear"],
                      M=L.frame_matrix(hp + out * 0.002, V((0, -1, 0)), V((0, 0, 1)), out))
        L.uv_solid(hinge, "graphite")
        hb = L.cyl(name + "_hbolt%d" % s, K.coll, 0.006, 0.004, verts=10, r=0.001, segs=1, mat=K.m["gold"],
                   M=L.frame_matrix(hp + out * 0.008, V((0, -1, 0)), V((0, 0, 1)), out))
        L.uv_strip(hb)
        parts += [hinge, hb]
    return parts


def helmet_bump(K, name):
    """v1: vented bump helmet + over-ear comms headset on rails + flip-up monocular."""
    emin = emin_from_keys([(0, 10.0), (35, 9.0), (62, 18.0), (100, 20.0), (128, 0.0), (180, -14.0)])
    sh, trim, rim = shell(K, name + "_shell", emin, K.m["gear"], extra=0.010, thick=0.006, na=36, nr=8,
                          rim_trim=(0.009, 0.003), bevel=0.002, trim_tile="polymer")
    L.uv_solid(sh, "graphite")
    parts = [sh, trim]
    ex = 0.016
    # raised vent ridges front->back
    for aoff in (-18, 18):
        pts = [(aoff * (1.0 - 0.35 * math.sin(math.pi * t)), 14 + 70 * math.sin(math.pi * t)) for t in
               [i / 12.0 for i in range(13)]]
        pts = [(aoff, 20 + 6 * i) for i in range(10)] + [(180 - aoff, 74 - 6 * i) for i in range(9)]
        prof = L.rounded_rect_profile(0.012, 0.007, 0.0028, 1)
        prof = [(x, y + 0.002) for x, y in prof]
        rd = on_shell_sweep(K, name + "_ridge%d" % aoff, pts, ex - 0.002, prof, K.m["gear"])
        L.finish(rd, weighted=True)
        L.uv_solid(rd, "polymer")
        parts.append(rd)
    # vent slots: accent-lit
    for s in (1, -1):
        for k, e in enumerate((40, 54, 68)):
            parts.append(emissive_strip(K, name + "_vent%d_%d" % (s, k), [(s * 40, e - 4), (s * 40, e + 4)], ex,
                                        w=0.006, h=0.002))
    for s in (1, -1):
        parts += rail(K, s, 30.0, 55.0, 120.0, ex, name + "_rail%d" % s)
    sp, Ms = shroud(K, name + "_shroud", 18.0, ex, w=0.054, h=0.034)
    parts += sp
    parts += monocular_up(K, name + "_mono", Ms)
    parts += headset(K, name + "_hs", band="rail", band_extra=ex + 0.006, mic_side=1)
    parts.append(shell_patch(K, name + "_velB", 180, 30, 20, 9, ex))
    return parts


def helmet_breacher(K, name):
    """v2: full-face ballistic helmet with mandible guard and armoured visor slit."""
    hf = K.hf
    # shell covers everything except the face opening
    emin = emin_from_keys([(0, 8.0), (50, 4.0), (75, -40.0), (110, -46.0), (180, -44.0)])
    sh, trim, rim = shell(K, name + "_shell", emin, K.m["gear"], extra=0.016, thick=0.010, na=24, nr=7,
                          rim_trim=(0.012, 0.004), bevel=0.003, t_pow=1.15)
    L.uv_solid(sh, "graphite")
    parts = [sh, trim]
    ex = 0.026
    s_face = face_scale(K, -60, 10)
    clear = 0.022

    def r_face(a, e, add=0.0):
        d = hf.dir(R(a), R(e))
        return hf.ell(d) * s_face + clear + add

    # brow plate band above the slit (thick armour, gunmetal edge)
    brow, Pb = patch(K, name + "_brow", -62, 62, -6, 10, 10, 2, lambda a, e: r_face(a, e, 0.004), K.m["gear"])
    L.finish(brow, bevel=0.003, segs=1, angle=40, solidify=0.012, sol_offset=1.0)
    L.uv_solid(brow, "polymer")
    # visor slit (recessed glossy band)
    slit, Ps = patch(K, name + "_slit", -55, 55, -15, -5, 10, 1, lambda a, e: r_face(a, e, -0.002), K.m["visor"])
    L.finish(slit, bevel=0.0, solidify=0.004, sol_offset=1.0)
    L.uv_strip(slit)
    # mandible guard with a snout
    def r_mand(a, e):
        f = math.cos(R(a) * 0.9) ** 2 * math.exp(-((e + 36) / 16.0) ** 2)
        return r_face(a, e, 0.006 + 0.020 * f)

    mand, Pm = patch(K, name + "_mand", -84, 84, -64, -15, 12, 5, r_mand, K.m["gear"])
    L.finish(mand, bevel=0.003, segs=1, angle=40, solidify=0.012, sol_offset=1.0)
    L.uv_solid(mand, "polymer")
    parts += [brow, slit, mand]
    # mandible vents (accent) + gold hinge bolts
    for s in (1, -1):
        for k, e in enumerate((-30, -37, -44)):
            pts = [(s * (22 + 2 * k), e), (s * (40 + 2 * k), e - 1)]
            hp, ups = [], []
            for a, ee in pts:
                d = hf.dir(R(a), R(ee))
                hp.append(hf.c + d * (r_mand(a, ee) + 0.012))
                ups.append(d)
            prof = L.rounded_rect_profile(0.005, 0.003, 0.001, 1)
            v = L.sweep(name + "_mv%d%d" % (s, k), K.coll, hp, ups, prof, K.m["accent"])
            L.uv_strip(v)
            parts.append(v)
        for e in (-10, -40):
            a = s * 84
            d = hf.dir(R(a), R(e))
            p = hf.c + d * (r_mand(a, e) + 0.012)
            out = V((s, 0, 0))
            b = L.cyl(name + "_bolt%d%d" % (s, e), K.coll, 0.010, 0.008, verts=8, r=0.0, segs=1,
                      mat=K.m["gold"], M=L.frame_matrix(p, V((0, -1, 0)), V((0, 0, 1)), out))
            L.uv_strip(b)
            parts.append(b)
    # slit frame lines (gunmetal) top/bottom
    for row, nm in ((Ps[0], "lo"), (Ps[-1], "hi")):
        ups = [(p - hf.c).normalized() for p in row]
        fr = L.sweep(name + "_sf" + nm, K.coll, [p + u * 0.004 for p, u in zip(row, ups)], ups,
                     L.rounded_rect_profile(0.006, 0.010, 0.002, 1), K.m["gear"])
        L.uv_solid(fr, "gunmetal")
        parts.append(fr)
    for s in (1, -1):
        parts += rail(K, s, 22.0, 70.0, 128.0, 0.026, name + "_rail%d" % s)
    # top ridge + gold crest stripe
    pts = [(0, 14 + 12 * i) for i in range(7)] + [(180, 76 - 14 * i) for i in range(5)]
    prof = L.rounded_rect_profile(0.030, 0.008, 0.003, 1)
    prof = [(x, y + 0.002) for x, y in prof]
    crest = on_shell_sweep(K, name + "_crest", pts, 0.024, prof, K.m["gear"])
    L.finish(crest, weighted=True)
    L.uv_solid(crest, "polymer")
    gstripe = on_shell_sweep(K, name + "_gstripe", pts, 0.0335, [(0.005, 0.0), (0.005, 0.003), (-0.005, 0.003), (-0.005, 0.0)], K.m["gold"])
    L.uv_strip(gstripe)
    parts += [crest, gstripe]
    parts.append(emissive_strip(K, name + "_glow", [(180 + a, -6) for a in range(-35, 36, 10)], 0.0265))
    return parts


def ballcap(K, name, with_headset=True):
    """v3: backwards ballcap (+ low-profile headset)."""
    hf = K.hf
    # cap band: forehead (front) higher; worn backwards so the brim sits at the back
    emin = emin_from_keys([(0, 6.0), (60, 4.0), (100, 0.0), (180, -6.0)])
    sh, trim, rim = shell(K, name + "_crown", emin, K.m["gear"], extra=0.006, thick=0.004, na=32, nr=7,
                          rim_trim=(0.016, 0.003), bevel=0.0015, trim_tile="polymer")
    L.uv_box(sh, L.REG_FABRIC, world=0.30)
    parts = [sh, trim]
    # panel seams
    for k in range(6):
        a = 30 + 60 * k
        pts = [(a, emin(a) + (88 - emin(a)) * t / 8.0) for t in range(9)]
        sm = on_shell_sweep(K, name + "_seam%d" % k, pts, 0.0095,
                            [(x, y) for x, y in L.rounded_rect_profile(0.004, 0.0018, 0.0008, 1)], K.m["gear"])
        L.uv_solid(sm, "graphite")
        parts.append(sm)
    btn = mount_box(K, name + "_btn", 0, 88, 0.010, 0.018, 0.018, 0.006, K.m["gear"], tile="graphite", r=0.004)
    parts.append(btn)
    # brim at the back (a=180): flat-ish curved bill
    rows = []
    nb = 12
    for j in range(4):
        t = j / 3.0
        row = []
        for i in range(nb + 1):
            a = 180 - 62 + 124 * i / nb
            e = emin(a)
            d = hf.dir(R(a), R(e))
            p = hf.c + d * hf.shell_r(d, 0.007)
            outward = V((d.x, d.y, 0)).normalized()
            reach = 0.072 * (math.cos(R((a - 180) * 1.35)) ** 0.6 if abs(a - 180) < 66 else 0.0)
            q = p + outward * reach * t + V((0, 0, -0.012 * t * t - 0.004 * t))
            # bill curvature: edges bend down
            q.z -= 0.010 * t * (abs(a - 180) / 62.0) ** 2
            row.append(q)
        rows.append(row)
    brim = L.grid_obj(name + "_brim", K.coll, rows, K.m["gear"])
    L.finish(brim, bevel=0.0015, segs=2, angle=40, solidify=0.005, sol_offset=0.0)
    L.uv_box(brim, L.REG_FABRIC, world=0.30)
    parts.append(brim)
    edge = rows[-1]
    gp = L.sweep(name + "_bpipe", K.coll, edge, [V((0, 0, 1))] * len(edge), L.circle_profile(0.0032, 6),
                 K.m["gold"])
    L.uv_strip(gp)
    parts.append(gp)
    # snapback strap + gold buckle at the forehead (because it's backwards)
    parts.append(mount_box(K, name + "_snap", 0, 10, 0.010, 0.040, 0.012, 0.004, K.m["gear"], tile="polymer", r=0.002))
    parts.append(mount_box(K, name + "_buckle", 0, 10, 0.012, 0.014, 0.016, 0.004, K.m["gold"], r=0.002))
    # side insignia patch (embroidered BD) on the left panel
    M = surf_frame(K, 90, 38, 0.010)
    ins = L.rbox(name + "_patch", K.coll, 0.040, 0.040, 0.002, r=0.0015, segs=1, mat=K.m["gear"],
                 M=M @ Matrix.Translation((0, 0, 0.001)))
    L.uv_planar_rect(ins, L.REG_INSIGNIA, M.to_translation(), M.col[0].to_3d(), M.col[1].to_3d(), 0.040, 0.040)
    parts.append(ins)
    if with_headset:
        parts += headset(K, name + "_hs", band="over", band_extra=0.016, cup_r=0.034, mic_side=-1, band_e=70)
    return parts


def goggles(K, name, style="wrap", strap_extra=0.012):
    """Wrap goggles (v3) / sealed goggles (v4) with strap around the head."""
    hf = K.hf
    parts = []
    e0, e1 = (-24, 0) if style == "wrap" else (-21, -3)
    a_half = 76 if style == "wrap" else 58
    s = face_scale(K, e0, e1)
    clr = 0.014 if style == "wrap" else 0.016

    def rad(a, e):
        d = hf.dir(R(a), R(e))
        return hf.ell(d) * s + clr + 0.004 * math.cos(R(a)) ** 2

    lens, P = patch(K, name + "_lens", -a_half + 6, a_half - 6, e0 + 2, e1 - 2, 16, 4, lambda a, e: rad(a, e) + 0.003,
                    K.m["visor"])
    L.finish(lens, bevel=0.0, solidify=0.003, sol_offset=1.0)
    L.uv_strip(lens)
    parts.append(lens)
    # frame ring around the lens border
    border = []
    na, ne = 16, 4
    for i in range(na + 1):
        border.append(P[0][i])
    for j in range(1, ne + 1):
        border.append(P[j][na])
    for i in range(na - 1, -1, -1):
        border.append(P[ne][i])
    for j in range(ne - 1, 0, -1):
        border.append(P[j][0])
    ups = [(p - hf.c).normalized() for p in border]
    fw = 0.010 if style == "wrap" else 0.010
    fr = L.sweep(name + "_frame", K.coll, border, ups, L.rounded_rect_profile(fw, 0.012, 0.004, 1), K.m["gear"],
                 closed=True)
    L.finish(fr, weighted=True)
    L.uv_solid(fr, "polymer" if style == "wrap" else "rubber")
    parts.append(fr)
    # accent tip on frame top centre
    top_mid = P[ne][na // 2]
    acc = L.cyl(name + "_acc", K.coll, 0.004, 0.004, verts=8, r=0.0, segs=1, mat=K.m["accent"],
                M=L.frame_matrix(top_mid + (top_mid - hf.c).normalized() * 0.006, V((1, 0, 0)), V((0, 0, 1)),
                                 (top_mid - hf.c).normalized()))
    L.uv_strip(acc)
    parts.append(acc)
    # strap: from frame ends around the back of the head
    pts, ups = [], []
    ee = (e0 + e1) * 0.5
    for i in range(23):
        a = a_half + (360 - 2 * a_half) * i / 22.0
        d = hf.dir(R(a), R(ee + 4 * math.sin(math.pi * i / 22.0)))
        r = hf.shell_r(d, strap_extra)
        if K.probe_all is not None:
            rr = K.probe_all.cast_in(hf.c, d, 0.35)
            if rr:
                r = max(r, rr + 0.004)
        pts.append(hf.c + d * r)
        ups.append(d)
    # smooth
    for _ in range(2):
        pts = [pts[0]] + [(pts[i - 1] + pts[i] * 2 + pts[i + 1]) * 0.25 for i in range(1, len(pts) - 1)] + [pts[-1]]
    st = L.sweep(name + "_strap", K.coll, pts, ups, [(y, x) for x, y in L.rounded_rect_profile(0.003, 0.026, 0.001, 1)],
                 K.m["gear"])
    L.uv_solid(st, "rubber")
    parts.append(st)
    if style == "wrap":
        # accent stripe along strap centre
        st2 = L.sweep(name + "_strapacc", K.coll, [p + u * 0.0018 for p, u in zip(pts, ups)], ups,
                      [(y, x) for x, y in L.rounded_rect_profile(0.0015, 0.006, 0.0005, 1)], K.m["accent"])
        L.uv_strip(st2)
        parts.append(st2)
    return parts


def respirator(K, name):
    """v4: hood-compatible half-face respirator with twin filters + exhale valve; straps go over the hood."""
    hf = K.hf
    parts = []

    def rad(a, e):
        d = hf.dir(R(a), R(e))
        base = hf.ell(d) * max(hf.k, face_scale(K, e, e))
        rr = K.probe_body.cast_in(hf.c, d, 0.35, reject_arms=True)
        # rays aimed low can miss the chin and hit the chest: only trust hits near the face surface
        if rr is None or rr > base * 1.12:
            rr = base
        return rr

    # smoothed face radius map + clearance
    A0, A1, E0, E1, NA, NE = -74, 74, -64, -16, 16, 7
    grid = [[rad(A0 + (A1 - A0) * i / NA, E0 + (E1 - E0) * j / NE) for i in range(NA + 1)] for j in range(NE + 1)]
    for _ in range(3):
        g2 = [row[:] for row in grid]
        for j in range(NE + 1):
            for i in range(NA + 1):
                acc, n = 0.0, 0
                for dj in (-1, 0, 1):
                    for di in (-1, 0, 1):
                        jj, ii = j + dj, i + di
                        if 0 <= jj <= NE and 0 <= ii <= NA:
                            acc += max(grid[jj][ii], grid[j][i]) if (di == 0 and dj == 0) else grid[jj][ii]
                            n += 1
                g2[j][i] = max(acc / n, grid[j][i] * 0.98)
        grid = g2

    def rmask(a, e):
        i = int(round((a - A0) / (A1 - A0) * NA))
        j = int(round((e - E0) / (E1 - E0) * NE))
        f = math.cos(R(a) * 0.8) ** 2 * math.exp(-((e + 42) / 14.0) ** 2)
        return grid[max(0, min(NE, j))][max(0, min(NA, i))] + 0.010 + 0.016 * f

    mask, P = patch(K, name + "_mask", A0, A1, E0, E1, NA, NE, rmask, K.m["gear"])
    L.finish(mask, bevel=0.002, segs=1, angle=40, solidify=0.006, sol_offset=1.0)
    L.uv_solid(mask, "graphite")
    parts.append(mask)
    # rubber seal along the border
    border = [P[0][i] for i in range(NA + 1)] + [P[j][NA] for j in range(1, NE + 1)] + \
             [P[NE][i] for i in range(NA - 1, -1, -1)] + [P[j][0] for j in range(NE - 1, 0, -1)]
    ups = [(p - hf.c).normalized() for p in border]
    seal = L.sweep(name + "_seal", K.coll, border, ups, L.rounded_rect_profile(0.012, 0.010, 0.004, 1), K.m["gear"],
                   closed=True)
    L.uv_solid(seal, "rubber")
    parts.append(seal)
    # filters on cheeks
    for s in (1, -1):
        a, e = 46 * s, -40
        d = hf.dir(R(a), R(e))
        p = hf.c + d * (rmask(a, e) + 0.006)
        nrm = (d + V((0, -0.35, -0.15))).normalized()
        M = L.frame_matrix(p + nrm * 0.012, V((0, 0, 1)), V((0, 0, 1)).cross(nrm), nrm)
        f = L.cyl(name + "_filt%d" % s, K.coll, 0.031, 0.026, verts=16, r=0.006, segs=2, mat=K.m["gear"], M=M)
        L.finish(f, weighted=True)
        L.uv_solid(f, "polymer")
        g = L.cyl(name + "_fgrill%d" % s, K.coll, 0.022, 0.006, verts=16, r=0.0015, segs=1, mat=K.m["gear"],
                  M=M @ Matrix.Translation((0, 0, 0.014)))
        L.uv_solid(g, "gunmetal")
        ring = L.cyl(name + "_fring%d" % s, K.coll, 0.0325, 0.005, verts=20, r=0.0, segs=1, mat=K.m["accent"],
                     M=M @ Matrix.Translation((0, 0, 0.004)))
        L.uv_strip(ring)
        parts += [f, g, ring]
    # exhale valve
    a, e = 0, -44
    d = hf.dir(R(a), R(e))
    p = hf.c + d * (rmask(a, e) + 0.006)
    M = L.frame_matrix(p, V((1, 0, 0)), V((0, 0, 1)), d)
    v = L.rbox(name + "_valve", K.coll, 0.034, 0.030, 0.018, r=0.007, segs=2, mat=K.m["gear"],
               M=M @ Matrix.Translation((0, 0, 0.006)), taper=0.15)
    L.finish(v, weighted=True)
    L.uv_solid(v, "polymer")
    vg = L.rbox(name + "_valveg", K.coll, 0.020, 0.012, 0.004, r=0.0015, segs=1, mat=K.m["gold"],
                M=M @ Matrix.Translation((0, -0.003, 0.016)))
    L.uv_strip(vg)
    parts += [v, vg]
    # straps over hood: lower (neck) and upper (crown)
    for nm, e_s, e_back in (("lo", -30, -18), ("hi", -18, 30)):
        pts, ups = [], []
        for i in range(21):
            t = i / 20.0
            a = 74 + (360 - 148) * t
            e = e_s + (e_back - e_s) * math.sin(math.pi * t)
            dd = hf.dir(R(a), R(e))
            rr = K.probe_all.cast_in(hf.c, dd, 0.4)
            if rr is None or rr > hf.ell(dd) * hf.k * 1.3:
                rr = hf.shell_r(dd, 0.006)
            pts.append(hf.c + dd * (rr + 0.004))
            ups.append(dd)
        for _ in range(2):
            pts = [pts[0]] + [(pts[i - 1] + pts[i] * 2 + pts[i + 1]) * 0.25 for i in range(1, len(pts) - 1)] + [pts[-1]]
        st = L.sweep(name + "_strap" + nm, K.coll, pts, ups,
                     [(y, x) for x, y in L.rounded_rect_profile(0.0025, 0.018, 0.001, 1)], K.m["gear"])
        L.uv_solid(st, "rubber")
        parts.append(st)
    return parts
