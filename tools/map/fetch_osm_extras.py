"""Fetch extra OSM data for the campus bake (MAP team, osm-data worker).

Caches to .tools/purdue_ref/raw/:
  osm_entrances.json   - every entrance=* node in the campus bbox (used for building door positions)
  osm_dorm_search.json - named features matching residence-hall names that are missing from
                         residence_halls.json (Third Street Suites, Griffin, Hilltop, Graduate House, ...)
Run once; bake_osm.py / audit_dorms.py read the caches (they never hit the network).
Data (c) OpenStreetMap contributors, ODbL 1.0, via Overpass API.
"""
from __future__ import annotations
import json, os, sys, time, urllib.parse, urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geo  # noqa: E402

RAW = os.path.join(geo.REF, "raw")
URL = "https://overpass-api.de/api/interpreter"
BB = f"{geo.BBOX_LAT[0]},{geo.BBOX_LON[0]},{geo.BBOX_LAT[1]},{geo.BBOX_LON[1]}"


def overpass(q: str) -> dict:
    data = urllib.parse.urlencode({"data": q}).encode()
    for attempt in range(4):
        try:
            req = urllib.request.Request(URL, data=data, headers={"User-Agent": "qiStudios-map-bake/1.0"})
            with urllib.request.urlopen(req, timeout=180) as r:
                return json.loads(r.read().decode("utf-8"))
        except Exception as e:  # pragma: no cover - network
            print("overpass error", attempt, e)
            time.sleep(10 * (attempt + 1))
    raise SystemExit("overpass failed")


def main():
    os.makedirs(RAW, exist_ok=True)
    ent = overpass(f'[out:json][timeout:120];node["entrance"]({BB});out body;')
    json.dump(ent, open(os.path.join(RAW, "osm_entrances.json"), "w"), indent=0)
    print("entrances", len(ent.get("elements", [])))
    names = "Third Street|3rd Street|Griffin|Hilltop|Graduate House|South Hall|Benchmark|Fowler|Hawkins|Village|Aspire|Meredith|Honors|Parker|First Street|3rd and West|Residence|Hall$"
    q = (f'[out:json][timeout:120];(nwr["name"~"{names}",i]({BB});'
         f'nwr["building"="dormitory"]({BB});nwr["building"="residential"]["operator"~"Purdue",i]({BB}););out tags center;')
    srch = overpass(q)
    json.dump(srch, open(os.path.join(RAW, "osm_dorm_search.json"), "w"), indent=0)
    print("search", len(srch.get("elements", [])))
    for e in srch.get("elements", []):
        t = e.get("tags", {})
        c = e.get("center") or {"lat": e.get("lat"), "lon": e.get("lon")}
        print(f'{e["type"]}/{e["id"]}', t.get("name"), t.get("building"), t.get("amenity"), c)


if __name__ == "__main__":
    main()
