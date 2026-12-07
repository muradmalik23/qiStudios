# AUDIO team report: BOILER DOWN (pve-lan)

Date: 2026-12-07. Nothing has been committed. Every result below comes from real headless runs of Godot 4.6.3 with `--audio-driver Dummy`. **Nobody has listened to any of this by ear yet** (see Known gaps).

## The user's two complaints

| Complaint | Root cause (docs/pve/AUDIO_AUDIT.md) | Status |
|---|---|---|
| "Music is always on with no way to change it" | `SynthwaveSequencer._ready` autostarted a 3.9 s loop | **Fixed.** Nothing autostarts. MusicDirector is a state machine (off/menu/explore/combat/boss/rest_stop) that respects `music_enabled`. The setting is read at boot, works both ways at runtime, mutes the Music bus as well, and stays in effect across scenes, boss fights, stingers and the Hail Purdue cue. Menu music plays only in front-end scenes. The adversarial reviewer confirmed all of this. |
| "Audio files replay a ton" | One baked variant per SFX, a per-frame heat signal, small round-robin pools, double/triple triggers | **Fixed on our side.** SFX: 184 patches, each with 4–6 seeded variants, played from shuffle bags with cooldowns, max instances, minimum retrigger, pitch/volume jitter and a 40 starts/s budget. Voice: 164 bark pools / 1,829 lines, with a priority/TTL queue, a breathing gap, category cooldowns, and announcer dedupe plus a 2.5 s cooldown. Music: procedural, at least 90 s before any literal repeat. **Remaining:** a few duplicate emits in other teams' code. Our dedupe hides them, but the owners should still remove them (see requests). |

## What was built
- **autoload/AudioDirector.gd**: the facade implementing the ARCHITECTURE §5 API. It adds the aliases other teams call: `play_3d`, `play_at`, `play_sfx_3d`, `play_sfx_id`, `has_pool`, `play_voice_stream`, `stop_voice_streams`, `set_boss_theme`, and music-state aliases (calm/extract/victory/defeat). F10 or `--audio_debug` opens a debug overlay listing active voices.
- **audio/director/**:
  - SoundRegistry: variants, shuffle bags and an async bake queue. The main thread never bakes; the first play of an uncached patch takes 0.1–0.35 ms.
  - SfxPlayer: limits, rate budget, and priority for local gunfire.
  - ShuffleBag.
  - EventRouter: the single owner of EventBus → audio. It drives the music state, the Carillon boss theme, and rest-stop music, which follows the local player's proximity.
  - VoiceManager and BarkLibrary.
  - VoicePresets: civilian voices civ_a/b/c.
  - BusController.
  - AmbientBeds.
  - AudioDebugOverlay.
- **audio/TrafficAudio.gd**: seamless engine loops for each vehicle type, CityBus kneel/doors, a crowd murmur bed and panic grunts. Before this, traffic made no sound.
- **default_bus_layout.tres**:
  - Master: compressor plus a limiter at -0.3 dB.
  - Music, with a single sidechain duck keyed to Voice.
  - SFX, split into World, Weapons and Vehicles.
  - Voice, split into Advisor, PA and Barks.
  - UI and Ambient.
- **AudioSynthesizer**: now only a backend. No autostart, no ducking; legacy methods forward to AudioDirector.
- **Music** (audio/music/): MusicDirector, ProceduralComposer, MusicDeck, MusicSynth, StyleBank, MusicTheory and Stingers. Crossfades land on bar boundaries, there are several sections and keys per state, and explore includes silence gaps.
- **hail_purdue_real**: an original synthesized arrangement for the Carillon finale (42 s; solo carillon, then the full synthwave band) in `audio/music/HailPurdueArrangement.gd`. The 1912 melody is public domain.
- **Barks** (data/audio/barks/*.json): all 143 GDD §9 lines, plus clerk, robot, boss, civilian (20 lines per pool, Purdue-flavoured) and announcer pools. Pool ids are listed in `POOL_IDS.md`.
- **Exit crash (P0)**: fixed. AudioStreamGeneratorPlayback kept a raw pointer to a generator that had already been freed. Generators are now parked for 500 ms, and `MusicDirector.shutdown()` drains them. The Hail Purdue render thread can be cancelled and is joined at exit.

## How it was verified
Run `tests/pve/audio/run_all.ps1`. Final run: 2026-12-07 08:33. **24 tests, 0 failed.** The log is at `build/logs/audio/run_all.log`.

| Test | Pass | Notes |
|---|---|---|
| core_shufflebag | 117 | No back-to-back repeat across 1,000 picks |
| core_cooldown | 37 | Cooldowns and minimum retrigger respected |
| core_api | 45 | |
| match_sim_10min | 30 | 5 players at 20 Hz. Voice peaked at 8/min (exactly the cap). SFX peaked at 36/s (cap 40). No line repeated in pools of 12 or more. max_instances held. music_enabled=false gives silence. Settings volumes reach the buses. |
| announcer_dedupe | 28 | boss_spawned ×3 plus a Match announce → 1 line. The local shot survives a flood of remote gunfire. |
| bus_layout / bus_settings / bus_ambient / bus_mount | 159 / 47 / 76 / 17 | |
| music_states / music_variety / music_perf | 30 / 56 / 5 | ≥ 90 s before repeat. Realtime factor 0.055. |
| hail_purdue | 25 | |
| exit_midrender | 5 | |
| sfx_variants / integration_prewarm | 37 / 23 | |
| synth_no_autostart / synth_forwarding | 22 / 65 | |
| voice_bag / voice_queue / voice_render / voice_pools_valid / voice_presets | 1630 / 768 / 30 / 12248 / 196 | |
| traffic_audio | 162 | |

- **Exit soak** (`build/logs/audio/exit_soak.ps1`, 50 runs per case):

  | Case | Before | After |
  |---|---|---|
  | Rest Stops repro | 5 crashes | 0 |
  | Real game (`--offline --skip_intro --quit_after=25`) | 6 crashes | 0, three times |
  | Quit during the Hail Purdue render | not measured | 0 |

- **parse_all** (`build/logs/audio/parse_all.ps1`): every audio script passes `--check-only`.
- **Adversarial review** (`build/logs/audio/review.md`): no P0s. All six P1s have been fixed and are covered by test_announcer_dedupe.

## Preview audio (to listen to)
- SFX: `build/logs/audio/sfx_preview/`
- Music for each state: `build/logs/audio/music_preview/`
- Hail Purdue: `build/logs/audio/music_preview/hail_purdue_real.wav`

## Known gaps (honest)
1. **No listening pass.** Every check is numeric and run under the Dummy driver. Someone needs to listen to the previews in-game.
2. **The Hail Purdue melody is unverified.** Confidence is LOW–MEDIUM. Lines 1–2 and the cadence come from memory; lines 3–7 are a reconstruction fitted to the lyrics. The notes are kept in the `MELODY`/`CHORDS` tables at the top of HailPurdueArrangement.gd so someone who knows the song can correct them by ear.
3. **CPU:** boss music costs about 14–15% of one core, combat 11–12%. When the music pump falls behind it can take up to about 9 ms of a frame.
4. **Silent first shot:** the first play of a patch that hasn't been prewarmed is silent (a placeholder while it bakes asynchronously). Prewarm plays hot ids first, finishing them in about 5.5 s and everything in about 15.6 s.
5. **Real-device-only fixes:** the generator-teardown fix in AureliusVocoder, EngineAudioNode3D and SynthwaveSequencer only runs with a real audio device. It can't be exercised headless.
6. **Other teams still need to act** (all in docs/pve/requests/audio_to_*):
   - Remove duplicate announcer/boss emits: Match, Enemies, RestStops, Extraction.
   - Hack sounds play twice: HackableTerminal and DestructibleProp `hack_executed`, and EMP in ProjectileManager.
   - Remote footsteps need a hook in PlayerAvatar (Combat).
   - Optionally, add `sfx_vehicle_enter`/`exit` calls (Life).
   - Some sounds stay silent until their owner adds a direct call; see audio_double_triggers.md.
7. **Not implemented:** optional ambience ducking during voice streams. hail_purdue_real is a one-shot and does not loop through extraction.
8. **Timing flakiness:** test_music_perf once failed a CPU-timing threshold while other heavy jobs were running in parallel. It passed on re-run.

## Follow-up: prewarm at match load (2026-12-07 09:28)
- `AudioDirector.start_match_prewarm` runs once per session when the lobby or intro starts, or on the first non-frontend scene. It queues 170 combat-critical patches (284 ids) to bake ahead of everything else, on 2–4 bake threads. If combat or boss starts with patches still unbaked, `ensure_critical_urgent()` moves them to the front of the queue.
- **Load time added: about 0 ms.** Match load does not wait for the bake; it only costs 4–5 ms of main-thread time once, and the baking overlaps the lobby and intro.
- **Time to bake all critical patches:** 14.9 s with 4 threads (31.2 s with 2). In the sim it finished 16 s in, and combat started at 40 s.
- **Silent first plays:** none for critical sounds in combat during the first 60 s of the sim. ui_hover can still play silent once at the very start of the lobby. If the lobby and intro together last less than about 15 s, some first plays will be partial or silent, but they won't stall the game.
- **Bug fixed along the way:** a sound sharing a patch with another sound that needs fewer variants was never fully baked (enemy_hit_hull).
- **Frame times while baking:** the worst headless frames were 26–36 ms, probably threads competing for the CPU. This has not been measured on real hardware.
- **Tests:** run_all now runs 25 tests with 0 failures. The new test is test_match_load_prewarm (23 checks), and test_match_sim_10min is up to 33 checks.

## Follow-up: cutscene back-off for bake workers (2026-12-07 10:33)
- **Back-off:** while a cutscene or the intro is playing, concurrent bakes are capped at min(2, max(1, cores-4)). The full count returns in the lobby, in menus and after the intro. Cutscene state is detected from the CutsceneDirector `cinematic_playing` group and from `match_state_changed == intro`.
- **Low priority:** bake workers now default to dedicated `Thread.PRIORITY_LOW` threads; `--audio_bake_backend=pool` switches back to the pool. During the cutscene, the worst frame was 18–22 ms with low-priority threads against 23–35 ms with the pool.
- **Measured over a 20 s headless cutscene with music off:**
  - p99 frame time 16.5 ms. The worst single frame ranged from 19.4 to 31.2 ms across runs.
  - The idle baseline's own worst frame is already 16.5–20.5 ms because of OS noise on this host.
  - AudioDirector itself never took more than 1.4 ms per frame.
- **Test:** test_cine_backoff asserts p99 < 20 ms, plus a sanity cap of worst < 40 ms.
- **Bake time:** finishing all critical patches now takes 26 s when a 20 s intro sits in the middle, against 15 s without a cutscene. Anything still unbaked when combat starts is queued urgently.
- **"Worst frame < 20 ms" does not hold strictly with music on.** The cause is MusicDirector.update, which runs on the main thread at 8.5–12 ms per frame during the intro. Two wall-clock frames of about 80–90 ms showed up even with no bakes running. Moving music rendering off the main thread is the next fix; it is not done yet.
- **Tests:** run_all passes 26 of 26.

## Requests
Every `*_to_audio_*` file in docs/pve/requests/ has an appended STATUS line (14 or more).
