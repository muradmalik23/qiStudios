# Audio team: internal contract (binding for all Audio sub-workers)

Read `docs/pve/TEAM_BRIEF_COMMON.md`, `docs/pve/ARCHITECTURE.md` (§0, §5, §9), and `docs/pve/AUDIO_AUDIT.md` first.
Design references: `docs/pve/NET_HUD_AUDIO_RESEARCH.md` §4 and `docs/pve/GDD.md` §9 (barks), §2 (clerk barks), §1 (weapons).

Hard rules (from ARCHITECTURE): no new `class_name` (use `const X := preload(...)`). Every file must parse at all times. No commits.
Godot binary `.tools\godot\Godot_v4.6.3-stable_win64_console.exe`, always `--headless --audio-driver Dummy --path .`.
Never run `--import`/`--editor`. Logs go in `build/logs/audio/`. For PowerShell commands that contain `<`, `>` or nested quotes, write a `.ps1` file and run it with `powershell -File`.
Other teams are editing the tree at the same time. Never touch files outside the Audio ownership list:
`autoload/AudioDirector.gd`, `autoload/AudioSynthesizer.gd`, `audio/**`, `default_bus_layout.tres`, `data/audio/**`, `gameplay/mounts/audio_mount.gd`, `tests/pve/audio/`.
Cross-team needs go in `docs/pve/requests/audio_to_<team>_<topic>.md`.

## Module map (each file has exactly one owner sub-worker)
| File | Owner | Role |
|---|---|---|
| `autoload/AudioDirector.gd` | CORE | Facade autoload, which is the only sound API. It owns and creates the child modules below. |
| `audio/director/ShuffleBag.gd` | CORE | Anti-repeat picker |
| `audio/director/SoundRegistry.gd` | CORE | Sound definitions: id → def, variants, aliases, weapon map |
| `audio/director/SfxPlayer.gd` | CORE | Plays SFX. Enforces cooldown, max instances and min retrigger, applies jitter, steals voices by priority. Uses its own `SynthVoicePool` instance. |
| `audio/director/EventRouter.gd` | CORE | EventBus → director reactions (announcer, music hooks, combat activity, enemy death SFX…) |
| `audio/director/AudioDebugOverlay.gd` | CORE | Debug overlay: active voices, last 20 sounds, music state, bus levels |
| `audio/director/VoiceManager.gd` | VOICE | Voice queue, priority, TTL, breathing gap, category cooldowns, voice_chatter, subtitles, vocal rendering |
| `audio/director/BarkLibrary.gd` | VOICE | Loads `data/audio/barks/*.json`. Per-pool shuffle bags, tag filling, speaker/pool cooldowns. |
| `data/audio/barks/*.json` | BARKS | Bark data (schema below) |
| `default_bus_layout.tres` | BUS | Bus tree |
| `audio/director/BusController.gd` | BUS | Settings → bus volumes/mutes. Handles mute_unfocused. |
| `gameplay/mounts/audio_mount.gd` | BUS | Ambient beds plus music-state hooks when a match world is built |
| `audio/director/AmbientBeds.gd` | BUS | Procedural campus wind/crowd/bird beds on the Ambient bus (low CPU) |
| `audio/SFXPatches.gd` | SFX | Procedural patches: 4–6 seeded variants each, plus new patches |
| `audio/music/MusicDirector.gd` | MUSIC | Music state machine, crossfades on bar boundaries, enable/disable, stingers |
| `audio/music/ProceduralComposer.gd` (+ `audio/music/*.gd`) | MUSIC | Song generator: sections, patterns, keys and evolving variation per state |
| `audio/SynthwaveSequencer.gd` | MUSIC | Legacy. Must never autostart; keep it parsing. |
| `autoload/AudioSynthesizer.gd` | SYNTH | Low-level backend only. No music autostart. Legacy API forwards to AudioDirector. |
| `docs/pve/requests/audio_double_triggers.md` (+ `audio_to_<team>_*.md`) | SYNTH | Double-trigger fix requests to the owning teams |
| `tests/pve/audio/test_<module>_*.gd` | each owner tests its own module | |
| `tests/pve/audio/test_match_sim_10min.gd` | LEAD/integration | |

## Global conventions
- **Clock:** every module gets time from `AudioDirector.now_ms()`, never from `Time.get_ticks_msec()` directly. Tests can override it with `AudioDirector.set_debug_clock_ms(ms:int)` (and `-1` restores the real clock). Modules hold a reference to the director, set in `setup(director)`; when they run standalone they fall back to `Time.get_ticks_msec()`.
- **Headless/Dummy:** all logic (cooldowns, queues, voice bookkeeping, music state, bar clock) must run under `--audio-driver Dummy`. Logical playback state is tracked by duration estimates, not by `AudioStreamPlayer.playing`. Calls to native `play()` are fine under Dummy. Generators may push frames, but don't depend on that for logic.
- **Randomness:** every module owns a `RandomNumberGenerator` that can be seeded (`AudioDirector.set_seed(n)` reseeds all of them) so tests are deterministic.
- **Buses:** always look them up by name (`AudioServer.get_bus_index(name)`, and fall back to `"Master"` if it is -1). Never use a hard-coded index.
- **EventBus:** connect only when the signal exists (`EventBus.has_signal(&"x")`). Foundation is still adding the new §4 signals.
- **Other autoloads:** `Settings`, `Match` and `Net` may not exist yet. Use `get_node_or_null("/root/Settings")` with `has_method` guards.

## AudioDirector public API (ARCHITECTURE §5 + extensions)
```gdscript
signal subtitle(speaker:StringName, text:String, duration_sec:float, category:StringName)   # HUD fallback
signal sound_played(id:StringName, variant:int, bus:StringName)                           # debug/tests
signal voice_started(line_id:StringName, category:StringName, text:String, duration_sec:float)
signal music_state_changed(state:StringName)

func play_sfx(id:StringName, pos=null, opts:={}) -> bool      # opts: volume_db, pitch, priority, bus, max_distance. pos: Vector3 (3D) or null (2D) or Node3D (follow)
func play_ui(id:StringName) -> bool
func play_weapon(weapon_id:StringName, event:StringName=&"fire", pos=null, opts:={}) -> bool   # event: fire|alt_fire|charge|reload|equip|empty|impact
func play_voice(line_id:StringName, category:StringName, priority:int, ttl:=4.0, text:="") -> bool
func bark(pool_id:StringName, speaker:StringName, pos=null, tags:={}) -> String   # "" if suppressed
func announce(pool_id:StringName, tags:={}) -> String       # announcer pool via bark + PA voice + EventBus.announcer_line
func set_music_state(state:StringName, force:=false)      # off|menu|explore|combat|boss|rest_stop
func set_music_intensity(x:float)
func set_music_enabled(on:bool)                           # also persists through Settings when present
func play_stinger(id:StringName)                          # wave_clear|sector_won|sector_lost|boss_down|player_down|level_up|victory|defeat
func notify_combat_activity(strength:=1.0)                # drives COMBAT hysteresis
func now_ms() -> int; func set_debug_clock_ms(ms:int); func set_seed(n:int)
func get_debug_snapshot() -> Dictionary                   # {active_sfx:[{id,variant,age_ms,bus}], voices:{current,queue}, music:{state,section,bar,enabled}, recent:[last 20], counters}
func get_stats() -> Dictionary                            # cumulative counts per id / per category, plays per minute
```
The director creates its children in `_ready()` in this order: BusController (applies settings first), SoundRegistry, SfxPlayer, BarkLibrary, VoiceManager, MusicDirector, EventRouter, AudioDebugOverlay (hidden; F10 or `--audio_debug` toggles it).
**Nothing plays in `_ready`.** After settings are applied (deferred), it enters `menu` only if `music_enabled` and the current scene is a front-end/title scene. Otherwise it stays `off` until someone calls `set_music_state`.

## Module APIs (what CORE calls)
### ShuffleBag.gd (`extends RefCounted`)
`func _init(size:int=0, no_repeat_window:int=-1, rng:RandomNumberGenerator=null)`. `next() -> int` (returns -1 when the size is 0). `set_size(n)`. `reset()`. `peek_history() -> Array`.
Rules: Fisher–Yates bag, so every item plays once before any repeats. When the bag refills, the first `w` picks must not be in the last `w` played, where `w = no_repeat_window` (default `min(4, size-1)`). This meets GDD §9 ("nothing repeats until 70% played; last 4 never eligible") and never repeats back to back.

### SoundRegistry.gd
`get_def(id) -> Dictionary` (resolves aliases; unknown ids get a sane fallback def and a one-time warning). Def keys:
`{id, patch:StringName, variants:int(4-6), streams:Array (lazy), bus:StringName, category:StringName, priority:int(0-100), cooldown_ms:int, min_retrigger_ms:int(50-80), max_instances:int, pitch_jitter:float(0.04-0.06), vol_jitter_db:float(1.5), volume_db:float, spatial:bool, max_distance:float, category_cooldown_ms:int}`
`get_streams(id) -> Array[AudioStream]` bakes lazily with `SFXPatches.get_variant_streams(patch, n)` and caches the result.
`resolve_weapon(weapon_id, event) -> StringName` (sound id). It uses a table plus a fuzzy fallback (e.g. "*carbine*" → carbine).

### SFXPatches.gd (static, existing class_name kept)
Existing API stays. Add:
`static func get_variant_streams(patch_id:StringName, count:int=5) -> Array[AudioStreamWAV]`: distinct seeds per variant, with audibly different timbre/pitch/envelope (not just a noise reseed). Results are cached.
`static func has_patch(patch_id) -> bool`, `static func get_variant_count_default(patch_id) -> int`, `static func get_all_patch_ids() -> Array[StringName]`.
New weapon patch ids: `wpn_<weapon>_<event>`, where weapon is one of
`zucrow_carbine coil_nailer_2k1 cryo_scatter_12 tesla_arc_rifle slide_rule_sidearm grade_curve_revolver train_whistle_cannon lorentz_railgun tailgate_grill drum_mortar boilermaker_sledge unfinished_p_boomerang pete_bot_drone textbook_grenade bluelight_emp detour_wall`
and event is `fire` (all), plus `reload`/`equip`/`empty` where it makes sense, `charge` for tesla/whistle/railgun/sledge, and `alt_fire` for coil_nailer. Shared generic patches: `wpn_generic_reload`, `wpn_generic_equip`, `wpn_generic_empty`.
Other new patches: `ui_hover ui_confirm ui_back ui_buy ui_deny ui_ready`, `pickup_bb pickup_ammo pickup_health`, `revive_tick revive_done player_downed_sting`, `enemy_hit_hull enemy_hit_shield shield_break`, `explosion_small explosion_large`, `capture_tick capture_complete`, `boss_roar_generic`, `pa_chime`, `bell_toll`. If Weapons publishes different ids, map them in SoundRegistry rather than renaming patches.

### SfxPlayer.gd
`setup(director, registry)`, `play(id, pos, opts) -> bool`, `stop_id(id)`, `active_snapshot() -> Array`, `stats() -> Dictionary`.
Checks run in this order: min_retrigger (this also coalesces double triggers from different callers within the window), per-id cooldown, category cooldown, max_instances (steal the oldest instance of the same id if its priority is ≤ the new one, otherwise reject), then the global pool via steal-lowest-priority. Applies jitter. Picks variants from a ShuffleBag per id.

### BarkLibrary.gd / VoiceManager.gd (VOICE)
`BarkLibrary.setup(director)`, `load_dir("res://data/audio/barks")`, `pick(pool_id, speaker, tags) -> Dictionary {line_id, text, category, priority, voice}` or `{}`, `has_pool(id)`, `pool_ids()`, `pool_size(id)`.
`VoiceManager.setup(director)`, `play_voice(line_id, category, priority, ttl, text, opts:={speaker, voice, pos}) -> bool`, `update(now_ms)` (driven by the director's `_process`), `set_chatter(mode)`, `current() -> Dictionary`, `queue_snapshot() -> Array`, `stats()`.
Rules: at most 1 narrative/announcer voice plus at most 1 bark playing at once (barks are distance-culled at 40 m from the local listener; global bark cap 2). Higher priority preempts; equal priority waits. Queued lines expire after their TTL. Breathing gap 3–6 s (random) after any non-critical line. Category cooldowns, and nag-type categories grow ×1.5 on repeats. voice_chatter `off` = only priority ≥ 80 (story/announcer-critical); `rare` = bark cooldowns ×3 and the `idle`/`reaction` categories disabled; `normal`.
Duration estimate: `clamp(0.9 + chars/15.0, 1.2, 7.0)` s. Rendering: robots/announcer go through `AureliusVocoder` (Voice_PA bus); players/clerks get a short synthesized "voice blip" pattern (no fake TTS; use `audio/CharacterVoiceSynth.gd` read-only if it fits, otherwise a light formant-chirp generator in VoiceManager). Subtitles come from `director.subtitle` plus `EventBus.bark` / `EventBus.announcer_line` when those exist, and respect `Settings audio.subtitles` (the HUD decides whether to display them; the director always emits).

### Bark JSON schema (BARKS)
One file per family: `player_callouts.json`, `teammate_reactions.json`, `robot_taunts.json`, `announcer.json`, `clerks.json`, `bosses.json`, `system.json` (downed/revive/low ammo...).
```json
{ "version": 1,
  "pools": [
    { "id": "callout_enemy_spotted", "category": "callout", "priority": 40, "voice": "player",
      "speaker_cooldown_sec": 6, "pool_cooldown_sec": 10, "max_distance": 40,
      "lines": [ {"id": "callout_enemy_spotted_01", "text": "Delivery bots, {location}! They're not bringing food!", "requires": ["location"]} ] } ] }
```
`voice` is one of `player|aurelius|announcer|clerk|boss`. Category priority guide: story 100, announcer 80, downed/revive 70, boss 60, callout 40, clerk 30, taunt 25, reaction 15, idle 10. Tags `{name}` `{enemy}` `{location}` `{stop}` `{boss}`. A line whose required tag is missing is skipped by the picker.
Pool size target: ≥ 12 lines per high-frequency pool, ≥ 8 per clerk pool, ≥ 40 announcer lines overall. Original lines only. Keep the GDD tone (Purdue jokes, dry robot humor).
**Pool ids (stable; other teams call these):** see `data/audio/barks/POOL_IDS.md` (BARKS writes it; VOICE validates against it in tests).

### BusController.gd (BUS)
`setup(director)`, `apply_from_settings()`, `set_bus_linear(bus:StringName, v:float)`, `get_bus_linear(bus) -> float`, `set_bus_mute(bus, on)`, `get_setting(key, default)`.
Setting keys (`audio` section): `master music sfx voice ui ambient` (linear 0–1; defaults 1, 0.6, 0.9, 1, 0.8, 0.7), `music_enabled` (true), `mute_unfocused` (false), `subtitles` (true), `voice_chatter` ("normal").
It reads `Settings.get_value("audio", k, d)` when the Settings autoload exists, and otherwise reads `user://settings.cfg` directly with ConfigFile. It reacts to `EventBus.settings_changed(section, key, value)` (forwarding `music_enabled` → `director.set_music_enabled`, and `voice_chatter` → VoiceManager).

### MusicDirector.gd (MUSIC)
`setup(director)`, `set_state(state, force)`, `get_state()`, `set_intensity(x)`, `set_enabled(on)`, `is_enabled()`, `play_stinger(id)`, `notify_combat_activity(strength)`, `update(now_ms)`, `debug_info() -> Dictionary {state, target_state, section, key, bar, bars_in_state, enabled, playing, crossfading}`.
Composer test hook: `ProceduralComposer.bar_signature(state:StringName, bar_index:int, seed:int) -> int` (hash of all note events in that bar) and `render_bars(state, from_bar, n_bars, seed) -> PackedVector2Array`.
Requirements: state transitions are quantized to the next bar line (with a ≤ 2 s crossfade between two generator players); `off` and `enabled=false` give a 1 s fade then free the generator (zero CPU); COMBAT hysteresis is enter on activity and exit after 10 s without it; explore inserts silence gaps of 20–60 s between "songs"; no literal repeat of a bar sequence for ≥ 90 s per state; key, section and pattern change every N bars; Hail Purdue motif (public domain, 1912) only for boss/victory.

### EventRouter.gd (CORE)
Connects guarded EventBus signals: `match_state_changed` → music state (lobby→menu, intro→off, sector→explore, boss→boss, extract→explore + stinger, results→menu + victory/defeat stinger); `boss_spawned`/`boss_defeated`; `rest_stop_state_changed`; `sector_state_changed` → announcer pool + stinger; `player_downed`/`player_revived`/`player_died`/`squad_wiped` → system barks + announcer; `enemy_killed` → enemy death SFX (the single path for death sounds) + occasional reaction bark; `damage_dealt`/`player_hurt`/`weapon_fired` → `notify_combat_activity`; legacy `boss_health_changed` → boss state; `announcer_line` (emitted by others) → voice it unless we emitted it ourselves.


## Announcer ownership (review P1-1 / P1-3, 2026-12-07)

`audio/director/EventRouter.gd` is the **single announcer owner** for event announcements. Each event key is voiced at most once per window (`EVENT_WINDOW_MS`, default 6 s).

| Event key | Router source | Foreign ids coalesced into it (dropped inside the window) |
|---|---|---|
| `boss_spawn:<id>` (20 s) | `boss_spawned` (no-op while that boss is alive) | `ann_boss_engaged`, `ann_final_exam`, `announcer_07`, `announcer_13` |
| `boss_down:<id>` (20 s) | `boss_defeated` | `ann_boss_defeated` |
| `extraction` (20 s) | match_state `extract` | `ann_extract_1/2`, `extract_inbound` |
| `rest_stop_open` (12 s) | none (arrival bark only) | `ann_stop_captured_1/2`, `reststop_captured`, `reststop_recaptured` |
| `hunger_raid:<stop>` (12 s) | rest_stop_state `raided` | `reststop_raid` |
| `sector_won:<id>` / `sector_lost:<id>` (10 s) | sector_state | `ann_sector_reclaimed`, `ann_sector_liberated`, `ann_sector_lost` |
| `match_start`, `victory`, `squad_wiped`, `player_down:<peer>`, `all_revived` | match/player signals | `ann_match_start_1/2`, `ann_campus_closed`, `ann_victory`, `ann_squad_wipe`, `ann_student_fallen`, `ann_all_revived` |

How foreign lines are handled:
- They arrive two ways: through `EventBus.announcer_line`, or as direct `AudioDirector.announce()` calls without `opts.from_router`, which are checked by `EventRouter.filter_external_announce`.
- Unknown line ids only dedupe against themselves.

VoiceManager backstop:
- The announcer category keeps a 2.5 s minimum gap between starts. A request inside the gap is queued, not rejected.
- An announcer line whose text or event key is already queued, or was played in the last 6 s, is dropped.
- `stop_all()` resets both.

Boss music:
- EventRouter calls `AudioDirector.set_boss_theme(boss_id)` before `set_music_state(boss)`, and `set_boss_theme("")` when the boss dies.
- A `boss_health_changed` or `boss_spawned` for a boss that died less than 30 s ago is ignored.

Rest-stop music follows only the local listener:
- It starts within 25 m of the stop. Stops are found via group `rest_stop`, `stop_id` and `get_safe_center()`.
- It ends past 35 m.

Local gunfire:
- `play_weapon` treats a shot as local when any of these holds:
  - `opts.local` or `opts.is_local` is set;
  - `opts.shooter` is the local player;
  - the position is null;
  - the shot is within 2 m of the listener.
- Local shots get priority ≥ 85 and are exempt from the SFX rate governor.
- Remote weapon shots get a rate budget that shrinks with distance, down to −50% at max_distance.

Requests to the gameplay teams: `docs/pve/requests/audio_to_{match,enemies,reststops,extraction}_announcer_single_owner.md`.
