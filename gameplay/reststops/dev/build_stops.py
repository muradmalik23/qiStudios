# -*- coding: utf-8 -*-
"""Builds data/reststops/stops.json from stops_content.py + world/osm/purdue_osm_1to1.json + data/reststops/perks.json.

  python gameplay/reststops/dev/build_stops.py          # writes stops.json + prints placement table
  python gameplay/reststops/dev/build_stops.py --check  # validate existing stops.json only

Placement: POI world xz = ((lon + 86.9140682) * 84740.0827, -(lat - 40.4272802) * 111132.0).
Candidates = the building's OSM entrances (pos_xz, outward normal_xz); if it has none, points along footprint edges
(edge midpoints, long edges sampled every ~10 m) with outward normal. Score = distance to POI + penalties for a
blocked 14 m patio strip (other buildings in front) + bonus when facing a road/walkway; candidates within 12 m of an
already placed stop are rejected. facing_deg = degrees(atan2(normal.x, normal.z)) so local +Z points outward.
Buildings missing from the OSM file (outside x >= -992) keep the POI and face the nearest (extrapolated) road.
"""
import json, math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
import stops_content as SC  # noqa: E402

# The world renders buildings/roads from data/purdue/campus_osm.json (full 8x6.5 km bake, same Bell Tower origin);
# the legacy 456-building core file is only a fallback.
OSM_PATH = os.path.join(ROOT, "data", "purdue", "campus_osm.json")
LEGACY_OSM_PATH = os.path.join(ROOT, "world", "osm", "purdue_osm_1to1.json")
if not os.path.exists(OSM_PATH):
    OSM_PATH = LEGACY_OSM_PATH
PERKS_PATH = os.path.join(ROOT, "data", "reststops", "perks.json")
OUT_PATH = os.path.join(ROOT, "data", "reststops", "stops.json")

LON0, LAT0, KX, KZ = -86.9140682, 40.4272802, 84740.0827, 111132.0
MIN_SEP = 12.0
PATIO = 14.0

HEAL_STYLES = {"instant", "fast", "hot", "slow_shield", "group", "slices", "cleanse"}
KINDS = {"dining_court", "brand", "hfs_retail", "food_hall", "cafe"}
STYLES = {"ford", "wiley", "earhart", "hillenbrand", "windsor", "chickfila", "starbucks", "panera", "qdoba", "aubonpain",
          "on_the_go", "petes_za", "onebowl", "sushi_boss", "burrow", "famous_franks", "scoops", "harrison_grill",
          "pmu_food_hall", "jerseymikes", "saxbys"}
STOCK_IDS = {"med_kit", "dining_dollar", "ammo_primary", "ammo_secondary", "ammo_heavy", "ammo_all", "armor_refill",
             "jetpack_tray", "sauce_cooler", "waffle_fry_grenade", "pizza_box", "textbook_grenade", "bluelight_emp_charge",
             "detour_wall", "pete_bot_drone", "mod_reroll"}
WEAPON_IDS = {"zucrow_carbine", "coil_nailer_2k1", "cryo_scatter_12", "tesla_arc_rifle", "slide_rule_sidearm",
              "grade_curve_revolver", "train_whistle_cannon", "lorentz_railgun", "tailgate_grill_flamethrower",
              "drum_mortar", "boilermaker_sledge", "unfinished_p_boomerang"}
DISCOUNT_TAGS = {"weapon", "primary", "secondary", "heavy", "melee", "gadget", "grenade", "consumable", "medical",
                 "ammo", "heavy_ammo", "armor", "equipment", "mod", "service", "upgrade", "travel"}
SECTORS = {"S1", "S2", "S3", "S4", "S5", "S6", "S7"}
REQUIRED = ["id", "display_name", "short_name", "kind", "sector", "lat", "lon", "building", "entrance_xz", "facing_deg",
            "heal", "perk_id", "perk", "shop", "closed_sundays", "queue_sec", "mobile_order_bb", "signage", "menu_board",
            "barks", "source"]


def to_xz(lat, lon):
    return ((lon - LON0) * KX, -(lat - LAT0) * KZ)


def to_latlon(x, z):
    return (LAT0 - z / KZ, LON0 + x / KX)


def pip(p, poly):
    x, z = p
    inside = False
    n = len(poly)
    for i in range(n):
        x1, z1 = poly[i]
        x2, z2 = poly[(i + 1) % n]
        if (z1 > z) != (z2 > z):
            if x < x1 + (z - z1) * (x2 - x1) / (z2 - z1):
                inside = not inside
    return inside


def seg_closest(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    L = dx * dx + dz * dz
    t = 0.0 if L == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / L))
    q = (a[0] + t * dx, a[1] + t * dz)
    return math.hypot(p[0] - q[0], p[1] - q[1]), q


def norm(v):
    L = math.hypot(v[0], v[1]) or 1.0
    return (v[0] / L, v[1] / L)


def facing(n):
    return round(math.degrees(math.atan2(n[0], n[1])), 1)


class World:
    def __init__(self, osm):
        self.osm = osm
        self.by_name = {b["name"]: b for b in osm["buildings"] if b.get("name")}
        self.blds = [b for b in osm["buildings"] if b.get("footprint_xz")]
        self.paths = []  # list of polylines (roads + walkways)
        self.path_boxes = []
        for key in ("roads", "walkways"):
            for r in osm.get(key, []):
                pts = r.get("points_xz") or []
                if len(pts) >= 2:
                    self.paths.append(pts)
                    xs = [q[0] for q in pts]
                    zs = [q[1] for q in pts]
                    self.path_boxes.append((min(xs), max(xs), min(zs), max(zs)))
        self.bound_min_x = osm["bounds_m"]["min_x"]

    def path_dist(self, p):
        best = 1e9
        for pts, bx in zip(self.paths, self.path_boxes):
            if p[0] < bx[0] - 60 or p[0] > bx[1] + 60 or p[1] < bx[2] - 60 or p[1] > bx[3] + 60:
                continue
            for i in range(len(pts) - 1):
                d, _ = seg_closest(p, pts[i], pts[i + 1])
                if d < best:
                    best = d
        return best

    # Front zone of a storefront in local coords: x = lateral (-10..10), z = depth out of the facade (0.5..14).
    FRONT_DEPTHS = (0.5, 2.0, 5.0, 8.0, 11.0, 14.0)
    FRONT_LATS = (-10.0, -6.0, -2.0, 2.0, 6.0, 10.0)

    @staticmethod
    def _local(pos, n, lat, d):
        return (pos[0] + n[0] * d - n[1] * lat, pos[1] + n[1] * d + n[0] * lat)

    def blocked_fraction(self, pos, n, own):
        hits = 0
        samples = 0
        for d in self.FRONT_DEPTHS:
            for lat in self.FRONT_LATS:
                q = self._local(pos, n, lat, d)
                samples += 1
                for b in self.blds:
                    if b is own:
                        if pip(q, b["footprint_xz"]):
                            hits += 1
                            break
                        continue
                    c = b["center_xz"]
                    if abs(c[0] - q[0]) > 150 or abs(c[1] - q[1]) > 150:
                        continue
                    if pip(q, b["footprint_xz"]):
                        hits += 1
                        break
        return hits / samples

    def own_intrusion(self, pos, n, own):
        """True if the stop's own building footprint enters the front zone (|x|<=10, 0.5<=z<=14):
        inside corners / angled wings would bury half the storefront."""
        poly = own["footprint_xz"]
        for d in self.FRONT_DEPTHS:
            for lat in self.FRONT_LATS:
                if pip(self._local(pos, n, lat, d), poly):
                    return True
        return False

    def candidates(self, b, edges_only=False):
        poly = b["footprint_xz"]
        out = []
        ents = b.get("entrances") or []
        if ents and not edges_only:
            for e in ents:
                out.append({"pos": tuple(e["pos_xz"]), "n": norm(e["normal_xz"]), "src": "entrance:" + str(e.get("id")),
                            "type": e.get("type", "yes")})
            return out
        n = len(poly)
        for i in range(n):
            a, c = poly[i], poly[(i + 1) % n]
            L = math.hypot(c[0] - a[0], c[1] - a[1])
            if L < 4.0:
                continue
            nn = norm((c[1] - a[1], -(c[0] - a[0])))
            mid = ((a[0] + c[0]) / 2, (a[1] + c[1]) / 2)
            if pip((mid[0] + nn[0] * 0.8, mid[1] + nn[1] * 0.8), poly):
                nn = (-nn[0], -nn[1])
            k = max(1, int(L // 10.0))
            for j in range(k):
                t = (j + 0.5) / k
                p = (a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t)
                out.append({"pos": p, "n": nn, "src": "edge%d" % i, "type": "edge"})
        return out

    def nearest_road_dir(self, p):
        """Direction from p to the nearest road point; roads clipped at the west bound are extrapolated westward."""
        best = (1e9, None)
        for r in self.osm.get("roads", []):
            pts = [tuple(q) for q in r.get("points_xz") or []]
            if len(pts) < 2:
                continue
            ext = list(pts)
            for end, prev in ((0, 1), (-1, -2)):
                if abs(pts[end][0] - self.bound_min_x) < 30.0:
                    dvec = norm((pts[end][0] - pts[prev][0], pts[end][1] - pts[prev][1]))
                    far = (pts[end][0] + dvec[0] * 500.0, pts[end][1] + dvec[1] * 500.0)
                    if end == 0:
                        ext.insert(0, far)
                    else:
                        ext.append(far)
            for i in range(len(ext) - 1):
                d, q = seg_closest(p, ext[i], ext[i + 1])
                if d < best[0]:
                    best = (d, q, r.get("name") or r.get("highway"))
        if best[1] is None:
            return None, None, None
        return norm((best[1][0] - p[0], best[1][1] - p[1])), best[0], best[2]


def place_all(world, stops):
    placed = {}
    order = list(SC.PLACEMENT_ORDER) + [s["id"] for s in stops if s["id"] not in SC.PLACEMENT_ORDER]
    by_id = {s["id"]: s for s in stops}
    report = {}
    for sid in order:
        s = by_id[sid]
        bname = s.get("osm_building")
        b = world.by_name.get(bname) if bname else None
        # POI
        if s.get("lat") is None:
            if b is None:
                raise SystemExit("stop %s has no lat/lon and no OSM building" % sid)
            if s.get("poi_from") == "building_sw_corner":
                poly = b["footprint_xz"]
                poi = min(poly, key=lambda q: q[0] - q[1])  # min x, max z  => SW
            else:
                poi = tuple(b["center_xz"])
            lat, lon = to_latlon(poi[0], poi[1])
            s["lat"], s["lon"] = round(lat, 7), round(lon, 7)
            s["coord_source_note"] = "lat/lon derived from OSM building footprint (%s)" % s.get("poi_from")
        poi = to_xz(s["lat"], s["lon"])
        if b is None:
            dvec, dist, rname = world.nearest_road_dir(poi)
            fdeg = facing(dvec) if dvec is not None else float(s.get("fallback_facing_deg", 0.0))
            s["entrance_xz"] = [round(poi[0], 2), round(poi[1], 2)]
            s["facing_deg"] = fdeg
            s["placement"] = {"building_found": False, "method": "poi_latlon_outside_osm_bounds",
                              "facing_toward_road": rname, "road_dist_m": round(dist, 1) if dist else None,
                              "note": "Building not in world/osm/purdue_osm_1to1.json (x < %.0f). Entrance = POI; facing = toward nearest (extrapolated) road. Verify once map bounds are extended." % world.bound_min_x}
            placed[sid] = poi
            report[sid] = (poi, fdeg, False, "poi->road %s %.0fm" % (rname, dist or -1))
            continue
        cands = world.candidates(b)

        def score_all(cs):
            out = []
            for c in cs:
                d = math.hypot(c["pos"][0] - poi[0], c["pos"][1] - poi[1])
                front = (c["pos"][0] + c["n"][0] * 8.0, c["pos"][1] + c["n"][1] * 8.0)
                blocked = world.blocked_fraction(c["pos"], c["n"], b)
                pd = world.path_dist(front)
                score = d + 60.0 * blocked + (0.0 if pd < 15.0 else 8.0)
                if s.get("prefer_entrance_type") and c["type"] == s["prefer_entrance_type"]:
                    score -= 40.0
                conflict = min([math.hypot(c["pos"][0] - q[0], c["pos"][1] - q[1]) for q in placed.values()] or [1e9])
                intr = world.own_intrusion(c["pos"], c["n"], b)
                out.append((score, d, blocked, pd, conflict, c, intr))
            out.sort(key=lambda t: t[0])
            return out

        scored = score_all(cands)
        rejected = sum(1 for t in scored if t[6])
        choice = next((t for t in scored if t[4] >= MIN_SEP and not t[6]), None)
        if choice is None and cands and cands[0]["type"] != "edge":
            # every entrance is in an inside corner / under a wing: try points along the footprint edges too
            scored = score_all(cands + world.candidates(b, edges_only=True))
            rejected = sum(1 for t in scored if t[6])
            choice = next((t for t in scored if t[4] >= MIN_SEP and not t[6]), None)
        fallback = False
        if choice is None:
            choice = next((t for t in scored if t[4] >= MIN_SEP), None)  # best remaining (mount pushes it out)
            fallback = True
        if choice is None:
            raise SystemExit("no conflict-free entrance for %s" % sid)
        score, d, blocked, pd, conflict, c, intr = choice
        s["entrance_xz"] = [round(c["pos"][0], 2), round(c["pos"][1], 2)]
        s["facing_deg"] = facing(c["n"])
        s["placement"] = {"building_found": True, "method": c["src"], "poi_dist_m": round(d, 1),
                          "patio_blocked_frac": round(blocked, 2), "path_dist_m": round(pd, 1),
                          "candidates": len(scored), "own_intrusion_rejected": rejected,
                          "own_intrusion_fallback": fallback}
        placed[sid] = c["pos"]
        report[sid] = (c["pos"], s["facing_deg"], True, "%s d=%.0fm blk=%.2f path=%.0fm" % (c["src"], d, blocked, pd))
    return report


def load_json(path):
    with open(path, encoding="utf-8-sig") as f:
        return json.load(f)


def attach_perks(stops):
    perks = {}
    if os.path.exists(PERKS_PATH):
        try:
            perks = load_json(PERKS_PATH)
        except Exception as e:  # economy worker may be mid-write
            print("WARN perks.json unreadable:", e)
    missing = []
    for s in stops:
        pid = "perk_" + s["id"]
        s["perk_id"] = pid
        src = perks.get(pid) if isinstance(perks, dict) else None
        if isinstance(src, dict):
            s["perk"] = {k: src[k] for k in ("name", "kind", "price", "duration_sec", "effects", "flavor") if k in src}
            if "special" in src:
                s["perk"]["special"] = src["special"]
            if "summary" in src:
                s["perk"]["summary"] = src["summary"]
        elif pid in SC.NEW_PERKS:
            s["perk"] = dict(SC.NEW_PERKS[pid])
            missing.append(pid)
        else:
            raise SystemExit("no perk text for " + pid)
    return missing


def validate(stops):
    errs = []
    ids = set()
    for s in stops:
        sid = s.get("id", "?")
        if sid in ids:
            errs.append("dup id " + sid)
        ids.add(sid)
        for k in REQUIRED:
            if k not in s:
                errs.append("%s missing %s" % (sid, k))
        if len(s.get("barks", [])) != 8:
            errs.append("%s has %d barks" % (sid, len(s.get("barks", []))))
        for b in s.get("barks", []):
            if len(b) > 90:
                errs.append("%s bark >90: %s" % (sid, b))
        if not 5 <= len(s.get("menu_board", [])) <= 8:
            errs.append("%s menu_board len %d" % (sid, len(s.get("menu_board", []))))
        if s.get("kind") not in KINDS:
            errs.append("%s bad kind" % sid)
        if s.get("sector") not in SECTORS:
            errs.append("%s bad sector" % sid)
        if s.get("heal", {}).get("style") not in HEAL_STYLES:
            errs.append("%s bad heal style" % sid)
        sg = s.get("signage", {})
        if sg.get("style") not in STYLES:
            errs.append("%s bad style %s" % (sid, sg.get("style")))
        if sg.get("awning") not in ("stripes", "solid", "none"):
            errs.append("%s bad awning" % sid)
        for ck in ("primary", "secondary", "accent", "neon"):
            v = sg.get("colors", {}).get(ck, "")
            if not (isinstance(v, str) and len(v) == 7 and v[0] == "#" and all(ch in "0123456789abcdef" for ch in v[1:])):
                errs.append("%s bad color %s=%s" % (sid, ck, v))
        sh = s.get("shop", {})
        for it in sh.get("stock", []):
            if it not in STOCK_IDS:
                errs.append("%s bad stock %s" % (sid, it))
        for w in sh.get("weapons", []):
            if w not in WEAPON_IDS:
                errs.append("%s bad weapon %s" % (sid, w))
        for t in sh.get("discount", {}):
            if t not in DISCOUNT_TAGS:
                errs.append("%s bad discount tag %s" % (sid, t))
        if s.get("perk_id") != "perk_" + sid:
            errs.append("%s perk_id mismatch" % sid)
        p = s.get("perk", {})
        for k in ("name", "kind", "price", "duration_sec", "effects", "flavor"):
            if k not in p:
                errs.append("%s perk missing %s" % (sid, k))
        if s.get("kind") == "food_hall" and not s.get("stalls"):
            errs.append("%s food hall without stalls" % sid)
        ex = s.get("entrance_xz")
        if not (isinstance(ex, list) and len(ex) == 2):
            errs.append("%s bad entrance_xz" % sid)
    # separation
    for i, a in enumerate(stops):
        for b in stops[i + 1:]:
            d = math.hypot(a["entrance_xz"][0] - b["entrance_xz"][0], a["entrance_xz"][1] - b["entrance_xz"][1])
            if d < MIN_SEP:
                errs.append("%s and %s only %.1f m apart" % (a["id"], b["id"], d))
    cfa = next((s for s in stops if s["id"] == "chickfila_frieda_parker"), None)
    if cfa:
        if not (cfa["closed_sundays"] and cfa["queue_sec"] == 1.5 and cfa["mobile_order_bb"] == 50
                and cfa["barks"][0] == "My pleasure!" and cfa.get("sunday_bark")):
            errs.append("chick-fil-a special fields wrong")
    return errs


CLEAN_KEYS = ("osm_building", "fallback_facing_deg", "prefer_entrance_type", "poi_from")


def fill_weapon_racks(stops):
    """Every stop sells real guns: house specialties first, then a deterministic 'general rack'
    fill (seeded by stop id) up to RACK_MIN[kind]. shop.house_weapons keeps the specialty list."""
    import hashlib
    rack_pool = ["zucrow_carbine", "slide_rule_sidearm", "coil_nailer_2k1", "grade_curve_revolver",
                 "cryo_scatter_12", "boilermaker_sledge", "tesla_arc_rifle", "unfinished_p_boomerang",
                 "train_whistle_cannon", "tailgate_grill_flamethrower"]
    for s in stops:
        sh = s.setdefault("shop", {})
        house = [w for w in sh.get("weapons", []) if w in WEAPON_IDS]
        want = 5 if s.get("kind") in ("dining_court", "food_hall") else 3
        seed = int(hashlib.md5(s["id"].encode()).hexdigest(), 16)
        pool = rack_pool[seed % len(rack_pool):] + rack_pool[:seed % len(rack_pool)]
        out = list(house)
        for w in pool:
            if len(out) >= max(want, len(house)):
                break
            if w not in out:
                out.append(w)
        sh["house_weapons"] = house
        sh["weapons"] = out


def main():
    if "--check" in sys.argv:
        data = load_json(OUT_PATH)
        errs = validate(data["stops"])
        print("stops:", len(data["stops"]), "errors:", len(errs))
        for e in errs:
            print("  ", e)
        return 1 if errs else 0
    osm = load_json(OSM_PATH)
    world = World(osm)
    stops = [dict(s) for s in SC.STOPS]
    report = place_all(world, stops)
    missing = attach_perks(stops)
    fill_weapon_racks(stops)
    for s in stops:
        for k in CLEAN_KEYS:
            s.pop(k, None)
    key_order = REQUIRED[:9] + ["placement"] + REQUIRED[9:]
    out_stops = []
    for s in stops:
        o = {k: s[k] for k in key_order if k in s}
        for k, v in s.items():
            if k not in o:
                o[k] = v
        out_stops.append(o)
    errs = validate(out_stops)
    data = {"version": 1,
            "_doc": "Rest stops (data/writer sub-worker). Generated by gameplay/reststops/dev/build_stops.py from stops_content.py; edit those, not this file. entrance_xz = world xz (m) of the storefront origin on the facade; facing_deg = yaw so local +Z points out of the building (atan2(nx, nz)). placement = diagnostics. perk = self-describing copy of perks.json entry (perks.json is authoritative). on_the_go:true = an HFS On-the-GO! market shares the dining court (shop carries cheap ammo). Chick-fil-A: closed_sundays, queue_sec, mobile_order_bb, sunday_bark. Wiley shop.chefs_choice = random Rare+ weapon pick from shop.weapons at discount_pct.",
            "stops": out_stops}
    with open(OUT_PATH, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    load_json(OUT_PATH)  # round-trip parse
    print("%-28s %-34s %-20s %7s %s" % ("id", "name", "entrance_xz", "facing", "building/method"))
    for s in out_stops:
        pos, fdeg, found, info = report[s["id"]]
        print("%-28s %-34s %-20s %7.1f %s %s" % (s["id"], s["display_name"][:34], "[%.1f, %.1f]" % tuple(s["entrance_xz"]),
                                                s["facing_deg"], "FOUND" if found else "NOT-IN-OSM", info))
    print("perks taken from builder (missing in perks.json):", missing)
    print("validation errors:", len(errs))
    for e in errs:
        print("  ", e)
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main())
