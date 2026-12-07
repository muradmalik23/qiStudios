#!/usr/bin/env python3
"""Bake the Purdue road network as a proper graph (MAP team, roads worker).

    python tools/map/bake_roads.py            # bake data/purdue/roads/**
    python tools/map/bake_roads.py --fetch    # (re)fetch extended OSM roads first (Overpass)
    python tools/map/bake_roads.py --debug-png  # also write build/logs/map/roads/*.png plots

Pipeline (see docs/pve/map/PLAN.md §2/§4):
  1. OSM vehicle highways (extended bbox fetch cached in build/cache/map/roads/, falls back to
     .tools/purdue_ref/raw/osm_roads.json = in-bbox only), clipped to the 2 m terrain grid (minus 30 m).
  2. Graph from shared OSM node ids + snapping of near misses (endpoint->node, endpoint->segment,
     same-level crossings without a node). Layer/bridge/tunnel aware.
  3. Chains = maximal runs through degree-2 nodes (one continuous ribbon each), corner-rounded,
     width from width/lanes/class with 20 m box-filter tapers.
  4. Junctions (clustered when chains between them are too short) = closing of the leg ribbons
     (fillet radius by class) restricted to the junction; each leg trimmed at the distance where
     it stops interacting with the other legs.
  5. Road surface = disjoint pieces (junctions, trimmed chains, sliver fills) — no overlaps, one
     material; clipped to an adaptive draping grid: aligned 2/4/8/16 m blocks of the terrain's 2 m grid
     (diagonal (i,j)->(i+1,j+1)) where the terrain deviates <= 3 cm from the block's planes, else the exact
     2 m terrain triangles (+0.05 m lift), so the surface never dips into the LOD0 terrain.
  6. Curbs along the outer boundary (broken at footway crossings, crosswalks, service mouths),
     markings (double yellow / TWLTL / lane dashes with continuous phase / edge lines),
     stop bars + continental crosswalks (signalised & major junction legs, every marked OSM crossing).
  7. Bridges (layer>=1 / bridge=yes): deck interpolated between abutments (+crest), slab + parapets.
  8. Output: data/purdue/roads/chunk_<cx>_<cz>.bin per 160 m chunk + index.json + graph.json.

Binary chunk file: b"QRDZ", u32 uncompressed_size, gzip(QRD1 payload)  (Godot: PackedByteArray.decompress GZIP)
QRD1 payload (little endian):
  b"QRD1", u32 version(1), u32 layer_count
  layer_count x { u32 layer_id, u32 vertex_count, u32 index_count, f32 aabb_min[3], f32 aabb_max[3] }
  then per layer, in header order: pos f32[3*vc], nrm f32[3*vc], uv f32[2*vc], uv2 f32[2*vc], idx u32[ic]
  Positions are relative to the chunk centre ((cx+0.5)*160, 0, (cz+0.5)*160).
  uv  = (u along chain [m], v lateral [m, + = driver's right of chain direction]) for chain pieces,
        (x, z) world for junction/fill pieces, (u along, v across) for curbs/markings.
  uv2 = (half width of the road at that point [m] (0 for junction/fill/other), fade 0..1 (bbox edge)).
"""
from __future__ import annotations

import collections
import gzip
import json
import math
import os
import struct
import sys
import time
import urllib.parse
import urllib.request

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon, MultiPolygon, box
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402

REPO = geo.REPO
OUT = os.path.join(REPO, "data", "purdue", "roads")
CACHE = os.path.join(REPO, "build", "cache", "map", "roads")
LOGS = os.path.join(REPO, "build", "logs", "map", "roads")
RAW_ROADS = os.path.join(geo.REF, "raw", "osm_roads.json")
REF_ROADS = os.path.join(geo.REF, "roads_paths.json")
TERRAIN_META = os.path.join(REPO, "data", "purdue", "terrain_meta.json")

CHUNK = 160.0
LIFT_ROAD = 0.05
LIFT_MARK = 0.06
FADE_LEN = 2.0  # dither-out width at the clip rect (far_roads.bin overlaps the near set by 2 m)
_FADE = [None]  # set by main(): fade(x, z) -> 0..1 map-edge dissolve
CLIP_INSET = 30.0
TAPER_M = 20.0

L_ASPHALT, L_CURB, L_WHITE, L_YELLOW, L_XWALK, L_BRIDGE_DECK, L_BRIDGE_STRUCT = range(7)
LAYER_NAMES = {L_ASPHALT: "asphalt", L_CURB: "curbs", L_WHITE: "markings_white", L_YELLOW: "markings_yellow",
               L_XWALK: "crosswalks", L_BRIDGE_DECK: "bridge_deck", L_BRIDGE_STRUCT: "bridge_struct"}

VEH = ("motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "living_street",
       "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link", "service", "road", "busway")
RANK = {"motorway": 9, "trunk": 8, "primary": 7, "secondary": 6, "tertiary": 5, "unclassified": 4,
        "residential": 3, "road": 3, "busway": 3, "living_street": 2, "service": 1}
PED = ("footway", "path", "cycleway", "steps", "pedestrian", "crossing", "bridleway")
SIGNIFICANT_NAMES = ("University", "Russell", "Third", "3rd", "Williams", "Harrison", "Grant", "Stadium", "State",
                     "Mitch Daniels", "Northwestern", "Jischke", "Wood", "Sheetz", "Waldron", "Chauncey", "River",
                     "Salisbury", "McCormick", "Cherry", "Fowler", "Wiggins", "Tapawingo", "Lindberg", "Airport")

EXT_PAD = (0.010, 0.013)  # lat, lon degrees around the campus bbox for the extended fetch

T0 = time.time()


def log(*a):
    print("[%6.1fs]" % (time.time() - T0), *a, flush=True)


# ----------------------------------------------------------------------------------------------------------------
# Terrain sampling (exact match with the terrain mesh: planar per grid triangle, diagonal (i,j)->(i+1,j+1))
# ----------------------------------------------------------------------------------------------------------------
class Terrain:
    def __init__(self):
        m = json.load(open(TERRAIN_META))
        n = m["near"]
        self.x0, self.z0, self.sp = float(n["origin_x"]), float(n["origin_z"]), float(n["spacing"])
        self.w, self.h = int(n["w"]), int(n["h"])
        self.H = np.fromfile(os.path.join(REPO, "data", "purdue", n["file"]), dtype="<f4").reshape(self.h, self.w)
        self.x1 = self.x0 + (self.w - 1) * self.sp
        self.z1 = self.z0 + (self.h - 1) * self.sp

    def _ij(self, x, z):
        fi = np.clip((np.asarray(x, np.float64) - self.x0) / self.sp, 0.0, self.w - 1.0)
        fj = np.clip((np.asarray(z, np.float64) - self.z0) / self.sp, 0.0, self.h - 1.0)
        i0 = np.minimum(np.floor(fi).astype(np.int64), self.w - 2)
        j0 = np.minimum(np.floor(fj).astype(np.int64), self.h - 2)
        return fi - i0, fj - j0, i0, j0

    def height(self, x, z):
        """Planar interpolation on the grid triangle containing (x,z) (== terrain mesh LOD0)."""
        tx, tz, i0, j0 = self._ij(x, z)
        H = self.H
        hA = H[j0, i0]; hB = H[j0, i0 + 1]; hC = H[j0 + 1, i0]; hD = H[j0 + 1, i0 + 1]
        up = tx >= tz
        return np.where(up, hA + tx * (hB - hA) + tz * (hD - hB), hA + tz * (hC - hA) + tx * (hD - hC))

    def build_adaptive(self, tol=0.03, ks=(8, 4, 2)):
        """Per 2 m cell block size K (cells) of an adaptive draping surface: an aligned KxK block is used as one
        quad (same diagonal) when every terrain node inside deviates <= tol from its planar interpolation. The
        terrain is planar per fine triangle, so the node test bounds the deviation everywhere. Cuts road vertex
        counts ~4-10x on campus flats while staying within tol of the LOD0 terrain (lift > tol keeps it above)."""
        H = self.H
        ncj, nci = self.h - 1, self.w - 1
        K = np.ones((ncj, nci), np.int8)
        assigned = np.zeros((ncj, nci), bool)
        for k in ks:
            nbj, nbi = ncj // k, nci // k
            jj = np.arange(nbj) * k
            ii = np.arange(nbi) * k
            A = H[np.ix_(jj, ii)]; B = H[np.ix_(jj, ii + k)]; C = H[np.ix_(jj + k, ii)]; D = H[np.ix_(jj + k, ii + k)]
            err = np.zeros((nbj, nbi), np.float32)
            for a in range(k + 1):
                for b in range(k + 1):
                    tx, tz = b / k, a / k
                    if tx >= tz:
                        interp = A + tx * (B - A) + tz * (D - B)
                    else:
                        interp = A + tz * (C - A) + tx * (D - C)
                    err = np.maximum(err, np.abs(H[np.ix_(jj + a, ii + b)] - interp))
            ok = err <= tol
            sub = assigned[:nbj * k, :nbi * k].reshape(nbj, k, nbi, k).any(axis=(1, 3))
            ok &= ~sub
            okc = np.repeat(np.repeat(ok, k, axis=0), k, axis=1)
            K[:nbj * k, :nbi * k][okc] = k
            assigned[:nbj * k, :nbi * k] |= okc
        self.K = K
        hist = collections.Counter(K.ravel().tolist())
        log("adaptive drape blocks (cells per size):", dict(sorted(hist.items())))

    def blocks(self, i, j):
        """Block (bi, bj, k) for cell indices arrays."""
        i = np.clip(i, 0, self.w - 2); j = np.clip(j, 0, self.h - 2)
        k = self.K[j, i].astype(np.int64)
        return (i // k) * k, (j // k) * k, k

    def hs(self, x, z):
        """Height of the adaptive draping surface (== height() where the block size is 1)."""
        fi = np.clip((np.asarray(x, np.float64) - self.x0) / self.sp, 0.0, self.w - 1.0)
        fj = np.clip((np.asarray(z, np.float64) - self.z0) / self.sp, 0.0, self.h - 1.0)
        i0 = np.minimum(np.floor(fi).astype(np.int64), self.w - 2)
        j0 = np.minimum(np.floor(fj).astype(np.int64), self.h - 2)
        bi, bj, k = self.blocks(i0, j0)
        tx = (fi - bi) / k; tz = (fj - bj) / k
        H = self.H
        hA = H[bj, bi]; hB = H[bj, bi + k]; hC = H[bj + k, bi]; hD = H[bj + k, bi + k]
        return np.where(tx >= tz, hA + tx * (hB - hA) + tz * (hD - hB), hA + tz * (hC - hA) + tx * (hD - hC))

    def bilinear(self, x, z):
        tx, tz, i0, j0 = self._ij(x, z)
        H = self.H
        return (H[j0, i0] * (1 - tx) * (1 - tz) + H[j0, i0 + 1] * tx * (1 - tz) + H[j0 + 1, i0] * (1 - tx) * tz
                + H[j0 + 1, i0 + 1] * tx * tz)

    def normal(self, x, z):
        e = self.sp
        x = np.asarray(x, np.float64); z = np.asarray(z, np.float64)
        hl = self.bilinear(x - e, z); hr = self.bilinear(x + e, z)
        hd = self.bilinear(x, z - e); hu = self.bilinear(x, z + e)
        n = np.stack([hl - hr, np.full_like(hl, 2.0 * e), hd - hu], axis=-1)
        return n / np.linalg.norm(n, axis=-1, keepdims=True)


# ----------------------------------------------------------------------------------------------------------------
# OSM loading
# ----------------------------------------------------------------------------------------------------------------
def overpass(q, out):
    data = urllib.parse.urlencode({"data": q}).encode()
    for ep in ("https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter"):
        for attempt in range(3):
            try:
                req = urllib.request.Request(ep, data=data, headers={"User-Agent": "qiStudios-purdue-map/1.0"})
                with urllib.request.urlopen(req, timeout=300) as r:
                    js = json.load(r)
                os.makedirs(CACHE, exist_ok=True)
                json.dump(js, open(out, "w", encoding="utf-8"))
                log("fetched", os.path.basename(out), len(js.get("elements", [])))
                return True
            except Exception as e:  # noqa: BLE001
                log("overpass", ep, attempt, e)
                time.sleep(8 * (attempt + 1))
    return False


def fetch_ext(force=False):
    s, w, n, e = geo.BBOX_LAT[0] - EXT_PAD[0], geo.BBOX_LON[0] - EXT_PAD[1], geo.BBOX_LAT[1] + EXT_PAD[0], geo.BBOX_LON[1] + EXT_PAD[1]
    b = "%s,%s,%s,%s" % (s, w, n, e)
    f1 = os.path.join(CACHE, "osm_roads_ext.json")
    f2 = os.path.join(CACHE, "osm_highway_nodes.json")
    if force or not os.path.exists(f1):
        overpass('[out:json][timeout:240];way[highway~"^(%s)$"](%s);out body geom;' % ("|".join(VEH), b), f1)
    if force or not os.path.exists(f2):
        overpass('[out:json][timeout:120];node[highway~"^(traffic_signals|crossing|stop|give_way|mini_roundabout|turning_circle)$"](%s);out body;' % b, f2)


def parse_num(v):
    if v is None:
        return None
    v = str(v).split(";")[0].strip()
    try:
        if "'" in v:  # feet/inches 11'0"
            ft, _, inch = v.partition("'")
            inch = inch.replace('"', "").strip() or "0"
            return float(ft) * 0.3048 + float(inch) * 0.0254
        v = v.replace("m", "").strip()
        return float(v)
    except ValueError:
        return None


def load_osm():
    """Returns (ways, node_xz, node_tags, ped_ways). ways: list of dict(id, nodes[], tags)."""
    ext = os.path.join(CACHE, "osm_roads_ext.json")
    src = ext if os.path.exists(ext) else RAW_ROADS
    log("road source:", os.path.relpath(src, REPO))
    js = json.load(open(src, encoding="utf-8"))
    node_ll = {}
    ways = []
    for el in js["elements"]:
        if el.get("type") != "way":
            continue
        t = el.get("tags", {})
        geom = el.get("geometry") or []
        nds = el.get("nodes") or []
        if len(geom) != len(nds) or len(nds) < 2:
            continue
        for nid, g in zip(nds, geom):
            if g:
                node_ll[nid] = (g["lat"], g["lon"])
        if t.get("highway") in VEH and t.get("area") != "yes":
            ways.append({"id": el["id"], "nodes": nds, "tags": t})
    # pedestrian ways (crossings / curb ramps) — in-bbox raw file has every highway
    ped = []
    raw = json.load(open(RAW_ROADS, encoding="utf-8"))
    for el in raw["elements"]:
        t = el.get("tags", {})
        if el.get("type") != "way" or t.get("highway") not in PED:
            continue
        g = el.get("geometry") or []
        nds = el.get("nodes") or []
        if len(g) != len(nds) or len(nds) < 2:
            continue
        for nid, gg in zip(nds, g):
            node_ll[nid] = (gg["lat"], gg["lon"])
        ped.append({"id": el["id"], "nodes": nds, "tags": t})
    ids = np.array(list(node_ll.keys()), dtype=np.int64)
    ll = np.array([node_ll[i] for i in ids])
    x, z = geo.latlon_to_world(ll[:, 0], ll[:, 1])
    node_xz = {int(i): (float(a), float(b)) for i, a, b in zip(ids, x, z)}
    ntags = {}
    f2 = os.path.join(CACHE, "osm_highway_nodes.json")
    if os.path.exists(f2):
        for el in json.load(open(f2, encoding="utf-8"))["elements"]:
            ntags[int(el["id"])] = el.get("tags", {})
    log("ways", len(ways), "ped", len(ped), "nodes", len(node_xz), "tagged nodes", len(ntags))
    return ways, node_xz, ntags, ped


def way_props(t):
    hw = t.get("highway", "road")
    base = hw.replace("_link", "")
    link = hw.endswith("_link")
    rank = RANK.get(base, 3) - (1 if link else 0)
    service = t.get("service")
    ow = t.get("oneway")
    oneway = 1 if ow in ("yes", "1", "true") else (-1 if ow == "-1" else 0)
    if t.get("junction") in ("roundabout", "circular") or base in ("motorway",):
        oneway = oneway or 1
    lanes = parse_num(t.get("lanes"))
    lanes = int(round(lanes)) if lanes else None
    lf = parse_num(t.get("lanes:forward")); lb = parse_num(t.get("lanes:backward"))
    width = parse_num(t.get("width"))
    if hw == "service":
        lane_w, extra = 3.0, 0.0
        if lanes:
            w = lanes * 3.0 + 0.6
        else:
            w = {"parking_aisle": 6.0, "driveway": 3.6, "alley": 4.2, "drive-through": 3.4,
                 "emergency_access": 4.0}.get(service, 4.2 if oneway else 5.6)
        n = lanes or (1 if oneway or service in ("driveway", "drive-through") else 2)
    else:
        lane_w, extra, dl = {
            "motorway": (3.65, 3.0, 4), "trunk": (3.6, 2.0, 4), "primary": (3.4, 1.2, 2),
            "secondary": (3.35, 1.2, 2), "tertiary": (3.3, 1.4, 2), "unclassified": (3.1, 0.8, 2),
            "residential": (3.0, 2.4, 2), "living_street": (3.0, 0.6, 2), "road": (3.0, 1.0, 2),
            "busway": (3.4, 0.6, 2)}.get(base, (3.0, 1.0, 2))
        if link:
            lane_w, extra, dl = 3.6, 1.4, 1
        n = lanes or (max(1, dl // 2) if oneway and not link else dl)
        if base == "residential" and oneway and not lanes:
            n = 1
        w = n * lane_w + extra
    if width and 2.5 <= width <= 30:
        w = width
    w = float(np.clip(w, 2.8, 26.0))
    layer = parse_num(t.get("layer"))
    layer = int(layer) if layer is not None else 0
    bridge = t.get("bridge") not in (None, "no")
    tunnel = t.get("tunnel") not in (None, "no", "building_passage")
    lvl = layer if layer != 0 else (1 if bridge else (-1 if tunnel else 0))
    if bridge and lvl <= 0:
        lvl = 1
    if tunnel and lvl > 0:
        lvl = 0
    return {"hw": hw, "base": base, "rank": rank, "service": service, "oneway": oneway, "lanes": n,
            "lanes_tagged": lanes is not None, "lf": int(lf) if lf else None, "lb": int(lb) if lb else None,
            "width": w, "extra": extra if hw != "service" else 0.0, "lvl": lvl, "bridge": bridge, "tunnel": tunnel,
            "name": t.get("name") or t.get("ref") or "", "ref": t.get("ref", "")}


# ----------------------------------------------------------------------------------------------------------------
# Graph
# ----------------------------------------------------------------------------------------------------------------
class Graph:
    def __init__(self):
        self.xz = {}        # node id -> (x,z)
        self.edges = {}     # eid -> [u, v, way_idx]
        self.adj = collections.defaultdict(set)
        self.edge_node = set()  # synthetic nodes on the clip boundary
        self._next_node = -1
        self._next_edge = 0

    def new_node(self, x, z):
        nid = self._next_node
        self._next_node -= 1
        self.xz[nid] = (x, z)
        return nid

    def add_edge(self, u, v, w):
        if u == v:
            return None
        for e in self.adj[u]:
            a, b, _ = self.edges[e]
            if (a == u and b == v) or (a == v and b == u):
                return None
        eid = self._next_edge
        self._next_edge += 1
        self.edges[eid] = [u, v, w]
        self.adj[u].add(eid)
        self.adj[v].add(eid)
        return eid

    def remove_edge(self, eid):
        u, v, _ = self.edges.pop(eid)
        self.adj[u].discard(eid)
        self.adj[v].discard(eid)

    def deg(self, n):
        return len(self.adj.get(n, ()))

    def other(self, eid, n):
        u, v, _ = self.edges[eid]
        return v if u == n else u


def clip_segment(p, q, r):
    """Liang-Barsky. Returns (t0, t1) or None."""
    x0, z0 = p; dx, dz = q[0] - p[0], q[1] - p[1]
    t0, t1 = 0.0, 1.0
    for pp, qq in ((-dx, x0 - r[0]), (dx, r[2] - x0), (-dz, z0 - r[1]), (dz, r[3] - z0)):
        if abs(pp) < 1e-12:
            if qq < 0:
                return None
            continue
        t = qq / pp
        if pp < 0:
            t0 = max(t0, t)
        else:
            t1 = min(t1, t)
        if t0 > t1:
            return None
    return t0, t1


def dedup_ways(ways, props, node_xz, tol=3.0):
    """Near-coincident duplicate ways (OSM double-mapping): drop the narrower of two ways whose
    Hausdorff distance is < tol m, on the same level, with the same travel sense (both two-way, or
    both one-way in the same direction). Real dual carriageways (opposite one-way senses) and
    parallel roads further apart than tol are kept. Every drop is logged to dedup.txt."""
    lines = {}
    for wi, w in enumerate(ways):
        pts = [node_xz.get(n) for n in w["nodes"]]
        if len(pts) < 2 or any(pp is None for pp in pts):
            continue
        ln = LineString(pts)
        if ln.length < 1.0:
            continue
        lines[wi] = ln
    keys = list(lines)
    tree = STRtree([lines[k] for k in keys])
    dropped = {}
    for ia, wa in enumerate(keys):
        if wa in dropped:
            continue
        la = lines[wa]
        for jb in tree.query(la.buffer(tol)):
            wb = keys[jb]
            if wb == wa or wb in dropped or wa in dropped:
                continue
            pa, pb = props[wa], props[wb]
            if pa["lvl"] != pb["lvl"] or bool(pa["tunnel"]) != bool(pb["tunnel"]):
                continue
            lb = lines[wb]
            if abs(la.length - lb.length) > max(2.0 * tol, 0.25 * max(la.length, lb.length)):
                continue
            hd = la.hausdorff_distance(lb)
            if hd >= tol:
                continue
            # travel sense
            da = np.array(la.coords[-1]) - np.array(la.coords[0])
            db = np.array(lb.coords[-1]) - np.array(lb.coords[0])
            same_dir = float(np.dot(da, db)) > 0
            oa, ob = pa["oneway"], pb["oneway"]
            if (oa != 0) != (ob != 0):
                continue
            if oa != 0 and (oa * (1 if same_dir else -1)) != ob:
                continue
            # keep the wider (then higher rank, then longer, then lower index)
            ka = (pa["width"], pa["rank"], la.length, -wa)
            kb = (pb["width"], pb["rank"], lb.length, -wb)
            lose, keep = (wb, wa) if ka >= kb else (wa, wb)
            dropped[lose] = (keep, hd)
    os.makedirs(LOGS, exist_ok=True)
    with open(os.path.join(LOGS, "dedup.txt"), "w", encoding="utf-8") as f:
        f.write("dropped_way_osm_id\tkept_way_osm_id\thausdorff_m\thighway\tname\toneway\twidth_dropped\twidth_kept\tlen_m\tstart_xz\n")
        for lose, (keep, hd) in sorted(dropped.items()):
            tl, tk = ways[lose]["tags"], ways[keep]["tags"]
            c0 = lines[lose].coords[0]
            f.write("%s\t%s\t%.2f\t%s\t%s\t%s\t%.1f\t%.1f\t%.1f\t(%.1f,%.1f)\n" % (
                ways[lose].get("id"), ways[keep].get("id"), hd, tl.get("highway"), tl.get("name", ""), tl.get("oneway", ""),
                props[lose]["width"], props[keep]["width"], lines[lose].length, c0[0], c0[1]))
    log("dedup: dropped", len(dropped), "near-coincident ways (see dedup.txt)")
    return dropped


def build_graph(ways, node_xz, clip, bbox):
    g = Graph()
    props = [way_props(w["tags"]) for w in ways]
    bx0, bz0, bx1, bz1 = bbox[0] - 60, bbox[1] - 60, bbox[2] + 60, bbox[3] + 60
    kept = 0
    dropped = dedup_ways(ways, props, node_xz)
    for wi, (w, p) in enumerate(zip(ways, props)):
        if wi in dropped:
            continue
        pts = [node_xz.get(n) for n in w["nodes"]]
        if any(pp is None for pp in pts):
            continue
        if p["hw"] == "service":
            # service roads only inside the campus bbox (the extended fetch is for through roads)
            if not any(bx0 <= x <= bx1 and bz0 <= z <= bz1 for x, z in pts):
                continue
        kept += 1
        nds = w["nodes"]
        for k in range(len(nds) - 1):
            a, b = pts[k], pts[k + 1]
            ins_a = clip[0] <= a[0] <= clip[2] and clip[1] <= a[1] <= clip[3]
            ins_b = clip[0] <= b[0] <= clip[2] and clip[1] <= b[1] <= clip[3]
            if ins_a and ins_b:
                g.xz[nds[k]] = a; g.xz[nds[k + 1]] = b
                g.add_edge(nds[k], nds[k + 1], wi)
                continue
            tt = clip_segment(a, b, clip)
            if tt is None:
                continue
            t0, t1 = tt
            if t1 - t0 < 1e-6:
                continue
            u = nds[k] if t0 <= 0 else None
            v = nds[k + 1] if t1 >= 1 else None
            if u is None:
                u = g.new_node(a[0] + (b[0] - a[0]) * t0, a[1] + (b[1] - a[1]) * t0)
                g.edge_node.add(u)
            else:
                g.xz[u] = a
            if v is None:
                v = g.new_node(a[0] + (b[0] - a[0]) * t1, a[1] + (b[1] - a[1]) * t1)
                g.edge_node.add(v)
            else:
                g.xz[v] = b
            g.add_edge(u, v, wi)
    log("graph: ways kept", kept, "nodes", len(g.xz), "edges", len(g.edges))
    return g, props


def node_lvl(g, props, n):
    return {props[g.edges[e][2]]["lvl"] for e in g.adj[n]}


def snap_graph(g, props):
    """Fix near-miss topology: endpoint->node merge, endpoint->segment T, same-level crossings."""
    from scipy.spatial import cKDTree
    stats = collections.Counter()
    # --- 1. dangling endpoints near another node (same level) -> merge
    nodes = [n for n in g.xz if g.deg(n) > 0]
    pts = np.array([g.xz[n] for n in nodes])
    tree = cKDTree(pts)
    ends = [n for n in nodes if g.deg(n) == 1 and n not in g.edge_node]
    merged = {}
    for n in ends:
        if n in merged or g.deg(n) != 1:
            continue
        lv = node_lvl(g, props, n)
        my_way = props[g.edges[next(iter(g.adj[n]))][2]]
        for j in tree.query_ball_point(g.xz[n], 1.5):
            m = nodes[j]
            if m == n or m in merged or g.deg(m) == 0 or not (node_lvl(g, props, m) & lv):
                continue
            # don't merge onto our own neighbour
            if any(g.other(e, n) == m for e in g.adj[n]):
                continue
            for e in list(g.adj[n]):
                u, v, w = g.edges[e]
                g.remove_edge(e)
                g.add_edge(m if u == n else u, m if v == n else v, w)
            merged[n] = m
            stats["endpoint_merge"] += 1
            break
        del my_way
    # --- 2. endpoints near / pointing at a segment (same level) -> split the segment (T junction)
    eids = list(g.edges.keys())
    segs = [LineString([g.xz[g.edges[e][0]], g.xz[g.edges[e][1]]]) for e in eids]
    stree = STRtree(segs)
    splits = collections.defaultdict(list)  # eid -> [(t, node)]
    for n in [n for n in g.xz if g.deg(n) == 1 and n not in g.edge_node]:
        e0 = next(iter(g.adj[n]))
        w0 = props[g.edges[e0][2]]
        lv = w0["lvl"]
        nb = g.other(e0, n)
        px, pz = g.xz[n]
        dx, dz = px - g.xz[nb][0], pz - g.xz[nb][1]
        dl = math.hypot(dx, dz) or 1.0
        dx, dz = dx / dl, dz / dl
        reach = 3.0 if w0["hw"] == "service" else 5.0
        probe = LineString([(px, pz), (px + dx * reach, pz + dz * reach)])
        best = None
        for j in stree.query(Point(px, pz).buffer(reach)):
            e = eids[j]
            if e not in g.edges or n in g.edges[e][:2] or nb in g.edges[e][:2]:
                continue
            if props[g.edges[e][2]]["lvl"] != lv:
                continue
            seg = segs[j]
            d = seg.distance(Point(px, pz))
            hit = None
            if d <= 1.5:
                hit = seg.project(Point(px, pz))
                dd = d
            elif probe.intersects(seg):
                ip = probe.intersection(seg)
                if ip.geom_type == "Point":
                    hit = seg.project(ip)
                    dd = Point(px, pz).distance(ip)
            if hit is not None and (best is None or dd < best[0]):
                best = (dd, e, hit / max(seg.length, 1e-9), seg)
        if best is None:
            continue
        _, e, t, seg = best
        if t < 0.02 or t > 0.98:
            # close to an existing vertex: connect to that vertex instead
            u, v, _ = g.edges[e]
            m = u if t < 0.5 else v
            g.add_edge(n, m, g.edges[e0][2])
            stats["endpoint_to_vertex"] += 1
            continue
        splits[e].append((t, n))
        stats["endpoint_T"] += 1
    # --- 3. same-level crossings without a shared node
    for j, e in enumerate(eids):
        if e not in g.edges:
            continue
        u, v, w = g.edges[e]
        lv = props[w]["lvl"]
        if lv < 0:
            continue
        for k in stree.query(segs[j]):
            if k <= j:
                continue
            f = eids[k]
            if f not in g.edges:
                continue
            a, b, w2 = g.edges[f]
            if props[w2]["lvl"] != lv or len({u, v, a, b}) < 4:
                continue
            if not segs[j].crosses(segs[k]):
                continue
            ip = segs[j].intersection(segs[k])
            if ip.geom_type != "Point":
                continue
            ta = segs[j].project(ip) / max(segs[j].length, 1e-9)
            tb = segs[k].project(ip) / max(segs[k].length, 1e-9)
            nn = g.new_node(ip.x, ip.y)
            splits[e].append((ta, nn))
            splits[f].append((tb, nn))
            stats["crossing_node"] += 1
    for e, lst in splits.items():
        if e not in g.edges:
            continue
        u, v, w = g.edges[e]
        g.remove_edge(e)
        lst.sort()
        chain = [u]
        for t, n in lst:
            if n not in chain:
                chain.append(n)
        chain.append(v)
        for a, b in zip(chain[:-1], chain[1:]):
            # endpoint T: move the dangling node onto the segment
            g.add_edge(a, b, w)
        for t, n in lst:
            if n in g.xz and n not in g.edge_node:
                ux, uz = g.xz[u]; vx, vz = g.xz[v]
                if g.deg(n) <= 3:
                    g.xz[n] = (ux + (vx - ux) * t, uz + (vz - uz) * t)
    log("snap:", dict(stats))
    return stats


# ----------------------------------------------------------------------------------------------------------------
# Chains
# ----------------------------------------------------------------------------------------------------------------
def fillet_radius(rank, service=None):
    if rank >= 6:
        return 8.0
    if rank == 5:
        return 7.0
    if rank >= 3:
        return 5.5
    if rank == 2:
        return 4.0
    if service in ("parking_aisle", "driveway", "drive-through"):
        return 2.5
    return 3.0


def corner_radius(rank):
    return {9: 120, 8: 90, 7: 60, 6: 45, 5: 35, 4: 25, 3: 18, 2: 12}.get(rank, 8)


def round_corners(P, R, closed=False):
    """Replace polyline corners with tangent arcs (radius R, clamped by segment length)."""
    n = len(P)
    if n < 3:
        return P
    out = [P[0]]
    rng = range(1, n - 1)
    for k in rng:
        a, b, c = P[k - 1], P[k], P[k + 1]
        d1 = b - a; d2 = c - b
        L1 = np.linalg.norm(d1); L2 = np.linalg.norm(d2)
        if L1 < 1e-6 or L2 < 1e-6:
            continue
        d1 /= L1; d2 /= L2
        cosang = float(np.clip(np.dot(d1, d2), -1, 1))
        turn = math.acos(cosang)
        if turn < math.radians(2.0):
            out.append(b)
            continue
        lim1 = L1 * (0.48 if k > 1 else 0.9)
        lim2 = L2 * (0.48 if k < n - 2 else 0.9)
        t = R * math.tan(turn / 2)
        t = min(t, lim1, lim2)
        if t < 0.05:
            out.append(b)
            continue
        r = t / math.tan(turn / 2)
        p1 = b - d1 * t
        p2 = b + d2 * t
        cross = d1[0] * d2[1] - d1[1] * d2[0]
        nrm = np.array([-d1[1], d1[0]]) * (1 if cross > 0 else -1)
        cen = p1 + nrm * r
        a0 = math.atan2(p1[1] - cen[1], p1[0] - cen[0])
        a1 = math.atan2(p2[1] - cen[1], p2[0] - cen[0])
        da = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
        steps = max(2, int(math.ceil(abs(da) * r / 1.5)))
        for s in range(steps + 1):
            aa = a0 + da * s / steps
            out.append(cen + r * np.array([math.cos(aa), math.sin(aa)]))
    out.append(P[-1])
    out = np.array(out)
    keep = np.ones(len(out), bool)
    dd = np.linalg.norm(np.diff(out, axis=0), axis=1)
    keep[1:] = dd > 0.05
    keep[-1] = True
    return out[keep]


def densify(P, step=2.0):
    out = [P[0]]
    for a, b in zip(P[:-1], P[1:]):
        L = np.linalg.norm(b - a)
        k = max(1, int(math.ceil(L / step)))
        for s in range(1, k + 1):
            out.append(a + (b - a) * s / k)
    return np.array(out)


class Chain:
    __slots__ = ("id", "nodes", "edges", "dirs", "P", "s", "hw", "nrm", "seg", "props", "L", "closed", "lvl",
                 "rank", "ends", "trim", "line", "mark_gap", "xwalk_end", "cls", "name", "bridge", "tunnel",
                 "service", "y", "dashes")

    def point(self, s):
        s = np.clip(s, 0, self.L)
        return np.stack([np.interp(s, self.s, self.P[:, 0]), np.interp(s, self.s, self.P[:, 1])], axis=-1)

    def normal(self, s):
        s = np.clip(s, 0, self.L)
        n = np.stack([np.interp(s, self.s, self.nrm[:, 0]), np.interp(s, self.s, self.nrm[:, 1])], axis=-1)
        return n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)

    def halfw(self, s):
        return np.interp(np.clip(s, 0, self.L), self.s, self.hw)

    def prop_at(self, s):
        k = int(np.clip(np.searchsorted(self.s, s, side="right") - 1, 0, len(self.seg) - 1))
        return self.props[self.seg[k]]

    def ribbon(self, sa, sb, extra=0.0, scale=1.0):
        sa = max(0.0, sa); sb = min(self.L, sb)
        if sb - sa < 0.05:
            return None
        inner = (self.s > sa + 1e-3) & (self.s < sb - 1e-3)
        ss = np.concatenate([[sa], self.s[inner], [sb]])
        p = self.point(ss); n = self.normal(ss); h = self.halfw(ss) * scale + extra
        left = p + n * h[:, None]
        right = p - n * h[:, None]
        poly = Polygon(np.vstack([left, right[::-1]]))
        if not poly.is_valid:
            quads = [Polygon([left[i], left[i + 1], right[i + 1], right[i]]) for i in range(len(ss) - 1)]
            quads = [q if q.is_valid else q.buffer(0) for q in quads]
            poly = shapely.union_all(quads)
        return poly

    def offset_line(self, sa, sb, off):
        """Polyline at lateral offset off (float or callable(s)->offset) between sa..sb (driver's right +)."""
        sa = max(0.0, sa); sb = min(self.L, sb)
        if sb - sa < 0.05:
            return None
        inner = (self.s > sa + 1e-3) & (self.s < sb - 1e-3)
        ss = np.concatenate([[sa], self.s[inner], [sb]])
        o = off(ss) if callable(off) else np.full(len(ss), off)
        return self.point(ss) + self.normal(ss) * o[:, None], ss


def build_chains(g, props):
    """Chains through degree-2 nodes with the same level on both sides."""
    def is_break(n):
        if g.deg(n) != 2:
            return True
        lv = node_lvl(g, props, n)
        return len(lv) > 1
    visited = set()
    raw = []
    for n in list(g.xz):
        if g.deg(n) == 0 or not is_break(n):
            continue
        for e in g.adj[n]:
            if e in visited:
                continue
            nodes = [n]; edges = []
            cur, ce = n, e
            while True:
                visited.add(ce)
                edges.append(ce)
                nxt = g.other(ce, cur)
                nodes.append(nxt)
                if is_break(nxt):
                    break
                cand = [x for x in g.adj[nxt] if x != ce]
                if not cand or cand[0] in visited:
                    break
                cur, ce = nxt, cand[0]
            raw.append((nodes, edges, False))
    for e in list(g.edges):  # pure cycles
        if e in visited:
            continue
        u = g.edges[e][0]
        nodes = [u]; edges = []
        cur, ce = u, e
        while ce not in visited:
            visited.add(ce)
            edges.append(ce)
            nxt = g.other(ce, cur)
            nodes.append(nxt)
            cand = [x for x in g.adj[nxt] if x != ce]
            if not cand:
                break
            cur, ce = nxt, cand[0]
        raw.append((nodes, edges, True))
    chains = []
    for nodes, edges, closed in raw:
        c = Chain()
        c.id = len(chains)
        c.nodes = nodes
        c.edges = edges
        c.closed = closed or nodes[0] == nodes[-1]
        c.props = [props[g.edges[e][2]] for e in edges]
        c.dirs = []
        for k, e in enumerate(edges):  # +1 if chain direction == way direction (for oneway)
            u, v, w = g.edges[e]
            c.dirs.append(1 if (u == nodes[k]) else -1)
        P0 = np.array([g.xz[n] for n in nodes], dtype=np.float64)
        ranks = [p["rank"] for p in c.props]
        c.rank = max(ranks)
        c.lvl = collections.Counter(p["lvl"] for p in c.props).most_common(1)[0][0]
        # dominant props by length
        seglen = np.linalg.norm(np.diff(P0, axis=0), axis=1)
        wts = collections.defaultdict(float)
        for p, l in zip(c.props, seglen):
            wts[id(p)] += l
        dom = max(c.props, key=lambda p: wts[id(p)])
        c.cls = dom["hw"]; c.name = dom["name"]; c.service = dom["service"]
        c.bridge = any(p["bridge"] for p in c.props); c.tunnel = all(p["tunnel"] for p in c.props)
        P = round_corners(P0, corner_radius(c.rank)) if len(P0) > 2 else P0
        P = densify(P, 2.0)
        s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
        c.P, c.s, c.L = P, s, float(s[-1])
        # map original vertices onto the new arclength -> segment index for each dense vertex
        line = LineString(P) if len(P) >= 2 else None
        c.line = line
        s_orig = np.array([line.project(Point(q)) for q in P0])
        s_orig[0] = 0.0; s_orig[-1] = c.L
        s_orig = np.maximum.accumulate(s_orig)
        seg = np.clip(np.searchsorted(s_orig, s, side="right") - 1, 0, len(edges) - 1)
        c.seg = seg
        # tangents & normals (driver's right: n = (-tz, tx))
        t = np.zeros_like(P)
        t[1:-1] = P[2:] - P[:-2]
        t[0] = P[1] - P[0]; t[-1] = P[-1] - P[-2]
        if c.closed and len(P) > 2:
            t[0] = t[-1] = P[1] - P[-2]
        t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
        c.nrm = np.stack([-t[:, 1], t[:, 0]], axis=1)
        # width with box-filter tapers on a 1 m resample
        wseg = np.array([p["width"] for p in c.props])
        if c.L > 1.0 and len(set(wseg.tolist())) > 1:
            su = np.arange(0.0, c.L + 1e-9, 1.0)
            segu = np.clip(np.searchsorted(s_orig, su, side="right") - 1, 0, len(edges) - 1)
            wu = wseg[segu]
            k = int(TAPER_M)
            pad = np.concatenate([np.full(k, wu[0]), wu, np.full(k, wu[-1])])
            ker = np.ones(k) / k
            wf = np.convolve(pad, ker, mode="same")[k:-k]
            c.hw = np.interp(s, su, wf) * 0.5
        else:
            c.hw = np.full(len(P), wseg[0] * 0.5)
        c.ends = (nodes[0], nodes[-1])
        c.trim = [0.0, 0.0]
        c.mark_gap = [1.5, 1.5]
        c.xwalk_end = [None, None]
        chains.append(c)
    log("chains", len(chains), "closed", sum(c.closed for c in chains))
    return chains


# ----------------------------------------------------------------------------------------------------------------
# Junctions
# ----------------------------------------------------------------------------------------------------------------
class Junction:
    __slots__ = ("id", "nodes", "legs", "internal", "poly", "signals", "major", "r_f", "center", "lvl")


def leg_line(c, end, length):
    length = min(length, c.L)
    if end == 0:
        pts, _ = c.offset_line(0.0, length, 0.0)
    else:
        pts, _ = c.offset_line(c.L - length, c.L, 0.0)
        pts = pts[::-1]
    return LineString(pts)


def leg_ribbon(c, end, d0, d1, extra=0.0):
    """Ribbon of leg between distances d0..d1 from the junction end."""
    if end == 0:
        return c.ribbon(d0, d1, extra)
    return c.ribbon(c.L - d1, c.L - d0, extra)


def compute_junction(jid, nodes, g, chains, node_chains, ntags):
    nodeset = set(nodes)
    legs = []; internal = []
    seen_int = set()
    for n in nodes:
        for (ci, end) in node_chains.get(n, ()):
            c = chains[ci]
            other = c.ends[1 - end]
            if c.closed and c.ends[0] == c.ends[1] and len(nodeset) == 1:
                legs.append((ci, 0)); legs.append((ci, 1))
                continue
            if other in nodeset and not (c.ends[0] == c.ends[1]):
                if ci not in seen_int:
                    internal.append(ci); seen_int.add(ci)
                continue
            legs.append((ci, end))
    legs = list(dict.fromkeys(legs))
    J = Junction()
    J.id = jid; J.nodes = list(nodes); J.legs = []; J.internal = internal
    J.lvl = 0
    ranks = sorted([chains[ci].rank for ci, _ in legs] + [chains[ci].rank for ci in internal], reverse=True)
    r2 = ranks[1] if len(ranks) > 1 else (ranks[0] if ranks else 1)
    svc = [chains[ci].service for ci, _ in legs]
    J.r_f = fillet_radius(r2, svc[0] if svc and r2 <= 1 else None)
    J.signals = any(ntags.get(n, {}).get("highway") == "traffic_signals" for n in nodes)
    J.major = sum(1 for ci, _ in legs if chains[ci].rank >= 5) >= 2 or (sum(1 for ci, _ in legs if chains[ci].rank >= 4) >= 3)
    pts = np.array([g.xz[n] for n in nodes])
    J.center = pts.mean(axis=0)
    hws = []
    parts = []
    leg_info = []
    max_hw = 0.0
    for ci, end in legs:
        c = chains[ci]
        hw = float(c.halfw(0.0 if end == 0 else c.L))
        max_hw = max(max_hw, hw)
        hws.append(hw)
    for ci in internal:
        max_hw = max(max_hw, float(np.max(chains[ci].hw)))
    r_f = J.r_f
    Lcap = max(25.0, 3.0 * max_hw + 3.0 * r_f)
    for (ci, end), hw in zip(legs, hws):
        c = chains[ci]
        other_is_j = c.ends[1 - end] in JUNCTION_NODES
        Lmax = min(Lcap, (0.45 if other_is_j else 0.9) * c.L)
        if c.closed:
            Lmax = min(Lcap, 0.45 * c.L)
        rib = leg_ribbon(c, end, 0.0, Lmax)
        ln = leg_line(c, end, Lmax)
        leg_info.append({"ci": ci, "end": end, "hw": hw, "Lmax": Lmax, "rib": rib, "line": ln})
        if rib is not None:
            parts.append(rib)
    base_parts = []
    for ci in internal:
        rib = chains[ci].ribbon(0.0, chains[ci].L)
        if rib is not None:
            parts.append(rib)
            base_parts.append(rib)
    min_hw = min(hws) if hws else 2.0
    for n in nodes:
        nb = Point(g.xz[n]).buffer(max(1.0, 0.5 * min_hw + 0.5), quad_segs=8)
        parts.append(nb)
        base_parts.append(nb)
    U = shapely.union_all(parts)
    core = shapely.union_all([Point(g.xz[n]) for n in nodes] + [chains[ci].line for ci in internal if chains[ci].line is not None])
    # Corner fillets are built per pair of angularly adjacent carriageway legs (closing of just those two
    # ribbons), kept only where the fill touches both legs: the polygon is capped at the offset-edge
    # intersections instead of closing the whole cluster (which fused medians, parking aisles and
    # neighbouring legs into one blob). Service / parking legs get a small apron only.
    major_li = [li for li in leg_info if li["rib"] is not None and chains[li["ci"]].rank >= 2]
    minor_li = [li for li in leg_info if li["rib"] is not None and chains[li["ci"]].rank < 2]
    if not major_li:
        major_li, minor_li = minor_li, []
    base = shapely.union_all(base_parts) if base_parts else Polygon()
    fills = []
    if len(major_li) >= 2:
        for li in major_li:
            ln = li["line"]
            p0 = np.array(ln.coords[0])
            pk = np.array(ln.interpolate(min(8.0, ln.length)).coords[0])
            li["ang"] = math.atan2(pk[1] - p0[1], pk[0] - p0[0])
        order = sorted(major_li, key=lambda li: li["ang"])
        npair = 1 if len(order) == 2 else len(order)
        for k in range(npair):
            a = order[k]; b = order[(k + 1) % len(order)]
            gap = (b["ang"] - a["ang"]) % (2 * math.pi)
            if len(order) > 2 and gap < math.radians(20.0):
                continue  # parallel carriageways / shallow merge: no fillet (keeps the median/gore)
            pu = shapely.union_all([a["rib"], b["rib"], base])
            cl = pu.buffer(r_f, quad_segs=8).buffer(-r_f, quad_segs=8).difference(pu)
            if cl.is_empty:
                continue
            rr = max(a["hw"], b["hw"]) + r_f + 1.5
            cl = cl.intersection(core.buffer(rr, quad_segs=8))
            for q in shapely.get_parts(cl):
                if q.geom_type != "Polygon" or q.area < 0.05:
                    continue
                if q.distance(a["rib"]) < 0.05 and q.distance(b["rib"]) < 0.05:
                    fills.append(q)
    if minor_li:
        Umaj = shapely.union_all([li["rib"] for li in major_li] + [base])
        for li in minor_li:
            c = chains[li["ci"]]
            rs = min(r_f, 3.0)
            pu = shapely.union_all([li["rib"], Umaj])
            cl = pu.buffer(rs, quad_segs=6).buffer(-rs, quad_segs=6).difference(pu)
            if cl.is_empty:
                continue
            nxz = g.xz[c.ends[li["end"]]]
            cl = cl.intersection(Point(nxz).buffer(li["hw"] + rs + max_hw, quad_segs=8))
            for q in shapely.get_parts(cl):
                if q.geom_type == "Polygon" and q.area > 0.05 and q.distance(li["rib"]) < 0.05:
                    fills.append(q)
    full = shapely.make_valid(shapely.union_all([U] + [shapely.make_valid(f) for f in fills])).buffer(0)
    # trim distance per leg
    for li in leg_info:
        if li["rib"] is not None and "ang" not in li:
            ln_ = li["line"]
            p0_ = np.array(ln_.coords[0]); pk_ = np.array(ln_.interpolate(min(8.0, ln_.length)).coords[0])
            li["ang"] = math.atan2(pk_[1] - p0_[1], pk_[0] - p0_[0])
    for li in leg_info:
        if li["rib"] is not None:
            # far heading (25 m) for the parallel-carriageway test: dual-carriageway legs often splay
            # within the first few metres at the junction node but run side by side beyond it
            ln_ = li["line"]
            p0_ = np.array(ln_.coords[0]); pk_ = np.array(ln_.interpolate(min(25.0, ln_.length)).coords[0])
            li["ang_far"] = math.atan2(pk_[1] - p0_[1], pk_[0] - p0_[0])
    for li in leg_info:
        if li["rib"] is None:
            li["d"] = 0.0
            continue
        ln = li["line"]
        Kbuf = leg_ribbon(chains[li["ci"]], li["end"], 0.0, li["Lmax"], extra=0.3)
        # side-by-side carriageways leaving the junction together (dual carriageway with no / a thin
        # median) touch along their whole length; that contact is not junction geometry
        par = [o["rib"] for o in leg_info if o is not li and o["rib"] is not None and
               min(abs(((o["ang"] - li["ang"] + math.pi) % (2 * math.pi)) - math.pi),
                   abs(((o["ang_far"] - li["ang_far"] + math.pi) % (2 * math.pi)) - math.pi)) < math.radians(12.0)]
        base_full = full
        if par:
            try:
                # buffered: `full` is make_valid/buffer(0)-ed, so the bare ribs leave hairline slivers along
                # the contact line that would still read as foreign all the way to Lmax
                base_full = full.difference(shapely.union_all(par).buffer(0.4, quad_segs=2).difference(li["rib"].buffer(0.05)))
            except shapely.errors.GEOSException:
                base_full = full
        try:
            foreign = base_full.difference(li["rib"]).intersection(Kbuf)
        except shapely.errors.GEOSException:
            foreign = base_full.buffer(0.001).difference(li["rib"].buffer(0)).intersection(Kbuf.buffer(0))
        d = 0.0
        if par and not foreign.is_empty:
            # (only for legs with a side-by-side parallel carriageway, where the contact line leaves the
            # slivers; elsewhere the geometry is left exactly as before to keep junction merging stable)
            # morphological opening: drop hairline slivers (< ~15 cm) that make_valid/buffer(0) leaves
            # along rib edges; they otherwise drag the trim out to Lmax on long legs
            try:
                fv_ = shapely.make_valid(foreign)
                op_ = fv_.buffer(-0.08, quad_segs=2).buffer(0.08, quad_segs=2)
                try:
                    # intersected with the original so the opening can never grow it (rounded corners
                    # would otherwise leak far-end overlap past the Lmax filter below)
                    op_ = op_.intersection(fv_)
                except shapely.errors.GEOSException:
                    pass
                # keep areal parts only (the intersection can return boundary lines along the contact)
                op_ = [q for q in shapely.get_parts(op_) if q.geom_type in ("Polygon", "MultiPolygon") and q.area > 0.02]
                foreign = shapely.union_all(op_) if op_ else Polygon()
            except shapely.errors.GEOSException:
                pass
        if not foreign.is_empty:
            fs = shapely.segmentize(foreign, 0.5)
            co = shapely.get_coordinates(fs)
            if len(co):
                proj = shapely.line_locate_point(ln, shapely.points(co))
                # ignore foreign stuff at the far end of the leg (another junction's leg overlap)
                proj = proj[proj < li["Lmax"] - 0.6]
                if len(proj):
                    d = float(proj.max())
        # floor: a leg whose node carries an internal link (merged dual-carriageway crossing) must at
        # least clear that link's footprint, even when the link lies entirely inside the ribbons
        n_ = chains[li["ci"]].ends[li["end"]]
        for ci_ in (internal if par else ()):
            if n_ in chains[ci_].ends:
                d = max(d, float(chains[ci_].halfw(0.0)) + 1.0)
        li["d"] = float(min(max(d + 0.3, 0.6), li["Lmax"]))
    cutters = []
    for li in leg_info:
        if li["rib"] is None or li["d"] >= li["Lmax"] - 0.01:
            continue
        cut = leg_ribbon(chains[li["ci"]], li["end"], li["d"], li["Lmax"] + 0.5, extra=0.35)
        if cut is not None:
            cutters.append(cut)
    poly = full.difference(shapely.union_all(cutters)) if cutters else full
    # keep the parts that touch the junction core
    if poly.geom_type == "MultiPolygon" or poly.geom_type == "GeometryCollection":
        keep = [p for p in shapely.get_parts(poly) if p.geom_type == "Polygon" and p.intersects(core.buffer(max_hw + 0.5))]
        poly = shapely.union_all(keep) if keep else Polygon()
    J.poly = poly
    J.legs = leg_info
    return J


JUNCTION_NODES: set = set()


def build_junctions(g, chains, ntags):
    global JUNCTION_NODES
    node_chains = collections.defaultdict(list)
    for c in chains:
        node_chains[c.ends[0]].append((c.id, 0))
        node_chains[c.ends[1]].append((c.id, 1))
    jn = [n for n, lst in node_chains.items() if len(lst) >= 3 and not g.edge_node.__contains__(n)]
    # junctions are at level-0 nodes (or any level node with degree>=3)
    JUNCTION_NODES = set(jn)
    parent = {n: n for n in jn}

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    clusters = None
    for it in range(4):
        groups = collections.defaultdict(list)
        for n in jn:
            groups[find(n)].append(n)
        juncs = {}
        node_j = {}
        for k, (root, nodes) in enumerate(groups.items()):
            J = compute_junction(k, nodes, g, chains, node_chains, ntags)
            juncs[root] = J
            for n in nodes:
                node_j[n] = root
        merged = 0
        for c in chains:
            a, b = c.ends
            if a not in node_j or b not in node_j:
                continue
            ra, rb = find(a), find(b)
            if ra == rb:
                continue
            if c.rank <= 1:
                continue  # service / parking aisles never fuse junctions (they get an apron at the mouth)
            Ja, Jb = juncs[ra], juncs[rb]
            da = next((li["d"] for li in Ja.legs if li["ci"] == c.id and li["end"] == 0), 0.0)
            db = next((li["d"] for li in Jb.legs if li["ci"] == c.id and li["end"] == 1), 0.0)
            if c.L - (da + db) < 3.0 or c.L < 8.0:
                pa = np.array([g.xz[n] for n in Ja.nodes + Jb.nodes])
                ext = np.max(np.linalg.norm(pa[:, None] - pa[None], axis=-1))
                if ext <= 80.0:
                    parent[rb] = ra
                    merged += 1
        log("junction pass", it, "junctions", len(juncs), "merged", merged)
        clusters = juncs
        if merged == 0:
            break
    J_list = list(clusters.values())
    for k, J in enumerate(J_list):
        J.id = k
        for li in J.legs:
            c = chains[li["ci"]]
            c.trim[li["end"]] = max(c.trim[li["end"]], li["d"])
    # junction level: the level of the majority of legs
    for J in J_list:
        lv = collections.Counter(chains[li["ci"]].lvl for li in J.legs)
        J.lvl = lv.most_common(1)[0][0] if lv else 0
    internal = set()
    for J in J_list:
        internal.update(J.internal)
    return J_list, internal, node_chains


# ----------------------------------------------------------------------------------------------------------------
# Draping: clip polygons to the terrain grid triangles
# ----------------------------------------------------------------------------------------------------------------
def grid_tris(poly, T):
    """Return (m,3,2) triangles covering poly, each inside exactly one terrain grid triangle, CCW in (x,z)."""
    if poly is None or poly.is_empty:
        return np.zeros((0, 3, 2))
    out = []
    minx, minz, maxx, maxz = poly.bounds
    sp = T.sp
    i0 = int(math.floor((minx - T.x0) / sp)); i1 = int(math.floor((maxx - T.x0) / sp))
    j0 = int(math.floor((minz - T.z0) / sp)); j1 = int(math.floor((maxz - T.z0) / sp))
    I, J = np.meshgrid(np.arange(i0, i1 + 1), np.arange(j0, j1 + 1))
    I = I.ravel(); J = J.ravel()
    if getattr(T, "K", None) is not None:
        bi, bj, bk = T.blocks(I, J)
        key = np.unique(np.stack([bi, bj, bk], 1), axis=0)
        I, J, KK = key[:, 0], key[:, 1], key[:, 2]
    else:
        KK = np.ones(len(I), np.int64)
    xa = T.x0 + I * sp; za = T.z0 + J * sp
    xb = xa + KK * sp; zb = za + KK * sp
    boxes = shapely.box(xa, za, xb, zb)
    shapely.prepare(poly)
    hit = shapely.intersects(poly, boxes)
    inside = np.zeros(len(boxes), bool)
    inside[hit] = shapely.contains_properly(poly, boxes[hit])
    edge = hit & ~inside
    # full cells: two triangles A B D / A D C  (A=(xa,za) B=(xb,za) C=(xa,zb) D=(xb,zb))
    if inside.any():
        A = np.stack([xa[inside], za[inside]], -1); B = np.stack([xb[inside], za[inside]], -1)
        Cc = np.stack([xa[inside], zb[inside]], -1); D = np.stack([xb[inside], zb[inside]], -1)
        out.append(np.stack([A, B, D], 1))
        out.append(np.stack([A, D, Cc], 1))
    if edge.any():
        A = np.stack([xa[edge], za[edge]], -1); B = np.stack([xb[edge], za[edge]], -1)
        Cc = np.stack([xa[edge], zb[edge]], -1); D = np.stack([xb[edge], zb[edge]], -1)
        t1 = shapely.polygons(np.stack([A, B, D, A], 1))
        t2 = shapely.polygons(np.stack([A, D, Cc, A], 1))
        tt = np.concatenate([t1, t2])
        inter = shapely.intersection(tt, poly)
        parts = shapely.get_parts(inter)
        parts = parts[(shapely.get_type_id(parts) == 3)]
        if len(parts):
            parts = parts[shapely.area(parts) > 1e-6]
        if len(parts):
            # convex parts with 3 vertices: direct; else constrained delaunay
            nco = shapely.get_num_coordinates(parts)
            nint = shapely.get_num_interior_rings(parts)
            simple = (nco == 4) & (nint == 0)
            if simple.any():
                co = shapely.get_coordinates(parts[simple]).reshape(-1, 4, 2)[:, :3]
                out.append(co)
            rest = parts[~simple]
            if len(rest):
                tri = shapely.constrained_delaunay_triangles(rest)
                tp = shapely.get_parts(tri)
                tp = tp[shapely.get_type_id(tp) == 3]
                if len(tp):
                    co = shapely.get_coordinates(tp).reshape(-1, 4, 2)[:, :3]
                    out.append(co)
    if not out:
        return np.zeros((0, 3, 2))
    tris = np.concatenate(out)
    # orientation: positive signed area in (x,z) == Godot front face looking down
    a = (tris[:, 1, 0] - tris[:, 0, 0]) * (tris[:, 2, 1] - tris[:, 0, 1]) - (tris[:, 2, 0] - tris[:, 0, 0]) * (tris[:, 1, 1] - tris[:, 0, 1])
    keep = np.abs(a) > 1e-7
    tris = tris[keep]; a = a[keep]
    flip = a < 0
    tris[flip] = tris[flip][:, [0, 2, 1]]
    return tris


def weld(tris):
    """(m,3,2) -> (verts (n,2), idx (m*3,))"""
    flat = tris.reshape(-1, 2)
    q = np.round(flat * 2000.0).astype(np.int64)
    key = q[:, 0] * 1_000_003 + q[:, 1]
    uniq, inv = np.unique(key, return_inverse=True)
    first = np.zeros(len(uniq), np.int64)
    first[inv[::-1]] = np.arange(len(inv))[::-1]
    return flat[first], inv.astype(np.uint32)


class Sink:
    """Collects triangles per (chunk, layer)."""

    def __init__(self):
        self.data = collections.defaultdict(lambda: collections.defaultdict(list))

    def add(self, layer, pos, nrm, uv, uv2, idx):
        if len(idx) == 0:
            return
        idx = idx.reshape(-1, 3)
        cen = pos[idx].mean(axis=1)
        cx = np.floor(cen[:, 0] / CHUNK).astype(np.int64)
        cz = np.floor(cen[:, 2] / CHUNK).astype(np.int64)
        key = cx * 100000 + cz
        for k in np.unique(key):
            sel = idx[key == k]
            used, inv = np.unique(sel.ravel(), return_inverse=True)
            ccx = int(np.floor(cen[key == k][0, 0] / CHUNK)); ccz = int(np.floor(cen[key == k][0, 2] / CHUNK))
            self.data[(ccx, ccz)][layer].append((pos[used], nrm[used], uv[used], uv2[used], inv.astype(np.uint32)))

    def write(self, out_dir):
        os.makedirs(out_dir, exist_ok=True)
        for f in os.listdir(out_dir):
            if f.startswith("chunk_") and f.endswith(".bin"):
                os.remove(os.path.join(out_dir, f))
        index = []
        total = collections.Counter()
        for (cx, cz), layers in sorted(self.data.items()):
            ox, oz = (cx + 0.5) * CHUNK, (cz + 0.5) * CHUNK
            heads = []; blobs = []
            info = {}
            for lid in sorted(layers):
                P = []; N = []; U = []; U2 = []; I = []
                base = 0
                for pos, nrm, uv, uv2, idx in layers[lid]:
                    P.append(pos); N.append(nrm); U.append(uv); U2.append(uv2); I.append(idx + base)
                    base += len(pos)
                P = np.concatenate(P).astype(np.float64)
                P[:, 0] -= ox; P[:, 2] -= oz
                P = P.astype("<f4"); N = np.concatenate(N).astype("<f4")
                U = np.concatenate(U).astype("<f4"); U2 = np.concatenate(U2).astype("<f4")
                I = np.concatenate(I).astype("<u4")
                heads.append(struct.pack("<3I6f", lid, len(P), len(I), *P.min(0), *P.max(0)))
                blobs += [P.tobytes(), N.tobytes(), U.tobytes(), U2.tobytes(), I.tobytes()]
                info[LAYER_NAMES[lid]] = int(len(I) // 3)
                total[LAYER_NAMES[lid]] += len(I) // 3
            fn = "chunk_%d_%d.bin" % (cx, cz)
            raw = b"QRD1" + struct.pack("<2I", 1, len(heads)) + b"".join(heads) + b"".join(blobs)
            with open(os.path.join(out_dir, fn), "wb") as f:
                # QRDZ wrapper: magic, u32 uncompressed size, gzip(QRD1 bytes) -> PackedByteArray.decompress(GZIP)
                f.write(b"QRDZ" + struct.pack("<I", len(raw)) + gzip.compress(raw, compresslevel=9, mtime=0))
            index.append({"cx": cx, "cz": cz, "file": fn, "center": [ox, 0.0, oz], "tris": info})
        return index, total


# ----------------------------------------------------------------------------------------------------------------
# Main bake
# ----------------------------------------------------------------------------------------------------------------
def main():
    global OUT
    args = sys.argv[1:]
    if "--out" in args:  # bake into a temp dir (swap into data/purdue/roads afterwards)
        OUT = os.path.abspath(args[args.index("--out") + 1])
    if "--fetch" in args or not os.path.exists(os.path.join(CACHE, "osm_roads_ext.json")):
        try:
            fetch_ext(force="--fetch" in args)
        except Exception as e:  # noqa: BLE001
            log("fetch failed (offline?) -> in-bbox data only:", e)
    T = Terrain()
    T.build_adaptive()
    bbox = geo.bbox_world_rect()
    clip = (T.x0 + CLIP_INSET, T.z0 + CLIP_INSET, T.x1 - CLIP_INSET, T.z1 - CLIP_INSET)
    clip_poly = box(*clip)
    log("clip rect", clip, "bbox", bbox)

    def fade(x, z):
        # Full strength everywhere inside the near clip rect; only the last FADE_LEN metres dither out,
        # where the far-road LOD (far_roads.bin, CampusFarLodBuilder) takes over with a 2 m overlap.
        x = np.asarray(x, np.float64); z = np.asarray(z, np.float64)
        d = np.minimum.reduce([x - clip[0], clip[2] - x, z - clip[1], clip[3] - z])
        return np.clip(d / FADE_LEN, 0.0, 1.0)
    _FADE[0] = fade

    ways, node_xz, ntags, ped = load_osm()
    g, props = build_graph(ways, node_xz, clip, bbox)
    snap_stats = snap_graph(g, props)
    chains = build_chains(g, props)
    juncs, internal, node_chains = build_junctions(g, chains, ntags)
    log("junctions", len(juncs), "internal chains", len(internal))

    # ------------------------------------------------------------------ surface pieces (level 0)
    pieces = []  # dict(kind, poly, chain/junction, rank)
    for J in juncs:
        if J.poly is None or J.poly.is_empty or J.lvl != 0:
            continue
        pieces.append({"kind": "J", "poly": J.poly, "j": J.id, "rank": 100})
    turning = []
    for c in chains:
        if c.id in internal or c.tunnel or c.lvl != 0:
            continue
        rib = c.ribbon(c.trim[0], c.L - c.trim[1])
        if rib is None or rib.is_empty:
            continue
        pieces.append({"kind": "C", "poly": rib, "c": c.id, "rank": c.rank})
        for end in (0, 1):
            n = c.ends[end]
            if g.deg(n) == 1 and ntags.get(n, {}).get("highway") == "turning_circle":
                r = max(float(c.halfw(0 if end == 0 else c.L)) + 3.0, 7.0)
                turning.append(Point(g.xz[n]).buffer(r, quad_segs=10))
    for tc in turning:
        pieces.append({"kind": "F", "poly": tc, "rank": 0})
    pieces.sort(key=lambda p: -p["rank"])
    # disjoint by sequential difference (grid hash of placed polys)
    placed = []
    cell = 120.0
    hashmap = collections.defaultdict(list)
    for p in pieces:
        poly = p["poly"].intersection(clip_poly)
        if poly.is_empty:
            continue
        x0, z0, x1, z1 = poly.bounds
        keys = [(i, j) for i in range(int(x0 // cell), int(x1 // cell) + 1) for j in range(int(z0 // cell), int(z1 // cell) + 1)]
        cand = {k for kk in keys for k in hashmap[kk]}
        if cand:
            prev = shapely.union_all([placed[k]["poly"] for k in cand])
            if poly.intersects(prev):
                poly = poly.difference(prev)
        poly = shapely.make_valid(poly)
        polys = [q for q in shapely.get_parts(poly) if q.geom_type == "Polygon" and q.area > 0.01]
        if not polys:
            continue
        p["poly"] = shapely.union_all(polys) if len(polys) > 1 else polys[0]
        idx = len(placed)
        placed.append(p)
        for kk in keys:
            hashmap[kk].append(idx)
    surface = shapely.union_all([p["poly"] for p in placed])
    closed = surface.buffer(0.75, quad_segs=4).buffer(-0.75, quad_segs=4)
    fill = closed.difference(surface)
    nfill = 0
    for q in shapely.get_parts(fill):
        if q.geom_type == "Polygon" and 0.02 < q.area < 60.0:
            placed.append({"kind": "F", "poly": q, "rank": 0})
            nfill += 1
    surface = shapely.union_all([p["poly"] for p in placed])
    log("surface pieces", len(placed), "fills", nfill, "area m2", round(surface.area))

    sink = Sink()
    tri_area_sum = 0.0

    def emit_draped(layer, tris, lift, uvfun):
        nonlocal tri_area_sum
        if len(tris) == 0:
            return
        v2, idx = weld(tris)
        y = T.hs(v2[:, 0], v2[:, 1]) + lift
        pos = np.column_stack([v2[:, 0], y, v2[:, 1]])
        nrm = T.normal(v2[:, 0], v2[:, 1])
        uv, uv2 = uvfun(v2)
        sink.add(layer, pos, nrm, uv, uv2, idx)

    def chain_uv(c):
        def f(v2):
            pts = shapely.points(v2)
            s = shapely.line_locate_point(c.line, pts)
            q = c.point(s)
            n = c.normal(s)
            lat = np.sum((v2 - q) * n, axis=1)
            uv = np.column_stack([s, lat])
            uv2 = np.column_stack([c.halfw(s), fade(v2[:, 0], v2[:, 1])])
            return uv, uv2
        return f

    def world_uv(v2):
        return v2.copy(), np.column_stack([np.zeros(len(v2)), fade(v2[:, 0], v2[:, 1])])

    for p in placed:
        tris = grid_tris(p["poly"], T)
        a = 0.5 * np.abs((tris[:, 1, 0] - tris[:, 0, 0]) * (tris[:, 2, 1] - tris[:, 0, 1]) - (tris[:, 2, 0] - tris[:, 0, 0]) * (tris[:, 1, 1] - tris[:, 0, 1]))
        tri_area_sum += float(a.sum())
        emit_draped(L_ASPHALT, tris, LIFT_ROAD, chain_uv(chains[p["c"]]) if p["kind"] == "C" else world_uv)
    log("asphalt draped; union area %.0f  tri area %.0f  (%.3f%%)" % (surface.area, tri_area_sum, 100 * (tri_area_sum / max(surface.area, 1) - 1)))

    # ------------------------------------------------------------------ crossings
    lvl0 = [c for c in chains if c.lvl == 0 and not c.tunnel and c.id not in internal]
    chain_tree = STRtree([c.line for c in lvl0])
    jpolys = [J.poly for J in juncs if J.poly is not None and not J.poly.is_empty]
    jtree = STRtree(jpolys) if jpolys else None
    xwalks = []  # dict(c, s, band(poly), marked, kind)
    curb_breaks = []  # geometries where curbs are dropped

    def marked_crossing(t):
        cr = t.get("crossing"); mk = t.get("crossing:markings")
        if mk == "no" or cr in ("unmarked", "no"):
            return False
        return cr in ("marked", "zebra", "traffic_signals", "uncontrolled") or (mk not in (None, "no"))

    for w in ped:
        pts = [g.xz.get(n) or node_xz.get(n) for n in w["nodes"]]
        if any(p is None for p in pts):
            continue
        ln = LineString(pts)
        t = w["tags"]
        is_cross = t.get("footway") == "crossing" or t.get("cycleway") == "crossing" or t.get("path") == "crossing" or t.get("crossing")
        if not ln.intersects(surface):
            continue
        # curb ramps wherever a pedestrian way enters the road surface
        bd = ln.intersection(surface.boundary)
        if not bd.is_empty:
            curb_breaks.append(bd.buffer(1.7))
        if not is_cross:
            continue
        for k in chain_tree.query(ln):
            c = lvl0[k]
            if c.rank <= 1 and c.service in ("parking_aisle", "driveway"):
                continue
            ip = ln.intersection(c.line)
            for pt in shapely.get_parts(ip):
                if pt.geom_type != "Point":
                    continue
                s = c.line.project(pt)
                xwalks.append({"c": c.id, "s": float(s), "line": ln, "marked": marked_crossing(t), "src": "osm"})
    # crossing nodes on roads without a crossing way
    for n, t in ntags.items():
        if t.get("highway") != "crossing" or n not in g.xz or g.deg(n) == 0:
            continue
        if not marked_crossing(t):
            continue
        p = Point(g.xz[n])
        for k in chain_tree.query(p.buffer(0.5)):
            c = lvl0[k]
            if c.line.distance(p) < 0.5:
                s = c.line.project(p)
                if not any(x["c"] == c.id and abs(x["s"] - s) < 8.0 for x in xwalks):
                    xwalks.append({"c": c.id, "s": float(s), "line": None, "marked": True, "src": "node"})
                break
    # junction legs: OSM crossings drawn inside / just behind the junction move to the leg mouth
    # (perpendicular, set back from the junction edge); signalised / major junctions get synthetic
    # crosswalks on every leg that lacks one.
    nsyn = 0
    nsnap = 0
    for J in juncs:
        if J.lvl != 0:
            continue
        for li in J.legs:
            c = chains[li["ci"]]
            if c.id in internal or c.lvl != 0:
                continue
            d = max(li["d"], c.trim[li["end"]])
            cw_ = 3.0 if c.rank >= 3 else 2.5
            s_c = d + 0.6 + cw_ / 2
            avail = c.L - c.trim[0] - c.trim[1]
            s = s_c if li["end"] == 0 else c.L - s_c
            exist = [x for x in xwalks if x["c"] == c.id and (x["s"] if li["end"] == 0 else c.L - x["s"]) < min(d + 12.0, 0.5 * c.L)]
            if exist and avail >= 6.0:
                for x in exist:
                    if abs(x["s"] - s) > 0.05:
                        nsnap += 1
                    x["s"] = float(s)
                    x["line"] = None
                    if J.signals or J.major:
                        x["leg"] = (J.id, li["end"])
                continue
            if not (J.signals or J.major) or c.rank <= 1 or avail < 8.0:
                continue
            xwalks.append({"c": c.id, "s": float(s), "line": None, "marked": True, "src": "junction", "leg": (J.id, li["end"])})
            nsyn += 1
    log("crosswalks snapped to leg mouths", nsnap)
    # dedupe per chain
    xw2 = []
    for x in sorted(xwalks, key=lambda x: (x["c"], 0 if x["src"] == "osm" else 1, x["s"])):
        if any(y["c"] == x["c"] and abs(y["s"] - x["s"]) < 7.0 for y in xw2):
            continue
        xw2.append(x)
    xwalks = xw2
    log("crosswalks", len(xwalks), "marked", sum(x["marked"] for x in xwalks), "synthetic", nsyn)

    # crosswalk geometry
    surf_in = surface.buffer(-0.25)
    jzone = shapely.union_all(jpolys).buffer(0.3) if jpolys else Polygon()
    xw_zones = []
    xw_bars = []
    stop_bars = []
    for x in xwalks:
        c = chains[x["c"]]
        s = x["s"]
        p = c.point(s); n = c.normal(s)
        tng = np.array([n[1], -n[0]])
        hw = float(c.halfw(s))
        cw = 3.0 if c.rank >= 3 else 2.5
        if False:  # always perpendicular to the leg (OSM crossing ways are often drawn diagonally)
            ln = x["line"]
            # extend the crossing way across the full road
            co = np.array(ln.coords)
            d0 = co[0] - co[1]; d1 = co[-1] - co[-2]
            d0 /= max(np.linalg.norm(d0), 1e-9); d1 /= max(np.linalg.norm(d1), 1e-9)
            ext = LineString(np.vstack([co[0] + d0 * 12, co, co[-1] + d1 * 12]))
            band = ext.buffer(cw / 2, cap_style="flat")
            # limit to the vicinity of the chain crossing point
            band = band.intersection(Point(p).buffer(hw + 6.0))
        else:
            q = [p + n * (hw + 1) + tng * cw / 2, p + n * (hw + 1) - tng * cw / 2, p - n * (hw + 1) - tng * cw / 2, p - n * (hw + 1) + tng * cw / 2]
            band = Polygon(q)
        band = band.intersection(surface)
        if band.is_empty:
            continue
        curb_breaks.append(band.buffer(0.3))
        xw_zones.append(band)
        x["band"] = band
        if not x["marked"]:
            continue
        # continental bars parallel to the road direction, 0.6 m wide, 1.2 m pitch
        bars = []
        nb = int(math.ceil((hw + 1.0) / 1.2))
        for k in range(-nb, nb + 1):
            o = k * 1.2
            cpt = p + n * o
            bars.append(Polygon([cpt + n * 0.3 + tng * 10, cpt + n * 0.3 - tng * 10, cpt - n * 0.3 - tng * 10, cpt - n * 0.3 + tng * 10]))
        bars_u = shapely.union_all(bars).intersection(band).intersection(surf_in).difference(jzone)
        if not bars_u.is_empty:
            xw_bars.append((bars_u, c, x))
        # stop bar behind a junction-leg crosswalk (inbound half)
        if "leg" in x:
            jid, end = x["leg"]
            away = 1.0 if end == 0 else -1.0  # chain s direction pointing away from the junction
            s_stop = s + away * (cw / 2 + 1.2 + 0.225)
            if 0 < s_stop < c.L:
                pr = c.prop_at(s_stop)
                k_seg = int(np.clip(np.searchsorted(c.s, s_stop) - 1, 0, len(c.seg) - 1))
                cdir = c.dirs[c.seg[k_seg]]
                hw2 = float(c.halfw(s_stop))
                # inbound travel direction along chain: toward the junction = -away
                inbound = -away
                ow = pr["oneway"] * cdir  # +1 travel along chain, -1 against, 0 two-way
                if ow == 0:
                    # driver's right of inbound traffic: + side if inbound == +1 else - side
                    lo, hi = (0.15, hw2 - 0.3) if inbound > 0 else (-(hw2 - 0.3), -0.15)
                elif ow == inbound:
                    lo, hi = -(hw2 - 0.3), hw2 - 0.3
                else:
                    lo = hi = None
                if lo is not None and hi - lo > 1.0:
                    sp_ = c.point(s_stop); sn = c.normal(s_stop); st = np.array([sn[1], -sn[0]])
                    sb = Polygon([sp_ + sn * hi + st * 0.225, sp_ + sn * hi - st * 0.225, sp_ + sn * lo - st * 0.225, sp_ + sn * lo + st * 0.225])
                    sb_in = sb.intersection(surf_in)
                    sb = sb_in.difference(jzone)
                    # a bar that a neighbouring junction clips heavily is dropped, not left as a remnant
                    if not sb.is_empty and sb.area >= 0.75 * max(sb_in.area, 1e-6):
                        stop_bars.append((sb, c))
                        gap = (s_stop if end == 0 else c.L - s_stop) + 0.6
                        c.mark_gap[end] = max(c.mark_gap[end], gap - c.trim[end])
            continue
        # mid-block or non-leg crossing: markings stop around it
    xw_union = shapely.union_all(xw_zones).buffer(1.0) if xw_zones else Polygon()
    log("crosswalk bars", len(xw_bars), "stop bars", len(stop_bars))

    def emit_marking(layer, poly, c, lift=LIFT_MARK):
        tris = grid_tris(poly, T)
        emit_draped(layer, tris, lift, chain_uv(c) if c is not None else world_uv)

    for bars_u, c, x in xw_bars:
        emit_marking(L_XWALK, bars_u, c)
    for sb, c in stop_bars:
        emit_marking(L_WHITE, sb, c)

    # ------------------------------------------------------------------ lane markings
    jexcl = shapely.union_all(jpolys).buffer(0.8) if jpolys else Polygon()
    shapely.prepare(jexcl)
    nlines = collections.Counter()
    yc_end = {}  # (chain id, end) -> s where its double-yellow centre line ends (junction side)
    for c in chains:
        c.dashes = []
    for c in chains:
        if c.id in internal or c.lvl < 0 or c.tunnel or c.rank <= 1:
            continue
        sa = c.trim[0] + c.mark_gap[0]
        sb = c.L - c.trim[1] - c.mark_gap[1]
        # short links between two junctions (both ends trimmed) read as junction interior: no markings
        if sb - sa < (12.0 if (c.trim[0] > 0.0 and c.trim[1] > 0.0 and c.L < 40.0) else 4.0):
            continue
        # runs of constant marking config
        runs = []
        cur = None
        for k in range(len(c.s) - 1):
            pr = c.props[c.seg[k]]
            key = (id(pr), c.dirs[c.seg[k]])
            if cur is None or cur[0] != key:
                cur = [key, c.s[k], c.s[k + 1], pr, c.dirs[c.seg[k]]]
                runs.append(cur)
            else:
                cur[2] = c.s[k + 1]
        white = []; yellow = []
        for _, r0, r1, pr, cdir in runs:
            r0 = max(r0, sa); r1 = min(r1, sb)
            if r1 - r0 < 2.0:
                continue
            base = pr["base"]; rank = pr["rank"]
            ow = pr["oneway"] * cdir
            n = pr["lanes"]
            hwf = lambda ss: c.halfw(ss)  # noqa: E731
            lane_area = lambda ss: np.maximum(2 * c.halfw(ss) - pr["extra"], 2.6)  # noqa: E731
            sig = any(k in (pr["name"] or "") for k in SIGNIFICANT_NAMES)
            want_center = ow == 0 and (rank >= 5 or (rank == 4 and (pr["lanes_tagged"] or sig)) or
                                       (rank == 3 and (sig or (pr["lanes_tagged"] and n >= 3))) or
                                       (pr["hw"].endswith("_link") and n >= 2))
            want_edges = rank >= 6
            if ow == 0:
                nf = pr["lf"] if pr["lf"] is not None else None
                nbk = pr["lb"] if pr["lb"] is not None else None
                twltl = False
                if nf is None or nbk is None:
                    if n >= 3 and n % 2 == 1:
                        twltl = True
                        nf = nbk = (n - 1) // 2
                    else:
                        nf = max(1, n // 2); nbk = max(1, n - nf)
                lw = lambda ss: lane_area(ss) / max(n, 1)  # noqa: E731
                if want_center:
                    if twltl:
                        for sgn in (1, -1):
                            yellow.append(("solid", r0, r1, lambda ss, sgn=sgn: sgn * (lw(ss) / 2 + 0.08), 0.12))
                            yellow.append(("dash", r0, r1, lambda ss, sgn=sgn: sgn * (lw(ss) / 2 - 0.12), 0.12))
                        nlines["twltl"] += 1
                    else:
                        yellow.append(("solid", r0, r1, lambda ss: 0.11 + 0 * ss, 0.11))
                        yellow.append(("solid", r0, r1, lambda ss: -0.11 + 0 * ss, 0.11))
                        nlines["double_yellow"] += 1
                        if r0 <= sa + 0.01:
                            yc_end[(c.id, 0)] = sa
                        if r1 >= sb - 0.01:
                            yc_end[(c.id, 1)] = sb
                if want_center or rank >= 5:
                    c0 = (lambda ss: lw(ss) / 2) if twltl else (lambda ss: 0 * ss)
                    for k in range(1, nf):
                        white.append(("dash", r0, r1, lambda ss, k=k, c0=c0: c0(ss) + k * lw(ss), 0.12))
                        nlines["lane_dash"] += 1
                    for k in range(1, nbk):
                        white.append(("dash", r0, r1, lambda ss, k=k, c0=c0: -(c0(ss) + k * lw(ss)), 0.12))
                        nlines["lane_dash"] += 1
                if want_edges:
                    white.append(("solid", r0, r1, lambda ss: hwf(ss) - 0.45, 0.12))
                    white.append(("solid", r0, r1, lambda ss: -(hwf(ss) - 0.45), 0.12))
                    nlines["edge"] += 2
            else:
                lw = lambda ss: lane_area(ss) / max(n, 1)  # noqa: E731
                left = -ow  # driver's left side sign (lateral + = driver's right of chain direction)
                if n >= 2 and rank >= 3:
                    for k in range(1, n):
                        white.append(("dash", r0, r1, lambda ss, k=k: (-n / 2 + k) * lw(ss) * ow, 0.12))
                        nlines["lane_dash"] += 1
                if rank >= 6:
                    yellow.append(("solid", r0, r1, lambda ss, left=left: left * (hwf(ss) - 0.45), 0.12))
                    white.append(("solid", r0, r1, lambda ss, left=left: -left * (hwf(ss) - 0.45), 0.12))
                    nlines["edge"] += 2
        for layer, lst in ((L_WHITE, white), (L_YELLOW, yellow)):
            polys = []
            for kind, r0, r1, off, wdt in lst:
                spans = [(r0, r1)]
                if kind == "dash":
                    # continuous phase along the whole chain: 3 m paint / 9 m gap (US MUTCD)
                    k0 = int(math.floor(r0 / 12.0)); k1 = int(math.ceil(r1 / 12.0))
                    spans = [(max(r0, k * 12.0), min(r1, k * 12.0 + 3.0)) for k in range(k0, k1 + 1)]
                    spans = [sp for sp in spans if sp[1] - sp[0] > 0.3]
                    c.dashes.extend((round(float(a), 3), round(float(b), 3)) for a, b in spans)
                for a, b in spans:
                    pa = c.offset_line(a, b, lambda ss, off=off, w=wdt: off(ss) + w / 2)
                    pb = c.offset_line(a, b, lambda ss, off=off, w=wdt: off(ss) - w / 2)
                    if pa is None or pb is None:
                        continue
                    poly = Polygon(np.vstack([pa[0], pb[0][::-1]]))
                    if not poly.is_valid:
                        poly = poly.buffer(0)
                    polys.append(poly)
            if not polys:
                continue
            mp = shapely.union_all(polys)
            mp = mp.difference(xw_union).difference(jexcl).intersection(surf_in)
            if mp.is_empty:
                continue
            emit_marking(layer, mp, c)

    # through-junction centre lines: where a through road (two opposite legs, both double-yellow,
    # no crosswalk/stop bar) meets only lower-ranked side roads, carry the double yellow across
    # the junction polygon instead of leaving a long unmarked gap (US practice at minor T/X junctions).
    for J in juncs:
        cand = []
        for li in J.legs:
            ci, end = li["ci"], li["end"]
            if (ci, end) not in yc_end:
                continue
            c = chains[ci]
            if c.mark_gap[end] > 1.6 or c.L < 6.0:
                continue
            if end == 0:
                p0 = c.point(0.0); dv = c.point(min(5.0, c.L)) - p0
            else:
                p0 = c.point(c.L); dv = c.point(max(c.L - 5.0, 0.0)) - p0
            nv = float(np.linalg.norm(dv))
            if nv < 1e-6:
                continue
            cand.append((ci, end, p0, dv / nv))
        if len(cand) < 2:
            continue
        used = set()
        pairs = []
        opts = []
        for i in range(len(cand)):
            for j in range(i + 1, len(cand)):
                a, b = cand[i], cand[j]
                if a[0] == b[0]:
                    continue
                dot = float(np.dot(a[3], b[3]))
                if dot > -0.8:
                    continue
                # lateral misalignment of B's junction end relative to A's axis
                dp = b[2] - a[2]
                lat = abs(float(dp[0] * a[3][1] - dp[1] * a[3][0]))
                if lat > 2.0 or np.linalg.norm(dp) > 40.0:
                    continue
                same = (chains[a[0]].name or "") == (chains[b[0]].name or "") and bool(chains[a[0]].name)
                opts.append((0 if same else 1, dot, i, j))
        opts.sort()
        for _, _, i, j in opts:
            if i in used or j in used:
                continue
            used.add(i); used.add(j)
            pairs.append((cand[i], cand[j]))
        for a, b in pairs:
            ca, cb = chains[a[0]], chains[b[0]]
            rmin = min(ca.rank, cb.rank)
            others = [chains[li["ci"]].rank for li in J.legs if li["ci"] not in (a[0], b[0])]
            if any(r >= rmin for r in others):
                continue
            if ca.lvl != cb.lvl:
                continue
            # A: from its centre-line end toward the junction; B: from the junction outward
            sa_ = yc_end[(a[0], a[1])]
            if a[1] == 0:
                la = ca.offset_line(0.0, sa_, 0.0)
                pa_ = la[0][::-1] if la is not None else None
            else:
                la = ca.offset_line(sa_, ca.L, 0.0)
                pa_ = la[0] if la is not None else None
            sb_ = yc_end[(b[0], b[1])]
            if b[1] == 0:
                lb = cb.offset_line(0.0, sb_, 0.0)
                pb_ = lb[0] if lb is not None else None
            else:
                lb = cb.offset_line(sb_, cb.L, 0.0)
                pb_ = lb[0][::-1] if lb is not None else None
            if pa_ is None or pb_ is None:
                continue
            pts = np.vstack([pa_, pb_])
            keep = np.concatenate([[True], np.linalg.norm(np.diff(pts, axis=0), axis=1) > 0.05])
            pts = pts[keep]
            if len(pts) < 2:
                continue
            ln = LineString(pts)
            if not ln.is_valid or ln.length < 2.0:
                continue
            ln = ln.simplify(0.05)
            parts = []
            for o in (0.11, -0.11):
                try:
                    oc = ln.offset_curve(o)
                except Exception:
                    continue
                if oc.is_empty:
                    continue
                parts.append(oc.buffer(0.055, cap_style="flat"))
            if not parts:
                continue
            mp = shapely.union_all(parts).difference(xw_union).intersection(surf_in)
            if mp.is_empty:
                continue
            emit_marking(L_YELLOW, mp, None)
            nlines["through_center"] += 1
    log("markings:", dict(nlines))

    # ------------------------------------------------------------------ curbs
    svc_lines = [c.line for c in lvl0 if c.rank <= 1]
    svc_hw = [float(np.max(c.hw)) for c in lvl0 if c.rank <= 1]
    svc_tree = STRtree(svc_lines) if svc_lines else None
    main_lines = [c for c in lvl0 if c.rank >= 2]
    main_tree = STRtree([c.line for c in main_lines])
    breaks = shapely.union_all(curb_breaks) if curb_breaks else Polygon()
    shapely.prepare(breaks)
    jall = shapely.union_all(jpolys).buffer(0.3) if jpolys else Polygon()
    shapely.prepare(jall)
    bridge_breaks = []
    for c in chains:
        if c.lvl != 0 and c.lvl > 0:
            for end in (0, 1):
                bridge_breaks.append(Point(c.point(0.0 if end == 0 else c.L)).buffer(float(c.halfw(0)) + 4.0))
    bbreak = shapely.union_all(bridge_breaks) if bridge_breaks else Polygon()
    surface_o = shapely.orient_polygons(surface) if hasattr(shapely, "orient_polygons") else shapely.geometry.polygon.orient(surface)
    rings = []
    for poly in shapely.get_parts(surface_o):
        if poly.geom_type != "Polygon":
            continue
        rings.append(np.array(poly.exterior.coords))
        for r in poly.interiors:
            rings.append(np.array(r.coords))
    curb_stats = collections.Counter()
    for ring in rings:
        rl = LineString(ring)
        if rl.length < 3.0:
            continue
        rs = shapely.segmentize(rl, 1.5)
        R = np.array(rs.coords)  # closed (first == last)
        if len(R) < 4:
            continue
        P = R[:-1]
        m = len(P)
        pts = shapely.points(P)
        ok = np.ones(m, bool)
        # fade zone / bbox edge
        ok &= fade(P[:, 0], P[:, 1]) > 0.5
        # breaks: crossings, crosswalk zones, bridge abutments
        ok &= ~shapely.contains_xy(breaks, P[:, 0], P[:, 1]) if not breaks.is_empty else True
        if not bbreak.is_empty:
            ok &= ~shapely.contains_xy(bbreak, P[:, 0], P[:, 1])
        # class: nearest main road at boundary distance; service mouths
        dmain = np.full(m, 1e9)
        if len(main_lines):
            idx = main_tree.query_nearest(pts, max_distance=25.0, return_distance=False, all_matches=False)
            for a, b in zip(idx[0], idx[1]):
                c = main_lines[b]
                dmain[a] = abs(c.line.distance(pts[a]) - float(c.halfw(c.line.project(pts[a]))))
        if svc_tree is not None:
            idx = svc_tree.query(pts, predicate="dwithin", distance=12.0)
            in_j = shapely.contains_xy(jall, P[:, 0], P[:, 1]) if not jall.is_empty else np.zeros(m, bool)
            for a, b in zip(idx[0], idx[1]):
                ds = svc_lines[b].distance(pts[a])
                if abs(ds - svc_hw[b]) < dmain[a] - 0.3:
                    ok[a] = False  # boundary belongs to a service road / parking aisle
                elif in_j[a] and ds < svc_hw[b] + 4.0:
                    ok[a] = False  # driveway / parking entry mouth: dropped curb
        ok &= dmain < 6.0
        curb_stats["pts"] += m
        curb_stats["curb_pts"] += int(ok.sum())
        # runs on the closed ring
        if ok.all():
            runs = [np.arange(m + 1) % m]
        else:
            start = int(np.argmin(ok))
            order = (np.arange(m) + start) % m
            runs = []
            cur = []
            for i in order:
                if ok[i]:
                    cur.append(i)
                elif cur:
                    runs.append(np.array(cur)); cur = []
            if cur:
                runs.append(np.array(cur))
        for run in runs:
            Q = P[run]
            if len(Q) < 3:
                continue
            Q = simplify_run(Q, T)
            emit_curb(Q, T, sink, closed=ok.all())
            curb_stats["runs"] += 1
    log("curbs:", dict(curb_stats))

    # ------------------------------------------------------------------ bridges
    nb = build_bridges(chains, juncs, T, sink, internal)
    log("bridges", nb)

    # ------------------------------------------------------------------ outputs
    index, total = sink.write(OUT)
    graph = export_graph(g, chains, juncs, internal, T, ntags)
    graph["signs"] = build_signs(juncs, chains, surface, T)
    log("street name signs", len(graph["signs"]))
    json.dump(graph, open(os.path.join(OUT, "graph.json"), "w"), separators=(",", ":"))
    deg_hist = collections.Counter(g.deg(n) for n in g.xz if g.deg(n) > 0)
    meta = {
        "version": 1, "chunk_size": CHUNK, "format": "QRD1 (see tools/map/bake_roads.py docstring)",
        "layers": {str(k): v for k, v in LAYER_NAMES.items()},
        "lifts": {"asphalt": LIFT_ROAD, "markings": LIFT_MARK},
        "terrain_diagonal": "(i,j)->(i+1,j+1)", "clip_rect": clip, "fade_len": FADE_LEN,
        "chunks": index, "tris": dict(total),
        "stats": {"chains": len(chains), "junctions": len(juncs), "crosswalks": len(xwalks), "surface_area_m2": surface.area,
                  "tri_area_m2": tri_area_sum, "degree_hist": {str(k): v for k, v in sorted(deg_hist.items())},
                  "snap": dict(snap_stats)},
        "source": "OpenStreetMap contributors (ODbL 1.0)",
    }
    json.dump(meta, open(os.path.join(OUT, "index.json"), "w"), indent=1)
    sz = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT))
    log("wrote", len(index), "chunks", dict(total), "total MB %.1f" % (sz / 1e6))
    if "--debug-png" in args:
        debug_png(surface, juncs, chains, internal, xw_zones)


# ----------------------------------------------------------------------------------------------------------------
def simplify_run(Q, T, tol=0.02):
    """Douglas-Peucker in 3D (x, draped y, z) keeping endpoints; tol in metres. Straight flat curb runs sampled at
    1.5 m collapse to a few vertices while bends and terrain changes keep theirs."""
    n = len(Q)
    if n <= 3:
        return Q
    Y = T.hs(Q[:, 0], Q[:, 1])
    P3 = np.column_stack([Q[:, 0], Y, Q[:, 1]])
    keep = np.zeros(n, bool)
    keep[0] = keep[-1] = True
    stack = [(0, n - 1)]
    while stack:
        a, b = stack.pop()
        if b - a < 2:
            continue
        A = P3[a]; B = P3[b]
        ab = B - A
        L2 = float(ab @ ab)
        V = P3[a + 1:b] - A
        if L2 < 1e-12:
            d = np.linalg.norm(V, axis=1)
        else:
            t = np.clip(V @ ab / L2, 0.0, 1.0)
            d = np.linalg.norm(V - t[:, None] * ab[None, :], axis=1)
        k = int(np.argmax(d))
        if d[k] > tol:
            m = a + 1 + k
            keep[m] = True
            stack.append((a, m)); stack.append((m, b))
    # never leave gaps > 12 m (keeps UV joints and tapers well-behaved)
    idx = np.flatnonzero(keep)
    s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(Q, axis=0), axis=1))])
    extra = []
    for a, b in zip(idx[:-1], idx[1:]):
        if s[b] - s[a] > 12.0:
            nseg = int(math.ceil((s[b] - s[a]) / 12.0))
            for q in range(1, nseg):
                extra.append(int(np.searchsorted(s, s[a] + q * (s[b] - s[a]) / nseg)))
    if extra:
        keep[np.clip(extra, 0, n - 1)] = True
    return Q[keep]


def emit_curb(Q, T, sink, closed=False):
    """Curb along boundary polyline Q (road on the LEFT of travel in (x,z) math orientation)."""
    n = len(Q)
    if closed:
        Qe = np.vstack([Q[-1:], Q, Q[:1]])
    else:
        Qe = np.vstack([2 * Q[0] - Q[1], Q, 2 * Q[-1] - Q[-2]])
    d = np.diff(Qe, axis=0)
    d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
    t = d[:-1] + d[1:]
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
    # outward = right of travel in math orientation: (tz, -tx)
    out = np.stack([t[:, 1], -t[:, 0]], axis=1)
    cosh = np.clip(np.sum(out * np.stack([d[:-1, 1], -d[:-1, 0]], axis=1), axis=1), 0.5, 1.0)
    out = out / cosh[:, None]
    s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(Q, axis=0), axis=1))])
    L = s[-1]
    if closed:
        hf = np.ones(n)
    else:
        e = np.minimum(s, L - s)
        hf = np.clip(e / 1.2, 0.12, 1.0)
    # profile (offset outward m, height m): face, bevel, top, back
    prof = [(-0.0, -0.03), (0.015, 0.125), (0.05, 0.15), (0.20, 0.15), (0.22, -0.10)]
    yr = T.hs(Q[:, 0], Q[:, 1]) + LIFT_ROAD
    ring_pts = []
    for o, h in prof:
        xz = Q + out * o
        hh = np.where(h > 0, h * hf, h)
        if o > 0.1 and h < 0:
            y = T.height(xz[:, 0], xz[:, 1]) - 0.06
        else:
            y = yr + hh
        ring_pts.append(np.column_stack([xz[:, 0], y, xz[:, 1]]))
    up = np.array([0.0, 1.0, 0.0])
    o3 = np.column_stack([out[:, 0], np.zeros(n), out[:, 1]])
    on = o3 / np.maximum(np.linalg.norm(o3, axis=1, keepdims=True), 1e-9)
    P = []; N = []; U = []; I = []
    base = 0
    for f in range(len(prof) - 1):
        A = ring_pts[f]; B = ring_pts[f + 1]
        e = B - A
        # normal = profile tangent (do, dy) rotated -90 deg in the (outward, up) plane: face -> road side,
        # top -> up, back -> outward
        de_o = np.sum(e * on, axis=1)
        de_y = e[:, 1]
        nrm = -de_y[:, None] * on + de_o[:, None] * up[None, :]
        nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
        P.append(np.vstack([A, B])); N.append(np.vstack([nrm, nrm]))
        v_a = sum(math.hypot(prof[k + 1][0] - prof[k][0], prof[k + 1][1] - prof[k][1]) for k in range(f))
        v_b = v_a + math.hypot(prof[f + 1][0] - prof[f][0], prof[f + 1][1] - prof[f][1])
        U.append(np.vstack([np.column_stack([s, np.full(n, v_a)]), np.column_stack([s, np.full(n, v_b)])]))
        ia = np.arange(n - 1) + base
        ib = ia + n
        I.append(np.stack([np.stack([ia, ia + 1, ib + 1], 1), np.stack([ia, ib + 1, ib], 1)], 1).reshape(-1, 3))
        base += 2 * n
    P = np.vstack(P); N = np.vstack(N); U = np.vstack(U); I = np.vstack(I)
    # fix winding per triangle against the stored normal
    v0 = P[I[:, 0]]; v1 = P[I[:, 1]]; v2 = P[I[:, 2]]
    cr = np.cross(v1 - v0, v2 - v0)
    nn = N[I[:, 0]]
    flip = np.sum(cr * nn, axis=1) > 0
    I[flip] = I[flip][:, [0, 2, 1]]
    uv2 = np.column_stack([np.zeros(len(P)), _FADE[0](P[:, 0], P[:, 2]) if _FADE[0] else np.ones(len(P))])
    sink.add(L_CURB, P, N, U, uv2, I.ravel().astype(np.uint32))


def build_bridges(chains, juncs, T, sink, internal):
    """Decks for level>=1 chains: linear between abutments + crest, never below terrain+0.5 (piers implied)."""
    nb = 0
    for c in chains:
        if c.lvl < 1 or c.id in internal:
            continue
        sa, sb = c.trim[0], c.L - c.trim[1]
        if sb - sa < 2.0:
            continue
        ss = np.concatenate([[sa], c.s[(c.s > sa + 1e-3) & (c.s < sb - 1e-3)], [sb]])
        p = c.point(ss)
        ya = float(T.hs(*c.point(sa))) + LIFT_ROAD
        yb = float(T.hs(*c.point(sb))) + LIFT_ROAD
        t = (ss - sa) / (sb - sa)
        span = sb - sa
        crest = min(1.2, span * 0.012) * 4 * t * (1 - t)
        y = ya + (yb - ya) * t + crest
        ter = T.height(p[:, 0], p[:, 1])
        y = np.maximum(y, ter + LIFT_ROAD)
        # smooth (keeps ends)
        if len(y) > 5:
            yk = np.convolve(np.pad(y, 2, mode="edge"), np.ones(5) / 5, mode="valid")
            yk[0], yk[-1] = y[0], y[-1]
            y = np.maximum(yk, ter + LIFT_ROAD)
        n = c.normal(ss); hw = c.halfw(ss)
        par = 0.45  # parapet width
        L = p + n * hw[:, None]; R = p - n * hw[:, None]
        Lo = p + n * (hw + par)[:, None]; Ro = p - n * (hw + par)[:, None]
        m = len(ss)

        def V(xz, yy):
            return np.column_stack([xz[:, 0], yy, xz[:, 1]])
        # deck (asphalt): quads across in 2 strips for draping smoothness
        P = np.vstack([V(L, y), V(p, y), V(R, y)])
        N = np.tile([0.0, 1.0, 0.0], (3 * m, 1))
        lat = np.concatenate([hw, np.zeros(m), -hw])
        U = np.column_stack([np.tile(ss, 3), lat])
        U2 = np.column_stack([np.tile(hw, 3), np.ones(3 * m)])
        I = []
        for r in range(2):
            a = np.arange(m - 1) + r * m
            b = a + m
            I.append(np.stack([a, a + 1, b + 1], 1)); I.append(np.stack([a, b + 1, b], 1))
        I = np.vstack(I)
        v0 = P[I[:, 0]]; v1 = P[I[:, 1]]; v2 = P[I[:, 2]]
        flip = np.cross(v1 - v0, v2 - v0)[:, 1] > 0
        I[flip] = I[flip][:, [0, 2, 1]]
        sink.add(L_BRIDGE_DECK, P, N, U, U2, I.ravel().astype(np.uint32))
        # structure: parapets (0.85 m) + slab sides + underside (0.9 m deep)
        secs = []
        for side, E, Eo, sg in ((0, L, Lo, 1.0), (1, R, Ro, -1.0)):
            prof = [(E, y), (E, y + 0.85), (Eo, y + 0.85), (Eo, y - 0.9)]
            secs.append((prof, sg))
        P = []; N = []; U = []; I = []
        base = 0
        for prof, sg in secs:
            for k in range(len(prof) - 1):
                A = V(prof[k][0], prof[k][1]); B = V(prof[k + 1][0], prof[k + 1][1])
                mid = (A + B) * 0.5
                e = B - A
                outv = np.column_stack([n[:, 0] * sg, np.zeros(m), n[:, 1] * sg])
                # normal: inward for the inner parapet face, up for top, outward for outer face
                nrm = np.where((np.abs(e[:, 1]) > 0.01)[:, None], outv * np.sign(-e[:, 1])[:, None] * -1, np.tile([0, 1.0, 0], (m, 1)))
                if k == 0:
                    nrm = -outv
                elif k == 1:
                    nrm = np.tile([0, 1.0, 0], (m, 1))
                else:
                    nrm = outv
                P.append(np.vstack([A, B])); N.append(np.vstack([nrm, nrm]))
                U.append(np.column_stack([np.tile(ss, 2), np.concatenate([np.zeros(m), np.ones(m)])]))
                a = np.arange(m - 1) + base; b = a + m
                I.append(np.stack([a, a + 1, b + 1], 1)); I.append(np.stack([a, b + 1, b], 1))
                base += 2 * m
                del mid
        # underside
        A = V(Lo, y - 0.9); B = V(Ro, y - 0.9)
        P.append(np.vstack([A, B])); N.append(np.tile([0, -1.0, 0], (2 * m, 1)))
        U.append(np.column_stack([np.tile(ss, 2), np.concatenate([np.zeros(m), np.ones(m)])]))
        a = np.arange(m - 1) + base; b = a + m
        I.append(np.stack([a, a + 1, b + 1], 1)); I.append(np.stack([a, b + 1, b], 1))
        P = np.vstack(P); N = np.vstack(N); U = np.vstack(U); I = np.vstack(I)
        v0 = P[I[:, 0]]; v1 = P[I[:, 1]]; v2 = P[I[:, 2]]
        flip = np.sum(np.cross(v1 - v0, v2 - v0) * N[I[:, 0]], axis=1) > 0
        I[flip] = I[flip][:, [0, 2, 1]]
        sink.add(L_BRIDGE_STRUCT, P, N, U, np.column_stack([np.zeros(len(P)), np.ones(len(P))]), I.ravel().astype(np.uint32))
        c.y = (ss, y)
        nb += 1
    return nb


def sign_text(name):
    """US street blade style abbreviations."""
    s = " " + name.strip() + " "
    for a, b in ((" North ", " N "), (" South ", " S "), (" East ", " E "), (" West ", " W "), (" Street ", " St "),
                 (" Avenue ", " Ave "), (" Boulevard ", " Blvd "), (" Drive ", " Dr "), (" Road ", " Rd "),
                 (" Lane ", " Ln "), (" Court ", " Ct "), (" Place ", " Pl "), (" Parkway ", " Pkwy "),
                 (" Highway ", " Hwy "), (" Circle ", " Cir "), (" Mall ", " Mall ")):
        s = s.replace(a, b)
    return s.strip()


def build_signs(juncs, chains, surface, T):
    """Street-name sign posts at the outer corner of named intersections (one post, one blade per street)."""
    shapely.prepare(surface)
    clear = surface.buffer(1.0, quad_segs=4)
    shapely.prepare(clear)
    signs = []
    placed = []  # (x, z, frozenset(names))

    def leg_dir(c, end):
        P = c.P
        if end == 0:
            k = min(len(P) - 1, max(1, int(np.searchsorted(c.s, min(15.0, c.L)))))
            d = P[k] - P[0]
        else:
            k = max(0, min(len(P) - 2, int(np.searchsorted(c.s, max(0.0, c.L - 15.0)))))
            d = P[k] - P[-1]
        return d / max(np.linalg.norm(d), 1e-9)

    for J in juncs:
        if J.lvl != 0 or J.poly is None or J.poly.is_empty:
            continue
        legs = []
        for li in J.legs:
            c = chains[li["ci"]]
            if c.rank < 2 or not c.name or c.tunnel or c.lvl != 0:
                continue
            u = leg_dir(c, li["end"])
            legs.append((math.atan2(u[1], u[0]), u, c.name, c.rank))
        names = {l[2] for l in legs}
        if len(names) < 2 or not (J.signals or max(l[3] for l in legs) >= 3):
            continue
        legs.sort(key=lambda l: l[0])
        best = None
        for i in range(len(legs)):
            a, b = legs[i], legs[(i + 1) % len(legs)]
            if a[2] == b[2]:
                continue
            gap = (b[0] - a[0]) % (2 * math.pi)
            if gap < math.radians(35) or gap > math.radians(200):
                continue
            score = -abs(gap - math.pi / 2) + 0.2 * (a[3] + b[3])
            if best is None or score > best[0]:
                best = (score, a, b, gap)
        if best is None:
            continue
        _, a, b, gap = best
        ang = a[0] + gap / 2
        bis = np.array([math.cos(ang), math.sin(ang)])
        cx, cz = float(J.center[0]), float(J.center[1])
        pos = None
        for t in np.arange(2.0, 40.0, 0.5):
            p = (cx + bis[0] * t, cz + bis[1] * t)
            if not clear.contains(Point(p)):
                pos = (cx + bis[0] * (t + 0.4), cz + bis[1] * (t + 0.4))
                break
        if pos is None:
            continue
        key = frozenset((a[2], b[2]))
        if any(math.hypot(pos[0] - x, pos[1] - z) < 30.0 and k == key for x, z, k in placed):
            continue
        if _FADE[0] is not None and float(_FADE[0](pos[0], pos[1])) < 0.95:
            continue  # no signs in the map-edge dissolve band
        placed.append((pos[0], pos[1], key))
        y = float(T.height(pos[0], pos[1]))
        blades = []
        for leg in (a, b):
            blades.append({"text": sign_text(leg[2]), "name": leg[2],
                           "dir": [round(float(leg[1][0]), 4), round(float(leg[1][1]), 4)]})
        signs.append({"junction": J.id, "pos": [round(pos[0], 2), round(y, 3), round(pos[1], 2)],
                      "signals": bool(J.signals), "blades": blades})
    return signs


def export_graph(g, chains, juncs, internal, T, ntags):
    node_j = {}
    for J in juncs:
        for n in J.nodes:
            node_j[n] = J.id
    used = set()
    out_chains = []
    for c in chains:
        if c.tunnel:
            continue
        step = max(1, int(round(4.0 / 2.0)))
        idx = list(range(0, len(c.P), step))
        if idx[-1] != len(c.P) - 1:
            idx.append(len(c.P) - 1)
        P = c.P[idx]; S = c.s[idx]
        if getattr(c, "y", None) is not None and c.lvl >= 1:
            ss, yy = c.y
            Y = np.interp(S, ss, yy)
        else:
            Y = T.hs(P[:, 0], P[:, 1]) + LIFT_ROAD
        dom = max(c.props, key=lambda p: p["width"])
        ow = collections.Counter(p["oneway"] * d for p, d in zip([c.props[k] for k in range(len(c.props))], c.dirs)).most_common(1)[0][0]
        out_chains.append({
            "id": c.id, "a": int(c.ends[0]), "b": int(c.ends[1]), "class": c.cls, "rank": c.rank, "name": c.name,
            "service": c.service, "oneway": int(ow), "lanes": int(dom["lanes"]), "width": round(float(np.median(c.hw) * 2), 2),
            "layer": int(c.lvl), "bridge": bool(c.bridge), "length": round(c.L, 2), "internal": c.id in internal,
            "trim": [round(c.trim[0], 2), round(c.trim[1], 2)],
            "dashes": sorted(set(getattr(c, "dashes", []))),
            "junction_a": node_j.get(c.ends[0], -1), "junction_b": node_j.get(c.ends[1], -1),
            "pts": [[round(float(x), 2), round(float(y), 3), round(float(z), 2)] for (x, z), y in zip(P, Y)],
        })
        used.add(c.ends[0]); used.add(c.ends[1])
    out_nodes = []
    for n in used:
        x, z = g.xz[n]
        out_nodes.append({"id": int(n), "x": round(x, 2), "y": round(float(T.height(x, z)) + LIFT_ROAD, 3), "z": round(z, 2),
                          "deg": g.deg(n), "junction": node_j.get(n, -1), "edge": n in g.edge_node,
                          "signals": ntags.get(n, {}).get("highway") == "traffic_signals"})
    out_j = []
    for J in juncs:
        poly = J.poly
        ring = []
        if poly is not None and not poly.is_empty:
            big = max(shapely.get_parts(poly), key=lambda q: q.area) if poly.geom_type != "Polygon" else poly
            if big.geom_type == "Polygon":
                ring = [[round(x, 2), round(z, 2)] for x, z in shapely.simplify(big, 0.2).exterior.coords]
        out_j.append({"id": J.id, "nodes": [int(n) for n in J.nodes], "center": [round(float(J.center[0]), 2), round(float(T.height(*J.center)) + LIFT_ROAD, 3), round(float(J.center[1]), 2)],
                      "signals": bool(J.signals), "major": bool(J.major), "layer": int(J.lvl), "fillet": J.r_f,
                      "legs": [{"chain": li["ci"], "end": li["end"], "trim": round(li["d"], 2)} for li in J.legs],
                      "internal": list(J.internal), "poly": ring})
    strokes = build_strokes(chains, juncs, internal, out_chains)
    return {"version": 1, "nodes": out_nodes, "chains": out_chains, "junctions": out_j, "strokes": strokes}


def build_strokes(chains, juncs, internal, out_chains):
    """Merge chains through junctions into long 'strokes' (same name / straight continuation) for traffic."""
    cmap = {c["id"]: c for c in out_chains}
    partner = {}  # (chain, end) -> (chain, end)

    def leg_dir(c, end):
        P = c.P
        if end == 0:
            k = min(len(P) - 1, max(1, int(np.searchsorted(c.s, min(15.0, c.L)))))
            d = P[k] - P[0]
        else:
            k = max(0, min(len(P) - 2, int(np.searchsorted(c.s, max(0.0, c.L - 15.0)))))
            d = P[k] - P[-1]
        return d / max(np.linalg.norm(d), 1e-9)

    for J in juncs:
        legs = [(li["ci"], li["end"]) for li in J.legs if li["ci"] in cmap and chains[li["ci"]].rank >= 1]
        cand = []
        for i in range(len(legs)):
            for j in range(i + 1, len(legs)):
                a, b = legs[i], legs[j]
                if a[0] == b[0]:
                    continue
                ca, cb = chains[a[0]], chains[b[0]]
                dev = math.degrees(math.acos(float(np.clip(-np.dot(leg_dir(ca, a[1]), leg_dir(cb, b[1])), -1, 1))))
                same = bool(ca.name) and ca.name == cb.name
                if (same and dev < 70) or (dev < 30 and abs(ca.rank - cb.rank) <= 1):
                    cand.append((0 if same else 1, dev, a, b))
        cand.sort()
        for _, _, a, b in cand:
            if a in partner or b in partner:
                continue
            partner[a] = b; partner[b] = a
    seen = set()
    strokes = []
    for c in out_chains:
        if c["id"] in seen or c["internal"]:
            continue
        # walk to the start of the stroke
        cur, end = c["id"], 0
        guard = 0
        while (cur, end) in partner and guard < 500:
            nc, ne = partner[(cur, end)]
            if nc in seen or nc == c["id"]:
                break
            cur, end = nc, 1 - ne
            guard += 1
        # now walk forward from (cur, start=end)
        seq = []
        start_end = end
        guard = 0
        while guard < 500:
            if cur in seen:
                break
            seen.add(cur)
            seq.append((cur, start_end))
            exit_end = 1 - start_end
            if (cur, exit_end) not in partner:
                break
            nc, ne = partner[(cur, exit_end)]
            cur, start_end = nc, ne
            guard += 1
        pts = []
        L = 0.0
        for ci, se in seq:
            p = cmap[ci]["pts"]
            p = p if se == 0 else p[::-1]
            pts.extend(p if not pts else p[1:] if pts[-1] == p[0] else p)
            L += cmap[ci]["length"]
        first = cmap[seq[0][0]]
        strokes.append({"id": len(strokes), "chains": [ci for ci, _ in seq], "dirs": [1 if se == 0 else -1 for _, se in seq],
                        "name": first["name"], "class": first["class"], "service": first["service"],
                        "width": first["width"], "lanes": first["lanes"], "oneway": first["oneway"] if len(seq) == 1 else 0,
                        "length": round(L, 1), "layer": first["layer"], "pts": pts})
    return strokes


def debug_png(surface, juncs, chains, internal, xw):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    os.makedirs(LOGS, exist_ok=True)
    views = {"state_grant": (265, 285, 90), "mitch_univ": (-185, 300, 140), "nw_stadium": (180, -340, 110),
             "nw_grant": (265, -122, 90), "overview": (-300, 0, 1500)}
    for name, (cx, cz, r) in views.items():
        fig, ax = plt.subplots(figsize=(10, 10))
        win = box(cx - r, cz - r, cx + r, cz + r)
        for p in shapely.get_parts(surface.intersection(win)):
            if p.geom_type == "Polygon":
                x, z = p.exterior.xy
                ax.fill(x, z, color="#555", lw=0)
                for h in p.interiors:
                    x, z = h.xy
                    ax.fill(x, z, color="white", lw=0)
        for J in juncs:
            if J.poly is not None and J.poly.intersects(win):
                for p in shapely.get_parts(J.poly):
                    if p.geom_type == "Polygon":
                        x, z = p.exterior.xy
                        ax.plot(x, z, color="orange", lw=0.6)
        for c in chains:
            if c.line is not None and c.line.intersects(win):
                ax.plot(c.P[:, 0], c.P[:, 1], color="red" if c.id in internal else "cyan", lw=0.5)
        for z in xw:
            if z.intersects(win):
                for p in shapely.get_parts(z):
                    if p.geom_type == "Polygon":
                        x, zz = p.exterior.xy
                        ax.plot(x, zz, color="yellow", lw=0.8)
        ax.set_xlim(cx - r, cx + r); ax.set_ylim(cz + r, cz - r); ax.set_aspect("equal")
        fig.savefig(os.path.join(LOGS, "plan_%s.png" % name), dpi=110)
        plt.close(fig)


if __name__ == "__main__":
    main()
