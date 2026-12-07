# MATCH & SECTORS: internal team contract (v1)

Read these first: `docs/pve/TEAM_BRIEF_COMMON.md`, `docs/pve/ARCHITECTURE.md`, and `docs/pve/GDD.md` §3 (spawn director), §5 (sectors/pacing/modes), §6 (economy), §7 (wipes), §8 (scaling) and §9 (announcer).
Also read the other teams' contracts we depend on: `gameplay/reststops/CONTRACT.md`, `docs/pve/requests/combat_to_all_player_api.md`, `docs/pve/requests/net_to_all_spawning_api.md` and `net/NET_SPEC.md`.

## Rules
- Team-owned paths: `autoload/Match.gd`, `gameplay/match/**`, `gameplay/mounts/match_mount.gd`, `world/PanopticonEyeController.gd`, `world/WaypointBeacon3D.gd`, `tests/pve/match/**`. Edit **only** the files assigned to you below.
- Don't add any new `class_name`. Use `const X := preload("res://gameplay/match/X.gd")`, or `load()` guarded by `ResourceLoader.exists()` when the file belongs to a sibling worker who may not have written it yet.
- Every file must parse at all times. Parse check: `.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . --check-only -s res://<file>`.
- Gameplay runs only under `multiplayer.is_server()`. Clients get state via Match snapshots (see Net sync).
- Sounds go only through `/root/AudioDirector`, guarded. Announcer lines are emitted as `EventBus.announcer_line(line_id, text)` on every peer, and AudioDirector voices them.
- EventBus PvE signals may not exist yet. Always emit through `MatchUtil.emit_bus(&"signal_name", [args])`, which checks `has_signal`.
- Logs go to `build/logs/match/`. Tests go in `tests/pve/match/`: SceneTree scripts that `quit(0)` on pass and `quit(1)` on fail and print `PASS:`/`FAIL:` lines. Run them with `--headless --audio-driver Dummy --path . -s res://tests/pve/match/<test>.gd`.
- Don't commit. Don't touch other teams' files. If you need something from another team, tell the lead, who writes `docs/pve/requests/match_to_<team>_*.md`.

## Coordinates
The repo frame comes from `world/osm/purdue_osm_1to1.json`: origin = Bell Tower (lat 40.4272802, lon −86.9140682), 1 unit = 1 m, +X east, −Z north.
`x = (lon + 86.9140682) * 84740.0827`, `z = -(lat - 40.4272802) * 111132.0`.
The terrain has real elevation (DEM, `data/purdue/datum.json`), so **never assume Y=0**. Use `MatchUtil.ground_y(world, Vector2(x,z))`. It tries `world.get_terrain_height(xz)`, then `/root/Terrain`-style `get_height`, then a physics ray down from y=400 on layer 1, then falls back to 0.

## Sector IDs (shared with Rest Stops `stops.json.sector`, HUD and Enemies)
`&"S1"` Engineering Mall, `&"S2"` Academic Core (the hub and final arena, never in the random pool), `&"S3"` Union & State St, `&"S4"` North Res Halls (Ford/Wiley/Tark/Cary/Owen), `&"S5"` Southwest Res Halls (Earhart/Hillenbrand/Meredith/Harrison/Shreve/McCutcheon), `&"S6"` Athletics District, `&"S7"` West Quad (Windsor/Honors/Shealy/Duhme; the real OSM location of Windsor is x≈−566, z≈21, which is **not** east as the GDD assumed). Hub = Bell Tower plaza (0, ~10).

Boss IDs: `&"hydra_pump"` (Engineering Fountain, S1), `&"apollo_mech"` (Armstrong Hall, S1), `&"gridiron_juggernaut"` (Ross-Ade, S6), `&"phantom_elliott"` (Elliott Hall, S2/S7 border), `&"union_mainframe"` (PMU, S3), `&"carillon_overlord"` (Bell Tower, final).

## Files and owners (sub-workers)
| Worker | Files |
|---|---|
| lead | `CONTRACT.md`, `MatchUtil.gd`, `Scaling.gd`, `objectives/ObjectiveBase.gd`, `docs/pve/requests/match_to_*`, `docs/pve/reports/match.md` |
| state | `autoload/Match.gd`, `gameplay/match/MatchRoute.gd`, `gameplay/match/Results.gd`, `gameplay/mounts/match_mount.gd`, `tests/pve/match/fakes/**`, `tests/pve/match/test_full_match.gd`, `test_wipe.gd`, `test_route.gd`, `test_net_snapshot.gd` |
| sectors | `gameplay/match/SectorDefs.gd`, `Sector.gd`, `ObjectiveFactory.gd`, `objectives/HackSentryObjective.gd`, `objectives/FixConstructionObjective.gd`, `objectives/SquirrelRescueObjective.gd`, `objectives/HoldZoneObjective.gd`, `tests/pve/match/test_sectors*.gd`, `test_objectives*.gd` |
| waves | `gameplay/match/WaveDirector.gd`, `gameplay/match/EnemyApi.gd`, `gameplay/match/RaidResponder.gd`, `tests/pve/match/test_wave*.gd` |
| economy | `gameplay/match/Economy.gd`, `gameplay/match/EconomySim.gd`, `tests/pve/match/test_economy*.gd`, `gameplay/match/ECONOMY_TUNING.md` |
| escort | `gameplay/match/BoilermakerSpecial.gd`, `objectives/EscortTrainObjective.gd`, `gameplay/match/ExtractionController.gd`, `gameplay/match/BossEncounter.gd`, `tests/pve/match/test_escort*.gd`, `test_extraction*.gd`, `test_boss*.gd` |
| markers | `gameplay/match/MatchMarker3D.gd`, `gameplay/match/MarkerManager.gd`, `gameplay/match/AnnouncerLines.gd`, `gameplay/match/SectorMapData.gd`, `gameplay/match/ObjectiveInteractor.gd`, `world/WaypointBeacon3D.gd`, `world/PanopticonEyeController.gd`, `tests/pve/match/test_markers*.gd` |

## Match.gd public API (autoload `/root/Match`, the same path on every peer, so RPCs live here)
```
signal state_changed(state:StringName)          # also EventBus.match_state_changed on every peer
var state:StringName   # lobby|intro|sector|boss|extract|results|failed
var mode:StringName    # short|full|dead ;  var match_seed:int
var phase:StringName   # sub-phase inside state: &"active" | &"breather" (between sectors) | &"" 
func configure(mode:StringName, seed:int) -> void        # also read from Net.match_config / CLI --mode= --seed= --skip_intro
func mount_world(world:Node3D) -> void                   # called by match_mount on host and clients
func intro_finished() -> void                            # Cinematics calls on host. Intro auto-advances after 120 s
func begin() -> void                                     # intro -> first route step (host)
# economy (host authoritative; clients read the mirrored ledger)
func get_bb(peer:int) -> int
func add_bb(peer:int, amount:int, reason:StringName=&"") -> int
func try_spend_bb(peer:int, amount:int, reason:StringName=&"") -> bool
func transfer_bb(from_peer:int, to_peer:int, amount:int) -> bool     # "Venmo"; clients: request_transfer_bb.rpc_id(1, to, amount)
func team_payout(key:StringName) -> void                 # objective|sector|rest_stop|raid|boss|no_down
# world queries
func sector_id_at(pos:Vector3) -> StringName             # &"" if outside every polygon
func get_sector_state(id:StringName) -> StringName       # locked|contested|liberated
func get_sector_map_data() -> Array                      # [{id,name,polygon:PackedVector2Array,state,progress,color:Color,is_current}]
func get_markers() -> Array                              # [{id,kind,pos:Vector3,label,color:Color}] kind: objective|rest_stop|boss|extract|raid|hub
func get_objective_text() -> String ; func get_objective_progress() -> float
func get_scaling(key:StringName) -> float                # Scaling.gd keys, at the current player count
func player_count() -> int
func raids_allowed() -> bool                             # Rest Stops' HungerDirector asks before starting a raid
func get_threat_level() -> float                         # 0..1 (WaveDirector), for the eye/HUD
func get_results() -> Dictionary                         # Transcript data (see Results.gd)
func get_player_nodes() -> Array ; func get_alive_players() -> Array
var wave_director ; var economy                          # sub-system instances (may be null on clients)
```

## Player API we rely on (Combat contract)
Players are in group `"player"`, node name `str(peer_id)`, var `peer_id`, `life_state` (0 ALIVE, 1 DOWNED, 2 DEAD), `respawn_at(xform)`, `reset_sector_downs()`, `add_boiler_bucks(delta)` (which emits currency_changed), `boiler_bucks`, `net_pos` / `global_position`. Always guard with `has_method` and `get`.
Economy writes the balance to the player like this: `delta = ledger - player.boiler_bucks; if delta != 0: player.add_boiler_bucks(delta)`. If the player has no `add_boiler_bucks`, set `boiler_bucks` directly and emit currency_changed.

## Objective contract (`objectives/ObjectiveBase.gd`, Node3D). Objectives exist on **every peer**
They are built deterministically from `(objective_id, type, sector_id, anchor, params)` in the snapshot. Visuals get built on all peers. Logic runs only in `host_tick` (host). Host state reaches clients through `get_net_state()` → `apply_net_state()`. See the file for the full API.
Types: `&"hack_sentry"`, `&"fix_construction"`, `&"escort_train"`, `&"squirrel_rescue"`, `&"hold_zone"`.
Objectives ask for enemies through `match_node.wave_director.spawn_squad(...)`. Each objective declares a `get_wave_pressure()` multiplier and a `get_spawn_focus()`.
Holds/interactions: the client-side `ObjectiveInteractor` (markers worker) watches the local player's distance to `get_interact_points()` and `Input.is_action_pressed("interact")`. It shows the prompt via `EventBus.interaction_prompt_changed(visible, "[E]", text)` and sends `Match.request_hold.rpc_id(1, objective_id, sub_id, holding)`. On the host, Match validates the distance and calls `objective.on_interact_hold(peer, sub_id, holding)`. Shootable parts (barrel spawners, the sentry) are host StaticBody3D/Area3D on layer `DYNAMIC_PROPS`|`INTERACT_HACK` and implement `apply_damage(amount, dmg_type, source, hit_pos)`, the same signature as players and enemies.

## WaveDirector API (host only)
```
func setup(world:Node3D, match_node:Node) -> void
func set_intensity(mode:StringName) -> void   # off|breather|sector|boss|extract|raid
func set_focus(pos:Vector3, radius:float) -> void
func set_sector(sector_id:StringName, polygon:PackedVector2Array) -> void
func host_tick(delta:float) -> void
func spawn_squad(comp:Dictionary, near:Vector3, opts:={}) -> Array   # {type:count}; opts: {min_dist, max_dist, tag, target_pos, visible_ok}
func spawn_at(type:StringName, pos:Vector3, opts:={}) -> Node
func despawn_all(reason:StringName=&"") -> void
func despawn_tag(tag:StringName) -> void
func alive_count() -> int ; func alive_points() -> int ; func get_threat_level() -> float
func budget_now() -> float
signal enemy_spawned(node:Node, type:StringName)
```
Canonical enemy types (requested from Enemies): `scooter, delivery_bot, spotlight_drone, groundskeeper, ta_bot, sniper, boiler_hound, sentry, hotbox_mortar, detour_dozer`. Point costs: 1, 2, 3, 4, 5, 5, 6, 6, 8, 10. Caps alive: mortar 3, dozer 2, sniper 3. Network caps by player count: 25/35/45/55/60.
`EnemyApi.gd` resolves the spawn path. It tries the Enemies team API first (`/root/Net.spawn_entity(&"enemy", {t,p,boss})`, or a node in group `"enemy_spawn_api"` with `spawn_enemy(type,pos,opts)`). Offline only, it can fall back to instancing `core/Schemas.gd ENEMY_SCENE_PATHS` with a type alias map under `World/Enemies`.

## Economy API (`Economy.gd`, RefCounted, owned by Match on the host)
```
func setup(match_node:Node) -> void ; func reset(peers:Array) -> void
func get_bb(peer) -> int ; func add_bb(peer, amount, reason) -> int ; func try_spend(peer, amount, reason) -> bool
func transfer(from, to, amount) -> bool ; func team_payout(key:StringName) -> int
func on_enemy_killed(type, killer_peer, pos, bounty, weakpoint) -> void
func on_damage_dealt(peer, target, amount, crit, pos) -> void        # assist tracking
func apply_wipe_penalty(frac:=0.2) -> void ; func late_join_grant(peer) -> int
func get_ledger() -> Dictionary ; func get_stats(peer) -> Dictionary ; func get_all_stats() -> Dictionary
signal balance_changed(peer:int, balance:int, delta:int, reason:StringName)
const PAYOUTS := {...}  # tuned in ECONOMY_TUNING.md
```

## Net sync
The host keeps one `snapshot` Dictionary inside Match. It is sent with `_rpc_snapshot.rpc(snap)` (reliable, `call_remote`) whenever the state/sector/objective set changes, and to a late joiner on `peer_connected`. A lighter `_rpc_tick.rpc(small)` (`unreliable_ordered`) goes out at 5 Hz with timers, objective net states, threat and ledger. Clients apply them and emit EventBus signals locally. Announcements go through `_rpc_announce(line_id, text)` with call_local.
