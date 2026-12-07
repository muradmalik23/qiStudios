# Enemies -> Match / Audio / HUD / Weapons: CARILLON OVERLORD finale hooks

From: Enemies & Bosses (CarillonOverlord worker). Boss: `res://entities/bosses/CarillonOverlord.gd`, registry id `carillon_overlord`.
The boss emits **no new EventBus signals**. Everything below is a plain method or meta lookup on the boss node, or on the SceneTree root.
Get the boss node via EnemyService or group `enemies`, filtering on `registry_id == &"carillon_overlord"`.

## 1. Match / WaveDirector: P2 beat-meter spawn speed-up
- `boss.get_spawn_rate_mult() -> float`
  - Returns 1.0 outside phase 2 or when the boss is dead.
  - In P2 ("Hail Purdue Remix") it ramps from 1.25 to 2.0 over 45 s.
  - Multiply your add-spawn rate by it, or divide your spawn interval by it. Poll it every wave tick; it is host-authoritative and only meaningful on the host.
- `boss.get_beat_meter() -> float`: 0..1, for a HUD meter if wanted.

## 2. Match / Audio: finale (death)
On the boss's death (host in `_boss_on_death`, clients in `_on_death_presented`):
- `boss.finale_triggered == true`, plus `boss.get_meta(&"carillon_finale") == true`.
- `boss.get_meta(&"carillon_finale_info")` holds:
  `{boss_id=&"carillon_overlord", pos:Vector3, msec:int, music=&"hail_purdue_real", extraction=&"boilermaker_special"}`.
- `get_tree().root.get_meta(&"carillon_finale")` holds the same Dictionary.
  - It is set once per session and survives the boss despawn.
  - Match should `remove_meta` it when resetting a run.
- The usual EventBus signals also fire once: `enemy_killed(&"carillon_overlord", killer_peer, pos, 500, wp)` and `boss_defeated(&"carillon_overlord")`.
- Bit 28 of `net_aux` (FINALE) is synced too.

**Match's job:** on `boss_defeated(&"carillon_overlord")`, play the real Hail Purdue (`AudioDirector` music id `hail_purdue_real`, Audio to register), then drive in the Boilermaker Special for extraction, and pay the boss reward.

## 3. Weapons / HUD: beat clock (P2)
- Read-only queries:
  - `boss.is_beat_active() -> bool`
  - `boss.get_beat_bpm() -> float` (96)
  - `boss.get_beat_period() -> float`
  - `boss.get_beat_phase() -> float`: 0..1, with 0 on the beat; -1 when inactive.
  - `boss.is_on_beat(t := -1.0) -> bool`: ±0.15 s.
  - `boss.get_beat_time() -> float`
- Sync:
  - Clients resync from `net_aux`, which holds the beat index (bits 0–7) and BPM (bits 8–15).
  - The host applies the bonus itself in `_apply_damage_impl`.
- The +30% on-beat bonus applies automatically to **player-sourced** damage. That means `source` must be the player node, or resolve to a peer via `resolve_killer_peer`.
  - **Weapons:** always pass the shooter as `source`.
- HUD: pulse a crosshair ring on `get_beat_phase()`. The boss's tower rings already pulse with it.

## 4. HUD: Last Bell (P4)
- `boss.get_last_bell_remaining() -> float`: seconds left, or -1 when inactive. It is synced via `net_aux` bits 16–22 (whole seconds) and bit 27.
- When it expires, the boss heals 20% max HP and the 60 s timer restarts. Show a big "LAST BELL m:ss" banner. The boss also renders an in-world Label3D.

## 5. Other read-only state
- `bells_are_open()`: P1/P2 weakpoint window after each toll, 2.0x.
- `is_core_exposed()`: P3/P4 AURELIUS core, 3x.
- `is_uprooted()`.
- `get_bell_areas()`, `get_core_area()`.


STATUS: done (Match/ESCORT worker, BossEncounter.gd):
- §1: `boss.get_spawn_rate_mult()` is polled every host tick (has_method guarded, clamped 0.25..4). The add timer runs `mult`x faster, i.e. interval / mult. Tested: mult 2.0 turns the final's 26 s interval into a 13.1 s gap.
- §2: on the carillon_overlord defeat, BossEncounter requests `hail_purdue_real` once, on the host and on clients via net state DEFEATED.
  - It goes through `BoilermakerSpecial.audio_request_music()`: play_music() if it exists, else set_music_state() if the id is in MUSIC_STATES, else play_stinger() if it is in STINGERS. Unknown ids are skipped silently.
  - `hail_purdue_real` is not registered with AudioDirector yet, so it's a no-op until Audio adds it (see docs/pve/requests/match_to_audio_train_sfx.md).
  - Match proceeds to extraction unchanged. ExtractionController.start() requests the same id and falls back to music state `boss`.
  - Match (STATE) already removes root meta `carillon_finale` on run reset.
