# Foundation -> Rest Stops: references to deleted story files

Foundation removed the story files (see docs/pve/requests/foundation_notes.md). Nothing below breaks parsing. Please remove the dead code when you touch these files.


- `entities/interactables/BlueLightCallbox.gd`: `_get_autoload(&"CampusDirector")` at L313, 687, 693 now returns null, so callbox director features are dead.
- `entities/interactables/KnoyGarageBay.gd:765`: `/root/CampusDirector` is now null.
Point these at `Match` (heal/resupply / shop) instead.

STATUS (reststops core, 2026-12-07): done. entities/interactables/BlueLightCallbox.gd rewritten as the 750 BB / 2.5 s / 90 s-cooldown teammate respawn beacon (uses RestStopSystem.host_respawn_at, Match economy via host_spend); KnoyGarageBay.gd rewritten as an Armor & Heavy Ammo bay (shield to max + ammo refill, 60 s per-player cooldown). No CampusDirector / heat / story references remain; both .tscn files load (verified in tests/pve/reststops/test_mount_build.gd).
