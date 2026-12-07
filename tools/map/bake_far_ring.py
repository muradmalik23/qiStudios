"""Bake the far-ring building silhouettes (lod worker, MAP team).

Buildings OUTSIDE the playable campus bbox (geo.BBOX_*) but inside a ~2.5 km ring
(clamped to the terrain far grid so every building has ground under it):
Lafayette downtown east of the Wabash, the airport surroundings, West Lafayette
residential north/west. Render-only (CampusFarLodBuilder "FarRing"), no collision.

Source: Overpass API (OSM). Raw responses cached in build/cache/map/far_ring_*.json;
re-runs use the cache unless --refresh.

Output data/purdue/far_ring_buildings.bin (little-endian):
  header  : b"FRB1", u32 building_count, u32 vertex_count, f32 quant_m (0.25)
  per bldg: u8 vert_count, u8 height_dm/2 (h = v*0.5 m, 0..127.5), u8 kind, u8 shade
  verts   : int16 x, int16 z per vertex (world metres / quant_m), CCW in x/z
kind: 0 house, 1 apartment, 2 commercial, 3 industrial, 4 civic/church, 5 downtown
shade: 0..255 per-building colour jitter seed.

Usage: python tools/map/bake_far_ring.py [--refresh] [--ring 2500]
"""
from __future__ import annotations
import argparse, json, math, os, struct, sys, time, urllib.parse, urllib.request
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402
from shapely.geometry import Polygon  # noqa: E402

CACHE = os.path.join(geo.REPO, "build", "cache", "map")
OUT = os.path.join(geo.REPO, "data", "purdue", "far_ring_buildings.bin")
META = os.path.join(geo.REPO, "data", "purdue", "terrain_meta.json")
ENDPOINTS = ["https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter"]
QUANT = 0.25
DOWNTOWN = (1500.0, 2650.0, 300.0, 1600.0)  # Lafayette downtown (~40.4187N, -86.889E) x0,x1,z0,z1 (world)


def fetch_tile(name, s, w, n, e, refresh):
    path = os.path.join(CACHE, f"far_ring_{name}.json")
    if os.path.exists(path) and not refresh:
        return json.load(open(path, encoding="utf-8"))
    q = f"[out:json][timeout:180];(way[building]({s},{w},{n},{e});relation[building]({s},{w},{n},{e}););out tags geom qt;"
    last = None
    for ep in ENDPOINTS:
        for attempt in range(3):
            try:
                req = urllib.request.Request(ep, data=urllib.parse.urlencode({"data": q}).encode(),
                                             headers={"User-Agent": "qiStudios-map-bake/1.0"})
                with urllib.request.urlopen(req, timeout=240) as r:
                    data = json.loads(r.read().decode("utf-8"))
                os.makedirs(CACHE, exist_ok=True)
                json.dump(data, open(path, "w", encoding="utf-8"))
                print(f"  fetched {name}: {len(data.get('elements', []))} elements from {ep}")
                return data
            except Exception as ex:  # noqa: BLE001
                last = ex
                print(f"  {name} {ep} attempt {attempt + 1} failed: {ex}")
                time.sleep(5 + attempt * 10)
    raise RuntimeError(f"overpass failed for {name}: {last}")


def fetch_area(name, s, w, n, e, refresh, depth=0):
    """fetch_tile, splitting dense tiles (downtown) into 2x2 sub-tiles when Overpass times out."""
    try:
        return fetch_tile(name, s, w, n, e, refresh)
    except RuntimeError:
        if depth >= 2:
            raise
    els = []
    ms, mw = 0.5 * (s + n), 0.5 * (w + e)
    for k, (a, b, c, d) in enumerate([(s, w, ms, mw), (s, mw, ms, e), (ms, w, n, mw), (ms, mw, n, e)]):
        els += fetch_area(f"{name}_{k}", a, b, c, d, refresh, depth + 1).get("elements", [])
    return {"elements": els}


def classify(tags, area, cx, cz):
    b = (tags.get("building") or "yes").lower()
    if b in ("house", "detached", "semidetached_house", "bungalow", "terrace", "garage", "garages", "shed", "carport", "hut", "cabin"):
        k = 0
    elif b in ("apartments", "residential", "dormitory", "flats"):
        k = 1 if area > 220 else 0
    elif b in ("industrial", "warehouse", "manufacture", "hangar", "factory", "storage_tank", "barn", "farm_auxiliary", "silo"):
        k = 3
    elif b in ("church", "cathedral", "chapel", "school", "public", "civic", "government", "hospital", "university", "college", "courthouse", "fire_station"):
        k = 4
    elif b in ("commercial", "retail", "office", "supermarket", "hotel", "kiosk"):
        k = 2
    else:
        k = 0 if area < 260 else 2
    if DOWNTOWN[0] <= cx <= DOWNTOWN[1] and DOWNTOWN[2] <= cz <= DOWNTOWN[3] and k in (1, 2, 4) or (
            DOWNTOWN[0] <= cx <= DOWNTOWN[1] and DOWNTOWN[2] <= cz <= DOWNTOWN[3] and k == 0 and area > 180):
        k = 5
    return k


def height_of(tags, kind, area):
    def num(v):
        try:
            return float(str(v).split(";")[0].replace("m", "").strip())
        except Exception:  # noqa: BLE001
            return None
    h = num(tags.get("height")) if tags.get("height") else None
    if h is None and tags.get("building:levels"):
        lv = num(tags.get("building:levels"))
        if lv:
            h = lv * 3.2 + (1.5 if kind in (0,) else 0.8)
    if h is None:
        h = {0: 6.5, 1: 11.0, 2: 7.5, 3: 8.0, 4: 11.0, 5: 12.0}[kind]
        if kind in (2, 3) and area > 4000:
            h += 3.0
        if kind == 5 and area > 1500:
            h += 6.0
    return float(min(max(h, 3.0), 127.0))


def ring_of(el):
    if el["type"] == "way":
        g = el.get("geometry")
        return [g] if g else []
    out = []
    for m in el.get("members", []):
        if m.get("role") == "outer" and m.get("geometry"):
            out.append(m["geometry"])
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--refresh", action="store_true")
    ap.add_argument("--ring", type=float, default=2500.0)
    a = ap.parse_args()
    meta = json.load(open(META))
    far = meta["far"]
    fx0, fz0 = far["origin_x"], far["origin_z"]
    fx1, fz1 = fx0 + (far["w"] - 1) * far["spacing"], fz0 + (far["h"] - 1) * far["spacing"]
    bx0, bz0, bx1, bz1 = geo.bbox_world_rect()
    m = 64.0
    rx0, rz0 = max(bx0 - a.ring, fx0 + m), max(bz0 - a.ring, fz0 + m)
    rx1, rz1 = min(bx1 + a.ring, fx1 - m), min(bz1 + a.ring, fz1 - m)
    print(f"campus bbox x[{bx0:.0f},{bx1:.0f}] z[{bz0:.0f},{bz1:.0f}]  ring x[{rx0:.0f},{rx1:.0f}] z[{rz0:.0f},{rz1:.0f}]")
    # 3x3 tiles in lat/lon (Overpass-friendly)
    xs = np.linspace(rx0, rx1, 4); zs = np.linspace(rz0, rz1, 4)
    seen = set(); recs = []
    for ti in range(3):
        for tj in range(3):
            lat_n, lon_w = geo.world_to_latlon(xs[ti], zs[tj])
            lat_s, lon_e = geo.world_to_latlon(xs[ti + 1], zs[tj + 1])
            data = fetch_area(f"{ti}{tj}", float(lat_s), float(lon_w), float(lat_n), float(lon_e), a.refresh)
            for el in data.get("elements", []):
                key = (el["type"], el["id"])
                if key in seen:
                    continue
                seen.add(key)
                for ring in ring_of(el):
                    lat = np.array([p["lat"] for p in ring]); lon = np.array([p["lon"] for p in ring])
                    x, z = geo.latlon_to_world(lat, lon)
                    if len(x) < 4:
                        continue
                    cx, cz = float(x.mean()), float(z.mean())
                    if bx0 <= cx <= bx1 and bz0 <= cz <= bz1:
                        continue  # inside playable bbox -> campus_osm.json owns it
                    if not (rx0 <= cx <= rx1 and rz0 <= cz <= rz1):
                        continue
                    try:
                        poly = Polygon(np.column_stack([x, z]))
                        if not poly.is_valid:
                            poly = poly.buffer(0)
                        if poly.geom_type != "Polygon" or poly.area < 25.0:
                            continue
                    except Exception:  # noqa: BLE001
                        continue
                    area = poly.area
                    tags = el.get("tags", {})
                    kind = classify(tags, area, cx, cz)
                    # Small/medium buildings -> oriented bounding box (4 verts); large -> simplified outline.
                    if area < 600.0 or kind == 0:
                        simp = poly.minimum_rotated_rectangle
                    else:
                        simp = poly.simplify(2.0, preserve_topology=True)
                        if simp.geom_type != "Polygon" or len(simp.exterior.coords) > 25:
                            simp = poly.simplify(5.0, preserve_topology=True)
                        if simp.geom_type != "Polygon" or len(simp.exterior.coords) > 33:
                            simp = poly.minimum_rotated_rectangle
                    if simp.geom_type != "Polygon":
                        continue
                    pts = np.asarray(simp.exterior.coords)[:-1]
                    # CCW in standard x/y math sense (x east, z south) -> keep signed area > 0
                    sa = 0.5 * np.sum(pts[:, 0] * np.roll(pts[:, 1], -1) - np.roll(pts[:, 0], -1) * pts[:, 1])
                    if sa < 0:
                        pts = pts[::-1]
                    if len(pts) < 3 or len(pts) > 255:
                        continue
                    h = height_of(tags, kind, area)
                    shade = (el["id"] * 2654435761) & 0xFF
                    recs.append((pts, h, kind, shade))
    nv = sum(len(r[0]) for r in recs)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "wb") as f:
        f.write(b"FRB1"); f.write(struct.pack("<IIf", len(recs), nv, QUANT))
        hdr = bytearray()
        for pts, h, kind, shade in recs:
            hdr += struct.pack("<BBBB", len(pts), int(round(h * 2.0)) & 0xFF, kind, shade)
        f.write(hdr)
        allv = np.concatenate([r[0] for r in recs]) / QUANT
        f.write(np.clip(np.round(allv), -32767, 32767).astype("<i2").tobytes())
    kinds = np.bincount([r[2] for r in recs], minlength=6)
    tris = sum(len(r[0]) * 2 + (len(r[0]) - 2) for r in recs)
    print(f"wrote {OUT}: {len(recs)} buildings, {nv} verts, ~{tris} tris, {os.path.getsize(OUT) / 1e6:.2f} MB, kinds={kinds.tolist()}")


if __name__ == "__main__":
    main()
