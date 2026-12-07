"""Shared geo helpers for the BOILER DOWN map bake (MAP team).

WORLD FRAME (binding, matches OsmCampusLoader / world/osm/purdue_osm_1to1.json):
  origin  = Purdue Bell Tower, lat 40.4272802, lon -86.9140682 (OSM way/301837711)
  x [m]   = (lon - LON0) * M_PER_DEG_LON          (+X = east)
  z [m]   = -(lat - LAT0) * M_PER_DEG_LAT         (+Z = south, -Z = north)
  y [m]   = NAVD88 elevation - DATUM_ELEV_M       (Y=0 = ground at the Bell Tower plaza)
  1 unit = 1 metre. Simple equirectangular projection (error < 0.1 % inside the bbox).

DEM: USGS 1 m bare-earth LiDAR 2017 (EPSG:26916, UTM 16N NAD83), full 10x10 km tile in
.tools/purdue_ref/elevation/. Sampling goes world(x,z) -> lat/lon -> UTM -> bilinear on DEM.
"""
from __future__ import annotations
import json, math, os
import numpy as np

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
REF = os.path.join(REPO, ".tools", "purdue_ref")
ELEV_DIR = os.path.join(REF, "elevation")
OUT_DIR = os.path.join(REPO, "data", "purdue")

LAT0 = 40.4272802
LON0 = -86.9140682
M_PER_DEG_LON = 84740.0827
M_PER_DEG_LAT = 111132.0

# Campus bbox (lat/lon) -> world rect
BBOX_LAT = (40.405, 40.447)
BBOX_LON = (-86.945, -86.898)

DEM_TIF = os.path.join(ELEV_DIR, "USGS_1M_16_x50y448_IN_Indiana_Statewide_LiDAR_2017_B17.tif")
DEM_CACHE = os.path.join(ELEV_DIR, "_full_tile_f32.npy")
DEM_CACHE_META = os.path.join(ELEV_DIR, "_full_tile_meta.json")

# Elevation datum: filled lazily from the DEM at the Bell Tower plaza (see datum_elev()).
_DATUM_CACHE = os.path.join(OUT_DIR, "datum.json")


def latlon_to_world(lat, lon):
    lat = np.asarray(lat, dtype=np.float64); lon = np.asarray(lon, dtype=np.float64)
    return (lon - LON0) * M_PER_DEG_LON, -(lat - LAT0) * M_PER_DEG_LAT


def world_to_latlon(x, z):
    x = np.asarray(x, dtype=np.float64); z = np.asarray(z, dtype=np.float64)
    return LAT0 - z / M_PER_DEG_LAT, LON0 + x / M_PER_DEG_LON


def bbox_world_rect():
    """(min_x, min_z, max_x, max_z) of the lat/lon bbox in world metres."""
    x0, z_s = latlon_to_world(BBOX_LAT[0], BBOX_LON[0])
    x1, z_n = latlon_to_world(BBOX_LAT[1], BBOX_LON[1])
    return float(x0), float(z_n), float(x1), float(z_s)


_TRANSFORMER = None


def latlon_to_utm(lat, lon):
    global _TRANSFORMER
    if _TRANSFORMER is None:
        from pyproj import Transformer
        _TRANSFORMER = Transformer.from_crs("EPSG:4269", "EPSG:26916", always_xy=True)
    e, n = _TRANSFORMER.transform(np.asarray(lon, dtype=np.float64), np.asarray(lat, dtype=np.float64))
    return np.asarray(e), np.asarray(n)


class Dem:
    """Full 10x10 km DEM tile, bilinear sampling in world coordinates."""

    def __init__(self):
        if os.path.exists(DEM_CACHE) and os.path.exists(DEM_CACHE_META):
            self.arr = np.load(DEM_CACHE, mmap_mode="r")
            m = json.load(open(DEM_CACHE_META))
        else:
            import tifffile
            with tifffile.TiffFile(DEM_TIF) as t:
                p = t.pages[0]
                arr = p.asarray().astype(np.float32)
                tp = p.tags["ModelTiepointTag"].value
                sc = p.tags["ModelPixelScaleTag"].value
                nd = p.tags.get("GDAL_NODATA")
                nd = float(nd.value) if nd else None
            if nd is not None:
                arr[arr == nd] = np.nan
            arr[arr < -1000] = np.nan
            # fill NaNs (water / voids) with nearest valid neighbour
            if np.isnan(arr).any():
                from scipy import ndimage
                mask = np.isnan(arr)
                idx = ndimage.distance_transform_edt(mask, return_distances=False, return_indices=True)
                arr = arr[tuple(idx)]
            np.save(DEM_CACHE, arr)
            m = {"x0": tp[3], "y0": tp[4], "sx": sc[0], "sy": sc[1], "shape": list(arr.shape)}
            json.dump(m, open(DEM_CACHE_META, "w"))
            self.arr = np.load(DEM_CACHE, mmap_mode="r")
        self.x0, self.y0, self.sx, self.sy = m["x0"], m["y0"], m["sx"], m["sy"]
        self.rows, self.cols = self.arr.shape

    def utm_extent(self):
        return self.x0, self.y0 - self.rows * self.sy, self.x0 + self.cols * self.sx, self.y0

    def sample_utm(self, e, n):
        # pixel-is-area: centre of pixel (r,c) is x0+(c+0.5)sx
        c = (np.asarray(e) - self.x0) / self.sx - 0.5
        r = (self.y0 - np.asarray(n)) / self.sy - 0.5
        c = np.clip(c, 0, self.cols - 1.001); r = np.clip(r, 0, self.rows - 1.001)
        c0 = np.floor(c).astype(np.int64); r0 = np.floor(r).astype(np.int64)
        fc = c - c0; fr = r - r0
        a = self.arr
        v00 = a[r0, c0]; v01 = a[r0, c0 + 1]; v10 = a[r0 + 1, c0]; v11 = a[r0 + 1, c0 + 1]
        return (v00 * (1 - fc) * (1 - fr) + v01 * fc * (1 - fr) + v10 * (1 - fc) * fr + v11 * fc * fr).astype(np.float64)

    def sample_world_elev(self, x, z):
        lat, lon = world_to_latlon(x, z)
        e, n = latlon_to_utm(lat, lon)
        return self.sample_utm(e, n)

    def sample_world_y(self, x, z):
        return self.sample_world_elev(x, z) - datum_elev(self)


_DATUM = None


def datum_elev(dem: Dem | None = None) -> float:
    """NAVD88 elevation that maps to world Y=0: median ground in a 6 m disc around the
    Bell Tower plaza spawn area (0,0)-(0,42). Cached in data/purdue/datum.json."""
    global _DATUM
    if _DATUM is not None:
        return _DATUM
    if os.path.exists(_DATUM_CACHE):
        _DATUM = float(json.load(open(_DATUM_CACHE))["datum_navd88_m"])
        return _DATUM
    dem = dem or Dem()
    xs, zs = np.meshgrid(np.arange(-6, 7, 1.0), np.arange(-6, 7, 1.0))
    sel = xs ** 2 + zs ** 2 <= 36
    # Bell Tower base is a solid shaft (~5x5 m) - sample the plaza ring 4..10 m out instead
    ring_x, ring_z = [], []
    for ang in np.linspace(0, 2 * math.pi, 48, endpoint=False):
        for rr in (5.0, 7.0, 9.0):
            ring_x.append(rr * math.cos(ang)); ring_z.append(rr * math.sin(ang))
    lat, lon = world_to_latlon(np.array(ring_x), np.array(ring_z))
    e, n = latlon_to_utm(lat, lon)
    _DATUM = float(np.median(dem.sample_utm(e, n)))
    os.makedirs(OUT_DIR, exist_ok=True)
    spawn = float(np.max(dem.sample_world_elev(np.array([0.0, 0.0, 1.0, -1.0]), np.array([42.0, 41.0, 42.0, 42.0])))) - _DATUM
    json.dump({"datum_navd88_m": _DATUM, "note": "world Y = NAVD88 - datum; datum = median DEM ring 5-9 m around Bell Tower",
               "spawn_0_42_y": spawn}, open(_DATUM_CACHE, "w"), indent=1)
    return _DATUM


if __name__ == "__main__":
    d = Dem()
    print("tile utm extent", d.utm_extent(), d.arr.shape)
    print("bbox world rect", bbox_world_rect())
    print("datum", datum_elev(d))
    for name, x, z in [("bell", 0, 0), ("spawn", 0, 42), ("eng_fountain", 23, -152), ("rossade", -372, -819),
                       ("pmu", 243, 268), ("slayter_approx", -360, -1000), ("wabash_east", 1300, 400)]:
        print(name, round(float(d.sample_world_y(np.array([x]), np.array([z]))[0]), 2))
