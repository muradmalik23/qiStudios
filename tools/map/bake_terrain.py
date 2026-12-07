"""Bake the continuous real-elevation terrain for the BOILER DOWN Purdue map (terrain worker).

Outputs (data/purdue/):
  terrain_h2m.bin   float32 LE, world-Y, 2 m grid, world-axis aligned, row-major (j = +Z rows, i = +X cols)
  terrain_far.bin   float32 LE, world-Y, 32 m grid over the (inscribed) 10 km DEM tile
  terrain_meta.json grid origins (world x/z of sample [0,0]), spacing, w/h, y min/max, datum, per-tile min/max,
                    water levels, "lod".  bake_splat.py adds the "splat" key.
  terrain_lod.bin   float32 LE coarse-LOD vertex heights for the streamer's LOD1..3 (strides 2/4/8), lowered so the
                    coarse triangles never rise above the 2 m surface (draped roads stay visible at distance).

Processing:
  * near grid: 3x3 median (kills residual LiDAR spikes at building edges) + gaussian sigma 0.7 m at the native 1 m
    DEM resolution, then bilinear sample at the 2 m grid points (world -> lat/lon -> UTM via tools/map/geo.py).
  * water: OSM natural=water polygons are carved into a shallow bed (ponds are flattened to their shoreline level
    first) so the walkways worker's water surface (placed at the shoreline level from terrain_meta.json "water")
    never z-fights the ground.
  * far grid: 4 m block-mean + gaussian (~8 m) of the whole tile, sampled every 32 m.  Far samples that lie inside
    the near rect are overwritten with the coincident near samples so the far/near boundary vertices are identical.
Usage: python tools/map/bake_terrain.py [--lod-only]
"""
from __future__ import annotations
import json, math, os, sys, time
import numpy as np
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402

NEAR_SP = 2.0
NEAR_X0 = -3200.0          # multiple of 32 so far/near grids coincide
NEAR_Z0 = -2432.0
NEAR_N = 2561              # 5120 m square: bbox (+200 m margin) fits, and 5x5 quadtree roots of 1024 m
FAR_SP = 32.0
TILE_CELLS = 64            # per-tile min/max (128 m tiles) for the streamer's AABBs

WATER_MAX_DEPTH = {"river": 2.2, "default": 1.4}
WATER_SLOPE = 0.35         # bed depth gained per metre from the shore


def log(*a):
    print(f"[bake_terrain {time.strftime('%H:%M:%S')}]", *a, flush=True)


def world_grid(x0, z0, sp, w, h):
    xs = x0 + np.arange(w) * sp
    zs = z0 + np.arange(h) * sp
    return np.meshgrid(xs, zs)


def sample_crop(arr, x0u, y0u, e, n):
    """Bilinear sample of a 1 m pixel-is-area raster whose top-left pixel corner is (x0u, y0u)."""
    c = (e - x0u) - 0.5
    r = (y0u - n) - 0.5
    c = np.clip(c, 0, arr.shape[1] - 1.001); r = np.clip(r, 0, arr.shape[0] - 1.001)
    c0 = np.floor(c).astype(np.int64); r0 = np.floor(r).astype(np.int64)
    fc = c - c0; fr = r - r0
    v00 = arr[r0, c0]; v01 = arr[r0, c0 + 1]; v10 = arr[r0 + 1, c0]; v11 = arr[r0 + 1, c0 + 1]
    return v00 * (1 - fc) * (1 - fr) + v01 * fc * (1 - fr) + v10 * (1 - fc) * fr + v11 * fc * fr


def world_to_utm(x, z):
    lat, lon = geo.world_to_latlon(x, z)
    return geo.latlon_to_utm(lat, lon)


def bake_near(dem, datum):
    X, Z = world_grid(NEAR_X0, NEAR_Z0, NEAR_SP, NEAR_N, NEAR_N)
    E, N = world_to_utm(X.ravel(), Z.ravel())
    pad = 12
    e_min, e_max = E.min() - pad, E.max() + pad
    n_min, n_max = N.min() - pad, N.max() + pad
    c0 = max(0, int(math.floor(e_min - dem.x0))); c1 = min(dem.cols, int(math.ceil(e_max - dem.x0)))
    r0 = max(0, int(math.floor(dem.y0 - n_max))); r1 = min(dem.rows, int(math.ceil(dem.y0 - n_min)))
    log("near crop rows", r0, r1, "cols", c0, c1)
    crop = np.array(dem.arr[r0:r1, c0:c1], dtype=np.float32)
    crop = ndimage.median_filter(crop, size=3)
    crop = ndimage.gaussian_filter(crop, sigma=0.7)
    h = sample_crop(crop, dem.x0 + c0, dem.y0 - r0, E, N).reshape(NEAR_N, NEAR_N) - datum
    return h.astype(np.float64)


def load_water_polys():
    from shapely.geometry import Polygon
    from shapely.ops import unary_union
    from shapely.validation import make_valid
    d = json.load(open(os.path.join(geo.REF, "green_parking_water.json"), encoding="utf-8"))
    out = []
    for f in d["features"]:
        if f["class"] != "natural=water":
            continue
        polys = []
        for ring in f["geometry"]:
            if len(ring) < 4:
                continue
            lat = np.array([p[0] for p in ring]); lon = np.array([p[1] for p in ring])
            x, z = geo.latlon_to_world(lat, lon)
            pg = make_valid(Polygon(np.column_stack([x, z])))
            if not pg.is_empty:
                polys.append(pg)
        if not polys:
            continue
        g = unary_union(polys)
        kind = (f.get("tags") or {}).get("water") or "pond"
        out.append({"id": f["osm_id"], "name": f.get("name"), "kind": kind, "geom": g})
    return out


def rasterize(geom, x0, z0, sp, w, h):
    """Boolean mask of grid sample points inside geom (cv2 polygon fill, holes respected)."""
    import cv2
    mask = np.zeros((h, w), np.uint8)
    geoms = getattr(geom, "geoms", [geom])

    def to_px(coords):
        a = np.asarray(coords)
        return np.round(np.column_stack([(a[:, 0] - x0) / sp, (a[:, 1] - z0) / sp]) * 8).astype(np.int32)

    for g in geoms:
        if g.geom_type != "Polygon":
            continue
        cv2.fillPoly(mask, [to_px(g.exterior.coords)], 1, lineType=cv2.LINE_8, shift=3)
        for r in g.interiors:
            cv2.fillPoly(mask, [to_px(r.coords)], 0, lineType=cv2.LINE_8, shift=3)
    return mask.astype(bool)


# Walkways' water meshes (shaders/foliage_water.gdshader) fade out across this map-edge band (inner rect alpha 1 ->
# outer rect alpha 0; xmin, zmin, xmax, zmax). The bed carve (and the splat wet-bed weight) fade out across the
# same band, so where the water surface stops nothing is left but natural DEM ground: no dry trough and no straight
# cut where the near grid hands over to the (uncarved) far grid.
WATER_EDGE_INNER = (-2800.0, -2000.0, 1520.0, 2165.0)
WATER_EDGE_OUTER = (-3180.0, -2380.0, 1900.0, 2545.0)
# tiny OSM water blobs are not drawn by walkways (bake_paths: non-river area < 150 m2 or 'Sinninger') -> no carve
WATER_MIN_AREA = 150.0


def water_edge_keep(X, Z):
    """1 inside the water fade band's inner rect, smoothly 0 at (and beyond) the outer rect."""
    ix0, iz0, ix1, iz1 = WATER_EDGE_INNER
    ox0, oz0, ox1, oz1 = WATER_EDGE_OUTER
    t = np.maximum(np.maximum((ix0 - X) / (ix0 - ox0), (iz0 - Z) / (iz0 - oz0)),
                   np.maximum((X - ix1) / (ox1 - ix1), (Z - iz1) / (oz1 - iz1)))
    # lag the water alpha a little (its noise is +-0.175) so the bed is never exposed dry inside the visible water
    t = np.clip((t - 0.1) / 0.9, 0.0, 1.0)
    return 1.0 - t * t * (3.0 - 2.0 * t)


def water_is_drawn(wtr):
    if wtr["kind"] == "river":
        return True
    return wtr["geom"].area >= WATER_MIN_AREA and "sinninger" not in (wtr["name"] or "").lower()


def fill_basin(h, geom):
    """Replace heights inside geom with a smooth membrane spanning the ground just outside it (raise only)."""
    minx, minz, maxx, maxz = geom.bounds
    i0 = max(0, int((minx - NEAR_X0) / NEAR_SP) - 3); i1 = min(NEAR_N, int((maxx - NEAR_X0) / NEAR_SP) + 4)
    j0 = max(0, int((minz - NEAR_Z0) / NEAR_SP) - 3); j1 = min(NEAR_N, int((maxz - NEAR_Z0) / NEAR_SP) + 4)
    m = rasterize(geom, NEAR_X0 + i0 * NEAR_SP, NEAR_Z0 + j0 * NEAR_SP, NEAR_SP, i1 - i0, j1 - j0)
    if not m.any():
        return 0
    sub = h[j0:j1, i0:i1]
    f = sub.copy()
    f[m] = float(np.median(sub[ndimage.binary_dilation(m, iterations=1) & ~m]))
    for _ in range(400):
        avg = 0.25 * (np.roll(f, 1, 0) + np.roll(f, -1, 0) + np.roll(f, 1, 1) + np.roll(f, -1, 1))
        f[m] = avg[m]
    sub[m] = np.maximum(sub[m], f[m])
    return int(m.sum())


def carve_water(h):
    waters = load_water_polys()
    levels = []
    X, Z = world_grid(NEAR_X0, NEAR_Z0, NEAR_SP, NEAR_N, NEAR_N)
    keep = water_edge_keep(X.reshape(NEAR_N, NEAR_N), Z.reshape(NEAR_N, NEAR_N))
    del X, Z
    for wtr in waters:
        g = wtr["geom"]
        if not water_is_drawn(wtr):
            # no water surface is drawn here: don't carve, and fill the LiDAR basin (the DEM still holds the
            # pond's ~1 m hollow) back to natural lawn with a membrane (Laplace) fill from the surrounding ground
            n_fill = fill_basin(h, g.buffer(5.0))
            log(f"water {wtr['id']} {wtr['name']} {wtr['kind']} area={g.area:.1f} m2: not drawn -> no carve, "
                f"basin filled ({n_fill} cells)")
            continue
        minx, minz, maxx, maxz = g.bounds
        if maxx < NEAR_X0 or minx > NEAR_X0 + (NEAR_N - 1) * NEAR_SP or maxz < NEAR_Z0 or minz > NEAR_Z0 + (NEAR_N - 1) * NEAR_SP:
            continue
        mask = rasterize(g, NEAR_X0, NEAR_Z0, NEAR_SP, NEAR_N, NEAR_N)
        if mask.sum() < 2:
            continue
        # shoreline level: 20th percentile of the ring-adjacent samples (just outside the polygon)
        ring = ndimage.binary_dilation(mask, iterations=1) & ~mask
        shore = h[ring]
        is_river = wtr["kind"] == "river"
        level = float(np.percentile(shore, 20)) if shore.size else float(np.median(h[mask]))
        dist = ndimage.distance_transform_edt(mask) * NEAR_SP  # metres to the nearest outside sample
        maxd = WATER_MAX_DEPTH["river" if is_river else "default"]
        depth = np.minimum(maxd, np.maximum(0.0, dist - 1.0) * WATER_SLOPE + 0.25) * keep
        if is_river:
            # river: keep the (hydro-flattened, gently falling) surface, carve below it
            h[mask] = h[mask] - depth[mask]
            surf = float(np.median(h[ring])) if shore.size else level
            levels.append({"id": wtr["id"], "name": wtr["name"], "kind": "river", "level_y": round(surf, 3),
                           "note": "river surface follows terrain: use height_at on bank samples (~0.25 m above bed edge)"})
        else:
            h[mask] = np.minimum(h[mask], level) - depth[mask]
            levels.append({"id": wtr["id"], "name": wtr["name"], "kind": wtr["kind"], "level_y": round(level, 3)})
        log(f"water {wtr['id']} {wtr['name']} {wtr['kind']} cells={int(mask.sum())} level={level:.2f}")
    return levels


def bake_far(dem, datum, near):
    # world rect inscribed in the UTM tile (the tile is slightly rotated vs. world axes)
    e0, n0, e1, n1 = dem.utm_extent()
    cx = np.array([e0, e1, e1, e0]) ; cy = np.array([n0, n0, n1, n1])
    from pyproj import Transformer
    inv = Transformer.from_crs("EPSG:26916", "EPSG:4269", always_xy=True)
    xs, zs = [], []
    # densify the tile border and take the inscribed rect
    t = np.linspace(0, 1, 200)
    border_e = np.concatenate([e0 + (e1 - e0) * t, np.full_like(t, e1), e1 - (e1 - e0) * t, np.full_like(t, e0)])
    border_n = np.concatenate([np.full_like(t, n0), n0 + (n1 - n0) * t, np.full_like(t, n1), n1 - (n1 - n0) * t])
    lon, lat = inv.transform(border_e, border_n)
    bx, bz = geo.latlon_to_world(lat, lon)
    seg = len(t)
    south = bz[0:seg].min()            # n0 edge = south = max world z ... (z = -north)
    east = bx[seg:2 * seg].min()
    north = bz[2 * seg:3 * seg].max()
    west = bx[3 * seg:4 * seg].max()
    # south edge has n = n0 (min northing) -> largest z; inscribed uses min over that edge
    inset = 20.0
    fx0 = math.ceil((west + inset - NEAR_X0) / FAR_SP) * FAR_SP + NEAR_X0
    fx1 = math.floor((east - inset - NEAR_X0) / FAR_SP) * FAR_SP + NEAR_X0
    fz0 = math.ceil((north + inset - NEAR_Z0) / FAR_SP) * FAR_SP + NEAR_Z0
    fz1 = math.floor((south - inset - NEAR_Z0) / FAR_SP) * FAR_SP + NEAR_Z0
    fw = int(round((fx1 - fx0) / FAR_SP)) + 1
    fh = int(round((fz1 - fz0) / FAR_SP)) + 1
    log("far rect", fx0, fz0, fx1, fz1, fw, fh)
    # smoothed full tile: 4 m block mean then gaussian sigma 2 px (~8 m)
    arr = np.asarray(dem.arr, dtype=np.float32)
    R, C = (dem.rows // 4) * 4, (dem.cols // 4) * 4
    blk = arr[:R, :C].reshape(R // 4, 4, C // 4, 4).mean(axis=(1, 3))
    blk = ndimage.gaussian_filter(blk, sigma=2.0)
    X, Z = world_grid(fx0, fz0, FAR_SP, fw, fh)
    E, N = world_to_utm(X.ravel(), Z.ravel())
    c = (E - dem.x0) / 4.0 - 0.5; r = (dem.y0 - N) / 4.0 - 0.5
    hf = ndimage.map_coordinates(blk, [r, c], order=1, mode="nearest").reshape(fh, fw) - datum
    # overwrite coincident samples inside the near rect with the near values
    step = int(FAR_SP / NEAR_SP)
    i_off = int(round((NEAR_X0 - fx0) / FAR_SP)); j_off = int(round((NEAR_Z0 - fz0) / FAR_SP))
    nf = (NEAR_N - 1) // step + 1
    sub = near[::step, ::step]
    hf[j_off:j_off + nf, i_off:i_off + nf] = sub
    # Blend the outer BLEND_M of the near grid toward the bilinear far surface so that, ON the near rect boundary,
    # near bilinear == far bilinear exactly (no step for height_at, no T-junction crack between the far mesh and
    # the coarsest near LOD).  The band lies outside the bbox (+>=200 m margin), so campus heights are untouched.
    BLEND_M = 64.0
    jj, ii = np.mgrid[0:NEAR_N, 0:NEAR_N]
    fr = j_off + jj * (NEAR_SP / FAR_SP); fc = i_off + ii * (NEAR_SP / FAR_SP)
    farup = ndimage.map_coordinates(hf, [fr, fc], order=1, mode="nearest")
    edge = np.minimum(np.minimum(ii, NEAR_N - 1 - ii), np.minimum(jj, NEAR_N - 1 - jj)) * NEAR_SP
    t = np.clip(1.0 - edge / BLEND_M, 0.0, 1.0)
    wgt = t * t * (3 - 2 * t)
    near[:] = near * (1 - wgt) + farup * wgt
    hf[j_off:j_off + nf, i_off:i_off + nf] = near[::step, ::step]
    return hf.astype(np.float64), (fx0, fz0, fw, fh, i_off, j_off, nf)


LOD_STRIDES = (2, 4, 8)    # streamer LOD1..3 vertex strides in near samples (4 / 8 / 16 m)


def _coarse_interp_excess(near, s):
    """Coarse grid near[::s, ::s] interpolated per triangle (diagonal (i,j)->(i+1,j+1), same as the runtime) at every
    fine sample, minus the fine height.  Positive = coarse surface above the fine (2 m) surface."""
    n = near.shape[0]
    c = near[::s, ::s].astype(np.float64)
    m = c.shape[0]
    idx = np.arange(n)
    ci = np.minimum(idx // s, m - 2)
    f = (idx - ci * s) / float(s)
    CJ, CI = np.meshgrid(ci, ci, indexing="ij")
    FZ, FX = np.meshgrid(f, f, indexing="ij")
    a = c[CJ, CI]; b = c[CJ, CI + 1]; cc = c[CJ + 1, CI + 1]; d = c[CJ + 1, CI]
    up = FX >= FZ
    interp = np.where(up, a + (b - a) * FX + (cc - b) * FZ, a + (cc - d) * FX + (d - a) * FZ)
    return interp - near, CJ, CI, m


def bake_lod(near):
    """Conservative coarse-LOD vertex heights.  Each coarse vertex is lowered by the largest amount the coarse
    triangulation pokes above the 2 m surface in any of its 4 adjacent cells, so LOD1+ terrain never covers the
    draped roads / walks / props that sit exactly on the 2 m surface (they may float by the residual instead)."""
    out = []
    for s in LOD_STRIDES:
        ex, CJ, CI, m = _coarse_interp_excess(near, s)
        ex = np.maximum(ex, 0.0)
        cell = np.zeros((m - 1, m - 1))
        np.maximum.at(cell, (CJ.ravel(), CI.ravel()), ex.ravel())
        low = np.zeros((m, m))
        low[:-1, :-1] = np.maximum(low[:-1, :-1], cell)
        low[1:, :-1] = np.maximum(low[1:, :-1], cell)
        low[:-1, 1:] = np.maximum(low[:-1, 1:], cell)
        low[1:, 1:] = np.maximum(low[1:, 1:], cell)
        lod = near[::s, ::s].astype(np.float64) - low
        chk, _, _, _ = _coarse_interp_excess_from(lod, near, s)
        log(f"lod stride {s}: lowering p50 {np.percentile(low, 50):.3f} p99 {np.percentile(low, 99):.3f} "
            f"max {low.max():.2f}; residual excess max {chk:.4f}")
        out.append(lod.astype("<f4"))
    return out


def _coarse_interp_excess_from(c, near, s):
    """Max (coarse c interpolated - near) over all fine samples (verification of bake_lod)."""
    n = near.shape[0]
    m = c.shape[0]
    idx = np.arange(n)
    ci = np.minimum(idx // s, m - 2)
    f = (idx - ci * s) / float(s)
    CJ, CI = np.meshgrid(ci, ci, indexing="ij")
    FZ, FX = np.meshgrid(f, f, indexing="ij")
    a = c[CJ, CI]; b = c[CJ, CI + 1]; cc = c[CJ + 1, CI + 1]; d = c[CJ + 1, CI]
    up = FX >= FZ
    interp = np.where(up, a + (b - a) * FX + (cc - b) * FZ, a + (cc - d) * FX + (d - a) * FZ)
    return float((interp - near).max()), None, None, None


def write_lod(near, meta):
    """Writes data/purdue/terrain_lod.bin (levels concatenated) and sets meta["lod"]."""
    levels = bake_lod(near)
    path = os.path.join(geo.OUT_DIR, "terrain_lod.bin")
    tmp = path + ".tmp"
    with open(tmp, "wb") as fh:
        for a in levels:
            fh.write(a.tobytes())
    for _ in range(60):
        try:
            os.replace(tmp, path)
            break
        except OSError:
            time.sleep(1.0)
    off = 0
    desc = []
    for s, a in zip(LOD_STRIDES, levels):
        desc.append({"stride": s, "w": int(a.shape[1]), "h": int(a.shape[0]), "offset_floats": off})
        off += a.size
    meta["lod"] = {"file": "terrain_lod.bin", "levels": desc,
                   "note": "coarse LOD vertex heights (near[::stride] lowered so coarse triangles never rise above the 2 m surface)"}


def main_lod_only():
    meta_path = os.path.join(geo.OUT_DIR, "terrain_meta.json")
    meta = json.load(open(meta_path))
    near = np.fromfile(os.path.join(geo.OUT_DIR, "terrain_h2m.bin"), dtype="<f4").reshape(NEAR_N, NEAR_N)
    write_lod(near, meta)
    write_json_swap(meta, meta_path)
    log("lod written")


def _swap(tmp, path):
    for attempt in range(60):   # other agents' Godot runs may hold the file open (Windows lock)
        try:
            os.replace(tmp, path)
            return
        except OSError:
            time.sleep(1.0)
    raise SystemExit("could not replace " + path)


def write_bin_swap(arr, name):
    path = os.path.join(geo.OUT_DIR, name)
    arr.astype("<f4").tofile(path + ".tmp")
    _swap(path + ".tmp", path)


def write_json_swap(obj, path):
    with open(path + ".tmp", "w") as fh:
        json.dump(obj, fh, indent=1)
    _swap(path + ".tmp", path)


def main():
    t0 = time.time()
    dem = geo.Dem()
    datum = geo.datum_elev(dem)
    log("datum", datum)
    near = bake_near(dem, datum)
    log("near sampled", near.shape, float(near.min()), float(near.max()))
    water = carve_water(near)
    far, (fx0, fz0, fw, fh, i_off, j_off, nf) = bake_far(dem, datum, near)
    log("far", far.shape, float(far.min()), float(far.max()))

    os.makedirs(geo.OUT_DIR, exist_ok=True)
    write_bin_swap(near, "terrain_h2m.bin")
    write_bin_swap(far, "terrain_far.bin")

    nt = (NEAR_N - 1) // TILE_CELLS
    tmin = np.zeros((nt, nt)); tmax = np.zeros((nt, nt))
    for j in range(nt):
        for i in range(nt):
            blk = near[j * TILE_CELLS:(j + 1) * TILE_CELLS + 1, i * TILE_CELLS:(i + 1) * TILE_CELLS + 1]
            tmin[j, i] = blk.min(); tmax[j, i] = blk.max()

    meta_path = os.path.join(geo.OUT_DIR, "terrain_meta.json")
    old = json.load(open(meta_path)) if os.path.exists(meta_path) else {}
    meta = {
        "version": 1,
        "note": "float32 little-endian world-Y. index = j*w + i ; sample (i,j) at (origin_x + i*spacing, origin_z + j*spacing). +X east, +Z south.",
        "datum_navd88_m": datum,
        "near": {"file": "terrain_h2m.bin", "origin_x": NEAR_X0, "origin_z": NEAR_Z0, "spacing": NEAR_SP,
                 "w": NEAR_N, "h": NEAR_N, "y_min": float(near.min()), "y_max": float(near.max())},
        "far": {"file": "terrain_far.bin", "origin_x": fx0, "origin_z": fz0, "spacing": FAR_SP, "w": fw, "h": fh,
                "y_min": float(far.min()), "y_max": float(far.max()), "near_i_off": i_off, "near_j_off": j_off},
        "tiles": {"cells": TILE_CELLS, "size_m": TILE_CELLS * NEAR_SP, "nx": nt, "nz": nt,
                  "min": [round(float(v), 2) for v in tmin.ravel()], "max": [round(float(v), 2) for v in tmax.ravel()]},
        "water": water,
        "water_note": "terrain is carved into a bed under OSM natural=water; place water surfaces at level_y (ponds) / bank height (river).",
    }
    if "splat" in old:
        meta["splat"] = old["splat"]
    write_lod(near, meta)
    write_json_swap(meta, meta_path)

    # sanity report
    def hy(x, z):
        fi = (x - NEAR_X0) / NEAR_SP; fj = (z - NEAR_Z0) / NEAR_SP
        i0 = int(fi); j0 = int(fj); fx = fi - i0; fz = fj - j0
        a = near
        return (a[j0, i0] * (1 - fx) * (1 - fz) + a[j0, i0 + 1] * fx * (1 - fz) + a[j0 + 1, i0] * (1 - fx) * fz + a[j0 + 1, i0 + 1] * fx * fz)
    for name, x, z in [("bell", 0, 0), ("spawn", 0, 42), ("rossade", -372, -819), ("pmu", 243, 268),
                       ("slayter", -360, -1000), ("wabash_east", 1300, 400)]:
        log(f"check {name}: {hy(x, z):.2f}")
    gz, gx = np.gradient(near, NEAR_SP)
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    log("slope pct >35deg:", float((slope > 35).mean() * 100), "max", float(slope.max()))
    log("done in", round(time.time() - t0, 1), "s")


if __name__ == "__main__":
    if "--lod-only" in sys.argv:
        main_lod_only()
    else:
        main()
