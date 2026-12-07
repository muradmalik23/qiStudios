"""Bake the far road ring (osm-data worker, MAP team; ACCURACY_REVIEW P1 #10).

The near road network (tools/map/bake_roads.py -> data/purdue/roads/) stops at its clip rect, about 30 m inside the
2 m terrain grid. Beyond that, Lafayette and the far building ring (bake_far_ring.py) used to sit on bare grass.
This bake adds simple render-only road ribbons for everything OUTSIDE the near clip rect, out to the far-ring rect
(campus bbox + 2500 m, clamped to the 32 m far terrain grid minus 64 m). That includes the Wabash bridges east and
north of campus.

Source: Overpass API (OSM). Raw responses are cached in build/cache/map/far_roads_*.json; re-runs use the cache
unless --refresh is given.
  * highway = motorway..residential, links, living_street, unclassified, road, service. Service roads tagged
    driveway, parking_aisle, drive-through or emergency_access are dropped, as are area=yes ways.
  * footway/cycleway/path/pedestrian ways tagged bridge (for example the John T. Myers pedestrian bridge).
  * waterway=river, used only to identify Wabash crossings for the log, the meta sidecar and the test.

Heights follow procgen/terrain/TerrainData.gd height_at() exactly: the 2 m grid when inside it, otherwise the 32 m
far grid; per-triangle planar with diagonal (i,j)->(i+1,j+1); indices clamped at the far edge. The baked Y already
includes a small lift above the terrain: 0.06 m at the near clip rect, ramping to 0.30 m at 300 m beyond it.
A renderer must NOT resample terrain; it can use the vertices as-is.

Bridges (bridge=* other than "no"): the deck is interpolated linearly by arclength between the ground heights at the
way's two ends (abutments). It is never allowed below ground + 0.5 m, so a river channel carved into the DEM leaves
the deck in the air. Tunnels are flagged and interpolated the same way, but the renderer is expected to skip them.

Output data/purdue/far_roads.bin (little-endian), written to a temp file and then swapped in:
  header      : b"FRD1", u32 polyline_count, u32 vertex_count, f32 quant_xz (0.25), f32 quant_y (0.02),
                f32 x4 inner_rect (x0,z0,x1,z1: no far roads inside; equals the near clip rect inset by --overlap),
                f32 x4 near_clip_rect (x0,z0,x1,z1), f32 x4 outer_rect (x0,z0,x1,z1)
  per polyline: u16 vert_count, u8 class, u8 flags, u16 width_cm, i8 layer, u8 reserved   (8 bytes)
  verts       : int16 x, int16 z (* quant_xz), int16 y (* quant_y)  (6 bytes per vertex), polylines in order
class: 0 motorway, 1 trunk, 2 primary, 3 secondary, 4 tertiary, 5 residential/unclassified/road/living_street,
       6 service, 7 *_link, 8 footway/path bridge
flags: bit0 bridge, bit1 tunnel, bit2 oneway
Sidecar data/purdue/far_roads_meta.json: rects, counts, and the bridge list (name, ref, osm id, polyline index or -1
if near-owned, length, crosses_wabash, deck/ground stats).

Usage: python tools/map/bake_far_roads.py [--refresh] [--ring 2500] [--overlap 2]
"""
from __future__ import annotations
import argparse, json, math, os, struct, sys, time, urllib.parse, urllib.request
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402
from shapely.geometry import LineString  # noqa: E402

CACHE = os.path.join(geo.REPO, "build", "cache", "map")
DATA = os.path.join(geo.REPO, "data", "purdue")
OUT = os.path.join(DATA, "far_roads.bin")
OUT_META = os.path.join(DATA, "far_roads_meta.json")
META = os.path.join(DATA, "terrain_meta.json")
ROADS_INDEX = os.path.join(DATA, "roads", "index.json")
LOG = os.path.join(geo.REPO, "build", "logs", "map", "bake_far_roads.log")
ENDPOINTS = ["https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter"]
QXZ, QY = 0.25, 0.02
STEP = 4.0  # resample spacing (m) before simplification

ROAD_RE = ("^(motorway|trunk|primary|secondary|tertiary|unclassified|residential|living_street|road|service|"
           "motorway_link|trunk_link|primary_link|secondary_link|tertiary_link)$")
PATH_RE = "^(footway|cycleway|path|pedestrian|bridleway)$"
CLASS = {"motorway": 0, "trunk": 1, "primary": 2, "secondary": 3, "tertiary": 4, "residential": 5,
         "unclassified": 5, "road": 5, "living_street": 5, "service": 6}
DEF_W = {0: 15.0, 1: 12.0, 2: 11.0, 3: 9.5, 4: 8.0, 5: 6.5, 6: 4.2, 7: 6.0, 8: 3.5}
DROP_SERVICE = {"driveway", "parking_aisle", "drive-through", "drive_through", "emergency_access"}

_log_lines: list[str] = []


def log(*a):
    s = " ".join(str(x) for x in a)
    print(s)
    _log_lines.append(s)


# ----------------------------------------------------------------------------------------------------- overpass
def fetch_tile(name, q, refresh):
    path = os.path.join(CACHE, f"far_roads_{name}.json")
    if os.path.exists(path) and not refresh:
        return json.load(open(path, encoding="utf-8"))
    last = None
    for ep in ENDPOINTS:
        for attempt in range(3):
            try:
                req = urllib.request.Request(ep, data=urllib.parse.urlencode({"data": q}).encode(),
                                             headers={"User-Agent": "qiStudios-map-bake/1.0"})
                with urllib.request.urlopen(req, timeout=240) as r:
                    data = json.loads(r.read().decode("utf-8"))
                if "remark" in data and "runtime error" in str(data.get("remark", "")):
                    raise RuntimeError(data["remark"])
                os.makedirs(CACHE, exist_ok=True)
                tmp = path + ".tmp"
                json.dump(data, open(tmp, "w", encoding="utf-8"))
                os.replace(tmp, path)
                log(f"  fetched {name}: {len(data.get('elements', []))} elements from {ep}")
                return data
            except Exception as ex:  # noqa: BLE001
                last = ex
                log(f"  {name} {ep} attempt {attempt + 1} failed: {ex}")
                time.sleep(5 + attempt * 10)
    raise RuntimeError(f"overpass failed for {name}: {last}")


def road_query(s, w, n, e):
    b = f"({s:.6f},{w:.6f},{n:.6f},{e:.6f})"
    return (f'[out:json][timeout:180];(way[highway~"{ROAD_RE}"]{b};way[highway~"{PATH_RE}"][bridge]{b};);'
            f"out tags geom qt;")


def fetch_area(name, s, w, n, e, refresh, depth=0):
    try:
        return fetch_tile(name, road_query(s, w, n, e), refresh)
    except RuntimeError:
        if depth >= 2:
            raise
    els = []
    ms, mw = 0.5 * (s + n), 0.5 * (w + e)
    for k, (a, b, c, d) in enumerate([(s, w, ms, mw), (s, mw, ms, e), (ms, w, n, mw), (ms, mw, n, e)]):
        els += fetch_area(f"{name}_{k}", a, b, c, d, refresh, depth + 1).get("elements", [])
    return {"elements": els}


# ------------------------------------------------------------------------------------------------------ terrain
class Terrain:
    """Python twin of TerrainData.height_at (near 2 m grid, else far 32 m grid, per-triangle, clamped)."""

    def __init__(self):
        m = json.load(open(META, encoding="utf-8"))
        n, f = m["near"], m["far"]
        self.n = (n["origin_x"], n["origin_z"], n["spacing"], n["w"], n["h"])
        self.f = (f["origin_x"], f["origin_z"], f["spacing"], f["w"], f["h"])
        self.na = np.fromfile(os.path.join(DATA, n["file"]), dtype="<f4").reshape(n["h"], n["w"])
        self.fa = np.fromfile(os.path.join(DATA, f["file"]), dtype="<f4").reshape(f["h"], f["w"])
        nx0, nz0, nsp, nw, nh = self.n
        self.near_rect = (nx0, nz0, nx0 + (nw - 1) * nsp, nz0 + (nh - 1) * nsp)
        fx0, fz0, fsp, fw, fh = self.f
        self.far_rect = (fx0, fz0, fx0 + (fw - 1) * fsp, fz0 + (fh - 1) * fsp)

    @staticmethod
    def _tri(a, w, h, fi, fj):
        fi = np.clip(fi, 0.0, w - 1.0)
        fj = np.clip(fj, 0.0, h - 1.0)
        i0 = np.minimum(fi.astype(np.int64), w - 2)
        j0 = np.minimum(fj.astype(np.int64), h - 2)
        tx, tz = fi - i0, fj - j0
        h00, h11 = a[j0, i0], a[j0 + 1, i0 + 1]
        h10, h01 = a[j0, i0 + 1], a[j0 + 1, i0]
        up = h00 + tx * (h10 - h00) + tz * (h11 - h10)
        lo = h00 + tz * (h01 - h00) + tx * (h11 - h01)
        return np.where(tx >= tz, up, lo)

    def height(self, x, z):
        x = np.asarray(x, dtype=np.float64); z = np.asarray(z, dtype=np.float64)
        nx0, nz0, nsp, nw, nh = self.n
        fx0, fz0, fsp, fw, fh = self.f
        fi, fj = (x - nx0) / nsp, (z - nz0) / nsp
        inside = (fi >= 0) & (fj >= 0) & (fi <= nw - 1) & (fj <= nh - 1)
        out = self._tri(self.fa, fw, fh, (x - fx0) / fsp, (z - fz0) / fsp)
        if inside.any():
            out = np.where(inside, self._tri(self.na, nw, nh, fi, fj), out)
        return out


# -------------------------------------------------------------------------------------------------- geometry
def resample(xz, step):
    seg = np.linalg.norm(np.diff(xz, axis=0), axis=1)
    keep = np.concatenate([[True], seg > 1e-3])
    xz = xz[keep]
    if len(xz) < 2:
        return xz, np.zeros(len(xz))
    s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(xz, axis=0), axis=1))])
    L = s[-1]
    n = max(2, int(math.ceil(L / step)) + 1)
    t = np.linspace(0.0, L, n)
    # keep original vertices too (corners)
    t = np.unique(np.concatenate([t, s]))
    return np.column_stack([np.interp(t, s, xz[:, 0]), np.interp(t, s, xz[:, 1])]), t


def rdp3(p, s, tol_xz, tol_y):
    """Douglas-Peucker on (x,z) with a separate vertical tolerance (y interpolated by arclength)."""
    n = len(p)
    if n <= 2:
        return np.arange(n)
    keep = np.zeros(n, bool); keep[0] = keep[-1] = True
    stack = [(0, n - 1)]
    while stack:
        a, b = stack.pop()
        if b <= a + 1:
            continue
        A, B = p[a], p[b]
        seg = B[[0, 2]] - A[[0, 2]]
        L2 = float(seg @ seg)
        mid = p[a + 1:b]
        if L2 < 1e-9:
            dxz = np.linalg.norm(mid[:, [0, 2]] - A[[0, 2]], axis=1)
        else:
            rel = mid[:, [0, 2]] - A[[0, 2]]
            dxz = np.abs(rel[:, 0] * seg[1] - rel[:, 1] * seg[0]) / math.sqrt(L2)
        ds = s[b] - s[a]
        u = (s[a + 1:b] - s[a]) / ds if ds > 1e-9 else np.zeros(len(mid))
        dy = np.abs(mid[:, 1] - (A[1] + u * (B[1] - A[1])))
        err = np.maximum(dxz / tol_xz, dy / tol_y)
        k = int(np.argmax(err))
        if err[k] > 1.0:
            m = a + 1 + k
            keep[m] = True
            stack.append((a, m)); stack.append((m, b))
    return np.nonzero(keep)[0]


def rect_dist_outside(x, z, r):
    """Distance from points to rect r (0 inside)."""
    dx = np.maximum(np.maximum(r[0] - x, 0.0), x - r[2])
    dz = np.maximum(np.maximum(r[1] - z, 0.0), z - r[3])
    return np.hypot(dx, dz)


def in_rect(x, z, r):
    return (x > r[0]) & (x < r[2]) & (z > r[1]) & (z < r[3])


def clip_runs(xz, s, inner, outer):
    """Split a dense polyline into runs that lie outside `inner` and inside `outer`, inserting exact crossings."""
    x, z = xz[:, 0], xz[:, 1]
    ok = (~in_rect(x, z, inner)) & (x >= outer[0]) & (x <= outer[2]) & (z >= outer[1]) & (z <= outer[3])
    runs, cur = [], []

    def cross(i, j):
        # bisection for the boundary between samples i (state ok[i]) and j
        a, b = 0.0, 1.0
        for _ in range(20):
            m = 0.5 * (a + b)
            px = x[i] + m * (x[j] - x[i]); pz = z[i] + m * (z[j] - z[i])
            pok = (not in_rect(np.array([px]), np.array([pz]), inner)[0]) and outer[0] <= px <= outer[2] \
                and outer[1] <= pz <= outer[3]
            if pok == ok[i]:
                a = m
            else:
                b = m
        m = a if ok[i] else b
        return (x[i] + m * (x[j] - x[i]), z[i] + m * (z[j] - z[i]), s[i] + m * (s[j] - s[i]))

    for i in range(len(x)):
        if ok[i]:
            if not cur and i > 0:
                cur.append(cross(i - 1, i))
            cur.append((x[i], z[i], s[i]))
        elif cur:
            cur.append(cross(i - 1, i))
            runs.append(np.array(cur)); cur = []
    if cur:
        runs.append(np.array(cur))
    return [r for r in runs if len(r) >= 2 and (r[-1, 2] - r[0, 2]) > 0.5]


def num(v):
    try:
        return float(str(v).split(";")[0].replace("m", "").strip())
    except Exception:  # noqa: BLE001
        return None


def classify(tags):
    hw = tags.get("highway", "")
    if hw.endswith("_link"):
        return 7
    if hw in CLASS:
        return CLASS[hw]
    return 8


def width_of(tags, cls):
    w = num(tags.get("width")) if tags.get("width") else None
    if w is not None and 2.0 <= w <= 40.0:
        return w
    lanes = num(tags.get("lanes")) if tags.get("lanes") else None
    if lanes and cls <= 7:
        shoulder = 2.0 if cls <= 1 else (1.0 if cls <= 4 else 0.6)
        return min(30.0, lanes * 3.4 + shoulder)
    return DEF_W[cls]


# ------------------------------------------------------------------------------------------------------- main
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--refresh", action="store_true")
    ap.add_argument("--ring", type=float, default=2500.0)
    ap.add_argument("--overlap", type=float, default=2.0,
                    help="far roads start this far INSIDE the near clip rect (hand-off overlap, m)")
    a = ap.parse_args()
    t0 = time.time()
    T = Terrain()
    fx0, fz0, fx1, fz1 = T.far_rect
    bx0, bz0, bx1, bz1 = geo.bbox_world_rect()
    m = 64.0
    outer = (max(bx0 - a.ring, fx0 + m), max(bz0 - a.ring, fz0 + m), min(bx1 + a.ring, fx1 - m), min(bz1 + a.ring, fz1 - m))
    near_clip = tuple(json.load(open(ROADS_INDEX, encoding="utf-8"))["clip_rect"])
    inner = (near_clip[0] + a.overlap, near_clip[1] + a.overlap, near_clip[2] - a.overlap, near_clip[3] - a.overlap)
    log(f"campus bbox x[{bx0:.0f},{bx1:.0f}] z[{bz0:.0f},{bz1:.0f}]")
    log(f"outer (far-ring) rect x[{outer[0]:.0f},{outer[2]:.0f}] z[{outer[1]:.0f},{outer[3]:.0f}]")
    log(f"near clip rect {near_clip}  inner rect (overlap {a.overlap} m) {inner}")

    # ---- fetch (3x3 tiles over the outer rect, plus a river query)
    xs = np.linspace(outer[0], outer[2], 4); zs = np.linspace(outer[1], outer[3], 4)
    seen, ways = set(), []
    for ti in range(3):
        for tj in range(3):
            lat_n, lon_w = geo.world_to_latlon(xs[ti], zs[tj])
            lat_s, lon_e = geo.world_to_latlon(xs[ti + 1], zs[tj + 1])
            data = fetch_area(f"{ti}{tj}", float(lat_s), float(lon_w), float(lat_n), float(lon_e), a.refresh)
            for el in data.get("elements", []):
                if el.get("type") != "way" or el["id"] in seen or not el.get("geometry"):
                    continue
                seen.add(el["id"]); ways.append(el)
    lat_n, lon_w = geo.world_to_latlon(outer[0], outer[1])
    lat_s, lon_e = geo.world_to_latlon(outer[2], outer[3])
    rq = (f'[out:json][timeout:120];way["waterway"="river"]({float(lat_s):.6f},{float(lon_w):.6f},'
          f'{float(lat_n):.6f},{float(lon_e):.6f});out tags geom qt;')
    rivers = fetch_tile("rivers", rq, a.refresh).get("elements", [])
    wabash = []
    for el in rivers:
        if "wabash" in (el.get("tags", {}).get("name", "") or "").lower() and el.get("geometry"):
            g = el["geometry"]
            x, z = geo.latlon_to_world(np.array([p["lat"] for p in g]), np.array([p["lon"] for p in g]))
            wabash.append(LineString(np.column_stack([x, z])))
    log(f"fetched {len(ways)} highway ways, {len(rivers)} river ways ({len(wabash)} Wabash)")

    # ---- process
    recs, bridges = [], []
    stats = {"dropped_service": 0, "dropped_area": 0, "outside": 0, "short_path_bridge": 0}
    cls_len = np.zeros(9)
    for el in ways:
        tags = el.get("tags", {})
        hw = tags.get("highway", "")
        if tags.get("area") == "yes":
            stats["dropped_area"] += 1; continue
        if hw == "service" and (tags.get("service") in DROP_SERVICE):
            stats["dropped_service"] += 1; continue
        cls = classify(tags)
        g = el["geometry"]
        x, z = geo.latlon_to_world(np.array([p["lat"] for p in g]), np.array([p["lon"] for p in g]))
        xz0 = np.column_stack([x, z]).astype(np.float64)
        bridge = tags.get("bridge") not in (None, "no")
        tunnel = tags.get("tunnel") not in (None, "no") and not bridge
        try:
            layer = int(float(str(tags.get("layer", "0")).split(";")[0]))
        except ValueError:
            layer = 0
        layer = max(-5, min(5, layer))
        xz, s = resample(xz0, STEP)
        if len(xz) < 2:
            continue
        L = float(s[-1])
        if cls == 8 and L < 40.0:
            stats["short_path_bridge"] += 1; continue
        ground = T.height(xz[:, 0], xz[:, 1])
        if bridge or tunnel:
            u = s / L if L > 0 else np.zeros_like(s)
            y = ground[0] + u * (ground[-1] - ground[0])
            if bridge:
                y = np.maximum(y, ground + 0.5)
        else:
            y = ground.copy()
        # lift (baked): 0.06 m at the near clip rect -> 0.30 m 300 m beyond it
        d = rect_dist_outside(xz[:, 0], xz[:, 1], near_clip)
        y = y + 0.06 + 0.24 * np.clip(d / 300.0, 0.0, 1.0)
        crosses = bool(bridge and wabash and any(LineString(xz0).intersects(r) for r in wabash))
        brec = None
        if bridge and (crosses or L >= 60.0 or cls <= 4):
            brec = {"osm_id": el["id"], "name": tags.get("name", ""), "ref": tags.get("ref", ""),
                    "highway": hw, "length_m": round(L, 1), "crosses_wabash": crosses,
                    "center_xz": [round(float(xz[len(xz) // 2, 0]), 1), round(float(xz[len(xz) // 2, 1]), 1)],
                    "deck_min_clear_m": round(float(np.min(y - ground)), 2),
                    "deck_max_clear_m": round(float(np.max(y - ground)), 2),
                    "polylines": []}
            bridges.append(brec)
        # clip to outside(inner) & inside(outer)
        y_of_s = lambda ss: np.interp(ss, s, y)  # noqa: E731
        runs = clip_runs(xz, s, inner, outer)
        if not runs:
            stats["outside"] += 1; continue
        w = width_of(tags, cls)
        flags = (1 if bridge else 0) | (2 if tunnel else 0) | (4 if tags.get("oneway") in ("yes", "1", "-1") else 0)
        for r in runs:
            P = np.column_stack([r[:, 0], y_of_s(r[:, 2]), r[:, 1]])
            dd = rect_dist_outside(P[:, 0], P[:, 2], near_clip)
            tol_y = 0.1 if float(dd.min()) < 300.0 else 0.25
            idx = rdp3(P, r[:, 2], 0.75, tol_y)
            P = P[idx]
            # split very long polylines (u16 count) -- practically never needed
            for k0 in range(0, len(P) - 1, 60000):
                part = P[k0:k0 + 60001]
                if brec is not None:
                    brec["polylines"].append(len(recs))
                recs.append((part, cls, flags, w, layer))
                cls_len[cls] += float(np.sum(np.linalg.norm(np.diff(part[:, [0, 2]], axis=0), axis=1)))

    # ---- write (temp + swap)
    nv = sum(len(r[0]) for r in recs)
    os.makedirs(DATA, exist_ok=True)
    tmp = OUT + ".tmp"
    with open(tmp, "wb") as f:
        f.write(b"FRD1")
        f.write(struct.pack("<IIff", len(recs), nv, QXZ, QY))
        f.write(struct.pack("<4f", *inner)); f.write(struct.pack("<4f", *near_clip)); f.write(struct.pack("<4f", *outer))
        hdr = bytearray()
        for P, cls, flags, w, layer in recs:
            hdr += struct.pack("<HBBHbB", len(P), cls, flags, int(round(w * 100.0)), layer, 0)
        f.write(hdr)
        allp = np.concatenate([r[0] for r in recs])
        q = np.column_stack([allp[:, 0] / QXZ, allp[:, 2] / QXZ, allp[:, 1] / QY])
        if np.abs(q).max() > 32767:
            raise RuntimeError("vertex out of int16 range")
        f.write(np.round(q).astype("<i2").tobytes())
    os.replace(tmp, OUT)

    wab = [b for b in bridges if b["crosses_wabash"]]
    meta = {"version": 1, "format": "FRD1 (see tools/map/bake_far_roads.py docstring)",
            "outer_rect": [round(v, 2) for v in outer], "near_clip_rect": list(near_clip),
            "inner_rect": [round(v, 2) for v in inner], "overlap_m": a.overlap,
            "polylines": len(recs), "vertices": nv, "bytes": os.path.getsize(OUT),
            "class_length_km": {str(i): round(cls_len[i] / 1000.0, 2) for i in range(9)},
            "bridges": bridges, "wabash_crossings": wab}
    tmpm = OUT_META + ".tmp"
    json.dump(meta, open(tmpm, "w", encoding="utf-8"), indent=1)
    os.replace(tmpm, OUT_META)

    log(f"stats {stats}")
    log(f"class length km (0 mw,1 trunk,2 pri,3 sec,4 ter,5 res,6 svc,7 link,8 path-bridge): "
        f"{[round(v / 1000, 1) for v in cls_len]}")
    log(f"bridges kept: {len(bridges)} ({sum(1 for b in bridges if b['polylines'])} with far polylines)")
    log("Wabash crossings (polylines=[] means inside the near clip rect -> owned by data/purdue/roads):")
    for b in sorted(wab, key=lambda b: b["center_xz"][1]):
        log(f"  way/{b['osm_id']:<11} {b['name'] or '-':<36} ref={b['ref'] or '-':<10} {b['highway']:<12} "
            f"L={b['length_m']:7.1f} center={b['center_xz']} clear[{b['deck_min_clear_m']},{b['deck_max_clear_m']}] "
            f"far_polys={len(b['polylines'])}")
    log(f"wrote {OUT}: {len(recs)} polylines, {nv} verts, {os.path.getsize(OUT) / 1e6:.2f} MB  ({time.time() - t0:.1f}s)")
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    open(LOG, "w", encoding="utf-8").write("\n".join(_log_lines) + "\n")


if __name__ == "__main__":
    main()
