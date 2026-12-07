# BOILER DOWN — PvE LAN Co-op: Architecture & Ownership Contract (v1)

Branch: `pve-lan`. Engine: Godot 4.6.3 (`.tools\godot\Godot_v4.6.3-stable_win64_console.exe`). GDScript only.
Reference docs (same folder): `GDD.md` (design numbers, weapons, enemies, bosses, rest stops, barks, Witt script),
`NET_HUD_AUDIO_RESEARCH.md`, `AUDIO_AUDIT.md`, `CODEBASE_AUDIT.md`, `MAP_AUDIT.md`, `MODELS_AND_ELEVATION.md`.
Real-world data (gitignored): `.tools\purdue_ref\` (OSM buildings/roads/dining JSON, Commons photos, 1 m USGS DEM).

## 0. Hard rules for every team
1. **Only edit files you own** (§9). Need a change elsewhere? Message the owner/coordinator with the exact API you need. Never revert others' work.
2. **Never commit / push.** The coordinator commits at milestones.
3. **Godot CLI:** always `--audio-driver Dummy`. Prefer `--headless` for logic tests. **Never run `--import` or `--editor`** unless you hold the import lock: create `.tools\import.lock` (fail if exists → wait & retry every 30 s), run import, delete lock. Live Vulkan captures: same lock file `.tools\capture.lock`.
4. **No new `class_name`** in new scripts (the global class cache is not refreshed in parallel). Use `const Foo := preload("res://...")` or `load()`. Existing class_names may stay.
5. Every file you write must parse at all times (write whole, valid files). Run a parse check: `godot --headless --audio-driver Dummy --path . --check-only -s res://path/to/script.gd` (or a test scene) before handing back.
6. Original IP only. Purdue real names/places OK (private LAN game). No copied commercial art/audio.
7. **Gameplay runs "as server"**: write logic as `if multiplayer.is_server(): ...`. Single-player = `OfflineMultiplayerPeer` (is_server()==true, unique id 1). Same code paths online/offline.
8. Sounds only through `AudioDirector` (§5). No direct AudioStreamPlayer creation in gameplay code.
9. Tests: put new tests in `tests/pve/<team>/`. Each test is a SceneTree script exiting with code 0 on pass, 1 on fail, printing `PASS:`/`FAIL:` lines.

## 1. Boot & flow
```
TitleScreen (ui/frontend/FrontEnd.tscn)  — PLAY | SETTINGS | QUIT
  PLAY → Host (name, difficulty/mode) | Browse LAN (LanDiscovery list) | Join by IP
Lobby  (ui/frontend/Lobby.tscn) — 5 player cards, loadout pick, READY, host START
  START → Net.start_match(mode) → rpc load_match(path) on all peers
Match scene res://world/PurdueOneToOneWorld.tscn
  → all peers report level_ready → host spawns players via PlayerSpawner
  → intro cutscene (Witt, skippable: skip-vote or Settings "skip intro") → Match.begin()
  → sectors → mid-boss → final boss → extraction → Results ("Transcript") → back to Lobby
```
`project.godot` main scene becomes `res://ui/frontend/FrontEnd.tscn` (Foundation sets it when Frontend delivers; until then keep TitleScreen).

### CLI flags (after `--`, parsed by `Net` in `_ready`)
`--host` `--join=IP` `--name=NAME` `--autostart` (host starts match when ≥ `--expect=N` players present, default 1) `--skip_intro` `--quit_after=SEC` `--mode=short|full|dead` `--seed=N` `--capture_dir=PATH`.

## 2. Autoloads (final order; Foundation owns `project.godot`)
| Autoload | File | Owner | Purpose |
|---|---|---|---|
| EventBus | autoload/EventBus.gd | Foundation | global signals (§4) |
| Settings | autoload/Settings.gd | Settings | ConfigFile `user://settings.cfg`, apply audio/video/input |
| GameState | autoload/GameState.gd | Foundation | slim shared RunState only (no per-player hp) + compatibility shims |
| GraphicsPresetManager | (existing) | Settings | video presets |
| AssetRegistry | (existing) | Foundation | |
| AudioSynthesizer | (existing, refactored) | Audio | low-level procedural backend ONLY (no autostart music) |
| AudioDirector | autoload/AudioDirector.gd | Audio | the only sound API |
| Net | autoload/Net.gd | Net | ENet host/join, players dict, scene load RPCs, CLI flags |
| LanDiscovery | autoload/LanDiscovery.gd | Net | UDP beacon/listener |
| Match | autoload/Match.gd | Match | match state machine, sectors, economy authority |
| SaveManager | (existing, slimmed) | Foundation | profile: name, credit hours, unlocks |
**Removed:** CampusDirector, MissionManager, ProfessorWittAdvisor (Foundation deletes; all refs were null-guarded).

## 3. Networking model (Net team implements; everyone obeys)
- ENet, port **24565** game, **24566** discovery. Max 5 players (host + 4). Host-authoritative.
- `Net.players : Dictionary` peer_id → `{name:String, ready:bool, color:int, loadout:Dictionary}`; `signal player_list_changed`.
- `Net.host(name) / Net.join(ip, name) / Net.leave() / Net.start_match(mode) / Net.is_host()`; `Net.local_peer_id()`.
- Match scene tree (Foundation builds in PurdueOneToOneWorld):
```
World (PurdueOneToOneWorld)
 ├─ Players          ← PlayerSpawner (MultiplayerSpawner, spawn_function) — node name = str(peer_id)
 ├─ Enemies          ← EnemySpawner  (spawn_function data: {t:StringName, p:Vector3, id:int, boss:bool})
 ├─ Pickups          ← PickupSpawner
 ├─ Vehicles         ← VehicleSpawner
 ├─ NPCs             (host-simulated, synced positions; cosmetic-only on clients is acceptable)
 └─ Systems          (WaveDirector, RestStops, Sectors… mounted via §8 mounts)
```
- **Spawning:** only the host instantiates networked entities, only through the spawners. Clients never instantiate players/enemies/pickups locally.
- **Player authority:** player root authority = 1 (server). Child `Input` node authority = owning peer (set in `_enter_tree` from `name.to_int()`). Owning client sends input (`unreliable_ordered` RPC on channel 1, or InputSync). Host simulates movement; local client predicts + soft-reconciles.
- **Sync (MultiplayerSynchronizer, 20–30 Hz):** players: `net_pos, net_yaw, net_pitch, velocity, hp, shield, life_state, weapon_id, anim`. Enemies: `net_pos, net_yaw, hp, shield, ai_state`. Remote bodies interpolate ~100 ms behind.
- **Shooting:** client plays local FX immediately, calls `request_fire(origin, dir, seq)` → host validates (rate/ammo/origin/aim), raycasts, applies damage, broadcasts `fire_fx` (unreliable) to others.
- **Purchases / interactions:** client `rpc_id(1, "request_*")`; host validates & mutates synced state. Never trust client values.
- Streaming: each client streams buildings around its **own camera** (visual). Host streams collision/chunks around the **union of all player positions**. Enemy spawning only on host via WaveDirector (ChunkStreamer patrol spawns disabled on clients).

## 4. Player state, damage, death (Combat team implements in PlayerController)
Per-player state lives on the player node (synced), NOT in GameState:
```gdscript
var peer_id:int; var hp:float=100; var max_hp:float=100; var shield:float=50; var max_shield:float=100
enum Life { ALIVE, DOWNED, DEAD }   var life_state:int = Life.ALIVE
var bleed_left:float; var downs_this_sector:int; var revive_progress:float
var boiler_bucks:int  (authoritative copy on host; synced)
var loadout:Dictionary  {primary, secondary, heavy, melee, gadget1, gadget2} each {id, tier, mods:[]}
```
**Damage API (host only; no-op on clients):**
`player.apply_damage(amount:float, dmg_type:StringName=&"kinetic", source:Node=null, hit_pos:Vector3=Vector3.ZERO) -> void`
`player.heal(amount:float, overheal:=0.0)`, `player.add_shield(amount)`, `player.revive(by_peer:int)`, `player.respawn_at(xform:Transform3D)`.
- Shield absorbs first; hp ≤ 0 → DOWNED (bleed-out 35 s, −10 s per extra down in sector; crawl 1.5 m/s; secondary only at −50% dmg). Revive: teammate holds interact 4.0 s (2.5 s with two). Revived at 35% hp + 2 s invuln. Bleed-out or 3rd down → DEAD → spectate teammates; respawn at next sector capture, or teammate pays 750 BB at a captured rest stop/Blue-Light callbox. All players DOWNED/DEAD → `squad_wiped` → Match restarts sector from last rest stop.
- **Solo:** 2 self-revives ("Dining Dollars") per match, 5 s.
- All enemy code must call `target.apply_damage(...)` on the player node (find via group `"player"`). `GameState.apply_player_damage` stays as a **shim** that forwards to the local/only player for legacy callers.
- Players are in group `"player"`; also `"player_alive"` while ALIVE (enemies target only these).

### EventBus signals (new; Foundation adds; emitted on host, mirrored to clients via the emitter's RPC where noted)
```
player_spawned(peer_id:int, node:Node)            player_downed(peer_id:int)
player_revived(peer_id:int, by_peer:int)          player_died(peer_id:int)
player_respawned(peer_id:int)                     squad_wiped()
local_player_ready(node:Node)                     # client-side: your own player exists (HUD binds here)
currency_changed(peer_id:int, amount:int)         enemy_killed(enemy_type:StringName, killer_peer:int, pos:Vector3, bounty:int, weakpoint:bool)
damage_dealt(peer_id:int, target:Node, amount:float, crit:bool, pos:Vector3)   # for hit markers / damage numbers
player_hurt(peer_id:int, amount:float, from_pos:Vector3)                      # for damage-direction arcs
weapon_changed(peer_id:int, slot:StringName, weapon_id:StringName)
ammo_changed(peer_id:int, mag:int, reserve:int)
match_state_changed(state:StringName)             # lobby|intro|sector|boss|extract|results|failed
sector_state_changed(sector_id:StringName, state:StringName, progress:float)   # locked|contested|liberated
objective_changed(text:String, progress:float)
rest_stop_state_changed(stop_id:StringName, state:StringName)   # occupied|capturing|open|raided|closed
boss_spawned(boss_id:StringName, display_name:String)   boss_health_changed (existing)   boss_defeated(boss_id:StringName)
announcer_line(line_id:StringName, text:String)   # AudioDirector voices it; HUD shows subtitle
bark(speaker:StringName, line_id:StringName, text:String, pos:Vector3)
kill_feed(entry:Dictionary)                        # {killer, weapon, victim, headshot}
settings_changed(section:StringName, key:StringName, value)
```
Existing EventBus signals stay for compatibility; story signals (mission_*, advisor_*, audio_log_*, cutscene_cue_*) are deleted with their users.

## 5. Audio (Audio team)
`AudioDirector` API:
```
play_sfx(id:StringName, pos=null, opts:={})   # opts: volume_db, pitch, priority, bus
play_ui(id:StringName)
play_voice(line_id:StringName, category:StringName, priority:int, ttl:=4.0, text:="") -> bool
bark(pool_id:StringName, speaker:StringName, pos=null, tags:={}) -> String   # shuffle-bag pick, cooldowns, returns text
set_music_state(state:StringName)  # off|menu|explore|combat|boss|rest_stop ; set_music_intensity(x:float)
set_music_enabled(on:bool); play_stinger(id:StringName)
```
Buses: Master › Music, SFX(›SFX_World, Weapons, Vehicles), Voice(›Voice_Advisor, Voice_PA, Voice_Barks), UI, Ambient. Look up by name. Shuffle bags + per-id cooldown + max instances + pitch/volume jitter + 4–6 baked variants per procedural SFX. Music does NOT autostart; MENU state starts after Settings load if `music_enabled`. Fix the double-trigger sources listed in `AUDIO_AUDIT.md` (owners of those files remove their direct plays; AudioSynthesizer signal handlers become the single path or are removed).

## 6. Settings (Settings team)
`Settings.get_value(section, key, default)`, `Settings.set_value(section, key, value)` (applies + saves + emits `EventBus.settings_changed`), `Settings.open_menu(parent:Node)` returns the settings panel (usable from front-end AND in-match pause; in-match it must NOT pause the tree in multiplayer).
Sections: `audio` (master, music, sfx, voice, ui, ambient 0–1; music_enabled; mute_unfocused; subtitles; voice_chatter off|rare|normal), `video` (window_mode, resolution, vsync, fps_cap, preset, fov, render_scale, motion_blur, brightness), `controls` (sens, ads_sens, invert_y, toggle_ads, toggle_crouch, bindings{action:[events]}), `gameplay` (crosshair{style,color,size,gap,outline}, hud_scale, damage_numbers, hit_markers, skip_intro, show_fps), `accessibility` (colorblind none|protan|deutan|tritan, subtitle_size, reduce_shake, high_contrast_hud), `network` (player_name, last_ip).

## 7. HUD (HUD team) — original art, Valorant/Apex-inspired layout
`ui/hud/PveHUD.tscn` (CanvasLayer). Binds to `EventBus.local_player_ready(node)` and reads the local player's synced vars each frame. Layout per `NET_HUD_AUDIO_RESEARCH.md` §3 "Recommended original HUD": minimap TL + objective; compass/boss bar top-center; kill feed TR; squad cards + own big health/shield BL; abilities/gadgets bottom-center; ammo/weapon BR; crosshair (Settings), hit markers, damage numbers, damage-direction arcs, revive ring, downed/spectate overlays, BB counter, interact prompts (`EventBus` or `HUD.show_prompt(text, key)`). Must read clearly at 1080p and 1440p; respects `gameplay.hud_scale` and colorblind.

## 8. Mounting systems into the match scene (no editing the world script)
Foundation adds to PurdueOneToOneWorld a const list `MATCH_MOUNTS` of script paths; each is loaded if it exists and `mount(world)` is called on the host and clients after base world is built:
```
res://gameplay/mounts/net_mount.gd        (Net)       spawners, player spawn points
res://gameplay/mounts/hud_mount.gd        (HUD)
res://gameplay/mounts/match_mount.gd      (Match)     sectors, WaveDirector, objectives
res://gameplay/mounts/reststop_mount.gd   (RestStops) dining halls, shops, workbenches
res://gameplay/mounts/enemy_mount.gd      (Enemies)   boss arenas, enemy scene registry
res://gameplay/mounts/life_mount.gd       (NPC/Vehicles) crowds, traffic, vehicle spawns
res://gameplay/mounts/audio_mount.gd      (Audio)     ambient beds, music state hooks
res://gameplay/mounts/cinematic_mount.gd  (Cinematics) intro cutscene trigger
```
Each mount script: `extends RefCounted` with `static func mount(world: Node3D) -> void`. Mounts check `world.multiplayer.is_server()` for host-only parts.

## 9. File ownership
| Team | Owns (exclusive write) |
|---|---|
| **Foundation** | `project.godot`, `autoload/EventBus.gd`, `autoload/GameState.gd`, `autoload/SaveManager.gd`, `autoload/AssetRegistry.gd`, `world/PurdueOneToOneWorld.gd/.tscn`, `core/Schemas.gd`, all **deletions** of story files (levels/, missions/, puzzles, MainWorld, CampaignWorld, CampaignLevelStreamer, MissionManager, CampusDirector, ProfessorWittAdvisor, WittGenerativeDialogue, AdvisorPanel, AskWittConsoleModal, ChapterSelectDrawer, StoryAllyNPC/Modal, ProfessorWittNPC, minigames, story interactables, old story tests), `tests/pve/foundation/` |
| **Net** | `autoload/Net.gd`, `autoload/LanDiscovery.gd`, `net/**`, `gameplay/mounts/net_mount.gd`, `tests/pve/net/`, `tools/run_lan_test.ps1`, `run_lan_*.bat` |
| **Frontend & Lobby** | `ui/frontend/**`, `ui/TitleScreen.gd/.tscn` (retire), `ui/MenusOverlay.gd` (becomes pause menu), `ui/UIThemeFactory.gd`, `tests/pve/frontend/` |
| **Settings** | `autoload/Settings.gd`, `ui/settings/**`, `ui/GraphicsMenu.gd`, `autoload/GraphicsPresetManager.gd`, `core/InputBootstrap.gd`, `tests/pve/settings/` |
| **HUD** | `ui/hud/**`, `ui/HUDController.gd/HUD.tscn` (retire), `ui/MinimapSubViewport.gd`, `gameplay/mounts/hud_mount.gd`, `tests/pve/hud/` |
| **Combat & Life** | `entities/player/PlayerController.gd`, `entities/player/Player.tscn`, `entities/player/FirstPersonCamera3D.gd`, `entities/player/PlayerInput.gd` (new), `gameplay/revive/**`, `tests/pve/combat/` |
| **Weapons** | `entities/player/WeaponRig.gd`, `entities/player/CyberDeckAbility.gd`, `entities/weapons/**`, `entities/projectiles/**` + `ProjectileManager.gd` (wherever it lives), `data/weapons/**`, `tests/pve/weapons/` |
| **Enemies & Bosses** | `entities/enemies/**`, `entities/bosses/**`, `procgen/RobotMeshBuilder.gd`, `gameplay/mounts/enemy_mount.gd`, `tests/pve/enemies/` |
| **Match & Sectors** | `autoload/Match.gd`, `gameplay/match/**` (WaveDirector, Sector, Objective, Economy), `gameplay/mounts/match_mount.gd`, `world/PanopticonEyeController.gd`, `world/WaypointBeacon3D.gd`, `tests/pve/match/` |
| **Rest Stops & Shop** | `gameplay/reststops/**`, `ui/shop/**`, `entities/interactables/BlueLightCallbox.gd`, `entities/interactables/KnoyGarageBay.gd`, `data/reststops/**`, `gameplay/mounts/reststop_mount.gd`, `tests/pve/reststops/` |
| **Audio** | `autoload/AudioDirector.gd`, `autoload/AudioSynthesizer.gd`, `audio/**`, `default_bus_layout.tres`, `data/audio/**` (bark pools), `gameplay/mounts/audio_mount.gd`, `tests/pve/audio/` |
| **Map** | `procgen/Osm*.gd`, `procgen/terrain/**`, `procgen/roads/**`, `procgen/Campus*.gd`, landmark builders (`procgen/*Builder.gd` except RobotMesh/VehicleMesh), `procgen/interiors/**`, `world/osm/**`, `world/streaming/**`, `data/purdue/**`, `materials/**`, `shaders/**`, `world/WeatherTimeController.gd`, `tests/pve/map/`, `tools/map/**` |
| **NPC & Vehicles** | `entities/vehicles/**`, `procgen/VehicleMeshBuilder.gd`, `world/PedestrianCrowdManager.gd`, `world/TrafficManager.gd`, `entities/npcs/**`, `gameplay/mounts/life_mount.gd`, `tests/pve/life/` |
| **Cinematics** | `world/CutsceneDirector.gd`, `ui/CutsceneOverlay.gd`, `audio/CharacterVoiceSynth.gd` (shared read; Cinematics may edit Witt voice params), `gameplay/mounts/cinematic_mount.gd`, `tests/pve/cinematics/` |
Unlisted file? Ask the coordinator before editing.

## 10. Definition of done (per team)
- Feature works in a **real run** (not just unit asserts): headless test passes AND, for visual teams, a Vulkan screenshot captured under the capture lock and inspected.
- Works with 1 player offline and 2 instances over `127.0.0.1` (Net provides `tools/run_lan_test.ps1`).
- No new errors/warnings spam in the log (`grep -i "error\|SCRIPT ERROR"`).
- Short report: files changed, how to test, known gaps — **honest**.
