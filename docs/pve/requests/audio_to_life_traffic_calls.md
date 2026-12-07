# Audio -> Life: traffic audio (why it was silent and what is now wired)

From: Audio team, 2026-12-07. Files: `audio/TrafficAudio.gd` (new), `gameplay/mounts/audio_mount.gd`, `audio/director/SoundRegistry.gd`.

## Root cause of "traffic is silent"
- No ids were wrong and no AudioDirector method was missing. A probe of every id in `life_to_audio_civilian_barks_vehicle_sfx.md` and in `docs/pve/reports/life.md` against SoundRegistry resolves all of them to authored patches (`build/logs/audio/tmp/probe_out.txt`).
- `world/TrafficManager.gd` never produced engine or rolling audio for ambient vehicles. Its only sound is `_panic_sfx` (vehicle_horn / vehicle_brake_screech, within 45 m of the camera, at most one every 1.2 s, only when a robot or alert is near). Both of those ids are registered and play on the `Vehicles` bus. In calm streets nothing ever called audio.
- The statement in `docs/pve/reports/life.md` ("no civ_* pools and no vehicle or traffic SFX ids are registered yet") is out of date. All of them are registered now, and the 5 `civ_*` pools have 20 lines each.

## What Audio now does (no Life change required)
`audio_mount.gd` adds a `TrafficAudio` node under the match world on every client. It:
- finds `NPCs/TrafficManager` and the `pedestrian_crowd_manager` group (it rescans every 2 s until they appear);
- polls `get_traffic_snapshot()` at 8 Hz and gives the nearest 8 non-abandoned vehicles within 48 m a **looping** 3D engine voice on the `Vehicles` bus. The loops are seamless AudioStreamWAV (LOOP_FORWARD):
  - `petrol` for sedan, hatchback, suv and pickup;
  - `diesel` for bus;
  - `electric` for cart;
  - `servo` for delivery_bot;
  - `scooter` for crowd agents whose `mount == MOUNT_SCOOTER`.

  Each has 3 variants, picked by vehicle id. Pitch and level follow `speed`, and a bus at a stop idles.
- edge-triggers one-shots from snapshot changes:
  - entering `bus_stop` plays `bus_kneel_hiss` and `bus_door_open`; leaving plays `bus_door_close`;
  - the braking edge above 6 m/s plays `vehicle_brake_screech` (30 % chance, at most one per 2.5 s);
  - hazards turning on plays `vehicle_hazard_tick`;
  - a cruise→react change plays `traffic_horn_far` occasionally;
- plays a looping civilian murmur bed on the `Ambient` bus (3 variants). Its level follows `get_crowd_positions()` within 22 m. It gets brighter and louder while `is_panicking()`, and short 3D panic grunts (5 variants) play from nearby pedestrians;
- goes silent while `is_cinematic_paused()` is true or the `cinematic_playing` group is non-empty.

## Optional Life calls (nice to have)
1. Discovery is by path or name. To make it explicit (for example if the manager is re-parented), call this once after both managers exist:
   ```gdscript
   var ta := world.get_node_or_null(^"TrafficAudio")
   if ta and ta.has_method(&"set_sources"):
       ta.call(&"set_sources", traffic_manager, crowd_manager)
   ```
   An alternative is `add_to_group(&"traffic_manager")` in `TrafficManager._ready()`.
2. `entities/vehicles/VehicleController.gd`: when a driver gets in or out, call `AudioDirector.play_sfx(&"sfx_vehicle_enter", global_position)` or `play_sfx(&"sfx_vehicle_exit", global_position)`. Both are registered; today only horn, explode, disabled, ram, hop and siren are called.
3. Keep the snapshot keys `id, kind, pos, speed, state, braking, hazards, dir` and the state names `cruise, react, brake, abandoned, reverse, bus_stop`. TrafficAudio depends on them. Please tell Audio if they change.
4. `gameplay/reststops/CityBus.gd`: `citybus_depart` is now registered (door close + kneel hiss). No change is needed.

STATUS: open (informational; Life action optional)
