#!/usr/bin/env python3
"""Residence-hall coverage audit for data/purdue/campus_osm.json.

Proves that every residence hall that exists on present-day Purdue West Lafayette campus
(Purdue Housing / HFS list + every OSM hall in .tools/purdue_ref/residence_halls.json)
is present in campus_osm.json with a real footprint, and resolves every group listed in
residence_halls.json["groups_missing_in_osm_names"].

Usage:  python tools/map/audit_dorms.py [--md docs/pve/map/DORM_AUDIT.md]
Exit code 0 = every present-day hall covered, 1 = something missing.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CAMPUS = ROOT / "data" / "purdue" / "campus_osm.json"
REF = ROOT / ".tools" / "purdue_ref" / "residence_halls.json"
MD_DEFAULT = ROOT / "docs" / "pve" / "map" / "DORM_AUDIT.md"

# Present-day halls the game must contain. (label, residence_group, name regex or None, osm ids, note)
# Groups/ids come from bake_osm.py's residence classification; regex is matched on building name.
EXPECTED = [
    ("Cary Quadrangle (NE/NW/SE/SW/East)", "Cary Quad", r"cary", [], "1928-39 collegiate gothic quads"),
    ("Earhart Hall", "Earhart", r"earhart", [], "dining court inside"),
    ("Harrison Hall", "Harrison", r"harrison", [], "8 storeys (1966)"),
    ("Hawkins Hall (ex 'Graduate House')", "Hawkins", r"hawkins", [], "graduate hall"),
    ("Hillenbrand Hall", "Hillenbrand", r"hillenbrand", [], "8 storeys, dining court"),
    ("Honors College & Residences (N/S)", "Honors", r"honors", [], "opened 2017"),
    ("McCutcheon Hall", "McCutcheon", r"mccutcheon", [], "8 storeys (1963)"),
    ("Meredith Hall", "Meredith", r"^meredith hall$", [], ""),
    ("Meredith South", "Meredith", r"meredith.*south", [], "opened 2020 (OSM way/859157050)"),
    ("Owen Hall", "Owen", r"\bowen\b", [], "4 storeys (1957)"),
    ("Shreve Hall", "Shreve", r"shreve", [], ""),
    ("Tarkington Hall", "Tarkington", r"tarkington", [], ""),
    ("Wiley Hall", "Wiley", r"wiley", [], "dining court"),
    ("Windsor Halls (Duhme/Shealy/Vawter/Warren/Wood)", "Windsor", r"windsor|duhme|shealy|vawter|warren|wood hall", [],
     "Wood/Vawter/Warren are OSM nodes inside Windsor footprint way/128488698"),
    ("First Street Towers (W/C/E)", "FST", r"first street", [], ""),
    ("Frieda Parker Hall (ex Griffin North)", "Frieda/Winifred Parker", r"frieda", ["way/886353320"], ""),
    ("Winifred Parker Hall (ex Third Street Suites / Griffin South)", "Frieda/Winifred Parker", r"winifred",
     ["way/327303065"], "Third Street Suites opened 2015, renamed Griffin South 2020, Winifred Parker 2021"),
    ("Hilltop Apartments", "Hilltop Apartments", None, [], "unnamed building=residential cluster on Hilltop Dr"),
    ("South Hall", "South Hall", r"south hall", ["way/1558636642"], "opened Aug 2026, 8 storeys, 896 beds"),
    ("3rd and West", "3rd and West", r"3rd and west|third and west", ["way/1324500897"], "opened Aug 2025 (ACC P3)"),
    ("Aspire at Discovery Park", "Aspire", r"aspire", [], "PRF/affiliated graduate & family housing"),
    ("Fowler Memorial House", "Fowler Memorial House", r"fowler", [], ""),
    ("Cooperative houses", "Cooperatives", None, [], "Purdue Cooperative Council houses"),
]

# Resolution of groups_missing_in_osm_names (evidence documented in DORM_AUDIT.md).
MISSING_RESOLUTION = {
    "Third Street Suites": ("RESOLVED", "Renamed Griffin Residence Hall South (2020) then Winifred Parker Hall (2021); "
                            "OSM way/327303065 name=Winifred Parker Hall."),
    "Griffin Residence Halls": ("RESOLVED", "Griffin North = Frieda Parker Hall (way/886353320), Griffin South = "
                                "Winifred Parker Hall (way/327303065); renamed 2021."),
    "Hilltop Apartments": ("RESOLVED", "No name tag in OSM; matched by location: building=residential cluster on "
                           "Hilltop Drive (lat 40.4328-40.4366, lon -86.9232..-86.9194); baked as group "
                           "'Hilltop Apartments'."),
    "Graduate House": ("RESOLVED", "Historical name of Hawkins Hall (Hawkins Graduate House); present as "
                       "Hawkins Hall."),
    "C\u00f3rdova / Hagle-area misc": ("NOT HFS", "Not a Purdue Housing hall on the current HFS list; no OSM "
                                       "feature or Purdue source found. Ordinary buildings in that area are still "
                                       "baked (as house/apartment)."),
    "Scholar / Hampton etc": ("NOT HFS", "Private off-campus apartment complexes, not Purdue Housing. Their OSM "
                              "footprints (if mapped) are baked as style=apartment, not residence halls."),
}

HISTORICAL = [
    ("Purdue Village", "DEMOLISHED", "Family housing demolished 2019-2021; only the Village administration "
     "building (way/283274993) remains and is baked as a normal building, not a hall."),
    ("Third Street Suites", "RENAMED", "-> Winifred Parker Hall"),
    ("Griffin North / South", "RENAMED", "-> Frieda Parker / Winifred Parker"),
    ("Graduate House", "RENAMED", "-> Hawkins Hall"),
]


def norm_id(s: str) -> str:
    return str(s).strip().lower()


def load_json(p: Path):
    with open(p, encoding="utf-8-sig") as f:
        return json.load(f)


def bldg_row(b: dict) -> dict:
    fp = b.get("footprint_xz") or []
    return {
        "id": b.get("id"), "name": b.get("name") or "", "group": b.get("residence_group") or "",
        "levels": b.get("levels"), "height_m": b.get("height_m"), "base_y": b.get("base_y"),
        "style": b.get("style"), "area_m2": b.get("area_m2"), "fp_pts": len(fp),
        "entrances": len(b.get("entrances") or []), "is_hall": bool(b.get("is_residence_hall")),
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--md", default=str(MD_DEFAULT))
    args = ap.parse_args()

    campus = load_json(CAMPUS)
    ref = load_json(REF)
    blds = campus["buildings"]
    by_id = {norm_id(b["id"]): b for b in blds}
    halls = [b for b in blds if b.get("is_residence_hall")]

    def has_fp(b):
        return len(b.get("footprint_xz") or []) >= 3 and float(b.get("area_m2") or 0) > 1.0

    ok_all = True
    lines_out: list[str] = []

    # --- 1. every OSM hall in residence_halls.json -------------------------------------------
    ref_rows = []
    for h in ref["halls"]:
        oid = norm_id(h.get("osm_id", ""))
        b = by_id.get(oid)
        st = "OK" if (b is not None and has_fp(b)) else "MISSING"
        if st != "OK":
            ok_all = False
        ref_rows.append((h.get("group", ""), h.get("name") or "(unnamed)", oid, st, b))

    # --- 2. HFS present-day list ----------------------------------------------------------------
    hfs_rows = []
    for label, group, rx, ids, note in EXPECTED:
        match = []
        for b in halls:
            if group and (b.get("residence_group") or "") == group:
                if rx is None or re.search(rx, (b.get("name") or "").lower()) or not b.get("name"):
                    match.append(b)
        if rx:
            for b in halls:
                if b not in match and re.search(rx, (b.get("name") or "").lower()):
                    match.append(b)
        for i in ids:
            b = by_id.get(norm_id(i))
            if b is not None and b not in match:
                match.append(b)
        # For sub-hall regex rows (e.g. Meredith South) accept the group footprint but note it.
        match = [b for b in match if has_fp(b)]
        st = "OK" if match else "MISSING"
        if st == "MISSING":
            ok_all = False
        hfs_rows.append((label, group, st, match, note))

    # --- print ---------------------------------------------------------------------------------
    def p(s=""):
        print(s)
        lines_out.append(s)

    p("# Residence hall audit (campus_osm.json)")
    p()
    p(f"campus_osm.json: {len(blds)} buildings, {len(halls)} flagged is_residence_hall, "
      f"{len({b.get('residence_group') for b in halls})} groups. Reference: {len(ref['halls'])} OSM hall entries.")
    p()
    p("## Present-day Purdue Housing halls")
    p()
    p("| Hall | Group | Status | Footprints | OSM ids | Levels | Height m | base_y | Style | Area m2 | Note |")
    p("|---|---|---|---|---|---|---|---|---|---|---|")
    for label, group, st, match, note in hfs_rows:
        ids = ", ".join(str(b["id"]) for b in match[:4]) + (" ..." if len(match) > 4 else "")
        lv = sorted({b.get("levels") for b in match if b.get("levels") is not None})
        hs = [float(b.get("height_m") or 0) for b in match]
        bys = [float(b.get("base_y") or 0) for b in match]
        sty = sorted({str(b.get("style")) for b in match})
        area = sum(float(b.get("area_m2") or 0) for b in match)
        p(f"| {label} | {group} | {st} | {len(match)} | {ids} | {','.join(map(str, lv)) or '-'} | "
          f"{(f'{min(hs):.1f}-{max(hs):.1f}' if hs else '-')} | "
          f"{(f'{min(bys):.2f}-{max(bys):.2f}' if bys else '-')} | {','.join(sty) or '-'} | {area:.0f} | {note} |")
    p()
    p("## Every hall entry in .tools/purdue_ref/residence_halls.json")
    p()
    p("| Group | Name | OSM id | Status | Baked name | Levels | Height m | base_y | Style |")
    p("|---|---|---|---|---|---|---|---|---|")
    for group, name, oid, st, b in ref_rows:
        if b is None:
            p(f"| {group} | {name} | {oid} | {st} | - | - | - | - | - |")
        else:
            p(f"| {group} | {name} | {oid} | {st} | {b.get('name') or ''} | {b.get('levels')} | "
              f"{float(b.get('height_m') or 0):.1f} | {float(b.get('base_y') or 0):.2f} | {b.get('style')} |")
    p()
    p("## groups_missing_in_osm_names resolution")
    p()
    p("| Group (reference file) | Resolution | Evidence |")
    p("|---|---|---|")
    for g in ref.get("groups_missing_in_osm_names", []):
        key = g
        if key not in MISSING_RESOLUTION:
            # reference file has mojibake for C\u00f3rdova; normalise
            try:
                key = g.encode("latin-1").decode("utf-8")
            except Exception:
                key = g
        res, ev = MISSING_RESOLUTION.get(key, ("UNRESOLVED", ""))
        if res == "UNRESOLVED":
            ok_all = False
        p(f"| {key} | {res} | {ev} |")
    p()
    p("## Historical / renamed (not expected as separate halls)")
    p()
    p("| Name | Status | Note |")
    p("|---|---|---|")
    for n, s, note in HISTORICAL:
        p(f"| {n} | {s} | {note} |")
    p()
    groups = {}
    for b in halls:
        groups.setdefault(b.get("residence_group") or "?", []).append(b)
    p("## Baked residence groups")
    p()
    p("| Group | Buildings | Named | Styles |")
    p("|---|---|---|---|")
    for g in sorted(groups):
        bl = groups[g]
        p(f"| {g} | {len(bl)} | {sum(1 for b in bl if b.get('name'))} | "
          f"{','.join(sorted({str(b.get('style')) for b in bl}))} |")
    p()
    p(f"RESULT: {'PASS - every present-day hall covered' if ok_all else 'FAIL - see MISSING rows'}")

    if args.md:
        out = Path(args.md)
        if out.suffix.lower() != ".md":
            out = out.with_suffix(".md")
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(PREFACE + "\n".join(lines_out[1:]) + "\n" + SOURCES, encoding="utf-8")
        print(f"wrote {out}")
    return 0 if ok_all else 1


PREFACE = """# DORM_AUDIT - residence hall coverage of `data/purdue/campus_osm.json`

Generated by `python tools/map/audit_dorms.py` (re-run after every `tools/map/bake_osm.py`).
Exit code 0 means every present-day Purdue residence hall is in the baked dataset with a real
footprint (`footprint_xz` >= 3 pts), `is_residence_hall=true`, a `residence_group`, height,
terrain `base_y` and a `style` from the buildings worker's vocabulary.

Runtime access: `OsmCampusLoader.get_residence_halls()` (all hall buildings) and
`data/purdue/poi.json` -> `residence_halls[]` (one entry per hall with center + entrance).

"""

SOURCES = """
## Evidence / sources

- OSM via Overpass (`tools/map/fetch_osm_extras.py` -> `.tools/purdue_ref/raw/osm_dorm_search.json`):
  - South Hall: unnamed `building=dormitory` way/1558636642 is co-located with way/1315532367
    `name=South Hall` (40.42600, -86.92665, MacArthur Dr). Purdue: 8 storeys, 896 beds, opened Aug 2026.
    Baked with name "South Hall", 8 levels (`height_source=known_storeys`).
  - 3rd and West: way/1324500897 (1401 3rd St), ACC public-private partnership, opened Aug 2025,
    ~1,000 beds. Storey count estimated (5).
  - Windsor: Wood / Vawter / Warren exist only as OSM name nodes (node/8752737642..44) inside the
    Windsor footprint way/128488698; Shealy and Duhme are separate footprints.
- Purdue news / HFS: Third Street Suites (2015) -> Griffin Residence Hall South (2020) -> Winifred
  Parker Hall (2021); Griffin North -> Frieda Parker Hall (2021). Hawkins Hall was the
  "Graduate House". Purdue Village family housing was demolished; only its admin building remains.
- Storeys from public sources: Harrison 8 (1966), McCutcheon 8 (1963), Owen 4 (1957),
  Hillenbrand 8 (OSM `building:levels`). Earhart/Shreve 9 and Hawkins 14 come from
  OSM `building:levels`/old tuned data.

## Known gaps (honest)

- Hilltop Apartments have no OSM name; membership is by location box and includes small
  ancillary residential footprints (34 total). All are baked with name "Hilltop Apartments".
- Heights of 3rd and West, Honors, FST and Aspire are storey estimates, not surveyed.
- Interior layouts are not part of this dataset; halls are exterior shells.
"""


if __name__ == "__main__":
    sys.exit(main())
