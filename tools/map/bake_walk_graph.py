"""Bake the pedestrian walk graph for AI / life systems (docs/pve/requests/life_to_map_walk_graph.md).

Inputs (all already baked / game data):
  data/purdue/paths/walk_lines.json   footway / sidewalk / crossing / steps centre lines (bake_paths.py)
  data/purdue/paths/surfaces_xz.json  pedestrian union + plazas (bake_paths.py)
  data/purdue/campus_osm.json         building footprints, residence halls, named areas
  .tools/purdue_ref/dining_rest_stops.json   dining courts
  data/purdue/terrain_*               via bake_paths.Terrain (same planar-per-triangle height as TerrainData.height_at)

Outputs:
  data/purdue/walk_graph.bin   "QWG1", u32 version, u32 node_count, u32 edge_count,
                               node_count * (f32 x, f32 y, f32 z), node_count * u8 kind, edge_count * (i32 a, i32 b)
  data/purdue/walk_graph.json  {version, node_count, edge_count, kinds, poi: {id: {node, kind, name, building_code}}}

kind: 0 footway, 1 sidewalk, 2 crosswalk, 3 plaza, 4 stairs.
Guarantees: no node inside any building footprint (incl. elevated skywalk footprints, margin 0.35 m); no edge crosses a
ground-level footprint; components < 10 nodes dropped; footbridge nodes get Y interpolated between the bridge ends.
"""
from __future__ import annotations

import json, math, os, re, struct, sys, time
import numpy as np
import shapely
from shapely.geometry import LineString, Polygon, Point, box
from shapely.ops import unary_union
from scipy.spatial import cKDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402
import bake_paths as bp  # noqa: E402

OUT_DIR = geo.OUT_DIR
PATHS = os.path.join(OUT_DIR, "paths")
STEP = 5.0          # resample spacing (m)
MERGE = 1.0         # merge radius (m)
SNAP = 2.5          # dangling end -> segment snap distance (m)
PLAZA_GRID = 6.0
BLD_MARGIN = 0.35
T0 = time.time()
KIND_PRI = {2: 5, 4: 4, 1: 3, 0: 2, 3: 1}


def log(*a):
    print(f"[{time.time() - T0:7.1f}s]", *a, flush=True)


class UF:
    def __init__(self, n):
        self.p = np.arange(n)

    def find(self, a):
        p = self.p
        r = a
        while p[r] != r:
            r = p[r]
        while p[a] != r:
            p[a], a = r, p[a]
        return r

    def union(self, a, b):
        ra, rb = self.find(a), self.find(b)
        if ra != rb:
            self.p[max(ra, rb)] = min(ra, rb)


def rings_poly(r):
    return bp.poly_from_rings(np.asarray(r["outer"]), [np.asarray(h) for h in r["holes"] if len(h) >= 3])


def slug(s):
    s = re.sub(r"\(.*?\)", "", s or "").strip().lower()
    return re.sub(r"[^a-z0-9]+", "_", s).strip("_")[:48]


def load_road_crosswalks():
    """Crosswalk bands from the roads bake (layer 4 = continental bars in data/purdue/roads/chunk_*.bin): bars of
    one crosswalk are merged, then the long axis of each band's rotated rectangle is the crossing line (curb to
    curb). Returns [(p0, p1)] in world XZ."""
    d = os.path.join(OUT_DIR, "roads")
    ip = os.path.join(d, "index.json")
    if not os.path.exists(ip):
        return []
    import gzip
    idx = json.load(open(ip))
    polys = []
    for ch in idx["chunks"]:
        fn = os.path.join(d, ch["file"])
        if not os.path.exists(fn):
            continue
        buf = open(fn, "rb").read()
        if buf[:4] == b"QRDZ":
            buf = gzip.decompress(buf[8:])
        if buf[:4] != b"QRD1":
            continue
        _ver, nlay = struct.unpack_from("<2I", buf, 4)
        heads = [struct.unpack_from("<3I6f", buf, 12 + 36 * k) for k in range(nlay)]
        off = 12 + 36 * nlay
        ox, oz = (ch["cx"] + 0.5) * 160.0, (ch["cz"] + 0.5) * 160.0
        for h in heads:
            lid, vc, ic = h[0], h[1], h[2]
            if lid == 4 and ic:
                P = np.frombuffer(buf, "<f4", vc * 3, off).reshape(-1, 3).astype(np.float64)
                I = np.frombuffer(buf, "<u4", ic, off + vc * 40).reshape(-1, 3)
                tri = np.stack([P[:, 0] + ox, P[:, 2] + oz], 1)[I]
                polys.append(shapely.polygons(np.concatenate([tri, tri[:, :1]], 1)))
            off += vc * 40 + ic * 4
    if not polys:
        return []
    u = unary_union(np.concatenate(polys)).buffer(0.75, quad_segs=1)
    out = []
    for g in getattr(u, "geoms", [u]):
        r = np.asarray(g.minimum_rotated_rectangle.exterior.coords)[:4]
        e0, e1 = np.linalg.norm(r[1] - r[0]), np.linalg.norm(r[2] - r[1])
        if max(e0, e1) < 4.0:
            continue
        if e0 >= e1:  # long axis = r0->r1: line between the midpoints of the short sides
            a, b = (r[0] + r[3]) / 2, (r[1] + r[2]) / 2
        else:
            a, b = (r[0] + r[1]) / 2, (r[2] + r[3]) / 2
        out.append((a, b))
    return out


def road_crosswalk_lines(lines):
    """Walk-graph lines for the roads bake's crosswalks that OSM has no crossing way for, plus short connectors
    from each curb end to the nearest sidewalk / footway (<= 9 m), so agents path over the painted crosswalks."""
    xw = load_road_crosswalks()
    osm_x = [LineString(l["xz"]) for l in lines if int(l["kind"]) == 2 and len(l["xz"]) >= 2]
    walk = [LineString(l["xz"]) for l in lines if int(l["kind"]) in (0, 1) and len(l["xz"]) >= 2 and not l.get("bridge")]
    tx = shapely.STRtree(osm_x) if osm_x else None
    tw = shapely.STRtree(walk) if walk else None
    out, n_dup, n_conn = [], 0, 0
    for a, b in xw:
        ln = LineString([a, b])
        if tx is not None and len(tx.query(ln.centroid.buffer(4.0), predicate="intersects")):
            n_dup += 1
            continue
        out.append({"id": "roads_xwalk_%d" % len(out), "kind": 2, "name": "", "bridge": False,
                    "xz": [list(map(float, a)), list(map(float, b))]})
        if tw is None:
            continue
        for e in (a, b):
            pe = Point(e)
            cand = tw.query(pe.buffer(9.0))
            best, bd = None, 9.0
            for ci in cand:
                dd = walk[ci].distance(pe)
                if dd < bd:
                    best, bd = ci, dd
            if best is None or bd < 0.3:
                continue
            q = walk[best].interpolate(walk[best].project(pe))
            out.append({"id": "roads_xwalk_link_%d" % n_conn, "kind": 1, "name": "", "bridge": False,
                        "xz": [list(map(float, e)), [q.x, q.y]]})
            n_conn += 1
    log("road crosswalks", len(xw), "already OSM crossings", n_dup, "added", len(xw) - n_dup, "curb links", n_conn)
    return out


def main():
    terr = bp.Terrain()
    x0, z0, x1, z1 = geo.bbox_world_rect()
    region = box(math.floor(x0 / 160) * 160, math.floor(z0 / 160) * 160,
                 (math.floor(x1 / 160) + 1) * 160, (math.floor(z1 / 160) + 1) * 160)
    camp = json.load(open(bp.CAMPUS, encoding="utf-8"))
    ground, elev = [], []
    for b in camp["buildings"]:
        if len(b.get("footprint_xz") or []) < 3:
            continue
        p = bp.poly_from_rings(np.asarray(b["footprint_xz"]), [np.asarray(h) for h in (b.get("holes_xz") or []) if len(h) >= 3])
        if p.is_empty:
            continue
        (elev if float(b.get("min_height_m") or 0.0) > 2.5 else ground).append(p)
    G = bp.clean(unary_union(ground))
    E = bp.clean(unary_union(elev))
    ALL = bp.clean(unary_union([G, E])).buffer(BLD_MARGIN, quad_segs=2)
    Gin = G.buffer(-0.05)  # edges may graze a wall, not pass through
    shapely.prepare(ALL); shapely.prepare(Gin)
    log("buildings", len(ground), "ground", len(elev), "elevated")

    surf = json.load(open(os.path.join(PATHS, "surfaces_xz.json")))
    PED = bp.clean(unary_union([rings_poly(r) for r in surf["pedestrian"]]))
    PLZ = bp.clean(unary_union([rings_poly(r) for r in surf.get("plazas", [])]))
    lines = json.load(open(os.path.join(PATHS, "walk_lines.json")))["lines"]
    lines += road_crosswalk_lines(lines)

    # ---- 1. resample lines
    pos, kind, fixed_y, edges = [], [], [], []
    for ln in lines:
        xz = np.asarray(ln["xz"], dtype=np.float64)
        if len(xz) < 2:
            continue
        ls = LineString(xz)
        if not ls.intersects(region):
            continue
        L = ls.length
        n = max(1, int(math.ceil(L / STEP)))
        ts = np.linspace(0.0, L, n + 1)
        pts = [ls.interpolate(t) for t in ts]
        k = int(ln["kind"])
        base = len(pos)
        if ln.get("bridge"):
            ha = float(terr.height(np.array([xz[0, 0]]), np.array([xz[0, 1]]))[0])
            hb = float(terr.height(np.array([xz[-1, 0]]), np.array([xz[-1, 1]]))[0])
        for i, p in enumerate(pts):
            pos.append((p.x, p.y)); kind.append(k)
            if ln.get("bridge") and 0 < i < len(pts) - 1:
                fixed_y.append(ha + (hb - ha) * ts[i] / max(L, 1e-6))
            else:
                fixed_y.append(np.nan)
            if i:
                edges.append((base + i - 1, base + i))
    pos = np.asarray(pos); kind = np.asarray(kind); fixed_y = np.asarray(fixed_y)
    log("resampled nodes", len(pos), "edges", len(edges))

    # ---- 2. plaza grid nodes (kind 3) inside plazas, connected to 8-neighbours inside the pedestrian surface
    PEDb = PED.buffer(0.6, quad_segs=2)
    shapely.prepare(PEDb)
    pl_nodes = []
    if not PLZ.is_empty:
        minx, minz, maxx, maxz = PLZ.bounds
        gx = np.arange(math.floor(minx / PLAZA_GRID), math.ceil(maxx / PLAZA_GRID) + 1)
        gz = np.arange(math.floor(minz / PLAZA_GRID), math.ceil(maxz / PLAZA_GRID) + 1)
        GX, GZ = np.meshgrid(gx, gz)
        cx = GX.ravel() * PLAZA_GRID + 1.3; cz = GZ.ravel() * PLAZA_GRID + 0.7
        inside = shapely.contains_xy(PLZ, cx, cz) & ~shapely.contains_xy(ALL, cx, cz)
        cell_id = {}
        base = len(pos)
        for i in np.nonzero(inside)[0]:
            cell_id[(int(GX.ravel()[i]), int(GZ.ravel()[i]))] = base + len(pl_nodes)
            pl_nodes.append((cx[i], cz[i]))
        for (a, b), ida in cell_id.items():
            for da, db in ((1, 0), (0, 1), (1, 1), (1, -1)):
                idb = cell_id.get((a + da, b + db))
                if idb is not None:
                    edges.append((ida, idb))
    if pl_nodes:
        pos = np.concatenate([pos, np.asarray(pl_nodes)])
        kind = np.concatenate([kind, np.full(len(pl_nodes), 3)])
        fixed_y = np.concatenate([fixed_y, np.full(len(pl_nodes), np.nan)])
    log("plaza nodes", len(pl_nodes))

    # ---- 3. merge nodes within MERGE
    uf = UF(len(pos))
    for a, b in cKDTree(pos).query_pairs(MERGE):
        uf.union(a, b)
    root = np.array([uf.find(i) for i in range(len(pos))])
    uniq, inv = np.unique(root, return_inverse=True)
    npos = np.zeros((len(uniq), 2)); cnt = np.zeros(len(uniq))
    np.add.at(npos, inv, pos); np.add.at(cnt, inv, 1)
    npos /= cnt[:, None]
    nkind = np.full(len(uniq), 3)
    pri = np.zeros(len(uniq))
    for i, k in enumerate(kind):
        j = inv[i]
        if KIND_PRI[int(k)] > pri[j]:
            pri[j] = KIND_PRI[int(k)]; nkind[j] = k
    nfy = np.full(len(uniq), np.nan)
    for i in np.nonzero(~np.isnan(fixed_y))[0]:
        nfy[inv[i]] = fixed_y[i] if np.isnan(nfy[inv[i]]) else max(nfy[inv[i]], fixed_y[i])
    E_set = set()
    for a, b in edges:
        a2, b2 = int(inv[a]), int(inv[b])
        if a2 != b2:
            E_set.add((min(a2, b2), max(a2, b2)))
    pos, kind, fixed_y = npos, nkind, nfy
    log("merged nodes", len(pos), "edges", len(E_set))

    # ---- 4. snap dangling ends onto nearby segments (T junctions that OSM did not node) + plaza<->path links
    adj = [set() for _ in range(len(pos))]
    for a, b in E_set:
        adj[a].add(b); adj[b].add(a)
    elist = list(E_set)
    segs = shapely.linestrings(np.stack([pos[[a for a, _ in elist]], pos[[b for _, b in elist]]], 1))
    tree = shapely.STRtree(segs)
    new_pos = []
    splits = {}  # edge index -> list of (t, node)
    add_edges = []
    deg = np.array([len(s) for s in adj])
    for n in np.nonzero(deg <= 1)[0]:
        p = Point(pos[n])
        cand = tree.query(p.buffer(SNAP))
        best, bd = None, SNAP
        for ei in cand:
            a, b = elist[ei]
            if a == n or b == n or b in adj[n] or a in adj[n]:
                continue
            d = segs[ei].distance(p)
            if d < bd:
                best, bd = ei, d
        if best is None:
            continue
        a, b = elist[best]
        t = segs[best].project(p) / max(segs[best].length, 1e-6)
        if t < 0.15:
            add_edges.append((n, a))
        elif t > 0.85:
            add_edges.append((n, b))
        else:
            q = pos[a] + (pos[b] - pos[a]) * t
            nid = len(pos) + len(new_pos)
            new_pos.append((q, kind[a], np.nan))
            splits.setdefault(best, []).append((t, nid))
            add_edges.append((n, nid))
    if new_pos:
        pos = np.concatenate([pos, np.asarray([q for q, _, _ in new_pos])])
        kind = np.concatenate([kind, np.asarray([k for _, k, _ in new_pos])])
        fixed_y = np.concatenate([fixed_y, np.full(len(new_pos), np.nan)])
    E_set = set(E_set)
    for ei, lst in splits.items():
        a, b = elist[ei]
        E_set.discard((min(a, b), max(a, b)))
        chain = [a] + [nid for _, nid in sorted(lst)] + [b]
        for u, v in zip(chain[:-1], chain[1:]):
            E_set.add((min(u, v), max(u, v)))
    for u, v in add_edges:
        if u != v:
            E_set.add((min(u, v), max(u, v)))
    log("snapped ends", len(add_edges), "split nodes", len(new_pos))
    # plaza grid nodes <-> nearest path nodes within 4.5 m
    kd = cKDTree(pos)
    pl_idx = np.nonzero(kind == 3)[0]
    nonpl = kind != 3
    for i in pl_idx:
        for j in kd.query_ball_point(pos[i], 4.5):
            if nonpl[j]:
                E_set.add((min(i, j), max(i, j)))

    # ---- 5. buildings: delete nodes inside any footprint; contract through elevated footprints; cut edges through
    # ground footprints
    adj = [set() for _ in range(len(pos))]
    for a, b in E_set:
        adj[a].add(b); adj[b].add(a)
    inside = shapely.contains_xy(ALL, pos[:, 0], pos[:, 1]) | ~shapely.contains_xy(region, pos[:, 0], pos[:, 1])
    log("nodes inside buildings / outside region", int(inside.sum()))
    for n in np.nonzero(inside)[0]:
        nb = [m for m in adj[n] if m != n]
        for i in range(len(nb)):
            for j in range(i + 1, len(nb)):
                adj[nb[i]].add(nb[j]); adj[nb[j]].add(nb[i])
        for m in nb:
            adj[m].discard(n)
        adj[n] = set()
    alive = ~inside
    E_set = set()
    for a in range(len(pos)):
        if not alive[a]:
            continue
        for b in adj[a]:
            if a < b and alive[b]:
                E_set.add((a, b))
    elist = list(E_set)
    segs = shapely.linestrings(np.stack([pos[[a for a, _ in elist]], pos[[b for _, b in elist]]], 1))
    cross = shapely.intersects(Gin, segs)
    # contracted links must stay on the walkable surface-ish (no 100 m shortcuts across lawns)
    ln = shapely.length(segs)
    ok = ~cross & (ln < 40.0)
    elist = [e for e, k in zip(elist, ok) if k]
    log("edges cut by ground footprints / too long", int((~ok).sum()))

    # ---- 6. components >= 10
    uf = UF(len(pos))
    for a, b in elist:
        uf.union(a, b)
    root = np.array([uf.find(i) for i in range(len(pos))])
    rs, rc = np.unique(root[alive], return_counts=True)
    big = set(rs[rc >= 10].tolist())
    keep = alive & np.array([r in big for r in root])
    remap = -np.ones(len(pos), int)
    remap[keep] = np.arange(int(keep.sum()))
    pos, kind, fixed_y = pos[keep], kind[keep], fixed_y[keep]
    elist = [(remap[a], remap[b]) for a, b in elist if keep[a] and keep[b]]
    log("final nodes", len(pos), "edges", len(elist), "components", len(big),
        "largest", int(rc.max()) if len(rc) else 0)
    y = terr.height(pos[:, 0], pos[:, 1])
    y = np.where(np.isnan(fixed_y), y, fixed_y)

    # ---- 7. POIs
    kd = cKDTree(pos)
    deg = np.zeros(len(pos), int)
    for a, b in elist:
        deg[a] += 1; deg[b] += 1

    def nearest_node(points, maxd=60.0):
        points = np.asarray(points, dtype=np.float64).reshape(-1, 2)
        d, i = kd.query(points)
        k = int(np.argmin(d))
        return (int(i[k]), float(d[k])) if d[k] <= maxd else (None, float(d[k]))

    def footprint_samples(p):
        out = []
        for poly in bp.polys_of(p):
            ring = poly.exterior
            n = max(8, int(ring.length / 2.0))
            out += [(q.x, q.y) for q in (ring.interpolate(t, normalized=True) for t in np.linspace(0, 1, n, endpoint=False))]
        return out

    poi = {}

    def add_poi(pid, node, kind_, name, code):
        base, k = pid, 2
        while pid in poi:
            pid = f"{base}_{k}"; k += 1
        poi[pid] = {"node": int(node), "kind": kind_, "name": name, "building_code": code or ""}

    def building_poi(bs, kind_, name, code, pid):
        pts = []
        for b in bs:
            pts += [e["pos_xz"] for e in (b.get("entrances") or [])]
        node, d = (None, 1e9)
        if pts:
            node, d = nearest_node(pts, 25.0)
        if node is None:
            fp = []
            for b in bs:
                fp += footprint_samples(bp.poly_from_rings(np.asarray(b["footprint_xz"]), []))
            node, d = nearest_node(fp, 80.0)
        if node is None:
            log("  POI without walk node within 80 m:", name)
            return False
        add_poi(pid, node, kind_, name, code)
        return True

    blds = [b for b in camp["buildings"] if len(b.get("footprint_xz") or []) >= 3
            and region.contains(Point(b["center_xz"]))]
    # residence halls: one POI per named hall (Hilltop Apartments = one POI for the whole complex)
    halls = {}
    for b in blds:
        if b.get("is_residence_hall") or b.get("category") == "residence_hall":
            halls.setdefault(b.get("name") or b.get("residence_group") or "Residence", []).append(b)
    for name, bs in sorted(halls.items()):
        code = next((b.get("short_code") for b in bs if b.get("short_code")), "")
        building_poi(bs, "residence", name, code, "res_" + slug(name))
    # dining courts (HFS): match by building name
    dn = json.load(open(os.path.join(geo.REF, "dining_rest_stops.json"), encoding="utf-8"))
    by_name = {}
    for b in blds:
        if b.get("name"):
            by_name.setdefault(b["name"].lower(), []).append(b)
    for s in dn["stops"]:
        if s.get("type") != "dining_court":
            continue
        bn = (s.get("building") or "").lower()
        bs = by_name.get(bn) or [b for n_, l in by_name.items() if bn and bn.split(" (")[0] in n_ for b in l][:1]
        nm = s["name"] + " Dining Court" if "dining" not in s["name"].lower() else s["name"]
        if bs:
            building_poi(bs, "dining", nm, bs[0].get("short_code") or "", "dining_" + slug(s["name"]))
        else:
            lx, lz = geo.latlon_to_world(s["lat"], s["lon"])
            if lx is not None:
                node, _ = nearest_node([(lx, lz)], 80.0)
                if node is not None:
                    add_poi("dining_" + slug(s["name"]), node, "dining", nm, "")
    # academic + other named public buildings
    acad_cats = {"academic", "library", "administration", "union_hospitality", "arena", "recreation"}
    seen = set()
    for b in blds:
        if b.get("category") not in acad_cats or not b.get("name"):
            continue
        key = b["name"]
        if key in seen:
            continue
        seen.add(key)
        building_poi([b], "academic", b["name"], b.get("short_code") or "", "bld_" + slug(b.get("short_code") or b["name"]))
    # plazas / malls
    for q in camp["plazas_and_lawns"]:
        if q.get("kind") in ("plaza", "park_mall") and q.get("name"):
            p = Polygon(q["polygon_xz"]).buffer(0)
            c = p.representative_point()
            node, _ = nearest_node([(c.x, c.y)], 60.0)
            if node is None:
                node, _ = nearest_node(footprint_samples(p), 60.0)
            if node is not None:
                add_poi("plaza_" + slug(q["name"]), node, "plaza", q["name"], "")
    # parking: named lots + garages
    for a in camp["areas"]:
        if a.get("class") == "parking" and a.get("name"):
            p = Polygon(a["polygon_xz"]).buffer(0)
            node, _ = nearest_node(footprint_samples(p), 60.0)
            if node is not None:
                add_poi("park_" + slug(a["name"]), node, "parking", a["name"], "")
    for b in blds:
        if b.get("category") == "parking_garage" and b.get("name"):
            building_poi([b], "parking", b["name"], b.get("short_code") or "", "park_" + slug(b["name"]))
    kc = {}
    for v in poi.values():
        kc[v["kind"]] = kc.get(v["kind"], 0) + 1
    log("POIs", len(poi), kc)

    # ---- write
    e = np.asarray(elist, dtype="<i4").reshape(-1, 2)
    with open(os.path.join(OUT_DIR, "walk_graph.bin"), "wb") as f:
        f.write(b"QWG1"); f.write(struct.pack("<3I", 1, len(pos), len(e)))
        f.write(np.stack([pos[:, 0], y, pos[:, 1]], 1).astype("<f4").tobytes())
        f.write(kind.astype(np.uint8).tobytes())
        f.write(e.tobytes())
    meta = {"version": 1, "node_count": int(len(pos)), "edge_count": int(len(e)),
            "kinds": {"0": "footway", "1": "sidewalk", "2": "crosswalk", "3": "plaza", "4": "stairs"},
            "kind_counts": {str(k): int((kind == k).sum()) for k in range(5)},
            "poi": poi}
    json.dump(meta, open(os.path.join(OUT_DIR, "walk_graph.json"), "w", encoding="utf-8"), indent=1)
    log("written", len(pos), "nodes", len(e), "edges")


if __name__ == "__main__":
    main()
