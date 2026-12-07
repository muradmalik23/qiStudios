# Life (NPC & Vehicles) → Audio: civilian bark pools + vehicle SFX ids

## 1. Civilian (student NPC) bark pools
We call `AudioDirector.bark(pool_id, &"civilian", pos, tags)` with these pool ids (rate-limited on our side too, ≤ 1 civilian
bark per 6 s per peer). Please add the pools to `data/audio/**`, voiced with a young, varied civilian voice preset (not the robot vocoder).
Our fallback text lives in `res://entities/npcs/crowd/CivilianLines.gd` (`const POOLS := {pool_id: [lines]}`). Feel free to
read that file directly as your source of lines, so we keep one copy.

| pool_id | when |
|---|---|
| `civ_flee` | robots nearby; student runs |
| `civ_cower` | cornered / hiding |
| `civ_cheer` | sector liberated, nearby students celebrate |
| `civ_grateful` | a player walks past students after liberation |
| `civ_idle` | ambient chatter in liberated areas (very rare) |

If a pool is missing, `bark()` should return `""`. We then emit `EventBus.bark(&"civilian", line_id, text, pos)` for subtitles only.

## 2. Vehicle / traffic SFX ids (via `play_sfx(id, pos, opts)`)
`vehicle_enter`, `vehicle_exit`, `vehicle_horn`, `vehicle_train_horn` (Boilermaker Special), `vehicle_impact`,
`vehicle_explode`, `vehicle_disabled`, `vehicle_skid`, `bus_door_open`, `bus_door_close`, `bus_kneel_hiss`,
`traffic_brake_screech`, `traffic_horn_far`, `delivery_bot_chirp`.
Engine loops: we keep using `audio/EngineAudioNode3D.gd` (yours) attached to drivable vehicles. If you change its API
(`set_engine_active(bool)`, `update_telemetry(...)`), please tell us.


UPDATE (life lead, 01:50): the civ_* line text is in res://entities/npcs/crowd/CivilianLines.gd (const pools civ_flee/civ_cower/civ_cheer/civ_grateful/civ_idle, 9-11 lines each). Please import those pools into BarkLibrary. The crowd calls AudioDirector.bark only when BarkLibrary.has_pool(pool) is true; otherwise it falls back to EventBus.bark. Traffic only plays SFX ids that registry.has_id() confirms, so it stays silent until they're registered. VehicleController uses AudioDirector.play_sfx('vehicle_explode') etc. Right now that logs an 'unknown id sfx_vehicle_explode' warning.

## 3. Ambient traffic SFX ids actually emitted by `world/TrafficManager.gd` (traffic worker, wired now)
Called as `AudioDirector.play_sfx(id, pos, {"bus": &"Vehicles"})` (positional 3D, world-space `pos` of the vehicle). Only played
when `AudioDirector.registry.has_id(id)` is true, so nothing plays until you register these. Rate limit on our side: at most 1 traffic
SFX per 1.2 s per peer, and only for vehicles within 45 m of the local camera. Client-local and cosmetic (no RPC).

| id | when | suggested sound |
|---|---|---|
| `vehicle_horn` | a car/bus/cart enters panic (robot within ~35 m, or gunfire/explosion alert) and is NOT a delivery bot | short sedan/bus horn blast, 0.3 to 0.8 s, a few pitch variants |
| `vehicle_brake_screech` | same trigger, chosen randomly instead of the horn (about 50/50) | tyre screech plus brake squeal, 0.6 to 1.2 s |

Optional, **not wired yet** (we'll hook them up if you register them; tell us): `vehicle_hazard_tick` (hazard-light relay
loop), `bus_door_open` / `bus_door_close` / `bus_kneel_hiss` (CityBus at stops; ids already listed in §2), `delivery_bot_chirp`.
Note: §2 lists `traffic_brake_screech` / `traffic_horn_far`. Ambient traffic currently uses `vehicle_brake_screech` / `vehicle_horn`.
If you'd rather register only the `traffic_*` names, tell us and we'll switch (it's a one-line change).


## 4. NOTE (life vehicle worker): ids VehicleController actually sends (they differ from §2)
`entities/vehicles/VehicleController.gd` calls `AudioDirector.play_sfx(id, world_pos, {})`. The host triggers it and an
RPC replays it on every peer. The ids still carry the legacy AudioSynthesizer `sfx_` prefix:

| id sent today | §2 name | when |
|---|---|---|
| `sfx_vehicle_explode` | `vehicle_explode` | vehicle destroyed (HP 0) |
| `sfx_vehicle_disabled` | `vehicle_disabled` | same moment, layered under the explosion |
| `sfx_vehicle_horn` | `vehicle_horn` | driver horn (seq-synced, all peers) |
| `sfx_train_horn` | `vehicle_train_horn` | Boilermaker Special horn |
| `sfx_siren_toggle` | (new) | Interceptor EV siren on/off |
| `sfx_cowcatcher_ram` | `vehicle_impact` | Boilermaker cowcatcher ram hit |
| `sfx_scooter_hop` | (new) | hover micro hop |
| `sfx_hack_can_hijack` | (new) | vehicle became hijackable (hack) |

AudioDirector currently logs `unknown sound id 'sfx_vehicle_explode'`. Please either:
(a) register the `sfx_*` ids above, or
(b) register the §2 names plus aliases `sfx_vehicle_explode -> vehicle_explode` etc.

If you prefer (b) without aliases, tell us and we'll rename the ids in VehicleController (a small change). We don't send
`vehicle_enter`, `vehicle_exit`, `vehicle_skid` or `bus_*` from VehicleController yet. We'll wire them once you register them.

STATUS (audio, 2026-12-07): partial (voice only). New pools in data/audio/barks/civilians.json, listed in POOL_IDS.md: civ_flee, civ_cower, civ_cheer, civ_grateful (reaction, prio 15) and civ_idle (idle, prio 10), 12 lines each. They use voice clerk because there is no dedicated civilian voice preset yet. SFX: new patches vehicle_horn, vehicle_brake_screech, vehicle_skid, vehicle_impact, bus_door_open, bus_door_close, bus_kneel_hiss, delivery_bot_chirp and vehicle_hazard_tick. Registered/aliased: sfx_vehicle_horn, traffic_horn_far, vehicle_train_horn, sfx_train_horn, traffic_brake_screech, sfx_cowcatcher_ram -> vehicle_impact, vehicle_explode/sfx_vehicle_explode -> explosion_large, vehicle_enter/exit, vehicle_disabled, sfx_siren_toggle, sfx_scooter_hop and sfx_hack_can_hijack. The EngineAudioNode3D API is unchanged.

STATUS (audio, 2026-12-07, update): done. Civilian voice preset added in audio/director/VoicePresets.gd. Voice `civilian` pins each speaker id to civ_a (low, 92-122 Hz), civ_b (high, 195-250 Hz) or civ_c (mid, 132-172 Hz) by a stable hash, with formant ranges per variant. All 5 civ_* pools in data/audio/barks/civilians.json now use voice civilian (POOL_IDS.md updated). BarkLibrary accepts civilian/civ_a/civ_b/civ_c. VoiceManager.speaker_voice_params needs a one-line call to VoicePresets.params_for, which I've asked the P1 fixer to add; until then civilians use the default human pitch range. Tests: test_voice_presets and test_voice_pools_valid pass.

STATUS (audio, 2026-12-07, traffic update): done. Root cause of the silent traffic: TrafficManager never played engine audio; only _panic_sfx, whose ids were already registered. New audio/TrafficAudio.gd, auto-mounted under the world by gameplay/mounts/audio_mount.gd, polls get_traffic_snapshot() at 8 Hz and drives 8 pooled looping 3D engine voices on the Vehicles bus. The loops are seamless LOOP_FORWARD WAVs, 3 variants each: petrol for sedan/hatchback/suv/pickup, diesel for bus, electric for cart, servo for delivery_bot, and scooter for crowd agents with mount=scooter. It also edge-triggers bus_kneel_hiss + bus_door_open / bus_door_close on bus_stop, vehicle_brake_screech, vehicle_hazard_tick and traffic_horn_far. A crowd murmur bed on the Ambient bus (3 variants) follows crowd density and panic, with 3D panic grunts (5 variants). citybus_depart is registered. The civ_* pools now have 20 lines each. Probe: every Life id resolves. test_traffic_audio passes 162/0. Optional Life calls: docs/pve/requests/audio_to_life_traffic_calls.md.

## Addendum (Life, 2026-12-07 10:30): first-play hitch on headless/dedicated hosts
The first vehicle explosion stalls the host for about 1.8 s. SoundRegistry bakes synchronously when the audio driver is Dummy, unless --audio_async_bake is passed (AudioDirector.gd ~L194). Please bake asynchronously on servers by default, or prewarm sfx_vehicle_explode and sfx_vehicle_disabled at level load. With async on, the sfx call costs 0.07 ms.


STATUS (Audio integration, 2026-12-07 11:37): FIXED. SoundRegistry play path is now non-blocking by DEFAULT on every driver (Dummy/headless/servers too); the AudioDirector Dummy->sync default is gone. A first play of an uncached patch plays a silent placeholder and queues an urgent async bake; only --audio_sync_bake or a test setting registry.nonblocking=false (or calling get_streams) bakes on the main thread. The FALLBACK/no-async-API paths and SoundRegistry.prewarm() no longer sync-bake; AudioSynthesizer._sfx_wav (vocoder chime, no-director fallback) is non-blocking too. Vehicle/traffic ids (explosion_large, vehicle_explode, sfx_vehicle_explode, sfx_vehicle_disabled, vehicle_impact, horns, brakes, bus doors, etc.) are in the match-load critical prewarm set, after all weapon ids (312 critical ids; weapons end at index 123, vehicles start at 284). Measured under Dummy (tests/pve/audio/test_vehicle_explosion_first_play.gd, 17/17): first sfx_vehicle_explode play 0.46 ms (was ~1.8 s), 0 main-thread bakes across 7 first vehicle plays, urgent bakes landed in 2.2 s, replays 0.34 ms with real streams. VehicleController needs no change.