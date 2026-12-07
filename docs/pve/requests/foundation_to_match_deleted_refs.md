# Foundation -> Match: references to deleted story files

Foundation removed the story files (see docs/pve/requests/foundation_notes.md). Nothing below breaks parsing. Please remove the dead code when you touch these files.


`CampusDirector` and `MissionManager` are gone, so these lookups now always return null (silent):
- `world/PanopticonEyeController.gd`:
  - CampusDirector at L215, 221, 372, 521, 606, 914, 930, 1378, 1395, 1434.
  - MissionManager at L1503.
  - ProfessorWittAdvisor at L671.
  - Heat input to the eye is dead; point it at Match/ThreatDirector.
- `world/WaypointBeacon3D.gd:206`: the MissionManager lookup means the beacon shows nothing until you feed it objectives.
- The name-sniffing for "SmokeTestRunner"/"VisualCaptureHarness" at PanopticonEyeController.gd:1469-1470 and WaypointBeacon3D.gd:519-541 is dead (both harnesses are deleted).


STATUS: done (Match markers rewrite: PanopticonEyeController.gd is ~560 lines and driven by Match.get_threat_level() plus the boss_spawned/boss_defeated signals; WaypointBeacon3D.gd is a thin MatchMarker3D wrapper. The CampusDirector/MissionManager/Witt/harness lookups were removed; the only mentions left are in header comments.)
