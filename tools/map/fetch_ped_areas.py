"""Fetch OSM pedestrian areas missing from .tools/purdue_ref (walkways worker helper).
Writes .tools/purdue_ref/raw/walkways/ped_areas.json (Overpass JSON, out geom)."""
import json, os, urllib.parse, urllib.request, collections, sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(REPO, ".tools", "purdue_ref", "raw", "walkways", "ped_areas.json")
BB = "(40.405,-86.945,40.447,-86.898)"
Q = f"""[out:json][timeout:90];
(
 way["area:highway"]{BB};
 way["highway"]["area"="yes"]{BB};
 relation["highway"="pedestrian"]{BB};
 way["place"="square"]{BB};
 way["amenity"="fountain"]{BB};
 node["amenity"="fountain"]{BB};
 way["man_made"="bridge"]{BB};
 way["leisure"="pitch"]{BB};
 way["leisure"="track"]{BB};
 way["barrier"="hedge"]{BB};
 way["natural"="tree_row"]{BB};
 way["landuse"="flowerbed"]{BB};
);
out geom tags;"""

if __name__ == "__main__":
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    req = urllib.request.Request("https://overpass-api.de/api/interpreter",
                                 data=urllib.parse.urlencode({"data": Q}).encode(),
                                 headers={"User-Agent": "qiStudios-map-bake/1.0"})
    raw = urllib.request.urlopen(req, timeout=180).read()
    open(OUT, "wb").write(raw)
    d = json.loads(raw)
    c = collections.Counter()
    for e in d["elements"]:
        t = e.get("tags", {})
        key = next((f"{k}={t[k]}" for k in ("area:highway", "place", "amenity", "man_made", "leisure", "barrier", "natural", "landuse", "highway") if k in t), "?")
        c[(e["type"], key)] += 1
    print(len(d["elements"]))
    for k, v in c.most_common():
        print(k, v)
