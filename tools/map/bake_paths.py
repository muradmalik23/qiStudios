"""Bake pedestrian surfaces, parking lots, pitches, water and trees for the Purdue map (walkways worker).

Output: data/purdue/paths/
  index.json                         chunk/layer table + stats + lift/priority table
  <layer>_<cx>_<cz>.bin              one draped mesh per (layer, 160 m chunk)
  trees.bin                          float32 [x, y, z, scale, rot, kind] per tree
  water.json                         water bodies (id, name, kind, level_y) referenced by the water_* layers

Mesh .bin format ("PSB1", little endian):
  char[4] magic "PSB1" | u32 vcount | u32 icount | u32 flags (bit0: has RGBA8 colour)
  f32 pos[vcount*3] | f32 nrm[vcount*3] | (u8 rgba[vcount*4] if flags&1) | u32 idx[icount]
  Positions are world metres (node at origin). Y = terrain (data/purdue/terrain_h2m.bin, bilinear = TerrainData.height_at)
  + layer lift (PLAN section 4). Triangles are clipped to the terrain's 2 m grid cells, so every triangle lies inside one
  terrain cell and the drape follows the terrain exactly.

Pipeline: all pedestrian polygons (buffered footway/path/cycleway/steps/pedestrian lines + pedestrian areas + plazas)
are UNIONED (shapely.unary_union), then road surfaces and building footprints are subtracted. The union is split into
disjoint material regions (steps > brick > asphalt > dirt > concrete). Edging (0.25 m limestone / 0.45 m brick band) is
cut out of the union's OUTER boundary only (never along road curbs / building walls, never inside the union).
"""
from __future__ import annotations

import json, math, os, struct, sys, time
import numpy as np
import shapely
from shapely.geometry import LineString, Polygon, MultiPolygon, box, Point
from shapely.ops import unary_union

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402

REF = geo.REF
OUT = os.path.join(geo.OUT_DIR, "paths")
CHUNK = 160.0
CELL = 2.0

# layer -> (lift m, render_priority, has_colour)
LAYERS = {
    "parking": (0.03, 1, False),
    "pitch": (0.03, 1, True),
    "paving_concrete": (0.04, 2, False),
    "paving_brick": (0.04, 2, False),
    "paving_asphalt": (0.04, 2, False),
    "paving_dirt": (0.04, 2, False),
    "paving_steps": (0.04, 2, True),   # rgb = step direction (dx*0.5+0.5, dz*0.5+0.5)
    "edging": (0.04, 2, True),         # rgb = band colour (limestone / brick)
    "parking_lines": (0.06, 4, False),
    "pitch_lines": (0.06, 4, False),
    "water": (0.0, 0, True),           # Y = water level (flat); r = water body index / 255, g = river flag
}

LIMESTONE = (214, 206, 186, 255)
BRICK = (150, 72, 52, 255)
# named open lawns (ACCURACY_REVIEW P1 #9): discs (x, z, r) around landmarks + OSM ids of open malls / lawns
# no fill trees at all here (OSM trees stay): the real Bell Tower plaza has a few mature trees; spawn is (0, 42)
NO_FILL_DISCS = [(0.0, 0.0, 45.0), (0.0, 42.0, 14.0)]
OPEN_SPACE_DISCS = [(0.0, 0.0, 55.0),          # Bell Tower lawn
                    (-31.4, -106.7, 50.0),     # Hovde Hall front lawn
                    (23.4, -151.4, 55.0),      # Engineering Fountain
                    (-763.0, -548.0, 60.0),    # Slayter Hill bowl
                    (-141.0, 222.0, 40.0)]     # Founders Park lawn
OPEN_SPACE_IDS = {"way/158307947", "way/74154179", "way/301604963", "way/1098706602", "way/630081195",
                  "way/635838192", "way/547113855", "way/283275009", "way/327304066",
                  "way/283274213", "way/283274229"}  # malls, Founders, Bell Tower area, Slayter, Krach, Eng./Loeb
# water owned by landmark builders (Loeb, John Purdue memorial fountain)
LANDMARK_WATER = {"way/283274213", "way/283274229", "way/942935560"}
# keep clear of trees (props / statues placed by landmark builders): (x, z, radius)
TREE_CLEAR = [(80.0, 177.0, 6.0), (-49.0, 239.0, 6.0)]

T0 = time.time()


def log(*a):
    print(f"[{time.time() - T0:7.1f}s]", *a, flush=True)


# ----------------------------------------------------------------------------------------------------------- terrain
class Terrain:
    def __init__(self):
        m = json.load(open(os.path.join(geo.OUT_DIR, "terrain_meta.json")))
        n = m["near"]
        self.x0, self.z0, self.sp = float(n["origin_x"]), float(n["origin_z"]), float(n["spacing"])
        self.w, self.h = int(n["w"]), int(n["h"])
        self.g = np.fromfile(os.path.join(geo.OUT_DIR, n["file"]), dtype="<f4").reshape(self.h, self.w).astype(np.float64)
        self.water = {w["id"]: w for w in m.get("water", [])}
        self.meta = m

    def height(self, x, z):
        fi = np.clip((np.asarray(x) - self.x0) / self.sp, 0, self.w - 1.000001)
        fj = np.clip((np.asarray(z) - self.z0) / self.sp, 0, self.h - 1.000001)
        i0 = np.floor(fi).astype(np.int64); j0 = np.floor(fj).astype(np.int64)
        tx = fi - i0; tz = fj - j0
        g = self.g
        h00 = g[j0, i0]; h10 = g[j0, i0 + 1]; h01 = g[j0 + 1, i0]; h11 = g[j0 + 1, i0 + 1]
        # per-triangle planar (= TerrainData.height_at / the LOD0 mesh): diagonal (i,j)->(i+1,j+1)
        up = h00 + tx * (h10 - h00) + tz * (h11 - h10)
        lo = h00 + tz * (h01 - h00) + tx * (h11 - h01)
        return np.where(tx >= tz, up, lo)

    def normal(self, x, z):
        e = 1.0
        hx = self.height(np.asarray(x) + e, z) - self.height(np.asarray(x) - e, z)
        hz = self.height(x, np.asarray(z) + e) - self.height(x, np.asarray(z) - e)
        n = np.stack([-hx, np.full_like(hx, 2 * e), -hz], axis=1)
        return n / np.linalg.norm(n, axis=1, keepdims=True)


# ------------------------------------------------------------------------------------------------------------ inputs
def ll_ring(pts):
    a = np.asarray(pts, dtype=np.float64)
    if a.ndim != 2 or len(a) == 0:
        return np.zeros((0, 2))
    x, z = geo.latlon_to_world(a[:, 0], a[:, 1])
    return np.stack([x, z], axis=1)


def poly_from_rings(outer, inners=()):
    try:
        p = Polygon(outer, [r for r in inners if len(r) >= 4])
        if not p.is_valid:
            p = shapely.make_valid(p)
        return p
    except Exception:
        return None


def polys_of(g):
    if g is None or g.is_empty:
        return []
    if isinstance(g, Polygon):
        return [g]
    if hasattr(g, "geoms"):
        out = []
        for s in g.geoms:
            out.extend(polys_of(s))
        return out
    return []


def clean(g):
    if g is None or g.is_empty:
        return Polygon()
    g = shapely.make_valid(g)
    return MultiPolygon(polys_of(g)) if not isinstance(g, Polygon) else g


ROAD_W = {"motorway": 14.0, "trunk": 13.0, "primary": 12.0, "secondary": 10.0, "tertiary": 9.0, "residential": 8.0,
          "unclassified": 7.0, "living_street": 6.0, "primary_link": 6.5, "secondary_link": 6.0, "tertiary_link": 6.0,
          "service": 5.0, "busway": 7.0}
SERVICE_W = {"parking_aisle": 6.0, "driveway": 3.6, "alley": 4.0, "drive-through": 3.5, "emergency_access": 4.0}


def road_width(w):
    t = w.get("tags", {})
    if w.get("width_m") and 2.5 <= float(w["width_m"]) <= 40:
        return float(w["width_m"])
    hw = w["highway"]
    if hw == "service":
        return SERVICE_W.get(w.get("service") or t.get("service"), 5.0)
    lanes = w.get("lanes") or t.get("lanes")
    try:
        ln = int(str(lanes).split(";")[0])
        if 1 <= ln <= 8:
            return ln * 3.4 + 1.2
    except Exception:
        pass
    return ROAD_W.get(hw, 6.0)


def load_roads_bake():
    """Exact road surface from the roads worker's bake: union of the asphalt (layer 0) triangles of every
    data/purdue/roads/chunk_*.bin (QRD1, positions relative to the chunk centre). Bridge decks are excluded
    (elevated: the ground under them stays walkable)."""
    d = os.path.join(geo.OUT_DIR, "roads")
    ip = os.path.join(d, "index.json")
    if not os.path.exists(ip):
        return None
    idx = json.load(open(ip))
    parts = []
    for ch in idx["chunks"]:
        fn = os.path.join(d, ch["file"])
        if not os.path.exists(fn):
            continue
        buf = open(fn, "rb").read()
        if buf[:4] == b"QRDZ":
            import gzip
            buf = gzip.decompress(buf[8:])
        if buf[:4] != b"QRD1":
            continue
        _ver, nl = struct.unpack_from("<2I", buf, 4)
        heads = [struct.unpack_from("<3I6f", buf, 12 + 36 * k) for k in range(nl)]
        off = 12 + 36 * nl
        ox, oz = (ch["cx"] + 0.5) * CHUNK, (ch["cz"] + 0.5) * CHUNK
        for h in heads:
            lid, vc, ic = h[0], h[1], h[2]
            if lid == 0 and ic:
                P = np.frombuffer(buf, "<f4", vc * 3, off).reshape(-1, 3).astype(np.float64)
                I = np.frombuffer(buf, "<u4", ic, off + vc * 40).reshape(-1, 3)
                xz = np.stack([P[:, 0] + ox, P[:, 2] + oz], 1)
                tri = xz[I]
                ar = 0.5 * np.abs((tri[:, 1, 0] - tri[:, 0, 0]) * (tri[:, 2, 1] - tri[:, 0, 1])
                                  - (tri[:, 1, 1] - tri[:, 0, 1]) * (tri[:, 2, 0] - tri[:, 0, 0]))
                tri = tri[ar > 1e-7]
                polys = shapely.polygons(np.concatenate([tri, tri[:, :1]], 1))
                try:
                    u = shapely.coverage_union_all(polys)
                except Exception:
                    u = unary_union(polys)
                parts.append(u)
            off += vc * 40 + ic * 4
    if not parts:
        return None
    g = unary_union(parts)
    # close float32 seams between chunks / pieces
    g = g.buffer(0.02, quad_segs=1, join_style="mitre").buffer(-0.02, quad_segs=1, join_style="mitre")
    return clean(g)


def load_roads_surface(ways):
    """Road surface union. Prefers the roads worker's bake (exact asphalt triangles) and falls back to buffering
    centerlines."""
    try:
        g = load_roads_bake()
        if g is not None and not g.is_empty:
            log("roads: using roads worker bake (asphalt triangles)", round(g.area))
            return g, "roads_worker_bake"
    except Exception as e:  # pragma: no cover
        log("roads: failed to read roads worker bake:", e)
    p = os.path.join(geo.OUT_DIR, "roads", "road_surface_xz.json")
    if os.path.exists(p):
        try:
            d = json.load(open(p))
            items = d["polygons"] if isinstance(d, dict) else d
            polys = [poly_from_rings(it["outer"], it.get("holes", [])) for it in items]
            log("roads: using roads worker surface", p, len(polys))
            return clean(unary_union([q for q in polys if q is not None])), "roads_worker"
        except Exception as e:  # pragma: no cover
            log("roads: failed to read roads worker surface:", e)
    geoms = []
    for w in ways:
        if w["kind"] != "road":
            continue
        t = w.get("tags", {})
        if t.get("tunnel") in ("yes", "building_passage") or str(t.get("layer", "0")).startswith("-"):
            continue
        if t.get("area") == "yes":
            continue
        pts = ll_ring(w["points"])
        if len(pts) < 2:
            continue
        geoms.append(LineString(pts).buffer(road_width(w) * 0.5, quad_segs=4, cap_style="flat", join_style="round"))
    # round junction pads so flat caps do not leave notches
    return clean(unary_union(geoms)), "centerline_buffer"


def load_buildings():
    """Footprints from data/purdue/campus_osm.json (same source as OsmCampusLoader / the buildings worker)."""
    b = json.load(open(CAMPUS, encoding="utf-8"))["buildings"]
    polys, campus = [], []
    for x in b:
        if len(x["footprint_xz"]) < 3 or x.get("min_height_m", 0.0) > 2.5:
            continue  # elevated-only parts (skywalks, canopies) do not block the ground
        p = poly_from_rings(np.asarray(x["footprint_xz"]), [np.asarray(h) for h in (x.get("holes_xz") or []) if len(h) >= 3])
        if p is None or p.is_empty:
            continue
        polys.append(p)
        if x["category"] not in ("residential", "utility") or x.get("is_residence_hall") or x.get("name"):
            campus.append(p)
    return polys, campus


# ---------------------------------------------------------------------------------------------------- pedestrian ways
UNPAVED = {"dirt", "earth", "ground", "unpaved", "gravel", "fine_gravel", "compacted", "mud", "sand", "woodchips"}
BRICKS = {"paving_stones", "bricks", "sett", "brick", "cobblestone"}


def ped_material(w, in_wood):
    s = (w.get("surface") or "").lower()
    hw = w["highway"]
    if hw == "steps":
        return "steps"
    if s in BRICKS:
        return "brick"
    if s in UNPAVED:
        return "dirt"
    if s == "asphalt":
        return "asphalt"
    if s in ("concrete", "concrete:plates", "concrete:lanes", "paved", "wood", "metal"):
        return "concrete"
    if hw == "cycleway":
        return "asphalt"
    if hw == "path":
        return "dirt" if in_wood else "asphalt"
    return "concrete"


def ped_width(w, in_mall, in_core):
    t = w.get("tags", {})
    hw = w["highway"]
    fw = w.get("footway") or t.get("footway")
    wm = w.get("width_m")
    if wm and 0.8 <= float(wm) <= 15.0:
        return max(float(wm), 1.2)
    if hw == "pedestrian":
        return 6.0
    if hw == "steps":
        return 3.0 if in_core else 2.0
    if hw == "cycleway":
        return 3.0
    if hw == "path":
        return 2.5
    if fw == "sidewalk":
        return 2.2 if in_core else 1.8
    if fw == "crossing":
        return 3.0
    if fw == "traffic_island":
        return 2.0
    if in_mall:
        return 5.0
    if in_core:
        return 3.0
    return 2.0


CAMPUS = os.path.join(geo.OUT_DIR, "campus_osm.json")
# campus_osm.json fills width_m with a per-kind default when OSM has no width tag; those are ignored here (the
# walkway width rules below are context aware: malls / campus core / sidewalks)
DEFAULT_W = {"cycleway": 3.2, "footway": 2.6, "sidewalk": 2.2, "crossing": 2.8, "steps": 3.0, "pedestrian": 4.5,
             "path": 2.0, "corridor": 2.4}


def load_inputs():
    """Game data source = data/purdue/campus_osm.json (osm-data worker). Raw .tools tags are only used to enrich
    areas (sport=*, parking=*) and for the centerline road fallback."""
    rp = json.load(open(os.path.join(REF, "roads_paths.json"), encoding="utf-8"))
    gp = json.load(open(os.path.join(REF, "green_parking_water.json"), encoding="utf-8"))
    extra_p = os.path.join(REF, "raw", "walkways", "ped_areas.json")
    extra = json.load(open(extra_p, encoding="utf-8")) if os.path.exists(extra_p) else {"elements": []}
    camp = json.load(open(CAMPUS, encoding="utf-8"))
    ways = [w for w in rp["ways"] if w["kind"] == "road"]  # centerline fallback only
    for w in camp["walkways"]:
        k = w["kind"]
        wm = w.get("width_m")
        if wm is not None and abs(float(wm) - DEFAULT_W.get(k, -1)) < 1e-3:
            wm = None
        ways.append({"id": w["id"], "highway": w["highway"], "kind": "walk", "surface": w.get("surface") or "",
                     "footway": w.get("footway_type") or (k if k in ("sidewalk", "crossing") else None),
                     "width_m": wm, "name": w.get("name") or "",
                     "tags": {"layer": str(w.get("layer", 0)), "bridge": "yes" if w.get("bridge") else None,
                              "tunnel": w.get("tunnel") or None, "indoor": "yes" if k == "corridor" else None},
                     "xz": np.asarray(w["points_xz"], dtype=np.float64)})
    gp_by_id = {f.get("osm_id"): f for f in gp["features"]}
    feats = []
    for a in camp["areas"]:
        src = gp_by_id.get(a["id"])
        tags = dict(src["tags"]) if src else {}
        for k in ("parking", "surface"):
            if a.get(k) and k not in tags:
                tags[k] = a[k]
        feats.append({"osm_id": a["id"], "class": a["class"], "name": a.get("name"), "tags": tags,
                      "surface": a.get("surface"), "polygon_xz": a["polygon_xz"], "holes_xz": a.get("holes_xz") or []})
    return ways, feats, camp, extra["elements"]


def feature_polys(f):
    """campus_osm area -> list of valid shapely polygons."""
    if len(f["polygon_xz"]) < 3:
        return []
    p = poly_from_rings(np.asarray(f["polygon_xz"]), [np.asarray(h) for h in f["holes_xz"] if len(h) >= 3])
    return polys_of(clean(p)) if p is not None else []


# ------------------------------------------------------------------------------------------------------ triangulation
def tri_grid(geom, chunk_box, cell=CELL):
    """Clip geom to chunk, then to 2 m terrain cells; returns (tri_xz float64 [n,3,2])."""
    g = geom.intersection(chunk_box) if geom is not None else None
    if g is None or g.is_empty or g.area < 0.01:
        return np.zeros((0, 3, 2))
    shapely.prepare(g)
    minx, minz, maxx, maxz = g.bounds
    CELL_ = cell
    i0 = math.floor(minx / CELL_); i1 = math.ceil(maxx / CELL_)
    j0 = math.floor(minz / CELL_); j1 = math.ceil(maxz / CELL_)
    ii, jj = np.meshgrid(np.arange(i0, i1), np.arange(j0, j1))
    ii = ii.ravel(); jj = jj.ravel()
    fi = ii.astype(np.float64) * CELL_; fj = jj.astype(np.float64) * CELL_
    a = np.stack([fi, fj], 1); b = np.stack([fi + CELL_, fj], 1)
    c = np.stack([fi + CELL_, fj + CELL_], 1); d = np.stack([fi, fj + CELL_], 1)
    if cell == CELL:
        # split every cell along the terrain mesh's diagonal (i,j)->(i+1,j+1): each output triangle lies inside one
        # terrain triangle, so a planar Y per vertex follows the rendered terrain exactly (no poke-through)
        ta = np.concatenate([np.stack([a, b, c], 1), np.stack([a, c, d], 1)], 0)
    else:
        ta = np.stack([a, b, c, d], 1)
    cells = shapely.polygons(np.concatenate([ta, ta[:, :1]], 1))
    hit = shapely.intersects(g, cells)
    cells = cells[hit]; ta = ta[hit]
    if len(cells) == 0:
        return np.zeros((0, 3, 2))
    full = shapely.contains_properly(g, cells)
    out = []
    if full.any():
        f = ta[full]
        if f.shape[1] == 3:
            out.append(f)
        else:
            out.append(f[:, [0, 1, 2]]); out.append(f[:, [0, 2, 3]])
    part = cells[~full]
    if len(part):
        pieces = shapely.intersection(part, g)
        pieces = pieces[~shapely.is_empty(pieces)]
        pieces = pieces[shapely.area(pieces) > 1e-4]
        if len(pieces):
            tris = shapely.constrained_delaunay_triangles(pieces)
            parts = shapely.get_parts(tris)
            parts = parts[shapely.get_type_id(parts) == 3]
            parts = parts[shapely.area(parts) > 1e-6]
            if len(parts):
                coords = shapely.get_coordinates(shapely.get_exterior_ring(parts)).reshape(-1, 4, 2)[:, :3, :]
                out.append(coords)
    if not out:
        return np.zeros((0, 3, 2))
    return np.concatenate(out, 0)


def build_mesh(tris_xz, terr: Terrain, lift, colours=None, flat_y=None):
    """tris_xz [n,3,2] -> (pos, nrm, col, idx). Vertices welded at 1 mm. Triangles oriented so the face normal is +Y
    in Godot's convention (counter-clockwise when viewed from above = front face with cull_back... Godot uses
    clockwise front faces, so we emit clockwise seen from +Y)."""
    n = len(tris_xz)
    v = tris_xz.reshape(-1, 2)
    # orientation: cross of (b-a) x (c-a) in XZ; we want clockwise seen from +Y (Godot front face)
    a = tris_xz[:, 0]; b = tris_xz[:, 1]; c = tris_xz[:, 2]
    cr = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
    # In XZ with +Z south, viewed from +Y looking down (-Y), X right and Z down: cr > 0 means clockwise on screen.
    flip = cr < 0
    tri_idx = np.arange(n * 3).reshape(n, 3)
    tri_idx[flip] = tri_idx[flip][:, [0, 2, 1]]
    key = np.round(v * 1000.0).astype(np.int64)
    uniq, inv = np.unique(key[:, 0] * 10_000_000_000 + key[:, 1], return_inverse=True)
    first = np.zeros(len(uniq), dtype=np.int64)
    first[inv[::-1]] = np.arange(len(inv))[::-1]
    xz = v[first]
    if flat_y is not None:
        y = np.full(len(xz), float(flat_y))
        nrm = np.tile(np.array([0.0, 1.0, 0.0]), (len(xz), 1))
    else:
        y = terr.height(xz[:, 0], xz[:, 1]) + lift
        nrm = terr.normal(xz[:, 0], xz[:, 1])
    pos = np.stack([xz[:, 0], y, xz[:, 1]], 1)
    idx = inv[tri_idx.ravel()]
    # drop degenerate tris after welding
    t = idx.reshape(-1, 3)
    ok = (t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])
    t = t[ok]
    col = None
    if colours is not None:
        cv = np.repeat(colours, 3, axis=0)  # per tri-vertex
        col = np.zeros((len(xz), 4), dtype=np.uint8)
        col[inv] = cv
    return pos.astype(np.float32), nrm.astype(np.float32), col, t.ravel().astype(np.uint32)


def write_mesh(path, pos, nrm, col, idx):
    with open(path, "wb") as f:
        f.write(b"PSB1")
        f.write(struct.pack("<III", len(pos), len(idx), 1 if col is not None else 0))
        f.write(pos.astype("<f4").tobytes())
        f.write(nrm.astype("<f4").tobytes())
        if col is not None:
            f.write(col.astype(np.uint8).tobytes())
        f.write(idx.astype("<u4").tobytes())


# ------------------------------------------------------------------------------------------------------- parking lines
def min_rect_frame(poly):
    r = poly.minimum_rotated_rectangle
    c = np.asarray(r.exterior.coords)[:4]
    e1 = c[1] - c[0]; e2 = c[2] - c[1]
    if np.linalg.norm(e1) < np.linalg.norm(e2):
        e1, e2 = e2, e1
    L = np.linalg.norm(e1); W = np.linalg.norm(e2)
    u = e1 / max(L, 1e-9); vv = np.array([-u[1], u[0]])
    ctr = c.mean(0)
    return ctr, u, vv, L, W


def stall_lines(lot, usable, line_w=0.12, stall_w=2.75, stall_d=5.5, aisle=7.0):
    """Double-loaded stall rows along the lot's long axis. Returns list of line polygons clipped to `usable`."""
    ctr, u, v, L, W = min_rect_frame(lot)
    if W < stall_d + 1.0 or L < 3 * stall_w:
        return []
    lines = []
    # rows across v: [stall][aisle][stall][stall][aisle][stall]...
    vpos = -W / 2 + 0.6
    rows = []
    pattern = [("s", stall_d), ("a", aisle), ("s", stall_d)]
    k = 0
    while vpos + stall_d <= W / 2 - 0.3:
        kind, d = pattern[k % 3]
        if kind == "s":
            rows.append((vpos, vpos + d))
        vpos += d
        k += 1
    shapely.prepare(usable)
    for (v0, v1) in rows:
        n = int(L // stall_w) + 1
        for s in range(n + 1):
            uu = -L / 2 + s * stall_w
            p0 = ctr + u * uu + v * v0; p1 = ctr + u * uu + v * v1
            ln = LineString([p0, p1]).buffer(line_w / 2, cap_style="flat")
            if usable.contains(ln):
                lines.append(ln)
        # back line of the row (where the stalls end), only where stalls exist
    return lines


# --------------------------------------------------------------------------------------------------------- pitch lines
def rect_poly(ctr, u, v, L, W):
    hl, hw = L / 2, W / 2
    pts = [ctr + u * a + v * b for a, b in ((-hl, -hw), (hl, -hw), (hl, hw), (-hl, hw))]
    return Polygon(pts)


def seg(ctr, u, v, a0, b0, a1, b1, w=0.1):
    return LineString([ctr + u * a0 + v * b0, ctr + u * a1 + v * b1]).buffer(w / 2, cap_style="square")


def outline(ctr, u, v, L, W, w=0.1):
    r = rect_poly(ctr, u, v, L, W)
    return r.difference(r.buffer(-w, join_style="mitre"))


def circle(ctr, r, w=0.1):
    c = Point(ctr).buffer(r, quad_segs=16)
    return c.difference(Point(ctr).buffer(r - w, quad_segs=16))


def pitch_markings(poly, sport):
    ctr, u, v, L, W = min_rect_frame(poly)
    out = []
    if sport == "american_football":
        fl, fw = min(L - 4, 109.7), min(W - 4, 48.8)
        if fl < 60:
            return out
        out.append(outline(ctr, u, v, fl, fw, 0.15))
        ez = fl * (9.14 / 109.7)
        for k in range(0, 11):
            a = -fl / 2 + ez + k * (fl - 2 * ez) / 10.0
            out.append(seg(ctr, u, v, a, -fw / 2, a, fw / 2, 0.12))
        # hash marks every 5 yards between 10-yd lines
        for k in range(0, 21):
            a = -fl / 2 + ez + k * (fl - 2 * ez) / 20.0
            for b in (-fw / 2 + 0.3, -3.08, 3.08, fw / 2 - 0.3):
                out.append(seg(ctr, u, v, a - 0.3, b, a + 0.3, b, 0.1) if False else seg(ctr, u, v, a, b - 0.3, a, b + 0.3, 0.1))
    elif sport == "soccer":
        fl, fw = min(L - 3, 105.0), min(W - 3, 68.0)
        if fl < 40:
            return out
        out.append(outline(ctr, u, v, fl, fw, 0.12))
        out.append(seg(ctr, u, v, 0, -fw / 2, 0, fw / 2, 0.12))
        out.append(circle(ctr, 9.15, 0.12))
        for sgn in (-1, 1):
            a0 = sgn * fl / 2; a1 = sgn * (fl / 2 - 16.5)
            bw = min(40.3, fw - 2) / 2
            for p in ((a0, -bw, a1, -bw), (a1, -bw, a1, bw), (a1, bw, a0, bw)):
                out.append(seg(ctr, u, v, *p, 0.12))
            a2 = sgn * (fl / 2 - 5.5); bw2 = min(18.3, fw - 2) / 2
            for p in ((a0, -bw2, a2, -bw2), (a2, -bw2, a2, bw2), (a2, bw2, a0, bw2)):
                out.append(seg(ctr, u, v, *p, 0.12))
    elif sport == "tennis":
        cl, cw = min(L - 1.0, 23.77), min(W - 1.0, 10.97)
        if cl < 15:
            return out
        sw = cw * (8.23 / 10.97)
        out.append(outline(ctr, u, v, cl, cw, 0.05))
        out.append(seg(ctr, u, v, -cl / 2, -sw / 2, cl / 2, -sw / 2, 0.05))
        out.append(seg(ctr, u, v, -cl / 2, sw / 2, cl / 2, sw / 2, 0.05))
        sl = cl * (6.40 / 23.77)
        out.append(seg(ctr, u, v, -sl, -sw / 2, -sl, sw / 2, 0.05))
        out.append(seg(ctr, u, v, sl, -sw / 2, sl, sw / 2, 0.05))
        out.append(seg(ctr, u, v, -sl, 0, sl, 0, 0.05))
        out.append(seg(ctr, u, v, 0, -cw / 2 - 0.4, 0, cw / 2 + 0.4, 0.06))  # net line
    elif sport in ("basketball", "volleyball"):
        cl, cw = (min(L - 1, 28.0), min(W - 1, 15.0)) if sport == "basketball" else (min(L - 1, 18.0), min(W - 1, 9.0))
        if cl < 8:
            return out
        out.append(outline(ctr, u, v, cl, cw, 0.05))
        out.append(seg(ctr, u, v, 0, -cw / 2, 0, cw / 2, 0.05))
        if sport == "basketball":
            out.append(circle(ctr, 1.8, 0.05))
            for sgn in (-1, 1):
                hoop = ctr + u * sgn * (cl / 2 - 1.575)
                arc = Point(hoop).buffer(6.75, quad_segs=16).difference(Point(hoop).buffer(6.70, quad_segs=16))
                out.append(arc.intersection(rect_poly(ctr, u, v, cl, cw)))
                out.append(outline(ctr + u * sgn * (cl / 2 - 2.9), u, v, 5.8, 4.9, 0.05))
    return [g for g in out if not g.is_empty]


PITCH_COLOURS = {
    "tennis": (52, 98, 86, 255), "basketball": (70, 70, 72, 255), "volleyball": (70, 70, 72, 255),
    "beachvolleyball": (196, 176, 136, 255), "track": (150, 62, 48, 255), "turf": (58, 112, 52, 255),
    "infield": (150, 108, 74, 255),
}


def footbridge_entry(w, t, terr, bldg, core):
    """Deck polyline for a pedestrian bridge way, or None for skywalks (an end at / in a building = upper-floor link,
    owned by the building builders) and degenerate ways."""
    pts = np.asarray(w["xz"], dtype=np.float64)
    if len(pts) < 2 or t.get("indoor") == "yes" or t.get("highway") == "corridor":
        return None
    ls = LineString(pts)
    if ls.length < 3.0 or ls.length > 400.0:
        return None
    if bldg.intersects(Point(pts[0]).buffer(2.5)) or bldg.intersects(Point(pts[-1]).buffer(2.5)):
        return None
    if bldg.intersects(ls.buffer(0.5)):
        return None
    n = max(int(math.ceil(ls.length / 2.0)), 1)
    q = np.array([ls.interpolate(i / n, normalized=True).coords[0] for i in range(n + 1)])
    th = terr.height(q[:, 0], q[:, 1])
    y0, y1 = th[0] + 0.06, th[-1] + 0.06
    s = np.linspace(0.0, 1.0, n + 1)
    y = np.maximum(y0 + (y1 - y0) * s, th + 0.25)
    y[0], y[-1] = y0, y1
    mid = ls.interpolate(0.5, normalized=True)
    wd = float(np.clip(ped_width(w, False, core.contains(mid)), 1.8, 4.5))
    return {"id": w["id"], "name": w.get("name") or "", "width": round(wd, 2), "steps": w["highway"] == "steps",
            "length": round(ls.length, 1), "pts": np.round(np.stack([q[:, 0], y, q[:, 1]], 1), 2).tolist()}


# ---------------------------------------------------------------------------------------------------------------- main
def main():
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if f.endswith(".bin") or f.endswith(".json"):
            os.remove(os.path.join(OUT, f))
    terr = Terrain()
    ways, feats, old, extra = load_inputs()
    log("inputs", len(ways), "ways", len(feats), "areas", len(extra), "extra")

    bpolys, campus_b = load_buildings()
    bldg = clean(unary_union(bpolys))
    core = clean(unary_union(campus_b).buffer(70.0, quad_segs=4))
    log("buildings", len(bpolys), "campus", len(campus_b))

    roads, road_src = load_roads_surface(ways)
    log("roads", road_src, round(roads.area))

    # areas
    woods, malls, parking, pitches, water, tracks = [], [], [], [], [], []
    for f in feats:
        cls = f["class"]
        if cls not in ("wood", "parking", "pitch", "water", "track"):
            continue
        ps = feature_polys(f)
        if cls == "wood":
            woods += ps
        elif cls == "parking":
            pk = f["tags"].get("parking")
            if pk in ("multi-storey", "underground", "rooftop"):
                continue
            parking += [(p, f) for p in ps]
        elif cls == "pitch":
            pitches += [(p, f) for p in ps]
        elif cls == "water":
            water += [(p, f) for p in ps]
        elif cls == "track":
            tracks += [(p, f) for p in ps]
    for q in old["plazas_and_lawns"]:
        if q["kind"] == "park_mall" and q.get("name"):
            malls.append(Polygon(q["polygon_xz"], q.get("holes_xz") or []).buffer(0))
    wood_u = clean(unary_union(woods)); shapely.prepare(wood_u)
    mall_u = clean(unary_union(malls)); shapely.prepare(mall_u)
    shapely.prepare(core)
    log("areas: woods", len(woods), "malls", len(malls), "parking", len(parking), "pitches", len(pitches),
        "water", len(water), "tracks", len(tracks))

    # ---------------------------------------------------------------- pedestrian polygons
    mats = {"concrete": [], "brick": [], "asphalt": [], "dirt": [], "steps": []}
    steps_dirs = []  # (poly, dir)
    n_ped = 0
    skipped = {"tunnel": 0, "bridge": 0, "grass": 0, "aisle": 0}
    footbridges = []  # pedestrian bridge decks (bridge=* footway/path/cycleway/steps), see footbridge_entry
    bldg_prep = bldg
    shapely.prepare(bldg_prep)
    walk_lines = []  # centerlines for the walk graph: {id, kind 0 footway/1 sidewalk/2 crossing/4 stairs, bridge, xz}
    for w in ways:
        hw = w["highway"]
        t = w.get("tags", {})
        if hw not in ("footway", "path", "pedestrian", "steps", "cycleway") or w["kind"] != "walk":
            continue
        if t.get("tunnel") in ("yes", "building_passage", "culvert") or str(t.get("layer", "0")).startswith("-") \
                or t.get("indoor") == "yes":
            skipped["tunnel"] += 1; continue
        fw0 = w.get("footway") or t.get("footway")
        if fw0 != "access_aisle" and len(w["xz"]) >= 2:
            wk = 4 if hw == "steps" else (2 if fw0 == "crossing" else (1 if fw0 == "sidewalk" else 0))
            walk_lines.append({"id": w["id"], "kind": wk, "name": w.get("name") or "",
                               "bridge": bool(t.get("bridge") not in (None, "no") or t.get("layer") not in (None, "0")),
                               "xz": np.round(w["xz"], 2).tolist()})
        if t.get("bridge") not in (None, "no") or (t.get("layer") not in (None, "0") and not str(t.get("layer")).startswith("-")):
            skipped["bridge"] += 1
            fb = footbridge_entry(w, t, terr, bldg_prep, core)
            if fb is not None:
                footbridges.append(fb)
            continue  # elevated walkways are not draped: decks are built from footbridges.json
        if (w.get("surface") or "") == "grass":
            skipped["grass"] += 1; continue
        fw = w.get("footway") or t.get("footway")
        if fw == "access_aisle":
            skipped["aisle"] += 1; continue
        pts = w["xz"]
        if len(pts) < 2:
            continue
        ls = LineString(pts)
        if t.get("area") == "yes" and len(pts) >= 4 and np.allclose(pts[0], pts[-1]):
            poly = poly_from_rings(pts)
            mats["concrete" if (w.get("surface") or "") != "asphalt" else "asphalt"].append(poly)
            n_ped += 1
            continue
        mid = ls.interpolate(0.5, normalized=True)
        in_wood = wood_u.contains(mid)
        in_mall = mall_u.contains(mid) and fw not in ("sidewalk", "crossing")
        in_core = core.contains(mid)
        wd = ped_width(w, in_mall, in_core)
        mat = ped_material(w, in_wood)
        poly = ls.buffer(wd / 2, quad_segs=6, cap_style="round", join_style="round")
        mats[mat].append(poly)
        if mat == "steps":
            d = pts[-1] - pts[0]
            d = d / max(np.linalg.norm(d), 1e-6)
            steps_dirs.append((poly, d))
        n_ped += 1
    log("ped ways", n_ped, "skipped", skipped, "footbridges", len(footbridges))

    # plazas from the old dataset + Overpass extras + hand plazas
    plaza_polys = []
    for q in old["plazas_and_lawns"]:
        if q["kind"] == "plaza":
            plaza_polys.append(Polygon(q["polygon_xz"], q.get("holes_xz") or []).buffer(0))
    for e in extra:
        tg = e.get("tags", {})
        if e["type"] == "way" and (tg.get("highway") == "pedestrian" or tg.get("place") == "square") and "geometry" in e:
            pts = ll_ring([[g["lat"], g["lon"]] for g in e["geometry"]])
            if len(pts) >= 4 and np.allclose(pts[0], pts[-1]):
                plaza_polys.append(Polygon(pts).buffer(0))
    # Hand plazas (present-day campus, landmarks.md): brick-paved Bell Tower circle; paved ring around the
    # Engineering Fountain basin; Loeb Fountain surround in Founders Park; John Purdue fountain apron.
    mats["brick"].append(Point(0.0, -1.0).buffer(13.0, quad_segs=24))
    plaza_polys.append(Point(23.4, -151.4).buffer(21.0, quad_segs=24))
    plaza_polys.append(Point(-150.2, 252.4).buffer(13.5, quad_segs=24))
    plaza_polys.append(Point(-53.6, 222.7).buffer(6.5, quad_segs=16))
    mats["concrete"] += plaza_polys

    all_ped = clean(unary_union([g for k in mats for g in mats[k]]))
    log("ped union raw area", round(all_ped.area))
    P = all_ped.difference(roads).difference(bldg)
    # fountain basins (Engineering / Loeb / John Purdue = landmark builders, De Bedout = GreenspaceBuilder) are not
    # paved; paving stops at the basin edge
    fountains = [Polygon(q["polygon_xz"]).buffer(0) for q in old["plazas_and_lawns"] if q["kind"] == "fountain"]
    fountains.append(Point(23.4, -151.4).buffer(9.3, quad_segs=24))
    P = P.difference(unary_union(fountains))
    P = clean(P.buffer(-0.12, quad_segs=2, join_style="mitre").buffer(0.12, quad_segs=2, join_style="mitre"))
    P = clean(P.simplify(0.03))
    # fill pin-holes / slivers (< 6 m2) left between overlapping way buffers; they read as dark specks with an edging
    # ring around them. Buildings are subtracted again so real footprints stay open.
    filled = []
    for p in polys_of(P):
        keep = [r for r in p.interiors if Polygon(r).area >= 6.0]
        filled.append(Polygon(p.exterior, keep))
    P = clean(MultiPolygon(filled).difference(bldg))
    # only what is actually rendered: clip to the chunk range of the bbox
    _bx0, _bz0, _bx1, _bz1 = geo.bbox_world_rect()
    P = clean(P.intersection(box(math.floor(_bx0 / CHUNK) * CHUNK, math.floor(_bz0 / CHUNK) * CHUNK,
                                 (math.floor(_bx1 / CHUNK) + 1) * CHUNK, (math.floor(_bz1 / CHUNK) + 1) * CHUNK)))
    log("ped union final area", round(P.area))

    # material regions (disjoint)
    regions = {}
    taken = Polygon()
    for m in ("steps", "brick", "asphalt", "dirt"):
        if not mats[m]:
            regions[m] = Polygon(); continue
        r = clean(unary_union(mats[m]).intersection(P).difference(taken))
        regions[m] = r
        taken = clean(taken.union(r))
    regions["concrete"] = clean(P.difference(taken))

    # edging: band inside the union along its OUTER boundary, only where it borders open ground (not roads,
    # buildings, parking), only on the campus core and not on dirt trails.
    band_w = 0.25
    inner = P.buffer(-band_w, quad_segs=2, join_style="mitre")
    band = P.difference(inner)
    blockers = clean(unary_union([roads.buffer(0.8, quad_segs=2), bldg.buffer(0.8, quad_segs=2)]))
    band = band.difference(blockers).intersection(core).difference(regions["dirt"]).difference(regions["steps"])
    # no band along narrow (< 1 m) gaps between pavement parts: that ground reads as pavement, not as a lawn edge
    closed = P.buffer(0.5, quad_segs=2, join_style="mitre").buffer(-0.5, quad_segs=2, join_style="mitre")
    narrow = clean(closed.difference(P))
    if not narrow.is_empty:
        band = band.difference(narrow.buffer(0.35, quad_segs=2))
    band = clean(band)
    # drop crumbs at corners and the stubs left at the tips of narrow gaps (they read as stray limestone flecks)
    band = clean(MultiPolygon([p for p in polys_of(band) if p.area > 0.8]))
    brick_band = clean(band.intersection(mall_u))
    lime_band = clean(band.difference(mall_u))
    for m in list(regions):
        regions[m] = clean(regions[m].difference(band))
    log("edging area", round(band.area), "brick part", round(brick_band.area))

    # ---------------------------------------------------------------- parking
    pk_all = clean(unary_union([p for p, _ in parking]))
    pk = clean(pk_all.difference(roads).difference(bldg).difference(P))
    pk = clean(pk.buffer(-0.1, join_style="mitre").buffer(0.1, join_style="mitre"))
    usable = clean(pk.buffer(-0.8, join_style="mitre"))
    pl = []
    n_lines = 0
    for p, f in parking:
        if p.area < 250 or f["tags"].get("parking") == "street_side":
            continue
        ls_ = stall_lines(p, usable)
        n_lines += len(ls_)
        pl += ls_
    pk_lines = clean(unary_union(pl)) if pl else Polygon()
    log("parking area", round(pk.area), "stall lines", n_lines)

    # ---------------------------------------------------------------- pitches
    surf_parts = []  # (poly, colour)
    line_parts = []
    for p, f in pitches:
        sport = (f["tags"].get("sport") or "").split(";")[0]
        surface = (f["tags"].get("surface") or f.get("surface") or "").lower()
        hard = surface in ("asphalt", "concrete", "acrylic", "hard", "tartan", "paved", "clay") or (
            sport in ("tennis", "basketball") and surface not in ("grass", "artificial_turf"))
        col = None
        if sport == "beachvolleyball" or surface == "sand":
            col = PITCH_COLOURS["beachvolleyball"]
        elif hard:
            col = PITCH_COLOURS.get(sport, PITCH_COLOURS["basketball"])
        elif surface == "artificial_turf":
            col = PITCH_COLOURS["turf"]
        if col is not None:
            surf_parts.append((p, col))
        if sport in ("american_football", "soccer", "tennis", "basketball", "volleyball"):
            line_parts += pitch_markings(p, sport)
    for p, f in tracks:
        surf_parts.append((p.difference(p.buffer(-9.8)) if p.area > 5000 else p, PITCH_COLOURS["track"]))
    pitch_blk = clean(unary_union([roads, bldg, P, pk]))
    pitch_regions = []
    taken = Polygon()
    for p, col in surf_parts:
        r = clean(p.difference(pitch_blk).difference(taken))
        if not r.is_empty:
            pitch_regions.append((r, col)); taken = clean(taken.union(r))
    pitch_lines = clean(unary_union(line_parts).difference(clean(unary_union([roads, bldg, P])))) if line_parts else Polygon()
    log("pitch surfaces", len(pitch_regions), "pitch line area", round(pitch_lines.area))

    # ---------------------------------------------------------------- water
    water_bodies = []
    water_geoms = []
    for p, f in water:
        wid = f["osm_id"]
        info = terr.water.get(wid)
        if info is None or wid in LANDMARK_WATER:
            continue
        # tiny ponds (Sinninger Pond at the Bell Tower, ~50 m2) read as black holes at ground level; terrain paints
        # grass there, so no water surface either (lead: skip named Sinninger Pond and natural=water < 150 m2)
        if info["kind"] != "river" and (p.area < 150.0 or "sinninger" in str(f.get("name") or "").lower()):
            log("water skipped (small)", wid, f.get("name"), round(p.area, 1))
            continue
        idx = len(water_bodies)
        water_bodies.append({"index": idx, "id": wid, "name": f.get("name"), "kind": info["kind"],
                             "level_y": info["level_y"], "area_m2": round(p.area, 1)})
        water_geoms.append((p, idx, info))

    # river level field: bank samples 4 m outside each river polygon, low percentile of the nearest samples
    bank_xy, bank_h = [], []
    for p, widx, info in water_geoms:
        if info["kind"] != "river":
            continue
        ring = p.buffer(4.0, quad_segs=2).exterior
        n = max(int(ring.length / 8.0), 8)
        s = np.array([ring.interpolate(i / n, normalized=True).coords[0] for i in range(n)])
        bank_xy.append(s); bank_h.append(terr.height(s[:, 0], s[:, 1]))
    if bank_xy:
        from scipy.spatial import cKDTree
        bxy = np.concatenate(bank_xy); bh = np.concatenate(bank_h)
        bkd = cKDTree(bxy)

        def river_level(xs, zs):
            _, ii = bkd.query(np.stack([xs, zs], 1), k=min(24, len(bh)))
            return np.percentile(bh[ii], 15, axis=1) - 0.35
    else:
        def river_level(xs, zs):
            return np.zeros(len(xs))

    # ---------------------------------------------------------------- chunk loop
    x0, z0, x1, z1 = geo.bbox_world_rect()
    cx0, cx1 = math.floor(x0 / CHUNK), math.floor(x1 / CHUNK)
    cz0, cz1 = math.floor(z0 / CHUNK), math.floor(z1 / CHUNK)
    index = {"version": 1, "chunk_size_m": CHUNK, "cell_m": CELL, "layers": {k: {"lift": v[0], "priority": v[1],
             "colour": v[2]} for k, v in LAYERS.items()}, "chunks": {}, "road_source": road_src,
             "stats": {}}
    layer_geoms = {
        "paving_concrete": regions["concrete"], "paving_brick": regions["brick"],
        "paving_asphalt": regions["asphalt"], "paving_dirt": regions["dirt"],
        "parking": pk, "parking_lines": pk_lines, "pitch_lines": pitch_lines,
    }
    for g in layer_geoms.values():
        shapely.prepare(g)
    stats = {k: {"tris": 0, "verts": 0, "area": 0.0, "files": 0} for k in LAYERS}
    tri_area_sum = 0.0
    # water extends past the bbox chunk range to the whole near terrain grid (where the bed is carved), so the
    # shader can fade it over a wide band instead of a straight cut at the bake edge; every other layer stays
    # inside the bbox chunk range (what the roads bake renders at full strength).
    tn = terr.meta["near"]
    wcx0 = max(cx0 - 6, math.ceil(tn["origin_x"] / CHUNK))
    wcx1 = min(cx1 + 6, math.floor((tn["origin_x"] + (tn["w"] - 1) * tn["spacing"]) / CHUNK) - 1)
    wcz0 = max(cz0 - 6, math.ceil(tn["origin_z"] / CHUNK))
    wcz1 = min(cz1 + 6, math.floor((tn["origin_z"] + (tn["h"] - 1) * tn["spacing"]) / CHUNK) - 1)
    log("water chunk range", wcx0, wcx1, wcz0, wcz1, "bbox chunk range", cx0, cx1, cz0, cz1)
    for cz in range(min(cz0, wcz0), max(cz1, wcz1) + 1):
        for cx in range(min(cx0, wcx0), max(cx1, wcx1) + 1):
            cb = box(cx * CHUNK, cz * CHUNK, (cx + 1) * CHUNK, (cz + 1) * CHUNK)
            key = f"{cx}_{cz}"
            entry = {}
            todo = []
            inner = cx0 <= cx <= cx1 and cz0 <= cz <= cz1
            for name, g in layer_geoms.items():
                if not inner or g.is_empty or not g.intersects(cb):
                    continue
                tr = tri_grid(g, cb)
                if len(tr):
                    todo.append((name, tr, None, None))
            # steps with direction colours
            if inner and not regions["steps"].is_empty and regions["steps"].intersects(cb):
                for sp, d in steps_dirs:
                    if not sp.intersects(cb):
                        continue
                    r = sp.intersection(regions["steps"])
                    tr = tri_grid(r, cb)
                    if len(tr):
                        c = (int(d[0] * 127.5 + 127.5), int(d[1] * 127.5 + 127.5), 0, 255)
                        todo.append(("paving_steps", tr, np.tile(np.array(c, np.uint8), (len(tr), 1)), None))
            for g, col in ((lime_band, LIMESTONE), (brick_band, BRICK)):
                if inner and not g.is_empty and g.intersects(cb):
                    tr = tri_grid(g, cb)
                    if len(tr):
                        todo.append(("edging", tr, np.tile(np.array(col, np.uint8), (len(tr), 1)), None))
            for r, col in pitch_regions:
                if inner and r.intersects(cb):
                    tr = tri_grid(r, cb)
                    if len(tr):
                        todo.append(("pitch", tr, np.tile(np.array(col, np.uint8), (len(tr), 1)), None))
            for p, widx, info in water_geoms:
                if p.intersects(cb):
                    tr = tri_grid(p, cb, 8.0 if info["kind"] == "river" else 40.0)
                    if len(tr):
                        river = 255 if info["kind"] == "river" else 0
                        small = 255 if (not river and p.area <= 1500.0) else 0  # landscaped pool (clear, boulder rim)
                        todo.append(("water", tr, np.tile(np.array((widx, river, small, 255), np.uint8), (len(tr), 1)),
                                     None if river else info["level_y"]))
            # merge same-layer parts
            merged = {}
            for name, tr, col, flat in todo:
                if name == "water":
                    merged.setdefault(("water", flat), []).append((tr, col))
                else:
                    merged.setdefault((name, None), []).append((tr, col))
            per_layer = {}
            for (name, flat), parts in merged.items():
                per_layer.setdefault(name, []).append((flat, parts))
            for name, groups in per_layer.items():
                poss, nrms, cols, idxs, off = [], [], [], [], 0
                for flat, parts in groups:
                    tr = np.concatenate([p[0] for p in parts], 0)
                    col = np.concatenate([p[1] for p in parts], 0) if parts[0][1] is not None else None
                    lift = LAYERS[name][0]
                    if name == "water" and flat is None:
                        # river: water surface from the bank height just outside the (carved) bed
                        pos, nrm, cc, idx = build_mesh(tr, terr, 0.0, col, flat_y=0.0)
                        pos[:, 1] = river_level(pos[:, 0], pos[:, 2]).astype(np.float32)
                    else:
                        pos, nrm, cc, idx = build_mesh(tr, terr, lift, col, flat_y=flat)
                    poss.append(pos); nrms.append(nrm); idxs.append(idx + off); off += len(pos)
                    if cc is not None:
                        cols.append(cc)
                    a = tr
                    area = 0.5 * np.abs((a[:, 1, 0] - a[:, 0, 0]) * (a[:, 2, 1] - a[:, 0, 1])
                                        - (a[:, 1, 1] - a[:, 0, 1]) * (a[:, 2, 0] - a[:, 0, 0])).sum()
                    stats[name]["area"] += float(area)
                pos = np.concatenate(poss); nrm = np.concatenate(nrms); idx = np.concatenate(idxs)
                col = np.concatenate(cols) if cols else None
                fn = f"{name}_{key}.bin"
                write_mesh(os.path.join(OUT, fn), pos, nrm, col, idx)
                stats[name]["tris"] += len(idx) // 3; stats[name]["verts"] += len(pos); stats[name]["files"] += 1
                entry[name] = {"file": fn, "tris": len(idx) // 3,
                               "aabb": [float(pos[:, 0].min()), float(pos[:, 1].min()), float(pos[:, 2].min()),
                                        float(pos[:, 0].max()), float(pos[:, 1].max()), float(pos[:, 2].max())]}
            if entry:
                index["chunks"][key] = entry
        log("row", cz, "done")

    index["stats"] = {k: {"tris": v["tris"], "verts": v["verts"], "area_m2": round(v["area"], 1), "files": v["files"]}
                      for k, v in stats.items()}
    index["geom_area_m2"] = {
        "pedestrian_union": round(P.area, 1),
        "paving_concrete": round(regions["concrete"].area, 1), "paving_brick": round(regions["brick"].area, 1),
        "paving_asphalt": round(regions["asphalt"].area, 1), "paving_dirt": round(regions["dirt"].area, 1),
        "paving_steps": round(regions["steps"].area, 1), "edging": round(band.area, 1),
        "parking": round(pk.area, 1), "parking_lines": round(pk_lines.area, 1), "pitch_lines": round(pitch_lines.area, 1),
    }
    index["water"] = water_bodies
    json.dump(index, open(os.path.join(OUT, "index.json"), "w"), indent=1)
    merge_chunk_layers(OUT)
    index = json.load(open(os.path.join(OUT, "index.json")))

    # outline polygons used by tests / street life / walk graph (xz rings, simplified)
    def rings_of(g, tol):
        out = []
        for p in polys_of(g.simplify(tol)):
            out.append({"outer": np.round(np.asarray(p.exterior.coords), 2).tolist(),
                        "holes": [np.round(np.asarray(r.coords), 2).tolist() for r in p.interiors]})
        return out
    json.dump({"pedestrian": rings_of(P, 0.1), "parking": rings_of(pk, 0.2), "roads_used": rings_of(roads, 0.2),
               "plazas": rings_of(clean(unary_union(plaza_polys)).intersection(P), 0.2)},
              open(os.path.join(OUT, "surfaces_xz.json"), "w"))
    json.dump({"lines": walk_lines}, open(os.path.join(OUT, "walk_lines.json"), "w"))
    # keep bridges on the near terrain grid (deck ends need TerrainData heights), not just the bbox: the John T.
    # Myers pedestrian bridge over the Wabash (way/74495157, x 1261..1460) lies east of the bbox
    _tn = terr.meta["near"]
    _bx0, _bz0 = _tn["origin_x"] + 50.0, _tn["origin_z"] + 50.0
    _bx1 = _tn["origin_x"] + (_tn["w"] - 1) * _tn["spacing"] - 50.0
    _bz1 = _tn["origin_z"] + (_tn["h"] - 1) * _tn["spacing"] - 50.0
    footbridges = [f for f in footbridges if all(_bx0 < q[0] < _bx1 and _bz0 < q[2] < _bz1 for q in f["pts"])]
    # decks over water: the end-interpolated profile can sit at (or under) the water surface (Myers bridge over the
    # Wabash read as water washing over the deck). Lift spans over water to surface + clearance, ramping 1:12 away
    # from the water and never steeper than 1:6 from either (grounded) end.
    n_lift = 0
    for fb in footbridges:
        q = np.asarray(fb["pts"], dtype=np.float64)
        xs, ys, zs = q[:, 0], q[:, 1].copy(), q[:, 2]
        req = np.full(len(xs), -1e9)
        for wp, _widx, info in water_geoms:
            inside = shapely.contains_xy(wp, xs, zs)
            if not inside.any():
                continue
            if info["kind"] == "river":
                wy = river_level(xs, zs) + 2.5
            else:
                wy = np.full(len(xs), float(info["level_y"]) + 1.0)
            req = np.where(inside, np.maximum(req, wy), req)
        if req.max() <= -1e8:
            continue
        sd = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(xs), np.diff(zs)))])
        spread = np.max(req[None, :] - np.abs(sd[:, None] - sd[None, :]) / 12.0, axis=1)
        cone = np.minimum(ys[0] + sd / 6.0, ys[-1] + (sd[-1] - sd) / 6.0)
        ny = np.maximum(ys, np.minimum(spread, cone))
        if (ny - ys).max() > 0.05:
            n_lift += 1
            log("footbridge lifted over water", fb["id"], fb["name"], "max +%.2f m" % (ny - ys).max())
        fb["pts"] = np.round(np.stack([xs, ny, zs], 1), 2).tolist()
    log("footbridges lifted over water", n_lift)
    json.dump({"version": 1, "note": "pedestrian bridge decks: pts = [x, deck_top_y, z] every <=2 m, ends on the "
               "ground, interpolated between them (never below terrain + 0.25 m); width m; built by "
               "PedestrianSurfaceBuilder (deck + railings + collision)", "bridges": footbridges},
              open(os.path.join(OUT, "footbridges.json"), "w"))
    log("footbridges written", len(footbridges))
    # no-prop zones for OsmStreetLifePopulator: water surfaces + footbridge decks (lamps stood in the Wabash along the
    # Myers bridge). Clipped to 64 m tiles so the runtime point query only tests a few small rings.
    np_geoms = [p for p, _w, _i in water_geoms]
    for fb in footbridges:
        q = [(float(a[0]), float(a[2])) for a in fb["pts"]]
        if len(q) >= 2:
            np_geoms.append(LineString(q).buffer(float(fb.get("width", 3.0)) * 0.5 + 1.5, cap_style=2))
    np_u = clean(unary_union(np_geoms)) if np_geoms else Polygon()
    NT = 64.0
    tiles = {}
    # limited to OsmStreetLifePopulator.PROP_LIVE_RECT (-2970, -2202, 4660 x 4660): props never spawn outside it
    np_u = clean(np_u.intersection(box(-2970.0, -2202.0, 1690.0, 2458.0))) if not np_u.is_empty else np_u
    if not np_u.is_empty:
        shapely.prepare(np_u)
        x0, z0, x1, z1 = np_u.bounds
        for tz in range(int(math.floor(z0 / NT)), int(math.floor(z1 / NT)) + 1):
            for tx in range(int(math.floor(x0 / NT)), int(math.floor(x1 / NT)) + 1):
                cell = box(tx * NT, tz * NT, (tx + 1) * NT, (tz + 1) * NT)
                if not np_u.intersects(cell):
                    continue
                g = np_u.intersection(cell)
                if g.is_empty:
                    continue
                if g.equals(cell) or g.area >= cell.area - 0.01:
                    tiles["%d,%d" % (tx, tz)] = "full"
                    continue
                rings = []
                for p in polys_of(g.simplify(0.3)):
                    if p.area < 0.5:
                        continue
                    rings.append({"outer": np.round(np.asarray(p.exterior.coords), 2).tolist(),
                                  "holes": [np.round(np.asarray(r.coords), 2).tolist() for r in p.interiors]})
                if rings:
                    tiles["%d,%d" % (tx, tz)] = rings
    json.dump({"version": 1, "tile_m": NT, "note": "no-prop zones (water + footbridge decks); tile value is "
               "\"full\" or a list of {outer, holes} rings in world xz", "tiles": tiles},
              open(os.path.join(OUT, "noprop_xz.json"), "w"))
    log("noprop tiles written", len(tiles))
    log("index written; stats:")
    for k, v in index["stats"].items():
        print("   ", k, v)

    bake_trees(terr, bldg, roads, P, pk, wood_u, water_geoms, pitch_regions, pitches)
    log("done")


# ---------------------------------------------------------------------------------------------------------------- trees
def bake_trees(terr, bldg, roads, P, pk, wood_u, water_geoms, pitch_regions, pitches):
    rng = np.random.default_rng(1869)  # Purdue founding year
    # trees also stay out from under elevated building parts (min_height > 2.5: overhangs / skywalks / canopies; the
    # ground stays open for paving, but a 5-10 m crown would grow through them, e.g. Graduate Student Center)
    _elev = []
    for _b in json.load(open(CAMPUS, encoding="utf-8"))["buildings"]:
        if len(_b["footprint_xz"]) >= 3 and _b.get("min_height_m", 0.0) > 2.5:
            _p = poly_from_rings(np.asarray(_b["footprint_xz"]), [])
            if _p is not None and not _p.is_empty:
                _elev.append(_p)
    if _elev:
        bldg = clean(unary_union([bldg] + _elev))
        log("trees: elevated building parts blocking trees", len(_elev))
    tj = np.asarray(json.load(open(CAMPUS, encoding="utf-8"))["trees"], dtype=np.float64)
    x, z = tj[:, 0].copy(), tj[:, 1].copy()
    pts = shapely.points(x, z)
    water_u = clean(unary_union([p for p, _, _ in water_geoms])) if water_geoms else Polygon()
    roads_b = clean(roads.buffer(1.0, quad_segs=2))
    hard = clean(unary_union([bldg.buffer(1.5, quad_segs=2), roads_b, P, water_u,
                              clean(unary_union([p for p, _ in pitches]))]
                             + [Point(cx_, cz_).buffer(r_) for cx_, cz_, r_ in TREE_CLEAR]))
    shapely.prepare(hard)
    shapely.prepare(roads_b)
    # OSM trees: keep all (they are real) except those inside a building / road(+1 m) / walkway / water / pitch
    bad = shapely.intersects(hard, pts)
    in_road = shapely.intersects(roads_b, pts)
    # real trees just inside our walkway / pitch / building-apron polygons are nudged just outside (<= 4 m; <= 2 m
    # when the tree is on a carriageway: OSM positions are imprecise but a tree well inside a road is a data error)
    from shapely.ops import nearest_points
    hparts = shapely.get_parts(hard)
    htree = shapely.STRtree(hparts)
    nudged = 0
    for i in np.nonzero(bad)[0]:
        loc = hparts[htree.query(pts[i].buffer(6.0))]
        if len(loc) == 0:
            continue
        hb = shapely.union_all(loc).boundary
        q = nearest_points(hb, pts[i])[0]
        d = math.hypot(q.x - x[i], q.y - z[i])
        if d <= (2.0 if in_road[i] else 4.0):
            vx, vz = q.x - x[i], q.y - z[i]
            s = (d + 0.8) / max(d, 1e-6)
            nx_, nz_ = x[i] + vx * s, z[i] + vz * s
            if not hard.intersects(Point(nx_, nz_)):
                x[i], z[i] = nx_, nz_
                bad[i] = False
                nudged += 1
    osm_keep = ~bad
    log("trees: osm", len(pts), "nudged", nudged, "dropped (deep inside building/road/water/pitch)", int(bad.sum()))
    ox, oz = x[osm_keep], z[osm_keep]
    kinds = []
    # procedural fill inside woods (natural=wood / forest), ~1 tree / 45 m^2 with jitter, avoiding hard areas+paths
    fill_x, fill_z = [], []
    blk = clean(unary_union([hard, P.buffer(1.0, quad_segs=2), pk]))
    shapely.prepare(blk)
    x0, z0, x1, z1 = geo.bbox_world_rect()
    bb = box(x0, z0, x1, z1)
    for wp in polys_of(wood_u.intersection(bb)):
        a = wp.area
        n = int(a / 45.0)
        if n <= 0:
            continue
        minx, minz, maxx, maxz = wp.bounds
        cand_x = rng.uniform(minx, maxx, n * 3); cand_z = rng.uniform(minz, maxz, n * 3)
        cp = shapely.points(cand_x, cand_z)
        inside = shapely.contains_xy(wp, cand_x, cand_z) & ~shapely.intersects(blk, cp)
        cx_, cz_ = cand_x[inside][:n], cand_z[inside][:n]
        fill_x.append(cx_); fill_z.append(cz_)
    fx = np.concatenate(fill_x) if fill_x else np.zeros(0)
    fz = np.concatenate(fill_z) if fill_z else np.zeros(0)
    log("trees: wood fill candidates", len(fx))
    fk = np.full(len(fx), -1.0)
    camp = json.load(open(CAMPUS, encoding="utf-8"))
    # --- named open spaces (the real malls / lawns are open grass, trees only line the walks): no wood / lawn /
    # yard fill inside them. OSM-tagged trees are real and kept. ACCURACY_REVIEW P1 #9.
    open_parts = [Point(cx_, cz_).buffer(r_, quad_segs=8) for cx_, cz_, r_ in OPEN_SPACE_DISCS]
    for pl in camp.get("plazas_and_lawns", []) + camp["areas"]:
        nm = (pl.get("name") or "")
        if pl.get("id") in OPEN_SPACE_IDS or (nm and "mall" in nm.lower() and pl.get("class", pl.get("kind")) != "parking"):
            if pl.get("kind") == "fountain" and pl.get("center_xz"):
                open_parts.append(Point(*pl["center_xz"]).buffer(45.0, quad_segs=8))
            elif len(pl.get("polygon_xz") or []) >= 3:
                open_parts.append(poly_from_rings(np.asarray(pl["polygon_xz"])))
    open_u = clean(unary_union(open_parts))
    shapely.prepare(open_u)
    log("trees: open-space mask", round(open_u.area), "m2")
    # Only where roads actually render: roads clip_rect [-3170,-2402,1890,2658] minus their 200 m dither fade
    rx0, rz0, rx1, rz1 = max(x0, -2970.0), max(z0, -2202.0), min(x1, 1690.0), min(z1, 2458.0)
    live = box(rx0, rz0, rx1, rz1)
    shapely.prepare(live)

    # --- street trees: tree-lawn strip beside residential / collector streets; species runs per street, jittered
    # spacing, random gaps, nothing near junctions (incl. driveways = service junctions)
    gp = os.path.join(geo.OUT_DIR, "roads", "graph.json")
    sx, sz, sk = [], [], []
    if os.path.exists(gp):
        gr = json.load(open(gp, encoding="utf-8"))
        jpolys = [Polygon(j["poly"]).buffer(0) for j in gr["junctions"] if j.get("poly") and len(j["poly"]) >= 3]
        jpts = [Point(j["center"][0], j["center"][2]) for j in gr["junctions"]]
        near_j = clean(unary_union([p.buffer(5.0, quad_segs=2) for p in jpolys] + [p.buffer(9.0, quad_segs=4) for p in jpts]))
        shapely.prepare(near_j)
        prob = {"residential": 0.9, "living_street": 0.9, "tertiary": 0.8, "unclassified": 0.6, "secondary": 0.65,
                "primary": 0.45, "tertiary_link": 0.3, "secondary_link": 0.3}
        for ch in gr["chains"]:
            cls = ch.get("class")
            if cls not in prob or ch.get("bridge") or int(ch.get("layer", 0)) != 0 or ch.get("internal"):
                continue
            pts3 = np.asarray(ch["pts"], dtype=np.float64)
            if len(pts3) < 2:
                continue
            xz = pts3[:, [0, 2]]
            if not live.intersects(LineString(xz)):
                continue
            seg = np.diff(xz, axis=0)
            sl = np.hypot(seg[:, 0], seg[:, 1])
            cum = np.concatenate([[0.0], np.cumsum(sl)])
            L = cum[-1]
            ta, tb = (ch.get("trim") or [0.0, 0.0])
            hw = 0.5 * float(ch.get("width", 6.0))
            dom = int(rng.choice([0, 1, 2, 3], p=[0.36, 0.36, 0.24, 0.04]))
            for side in (-1.0, 1.0):
                if rng.random() > prob[cls]:
                    continue  # whole side of the street without trees (parking lane, utility side...)
                s = ta + 6.0 + rng.uniform(0.0, 8.0)
                while s < L - tb - 6.0:
                    step = rng.uniform(9.0, 17.0)
                    if rng.random() < 0.2:  # random gap (driveway, missing tree)
                        s += step
                        continue
                    k = min(np.searchsorted(cum, s) - 1, len(seg) - 1)
                    k = max(k, 0)
                    t = (s - cum[k]) / max(sl[k], 1e-6)
                    p = xz[k] + seg[k] * t
                    d = seg[k] / max(sl[k], 1e-6)
                    nrm = np.array([-d[1], d[0]]) * side
                    sx.append(p[0] + nrm[0] * (hw + rng.uniform(2.0, 3.6)) + d[0] * rng.uniform(-1.5, 1.5))
                    sz.append(p[1] + nrm[1] * (hw + rng.uniform(2.0, 3.6)) + d[1] * rng.uniform(-1.5, 1.5))
                    sk.append(dom if rng.random() < 0.7 else int(rng.choice([0, 1, 2])))
                    # second chance behind the sidewalk (front-yard line) when the tree lawn is too narrow
                    sx.append(p[0] + nrm[0] * (hw + rng.uniform(6.5, 9.0)))
                    sz.append(p[1] + nrm[1] * (hw + rng.uniform(6.5, 9.0)))
                    sk.append(-2)  # marker: alternative of the previous candidate
                    s += step
        sx = np.asarray(sx); sz = np.asarray(sz); sk = np.asarray(sk, dtype=np.float64)
        okp = shapely.contains_xy(live, sx, sz) & ~shapely.intersects(blk, shapely.points(sx, sz)) \
            & ~shapely.intersects(near_j, shapely.points(sx, sz))
        keep = np.zeros(len(sx), bool)
        i = 0
        while i < len(sx):  # pairs (primary, alternative)
            if okp[i]:
                keep[i] = True
            elif i + 1 < len(sx) and okp[i + 1]:
                keep[i + 1] = True; sk[i + 1] = sk[i]
            i += 2
        sx, sz, sk = sx[keep], sz[keep], sk[keep]
    log("trees: street candidates", len(sx))

    # --- yard trees around houses (West Lafayette residential blocks) and residence halls
    yx, yz = [], []
    for b in camp["buildings"]:
        cat = b.get("category")
        if cat not in ("residential", "residence_hall", "religious"):
            continue
        cx_, cz_ = b["center_xz"]
        if not (rx0 < cx_ < rx1 and rz0 < cz_ < rz1):
            continue
        a = float(b.get("area_m2") or 150.0)
        r0 = math.sqrt(a) * 0.6
        nt = rng.poisson(1.7 if cat == "residential" else 4.0)
        for _ in range(nt):
            ang = rng.uniform(0, 2 * math.pi)
            r = r0 + rng.uniform(4.0, 11.0)
            yx.append(cx_ + math.cos(ang) * r); yz.append(cz_ + math.sin(ang) * r)
    yx = np.asarray(yx); yz = np.asarray(yz)
    if len(yx):
        ok = ~shapely.intersects(blk, shapely.points(yx, yz)) & ~shapely.intersects(open_u, shapely.points(yx, yz))
        yx, yz = yx[ok], yz[ok]
    if len(fx):
        okw = ~shapely.intersects(open_u, shapely.points(fx, fz))
        fx, fz, fk = fx[okw], fz[okw], fk[okw]
    log("trees: yard candidates", len(yx))

    # --- lawns / parks / gardens: clumps (2-6 trees in a 9 m radius) plus a loose line along lawn edges
    lx, lz = [], []
    dens = {"park": 1 / 1300.0, "grass": 1 / 2600.0, "garden": 1 / 1800.0, "recreation_ground": 1 / 4000.0,
            "cemetery": 1 / 900.0, "nature_reserve": 1 / 500.0, "meadow": 1 / 6000.0, "scrub": 1 / 900.0}
    for ar in camp["areas"]:
        cl = ar.get("class")
        if cl not in dens:
            continue
        poly = poly_from_rings(np.asarray(ar["polygon_xz"]), [np.asarray(h) for h in (ar.get("holes_xz") or []) if len(h) >= 3])
        poly = clean(poly.intersection(live))
        if poly.is_empty or poly.area < 120.0:
            continue
        minx, minz, maxx, maxz = poly.bounds
        ncl = rng.poisson(max(poly.area * dens[cl] * 0.6, 0.2))
        band = min(18.0, max(8.0, 0.2 * math.sqrt(poly.area)))
        pb = poly.boundary
        for _ in range(ncl):
            for _try in range(12):
                cx_, cz_ = rng.uniform(minx, maxx), rng.uniform(minz, maxz)
                q_ = Point(cx_, cz_)
                if poly.contains(q_) and pb.distance(q_) < band:
                    break
            else:
                continue
            for _ in range(int(rng.integers(2, 7))):
                ang = rng.uniform(0, 2 * math.pi); r = 9.0 * math.sqrt(rng.random())
                lx.append(cx_ + math.cos(ang) * r); lz.append(cz_ + math.sin(ang) * r)
        # edge line: inset 4 m, every ~16 m with 40 % chance
        ring = poly.buffer(-4.0, quad_segs=2)
        for rp in polys_of(ring):
            ext = rp.exterior
            n_e = int(ext.length / 16.0)
            for e in range(n_e):
                if rng.random() < 0.4:
                    q = ext.interpolate((e + rng.uniform(-0.3, 0.3)) * 16.0)
                    lx.append(q.x); lz.append(q.y)
    # drop lawn fill inside the open spaces, then line their walks (3-4.5 m off the walk edge, ~15 m apart, gaps)
    lx = np.asarray(lx); lz = np.asarray(lz)
    if len(lx):
        ok = ~shapely.intersects(open_u, shapely.points(lx, lz))
        lx, lz = lx[ok], lz[ok]
    lx, lz = list(lx), list(lz)
    walk_edge = clean(P.intersection(open_u.buffer(6.0)).buffer(3.6, quad_segs=2)).intersection(open_u.buffer(-3.0))
    nline = 0
    for rp in polys_of(walk_edge):
        for ring in [rp.exterior] + list(rp.interiors):
            L_ = ring.length
            s_ = rng.uniform(0.0, 8.0)
            while s_ < L_:
                if rng.random() < 0.7:
                    q = ring.interpolate(s_)
                    lx.append(q.x + rng.uniform(-0.6, 0.6)); lz.append(q.y + rng.uniform(-0.6, 0.6)); nline += 1
                s_ += rng.uniform(12.0, 18.0)
    log("trees: open-space walk-lining candidates", nline)
    lx = np.asarray(lx); lz = np.asarray(lz)
    if len(lx):
        ok = ~shapely.intersects(blk, shapely.points(lx, lz))
        lx, lz = lx[ok], lz[ok]
    log("trees: lawn/park candidates", len(lx))

    # --- merge + Poisson thinning against OSM trees and each other (min spacing per source)
    cx_all = np.concatenate([fx, sx, yx, lx]); cz_all = np.concatenate([fz, sz, yz, lz])
    ck_all = np.concatenate([fk, sk, np.full(len(yx), -1.0), np.full(len(lx), -1.0)])
    csrc = np.concatenate([np.full(len(fx), 1), np.full(len(sx), 2), np.full(len(yx), 3), np.full(len(lx), 4)])
    # hard no-fill discs (every fill source, incl. walk lining / street trees): Bell Tower plaza + spawn view
    if len(cx_all):
        keep = np.ones(len(cx_all), bool)
        for dx_, dz_, dr_ in NO_FILL_DISCS:
            keep &= (cx_all - dx_) ** 2 + (cz_all - dz_) ** 2 > dr_ ** 2
        log("trees: no-fill discs dropped", int((~keep).sum()))
        cx_all, cz_all, ck_all, csrc = cx_all[keep], cz_all[keep], ck_all[keep], csrc[keep]
    mind = np.where(csrc == 2, 6.0, np.where(csrc == 1, 3.0, 4.5))
    from scipy.spatial import cKDTree
    kd_o = cKDTree(np.stack([ox, oz], 1))
    d_o, _ = kd_o.query(np.stack([cx_all, cz_all], 1)) if len(cx_all) else (np.zeros(0), None)
    cand = np.nonzero(d_o > mind)[0] if len(cx_all) else np.zeros(0, int)
    order = cand[np.argsort(csrc[cand], kind="stable")]  # street trees win over lawn clumps etc.
    acc = np.zeros(len(cx_all), bool)
    grid = {}
    for i in order:
        gx, gz = int(cx_all[i] // 6.0), int(cz_all[i] // 6.0)
        ok = True
        for ddx in (-1, 0, 1):
            for ddz in (-1, 0, 1):
                for j in grid.get((gx + ddx, gz + ddz), ()):
                    if (cx_all[j] - cx_all[i]) ** 2 + (cz_all[j] - cz_all[i]) ** 2 < min(mind[i], mind[j]) ** 2:
                        ok = False; break
                if not ok:
                    break
            if not ok:
                break
        if ok:
            acc[i] = True
            grid.setdefault((gx, gz), []).append(i)
    fx, fz, fk, fsrc = cx_all[acc], cz_all[acc], ck_all[acc], csrc[acc]
    counts = {"wood": int((fsrc == 1).sum()), "street": int((fsrc == 2).sum()), "yard": int((fsrc == 3).sum()),
              "lawn": int((fsrc == 4).sum())}
    log("trees: fill accepted", len(fx), counts)
    allx = np.concatenate([ox, fx]); allz = np.concatenate([oz, fz])
    n = len(allx)
    y = terr.height(allx, allz)
    # street trees: similar size within a run (planted together), others vary more
    scale = np.concatenate([rng.uniform(0.75, 1.3, len(ox)),
                            np.where(fsrc == 2, rng.uniform(0.8, 1.1, len(fx)), rng.uniform(0.7, 1.45, len(fx)))])
    rot = rng.uniform(0, 2 * math.pi, n)
    # kind: 0 oak (broad), 1 maple (round), 2 honey locust (airy, wide), 3 conifer (spruce/pine; ~8 %)
    kind = rng.choice([0, 1, 2, 3], size=n, p=[0.34, 0.33, 0.25, 0.08]).astype(np.float64)
    fk_full = np.concatenate([np.full(len(ox), -1.0), fk])
    kind = np.where(fk_full >= 0, fk_full, kind)
    src = np.concatenate([np.zeros(len(ox)), np.ones(len(fx))])
    arr = np.stack([allx, y, allz, scale, rot, kind + 4.0 * src], 1).astype("<f4")
    arr.tofile(os.path.join(OUT, "trees.bin"))
    idx = json.load(open(os.path.join(OUT, "index.json")))
    idx["trees"] = {"file": "trees.bin", "count": int(n), "osm": int(len(ox)), "fill": int(len(fx)),
                    "fill_by_source": counts,
                    "osm_dropped": int(bad.sum()), "stride_f32": 6,
                    "fields": "x, y(terrain), z, scale, rot_y, kind(0 oak,1 maple,2 locust,3 conifer) + 4*is_fill"}
    json.dump(idx, open(os.path.join(OUT, "index.json"), "w"), indent=1)
    log("trees written", n)



# ------------------------------------------------------------------------------------------------------- merged chunks
# Runtime draw/node budget (lod): one mesh per (160 m chunk x draped group) instead of one per layer. CUSTOM0.a holds
# the layer slot (= key order of PedestrianSurfaceBuilder.LAYER_STYLE); paving_surface.gdshader looks kind / colours /
# fade up from per-slot tables. Per-layer files stay (tests, tools). <= 3 meshes per chunk.
MERGE_SLOTS = ["paving_concrete", "paving_brick", "paving_asphalt", "paving_dirt", "paving_steps", "edging",
               "parking", "pitch", "parking_lines", "pitch_lines"]
MERGE_GROUP = {"paving_concrete": "paving", "paving_brick": "paving", "paving_asphalt": "paving",
               "paving_dirt": "paving", "paving_steps": "paving", "edging": "paving",
               "parking": "ground", "pitch": "ground", "parking_lines": "lines", "pitch_lines": "lines"}


def read_mesh(path):
    b = open(path, "rb").read()
    assert b[:4] == b"PSB1", path
    vc, ic, flags = struct.unpack_from("<III", b, 4)
    o = 16
    pos = np.frombuffer(b, "<f4", vc * 3, o).reshape(-1, 3); o += vc * 12
    nrm = np.frombuffer(b, "<f4", vc * 3, o).reshape(-1, 3); o += vc * 12
    col = None
    if flags & 1:
        col = np.frombuffer(b, np.uint8, vc * 4, o).reshape(-1, 4); o += vc * 4
    idx = np.frombuffer(b, "<u4", ic, o)
    return pos, nrm, col, idx


def merge_chunk_layers(out_dir):
    ip = os.path.join(out_dir, "index.json")
    index = json.load(open(ip))
    merged = {}
    n_files = 0
    for key, ent in index.get("chunks", {}).items():
        groups = {}
        for name in MERGE_SLOTS:
            if name in ent:
                groups.setdefault(MERGE_GROUP[name], []).append(name)
        m_ent = {}
        for grp, names in groups.items():
            P, N, C, I, base, layers = [], [], [], [], 0, []
            for name in names:
                pos, nrm, col, idx = read_mesh(os.path.join(out_dir, ent[name]["file"]))
                if len(idx) == 0:
                    continue
                c = np.zeros((len(pos), 4), np.uint8) if col is None else col.copy()
                c[:, 3] = MERGE_SLOTS.index(name)
                P.append(pos); N.append(nrm); C.append(c); I.append(idx.astype(np.uint32) + base)
                base += len(pos); layers.append(name)
            if not P:
                continue
            pos = np.concatenate(P); fn = "merged_%s_%s.bin" % (grp, key)
            write_mesh(os.path.join(out_dir, fn), pos, np.concatenate(N), np.concatenate(C), np.concatenate(I))
            n_files += 1
            m_ent[grp] = {"file": fn, "tris": int(sum(len(i) for i in I) // 3), "layers": layers}
        if m_ent:
            merged[key] = m_ent
    index["merged"] = merged
    index["merged_slots"] = MERGE_SLOTS
    tmp = ip + ".tmp"
    json.dump(index, open(tmp, "w"), indent=1)
    os.replace(tmp, ip)
    log("merged chunk meshes", n_files, "for", len(merged), "chunks")


def _swap_into_place(tmp, final):
    """Atomic-ish publish: the live dir is replaced by two renames (ms window), never left half-written."""
    import shutil, time
    old = final + ".__old"
    if os.path.isdir(old):
        shutil.rmtree(old, ignore_errors=True)
    for attempt in range(40):
        try:
            if os.path.isdir(final):
                os.rename(final, old)
            os.rename(tmp, final)
            break
        except OSError as e:  # transient lock (Godot / indexer reading a file): retry
            if os.path.isdir(old) and not os.path.isdir(final) and attempt == 39:
                os.rename(old, final)
            log("swap retry", attempt, e)
            time.sleep(1.5)
    else:
        raise RuntimeError("could not publish %s -> %s" % (tmp, final))
    shutil.rmtree(old, ignore_errors=True)
    log("published", final)


if __name__ == "__main__":
    import shutil
    FINAL_OUT = OUT
    OUT = FINAL_OUT + ".__tmp"  # bake into a temp dir; the live dir stays intact until the swap
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    if "--merge-only" in sys.argv:  # re-merge the published bake (copy -> merge -> swap)
        shutil.copytree(FINAL_OUT, OUT)
        merge_chunk_layers(OUT)
    else:
        main()
    _swap_into_place(OUT, FINAL_OUT)
