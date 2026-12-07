# Audio: double/triple triggers and legacy audio call sites

Owner: Audio (SYNTH sub-worker). Generated 2026-12-07 from a re-grep of the **current** tree (`AudioSynthesizer`, `play_sfx`, `play_sfx_3d`, `_audio_synth()`, `AudioStreamPlayer*.new`, and emitters of the EventBus signals AudioSynthesizer still listens to). Line numbers are as of that grep; files are being edited concurrently, so search for the quoted code if a line has moved.
Raw grep: `build/logs/audio/synth_grep_v2.txt`; contexts: `build/logs/audio/synth_show2.txt`, `synth_show3.txt`.

## 0. The rule (one path per sound)

1. **Gameplay calls AudioDirector once**, at the place where the thing happens:
   ```gdscript
   var ad := get_node_or_null(^"/root/AudioDirector")
   if ad: ad.play_sfx(&"id", world_pos_or_null)          # opts: {"volume_db": v, "pitch": p, "priority": 0..100, "max_distance": m}
   if ad: ad.play_weapon(weapon_id, &"fire", muzzle_pos)  # weapons: fire|alt_fire|charge|reload|equip|empty|impact
   if ad: ad.play_ui(&"ui_click")                        # 2D UI
   ```
2. **AudioDirector's EventRouter** plays only the events nobody plays directly. It plays enemy death SFX from `enemy_killed` (the single path; `enemy_eliminated` is de-duplicated against it). It does **not** play anything for `weapon_fired`, `player_damaged`, `player_hurt` or `damage_dealt`; those only drive music combat intensity.
3. The director's per-id `min_retrigger` (~60 ms) catches any doubles that are left. It is a safety net, not a design.
4. **AudioSynthesizer is now a legacy backend.** Its old methods (`play_sfx`, `play_sfx_3d`, `trigger_train_horn`, `set_music_intensity`, `play_aurelius_broadcast`, `play_pa_broadcast`) forward to AudioDirector exactly once. New code must not call it.
   - It **no longer** listens to `weapon_fired`, `weapon_switched`, `player_damaged`, `hack_mode_toggled`, `audio_log_collected`, `enemy_eliminated`, `heat_level_changed`, `boss_health_changed`, `advisor_message` or `radio_tuned`.
   - It still listens to only these (each is a single path today; see §2):
     - `aurelius_broadcast`: voices PA speakers as AudioDirector `play_voice(..., &"announcer", ...)`. Other speakers get a radio cue.
     - `emp_detonated`
     - `hack_executed`
     - `quickhack_selected`
     - `vehicle_entered` / `vehicle_exited`
     - `advisor_dismissed`

> **WARNING: these are silent right now.** Several sites use the old *emit-else-play* pattern: `if bus: bus.emit_signal(&"weapon_fired", ...) else: play_sfx(...)`. They relied on AudioSynthesizer's signal handlers, and those handlers are removed. Until the owning team applies the fix below:
> - **player gunfire** (WeaponRig 694-696, 1035-1039; railgun ProjectileManager 495-496)
> - **weapon switch** (WeaponRig 546-547)
> - **hack-visor toggle** (CyberDeckAbility 231-235)
> - **player hurt** (PlayerController 1883 emits `player_damaged` and has no direct hurt sound)
>
> This is intentional: the alternative was double-firing as soon as Weapons/Combat follow `audio_to_weapons_sound_api.md`.

## 1. Table

Fix kinds:
- **D** = delete; the director or another single path already covers it.
- **R** = replace with a direct AudioDirector call.
- **A** = add the missing direct call (the site is silent now).
- **OK** = already correct, listed for completeness.

| file:line | what | owner team | exact fix |
|---|---|---|---|
| entities/player/WeaponRig.gd:1035-1039 | `weapon_fired` emit, `else _play_sfx_3d(spec.sfx_patch_id)` → **silent** now | Weapons | **A**: keep the emit; add an unconditional `ad.play_weapon(_active_weapon_id, &"fire", muzzle_pos)` before it; delete the `else` branch |
| entities/player/WeaponRig.gd:692-696 | coil alt-fire: `weapon_fired` emit, `else sfx_coil_arc_pin` → **silent** | Weapons | **A**: unconditional `ad.play_weapon(_active_weapon_id, &"alt_fire", muzzle_pos)`; delete `else` |
| entities/player/WeaponRig.gd:546-547 | switch: `if _event_bus()==null: sfx_weapon_switch` → **silent** | Weapons | **A**: unconditional `ad.play_weapon(_active_weapon_id, &"equip")`. GameState.gd:489 also emits `weapon_switched`, but nobody plays from it, so there is no double |
| entities/player/WeaponRig.gd:734 | grenade-mode toggle reuses `sfx_weapon_switch` | Weapons | **R**: `ad.play_weapon(_active_weapon_id, &"equip")` or `ad.play_ui(&"ui_click")` |
| entities/player/WeaponRig.gd:413, 612, 743, 996 | dry fire via AudioSynthesizer | Weapons | **R**: `ad.play_weapon(_active_weapon_id, &"empty")` |
| entities/player/WeaponRig.gd:421 | railgun charge | Weapons | **R**: `ad.play_weapon(&"lorentz_railgun", &"charge")` |
| entities/player/WeaponRig.gd:719 | reload | Weapons | **R**: `ad.play_weapon(_active_weapon_id, &"reload")` |
| entities/player/WeaponRig.gd:758, 821 | grenade throw / thermite | Weapons | **R**: `ad.play_sfx(&"sfx_grenade_throw", origin)` / `ad.play_sfx(&"sfx_grenade_thermite", safe_pos)` |
| entities/player/WeaponRig.gd:800-804 | `emp_detonated` emit, `else sfx_emp_blast` | Weapons | **OK as is**: AudioSynthesizer's `emp_detonated` handler is the single path (it forwards `play_sfx(&"emp_blast", pos)`). **Do not add a direct play here**; if you do, delete the `emp_detonated` sound in AudioSynthesizer first (ask Audio) |
| entities/player/WeaponRig.gd:237-256 | `_audio_synth()` / `_play_sfx_2d` / `_play_sfx_3d` helpers | Weapons | **R**: retarget the helpers to `/root/AudioDirector` (snippet in the weapons request file) |
| entities/projectiles/ProjectileManager.gd:495-496 | railgun: `if not is_player or bus==null: sfx_lorentz_railgun` → **silent for the player** | Weapons | **A**: make it unconditional `ad.play_weapon(&"lorentz_railgun", &"fire", origin)`, but only if WeaponRig does NOT also play `fire` for the railgun. Pick one place (recommended: WeaponRig plays the player shot, ProjectileManager keeps only `not is_player`) |
| entities/projectiles/ProjectileManager.gd:631-635 | `emp_detonated` emit-else-play | Weapons | **OK as is** (same as WeaponRig 800-804) |
| entities/projectiles/ProjectileManager.gd:670, 1215 | `sfx_explosion` | Weapons | **R**: `ad.play_sfx(&"sfx_explosion", pos, {"volume_db": v})` |
| entities/projectiles/ProjectileManager.gd:2264, 2269-2271 | impacts use `sfx_weapon_switch`/`sfx_ui_click` as hit sounds | Weapons | **R**: crit `ad.play_sfx(&"weakpoint_crit", pos)`; body `ad.play_weapon(weapon_id, &"impact", pos)` or `ad.play_sfx(&"enemy_hit_hull", pos)`; world `ad.play_sfx(&"impact", pos)`. Drop the 40/45 ms throttles (the director's retrigger does that) |
| entities/projectiles/ProjectileManager.gd:2241-2255 | `_audio_synth()` helper | Weapons | **R**: retarget to AudioDirector |
| entities/player/CyberDeckAbility.gd:231-235 | `hack_mode_toggled` emit, `else visor on/off` → **silent** | Weapons | **A**: unconditional `ad.play_sfx(&"sfx_hack_visor_on" if _visor_active else &"sfx_hack_visor_off")`; delete `else` |
| entities/player/CyberDeckAbility.gd:514-524 | `hack_executed` emit, `else` 3D hack sfx | Weapons | **OK as is**: AudioSynthesizer's `hack_executed` handler is the single path. Do not add a direct play |
| entities/player/CyberDeckAbility.gd:399-497 | 14× `sfx_hack_error` via AudioSynthesizer | Weapons | **R**: `ad.play_ui(&"hack_error")` (the director coalesces spam) |
| entities/player/CyberDeckAbility.gd:166-185 | `_audio_synth()` helpers | Weapons | **R**: retarget to AudioDirector |
| entities/player/PlayerController.gd:1883 | emits `player_damaged`; no hurt sound anywhere → **silent** | Combat & Life | **A**: next to the emit: `_play_sfx(&"sfx_player_damaged_emp" if is_emp else &"sfx_player_damaged")` (your `_play_sfx` already uses AudioDirector). 2D for the local player; remote players: `at_self=true` |
| entities/player/PlayerController.gd:2184, 2219 | carry pickup / punt reuse `sfx_weapon_switch` | Combat & Life | **R**: `_play_sfx(&"pickup")` / `_play_sfx(&"impact", true)` (registry ids that exist today; `sfx_weapon_switch` currently sounds like a gun) |
| entities/player/PlayerController.gd:191-193, 1058, 1102, 1351, 1436-1444 | revive/slide/jump/mantle/downed/died via `_play_sfx` → AudioDirector | Combat & Life | **OK**. Check that nobody else plays downed/died: EventRouter voices `player_downed`/`player_died` as **barks/announcer**, not SFX, so no double |
| entities/enemies/EnemyBase.gd:1956 | `_present_death` plays `enemy_death`/`boss_death`, **and** EventRouter plays death SFX from `enemy_killed` (emitted at 1936) → **double** | Enemies & Bosses | **D**: delete line 1956. Keep 1955 (`weakpoint_crit` on weakpoint kills; EventRouter doesn't play it). Clients: EventRouter only fires where `enemy_killed` is emitted; if clients never receive `enemy_killed`, keep 1956 **only** on the `_net_client_dead_presented` client path |
| entities/enemies/EnemyBase.gd:2319-2324 | `_play_sfx_3d` helper → AudioDirector | Enemies & Bosses | **OK** |
| entities/enemies/PeteOmegaBoss.gd:755-2122 (18 calls), HeavyQuadMech.gd:377-516, StarshipEnforcer.gd:526-697, PanopticonDrone.gd:605/822, HotBoxMortar.gd:535/644 | through the EnemyBase helper → AudioDirector | Enemies & Bosses | **OK** (single path). Note: `footstep`/`sfx_pete_stomp` per step. Rely on the registry's max_instances, or throttle in AI to ≤ 4 Hz per mech |
| entities/interactables/HackableTerminal.gd:440/459/484/534/560/607/628/708/724/742/763 | plays `hack_execute`, then `_emit_eventbus_hack_executed` (1384-1388) → AudioSynthesizer `hack_executed` handler plays again → **double** | *unlisted* (coordinator) | **D**: delete the direct `_play_sfx(&"hack_execute")` calls (the `hack_executed` signal path plays it once, 3D at the terminal). Keep the `hack_error`/`ui_click`/blast plays but retarget the helper (2136-2150) to AudioDirector |
| entities/interactables/DestructibleProp.gd:504 + 512 | `emp_blast` + emits `hack_executed(self, hack_id)` → **double** (handler plays `hack_id` or `hack_execute`) | *unlisted* (coordinator) | **D**: delete line 504 when `should_emit_bus` is true (keep it in the `else`). Retarget helper 1425-1439 to AudioDirector |
| entities/interactables/CircuitWorkbench.gd:105 + 112 | `sfx_brightspace_chime` + `aurelius_broadcast("FARADAY WORKBENCH", ...)` → handler adds a radio cue (non-PA speaker) | *unlisted* (coordinator) | **D**: delete line 105 (or keep it and accept the cue; it's a different sound). Retarget helper 464-469 to AudioDirector |
| entities/interactables/BlueLightCallbox.gd:195, 261 | via `RestStopGeo.play_sfx` → AudioDirector | Rest Stops & Shop | **OK** (the old callbox `hack_executed` double is gone) |
| entities/interactables/KnoyGarageBay.gd | no audio calls left (refactored 00:35) | Rest Stops & Shop | **OK** |
| gameplay/reststops/*.gd (RestStopGeo.gd:378-381) | AudioDirector `play_sfx(id, pos, {})` | Rest Stops & Shop | **OK** |
| gameplay/match/objectives/FixConstructionObjective.gd:202-211, HackSentryObjective.gd:299-306, SquirrelRescueObjective.gd:228-235 | call `play_3d`/`play_at`/`play_sfx_3d` on AudioDirector. **None exist**, so these are **silent** | Match & Sectors | **R**: `ad.play_sfx(id, pos)` (pos may be a Vector3 or `null`) |
| gameplay/match/BoilermakerSpecial.gd:292 | AudioDirector `play_sfx` | Match & Sectors | **OK** |
| procgen/OsmStreetLifePopulator.gd:195-196 | emits `aurelius_broadcast("RESISTANCE NET", ...)` → handler plays a radio cue (non-PA speaker), no announcer voice | Map | **OK** (single path). If you want no sound at all, emit with a HUD-only signal instead |
| world/WeatherTimeController.gd:1081-1092 | thunder via `AudioSynthesizer.play_sfx(patch, vol, pitch)` | Map | **R**: `ad.play_sfx(&"sfx_pete_stomp", null, {"volume_db": v, "pitch": 0.42})` (there is no `sfx_thunder` id in SoundRegistry yet; the `get_registered_patch_ids` probe can go). AmbientBeds may own thunder later; ask Audio before adding more |
| world/CutsceneDirector.gd:1884-1896 | voice: `play_voice_stream` (not a contract API, so it never matches), then a raw `AudioStreamPlayer.new()` | Cinematics | **OK-ish**: the bus choice is right (Voice_PA / Voice_Advisor), and the director doesn't manage cutscene voice. Keep it, but free players on skip |
| world/CutsceneDirector.gd:1899-1905 | SFX: raw `AudioStreamPlayer.new()` on SFX | Cinematics | **R**: `ad.play_sfx(id, null, {"volume_db": db, "pitch": pitch})` so cutscene SFX respect the voice limits/stats. Only keep raw players for timeline-locked cues |
| entities/vehicles/VehicleController.gd:2904-2941 | AudioDirector first, AudioSynthesizer fallback | NPC & Vehicles | **OK** (one call per event). Optional: delete the synth fallback |
| world/TrafficManager.gd:1158-1162 | AudioDirector `play_sfx(sfx, p3, {"bus": &"Vehicles"})` | NPC & Vehicles | **OK** |
| ui/TitleScreen.gd:1550-1560 | `AudioSynthesizer.set_music_intensity(0)` and `play_sfx(patch, -6, 1)` | Frontend & Lobby | **R** (or delete on retirement): `ad.set_music_state(&"menu")`; `ad.play_ui(id)` |
| ui/AureliusBanner.gd:801-810 | reads `is_vocoder_speaking`/`get_vocoder_amplitude` from AudioSynthesizer | HUD | **OK, but degraded**: the waveform only moves for *local* vocoder fallback speech. Director-voiced PA lines don't drive it. Optional: read `AudioDirector.get_voice_manager().current()` instead |
| autoload/Settings.gd:723-728 | calls `set_music_enabled`/`stop_music` on AudioSynthesizer if present | Settings | **OK / harmless**: AudioSynthesizer has neither (it plays no music); the call is guarded. Can be deleted |
| autoload/GameState.gd:353, 489 | emits `player_damaged`, `weapon_switched` | Foundation | **OK**: no audio listener plays from these any more (no double with PlayerController/WeaponRig) |

Previously flagged in AUDIO_AUDIT §2C and **now resolved in the tree**:
- PanopticonEyeController, KnoyGarageBay and BlueLightCallbox `hack_executed`.
- SaveManager `set_heat_intensity`.
- MenusOverlay / GraphicsMenu AudioSynthesizer calls (no hits any more).
- AudioSynthesizer's own `weapon_fired`/`player_damaged`/`enemy_eliminated`/heat-music/ducking handlers (removed by Audio).

## 2. Per-team request files
- `audio_to_weapons_double_triggers.md`
- `audio_to_combat_double_triggers.md`
- `audio_to_enemies_double_triggers.md`
- `audio_to_match_double_triggers.md`
- `audio_to_map_double_triggers.md`
- `audio_to_cinematics_double_triggers.md`
- `audio_to_frontend_double_triggers.md`
- `audio_to_coordinator_double_triggers.md` (unlisted interactables)
- `audio_to_core_double_triggers.md` (internal Audio note)

## 3. How this is verified
- `tests/pve/audio/test_synth_forwarding.gd` checks the real autoload:
  - it is connected to no removed signal;
  - emitting every removed signal produces 0 AudioSynthesizer forwards;
  - each legacy call forwards exactly once.
- After teams apply the fixes, re-run the grep in this file's header. `AudioSynthesizer` should then appear only in `ui/AureliusBanner.gd` (read-only getters) and the optional VehicleController fallback.
