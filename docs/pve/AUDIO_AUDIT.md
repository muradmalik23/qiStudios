AUDIO RESEARCH REPORT — qiStudios (Protocol: Boilermaker). Short version: music is one procedural autoload sequencer with a ~3.9 s loop. It starts at boot and the code never stops it. There is no volume, mute or settings code anywhere. The repeats come from signals that re-emit every frame, a single fixed audio clip per context, round-robin pools of 4-5 lines, exactly one baked variant per SFX, and sounds triggered twice for one event.

========== 1. MUSIC ==========
- There is only one music source: procedural `audio/SynthwaveSequencer.gd`. It is added as a child of the AudioSynthesizer autoload at autoload/AudioSynthesizer.gd:112-116. Its `_ready()` calls `start()` with no conditions (SynthwaveSequencer.gd:112-116). Because it lives in an autoload, it is already playing when the TitleScreen opens (main scene, project.godot:14). It plays forever and only stops in `_exit_tree` (AudioSynthesizer.gd:151-152, SynthwaveSequencer.gd:119-121). It uses an AudioStreamGenerator with a 0.2 s buffer and pushes frames every `_process` (SynthwaveSequencer.gd:126-137, 387-397).
- Loop: 122 BPM, 32 sixteenth-note steps = 2 bars ≈ **3.93 s** (constants at lines 15-17, patterns at 21-47). Under it is a constant 5-voice D-Phrygian pad drone, plus a 4-note bell motif every 8 steps. The key and pattern never change.
- Only variation: layers controlled by heat stars (layer gains 437-452):
  - 0★: pad/bass/bell
  - 1-2★: adds arp/kick/snare
  - 3-5★: adds lead/hats
  - Driving at ≥18 m/s forces ≥2★ (430-434). The boss level is raised through boss_health_changed (AudioSynthesizer.gd:878-892).
- No AudioStreamPlayer and no autoplay in any .tscn. Every .import has `loop=false` (e.g. assets/audio/advisor/*.ogg.import:15). Baked SFX WAVs are LOOP_DISABLED (SFXPatches.gd:265).
- Volume control: **none**. Grep finds no set_bus_volume_db/set_bus_mute calls except ducking (AudioSynthesizer.gd:585). There is no audio UI in ui/*.gd and no audio settings in SaveManager or GameState.
- Bus layout (default_bus_layout.tres):
  - Master: compressor + limiter (107-110)
  - SFX_World: reverb + EQ (111-120)
  - Vehicles: lowshelf + distortion (121-130)
  - Music_Synthwave: -3 dB, two sidechain compressors keyed to Voice_Aurelius and Voice_Advisor (131-140; subresources 49-61)
  - Voice_Aurelius: chorus/delay/bandpass (141-152)
  - Voice_Advisor: +1 dB (153-162)
  - There is no UI, Ambient or Music-parent bus.
- Ducking is applied twice: a programmatic -6 dB on bus 3 (AudioSynthesizer.gd:556-589, duck keys 23-28) on top of the sidechain compressors. The music pumps hard every time anyone talks.

========== 2. WHY VOICE/SFX REPEAT ==========
A. Professor Witt cues
- 13 cues in assets/audio/advisor/witt_lines_manifest.json. 8 are story one-shots (cooldown 0, priority 10). Repeatable list is at ProfessorWittAdvisor.gd:70-76; the schema default cooldown is 15 s (core/Schemas.gd:825,851). Repeatables:
  - heat_high: 10.2 s clip, cooldown 30 s
  - low_hp: 8.9 s, cooldown 45 s
  - grass_violation: 8.7 s, cooldown 20 s
  - freeroam_welcome: 10.9 s, cooldown 0
  - landmark_tip: 12.4 s, cooldown 10 s
- **heat_high**: `GameState.set_heat_score` emits heat_level_changed on EVERY call, even when the star count hasn't changed (GameState.gd:256-263).
  - CampusDirector calls it every frame from heat decay (CampusDirector.gd:1129-1132, ~1000+) and panopticon heat (1109-1120).
  - So the signal fires every frame into Witt `_on_heat_level_changed` (ProfessorWittAdvisor.gd:2317-2321). That replays the 10 s clip the moment the 30 s cooldown expires, as long as heat is ≥4★. Result: Witt talks about a third of the time.
  - (AudioSynthesizer only plays sfx_heat_escalate when heat increases, 787-795 — that part is fine.)
- **low_hp**: player_health_changed is emitted from GameState.gd:174,199,217 and PlayerController.gd:1669,1707. Witt's handler (2324-2328) replays the cue every 45 s while HP is below 30%. It is level-triggered, not edge-triggered.
- **Grass**: CampusDirector checks every frame while you drive on the Memorial Mall grass (1122-1127). `_trigger_grass_infraction` runs every 15 s (constant at line 49; code 758-767). Each time it:
  - emits an aurelius_broadcast (VO_PA_AUR_12), which makes AudioSynthesizer play a chime plus about 7 s of vocoder (650-660, 297-307);
  - AND triggers the Witt grass cue (2339-2349, cooldown 20 s).
  - The two voices talk over each other. Separately, the curse broadcast has a 12 s cooldown (line 50, 812-816).
- **K-consult / Ask console**:
  - Entry points: `consult_advisor` 1122-1187 (PlayerController.gd:363-364, 1051-1056; HUDController 511,545,554,1294) and `ask_witt_question` 1204-1293 (AskWittConsoleModal.gd:762).
  - The subtitle text is varied, with a tabu ring of 36 (WittGenerativeDialogue.gd:21, 3305-3388).
  - The AUDIO, however, is one fixed stem picked from context by `_infer_live_topic_and_domain` (~2754+): boss→STEM_BOSS, cube/laser/gate/cryo/rail stems, or a level intro via _LEVEL_STEM_MAP (178-191).
  - So **every press in the same context replays the same ~10 s clip**, and it usually doesn't match the subtitle.
  - Roast and encourage stems are strict round-robin over 4 each (3293-3302; cycles 104-117).
  - Manual consult has no cooldown. Each press stops and restarts the voice (1172, 1262).
- **freeroam_welcome**: cooldown 0, replayed on every freeroam edge and every ending_triggered (2225-2235, 2355-2359). The only protection is a 5 s dedup (FREEROAM_DEDUP_SEC, line 348).
- In-person advice pools are round-robin by index (2190-2218). Queue MAX_QUEUE_SIZE = 8 (346), with no expiry for stale lines.
- Players: AudioSynthesizer._advisor_player is a single player (124-128, 313-348); Witt has a fallback player (2028-2037, 2066-2096). Only one Witt line plays at a time, but AURELIUS vocoder and PA lines are not coordinated with it.

B. PA / radio
- Sable radio: 5 lines, round-robin (AudioSynthesizer.gd:31-37, 548-553).
- PA lines are duplicated in three places: PA_BROADCAST_LINES has 20 (AudioSynthesizer.gd:39-60); CampusDirector has its own 20 (64-84); there is also MissionManager.broadcast_pa (1854-1891).
- Missions M04/M05/M06 call `_broadcast_pa` (M04:990-1094, M05:1084,1113, M06:980-1157), sometimes 2-3 back to back (M06:1155-1157, M04:1036-1037).

C. SFX (all procedural)
- audio/SFXPatches.gd has 30 patches: 13 CORE (14-28) and 17 CAMPUS_HUD (31-49), each 0.08-1.15 s long (171-202).
- Each patch is baked ONCE with a deterministic hash seed (bake_all_wavs 248-253, seed 297-298, cache 235-245). So every sound has **exactly one variant**.
- About 100+ aliases (51-169) map many ids onto the same few patches. Verified examples:
  - sfx_player_jump/slide/mantle → "footstep" (161-163)
  - sfx_explosion → thermite_blast (80); sfx_cowcatcher_ram and sfx_vehicle_disabled also → thermite_blast
  - sfx_weapon_reload → sfx_weapon_switch (157)
  - sfx_plasma_bolt → zucrow_carbine (67)
  - sfx_vehicle_horn → train_horn
  - Unknown ids fall back to a single `__fallback__` pulse.
- Pitch is randomized only on weapon_fired (±3%, AudioSynthesizer.gd:644-647, 758-763). Everything else plays at pitch 1.0.
- audio/SynthVoicePool.gd: MAX_VOICES 32 (8 2D + 24 3D). When full it steals the lowest-priority, then quietest, then oldest voice (10-15, 254-294). There is no per-sound instance limit and no minimum retrigger interval, so the same sound stacks.
- **Sounds triggered twice or three times for one event** (one call from the gameplay script AND one from the AudioSynthesizer signal handler):
  - Weapon fire: WeaponRig.gd:1037 emits weapon_fired, which makes AudioSynthesizer:758 play a shot, AND WeaponRig.gd:1039 plays spec.sfx_patch_id. Coil gun: 694 emit + 696 play. **Confirmed: every shot plays 2 sounds.**
  - Weapon switch: PlayerController.gd:1109/1143 + WeaponRig.gd:547/734 + AudioSynthesizer._on_weapon_switched 833-834 → up to 3 copies.
  - Player damage: PlayerController.gd:1674 + _on_player_damaged 829-830.
  - Hack visor: CyberDeckAbility.gd:235 + _on_hack_mode_toggled 782-784.
  - Audio log: BrightspaceAudioLog.gd:335 + _on_audio_log_collected 874-875.
  - Enemy death: EnemyBase.gd:1541-1543 + _on_enemy_eliminated 802-808.
- Other spam sources:
  - HackableTerminal: ~40 hack_error/hack_execute calls (434-1188)
  - CyberDeckAbility hack_error ×15 (399-497)
  - KnoyGarageBay (309-540)
  - Minigame ui_click (MinigameModalBase.gd:418-425)
  - HeavyQuadMech footsteps (425, 516)
  - PeteOmegaBoss stomps/curse (755-2122)
  - PanopticonEyeController (669, 697)
  - WeatherTimeController.gd:1089
  - CutsceneDirector CharacterVoiceSynth + sfx (2133-2235)
  - Not inspected in detail: TrafficManager (34 audio hits) and EngineAudioNode3D (procedural engine loops; profiles locomotive_v8, pursuit_ev, utility_twin, scooter_ev, skid at AudioSynthesizer.gd:440-451).
- PlayerController has no explicit walk footstep calls; only jump/slide/mantle/switch/damage (462, 507, 754, 1109, 1143, 1674).

========== 3. ASSET INVENTORY (git ls-files) ==========
55 audio files, all .ogg:
- assets/audio/advisor: 13 (Witt cues)
- assets/audio/witt_campaign: 42
  - 8 cutscene VO (cs01, 03, 06, 08, 09, 11, 12a, 12b)
  - 12 level intros (l01-l12)
  - 22 stems: 8 mechanic (cube, laser, gate, cryo, rail, hack, stealth, boss), 6 lore, 4 roast, 4 encourage

**0 music files, 0 SFX files, 0 enemy barks.** tools/witt_work/raw_campaign_wav and the venv files are not game assets.

Procedural sources:
- 1 music sequencer
- 30 SFX patches (×1 variant each)
- AURELIUS vocoder
- CharacterVoiceSynth
- EngineAudioNode3D (5 profiles)

========== 4. RECOMMENDED AudioDirector (new PvE game) ==========
Autoload `AudioDirector`. Gameplay code should only emit EventBus signals or make one call to the director. No other script plays sounds directly — that removes the double triggers.

**Buses** (new default_bus_layout.tres):
- Master: limiter
- Music: one sidechain compressor keyed from Voice; delete the programmatic duck so ducking happens once
- SFX, with children:
  - SFX_World (reverb)
  - Weapons
  - Vehicles
- Voice, with children:
  - Voice_Advisor
  - Voice_PA (vocoder FX)
  - Voice_Barks
- UI: dry, no reverb
- Ambient: wind/campus beds
- Look buses up by name with AudioServer.get_bus_index — never by hard-coded index (the current code uses bus 3).

**Settings**:
- Store in `user://settings.cfg` (ConfigFile), section [audio]:
  - master/music/sfx/voice/ui/ambient = linear 0-1 (defaults 1, 0.6, 0.9, 1, 0.8, 0.7)
  - per-bus mute
  - music_enabled (bool)
  - voice_chatter = off | rare | normal
  - subtitles (bool)
- Apply with `AudioServer.set_bus_volume_db(idx, linear_to_db(v))` and `set_bus_mute`.
- Load in the director's `_ready` before any sound plays. Emit `settings_changed`.
- Add an options panel with sliders and toggles, reachable from the title screen and the pause menu.
- Optional: a dedicated hotkey to mute music.

**API**:
- `play_sfx(id: StringName, pos = null, opts := {})` — opts: volume_db, pitch, priority
- `play_ui(id)`
- `play_voice(line_id, category, priority, ttl := 4.0) -> bool`
- `set_music_state(state, force := false)`, `set_music_enabled(on)`, `play_stinger(id)`
- Sound registry (a Resource per id):
  - `variants: Array[AudioStream]`, selected by a ShuffleBag
  - `cooldown_sec` (per id) and `category_cooldown`
  - `max_instances` (e.g. 3)
  - `min_retrigger_ms` (~50-80)
  - `pitch_jitter` ±4-6%, `vol_jitter` ±1.5 dB
  - bus
- For procedural SFX, bake 4-6 variants with different seeds instead of one.

**ShuffleBag**:
- Fill with all variant indices and shuffle (Fisher-Yates). Pop one per play.
- When the bag is empty, refill and reshuffle. If the first new item equals the last one played, swap it to another position.
- Optionally keep a history of the last N (N = min(3, size-1)).
- Use it for barks, advisor nag lines, PA lines and music tracks.

**Voice rules**:
- At most 1 narrative/advisor voice at a time, plus at most 1 bark (barks are distance-culled; global bark limit 2).
- Priority: story > combat-critical > advisor tip > bark > chatter. Higher priority preempts lower; equal priority waits in the queue.
- Queued lines expire after their TTL instead of playing late.
- Keep a global "breathing gap" of 3-6 s after any voice line ends.
- Category cooldowns: nag/tip 90-180 s, growing ×1.5 each time it repeats with no change in player state; barks 8-20 s per enemy type.
- Trigger conditions only on transitions, with hysteresis. Example: low_hp fires when HP crosses below 30% and re-arms only after HP goes back above 50%.
- Fix the source too: emit heat/star signals only when the value actually changes.
- Manual "ask advisor": 2-3 s cooldown, and pick audio that matches the text (or play text only plus a short generic "hmm" grunt chosen from a shuffle bag).
- voice_chatter=off suppresses everything below story priority.

**Music state machine**:
- States: OFF, MENU, EXPLORE, COMBAT, BOSS, REST_STOP, plus STINGER as a one-shot overlay.
- Two AudioStreamPlayers on the Music bus (or AudioStreamInteractive in Godot 4.3+) to crossfade 1.5-2 s on bar boundaries.
- Each state has a playlist chosen by ShuffleBag, using tracks of 1.5-3 min instead of a 4 s loop. EXPLORE inserts 20-60 s silence gaps between tracks.
- COMBAT is entered when an enemy aggros and left after 8-10 s with no aggro (hysteresis). BOSS is driven by the boss spawned/died signals. REST_STOP uses a calm loop at low volume.
- An intensity parameter (0-1) controls layer gains within a state. Stingers play on wave clear and level up.
- Nothing autostarts in `_ready`: the director starts music only after settings load and only if music_enabled. `set_music_enabled(false)` fades out over 1 s, frees the generator and saves the setting.
- If you keep the procedural sequencer: add several patterns/keys per state, give the API start/stop/fade, and never call start() from its own `_ready`.

**Debug**: a debug overlay listing active voices per id and a "last 20 sounds" log, so spam is easy to spot.
