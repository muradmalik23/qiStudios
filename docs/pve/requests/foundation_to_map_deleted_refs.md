# Foundation -> Map: references to deleted story files

Foundation removed the story files (see docs/pve/requests/foundation_notes.md). Nothing below breaks parsing. Please remove the dead code when you touch these files.


## UNGUARDED (prints ERROR at runtime)
- `procgen/interiors/InteriorHovde.gd:209`: `load(BOILERKEY_DOOR_SCENE_PATH)`. The constant at L23 points to the deleted `entities/interactables/BoilerKeyDoor.tscn`.
- `procgen/interiors/InteriorHovde.gd:236`: `load(AUDIO_LOG_SCENE_PATH)`. The constant at L24 points to the deleted `BrightspaceAudioLog.tscn`.
  Fix: delete the door/audio-log mounting blocks, or guard them with `ResourceLoader.exists`.

## Guarded dead code (silent; remove)
- InteriorBHEE.gd:32/191, InteriorElliott.gd:14-15/248/253/258/275, InteriorLawson.gd:16,18/199,283
- InteriorMSEEKnoy.gd:22/228, InteriorPMU.gd:12/310, InteriorWALC.gd:27-28/230,259, InteriorBellTowerAnvil.gd:26/208
- procgen/InteriorKit.gd:2818, 2824, 2833, 2837: string checks for `res://levels/` and `BoilerKeyDoor`
- procgen/EngineeringFountainBuilder.gd:72, 125: `/root/MissionManager` lookup (always null now)
- The `Socket_Door_*` / `Socket_Log_*` markers can stay as generic doors, or be repurposed.


STATUS (landmarks-a/MAP, 2026-12-07): DONE. Removed BoilerKeyDoor/BrightspaceAudioLog scene consts + their load/instantiate/mount blocks in procgen/interiors: InteriorHovde (door+log, were unguarded), InteriorBHEE (door), InteriorElliott (door+log), InteriorLawson (door+log), InteriorMSEEKnoy (door load tail; existing-door idempotency loop kept), InteriorPMU (door mount loop + _get_boilerkey_door_scene), InteriorWALC (door+log), InteriorBellTowerAnvil (both doors). Terminal/workbench blocks (scenes still exist) untouched. All Socket_* markers/consts kept. procgen/InteriorKit.gd: removed res://levels/ and BoilerKeyDoor string checks (door detection now group-only: boilerkey_doors); mount_boilerkey_door helper left in place (generic). EngineeringFountainBuilder: MissionManager lookup already gone after the landmarks-a rewrite (no references). --check-only clean on all 10 touched files; tests/pve/map/test_osm_interior_align.gd RESULT: PASS (0 failures).
