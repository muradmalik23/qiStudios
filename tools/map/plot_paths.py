"""Debug top-down plot of baked path layers: python tools/map/plot_paths.py cx cz half_m out.png"""
import json, os, struct, sys
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.collections import PolyCollection

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa

OUT = os.path.join(geo.OUT_DIR, "paths")
COL = {"parking": "#3a3a3c", "pitch": None, "paving_concrete": "#cfcac0", "paving_brick": "#9a4a36",
       "paving_asphalt": "#55575a", "paving_dirt": "#8a7454", "paving_steps": "#a0a0a8", "edging": None,
       "parking_lines": "#ffffff", "pitch_lines": "#ffffff", "water": "#3a6a8a"}
ORDER = ["water", "parking", "pitch", "paving_concrete", "paving_brick", "paving_asphalt", "paving_dirt",
         "paving_steps", "edging", "parking_lines", "pitch_lines"]


def read(path):
    b = open(path, "rb").read()
    vc, ic, fl = struct.unpack_from("<III", b, 4)
    o = 16
    pos = np.frombuffer(b, "<f4", vc * 3, o).reshape(-1, 3); o += vc * 12
    o += vc * 12
    col = None
    if fl & 1:
        col = np.frombuffer(b, np.uint8, vc * 4, o).reshape(-1, 4); o += vc * 4
    idx = np.frombuffer(b, "<u4", ic, o).reshape(-1, 3)
    return pos, col, idx


def main():
    cx, cz, half = float(sys.argv[1]), float(sys.argv[2]), float(sys.argv[3])
    out = sys.argv[4]
    idx = json.load(open(os.path.join(OUT, "index.json")))
    fig, ax = plt.subplots(figsize=(12, 12), dpi=100)
    ax.set_facecolor("#5f8a4a")
    surf = os.path.join(geo.OUT_DIR, "paths", "surfaces_xz.json")
    s = json.load(open(surf))
    for it in s["roads_used"]:
        o = np.asarray(it["outer"])
        if np.any((np.abs(o[:, 0] - cx) < half * 1.5) & (np.abs(o[:, 1] - cz) < half * 1.5)):
            ax.fill(o[:, 0], o[:, 1], color="#2a2a2a", zorder=0.5)
    for layer in ORDER:
        for key, ent in idx["chunks"].items():
            if layer not in ent:
                continue
            a = ent[layer]["aabb"]
            if a[3] < cx - half or a[0] > cx + half or a[5] < cz - half or a[2] > cz + half:
                continue
            pos, col, tri = read(os.path.join(OUT, ent[layer]["file"]))
            polys = pos[:, [0, 2]][tri]
            if COL[layer] is None:
                fc = col[tri[:, 0], :3] / 255.0
            else:
                fc = COL[layer]
            ax.add_collection(PolyCollection(polys, facecolors=fc, edgecolors="none", zorder=ORDER.index(layer) + 1))
    tb = np.fromfile(os.path.join(OUT, "trees.bin"), "<f4").reshape(-1, 6)
    m = (np.abs(tb[:, 0] - cx) < half) & (np.abs(tb[:, 2] - cz) < half)
    ax.scatter(tb[m, 0], tb[m, 2], s=18, c="#1f4a1a", zorder=30)
    ax.set_xlim(cx - half, cx + half); ax.set_ylim(cz + half, cz - half)
    ax.set_aspect("equal")
    fig.savefig(out, bbox_inches="tight")


if __name__ == "__main__":
    main()
