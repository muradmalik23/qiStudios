# NPC & Vehicles team ("life") — internal contract

Lead: NPC & Vehicles team lead. Read `docs/pve/TEAM_BRIEF_COMMON.md` and `docs/pve/ARCHITECTURE.md` first. They are binding.
Team-owned paths (ARCHITECTURE §9): `entities/vehicles/**`, `procgen/VehicleMeshBuilder.gd`, `world/PedestrianCrowdManager.gd`,
`world/TrafficManager.gd`, `entities/npcs/**`, `gameplay/mounts/life_mount.gd`, `tests/pve/life/`.
Logs: `build/logs/life/`. Do not write outside your sub-worker slice below. If you need something from another slice, message
the lead (or the other worker) and use a guarded fallback in the meantime.

## Golden rules
- No new `class_name`. Use `const X := preload("res://...")` or `load()`. Existing `class_name`s (VehicleController,
  PedestrianCrowdManager, TrafficManager, VehicleMeshBuilder) may stay.
- Godot: `.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path .`. Never `--import`/`--editor`
  without `.tools\import.lock`; Vulkan captures need `.tools\capture.lock` (create atomically with `New-Item -ItemType File`, delete in `finally`).
- PowerShell: write `.ps1` files for anything with `<`, `>` or nested quotes. Run them with `powershell -File`.
- Sounds only through `AudioDirector` (`/root/AudioDirector`): `play_sfx(id, pos, opts)`, `bark(pool_id, speaker, pos, tags) -> String`.
  Guard with `get_node_or_null` + `has_method`. If it's missing, stay silent (do not create AudioStreamPlayers).
- Host-authoritative: `if multiplayer.is_server():`. Single-player = OfflineMultiplayerPeer (server, id 1).
- Other teams are editing the tree right now. Never revert their files. Guard every cross-team call.
- Tests: SceneTree scripts in `tests/pve/life/`, exit code 0/1, print `PASS:`/`FAIL:` lines.
- Perf matters: a full campus has to hold 60 fps on a mid GPU. Use shared materials, vertex colors, MultiMesh far away, and no per-agent physics bodies for crowds/traffic.
- Honesty: report exactly what you verified, and how.

## Shared world facts
- World root: `PurdueOneToOneWorld` (Node3D). Foundation creates children `Players`, `Enemies`, `Pickups`, `Vehicles`, `NPCs`, `Systems`.
  Treat each as optional (`get_node_or_null`). Create it yourself if it's missing (only in `life_mount`).
- Players: group `"player"` (and `"player_alive"`). Node name = str(peer_id). The local player is the one where
  `str(multiplayer.get_unique_id()) == name`, or the current Camera3D owner.
- Enemies: group `"enemies"` (EnemyBase). Bosses are in group `"boss"`.
- EventBus signals available (autoload `/root/EventBus`): `sector_state_changed(sector_id, state, progress)` (locked|contested|liberated),
  `match_state_changed(state)`, `enemy_killed(...)`, `bark(speaker, line_id, text, pos)`, `vehicle_entered(vehicle, spec_id)`,
  `vehicle_exited(vehicle, exit_pos)`, `player_spawned(peer_id, node)`, `local_player_ready(node)`, legacy `weapon_fired(...)`,
  `emp_detonated(pos, radius)`. Always check `has_signal` before connecting.
- OSM data: `res://world/osm/OsmCampusLoader.gd` (static): `ensure_loaded()`, `get_all_walkways()`, `get_all_roads()`,
  `get_all_buildings()`, `get_building_by_code(code)`, `is_point_inside_any_building(xz, margin)`, `is_point_on_any_road(xz)`,
  `get_bounds_rect()`. Coordinates: world X/Z metres, origin near the Bell Tower. Terrain height: ask Map's terrain via a guarded
  `world.has_method("get_ground_height")` / `get_terrain_height_at`. Otherwise do a physics ray down, otherwise y=0.
- Sector state source: `/root/Match` (`get_sector_defs()` -> `[{id, name, center:Vector3, radius:float, state}]`, requested).
  Fallback table: `res://entities/npcs/crowd/SectorFallback.gd` (crowd worker writes it. Traffic may read it).

## Slices & public APIs

### 1. NPC visuals — owns `entities/npcs/visual/**`, `tests/pve/life/test_visual_*`
`res://entities/npcs/visual/StudentAppearance.gd` (extends RefCounted, static funcs only):
- `static func random_profile(seed:int) -> Dictionary`: body/skin/hair/top (hoodie|tee|crewneck|puffer|flannel|jersey),
  colours weighted to Purdue gold `#CFB991` / old gold `#C28E0E` / black / white / grey / denim, pants, shoes, backpack (70%),
  accessory (headphones|beanie|cap|phone|lanyard|none), `mount` (none ~78% | bike ~10% | scooter ~8% | skateboard ~4%).
- `static func build_student(profile:Dictionary) -> Node3D`: near-LOD rig (~1.5–3k tris, 1 shared vertex-colour material).
  Root has script `res://entities/npcs/visual/StudentRig.gd` with `set_anim(state:StringName, speed_mps:float)`,
  states `idle, walk, run, cower, cheer, wave, phone, ride_bike, ride_scooter, ride_board`, and `tick(delta)`
  (procedural limb animation. It may also self-tick in `_process` when `auto_tick=true`). Feet at y=0, faces -Z.
- `const LOD_VARIANTS := 12`. `static func build_lod_mesh(variant:int, frame:int) -> ArrayMesh` (frame 0/1 = walk-cycle
  flipbook; ≤ 400 tris; vertex colours) for MultiMesh mid-LOD. `static func lod_variant_for_profile(p) -> int`.
  `static func shared_material() -> Material`.

### 2. Crowd AI — owns `world/PedestrianCrowdManager.gd` (may fully rewrite; keep `class_name PedestrianCrowdManager`, `extends Node3D`),
`entities/npcs/crowd/**`, `tests/pve/life/test_npc_*`
- `res://entities/npcs/crowd/WalkGraph.gd`: graph from Map's path graph when it's present (`res://world/osm/CampusPathGraph.gd` ->
  `static func get_walk_graph() -> Dictionary {nodes:PackedVector3Array, adj:Array[PackedInt32Array], poi:Dictionary}`, requested
  from Map). Fallback: build from `OsmCampusLoader.get_all_walkways()` (+ sidewalks offset 4–6 m from roads), snap and merge nodes,
  POIs = building entrances (academic) + residence halls (`.tools/purdue_ref/residence_halls.json` is NOT shippable; use OSM building
  tags/names from OsmCampusLoader). A* pathing.
- PedestrianCrowdManager API: `setup(world:Node3D, opts:={})`, `set_max_agents(n)`, `get_agent_count()`,
  `get_agent_snapshot() -> Array[Dictionary]` (pos, state, profile seed), `trigger_panic(origin, radius)`,
  `notify_sector_state(id, state)`, `set_focus_positions(points:PackedVector3Array)` (players/cameras; spawn bubble).
- Behaviour: trips between POIs on the graph; idle/chat groups; riders use the same graph faster; robots within ~25 m or gunfire ->
  flee along the graph away from threat (run anim), cornered -> cower; liberated sector -> cheer + `AudioDirector.bark(&"civ_cheer"...)`;
  player passing nearby after liberation -> occasional `civ_grateful` bark; robots near -> `civ_flee` / `civ_cower` barks (rare, rate-limited).
  Bark fallback: if AudioDirector has no pool, emit `EventBus.bark(&"civilian", line_id, text, pos)` with local lines from
  `entities/npcs/crowd/CivilianLines.gd`.
- Density: by sector state (locked: few, hiding near doors; contested: evacuating; liberated: full) × perf budget from Settings
  (`video.preset` low/med/high/ultra -> 60/140/260/400 agents). Near LOD = StudentRig instances (≤ 24 closest within ~35 m of
  the local camera, pooled); mid LOD = MultiMesh flipbook to ~150 m; culled beyond.
- Networking: cosmetic and client-local (deterministic seed per sector + local threat sensing from the synced enemy positions). No RPCs.

### 3. Traffic — owns `world/TrafficManager.gd` (may fully rewrite; keep `class_name TrafficManager`), `entities/vehicles/traffic/**`,
`entities/vehicles/CityBus.tscn` + `entities/vehicles/CityBusVisual.gd`, `tests/pve/life/test_traffic_*`
- Lanes from `OsmCampusLoader.get_all_roads()` (right-hand traffic, lane offset), intersections with yield/stop, spacing, no
  driving through buildings. Archetypes: CityBus (original livery), sedans/hatchbacks/SUVs/pickups in varied realistic colours,
  Starship-style delivery bots (6-wheel boxes on sidewalks, slow), occasional campus maintenance cart.
- Combat reaction: enemies within ~35 m or gunfire/explosions nearby -> brake and stop with hazards, then reverse/turn away or
  stay abandoned; resume when calm for ~10 s. Liberated sectors are fuller, locked sectors are nearly empty.
- Perf: kinematic (no physics). Near ≤ 12 full meshes, far MultiMesh. Budget from Settings preset.
- Cosmetic, client-local, deterministic (no RPCs).
- `CityBusVisual.gd` (extends Node3D, root of CityBus.tscn): `set_doors_open(open:bool)`, `set_destination_sign(text:String)`,
  `set_wheel_speed(mps:float)`, `set_hazards(on)`, sockets (Marker3D) `DoorFront`, `DoorRear`, `Seat_0..Seat_n`, `CameraRide`.
  Rest Stops uses it for fast-travel visuals. TrafficManager uses the same builder for its near-LOD bus.
- API: `setup(world, opts)`, `set_max_vehicles(n)`, `get_active_vehicle_count()`, `get_traffic_snapshot()`, `notify_sector_state(id,state)`,
  `set_combat_alert(pos, radius)`.

### 4. Drivable vehicles + netcode — owns `entities/vehicles/VehicleController.gd`, `entities/vehicles/*.tscn` (the 5 existing),
`procgen/VehicleMeshBuilder.gd`, `entities/audio?` NO (EngineAudioNode3D is Audio's; read-only), `entities/vehicles/net/**`,
`tests/pve/life/test_vehicle_*`
- Seats: driver + passengers (spec-driven: scooter 1, gator 4, interceptor 4, Boilermaker Special 6).
  `request_enter(seat:=-1)` / `request_exit()` (client -> `rpc_id(1)`), host validates (distance ≤ 5 m, alive, free seat).
  Legacy `enter_driver(player)` / `exit_driver()` stay, and on clients they forward to the request RPCs.
- Occupancy synced (`seat_peers: PackedInt32Array`). Host attaches occupant player nodes to seat transforms every physics tick.
  Calls player hooks if present: `player.on_vehicle_seat_changed(vehicle, seat_idx)` (seat -1 = exited). Fallback: hide or
  disable the player body. Driver input: the owning client sends `{throttle, steer, brake, handbrake, boost, horn}` via
  `@rpc("any_peer","unreliable_ordered")` on channel 2 at 30 Hz. The host validates sender == seat-0 peer.
- Physics on the host only. On clients the body is frozen (kinematic) and interpolates the synced `net_xform`, `net_lin_vel`, `hp`, `destroyed`
  (MultiplayerSynchronizer 30 Hz, ~100 ms buffer).
- Damage: `apply_damage(amount, dmg_type, source, hit_pos)` is host-only. hp is synced. At 0: explode (AudioDirector sfx,
  radial damage to nearby players/enemies/NPCs via their `apply_damage`, eject occupants with damage), wreck stays 20 s, then
  despawns. The spawn point respawns a fresh vehicle after 60 s. Vehicles join groups `"vehicles"` and `"robot_target"`.
- Remove all GameState vehicle coupling (`set_vehicle_state`, `vehicle_third_person_camera`). Camera state is per-vehicle,
  local occupant only. EventBus `vehicle_entered/exited` is emitted only on the occupant's own peer.
- Spawning: `res://entities/vehicles/net/VehicleSpawnerSetup.gd` (static):
  `ensure_spawner(world) -> MultiplayerSpawner` (reuses Net's `World/Vehicles/VehicleSpawner` if it exists, else creates
  `World/Vehicles` + spawner on every peer). `spawn_function(data)`: data `{t:StringName spec_id, p:Vector3, yaw:float, id:int}`.
  `host_spawn(world, spec_id, xform) -> Node` (host only, through `spawner.spawn(data)`).
- Tests: `test_vehicle_enter_drive_exit.gd` (headless, offline peer: enter, throttle 3 s moves > 10 m, exit to a safe position, seat freed),
  `test_vehicle_net_sync` (2 processes over ENet 127.0.0.1 with your own minimal scene and port 24600+: the client sees the
  spawned vehicle, the client requests entry, the host grants it, client input drives the vehicle on the host, and the client's copy follows within tolerance).

### 5. Lead — owns `gameplay/mounts/life_mount.gd`, `tests/pve/life/test_life_mount*`, screenshots, report, requests
`life_mount.mount(world)`: creates NPCs/Systems children, instantiates crowd + traffic on every peer, ensures the vehicle
spawner on every peer, and host-spawns vehicles at spawn points near the hub and sectors.
