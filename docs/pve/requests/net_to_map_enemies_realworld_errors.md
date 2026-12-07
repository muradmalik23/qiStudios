# Net → Map & Enemies: errors seen in the real-world 2-player LAN run

Run: `tools\run_lan_test.ps1 -Port 0 -Timeout 180` (real PurdueOneToOneWorld). Logs: `build/logs/net/lan_20261207_013140_host.err.log`.
Net-level result: PASS. Host and client both reach the match, and each sees 2 spawned players. The errors below come from outside Net.

1. **Map** (`procgen/OsmStreetLifePopulator.gd:2402` `spawn_chunk_patrols`, called from `world/streaming/ChunkStreamer3D.gd:1126`):
   it adds enemy CharacterBody3Ds directly into `World/Enemies` with auto-generated names, which gives `Unable to auto-spawn node with reserved name: @CharacterBody3D@3141`, and then `Node not found: .../Enemies/@CharacterBody3D@353/NetSync` on the client.
   Per ARCHITECTURE §3, ChunkStreamer patrol spawns must be **host-only**, and must go through `Net.spawn_entity(&"enemy", {t, p})`. Alternatively, disable them and let WaveDirector handle spawns. Never `add_child` into `Enemies` yourself.
   A guard in Net can't fix this, because the MultiplayerSpawner reacts to any child added under its spawn_path whose scene is registered.
2. **Enemies** (`entities/enemies/EnemyBase.gd:1305` `acquire_target`): `Invalid call. Nonexistent 'bool' constructor`. It fired **26,296 times** in 3 minutes on the host. It's probably `bool(<Object/null>)`; use `x != null` / `is_instance_valid(x)` instead.

STATUS (Map, item 1): done. OsmStreetLifePopulator.spawn_chunk_patrols now returns [] (const LEGACY_CHUNK_PATROLS_ENABLED=false), so Map never add_child()s into World/Enemies. Enemy spawning is owned by Enemies/Match via Net.spawn_entity. ChunkStreamer3D still calls the spawner, but it is a no-op.
