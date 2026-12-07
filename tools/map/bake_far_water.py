"""Bake the far Wabash River surface (lod & perf worker, MAP team).

The near water (tools/map/bake_paths.py -> data/purdue/paths/water_*.bin, shaders/foliage_water.gdshader) only
covers the near terrain grid. It fades out over a noisy band between WATER_EDGE_INNER and WATER_EDGE_OUTER (same
rects as bake_terrain.py and the shader). Beyond that band the Wabash used to read as a flat grass channel. This
bake adds a render-only far river surface from OSM relation/1603405 (Wabash River riverbank multipolygon, fetched
unclipped from Overpass and cached in build/cache/map/far_water_wabash.json). It is clipped to the far-ring outer
rect (same as bake_far_roads.py) minus the water-band inner rect, where the near water is fully opaque.

Y is final. Beyond the fade band it is the DEM river level: the 10th percentile of uncarved TerrainData heights sampled
inside the riverbank polygon (k-nearest), plus LIFT (0.35 m). Inside the band, where the near water's bed is carved,
it is NEAR_BELOW (0.30 m) under the near-water surface (bake_paths river_level). See main() for the blend. The runtime renderer (CampusFarLodBuilder) cross-fades it with the near water using the same edge rects and
noise as foliage_water.gdshader, with an inverted alpha and dithered discard (opaque, cheap).

Output data/purdue/far_water.bin (little-endian), written to temp then swapped:
  header : b"FWT1", u32 vert_count, u32 tri_count, f32 quant_xz (0.25), f32 quant_y (0.02),
           f32 x4 edge_inner (x0,z0,x1,z1), f32 x4 edge_outer (x0,z0,x1,z1)            (52 bytes)
  verts  : int16 x, int16 z (* quant_xz), int16 y (* quant_y)                          (6 bytes each)
  tris   : u32 a, b, c                                                                  (12 bytes each)
Usage: python tools/map/bake_far_water.py [--refresh]
"""
from __future__ import annotations
import argparse, json, os, struct, sys, time
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402
import bake_far_roads as fr  # noqa: E402  (overpass fetch + TerrainData twin)
import shapely  # noqa: E402
from shapely.geometry import LineString, Polygon, box  # noqa: E402
from shapely.ops import linemerge, polygonize, unary_union  # noqa: E402

REL_ID = 1603405
OUT = os.path.join(fr.DATA, "far_water.bin")
LOG = os.path.join(geo.REPO, "build", "logs", "map", "bake_far_water.log")
QXZ, QY = 0.25, 0.02
LIFT = 0.35
CELL = 32.0  # triangulation grid cell (m); bounds triangle size so the bank drape follows the terrain
SEG = 12.0   # shoreline vertex spacing (m)
DRAPE = 0.12  # min height above the TerrainData-twin surface (shore drape)
WATER_EDGE_INNER = (-2800.0, -2000.0, 1520.0, 2165.0)
WATER_EDGE_OUTER = (-3180.0, -2380.0, 1900.0, 2545.0)


NEAR_BELOW = 0.30


def log(*a):
    fr.log(*a)


def water_edge_keep(X, Z):
    """Twin of bake_terrain.water_edge_keep: 1 inside the inner rect, smoothly 0 at/after the outer rect."""
    ix0, iz0, ix1, iz1 = WATER_EDGE_INNER
    ox0, oz0, ox1, oz1 = WATER_EDGE_OUTER
    t = np.maximum(np.maximum((ix0 - X) / (ix0 - ox0), (iz0 - Z) / (iz0 - oz0)),
                   np.maximum((X - ix1) / (ox1 - ix1), (Z - iz1) / (oz1 - iz1)))
    t = np.clip((t - 0.1) / 0.9, 0.0, 1.0)
    return 1.0 - t * t * (3.0 - 2.0 * t)


def fetch_relation(refresh):
    q = f"[out:json][timeout:120];relation({REL_ID});out geom;"
    return fr.fetch_tile("water_wabash_rel", q, refresh)


def to_xz(geom):
    lat = np.array([p["lat"] for p in geom]); lon = np.array([p["lon"] for p in geom])
    x, z = geo.latlon_to_world(lat, lon)
    return np.column_stack([x, z])


def assemble(rel):
    outers, inners = [], []
    for m in rel.get("members", []):
        if m.get("type") != "way" or not m.get("geometry"):
            continue
        ls = LineString(to_xz(m["geometry"]))
        (inners if m.get("role") == "inner" else outers).append(ls)
    op = list(polygonize(linemerge(unary_union(outers)))) if outers else []
    ip = list(polygonize(linemerge(unary_union(inners)))) if inners else []
    g = unary_union(op)
    if ip:
        g = g.difference(unary_union(ip))
    return shapely.make_valid(g), len(outers), len(inners)


def triangulate(g):
    """Grid-clip into CELL squares, constrained Delaunay per piece."""
    tris = []
    x0, z0, x1, z1 = g.bounds
    shapely.prepare(g)
    for cz in np.arange(np.floor(z0 / CELL) * CELL, z1, CELL):
        for cx in np.arange(np.floor(x0 / CELL) * CELL, x1, CELL):
            cb = box(cx, cz, cx + CELL, cz + CELL)
            if not g.intersects(cb):
                continue
            piece = g.intersection(cb)
            for p in getattr(piece, "geoms", [piece]):
                if p.geom_type != "Polygon" or p.area < 1.0:
                    continue
                for t in shapely.constrained_delaunay_triangles(p).geoms:
                    c = np.asarray(t.exterior.coords)[:3]
                    tris.append(c)
    return np.array(tris)  # (n,3,2)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--refresh", action="store_true")
    a = ap.parse_args()
    t0 = time.time()
    T = fr.Terrain()
    fx0, fz0, fx1, fz1 = T.far_rect
    bx0, bz0, bx1, bz1 = geo.bbox_world_rect()
    outer = (max(bx0 - 2500.0, fx0 + 64.0), max(bz0 - 2500.0, fz0 + 64.0),
             min(bx1 + 2500.0, fx1 - 64.0), min(bz1 + 2500.0, fz1 - 64.0))
    data = fetch_relation(a.refresh)
    rels = [e for e in data.get("elements", []) if e.get("type") == "relation" and e.get("id") == REL_ID]
    if not rels:
        raise SystemExit("relation not found")
    rel = rels[0]
    log("relation", REL_ID, rel.get("tags", {}).get("name"), rel.get("tags", {}).get("natural"),
        rel.get("tags", {}).get("water"), "members", len(rel.get("members", [])))
    g, no, ni = assemble(rel)
    log(f"assembled: outer ways {no} inner ways {ni} area {g.area / 1e6:.3f} km2 bounds {[round(v) for v in g.bounds]}")
    g = g.intersection(box(*outer)).difference(box(*WATER_EDGE_INNER))
    g = g.simplify(1.0, preserve_topology=True)
    log(f"clipped to outer {tuple(round(v) for v in outer)} minus inner {WATER_EDGE_INNER}: area {g.area / 1e6:.3f} km2")
    if g.is_empty:
        raise SystemExit("empty after clip")

    # ---- river level
    # (a) DEM level: the hydro-flattened DEM channel, from TerrainData-twin samples on an 8 m grid inside the
    #     riverbank polygon where the terrain is NOT carved (water_edge_keep == 0), 10th percentile of 16 nearest.
    # (b) near-water level: inside the fade band the terrain is carved under the near water, whose surface is the
    #     bank height (4 m outside the polygon) 15th percentile - 0.35 (bake_paths.river_level). There the far
    #     surface sits NEAR_BELOW under it, so the near water keeps its depth tint and dithers out over it.
    # Blend: y = mix(dem + LIFT, near - NEAR_BELOW, clamp(keep * 4, 0, 1)) - (b) across most of the band, (a) at
    #     and beyond the outer rect (where the near water alpha is already ~0).
    from scipy.spatial import cKDTree
    full, _, _ = assemble(rel)
    full = full.intersection(box(outer[0] - 200, outer[1] - 200, outer[2] + 200, outer[3] + 200))
    gx0, gz0, gx1, gz1 = full.bounds
    GX, GZ = np.meshgrid(np.arange(gx0, gx1, 8.0), np.arange(gz0, gz1, 8.0))
    GX = GX.ravel(); GZ = GZ.ravel()
    m = shapely.contains_xy(full.buffer(-8.0), GX, GZ) & (water_edge_keep(GX, GZ) <= 0.0)
    sx, sz = GX[m], GZ[m]
    sh = T.height(sx, sz)
    log(f"uncarved DEM samples inside river: {len(sh)} (h {sh.min():.2f}..{sh.max():.2f})")
    kd = cKDTree(np.column_stack([sx, sz]))
    ring = full.buffer(4.0, quad_segs=2).boundary
    nb = max(int(ring.length / 8.0), 8)
    bxy = np.array([ring.interpolate(i / nb, normalized=True).coords[0] for i in range(nb)])
    bh = T.height(bxy[:, 0], bxy[:, 1])
    bkd = cKDTree(bxy)

    tr = triangulate(g.segmentize(SEG))
    flat = tr.reshape(-1, 2)
    q = np.round(flat / QXZ).astype(np.int64)
    uq, inv = np.unique(q, axis=0, return_inverse=True)
    inv = inv.ravel()
    vxz = uq * QXZ
    _, ii = kd.query(vxz, k=min(16, len(sh)))
    lvl = np.percentile(sh[ii], 10, axis=1)
    _, bi = bkd.query(vxz, k=min(24, len(bh)))
    near_lvl = np.percentile(bh[bi], 15, axis=1) - 0.35
    kw = np.clip(water_edge_keep(vxz[:, 0], vxz[:, 1]) * 4.0, 0.0, 1.0)
    # compare with the rendered terrain (TerrainData twin) at the verts: report how much sits under ground
    th = T.height(vxz[:, 0], vxz[:, 1])
    y = (1.0 - kw) * (lvl + LIFT) + kw * (near_lvl - NEAR_BELOW)
    # Shore drape: where the coarse far terrain rises through the flat surface (32 m triangles => sawtooth
    # shorelines), lift the vertex onto the terrain so the outline follows the smooth OSM riverbank.
    draped = int((y < th + DRAPE).sum())
    y = np.maximum(y, th + DRAPE)
    log(f"draped verts {draped}")
    log(f"band verts (keep>0): {int((kw > 0).sum())}; near_lvl-dem in band med "
        f"{np.median((near_lvl - lvl)[kw > 0]) if (kw > 0).any() else 0:.2f}")
    idx = inv.reshape(-1, 3)
    # wind CCW seen from +Y (Godot front faces are clockwise in screen; the renderer fixes winding anyway)
    p0, p1, p2 = vxz[idx[:, 0]], vxz[idx[:, 1]], vxz[idx[:, 2]]
    cr = (p1[:, 0] - p0[:, 0]) * (p2[:, 1] - p0[:, 1]) - (p1[:, 1] - p0[:, 1]) * (p2[:, 0] - p0[:, 0])
    idx = idx[np.abs(cr) > 1e-6]
    log(f"verts {len(vxz)} tris {len(idx)}; level {lvl.min():.2f}..{lvl.max():.2f}; "
        f"water-terrain dy p5/p50/p95 {np.percentile(y - th, 5):.2f}/{np.percentile(y - th, 50):.2f}/"
        f"{np.percentile(y - th, 95):.2f}")
    # samples along z for the log (north -> south)
    for zq in range(int(g.bounds[1]) // 500 * 500, int(g.bounds[3]), 500):
        m = np.abs(vxz[:, 1] - zq) < 40
        if m.any():
            log(f"  z~{zq}: x {vxz[m, 0].min():.0f}..{vxz[m, 0].max():.0f} dem {np.median(lvl[m]):.2f} y {np.median(y[m]):.2f} "
                f"terrain med {np.median(th[m]):.2f}")
    qv = np.column_stack([np.round(vxz[:, 0] / QXZ), np.round(vxz[:, 1] / QXZ), np.round(y / QY)]).astype("<i2")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    tmp = OUT + ".tmp"
    with open(tmp, "wb") as f:
        f.write(b"FWT1")
        f.write(struct.pack("<IIff", len(qv), len(idx), QXZ, QY))
        f.write(struct.pack("<4f", *WATER_EDGE_INNER))
        f.write(struct.pack("<4f", *WATER_EDGE_OUTER))
        f.write(qv.tobytes())
        f.write(idx.astype("<u4").tobytes())
    os.replace(tmp, OUT)
    log(f"wrote {OUT} ({os.path.getsize(OUT)} bytes) in {time.time() - t0:.1f}s")
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    open(LOG, "w", encoding="utf-8").write("\n".join(fr._log_lines) + "\n")


if __name__ == "__main__":
    main()
