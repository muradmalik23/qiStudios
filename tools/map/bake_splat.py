"""Bake the ground material splat for the campus terrain (terrain worker).

Output: data/purdue/ground_splat.bin  RGBA8, row-major (j = +Z rows, i = +X cols), 2 m/px over the 2 m terrain grid rect.
        Pixel (i,j) covers world [ox + i*px, ox + (i+1)*px] x [oz + j*px, oz + (j+1)*px].
        R = grass (default)   G = asphalt (roads, parking, aprons/runways)   B = concrete paving (walks, plazas)   A = dirt / mulch beds / woods floor.   Weights sum to 255 except on river / pond beds,
        where the deficit 1 - sum/255 is the wet-bed weight.
Adds "splat" to data/purdue/terrain_meta.json.
Sources: .tools/purdue_ref roads_paths.json (buffered by width), green_parking_water.json, buildings.json.
Rasterised at 1 m with cv2 (anti-aliased), area-downsampled to 2 m, light blur -> soft edges.
Usage: python tools/map/bake_splat.py   (run after bake_terrain.py)
"""
from __future__ import annotations
import json, os, sys, time
import numpy as np
import cv2
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402

PX = 2.0
SS = 2            # raster supersample (1 m)

ROAD_W = {"motorway": 14.0, "trunk": 13.0, "primary": 12.0, "secondary": 10.0, "tertiary": 8.5, "residential": 7.0,
          "unclassified": 6.5, "service": 4.5, "primary_link": 6.5, "secondary_link": 6.0, "tertiary_link": 6.0,
          "living_street": 5.5, "track": 3.0, "raceway": 6.0}
PATH_W = {"footway": 2.4, "path": 1.8, "cycleway": 2.6, "steps": 2.6, "pedestrian": 6.0, "corridor": 2.0,
          "sidewalk": 2.0, "crossing": 3.0}
UNPAVED = {"unpaved", "dirt", "gravel", "earth", "ground", "grass", "mud", "sand", "fine_gravel", "woodchips"}
ROAD_CLIP_RECT = (-3170.0, -2402.0, 1890.0, 2658.0)   # roads worker's mesh clip rect (x0, z0, x1, z1)


def log(*a):
    print(f"[bake_splat {time.strftime('%H:%M:%S')}]", *a, flush=True)


class Raster:
    def __init__(self, ox, oz, w, h, res):
        self.ox, self.oz, self.res = ox, oz, res
        self.w, self.h = w, h

    def px(self, x, z):
        # cv2 shift=4 fixed point; pixel centres at (i+0.5)*res
        u = (np.asarray(x) - self.ox) / self.res - 0.5
        v = (np.asarray(z) - self.oz) / self.res - 0.5
        return np.round(np.column_stack([u, v]) * 16).astype(np.int32)

    def new(self):
        return np.zeros((self.h, self.w), np.uint8)

    def line(self, img, x, z, width_m, val=255):
        pts = self.px(x, z)
        t = max(1, int(round(width_m / self.res)))
        cv2.polylines(img, [pts], False, val, thickness=t, lineType=cv2.LINE_AA, shift=4)

    def poly(self, img, rings_xz, val=255):
        if not rings_xz:
            return
        cv2.fillPoly(img, [self.px(r[:, 0], r[:, 1]) for r in rings_xz], val, lineType=cv2.LINE_AA, shift=4)


def ll_ring(ring):
    a = np.asarray(ring, dtype=np.float64)
    x, z = geo.latlon_to_world(a[:, 0], a[:, 1])
    return np.column_stack([x, z])


def main():
    t0 = time.time()
    meta_path = os.path.join(geo.OUT_DIR, "terrain_meta.json")
    meta = json.load(open(meta_path))
    nm = meta["near"]
    ox, oz = nm["origin_x"], nm["origin_z"]
    W = int(round((nm["w"] - 1) * nm["spacing"] / PX))
    H = int(round((nm["h"] - 1) * nm["spacing"] / PX))
    R = Raster(ox, oz, W * SS, H * SS, PX / SS)
    asphalt = R.new(); paving = R.new(); dirt = R.new(); grass_force = R.new()
    dirt_soft = R.new()  # partial-weight dirt (woods floor, gardens, playgrounds)
    water = R.new()      # river / pond beds

    # ---- areas
    gpw = json.load(open(os.path.join(geo.REF, "green_parking_water.json"), encoding="utf-8"))
    for f in gpw["features"]:
        cls = f["class"]
        geom = f["geometry"]
        if not geom or len(geom[0]) < 3:
            continue
        rings = [ll_ring(r) for r in geom if len(r) >= 3]
        tags = f.get("tags") or {}
        if cls == "amenity=parking":
            if tags.get("parking") in ("underground", "multi-storey", "rooftop"):
                continue
            R.poly(asphalt, rings)
        elif cls in ("aeroway=runway", "aeroway=taxiway", "aeroway=apron"):
            if len(geom[0]) >= 4 and np.allclose(geom[0][0], geom[0][-1]):
                R.poly(asphalt, rings)
            else:
                for r in rings:
                    R.line(asphalt, r[:, 0], r[:, 1], 30.0 if cls.endswith("runway") else 18.0)
        elif cls == "leisure=track":
            if np.allclose(geom[0][0], geom[0][-1]):
                R.poly(asphalt, rings)
        elif cls in ("natural=wood", "landuse=forest"):
            R.poly(dirt_soft, rings, 255)   # woods floor (leaf litter + moss, shaded in terrain_campus)
        elif cls == "natural=scrub":
            R.poly(dirt_soft, rings, 120)
        elif cls in ("leisure=playground",):
            R.poly(dirt_soft, rings, 200)
        elif cls == "natural=water":
            # tiny OSM water blobs (e.g. 'Sinninger Pond', ~50 m2 by the Bell Tower) read as a dark pit: keep grass
            r0 = rings[0]
            area = 0.5 * abs(float(np.dot(r0[:, 0], np.roll(r0[:, 1], 1)) - np.dot(r0[:, 1], np.roll(r0[:, 0], 1))))
            if area < 150.0 or tags.get("name") == "Sinninger Pond":
                continue
            R.poly(water, rings)            # encoded as weight deficit (sum < 255) -> wet bed in the shader
        elif cls in ("leisure=pitch", "leisure=golf_course"):
            R.poly(grass_force, rings, 200)
        # landuse=farmland: left as grass; the shader tints the countryside by distance from campus
    log("areas done")

    # ---- building footprints -> thin dark mulch / drip-edge bed (footprint + ~1.2 m), not a bright paved halo
    bj = json.load(open(os.path.join(geo.REF, "buildings.json"), encoding="utf-8"))
    bimg = R.new()
    for b in bj["buildings"]:
        rings = [ll_ring(r) for r in (b.get("outer_rings") or []) if len(r) >= 3]
        R.poly(bimg, rings)
    k = int(round(1.2 / R.res)) * 2 + 1
    bimg = cv2.dilate(bimg, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k)))
    dirt_soft = np.maximum(dirt_soft, (bimg.astype(np.float32) * 0.55).astype(np.uint8))
    log("buildings done", len(bj["buildings"]))

    # ---- roads & paths.  Drawn into their own layers, slimmer than the real width (the draped road / walk meshes
    # carry the exact edges near the camera; a full-width soft splat line peeks out as a grey halo beside them),
    # then faded across the band between the campus bbox and the road-mesh clip rect exactly like the roads
    # worker's mesh dither, so splat roads never stop abruptly at the near-grid edge.
    rp = json.load(open(os.path.join(geo.REF, "roads_paths.json"), encoding="utf-8"))
    r_asph = R.new(); r_pav = R.new(); r_dirt = R.new()
    layer_of = {id(asphalt): r_asph, id(paving): r_pav, id(dirt): r_dirt}
    nroad = npath = 0
    for w in rp["ways"]:
        if w.get("bridge") not in (None, "no") or w.get("tunnel") not in (None, "no"):
            continue
        if w.get("layer") not in (None, "0") and str(w.get("layer")).lstrip("-").isdigit() and int(w["layer"]) < 0:
            continue
        pts = ll_ring(w["points"])
        if len(pts) < 2:
            continue
        hw = w.get("highway")
        surf = (w.get("surface") or "").lower()
        area = (w.get("tags") or {}).get("area") == "yes"
        width = w.get("width_m")
        if w["kind"] == "road" or hw in ("track", "raceway"):
            if width is None:
                width = ROAD_W.get(hw, 6.0)
                lanes = w.get("lanes")
                if lanes and str(lanes).isdigit():
                    width = max(width, int(lanes) * 3.3 + 1.0)
            target = layer_of[id(dirt if surf in UNPAVED else asphalt)]
            if area:
                R.poly(target, [pts])
            else:
                R.line(target, pts[:, 0], pts[:, 1], max(2.0, float(width) - 1.0))
            nroad += 1
        else:
            kind = w.get("footway") or hw
            if width is None:
                width = PATH_W.get(kind, PATH_W.get(hw, 2.0))
            if surf in UNPAVED:
                target = r_dirt
            elif surf == "asphalt" or hw == "cycleway":
                target = r_asph
            else:
                target = r_pav
            if area or hw == "pedestrian" and np.allclose(pts[0], pts[-1]) and len(pts) > 3:
                R.poly(target, [pts])
            else:
                R.line(target, pts[:, 0], pts[:, 1], max(1.0, float(width) * 0.6))
            npath += 1
    log("roads", nroad, "paths", npath)
    # clip fade (matches roads worker: full strength right up to ROAD_CLIP_RECT, dithered out over the last 2 m
    # inside it; far_roads.bin takes over beyond). No bbox->clip band fade any more.
    cx0, cz0, cx1, cz1 = ROAD_CLIP_RECT
    xs = ox + (np.arange(R.w) + 0.5) * R.res
    zs = oz + (np.arange(R.h) + 0.5) * R.res
    dx = np.minimum(xs - cx0, cx1 - xs)
    dz = np.minimum(zs - cz0, cz1 - zs)
    t = np.minimum(dz[:, None], dx[None, :]).astype(np.float32)
    fade = (t / 2.0).clip(0.0, 1.0)
    for src, dst in ((r_asph, asphalt), (r_pav, paving), (r_dirt, dirt)):
        np.maximum(dst, (src.astype(np.float32) * fade).astype(np.uint8), out=dst)
    # line mask: where the vector road/walk meshes cover the ground (same fade as the roads worker's clip band).
    # The shader moves paved/dirt weight back to grass under this mask near the camera, so the 2 m splat
    # never bleeds a grey band beside the (narrower) meshes; at distance the splat still shows the roads.
    Lraw = np.maximum(np.maximum(r_asph, r_pav), r_dirt).astype(np.float32) / 255.0 * fade
    Lm = Lraw.reshape(H, SS, W, SS).max(axis=(1, 3))          # any coverage in the 2 m texel
    Lm = ndimage.grey_dilation(Lm, size=(3, 3))               # cover the splat's bilinear/gaussian spread
    Lm = ndimage.gaussian_filter(Lm, 0.6).clip(0, 1)
    lines_u8 = np.floor(Lm * 255.0 + 0.5).astype(np.uint8)
    del Lraw, Lm
    del r_asph, r_pav, r_dirt, t, fade

    # ---- combine at 1 m, downsample to 2 m
    def f(a):
        return a.astype(np.float32) / 255.0
    A = f(asphalt); P = f(paving); D = np.maximum(f(dirt), f(dirt_soft)); G_force = f(grass_force)
    D = D * (1.0 - G_force)
    a = A
    p = P * (1 - a)
    d = D * (1 - a - p).clip(0, 1)
    g = (1 - a - p - d).clip(0, 1)
    stack = np.stack([g, a, p, d], axis=-1)
    stack = stack.reshape(H, SS, W, SS, 4).mean(axis=(1, 3))
    for c in range(4):
        stack[..., c] = ndimage.gaussian_filter(stack[..., c], 0.45)
    s = stack.sum(-1, keepdims=True)
    stack = stack / np.maximum(s, 1e-6)
    # water bed: the weights sum to 255*(1-water); the deficit is the water weight (soft bank edge)
    wm = f(water)
    wm = cv2.erode(wm, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)))  # keep ~1 m of bank outside
    wm = wm.reshape(H, SS, W, SS).mean(axis=(1, 3))
    wm = ndimage.gaussian_filter(wm, 0.8).clip(0, 1)
    # fade the wet bed out across walkways' water map-edge band, exactly like the terrain carve (bake_terrain)
    from bake_terrain import water_edge_keep
    wx = ox + (np.arange(W) + 0.5) * PX
    wz = oz + (np.arange(H) + 0.5) * PX
    wm = wm * water_edge_keep(wx[None, :], wz[:, None])
    stack = stack * (1.0 - wm[..., None])
    target_sum = np.floor(255.0 * (1.0 - wm) + 0.5).astype(np.int32)
    q = np.floor(stack * 255.0 + 0.5).astype(np.int32)
    # make the bytes sum to exactly target_sum: fix residue on the largest channel
    resid = target_sum - q.sum(-1)
    am = q.argmax(-1)
    np.put_along_axis(q, am[..., None], np.take_along_axis(q, am[..., None], -1) + resid[..., None], -1)
    out = q.clip(0, 255).astype(np.uint8)

    def write_swap(arr, name):
        out_path = os.path.join(geo.OUT_DIR, name)
        tmp_path = out_path + ".tmp"
        arr.tofile(tmp_path)
        for attempt in range(60):   # other agents' Godot runs may be reading the file right now (Windows lock)
            try:
                os.replace(tmp_path, out_path)
                return
            except OSError:
                time.sleep(1.0)
        raise SystemExit("could not replace " + out_path)
    write_swap(lines_u8, "ground_splat_lines.bin")
    write_swap(out, "ground_splat.bin")
    meta = json.load(open(meta_path))
    meta["splat"] = {"file": "ground_splat.bin", "format": "RGBA8", "channels": ["grass", "asphalt", "paving", "dirt"],
                     "origin_x": ox, "origin_z": oz, "px_m": PX, "w": W, "h": H,
                     "water": "river/pond bed weight = 1 - (R+G+B+A)/255",
                     "lines": "ground_splat_lines.bin", "lines_format": "R8 (vector road/walk mesh coverage, same grid)",
                     "note": "pixel (i,j) covers [origin + i*px, origin + (i+1)*px]; row-major, j = +Z"}
    with open(meta_path + ".tmp", "w") as fh:
        json.dump(meta, fh, indent=1)
    for attempt in range(60):
        try:
            os.replace(meta_path + ".tmp", meta_path)
            break
        except OSError:
            time.sleep(1.0)
    cov = out.reshape(-1, 4).astype(np.float64).mean(0) / 255
    log("coverage grass/asphalt/paving/dirt", np.round(cov, 3))
    # preview
    try:
        from PIL import Image
        col = (out[..., 0:1] / 255.0 * np.array([70, 120, 50]) + out[..., 1:2] / 255.0 * np.array([40, 40, 45])
               + out[..., 2:3] / 255.0 * np.array([190, 185, 175]) + out[..., 3:4] / 255.0 * np.array([110, 75, 45]))
        os.makedirs(os.path.join(geo.REPO, "build", "logs", "map"), exist_ok=True)
        Image.fromarray(col.clip(0, 255).astype(np.uint8)).save(os.path.join(geo.REPO, "build", "logs", "map", "splat_preview.png"))
    except Exception as ex:  # noqa: BLE001
        log("preview failed", ex)
    log("done", W, H, round(time.time() - t0, 1), "s")


if __name__ == "__main__":
    main()

