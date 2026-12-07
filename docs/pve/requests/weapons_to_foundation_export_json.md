# Weapons → Foundation: export must include JSON data

From: Weapons (A-data). Status: open

Weapon data is plain JSON, loaded at runtime with `FileAccess` from these files:
- `res://data/weapons/defs/*.json` (16 files)
- `res://data/weapons/mods.json`
- `res://data/weapons/starters.json`

Godot does not export non-resource files by default. **Request:** add `*.json` (or at least `data/weapons/*.json, data/weapons/defs/*.json`) to the export preset's "Filters to export non-resource files" (`include_filter` in `export_presets.cfg`) for every preset.

Without this, exported builds have no weapons. `WeaponDB.load_errors()` would then report the missing files.

The ids list is a const in `weapon_db.gd`, so no `DirAccess` listing is needed in exports.
