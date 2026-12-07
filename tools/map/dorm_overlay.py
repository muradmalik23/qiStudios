"""Overlay projected hall footprints (base+roof outline) onto dorms_audit captures to verify identification."""
import json, math, re, sys, glob, os
import numpy as np
from PIL import Image, ImageDraw

REPO = r"C:\Users\Murad\Documents\Projects\qiStudios"
TAG = sys.argv[1] if len(sys.argv) > 1 else "dorms_audit"
log = sorted(glob.glob(REPO + rf"\build\logs\map\capture_{TAG}_*.log"))[-1]
eyes = {}
for line in open(log, encoding="utf-8", errors="ignore"):
    m = re.search(r"OK\s+(\S+) eye=\(([-\d.]+),([-\d.]+),([-\d.]+)\)", line)
    if m:
        eyes[m.group(1)] = tuple(float(m.group(i)) for i in (2, 3, 4))
views = {v["name"]: v for v in json.load(open(REPO + r"\tools\map\views.json"))["views"]}
osm = json.load(open(REPO + r"\data\purdue\campus_osm.json", encoding="utf-8"))
bld = {b["id"]: b for b in osm["buildings"]}
out = REPO + rf"\build\captures\map\{TAG}_overlay"
os.makedirs(out, exist_ok=True)
for name, eye in eyes.items():
    v = views[name]
    ids = re.search(r"ids=([^;]+)", v.get("note", ""))
    ids = ids.group(1).split(",") if ids else []
    if not ids:
        continue
    bs = [bld[i] for i in ids]
    base = min(b["base_y"] for b in bs)
    tx, ty, tz = v["target"]
    # target ground ~ base of hall (approx)
    T = np.array([tx, base + ty, tz]); E = np.array(eye)
    f = T - E; f /= np.linalg.norm(f)
    r = np.cross(f, [0, 1, 0]); r /= np.linalg.norm(r)
    u = np.cross(r, f)
    im = Image.open(REPO + rf"\build\captures\map\{TAG}\{name}.png").convert("RGB")
    W, H = im.size
    fy = 1.0 / math.tan(math.radians(v.get("fov", 60)) / 2)
    def P(p):
        d = np.array(p) - E
        z = d @ f
        if z < 0.5:
            return None
        return (W / 2 + (d @ r) / z * fy * H / 2, H / 2 - (d @ u) / z * fy * H / 2)
    dr = ImageDraw.Draw(im)
    for b in bs:
        for yy, col in ((b["base_y"], (255, 0, 255)), (b["base_y"] + b["height_m"], (0, 255, 255))):
            pts = [P((x, yy, z)) for x, z in b["footprint_xz"]]
            pts = [p for p in pts if p]
            if len(pts) > 2:
                dr.line(pts + [pts[0]], fill=col, width=3)
    dr.ellipse([W / 2 - 6, H / 2 - 6, W / 2 + 6, H / 2 + 6], outline=(255, 255, 0), width=3)
    im.resize((W // 2, H // 2)).save(out + rf"\{name}.png")
print("overlays ->", out, len(eyes))
