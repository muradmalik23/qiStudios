"""Offline placement audit: each rest stop's entrance_xz vs OSM building footprints and roads.

    python tests/pve/reststops/analyze_stop_placement.py > build/logs/reststops/placement_audit.txt

For every stop: nearest building footprint (name, distance to its edge, inside?), whether the named
building (stops.json 'building') is the nearest one, how far the stop's origin is from that building's
edge, the facade direction vs facing_deg, and the nearest drivable road centerline (minus half width) in
front of the storefront (0..16 m along the facing), plus the bus stop anchor default (7, 12 local).
"""
import json
import math
import os
import sys

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OSM = json.load(open(os.path.join(REPO, "world", "osm", "purdue_osm_1to1.json"), encoding="utf-8"))
STOPS = json.load(open(os.path.join(REPO, "data", "reststops", "stops.json"), encoding="utf-8"))["stops"]
DRIVABLE = {"primary", "secondary", "tertiary", "residential", "service", "unclassified", "primary_link",
            "secondary_link", "tertiary_link", "trunk"}


def P(v):
    return json.loads(v) if isinstance(v, str) else v


def seg_dist(p, a, b):
    ax, az = a; bx, bz = b; px, pz = p
    dx, dz = bx - ax, bz - az
    L = dx * dx + dz * dz
    t = 0.0 if L < 1e-9 else max(0.0, min(1.0, ((px - ax) * dx + (pz - az) * dz) / L))
    cx, cz = ax + t * dx, az + t * dz
    return math.hypot(px - cx, pz - cz), (cx, cz)


def inside(p, poly):
    x, z = p; c = False
    n = len(poly)
    for i in range(n):
        x1, z1 = poly[i]; x2, z2 = poly[(i + 1) % n]
        if (z1 > z) != (z2 > z) and x < (x2 - x1) * (z - z1) / (z2 - z1 + 1e-12) + x1:
            c = not c
    return c


def edge_info(p, poly):
    best = (1e9, None, None)
    n = len(poly)
    for i in range(n):
        d, c = seg_dist(p, poly[i], poly[(i + 1) % n])
        if d < best[0]:
            best = (d, c, (poly[i], poly[(i + 1) % n]))
    return best


blds = []
for b in OSM["buildings"]:
    fp = P(b.get("footprint_xz"))
    if not fp or len(fp) < 3:
        continue
    blds.append({"name": b.get("name") or b.get("id"), "fp": fp, "h": float(b.get("height_m") or 0)})
roads = []
for r in OSM["roads"]:
    if r.get("highway") not in DRIVABLE:
        continue
    pts = P(r.get("points_xz"))
    roads.append({"name": r.get("name") or r.get("highway"), "pts": pts, "w": float(r.get("width_m") or 6.0)})


def nearest_road(p):
    best = (1e9, None)
    for r in roads:
        for i in range(len(r["pts"]) - 1):
            d, _ = seg_dist(p, r["pts"][i], r["pts"][i + 1])
            d -= r["w"] * 0.5
            if d < best[0]:
                best = (d, r["name"])
    return best


def name_match(a, hint):
    a = (a or "").lower(); h = (hint or "").lower()
    if not a or not h:
        return False
    if a in h or h in a:
        return True
    ws = [w for w in h.replace("(", " ").replace(")", " ").split() if len(w) >= 3 and w not in ("hall", "the", "and", "court", "halls")]
    return bool(ws) and all(w in a for w in ws)


ids = sys.argv[1:] or [s["id"] for s in STOPS]
for s in STOPS:
    if s["id"] not in ids:
        continue
    ex, ez = s["entrance_xz"]
    f = math.radians(float(s.get("facing_deg", 0)))
    n = (math.sin(f), math.cos(f))
    p = (ex, ez)
    ranked = []
    for b in blds:
        d, c, e = edge_info(p, b["fp"])
        ins = inside(p, b["fp"])
        ranked.append((d if not ins else -d, b, c, e, ins))
    ranked.sort(key=lambda t: abs(t[0]))
    near_blds = [t[1] for t in ranked if abs(t[0]) < 60.0]
    d0, b0, c0, e0, ins0 = ranked[0]
    named = [t for t in ranked if name_match(t[1]["name"], s.get("building"))]
    print("=== %s  entrance_xz=(%.1f, %.1f) facing=%.1f  building='%s'" % (s["id"], ex, ez, s.get("facing_deg", 0), s.get("building")))
    print("  placement=%s" % json.dumps(s.get("placement")))
    print("  nearest footprint: '%s' edge_dist=%.2f m inside=%s h=%.1f" % (b0["name"], abs(d0), ins0, b0["h"]))
    # facade normal check: vector from nearest edge point to stop should align with facing normal
    if c0 is not None and abs(d0) > 0.05:
        v = (ex - c0[0], ez - c0[1]); L = math.hypot(*v)
        dot = (v[0] * n[0] + v[1] * n[1]) / L
        print("  edge->stop vs facing normal dot=%.2f (1 = storefront faces away from facade)" % dot)
    (a, bb) = e0
    ed = (bb[0] - a[0], bb[1] - a[1]); EL = math.hypot(*ed)
    edge_n = (-ed[1] / EL, ed[0] / EL)
    print("  nearest edge yaw-normal = %.1f deg (or %.1f); facing %.1f" % (
        math.degrees(math.atan2(edge_n[0], edge_n[1])) % 360, math.degrees(math.atan2(-edge_n[0], -edge_n[1])) % 360,
        float(s.get("facing_deg", 0)) % 360))
    if named:
        dn, bn, cn, en, insn = named[0]
        print("  named building '%s': edge_dist=%.2f inside=%s %s" % (bn["name"], abs(dn), insn,
              "(== nearest)" if bn is b0 else "(NOT the nearest footprint)"))
    else:
        print("  named building: NOT FOUND in OSM footprints")
    # anything in front of the storefront? sample 2..16 m along facing
    blocked = []
    for k in range(2, 17, 2):
        q = (ex + n[0] * k, ez + n[1] * k)
        for b in blds:
            if inside(q, b["fp"]):
                blocked.append((k, b["name"]))
                break
    print("  front samples inside a building: %s" % (blocked if blocked else "none"))
    rd = nearest_road(p)
    print("  nearest drivable road edge from entrance: %.1f m (%s)" % rd)
    for k in (4, 8, 12, 16):
        q = (ex + n[0] * k, ez + n[1] * k)
        r2 = nearest_road(q)
        if r2[0] < 0:
            print("  !! %d m in front is ON road '%s' (%.1f m inside edge)" % (k, r2[1], -r2[0]))
    # default bus stop anchor (local 7, 0, 12): world = p + right*7 + n*12, right = up x z = (n.z, -n.x)
    right = (n[1], -n[0])
    bs = (ex + right[0] * 7 + n[0] * 12, ez + right[1] * 7 + n[1] * 12)
    rb = nearest_road(bs)
    ib = [b["name"] for b in blds if inside(bs, b["fp"])]
    print("  default bus-stop anchor xz=(%.1f, %.1f): road edge %.1f m (%s) inside_bld=%s" % (bs[0], bs[1], rb[0], rb[1], ib or "no"))
    # facade profile across the storefront width (local x -10..10): local z of the first footprint edge met by
    # a ray coming from +Z (street) toward -Z. z>0.3 => building mass sticks out IN FRONT of the storefront plane
    # (storefront buried there); z<-0.5 => gap behind the storefront (facade floats off the wall); None => no wall.
    prof = []
    for xi in range(-10, 11, 2):
        o = (ex + right[0] * xi + n[0] * 30.0, ez + right[1] * xi + n[1] * 30.0)
        best = None
        was_out = False
        for t in [k * 0.25 for k in range(0, 241)]:  # 30 m in front .. 30 m behind
            q = (o[0] - n[0] * t, o[1] - n[1] * t)
            ins = any(inside(q, b["fp"]) for b in near_blds)
            if ins and was_out:
                best = 30.0 - t
                break
            if not ins:
                was_out = True
        prof.append((xi, None if best is None else round(best, 2)))
    print("  facade profile local x -> wall z: %s" % prof)
