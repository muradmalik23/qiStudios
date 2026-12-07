"""Bake the game-ready Purdue campus dataset: data/purdue/campus_osm.json  (MAP team, osm-data worker)

Sources (all cached, no network):  .tools/purdue_ref/
  buildings.json (3,520 footprints) . residence_halls.json . roads_paths.json (6,113 ways)
  green_parking_water.json . trees.json . raw/osm_entrances.json (tools/map/fetch_osm_extras.py)
  world/osm/purdue_osm_1to1.json  (the old 456-building hand-tuned file: its heights / short codes /
  categories / entrances / names are kept verbatim for those ids)
Ground: data/purdue/terrain_h2m.bin (the terrain worker's game heightfield = exactly what
  TerrainData.height_at() returns), falls back to geo.Dem() if the bin is missing.

Schema = old purdue_osm_1to1.json schema (backwards compatible) + PLAN §2 extensions:
  buildings[]: + ground_min_y ground_max_y base_y style style_detail is_residence_hall residence_group
               residence_kind min_height_m height_source tags_min
  roads[]:     + kind layer bridge tunnel service sidewalk maxspeed
  walkways[]:  + kind layer bridge tunnel footway_type
  areas[], trees[[x,z]], water_lines[], aeroway_lines[]
World frame: geo.py (Bell Tower origin, +X east, +Z south, Y = NAVD88 - datum).
Footprints: open rings, CCW in XZ (sum x_i*z_{i+1} - x_{i+1}*z_i > 0), holes CW, 2 decimals.
base_y = ground_min_y + clamp(ground_max_y - ground_min_y, 0, 0.6)   (PLAN §5)
"""
from __future__ import annotations
import json, math, os, re, sys, time
from collections import Counter, defaultdict

import numpy as np
import shapely
from shapely.geometry import Polygon, MultiPolygon, GeometryCollection, Point, LineString
from shapely.geometry.polygon import orient
from shapely.validation import make_valid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402

REF = geo.REF
OLD_PATH = os.path.join(geo.REPO, "world", "osm", "purdue_osm_1to1.json")
OUT_PATH = os.path.join(geo.OUT_DIR, "campus_osm.json")
T0 = time.time()


def log(*a):
    print(f"[{time.time() - T0:6.1f}s]", *a, flush=True)


def jload(p):
    return json.load(open(p, encoding="utf-8-sig"))


def r2(v):
    return round(float(v), 2)


# --------------------------------------------------------------------------------------------- ground
class Ground:
    """Bilinear sampler of the baked game heightfield (identical maths to TerrainData.height_at)."""

    def __init__(self):
        meta_p = os.path.join(geo.OUT_DIR, "terrain_meta.json")
        self.dem = None
        if os.path.exists(meta_p):
            m = jload(meta_p)["near"]
            p = os.path.join(geo.OUT_DIR, m["file"])
            if os.path.exists(p):
                self.ox, self.oz, self.sp = float(m["origin_x"]), float(m["origin_z"]), float(m["spacing"])
                self.w, self.h = int(m["w"]), int(m["h"])
                self.a = np.fromfile(p, dtype="<f4").reshape(self.h, self.w)
                self.source = "terrain_h2m.bin (TerrainData near grid, 2 m)"
                return
        self.dem = geo.Dem()
        self.source = "geo.Dem (USGS 1 m LiDAR)"

    def sample(self, x, z):
        x = np.asarray(x, dtype=np.float64); z = np.asarray(z, dtype=np.float64)
        if self.dem is not None:
            return np.asarray(self.dem.sample_world_y(x, z), dtype=np.float64)
        fi = np.clip((x - self.ox) / self.sp, 0, self.w - 1.001)
        fj = np.clip((z - self.oz) / self.sp, 0, self.h - 1.001)
        i0 = np.floor(fi).astype(np.int64); j0 = np.floor(fj).astype(np.int64)
        tx = fi - i0; tz = fj - j0
        a = self.a
        h00 = a[j0, i0]; h10 = a[j0, i0 + 1]; h01 = a[j0 + 1, i0]; h11 = a[j0 + 1, i0 + 1]
        return (h00 * (1 - tx) + h10 * tx) * (1 - tz) + (h01 * (1 - tx) + h11 * tx) * tz


# --------------------------------------------------------------------------------------------- geometry
def ll_ring_to_xz(ring):
    a = np.asarray(ring, dtype=np.float64)
    if a.ndim != 2 or len(a) == 0:
        return np.zeros((0, 2))
    x, z = geo.latlon_to_world(a[:, 0], a[:, 1])
    return np.stack([x, z], axis=1)


def polys_of(g):
    if g is None or g.is_empty:
        return []
    if isinstance(g, Polygon):
        return [g]
    if isinstance(g, (MultiPolygon, GeometryCollection)):
        out = []
        for p in g.geoms:
            out.extend(polys_of(p))
        return out
    return []


def clean_ring(coords):
    """open ring, rounded, consecutive duplicates removed"""
    pts = [(r2(x), r2(z)) for x, z in coords]
    if len(pts) > 1 and pts[0] == pts[-1]:
        pts = pts[:-1]
    out = []
    for p in pts:
        if not out or out[-1] != p:
            out.append(p)
    while len(out) > 1 and out[0] == out[-1]:
        out.pop()
    return [list(p) for p in out]


def signed_area(r):
    s = 0.0
    n = len(r)
    for i in range(n):
        a = r[i]; b = r[(i + 1) % n]
        s += a[0] * b[1] - b[0] * a[1]
    return 0.5 * s


def poly_to_rings(p: Polygon):
    """-> (outer CCW open ring, [holes CW]) or None"""
    p = orient(p, sign=1.0)
    outer = clean_ring(p.exterior.coords)
    if len(outer) < 3 or abs(signed_area(outer)) < 1.0:
        return None
    if signed_area(outer) < 0:
        outer.reverse()
    holes = []
    for h in p.interiors:
        hr = clean_ring(h.coords)
        if len(hr) >= 3 and abs(signed_area(hr)) >= 1.0:
            if signed_area(hr) > 0:
                hr.reverse()
            holes.append(hr)
    return outer, holes


def rings_to_polygons(rings_xz, holes_xz=()):
    """Outer rings (+ explicit inner rings) -> list of valid shapely polygons, largest first."""
    outers = []
    for r in rings_xz:
        if len(r) >= 3:
            g = make_valid(Polygon(r)) if not Polygon(r).is_valid else Polygon(r)
            outers.extend(polys_of(g))
    inners = []
    for r in holes_xz:
        if len(r) >= 3:
            g = make_valid(Polygon(r)) if not Polygon(r).is_valid else Polygon(r)
            inners.extend(polys_of(g))
    outers.sort(key=lambda p: -p.area)
    # rings fully inside a larger ring (no explicit roles) are treated as holes of it
    res = []
    for p in outers:
        placed = False
        for i, q in enumerate(res):
            if q.area > p.area and q.contains(p.representative_point()) and q.buffer(0.05).contains(p):
                res[i] = q.difference(p)
                placed = True
                break
        if not placed:
            res.append(p)
    out = []
    for q in res:
        for h in inners:
            if q.intersects(h):
                q = q.difference(h)
        out.extend(polys_of(make_valid(q) if not q.is_valid else q))
    out = [p for p in out if p.area >= 1.0]
    out.sort(key=lambda p: -p.area)
    return out


def footprint_samples(p: Polygon, spacing=2.0):
    xs = []; zs = []
    ext = p.exterior.segmentize(spacing)
    c = np.asarray(ext.coords)
    xs.append(c[:, 0]); zs.append(c[:, 1])
    for h in p.interiors:
        c = np.asarray(h.segmentize(spacing).coords)
        xs.append(c[:, 0]); zs.append(c[:, 1])
    minx, minz, maxx, maxz = p.bounds
    gx = np.arange(minx + spacing * 0.5, maxx, spacing)
    gz = np.arange(minz + spacing * 0.5, maxz, spacing)
    if len(gx) and len(gz):
        GX, GZ = np.meshgrid(gx, gz)
        GX = GX.ravel(); GZ = GZ.ravel()
        m = shapely.contains_xy(p, GX, GZ)
        xs.append(GX[m]); zs.append(GZ[m])
    rp = p.representative_point()
    xs.append(np.array([rp.x])); zs.append(np.array([rp.y]))
    return np.concatenate(xs), np.concatenate(zs)


# --------------------------------------------------------------------------------------------- knowledge
# Real storey counts for residence halls that are NEW to the dataset (not in the old tuned file).
# Old-file halls (Cary, Earhart, Shreve, Hawkins, Meredith/S, Owen, Tarkington, Wiley, Windsor/Shealy/
# Duhme, Honors N/S, Frieda/Winifred Parker, FST C/E) keep their hand-tuned values.
KNOWN_STOREYS = {
    # id: (levels, floor_h, source note)
    "relation/12652929": (8, 3.3, "Harrison Hall: 8 stories + basement (1966) - Purdue HFS / Pepper Construction"),
    "relation/12652930": (8, 3.3, "McCutcheon Hall: 8 stories + basement (1963) - Purdue HFS"),
    "way/128487952": (8, 3.3, "Hillenbrand Hall: OSM building:levels=8 (1993)"),
    "way/1558636642": (8, 3.3, "South Hall: 8 stories, 896 beds, opened Aug 2026 (MacArthur Dr) - buildingindiana.com / Purdue"),
    "way/1324500897": (5, 3.2, "3rd and West: mid-rise apartment residence (ACC P3, opened Aug 2025); 5 storeys estimated from photos"),
    "relation/12037636": (3, 3.3, "Aspire at Discovery Park: matched to the tuned 3-lv value of its sister block relation/12037689"),
    "relation/12037689": (4, 3.2, "Aspire at Discovery Park: 4-storey apartment blocks (estimate)"),
    "way/283274997": (4, 3.5, "First Street Towers West: matched to FST Central/East tuned values (4 lv)"),
    "way/283275001": (3, 3.6, "Fowler Memorial House: 3 storeys (estimate)"),
    "relation/12647862": (4, 3.5, "Owen Hall: 4 stories + basement (1957) - Purdue HFS"),
}
NAME_FIXES = {
    # unnamed in buildings.json but resolved (see docs/pve/map/DORM_AUDIT.md)
    "way/1558636642": ("South Hall", "SOUTH", "OSM way/1315532367 name=South Hall is co-located (same centroid ±1 m); HFS 'Sushi Boss at South Hall'"),
}
HALL_SHORT_CODES = {
    "relation/12652929": "HARR", "relation/12652930": "MCUT", "way/128487952": "HILL",
    "way/1558636642": "SOUTH", "way/1324500897": "3RDW", "relation/12037636": "ASPN",
    "relation/12037689": "ASPS", "way/283274997": "FSTW", "way/283275001": "FWLR",
    "way/283274993": "PVAB",
}
EXTRA_HALL_IDS = {"way/1558636642", "way/1324500897", "relation/12037636", "relation/12037689",
                  "way/283274997", "way/283274998", "way/283274999", "way/283275001"}
NOT_HALL_IDS = {"way/283274993"}
# Hilltop Apartments (Purdue graduate/family housing on Hilltop Drive): OSM has 34 unnamed
# building=residential blocks there.  Resolved by location (see DORM_AUDIT.md).
HILLTOP_BBOX_LL = (40.4328, -86.9232, 40.4366, -86.9194)

GOTHIC_DORMS = ("cary quad", "windsor", "shealy", "duhme", "wood (", "vawter", "warren (", "fowler memorial")
MODERN_DORMS = ("honors college", "frieda parker", "winifred parker", "meredith hall south", "south hall",
                "3rd and west", "aspire", "hillenbrand")
COLLEGIATE_GOTHIC_NAMES = ("purdue memorial union", "memorial union", "union club", "fowler memorial",
                           "stewart center", "cary quad", "windsor", "shealy", "duhme", "university hall")
MODERN_GLASS_NAMES = ("wilmeth active learning", "walc", "armstrong hall", "birck", "bechtel", "flex lab",
                      "lambertus", "dudley", "wang hall", "hockmeyer", "chaney-hale", "bindley", "brown lab",
                      "gateway", "seng-liang wang", "discovery learning", "burton d. morgan", "drug discovery",
                      "mollenkopf", "rawls", "hall for discovery", "krach", "ward center", "lyles", "nanotech",
                      "zucrow", "mitchell", "rueff", "cordova", "córdova", "corec", "neil armstrong",
                      "dauch", "schleman", "gatewood", "wade utility", "honors college", "convergence",
                      "hilton garden", "hampton inn", "aspire", "3rd and west", "south hall", "hagle")
MIDCENTURY_NAMES = ("krannert", "stewart", "hicks", "math", "physics", "wetherill", "potter", "lynn hall",
                    "hovde", "civil engineering", "electrical engineering", "materials and electrical",
                    "forney", "brown laboratory", "lilly hall", "smith hall", "hansen", "mann hall",
                    "matthews", "young hall", "freehafer", "beering", "harrison hall", "mccutcheon",
                    "shreve", "earhart", "hawkins", "hillenbrand hall", "owen")
ATHLETIC_NAMES = ("ross-ade", "mackey", "lambert", "holloway", "intercollegiate", "boilermaker aquatic",
                  "alexander field", "bittinger", "schwartz tennis", "mollenkopf", "football", "kozuch",
                  "rankin", "stadium", "arena", "field house", "fieldhouse", "natatorium", "tennis")

STYLE_DETAIL_FOR = {
    "academic_brick": "academic_brick", "collegiate_gothic": "collegiate_gothic", "midcentury": "midcentury_brick",
    "modern_glass": "modern_glass", "dorm_tower": "dorm_tower_brick", "dorm_lowrise": "dorm_lowrise_brick",
    "house": "house", "apartment": "apartment", "garage": "garage_parking", "athletic": "athletic",
    "industrial": "industrial", "hangar": "hangar", "greenhouse": "greenhouse", "church": "church",
    "commercial": "retail", "utility": "utility", "shed": "shed",
}
MATERIAL_FOR_STYLE = {
    "academic_brick": "red_brick_limestone", "collegiate_gothic": "limestone_brick", "midcentury": "precast_concrete_brick",
    "modern_glass": "brick_glass_curtain", "dorm_tower": "red_brick_limestone", "dorm_lowrise": "red_brick_limestone",
    "house": "residential_brick_siding", "apartment": "residential_brick_siding", "garage": "concrete_open_deck",
    "athletic": "metal_dome_brick", "industrial": "metal_industrial", "hangar": "metal_industrial",
    "greenhouse": "glass_greenhouse", "church": "limestone_brick", "commercial": "brick_storefront",
    "utility": "red_brick_limestone", "shed": "residential_brick_siding",
}
OLD_MATERIAL_STYLE = {
    "brick_glass_curtain": "modern_glass", "precast_concrete_brick": "midcentury", "concrete_open_deck": "garage",
    "metal_industrial": "industrial", "metal_dome_brick": "athletic", "brick_storefront": "commercial",
    "limestone_brick": "collegiate_gothic", "residential_brick_siding": "house", "red_brick_limestone": "academic_brick",
}


def num(v):
    try:
        if v is None or v == "":
            return None
        return float(str(v).split(";")[0].replace("m", "").strip())
    except Exception:
        return None


def any_in(name, words):
    n = (name or "").lower()
    return any(w in n for w in words)


# --------------------------------------------------------------------------------------------- buildings
def classify_new(b, area, name, is_hall, core):
    """-> (category, style, levels, height_m, roof_shape, height_source, note)"""
    bt = (b.get("building") or "yes").lower()
    lv_tag = num(b.get("levels"))
    h_tag = num(b.get("height_m"))
    nl = (name or "").lower()
    roof = (b.get("roof_shape") or "").lower() or None
    amen = (b.get("amenity") or "").lower()
    # ---- category + style by type
    if is_hall or bt == "dormitory":
        cat = "residence_hall"
        style = "collegiate_gothic" if any_in(nl, GOTHIC_DORMS) else "dorm_lowrise"
    elif bt in ("house", "detached", "semidetached_house", "terrace"):
        cat, style = "residential", "house"
    elif bt in ("apartments", "residential"):
        cat, style = "residential", "apartment"
    elif bt == "hotel":
        cat, style = "union_hospitality", "commercial"
    elif bt in ("garage", "garages"):
        cat, style = ("parking_garage", "garage") if area > 600 else ("residential", "shed")
    elif bt in ("parking", "carport"):
        cat, style = "parking_garage", "garage"
    elif bt in ("shed", "roof", "hut", "kiosk"):
        cat, style = "utility", "shed"
    elif bt == "church" or amen == "place_of_worship":
        cat, style = "religious", "church"
    elif bt == "stadium":
        cat, style = "arena", "athletic"
    elif bt == "hangar":
        cat, style = "utility", "hangar"
    elif bt == "industrial":
        cat, style = "utility", "industrial"
    elif bt == "greenhouse":
        cat, style = "academic", "greenhouse"
    elif bt in ("commercial", "retail"):
        cat, style = "commercial", "commercial"
    elif bt == "fire_station":
        cat, style = "civic_emergency", "utility"
    elif bt in ("university", "school", "college"):
        cat, style = "academic", "academic_brick"
    else:  # building=yes / other
        if name:
            cat, style = "academic", "academic_brick"
        elif area < 45:
            cat, style = "utility", "shed"
        elif area < 330 and not core:
            cat, style = "residential", "house"
        elif area < 330:
            cat, style = "utility", "utility"
        elif not core and area < 1800:
            cat, style = "residential", "apartment"
        else:
            cat, style = ("academic", "academic_brick") if core else ("commercial", "commercial")
    # ---- name based refinements
    if name and cat not in ("residence_hall",):
        if any_in(nl, ATHLETIC_NAMES):
            cat, style = ("arena" if area > 4000 else "recreation"), "athletic"
        elif "parking" in nl or "garage" in nl:
            cat, style = "parking_garage", "garage"
        elif "greenhouse" in nl:
            style = "greenhouse"
        elif any_in(nl, ("church", "chapel", "ministry", "lutheran", "catholic", "baptist", "methodist", "presbyterian")) and bt != "house":
            cat, style = "religious", "church"
        elif any_in(nl, ("power plant", "heating", "utility", "chiller", "substation", "water tower", "steam")):
            cat, style = "utility", "industrial"
        elif "hangar" in nl:
            style = "hangar"
        elif any_in(nl, COLLEGIATE_GOTHIC_NAMES):
            style = "collegiate_gothic"
        elif any_in(nl, MODERN_GLASS_NAMES):
            style = "modern_glass"
        elif any_in(nl, MIDCENTURY_NAMES):
            style = "midcentury"
    sd = str(b.get("start_date") or "")[:4]
    if sd.isdigit() and style in ("academic_brick",):
        y = int(sd)
        style = "modern_glass" if y >= 1995 else ("midcentury" if 1950 <= y < 1985 else style)
    # ---- heights
    src = None
    note = ""
    floor_h = {"house": 3.0, "apartment": 3.2, "shed": 3.0, "garage": 3.1, "residence_hall": 3.4}.get(style, 4.0)
    if cat == "residence_hall":
        floor_h = 3.4
    levels = None
    height = None
    if h_tag:
        height = h_tag
        levels = int(lv_tag) if lv_tag else max(1, int(round(h_tag / floor_h)))
        src = "osm_height"
    elif lv_tag:
        levels = int(lv_tag)
        height = levels * floor_h + (0.6 if style in ("house", "apartment", "shed") else 1.2)
        src = "osm_levels"
    else:
        src = "estimated_type_area"
        if style == "house":
            levels = 2 if area > 70 else 1
            height = 6.6 if levels == 2 else 4.2
        elif style == "shed":
            levels, height = 1, 3.0 if area < 60 else 3.6
        elif style == "apartment":
            levels = 2 if area < 400 else (3 if area < 2500 else 4)
            height = levels * 3.3
        elif style == "garage":
            levels = 1 if area < 1500 else 4
            height = 4.2 if levels == 1 else 12.8
        elif style == "athletic":
            levels = 2
            height = 12.0 if area < 6000 else 18.0
        elif style in ("hangar", "industrial"):
            levels, height = 1, (9.0 if area > 1500 else 6.0)
        elif style == "greenhouse":
            levels, height = 1, 5.0
        elif style == "church":
            levels, height = 1, (11.0 if area > 400 else 8.0)
        elif style == "commercial":
            levels = 1 if area < 900 else 2
            height = levels * 4.5
        elif cat == "residence_hall":
            levels = 4
            height = 14.0
        else:  # academic / utility generic
            levels = 1 if area < 250 else (2 if area < 900 else (3 if area < 3500 else 4))
            height = levels * 4.2
    if levels is None:
        levels = 1
    # roof
    if not roof:
        if style == "house":
            roof = "gabled" if area < 260 else "hipped"
        elif style == "shed":
            roof = "gabled" if area > 15 else "flat"
        elif style == "apartment":
            roof = "gabled" if area < 700 else "flat_parapet"
        elif style == "hangar":
            roof = "barrel"
        elif style == "greenhouse":
            roof = "gabled"
        elif style == "church":
            roof = "gabled_slate"
        elif style == "garage":
            roof = "flat"
        else:
            roof = "flat_parapet"
    return cat, style, int(levels), float(height), roof, src, note


def residence_style(name, levels, old_style=None):
    nl = (name or "").lower()
    if any_in(nl, GOTHIC_DORMS):
        return "collegiate_gothic", "dorm_quad_gothic"
    if levels >= 7:
        return "dorm_tower", ("dorm_modern" if any_in(nl, MODERN_DORMS) else "dorm_tower_brick")
    return "dorm_lowrise", ("dorm_modern" if any_in(nl, MODERN_DORMS) else "dorm_lowrise_brick")


def bake_buildings(ground, old_by_id, halls_by_id, entrances_nodes):
    ref = jload(os.path.join(REF, "buildings.json"))["buildings"]
    core = Polygon([(-1010, -840), (450, -840), (450, 665), (-1010, 665)])  # old 1:1 file extent = campus core
    hill = HILLTOP_BBOX_LL
    ent_x, ent_z = (np.array([e[1] for e in entrances_nodes]), np.array([e[2] for e in entrances_nodes])) if entrances_nodes else (np.zeros(0), np.zeros(0))
    ent_tree = shapely.STRtree([Point(x, z) for x, z in zip(ent_x, ent_z)]) if len(ent_x) else None
    out = []
    stats = Counter()
    for b in ref:
        bid = b["osm_id"]
        outers = [ll_ring_to_xz(r) for r in b.get("outer_rings") or []]
        inners = [ll_ring_to_xz(r) for r in b.get("inner_rings") or []]
        polys = rings_to_polygons(outers, inners)
        if not polys:
            stats["dropped_degenerate"] += 1
            continue
        for part_i, poly in enumerate(polys):
            if part_i > 0 and poly.area < 20:
                continue
            pid = bid if part_i == 0 else f"{bid}:{part_i + 1}"
            rings = poly_to_rings(poly)
            if rings is None:
                stats["dropped_degenerate"] += 1
                continue
            outer, holes = rings
            spoly = Polygon(outer, holes)
            area = spoly.area
            cx, cz = spoly.centroid.x, spoly.centroid.y
            minx, minz, maxx, maxz = spoly.bounds
            # ground
            sx, sz = footprint_samples(spoly, 2.0)
            gy = ground.sample(sx, sz)
            gmin = float(np.min(gy)); gmax = float(np.max(gy))
            base = gmin + min(max(gmax - gmin, 0.0), 0.6)
            name = b.get("name") or ""
            hall = halls_by_id.get(bid)
            old = old_by_id.get(bid) if part_i == 0 else None
            fix = NAME_FIXES.get(bid)
            if fix and not name:
                name = fix[0]
            lat_c, lon_c = b.get("centroid") or (None, None)
            in_hilltop = (lat_c is not None and hill[0] <= lat_c <= hill[2] and hill[1] <= lon_c <= hill[3]
                          and (b.get("building") in ("residential", "apartments", "yes")) and area >= 150.0)
            is_hall = bool(hall and hall.get("kind") == "university_hall") or bid in EXTRA_HALL_IDS
            if bid in NOT_HALL_IDS:  # e.g. Purdue Village admin bldg is not a residence
                is_hall = False
            res_group = hall.get("group") if hall else ""
            res_kind = hall.get("kind") if hall else ""
            if bid == "way/1558636642":
                res_group, res_kind, is_hall = "South Hall", "university_hall", True
            if bid == "way/1324500897":
                res_group, res_kind = "3rd and West", "university_hall"
            if in_hilltop and not hall:
                res_group, res_kind, is_hall = "Hilltop Apartments", "university_apartments", True
                if not name:
                    name = "Hilltop Apartments"
            cat, style, levels, height, roof, hsrc, _ = classify_new(b, area, name, is_hall, core.contains(Point(cx, cz)))
            min_h = num(b.get("min_height_m")) or 0.0
            short = ""
            tags = b.get("tags") or {}
            ref_tag = (tags.get("ref") or b.get("short_name") or "").strip()
            if ref_tag and re.fullmatch(r"[A-Za-z0-9]{2,6}", ref_tag):
                short = ref_tag.upper()
            m = re.search(r"\(([A-Z]{2,5})\)\s*$", name)
            if not short and m:
                short = m.group(1)
            short = HALL_SHORT_CODES.get(bid, short)
            if bid in KNOWN_STOREYS:
                lv, fh, srcnote = KNOWN_STOREYS[bid]
                levels = lv
                height = round(lv * fh + 1.2, 2)
                hsrc = "known_storeys"
            entrances = []
            alt_name = None
            material = None
            if old is not None:
                stats["old_overrides"] += 1
                name = old.get("name") or name
                short = old.get("short_code", short)
                cat = old.get("category", cat)
                levels = int(old.get("levels", levels))
                height = float(old.get("height_m", height))
                roof = old.get("roof_shape", roof)
                material = old.get("material_hint")
                entrances = old.get("entrances", [])
                alt_name = old.get("alt_name")
                hsrc = "old_tuned"
                if material in OLD_MATERIAL_STYLE and not is_hall:
                    ms = OLD_MATERIAL_STYLE[material]
                    # the old file used red_brick_limestone for everything academic; keep name-based refinements
                    if ms != "academic_brick" or style in ("house", "apartment", "shed"):
                        style = ms
                    if material == "residential_brick_siding" and old.get("osm_building") in ("apartments", "residential", "dormitory") and style == "house":
                        style = "apartment"
            if is_hall and res_group == "Cooperatives":
                cat = "residence_hall"
                style = "house" if (b.get("building") in ("house", "detached")) else "apartment"
                style_detail = "dorm_coop_house"
            elif is_hall:
                cat = "residence_hall"
                style, style_detail = residence_style(name, levels)
            else:
                style_detail = STYLE_DETAIL_FOR.get(style, style)
                if style == "commercial" and (b.get("building") == "hotel" or "hotel" in name.lower() or "inn" in name.lower().split()):
                    style_detail = "hotel"
            if material is None:
                material = MATERIAL_FOR_STYLE.get(style, "red_brick_limestone")
                if is_hall and style == "collegiate_gothic":
                    material = "limestone_brick"
            # entrances for buildings the old file did not cover: OSM entrance=* nodes on the outline
            if old is None and ent_tree is not None:
                ring = spoly.exterior
                cand = ent_tree.query(spoly.buffer(2.5))
                for ci in cand:
                    ex, ez = float(ent_x[ci]), float(ent_z[ci])
                    pt = Point(ex, ez)
                    if ring.distance(pt) > 2.5:
                        continue
                    d = ring.project(pt)
                    sp = ring.interpolate(d)
                    a2 = ring.interpolate(max(0.0, d - 0.5)); b2 = ring.interpolate(min(ring.length, d + 0.5))
                    tx, tz = b2.x - a2.x, b2.y - a2.y
                    ln = math.hypot(tx, tz) or 1.0
                    nx, nz = tz / ln, -tx / ln
                    if spoly.contains(Point(sp.x + nx * 0.6, sp.y + nz * 0.6)):
                        nx, nz = -nx, -nz
                    entrances.append({"id": entrances_nodes[ci][0], "type": entrances_nodes[ci][3],
                                      "pos_xz": [r2(sp.x), r2(sp.y)], "normal_xz": [round(nx, 3), round(nz, 3)]})
            tm = {}
            for k_src, k in (("building", "building"), ("building:material", "building:material"), ("roof:material", "roof:material"),
                             ("roof:colour", "roof:colour"), ("building:colour", "building:colour"), ("amenity", "amenity"),
                             ("start_date", "start_date"), ("building:levels", "building:levels"), ("roof:shape", "roof:shape"),
                             ("height", "height"), ("operator", "operator"), ("ref", "ref"), ("addr:street", "addr:street"),
                             ("addr:housenumber", "addr:housenumber"), ("building:use", "building:use")):
                v = tags.get(k_src)
                if v not in (None, ""):
                    tm[k] = v
            if "building" not in tm and b.get("building"):
                tm["building"] = b.get("building")
            for k_b, k in (("material", "building:material"), ("colour", "building:colour"), ("roof_material", "roof:material"),
                           ("roof_colour", "roof:colour"), ("start_date", "start_date"), ("amenity", "amenity")):
                if b.get(k_b) and k not in tm:
                    tm[k] = b.get(k_b)
            e = {
                "id": pid, "name": name, "short_code": short, "category": cat,
                "osm_building": (old or {}).get("osm_building", b.get("building") or "yes"),
                "levels": int(levels), "height_m": r2(height), "min_height_m": r2(min_h),
                "roof_shape": roof, "material_hint": material,
                "area_m2": round(area, 1), "size_xz": [r2(maxx - minx), r2(maxz - minz)],
                "center_xz": [r2(cx), r2(cz)], "footprint_xz": outer, "holes_xz": holes,
                "entrances": entrances,
                "ground_min_y": r2(gmin), "ground_max_y": r2(gmax), "base_y": r2(base),
                "style": style, "style_detail": style_detail,
                "is_residence_hall": bool(is_hall), "residence_group": res_group or "", "residence_kind": res_kind or "",
                "height_source": hsrc, "tags_min": tm,
            }
            if alt_name:
                e["alt_name"] = alt_name
            if bid in KNOWN_STOREYS:
                e["height_note"] = KNOWN_STOREYS[bid][2]
            if fix:
                e["name_note"] = fix[2]
            out.append(e)
            stats["buildings"] += 1
    return out, stats


# --------------------------------------------------------------------------------------------- ways
ROAD_W = {"primary": {1: 7.0, 2: 10.5, 3: 14.0, 4: 14.0}, "secondary": {1: 7.0, 2: 10.5, 3: 12.5, 4: 14.0},
          "tertiary": {1: 7.0, 2: 9.5, 3: 11.0, 4: 13.0}}


def truthy(v):
    return str(v).lower() in ("yes", "true", "1", "-1")


def to_int(v, d=0):
    try:
        return int(float(str(v).split(";")[0]))
    except Exception:
        return d


def line_xz(points):
    a = ll_ring_to_xz(points)
    out = []
    for x, z in a:
        p = [r2(x), r2(z)]
        if not out or out[-1] != p:
            out.append(p)
    return out


def bake_ways(old_roads, old_walks):
    rp = jload(os.path.join(REF, "roads_paths.json"))
    roads, walks = [], []
    st = Counter()
    for w in rp["ways"]:
        hw = w.get("highway") or ""
        kind = w.get("kind")
        pts = line_xz(w.get("points") or [])
        if len(pts) < 2:
            st["dropped_short"] += 1
            continue
        oneway_raw = str(w.get("oneway") or "").lower()
        if oneway_raw == "-1":
            pts = pts[::-1]
        layer = to_int(w.get("layer"), 0)
        bridge = bool(w.get("bridge")) and str(w.get("bridge")).lower() not in ("no", "false")
        tunnel_v = str(w.get("tunnel") or "")
        tunnel = tunnel_v if tunnel_v and tunnel_v.lower() not in ("no", "false") else ""
        wid = w["osm_id"]
        if kind == "road" or hw in ("track", "raceway"):
            old = old_roads.get(wid)
            oneway = oneway_raw in ("yes", "true", "1", "-1") or (w.get("tags") or {}).get("junction") == "roundabout"
            lanes = to_int(w.get("lanes"), 0)
            if lanes <= 0:
                lanes = 1 if (oneway or hw in ("service", "track", "raceway")) else 2
            width = num(w.get("width_m"))
            if not width:
                if hw in ROAD_W:
                    width = ROAD_W[hw].get(min(lanes, 4), 14.0)
                elif hw == "residential":
                    width = 5.2 if oneway else 7.0
                elif hw == "service":
                    width = 4.2 if (w.get("service") in ("parking_aisle", "driveway", "alley", "drive-through")) else 5.2
                elif hw.endswith("_link"):
                    width = 5.5 if lanes <= 1 else 7.5
                elif hw == "unclassified":
                    width = 6.0
                elif hw == "track":
                    width = 3.5
                elif hw == "raceway":
                    width = 4.0
                else:
                    width = 6.0
            e = {"id": wid, "highway": hw, "name": w.get("name") or "", "lanes": lanes, "oneway": bool(oneway),
                 "surface": w.get("surface") or "asphalt", "width_m": r2(width), "points_xz": pts}
            if old:
                for k in ("name", "lanes", "oneway", "surface", "width_m", "alt_name"):
                    if k in old and old[k] not in (None, ""):
                        e[k] = old[k]
                st["roads_old"] += 1
            if w.get("service"):
                e["service"] = w.get("service")
            e.update({"kind": "road" if kind == "road" else hw, "layer": layer, "bridge": bridge, "tunnel": tunnel,
                      "sidewalk": w.get("sidewalk") or "", "maxspeed": w.get("maxspeed") or ""})
            roads.append(e)
        elif kind in ("path", "cycleway") or hw in ("footway", "path", "steps", "cycleway", "pedestrian", "corridor", "bridleway"):
            fw = w.get("footway") or ""
            if hw == "steps":
                wk = "steps"
            elif hw == "cycleway":
                wk = "cycleway"
            elif fw == "sidewalk":
                wk = "sidewalk"
            elif fw == "crossing":
                wk = "crossing"
            elif hw == "path":
                wk = "path"
            elif hw == "pedestrian":
                wk = "pedestrian"
            elif hw == "corridor":
                wk = "corridor"
            else:
                wk = "footway"
            width = num(w.get("width_m"))
            if not width:
                width = {"steps": 3.0, "cycleway": 3.2, "sidewalk": 2.2, "crossing": 2.8, "path": 2.0,
                         "pedestrian": 4.5, "corridor": 2.4}.get(wk, 2.6)
            e = {"id": wid, "highway": hw, "name": w.get("name") or "", "surface": w.get("surface") or "",
                 "width_m": r2(width), "points_xz": pts}
            old = old_walks.get(wid)
            if old:
                for k in ("name", "surface", "width_m", "alt_name"):
                    if k in old and old[k] not in (None, ""):
                        e[k] = old[k]
                st["walks_old"] += 1
            if fw:
                e["footway_type"] = fw
            e.update({"kind": wk, "layer": layer, "bridge": bridge, "tunnel": tunnel})
            walks.append(e)
        else:
            st["skipped_" + hw] += 1
    return roads, walks, st


# --------------------------------------------------------------------------------------------- areas
AREA_CLASS = {
    "landuse=grass": "grass", "amenity=parking": "parking", "natural=scrub": "scrub", "leisure=garden": "garden",
    "leisure=pitch": "pitch", "natural=wood": "wood", "natural=water": "water", "leisure=park": "park",
    "natural=grassland": "grassland", "leisure=playground": "playground", "leisure=track": "track",
    "landuse=farmland": "farmland", "aeroway=apron": "apron", "leisure=golf_course": "golf_course",
    "leisure=nature_reserve": "nature_reserve", "landuse=meadow": "meadow", "aeroway=aerodrome": "aerodrome",
    "landuse=cemetery": "cemetery", "landuse=forest": "wood", "landuse=recreation_ground": "recreation_ground",
    "aeroway=taxiway": "taxiway", "aeroway=runway": "runway", "aeroway=hangar": "hangar_area",
}
PLAZA_KIND = {"grass": "grass", "garden": "garden", "park": "grass", "pitch": "pitch", "water": "water",
              "playground": "plaza", "grassland": "grass", "meadow": "grass", "recreation_ground": "grass"}
WATER_LINE_W = {"river": 30.0, "stream": 2.5, "drain": 1.5, "canal": 6.0, "ditch": 1.2}


def bake_areas(old_plazas):
    g = jload(os.path.join(REF, "green_parking_water.json"))["features"]
    areas, water_lines, aero_lines, extra_trees, new_plazas = [], [], [], [], []
    old_ids = {p["id"] for p in old_plazas}
    st = Counter()
    for f in g:
        cls_raw = f.get("class") or ""
        k, _, v = cls_raw.partition("=")
        geom = f.get("geometry") or []
        rings = [r for r in geom if isinstance(r, list) and r and isinstance(r[0], list)]
        if not rings:
            st["skip_nogeom"] += 1
            continue
        if k == "waterway" or cls_raw in ("natural=tree_row",) or (k == "aeroway" and v in ("taxiway", "runway")) or (cls_raw == "leisure=track" and rings[0][0] != rings[0][-1]):
            for i, r in enumerate(rings):
                pts = line_xz(r)
                if len(pts) < 2:
                    continue
                fid = f["osm_id"] if i == 0 else f'{f["osm_id"]}:{i + 1}'
                if k == "waterway":
                    water_lines.append({"id": fid, "class": v, "name": f.get("name") or "", "width_m": WATER_LINE_W.get(v, 2.0), "points_xz": pts})
                elif cls_raw == "natural=tree_row":
                    ls = LineString(pts)
                    n = max(2, int(ls.length / 7.0))
                    for t in np.linspace(0, ls.length, n):
                        p = ls.interpolate(t)
                        extra_trees.append([r2(p.x), r2(p.y)])
                elif k == "aeroway":
                    w = num((f.get("tags") or {}).get("width")) or (45.0 if v == "runway" else 15.0)
                    aero_lines.append({"id": fid, "class": v, "name": f.get("name") or (f.get("tags") or {}).get("ref") or "", "width_m": w, "points_xz": pts})
                else:
                    water_lines.append({"id": fid, "class": "track_line", "name": f.get("name") or "", "width_m": 6.0, "points_xz": pts})
            continue
        if len(rings[0]) < 3:
            st["skip_point_" + cls_raw] += 1
            continue
        cls = AREA_CLASS.get(cls_raw, v or k)
        polys = rings_to_polygons([ll_ring_to_xz(r) for r in rings])
        for i, p in enumerate(polys):
            rr = poly_to_rings(p)
            if rr is None:
                continue
            outer, holes = rr
            fid = f["osm_id"] if i == 0 else f'{f["osm_id"]}:{i + 1}'
            a = {"id": fid, "class": cls, "class_raw": cls_raw, "name": f.get("name") or "",
                 "area_m2": round(p.area, 1), "center_xz": [r2(p.centroid.x), r2(p.centroid.y)],
                 "polygon_xz": outer, "holes_xz": holes}
            for kk in ("parking", "capacity", "surface", "levels"):
                if f.get(kk) not in (None, ""):
                    a[kk] = f.get(kk)
            areas.append(a)
            st["area_" + cls] += 1
            pk = PLAZA_KIND.get(cls)
            if pk and fid not in old_ids and p.area < 250000:
                new_plazas.append({"id": fid, "name": f.get("name") or "", "kind": pk,
                                   "surface": "water" if pk == "water" else ("grass" if pk in ("grass", "garden", "pitch") else "paving"),
                                   "area_m2": round(p.area, 1), "center_xz": [r2(p.centroid.x), r2(p.centroid.y)],
                                   "polygon_xz": outer, "holes_xz": holes})
    return areas, water_lines, aero_lines, extra_trees, new_plazas, st


# --------------------------------------------------------------------------------------------- main
def main():
    ground = Ground()
    log("ground source:", ground.source)
    old = jload(OLD_PATH)
    old_b = {b["id"]: b for b in old["buildings"]}
    old_r = {r["id"]: r for r in old["roads"]}
    old_w = {w["id"]: w for w in old["walkways"]}
    halls = jload(os.path.join(REF, "residence_halls.json"))["halls"]
    halls_by_id = {h["osm_id"]: h for h in halls}
    ents = []
    ep = os.path.join(REF, "raw", "osm_entrances.json")
    if os.path.exists(ep):
        for el in jload(ep).get("elements", []):
            if el.get("type") == "node":
                x, z = geo.latlon_to_world(el["lat"], el["lon"])
                ents.append((f'node/{el["id"]}', float(x), float(z), (el.get("tags") or {}).get("entrance", "yes")))
    log("entrance nodes:", len(ents))

    buildings, bst = bake_buildings(ground, old_b, halls_by_id, ents)
    log("buildings", len(buildings), dict(bst))
    roads, walks, wst = bake_ways(old_r, old_w)
    log("roads", len(roads), "walkways", len(walks), dict(wst))
    areas, water_lines, aero_lines, extra_trees, new_plazas, ast = bake_areas(old["plazas_and_lawns"])
    log("areas", len(areas), "water_lines", len(water_lines), "aero", len(aero_lines))
    plazas = list(old["plazas_and_lawns"]) + new_plazas
    tr = jload(os.path.join(REF, "trees.json"))["trees"]
    tx, tz = geo.latlon_to_world(np.array([t["lat"] for t in tr]), np.array([t["lon"] for t in tr]))
    trees = [[r2(a), r2(b)] for a, b in zip(tx, tz)] + extra_trees
    log("trees", len(trees))

    xs = [p[0] for b in buildings for p in b["footprint_xz"]] + [p[0] for r in roads for p in r["points_xz"]]
    zs = [p[1] for b in buildings for p in b["footprint_xz"]] + [p[1] for r in roads for p in r["points_xz"]]
    bounds = {"min_x": r2(min(xs)), "max_x": r2(max(xs)), "min_z": r2(min(zs)), "max_z": r2(max(zs))}
    bounds["width_x_m"] = r2(bounds["max_x"] - bounds["min_x"]); bounds["depth_z_m"] = r2(bounds["max_z"] - bounds["min_z"])
    origin = dict(old["origin"])
    origin.update({"datum_navd88_m": geo.datum_elev() if hasattr(geo, "datum_elev") else None,
                   "y_note": "Y = NAVD88 elevation - datum_navd88_m (Y=0 = ground at the Bell Tower plaza)",
                   "ground_source": ground.source,
                   "base_y_rule": "base_y = ground_min_y + clamp(ground_max_y - ground_min_y, 0, 0.6); ground min/max sampled on the footprint at 2 m"})
    halls_in = [b for b in buildings if b["is_residence_hall"]]
    summary = {
        "buildings": len(buildings), "named_buildings": sum(1 for b in buildings if b["name"]),
        "building_entrances": sum(len(b["entrances"]) for b in buildings),
        "courtyard_buildings": sum(1 for b in buildings if b["holes_xz"]),
        "roads": len(roads), "walkways": len(walks), "plazas_and_lawns": len(plazas),
        "areas": len(areas), "trees": len(trees), "water_lines": len(water_lines), "aeroway_lines": len(aero_lines),
        "residence_hall_buildings": len(halls_in),
        "residence_groups": sorted({b["residence_group"] for b in halls_in}),
        "styles": dict(Counter(b["style"] for b in buildings)),
        "height_sources": dict(Counter(b["height_source"] for b in buildings)),
    }
    data = {
        "version": 2, "generator": "tools/map/bake_osm.py",
        "attribution": "Map data (c) OpenStreetMap contributors, ODbL 1.0. Elevation: USGS 3DEP 1 m LiDAR (public domain).",
        "origin": origin, "bounds_m": bounds, "summary_counts": summary,
        "buildings": buildings, "roads": roads, "walkways": walks, "plazas_and_lawns": plazas,
        "areas": areas, "trees": trees, "water_lines": water_lines, "aeroway_lines": aero_lines,
    }
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    tmp = OUT_PATH + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, separators=(",", ":"))
    os.replace(tmp, OUT_PATH)
    log("wrote", OUT_PATH, f"{os.path.getsize(OUT_PATH) / 1e6:.1f} MB")
    log("summary", json.dumps({k: v for k, v in summary.items()}, ensure_ascii=False))


if __name__ == "__main__":
    main()
