"""Dev helper: for each rest-stop POI, list the nearest OSM buildings (name, distance, #entrances).
Usage: python gameplay/reststops/dev/probe_buildings.py
"""
import json, math, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OSM = json.load(open(os.path.join(ROOT, "world/osm/purdue_osm_1to1.json"), encoding="utf-8"))

def to_xz(lat, lon):
    return ((lon + 86.9140682) * 84740.0827, -(lat - 40.4272802) * 111132.0)

def point_in_poly(p, poly):
    x, z = p; inside = False
    n = len(poly)
    for i in range(n):
        x1, z1 = poly[i]; x2, z2 = poly[(i + 1) % n]
        if (z1 > z) != (z2 > z):
            xi = x1 + (z - z1) * (x2 - x1) / (z2 - z1)
            if x < xi:
                inside = not inside
    return inside

def seg_dist(p, a, b):
    ax, az = a; bx, bz = b; px, pz = p
    dx, dz = bx - ax, bz - az
    L = dx * dx + dz * dz
    t = 0 if L == 0 else max(0, min(1, ((px - ax) * dx + (pz - az) * dz) / L))
    return math.hypot(px - (ax + t * dx), pz - (az + t * dz))

def poly_dist(p, poly):
    if point_in_poly(p, poly):
        return 0.0
    return min(seg_dist(p, poly[i], poly[(i + 1) % len(poly)]) for i in range(len(poly)))

POIS = {
    "ford": (40.432082, -86.919644), "wiley": (40.428705, -86.920867), "earhart": (40.425797, -86.924944),
    "hillenbrand": (40.426647, -86.926792), "windsor": (40.4271, -86.920744),
    "chickfila": (40.4284904, -86.9193458), "sbux_pmu": (40.4250047, -86.9115419), "sbux_msee": (40.4292091, -86.9123739),
    "lawson": (40.427432, -86.916988), "petes": (40.43062, -86.9207), "onebowl": (40.426446, -86.923184),
    "sushi_south": (40.425728, -86.926921), "pmu_hall": (40.4251, -86.9112), "panera": (40.425503, -86.9225297),
    "qdoba": (40.4255136, -86.9226316), "abp": (40.4271665, -86.9131174), "burrow": (40.432717, -86.9176096),
    "franks": (40.4317712, -86.9170012), "scoops": (40.4270769, -86.9195642), "harrison": (40.4249593, -86.9267646),
}

if __name__ == "__main__":
    print("bounds", OSM["bounds_m"])
    for k, (lat, lon) in POIS.items():
        p = to_xz(lat, lon)
        ds = sorted(((poly_dist(p, b["footprint_xz"]), b) for b in OSM["buildings"] if b.get("footprint_xz")), key=lambda t: t[0])[:4]
        print(f"{k:12s} poi=({p[0]:.1f},{p[1]:.1f})")
        for d, b in ds:
            print(f"     {d:6.1f}m  {b['name']!r:60s} ent={len(b.get('entrances', []))} center={b['center_xz']}")
