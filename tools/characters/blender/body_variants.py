"""Operator variant specs (mesh worker). Pure data, no bpy.

Colours are sRGB 0..1. Asset paths are relative to `.tools/cc0_cache/humans/mpfb_data` (all CC0, see
PACK_MANIFEST.json). `top_keep` = which shells of a combined MakeHuman outfit to keep ("upper" drops the jeans).
"""

PURDUE_GOLD = (0.812, 0.725, 0.569)      # #CFB991
PURDUE_BLACK = (0.035, 0.035, 0.038)
CHARCOAL = (0.075, 0.075, 0.08)
GRAPHITE = (0.11, 0.11, 0.115)
COYOTE = (0.42, 0.36, 0.27)
DARK_GOLD = (0.50, 0.42, 0.27)

ACCENTS = [
    (0.812, 0.725, 0.569),  # 0 old gold
    (0.10, 0.85, 1.00),     # 1 cyan
    (1.00, 0.18, 0.78),     # 2 magenta
    (0.55, 1.00, 0.15),     # 3 lime
    (1.00, 0.50, 0.08),     # 4 orange
]

VARIANTS = [
    {
        "index": 0, "callsign": "Anvil", "role": "LEAD", "height_m": 1.82,
        "macro": dict(gender=1.0, age=0.42, muscle=0.78, weight=0.55, proportions=0.65, height=0.6,
                      race={"caucasian": 0.85, "african": 0.05, "asian": 0.10}),
        "targets": {
            "torso/torso-vshape-incr.target.gz": 0.35,
            "torso/measure-shoulder-dist-incr.target.gz": 0.25,
            "chin/chin-width-incr.target.gz": 0.30,
            "chin/chin-prominent-incr.target.gz": 0.25,
            "neck/measure-neck-circ-incr.target.gz": 0.3,
        },
        "skin": "skins/young_caucasian_male/young_caucasian_male.mhmat",
        "skin_tint": (0.96, 0.84, 0.74),
        "eyes_mhmat": "eyes/materials/brown.mhmat",
        "eyebrows": "eyebrows/eyebrow002/eyebrow002.mhclo",
        "eyelashes": "eyelashes/eyelashes01/eyelashes01.mhclo",
        "hair": "hair/short02/short02.mhclo",
        "hair_color": (0.10, 0.075, 0.055),
        "brow_color": (0.09, 0.07, 0.05),
        "garments": [
            {"path": "clothes/male_casualsuit05/male_casualsuit05.mhclo", "keep": "upper", "role": "top",
             "color": PURDUE_BLACK, "rough": 0.78},
            {"path": "clothes/cortu_cargo_pants/cortu_cargo_pants.mhclo", "role": "pants", "subdiv": 1,
             "color": GRAPHITE, "rough": 0.85},
            {"path": "clothes/culturalibre_male_boots/culturalibre_male_boots.mhclo", "role": "boots",
             "color": (0.05, 0.045, 0.04), "rough": 0.55},
            {"path": "clothes/toigo_gloves_short/toigo_gloves_short.mhclo", "role": "gloves",
             "color": (0.055, 0.055, 0.06), "rough": 0.6},
        ],
        "piping": ["sleeve_top", "pants_side", "collar"],
    },
    {
        "index": 1, "callsign": "Relay", "role": "TECH", "height_m": 1.70,
        "macro": dict(gender=0.0, age=0.40, muscle=0.62, weight=0.45, proportions=0.7, height=0.5,
                      cupsize=0.45, firmness=0.6, race={"asian": 0.85, "caucasian": 0.15}),
        "targets": {},
        "skin": "skins/young_asian_female/young_asian_female.mhmat",
        "skin_tint": (0.97, 0.86, 0.74),
        "eyes_mhmat": "eyes/materials/brown.mhmat",
        "eyebrows": "eyebrows/eyebrow004/eyebrow004.mhclo",
        "eyelashes": "eyelashes/eyelashes02/eyelashes02.mhclo",
        "hair": "hair/ponytail01/ponytail01.mhclo",
        "hair_color": (0.035, 0.03, 0.03),
        "brow_color": (0.04, 0.035, 0.03),
        "garments": [
            {"path": "clothes/male_casualsuit02/male_casualsuit02.mhclo", "keep": "upper", "role": "top",
             "color": CHARCOAL, "rough": 0.8, "detail_gain": 0.3},
            {"path": "clothes/cortu_cargo_pants/cortu_cargo_pants.mhclo", "role": "pants", "subdiv": 1,
             "color": CHARCOAL, "rough": 0.85},
            {"path": "clothes/culturalibre_male_boots/culturalibre_male_boots.mhclo", "role": "boots",
             "color": (0.06, 0.06, 0.065), "rough": 0.5},
            {"path": "clothes/toigo_gloves_short/toigo_gloves_short.mhclo", "role": "gloves",
             "color": (0.05, 0.05, 0.055), "rough": 0.6},
        ],
        "piping": ["sleeve_top", "pants_side", "collar"],
    },
    {
        "index": 2, "callsign": "Kiln", "role": "BREACHER", "height_m": 1.86,
        "macro": dict(gender=1.0, age=0.48, muscle=0.85, weight=0.78, proportions=0.55, height=0.65,
                      race={"african": 0.9, "caucasian": 0.1}),
        "targets": {
            "torso/measure-shoulder-dist-incr.target.gz": 0.45,
            "neck/measure-neck-circ-incr.target.gz": 0.5,
            "chin/chin-width-incr.target.gz": 0.4,
            "head/head-square.target.gz": 0.3,
        },
        "skin": "skins/young_african_male/young_african_male.mhmat",
        "skin_tint": (0.92, 0.84, 0.78),
        "eyes_mhmat": "eyes/materials/brown.mhmat",
        "eyebrows": "eyebrows/eyebrow001/eyebrow001.mhclo",
        "eyelashes": "eyelashes/eyelashes01/eyelashes01.mhclo",
        "hair": "hair/short04/short04.mhclo",
        "hair_color": (0.02, 0.018, 0.016),
        "brow_color": (0.02, 0.018, 0.016),
        "garments": [
            {"path": "clothes/male_worksuit01/male_worksuit01.mhclo", "role": "top",
             "color": CHARCOAL, "rough": 0.85},
            {"path": "clothes/culturalibre_male_boots/culturalibre_male_boots.mhclo", "role": "boots",
             "color": (0.045, 0.04, 0.035), "rough": 0.55},
            {"path": "clothes/toigo_gloves_short/toigo_gloves_short.mhclo", "role": "gloves",
             "color": (0.055, 0.055, 0.06), "rough": 0.6},
        ],
        "piping": ["pants_side", "collar"],
    },
    {
        "index": 3, "callsign": "Vector", "role": "SCOUT", "height_m": 1.72,
        "macro": dict(gender=0.0, age=0.38, muscle=0.5, weight=0.36, proportions=0.75, height=0.55,
                      cupsize=0.4, firmness=0.6, race={"caucasian": 1.0}),
        "targets": {},
        "skin": "skins/toigo_light_skin_female_freckles/toigo_light_skin_female_freckles.mhmat",
        "skin_tint": (0.98, 0.87, 0.79),
        "eyes_mhmat": "eyes/materials/green.mhmat",
        "eyebrows": "eyebrows/eyebrow006/eyebrow006.mhclo",
        "eyelashes": "eyelashes/eyelashes02/eyelashes02.mhclo",
        "hair": "hair/bob02/bob02.mhclo",
        "hair_color": (0.30, 0.13, 0.06),
        "brow_color": (0.22, 0.11, 0.06),
        "garments": [
            {"path": "clothes/male_casualsuit01/male_casualsuit01.mhclo", "keep": "upper", "role": "top",
             "color": PURDUE_BLACK, "rough": 0.75},
            {"path": "clothes/cortu_cargo_pants/cortu_cargo_pants.mhclo", "role": "pants", "subdiv": 1,
             "color": GRAPHITE, "rough": 0.85},
            {"path": "clothes/culturalibre_male_boots/culturalibre_male_boots.mhclo", "role": "boots",
             "color": (0.05, 0.045, 0.04), "rough": 0.55},
        ],
        "piping": ["sleeve_top", "collar"],
    },
    {
        "index": 4, "callsign": "Patch", "role": "MEDIC", "height_m": 1.78,
        "macro": dict(gender=1.0, age=0.40, muscle=0.55, weight=0.42, proportions=0.6, height=0.55,
                      race={"caucasian": 0.45, "asian": 0.35, "african": 0.2}),
        "targets": {},
        "skin": "skins/toigo_light_skin_male_bronze/toigo_light_skin_male_bronze.mhmat",
        "skin_tint": (0.86, 0.70, 0.57),
        "eyes_mhmat": "eyes/materials/brownlight.mhmat",
        "eyebrows": "eyebrows/eyebrow003/eyebrow003.mhclo",
        "eyelashes": "eyelashes/eyelashes01/eyelashes01.mhclo",
        "hair": "hair/short03/short03.mhclo",
        "hair_color": (0.05, 0.04, 0.035),
        "brow_color": (0.05, 0.04, 0.035),
        "garments": [
            {"path": "clothes/male_casualsuit03/male_casualsuit03.mhclo", "keep": "upper", "role": "top",
             "color": GRAPHITE, "rough": 0.8, "detail_gain": 0.25},
            {"path": "clothes/cortu_cargo_pants/cortu_cargo_pants.mhclo", "role": "pants", "subdiv": 1,
             "color": PURDUE_BLACK, "rough": 0.85},
            {"path": "clothes/culturalibre_male_boots/culturalibre_male_boots.mhclo", "role": "boots",
             "color": (0.05, 0.045, 0.04), "rough": 0.55},
            {"path": "clothes/toigo_gloves_short/toigo_gloves_short.mhclo", "role": "gloves",
             "color": (0.06, 0.06, 0.065), "rough": 0.6},
        ],
        "piping": ["sleeve_top", "pants_side", "collar"],
    },
]


def get_variant(i: int) -> dict:
    v = dict(VARIANTS[i])
    v["accent"] = ACCENTS[i]
    return v
