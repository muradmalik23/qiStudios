#!/usr/bin/env python3
"""Bake gameplay points of interest -> data/purdue/poi.json.

Inputs : data/purdue/campus_osm.json (run tools/map/bake_osm.py first),
         .tools/purdue_ref/dining_rest_stops.json, data/purdue/terrain_h2m.bin (via bake_osm.Ground).
Output : data/purdue/poi.json  (schema documented in docs/pve/map/POI.md)

World frame (identical to the rest of the repo, see tools/map/geo.py):
    x = (lon + 86.9140682) * 84740.0827        (+X east)
    z = -(lat - 40.4272802) * 111132.0         (+Z south, -Z north)
    y = terrain height in metres relative to the Bell Tower plaza datum (189.8946 m NAVD88)
Every y value here is sampled from the same 2 m heightfield TerrainData.height_at() uses, so it
matches OsmCampusLoader.get_ground_height(Vector2(x, z)) at runtime to within float error.
"""
from __future__ import annotations

import json
import math
import os
import re
import sys
import time

import numpy as np
from shapely.geometry import LineString, Point, Polygon
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402
from bake_osm import Ground  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CAMPUS = os.path.join(ROOT, "data", "purdue", "campus_osm.json")
DINING = os.path.join(ROOT, ".tools", "purdue_ref", "dining_rest_stops.json")
OUT = os.path.join(ROOT, "data", "purdue", "poi.json")
LOG = os.path.join(ROOT, "build", "logs", "map", "bake_poi.log")

_log_lines: list[str] = []


def log(*a):
    s = " ".join(str(x) for x in a)
    print(s)
    _log_lines.append(s)


def jload(p):
    with open(p, encoding="utf-8-sig") as f:
        return json.load(f)


def r2(v):
    return round(float(v), 2)


def slug(s: str) -> str:
    s = s.lower().replace("&", " and ").replace("'", "")
    s = re.sub(r"[^a-z0-9]+", "_", s).strip("_")
    return s or "poi"


# ----------------------------------------------------------------------------------- authored data

# Builder-confirmed anchors (MAP lead relays from landmarks-b, 2026-12-07).
PMU_IDS = {"way/117146490", "way/117146483"}
PMU_ENTRANCE = (199.2, -1.09, 239.4)
PMU_APPROACH = (196.37, -1.24, 239.4)       # outside the west doors, on the ground
ARMSTRONG_ENTRANCE = (-30.6, 2.15, -430.2)  # north doors
ARMSTRONG_STATUE = (-25.5, 3.2, -433.0)

# (id, name, lat, lon, building ref (osm id / short_code / None), height override m, kind)
LANDMARKS = [
    ("bell_tower", "Purdue Bell Tower", 40.427287, -86.914068, "BELL", 48.8, "monument"),
    ("engineering_fountain", "Engineering Fountain", 40.428643, -86.913792, None, 11.6, "fountain"),
    ("loeb_fountain", "Loeb Fountain", 40.425009, -86.915840, None, 1.0, "fountain"),
    ("john_purdue_statue", "John Purdue Memorial Fountain & Statue", 40.425129, -86.914651, None, 3.0, "statue"),
    ("de_bedout_plaza", "De Bedout Fountain / Plaza", 40.426508, -86.910949, None, 2.0, "fountain"),
    ("unfinished_p", "Unfinished Block P", 40.425692, -86.913129, None, 2.5, "statue"),
    ("purdue_mall", "Purdue Mall", 40.428723, -86.913667, None, None, "open_space"),
    ("memorial_mall", "Memorial Mall", 40.425064, -86.914327, None, None, "open_space"),
    ("hovde_hall", "Hovde Hall of Administration", 40.428242, -86.914424, "way/75498146", None, "building"),
    ("pmu", "Purdue Memorial Union", 40.424870, -86.911196, "way/117146490", None, "building"),
    ("ross_ade", "Ross-Ade Stadium", 40.434652, -86.918454, "way/1122575972", None, "stadium"),
    ("mackey_arena", "Mackey Arena", 40.433334, -86.916131, "MACK", None, "arena"),
    ("lambert_fieldhouse", "Lambert Fieldhouse", 40.432171, -86.915907, "LAMB", None, "building"),
    ("football_performance_complex", "Football Performance Complex", 40.435493, -86.916707, None, None, "building"),
    ("elliott_hall", "Elliott Hall of Music", 40.427869, -86.914989, "way/74151922", None, "building"),
    ("armstrong_hall", "Neil Armstrong Hall of Engineering", 40.430917, -86.915243, "way/117146481", None, "building"),
    ("armstrong_statue", "Neil Armstrong statue", None, None, None, 3.0, "statue"),
    ("lawson_hall", "Lawson Computer Science Building", 40.427676, -86.916951, "LWSN", None, "building"),
    ("wetherill_lab", "Wetherill Laboratory of Chemistry", 40.426451, -86.913093, "WTHR", None, "building"),
    ("stewart_center", "Stewart Center", 40.425092, -86.912702, "STEW", None, "building"),
    ("krannert", "Krannert Building (Daniels School of Business)", 40.423671, -86.910882, "KRAN", None, "building"),
    ("hicks_library", "Hicks Undergraduate Library", 40.424532, -86.912664, "HIKS", None, "building"),
    ("walc", "Wilmeth Active Learning Center", 40.427324, -86.913252, "WALC", None, "building"),
    ("university_hall", "University Hall", 40.425278, -86.915197, "UNIV", None, "building"),
    ("corec", "France A. Cordova Recreational Sports Center (CoRec)", 40.428476, -86.922489, "CREC", None, "building"),
    ("dlr", "Hall for Discovery and Learning Research", 40.421247, -86.922420, "way/283274992", None, "building"),
    ("wade_utility_plant", "Walter W. Wade Utility Plant", 40.417111, -86.912459, None, None, "building"),
    ("airport_terminal", "Purdue Airport (KLAF) terminal", 40.416259, -86.930974, None, None, "building"),
]

# Rest Stops team ids already used by gameplay/match/SectorDefs.gd REST_STOP_POINTS.
REST_STOP_IDS = [
    (r"^ford$", "ford"), (r"^wiley$", "wiley"), (r"^earhart$", "earhart"), (r"^hillenbrand$", "hillenbrand"),
    (r"^windsor$", "windsor"), (r"pete.?s za", "petes_za"), (r"1bowl", "onebowl"), (r"chick-?fil-?a", "chickfila"),
    (r"lawson on-the-go", "on_the_go"),
]

# Sectors S1..S7: ids/names/centres from gameplay/match/SectorDefs.gd (Match owns gameplay; its static
# polygons tile the campus along real streets). Map extends S5 so that EVERY residence hall falls in a
# sector: west edge -1260 -> -1420 (3rd and West, x~-1332) and south edge 360 -> 460 (Aspire, z~387).
SECTORS = [
    ("S1", "Engineering Mall", (30.0, -260.0),
     [[-225, -470], [330, -470], [330, 20], [120, 20], [120, -60], [85, -60], [85, -130], [-225, -130]]),
    ("S2", "Academic Core", (0.0, 10.0),
     [[-300, -95], [-225, -95], [-225, -130], [85, -130], [85, -60], [120, -60], [120, 20], [170, 20],
      [170, 560], [-300, 560]]),
    ("S3", "The Union & State St", (420.0, 380.0),
     [[170, 20], [330, 20], [330, -150], [800, -150], [800, 750], [170, 750]]),
    ("S4", "North Res Halls", (-470.0, -380.0),
     [[-225, -650], [-225, -95], [-800, -95], [-800, -430], [-660, -430], [-660, -650]]),
    ("S5", "Southwest Res Halls", (-960.0, 140.0),
     [[-1420, -95], [-700, -95], [-700, 460], [-1420, 460]]),
    ("S6", "Athletics District", (-300.0, -780.0),
     [[150, -470], [-225, -470], [-225, -650], [-660, -650], [-660, -430], [-820, -430], [-820, -1000],
      [150, -1000]]),
    ("S7", "West Quad", (-500.0, 100.0),
     [[-700, -95], [-300, -95], [-300, 360], [-700, 360]]),
]

SPAWN_CANDIDATES = [(0.0, 10.0), (0.0, 12.0), (0.0, 15.0), (0.0, -12.0), (8.0, 10.0)]


# ----------------------------------------------------------------------------------------- helpers

class Campus:
    def __init__(self, data):
        self.d = data
        self.blds = data["buildings"]
        self.by_id = {b["id"]: b for b in self.blds}
        self.by_code = {}
        for b in self.blds:
            if b.get("short_code"):
                self.by_code.setdefault(b["short_code"], b)
        self.polys = []
        for b in self.blds:
            fp = b.get("footprint_xz") or []
            if len(fp) < 3:
                self.polys.append(None)
                continue
            try:
                p = Polygon(fp, [h for h in (b.get("holes_xz") or []) if len(h) >= 3])
                if not p.is_valid:
                    p = p.buffer(0)
            except Exception:
                p = None
            self.polys.append(p)
        self.valid = [(i, p) for i, p in enumerate(self.polys) if p is not None and not p.is_empty]
        self.tree = STRtree([p for _, p in self.valid])
        lines = []
        for w in data.get("walkways", []) + data.get("roads", []):
            pts = w.get("points_xz") or []
            if len(pts) >= 2:
                lines.append(LineString(pts))
        self.walk_tree = STRtree(lines)
        self.walk_lines = lines

    def ref(self, r):
        if r is None:
            return None
        return self.by_id.get(r) or self.by_code.get(r)

    def building_at(self, x, z, snap_m: float = 0.0):
        pt = Point(x, z)
        for k in self.tree.query(pt):
            i, p = self.valid[int(k)]
            if p.contains(pt):
                return self.blds[i], p
        if snap_m > 0.0:
            k = self.tree.nearest(pt)
            if k is not None:
                i, p = self.valid[int(k)]
                if p.distance(pt) <= snap_m:
                    return self.blds[i], p
        return None, None

    def poly_of(self, b):
        try:
            return self.polys[self.blds.index(b)]
        except ValueError:
            return None

    def nearest_path_point(self, x, z):
        pt = Point(x, z)
        k = self.walk_tree.nearest(pt)
        if k is None:
            return None
        ln = self.walk_lines[int(k)]
        q = ln.interpolate(ln.project(pt))
        return q.x, q.y


def door_for(campus: Campus, b, poly, from_xz):
    """Outside-the-door point for building b: nearest OSM entrance (pushed 1.5 m out along its normal),
    else the footprint boundary point nearest the closest walkway/road, pushed 1.5 m outward."""
    ents = b.get("entrances") or []
    fx, fz = from_xz
    if ents:
        def score(e):
            px, pz = e["pos_xz"]
            main = 0.0 if str(e.get("type", "")) in ("main", "yes") else 25.0
            return math.hypot(px - fx, pz - fz) + main
        e = min(ents, key=score)
        nx, nz = e.get("normal_xz") or (0.0, 0.0)
        return (e["pos_xz"][0] + nx * 1.5, e["pos_xz"][1] + nz * 1.5), "osm_entrance:" + str(e.get("id"))
    if poly is None:
        return (fx, fz), "point"
    c = poly.centroid
    target = campus.nearest_path_point(fx, fz) or (fx, fz)
    ring = poly.exterior if poly.geom_type == "Polygon" else max(poly.geoms, key=lambda g: g.area).exterior
    q = ring.interpolate(ring.project(Point(target)))
    dx, dz = q.x - c.x, q.y - c.y
    n = math.hypot(dx, dz) or 1.0
    ox, oz = q.x + dx / n * 1.5, q.y + dz / n * 1.5
    # make sure the pushed point is really outside
    for _ in range(6):
        if not poly.contains(Point(ox, oz)):
            break
        ox += dx / n * 1.5
        oz += dz / n * 1.5
    return (ox, oz), "footprint_edge_nearest_path"


def point_in_poly(x, z, poly):
    inside = False
    n = len(poly)
    j = n - 1
    for i in range(n):
        xi, zi = poly[i]
        xj, zj = poly[j]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi + 1e-12) + xi:
            inside = not inside
        j = i
    return inside


def sector_of(x, z):
    for sid, _n, _c, poly in SECTORS:
        if point_in_poly(x, z, poly):
            return sid
    return None


# -------------------------------------------------------------------------------------------- main

def main():
    t0 = time.time()
    ground = Ground()
    gy = lambda x, z: r2(float(ground.sample([x], [z])[0]))  # noqa: E731
    data = jload(CAMPUS)
    campus = Campus(data)
    log(f"campus_osm: {len(campus.blds)} buildings; ground source: {ground.source}")

    # ---------------- spawn
    spawn = None
    for sx, sz in SPAWN_CANDIDATES:
        b, _ = campus.building_at(sx, sz)
        if b is None:
            spawn = (sx, sz)
            break
    assert spawn is not None, "no free spawn point at the Bell Tower plaza"
    spawn_pos = [spawn[0], gy(*spawn), spawn[1]]
    log("spawn", spawn_pos)

    # ---------------- landmarks
    landmarks = []
    for lid, name, lat, lon, ref, h, kind in LANDMARKS:
        if lid == "armstrong_statue":
            x, z = ARMSTRONG_STATUE[0], ARMSTRONG_STATUE[2]
        else:
            xx, zz = geo.latlon_to_world(lat, lon)
            x, z = float(xx), float(zz)
        b = campus.ref(ref)
        if b is None and kind in ("building", "stadium", "arena"):
            b, _ = campus.building_at(x, z)
        entry = {"id": lid, "name": name, "kind": kind, "pos": [r2(x), gy(x, z), r2(z)]}
        if b is not None:
            cx, cz = b["center_xz"]
            entry.update({
                "building_id": b["id"], "building_name": b.get("name") or "",
                "footprint_center": [r2(cx), r2(b.get("base_y", gy(cx, cz))), r2(cz)],
                "base_y": r2(b.get("base_y", 0.0)),
                "height": r2(h if h is not None else b.get("height_m", 0.0)),
            })
        else:
            entry.update({"footprint_center": [r2(x), gy(x, z), r2(z)], "height": r2(h or 0.0)})
            if kind in ("building", "stadium", "arena"):
                entry["note"] = "no OSM building footprint matched; pos is the OSM centroid"
        if lid == "pmu":
            entry["entrance"] = list(PMU_ENTRANCE)
            entry["approach"] = list(PMU_APPROACH)
            entry["entrance_facing"] = [-1.0, 0.0, 0.0]
        elif lid == "armstrong_hall":
            entry["entrance"] = list(ARMSTRONG_ENTRANCE)
            entry["entrance_facing"] = [0.0, 0.0, -1.0]
        entry["sector"] = sector_of(entry["pos"][0], entry["pos"][2])
        landmarks.append(entry)
    log(f"landmarks: {len(landmarks)}  unmatched buildings: "
        f"{[l['id'] for l in landmarks if 'note' in l]}")

    # ---------------- dining / rest stops
    dining = []
    seen = set()
    for s in jload(DINING)["stops"]:
        name = s.get("name") or "(unnamed)"
        t = str(s.get("type", ""))
        typ = "court" if t == "dining_court" else ("offcampus" if t.startswith("offcampus") else "retail")
        if s.get("lat") is None:
            continue
        xx, zz = geo.latlon_to_world(s["lat"], s["lon"])
        x, z = float(xx), float(zz)
        # campus outlets whose HFS coordinate falls just outside the OSM footprint snap to it (<=30 m)
        b, poly = campus.building_at(x, z, 0.0 if typ == "offcampus" else 30.0)
        base = slug(name)
        sid = base
        if sid in seen and b is not None:
            sid = f"{base}_{slug(b.get('short_code') or b.get('name') or '')[:12]}"
        k = 2
        while sid in seen:
            sid = f"{base}_{k}"
            k += 1
        seen.add(sid)
        e = {"id": sid, "name": name, "type": typ, "source_type": t,
             "operator": s.get("operator"), "building": s.get("building"),
             "pos": [r2(x), gy(x, z), r2(z)], "stations": list(s.get("stations_dec2026") or [])}
        if s.get("zone"):
            e["zone"] = s["zone"]
        if b is not None:
            e["building_id"] = b["id"]
            e["building_osm_name"] = b.get("name") or ""
            e["pos"][1] = r2(b.get("base_y", e["pos"][1]))
            if b["id"] in PMU_IDS:
                e["door_pos"] = list(PMU_APPROACH)
                e["entrance"] = list(PMU_ENTRANCE)
                e["door_source"] = "landmarks-b PmuBuilder entrance_world_pos"
            else:
                (dx, dz), src = door_for(campus, b, poly, (x, z))
                e["door_pos"] = [r2(dx), gy(dx, dz), r2(dz)]
                e["door_source"] = src
        else:
            e["door_pos"] = list(e["pos"])
            e["door_source"] = "point_not_in_building"
        for rx, rid in REST_STOP_IDS:
            if re.search(rx, name.lower()):
                e["rest_stop_id"] = rid
                break
        if e.get("rest_stop_id") is None and name.lower().startswith("starbucks") and typ != "offcampus":
            if b is not None and b["id"] in PMU_IDS:
                e["rest_stop_id"] = "starbucks_pmu"
            elif b is not None and b.get("short_code") in ("WALC", "MSEE"):
                # SectorDefs REST_STOP_POINTS starbucks_walc = (144, -214) = the MSEE Starbucks
                e["rest_stop_id"] = "starbucks_walc"
        e["sector"] = sector_of(e["pos"][0], e["pos"][2])
        dining.append(e)
    courts = [d["name"] for d in dining if d["type"] == "court"]
    log(f"dining: {len(dining)} (courts {courts}; retail {sum(d['type'] == 'retail' for d in dining)}; "
        f"offcampus {sum(d['type'] == 'offcampus' for d in dining)})")

    # ---------------- residence halls
    halls = []
    groups: dict[str, list] = {}
    used_ids = set()
    for b in campus.blds:
        if not b.get("is_residence_hall"):
            continue
        poly = campus.poly_of(b)
        cx, cz = b["center_xz"]
        (ex, ez), src = door_for(campus, b, poly, (cx, cz))
        num = re.sub(r"\D", "", str(b["id"]))
        hid = (b.get("short_code") or "").lower() or f"{slug(b.get('name') or 'hall')}_{num}"
        if hid in used_ids:
            hid = f"{hid}_{num}"
        used_ids.add(hid)
        h = {"id": hid, "name": b.get("name") or "", "group": b.get("residence_group") or "",
             "kind": b.get("residence_kind") or "", "building_id": b["id"],
             "center": [r2(cx), r2(b.get("base_y", 0.0)), r2(cz)], "pos": [r2(cx), r2(b.get("base_y", 0.0)), r2(cz)],
             "entrance": [r2(ex), gy(ex, ez), r2(ez)], "entrance_source": src,
             "levels": b.get("levels"), "height_m": r2(b.get("height_m", 0.0)), "style": b.get("style"),
             "area_m2": r2(b.get("area_m2", 0.0)), "sector": sector_of(cx, cz)}
        halls.append(h)
        groups.setdefault(h["group"], []).append(h)
    res_groups = []
    for g, hs in sorted(groups.items()):
        a = sum(max(x["area_m2"], 1.0) for x in hs)
        gx = sum(x["center"][0] * max(x["area_m2"], 1.0) for x in hs) / a
        gz = sum(x["center"][2] * max(x["area_m2"], 1.0) for x in hs) / a
        res_groups.append({"group": g, "count": len(hs), "center": [r2(gx), gy(gx, gz), r2(gz)],
                           "hall_ids": [x["id"] for x in hs],
                           "sectors": sorted({x["sector"] or "-" for x in hs})})
    no_sector = [h["name"] for h in halls if h["sector"] is None]
    log(f"residence halls: {len(halls)} buildings in {len(res_groups)} groups; outside every sector: {no_sector}")

    # ---------------- sectors
    sectors = []
    for sid, name, (cx, cz), poly in SECTORS:
        if not point_in_poly(cx, cz, poly):
            c = Polygon(poly).representative_point()
            cx, cz = c.x, c.y
        rad = max(math.hypot(px - cx, pz - cz) for px, pz in poly)
        P = Polygon(poly)
        sectors.append({
            "id": sid, "name": name,
            "polygon": [[float(px), float(pz)] for px, pz in poly],
            "polygon_xz": [[float(px), float(pz)] for px, pz in poly],
            "center": [r2(cx), gy(cx, cz), r2(cz)], "radius": r2(rad), "area_m2": round(P.area),
            "residence_groups": sorted({h["group"] for h in halls if h["sector"] == sid}),
            "dining_ids": [d["id"] for d in dining if d["sector"] == sid and d["type"] != "offcampus"],
            "landmark_ids": [l["id"] for l in landmarks if l["sector"] == sid],
            "building_count": sum(1 for b in campus.blds if point_in_poly(b["center_xz"][0], b["center_xz"][1], poly)),
        })
    # overlap sanity
    for i in range(len(SECTORS)):
        for j in range(i + 1, len(SECTORS)):
            ov = Polygon(SECTORS[i][3]).intersection(Polygon(SECTORS[j][3])).area
            if ov > 1.0:
                log(f"WARNING sector overlap {SECTORS[i][0]}/{SECTORS[j][0]} = {ov:.0f} m2")

    # ---------------- flat pois (Match reads {id,kind,x,z})
    pois = [{"id": "spawn", "kind": "spawn", "x": spawn_pos[0], "y": spawn_pos[1], "z": spawn_pos[2]}]
    for l in landmarks:
        pois.append({"id": l["id"], "kind": "landmark", "x": l["pos"][0], "y": l["pos"][1], "z": l["pos"][2],
                     "name": l["name"]})
    for d in dining:
        if d["type"] == "offcampus":
            continue
        dp = d.get("door_pos") or d["pos"]
        pois.append({"id": d["id"], "kind": "dining_court" if d["type"] == "court" else "dining_retail",
                     "x": dp[0], "y": dp[1], "z": dp[2], "name": d["name"]})
    for g in res_groups:
        pois.append({"id": "res_" + slug(g["group"]), "kind": "residence_hall", "x": g["center"][0],
                     "y": g["center"][1], "z": g["center"][2], "name": g["group"]})

    sx = [p[0] for _, _, _, poly in SECTORS for p in poly]
    sz = [p[1] for _, _, _, poly in SECTORS for p in poly]
    out = {
        "version": 1,
        "generator": "tools/map/bake_poi.py",
        "attribution": "Geometry (c) OpenStreetMap contributors (ODbL 1.0); dining from Purdue HFS + OSM; "
                       "terrain USGS 3DEP 1 m LiDAR",
        "transform": {
            "origin": "Purdue Bell Tower",
            "origin_lat": geo.LAT0, "origin_lon": geo.LON0,
            "m_per_deg_lon": geo.M_PER_DEG_LON, "m_per_deg_lat": geo.M_PER_DEG_LAT,
            "x": "x = (lon - origin_lon) * m_per_deg_lon   (+X east)",
            "z": "z = -(lat - origin_lat) * m_per_deg_lat  (+Z south, -Z north)",
            "y": "y = elevation_NAVD88_m - datum_navd88_m (terrain at the Bell Tower plaza = ~0)",
            "datum_navd88_m": data.get("origin", {}).get("datum_navd88_m", 189.8946),
            "y_source": ground.source + " == TerrainData.height_at == OsmCampusLoader.get_ground_height",
            "units": "metres; Godot forward is -Z, so yaw_deg 0 faces north",
        },
        "bounds_m": {"min_x": min(sx), "max_x": max(sx), "min_z": min(sz), "max_z": max(sz),
                     "note": "union of sector polygons (playable gameplay area); the baked world is larger"},
        "spawn": {"pos": spawn_pos, "yaw_deg": 0.0, "name": "Bell Tower plaza"},
        "spawn_plaza": {"pos": spawn_pos, "yaw": 0.0, "yaw_deg": 0.0, "name": "Bell Tower plaza"},
        "sectors": sectors,
        "landmarks": landmarks,
        "dining": dining,
        "residence_halls": halls,
        "residence_groups": res_groups,
        "pois": pois,
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    log(f"wrote {OUT} ({os.path.getsize(OUT) / 1024:.0f} KB) in {time.time() - t0:.1f}s")
    for s in sectors:
        log(f"  {s['id']} {s['name']:<22} center={s['center']} r={s['radius']} bldgs={s['building_count']} "
            f"res={s['residence_groups']}")
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    with open(LOG, "w", encoding="utf-8") as f:
        f.write("\n".join(_log_lines) + "\n")


if __name__ == "__main__":
    main()
