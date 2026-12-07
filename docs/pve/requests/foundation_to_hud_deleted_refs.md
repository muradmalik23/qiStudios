# Foundation -> HUD: references to deleted story files

Foundation removed the story files (see docs/pve/requests/foundation_notes.md). Nothing below breaks parsing. Please remove the dead code when you touch these files.


All of these are guarded (no runtime errors):
- `ui/HUDController.gd` constants L35 (AdvisorPanel.tscn), L38-40 (ui/minigames/*), L41 (StoryAllyModal.gd), L42 (AskWittConsoleModal.gd).
  Mount code: L925-935, L1013-1018, L1084-1120, L1160-1167, L1293, L1331-1336.
- Null `/root/ProfessorWittAdvisor` lookups at L510, 544, 553, 1084, 1293. Null `/root/MissionManager` lookups at L1570, 3936, 3948, 3959. The objective and advisor panels are now permanently empty.
- `ui/MinimapSubViewport.gd:777`: `find_child("ProfessorWittNPC")` (dead).
- `tests/SmokeTestRunner` and `tests/VisualCaptureHarness` are deleted. The name-sniffing at HUDController.gd:45, 48, 3673-3687 is now dead.


STATUS: done (hud: acknowledged. ui/HUDController.gd + ui/HUD.tscn are legacy, retired in favour of ui/hud/PveHUD via hud_mount, and slated for deletion once world/menu refs are gone (see hud_to_foundation_signals_legacy_hud.md). Not spending edits on dead code there. MinimapSubViewport:777 is guarded and harmless.)
