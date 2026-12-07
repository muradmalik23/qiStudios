extends RefCounted
## Sound definitions for AudioDirector (Audio CORE). No class_name.
##
## get_def(id) resolves aliases, then fuzzy names; unknown ids get a quiet fallback def
## and a one-time warning. Every def has the contract keys:
##   {id, patch, variants, streams, bus, category, priority, cooldown_ms, min_retrigger_ms,
##    max_instances, pitch_jitter, vol_jitter_db, volume_db, spatial, max_distance,
##    category_cooldown_ms}
## plus extensions: pitch (base pitch), patch_chain (ordered [{patch, pitch, volume_db}]
## candidates; the first one SFXPatches can render wins), and after the first bake:
## _resolved_patch, _patch_pitch, _patch_volume_db, _using_fallback, _duration_ms.
##
## New patches (wpn_*, ui_*, pickup_*, ...) are written by the SFX worker. Until a patch
## exists, the chain falls back to the closest existing patch with a pitch/volume tweak.
## Those tweaks only apply while the fallback is in use.

const SFX_PATCHES_PATH: String = "res://audio/SFXPatches.gd"
const WEAPONS_DATA_DIR: String = "res://data/weapons"
const WEAPONS_REQUEST_DOC: String = "res://docs/pve/requests/weapons_to_audio_ids.md"
const FALLBACK_PATCH: StringName = &"__fallback__"
const DEFAULT_VARIANTS: int = 5
## Ids handled by AudioDirector as music cues (Music bus, respects music_enabled), never baked as SFX.
## hail_purdue_real: arranger hook (2026-12-07); AudioDirector.play_sfx intercepts it before SfxPlayer.
const MUSIC_CUE_IDS: Array[StringName] = [&"hail_purdue_real"]

## Per-category defaults. Times in ms, distances in m.
const CATEGORY_DEFAULTS: Dictionary = {
	&"weapon": {"bus": &"Weapons", "priority": 62, "cooldown_ms": 0, "min_retrigger_ms": 50, "max_instances": 6, "pitch_jitter": 0.05, "vol_jitter_db": 1.5, "volume_db": 0.0, "spatial": true, "max_distance": 160.0, "category_cooldown_ms": 0},
	&"weapon_foley": {"bus": &"Weapons", "priority": 45, "cooldown_ms": 100, "min_retrigger_ms": 80, "max_instances": 2, "pitch_jitter": 0.04, "vol_jitter_db": 1.0, "volume_db": -3.0, "spatial": true, "max_distance": 30.0, "category_cooldown_ms": 0},
	&"impact": {"bus": &"SFX_World", "priority": 35, "cooldown_ms": 0, "min_retrigger_ms": 35, "max_instances": 6, "pitch_jitter": 0.06, "vol_jitter_db": 2.0, "volume_db": -4.0, "spatial": true, "max_distance": 60.0, "category_cooldown_ms": 0},
	&"explosion": {"bus": &"SFX_World", "priority": 75, "cooldown_ms": 0, "min_retrigger_ms": 60, "max_instances": 4, "pitch_jitter": 0.05, "vol_jitter_db": 1.5, "volume_db": 0.0, "spatial": true, "max_distance": 260.0, "category_cooldown_ms": 0},
	&"enemy_death": {"bus": &"SFX_World", "priority": 50, "cooldown_ms": 50, "min_retrigger_ms": 60, "max_instances": 3, "pitch_jitter": 0.06, "vol_jitter_db": 1.5, "volume_db": -1.0, "spatial": true, "max_distance": 90.0, "category_cooldown_ms": 0},
	&"footstep": {"bus": &"SFX_World", "priority": 15, "cooldown_ms": 0, "min_retrigger_ms": 80, "max_instances": 4, "pitch_jitter": 0.06, "vol_jitter_db": 2.0, "volume_db": -6.0, "spatial": true, "max_distance": 35.0, "category_cooldown_ms": 0},
	&"ui": {"bus": &"UI", "priority": 90, "cooldown_ms": 0, "min_retrigger_ms": 30, "max_instances": 3, "pitch_jitter": 0.02, "vol_jitter_db": 0.5, "volume_db": -2.0, "spatial": false, "max_distance": 0.0, "category_cooldown_ms": 0},
	&"player": {"bus": &"SFX", "priority": 80, "cooldown_ms": 120, "min_retrigger_ms": 80, "max_instances": 2, "pitch_jitter": 0.04, "vol_jitter_db": 1.0, "volume_db": -1.0, "spatial": false, "max_distance": 0.0, "category_cooldown_ms": 0},
	&"pickup": {"bus": &"SFX_World", "priority": 55, "cooldown_ms": 0, "min_retrigger_ms": 60, "max_instances": 3, "pitch_jitter": 0.04, "vol_jitter_db": 1.0, "volume_db": -2.0, "spatial": true, "max_distance": 25.0, "category_cooldown_ms": 0},
	&"hack": {"bus": &"SFX_World", "priority": 50, "cooldown_ms": 80, "min_retrigger_ms": 60, "max_instances": 2, "pitch_jitter": 0.03, "vol_jitter_db": 1.0, "volume_db": -2.0, "spatial": true, "max_distance": 40.0, "category_cooldown_ms": 0},
	&"objective": {"bus": &"SFX", "priority": 70, "cooldown_ms": 250, "min_retrigger_ms": 80, "max_instances": 2, "pitch_jitter": 0.02, "vol_jitter_db": 0.5, "volume_db": -2.0, "spatial": false, "max_distance": 0.0, "category_cooldown_ms": 0},
	&"world": {"bus": &"SFX_World", "priority": 55, "cooldown_ms": 500, "min_retrigger_ms": 80, "max_instances": 2, "pitch_jitter": 0.03, "vol_jitter_db": 1.0, "volume_db": 0.0, "spatial": true, "max_distance": 400.0, "category_cooldown_ms": 0},
	&"boss": {"bus": &"SFX_World", "priority": 85, "cooldown_ms": 150, "min_retrigger_ms": 80, "max_instances": 2, "pitch_jitter": 0.04, "vol_jitter_db": 1.0, "volume_db": 0.0, "spatial": true, "max_distance": 300.0, "category_cooldown_ms": 0},
	&"vehicle": {"bus": &"Vehicles", "priority": 50, "cooldown_ms": 150, "min_retrigger_ms": 80, "max_instances": 2, "pitch_jitter": 0.04, "vol_jitter_db": 1.0, "volume_db": -2.0, "spatial": true, "max_distance": 80.0, "category_cooldown_ms": 0},
	&"announcer": {"bus": &"Voice_PA", "priority": 88, "cooldown_ms": 1200, "min_retrigger_ms": 200, "max_instances": 1, "pitch_jitter": 0.0, "vol_jitter_db": 0.0, "volume_db": -3.0, "spatial": false, "max_distance": 0.0, "category_cooldown_ms": 0},
	&"misc": {"bus": &"SFX", "priority": 30, "cooldown_ms": 0, "min_retrigger_ms": 60, "max_instances": 2, "pitch_jitter": 0.04, "vol_jitter_db": 1.0, "volume_db": -6.0, "spatial": true, "max_distance": 60.0, "category_cooldown_ms": 0},
}

## [id, category, patch_chain, overrides]. A chain item is a patch id or
## [patch, pitch, volume_db] (tweaks applied only while that candidate is the one in use).
const SOUND_TABLE: Array = [
	# --- existing CORE patches ---
	[&"coil_nailer_2k1", &"weapon", [&"coil_nailer_2k1"], {}],
	[&"cryo_scatter_12", &"weapon", [&"cryo_scatter_12"], {"min_retrigger_ms": 60}],
	[&"zucrow_carbine", &"weapon", [&"zucrow_carbine"], {"min_retrigger_ms": 40}],
	[&"lorentz_railgun", &"weapon", [&"lorentz_railgun"], {"min_retrigger_ms": 60, "max_instances": 3, "priority": 70}],
	[&"emp_blast", &"explosion", [&"emp_blast"], {}],
	[&"thermite_blast", &"explosion", [&"thermite_blast"], {}],
	[&"hack_execute", &"hack", [&"hack_execute"], {}],
	[&"hack_visor", &"hack", [&"hack_visor"], {"spatial": false}],
	[&"hack_error", &"hack", [&"hack_error"], {"spatial": false, "cooldown_ms": 150}],
	[&"footstep", &"footstep", [&"footstep"], {}],
	[&"weakpoint_crit", &"impact", [&"weakpoint_crit"], {"priority": 55, "max_instances": 4, "volume_db": -2.0}],
	[&"enemy_death", &"enemy_death", [&"enemy_death"], {}],
	[&"train_horn", &"world", [&"train_horn"], {"max_instances": 1, "cooldown_ms": 2000}],
	# --- existing CAMPUS/HUD patches ---
	[&"sfx_brightspace_chime", &"objective", [&"sfx_brightspace_chime"], {}],
	[&"sfx_carillon_curse", &"boss", [&"sfx_carillon_curse"], {"cooldown_ms": 1500}],
	[&"sfx_carillon_bell", &"world", [&"sfx_carillon_bell"], {"cooldown_ms": 1200}],
	[&"sfx_heat_escalate", &"objective", [&"sfx_heat_escalate"], {"cooldown_ms": 800}],
	[&"sfx_vehicle_enter", &"vehicle", [&"sfx_vehicle_enter"], {}],
	[&"sfx_vehicle_exit", &"vehicle", [&"sfx_vehicle_exit"], {}],
	[&"sfx_weapon_switch", &"weapon_foley", [&"sfx_weapon_switch"], {"cooldown_ms": 120}],
	[&"sfx_quickhack_select", &"ui", [&"sfx_quickhack_select"], {}],
	[&"sfx_mission_start", &"objective", [&"sfx_mission_start"], {"cooldown_ms": 1500, "max_instances": 1}],
	[&"sfx_mission_complete", &"objective", [&"sfx_mission_complete"], {"cooldown_ms": 1500, "max_instances": 1}],
	[&"sfx_audio_log", &"objective", [&"sfx_audio_log"], {}],
	[&"sfx_player_damaged", &"player", [&"sfx_player_damaged"], {"cooldown_ms": 140}],
	[&"sfx_player_damaged_emp", &"player", [&"sfx_player_damaged_emp"], {"cooldown_ms": 200}],
	[&"sfx_ui_click", &"ui", [&"sfx_ui_click"], {}],
	[&"sfx_siren_wail", &"world", [&"sfx_siren_wail"], {"cooldown_ms": 3000, "max_instances": 1}],
	[&"sfx_callbox_wipe", &"objective", [&"sfx_callbox_wipe"], {}],
	[&"sfx_pete_stomp", &"boss", [&"sfx_pete_stomp"], {"cooldown_ms": 120, "max_instances": 3}],
	# --- new UI patches ---
	[&"ui_hover", &"ui", [&"ui_hover", [&"sfx_ui_click", 1.35, -9.0]], {"priority": 85, "min_retrigger_ms": 40, "max_instances": 2, "volume_db": -6.0}],
	[&"ui_confirm", &"ui", [&"ui_confirm", [&"sfx_quickhack_select", 1.0, 0.0]], {}],
	[&"ui_back", &"ui", [&"ui_back", [&"sfx_ui_click", 0.82, -1.0]], {}],
	[&"ui_buy", &"ui", [&"ui_buy", [&"sfx_brightspace_chime", 1.25, -2.0]], {"min_retrigger_ms": 60}],
	[&"ui_deny", &"ui", [&"ui_deny", [&"hack_error", 1.0, -3.0]], {"min_retrigger_ms": 80}],
	[&"ui_ready", &"ui", [&"ui_ready", [&"sfx_quickhack_select", 1.2, 0.0]], {"min_retrigger_ms": 80}],
	# --- pickups ---
	[&"pickup_bb", &"pickup", [&"pickup_bb", [&"sfx_brightspace_chime", 1.45, -5.0]], {"min_retrigger_ms": 45, "max_instances": 4}],
	[&"pickup_ammo", &"pickup", [&"pickup_ammo", [&"sfx_weapon_switch", 0.9, -2.0]], {}],
	[&"pickup_health", &"pickup", [&"pickup_health", [&"sfx_audio_log", 1.1, -3.0]], {}],
	# --- revive / downed ---
	[&"revive_tick", &"player", [&"revive_tick", [&"sfx_quickhack_select", 0.9, -6.0]], {"priority": 70, "cooldown_ms": 0, "min_retrigger_ms": 150, "max_instances": 1, "spatial": true, "max_distance": 30.0, "bus": &"SFX_World"}],
	[&"revive_done", &"player", [&"revive_done", [&"sfx_mission_complete", 1.15, -3.0]], {"priority": 82, "cooldown_ms": 500, "spatial": true, "max_distance": 60.0, "bus": &"SFX_World"}],
	[&"player_downed_sting", &"player", [&"player_downed_sting", [&"sfx_player_damaged_emp", 0.7, 0.0]], {"priority": 90, "cooldown_ms": 1000, "max_instances": 1}],
	# --- hits ---
	[&"enemy_hit_hull", &"impact", [&"enemy_hit_hull", [&"weakpoint_crit", 0.8, -8.0]], {}],
	[&"enemy_hit_shield", &"impact", [&"enemy_hit_shield", [&"hack_visor", 1.4, -6.0]], {}],
	[&"shield_break", &"impact", [&"shield_break", [&"weakpoint_crit", 1.15, 0.0]], {"priority": 65, "max_instances": 3, "min_retrigger_ms": 60}],
	# --- explosions ---
	[&"explosion_small", &"explosion", [&"explosion_small", [&"thermite_blast", 1.25, -4.0]], {"priority": 68, "max_distance": 180.0}],
	[&"explosion_large", &"explosion", [&"explosion_large", [&"thermite_blast", 0.9, 0.0]], {}],
	# --- objectives / boss / PA / world ---
	[&"capture_tick", &"objective", [&"capture_tick", [&"sfx_quickhack_select", 0.75, -8.0]], {"cooldown_ms": 400, "max_instances": 1, "priority": 60}],
	[&"capture_complete", &"objective", [&"capture_complete", [&"sfx_mission_complete", 1.0, 0.0]], {"cooldown_ms": 2000, "max_instances": 1, "priority": 85}],
	[&"boss_roar_generic", &"boss", [&"boss_roar_generic", [&"sfx_carillon_curse", 0.7, 0.0]], {"cooldown_ms": 2500, "max_instances": 1}],
	[&"pa_chime", &"announcer", [&"pa_chime", [&"sfx_brightspace_chime", 0.85, -2.0]], {}],
	[&"bell_toll", &"world", [&"bell_toll", [&"sfx_carillon_bell", 0.8, 0.0]], {"cooldown_ms": 1500, "max_instances": 2, "priority": 80, "max_distance": 600.0}],
	# --- semantic gameplay ids built on existing patches ---
	[&"player_jump", &"footstep", [&"player_jump", [&"footstep", 1.1, -2.0]], {"spatial": true, "min_retrigger_ms": 120, "max_instances": 2}],
	[&"player_land", &"footstep", [&"player_land", [&"footstep", 0.8, 0.0]], {"min_retrigger_ms": 150, "max_instances": 2}],
	[&"player_slide", &"footstep", [&"player_slide", [&"footstep", 0.7, -1.0]], {"min_retrigger_ms": 200, "max_instances": 1}],
	[&"player_mantle", &"footstep", [&"player_mantle", [&"footstep", 0.9, -1.0]], {"min_retrigger_ms": 200, "max_instances": 1}],
	[&"grenade_throw", &"weapon_foley", [&"grenade_throw", [&"sfx_weapon_switch", 0.85, -4.0]], {"cooldown_ms": 150}],
	[&"enemy_death_small", &"enemy_death", [&"enemy_death_small", [&"enemy_death", 1.25, -3.0]], {"max_instances": 3}],
	[&"enemy_death_air", &"enemy_death", [&"enemy_death_air", [&"enemy_death", 1.12, -1.0]], {}],
	[&"enemy_death_heavy", &"enemy_death", [&"enemy_death_heavy", &"explosion_small", [&"thermite_blast", 1.1, -2.0]], {"priority": 66, "max_instances": 2, "cooldown_ms": 80, "max_distance": 160.0}],
	# --- cross-team request ids (audio, 2026-12-07) ---
	[&"sfx_player_footstep", &"footstep", [&"footstep"], {"spatial": true, "min_retrigger_ms": 250, "max_instances": 6, "pitch_jitter": 0.08, "vol_jitter_db": 2.5, "max_distance": 30.0}],
	[&"sfx_player_hurt", &"player", [&"sfx_player_damaged"], {"cooldown_ms": 140}],
	[&"boss_part_destroyed", &"boss", [&"explosion_large"], {"priority": 85, "cooldown_ms": 400, "max_instances": 2, "pitch": 1.15}],
	[&"boss_charge", &"boss", [&"sniper_charge"], {"priority": 80, "max_instances": 1, "pitch": 0.7, "volume_db": 0.0}],
	[&"boss_nova", &"boss", [&"wpn_bluelight_emp_impact"], {"priority": 85, "cooldown_ms": 800, "max_instances": 1, "pitch": 0.8}],
	[&"boss_stagger", &"boss", [&"shield_break"], {"priority": 80, "cooldown_ms": 600, "max_instances": 1, "pitch": 0.75}],
	[&"enemy_charge", &"impact", [&"enemy_laser_charge"], {"priority": 60, "max_instances": 3, "volume_db": 0.0, "max_distance": 90.0, "pitch": 0.9}],
	[&"delivery_beep", &"impact", [&"wpn_emp_beep"], {"priority": 70, "min_retrigger_ms": 60, "max_instances": 4, "volume_db": 0.0, "max_distance": 60.0, "pitch": 1.25}],
	[&"drone_crash", &"impact", [&"wpn_sonic_drone_crash"], {"priority": 55, "max_distance": 90.0}],
	# weapons_to_audio_sfx: generic weapon events
	[&"wpn_hit_world", &"impact", [&"wpn_hit_world", [&"enemy_hit_hull", 1.3, -6.0]], {"max_instances": 8, "min_retrigger_ms": 25, "max_distance": 50.0}],
	[&"wpn_hit_body", &"impact", [&"enemy_hit_hull"], {}],
	[&"wpn_hit_crit", &"impact", [&"weakpoint_crit"], {"priority": 55, "max_instances": 4, "volume_db": -2.0}],
	[&"wpn_hit_shield", &"impact", [&"enemy_hit_shield"], {}],
	[&"wpn_kill_confirm", &"ui", [&"wpn_kill_confirm", [&"weakpoint_crit", 1.2, -6.0]], {"bus": &"SFX", "priority": 70, "min_retrigger_ms": 60, "max_instances": 2}],
	[&"wpn_gadget_throw", &"weapon_foley", [&"wpn_gadget_throw", [&"sfx_weapon_switch", 0.85, -4.0]], {"cooldown_ms": 120}],
	[&"wpn_gadget_denied", &"ui", [&"wpn_gadget_denied", &"ui_deny"], {"bus": &"SFX", "min_retrigger_ms": 150}],
	[&"wpn_explosion", &"explosion", [&"wpn_explosion", &"explosion_small"], {"priority": 70, "max_distance": 200.0}],
	[&"wpn_reload_generic", &"weapon_foley", [&"wpn_generic_reload"], {}],
	[&"wpn_equip_generic", &"weapon_foley", [&"wpn_generic_equip"], {}],
	[&"wpn_dry_fire", &"weapon_foley", [&"wpn_generic_empty"], {"spatial": false}],
	[&"rifle_fire", &"weapon", [&"wpn_zucrow_carbine_fire"], {"min_retrigger_ms": 40}],
	# weapons_to_audio_sfx: per-weapon specials
	[&"wpn_carbine_tail", &"weapon", [&"wpn_carbine_tail"], {"priority": 40, "max_instances": 2, "min_retrigger_ms": 120, "volume_db": -4.0}],
	[&"wpn_carbine_ping", &"weapon_foley", [&"wpn_carbine_ping"], {"spatial": false}],
	[&"wpn_nailer_arcpin", &"weapon", [&"wpn_coil_nailer_2k1_alt_fire"], {}],
	[&"wpn_nailer_chain", &"impact", [&"wpn_nailer_chain"], {"max_instances": 6, "min_retrigger_ms": 30}],
	[&"wpn_cryo_pump", &"weapon_foley", [&"wpn_cryo_pump"], {}],
	[&"wpn_cryo_shatter", &"impact", [&"wpn_cryo_shatter"], {"priority": 55, "volume_db": -1.0}],
	[&"wpn_tesla_loop", &"weapon", [&"wpn_tesla_loop"], {"max_instances": 2, "min_retrigger_ms": 200}],
	[&"wpn_tesla_zap", &"weapon", [&"wpn_tesla_arc_rifle_fire"], {}],
	[&"wpn_tesla_stun", &"impact", [&"wpn_tesla_stun"], {}],
	[&"wpn_tesla_recharge", &"weapon_foley", [&"wpn_tesla_arc_rifle_charge"], {"spatial": false}],
	[&"wpn_sliderule_refund", &"weapon_foley", [&"wpn_sliderule_refund"], {"spatial": false, "cooldown_ms": 0}],
	[&"wpn_revolver_curve", &"weapon", [&"wpn_revolver_curve", &"wpn_grade_curve_revolver_fire"], {"priority": 66}],
	[&"wpn_revolver_stamp", &"impact", [&"wpn_revolver_stamp"], {}],
	[&"wpn_revolver_load_round", &"weapon_foley", [[&"wpn_grade_curve_revolver_empty", 1.2, -3.0]], {"cooldown_ms": 0, "min_retrigger_ms": 60, "pitch": 1.2, "volume_db": -6.0}],
	[&"wpn_revolver_spin", &"weapon_foley", [&"wpn_revolver_spin"], {}],
	[&"wpn_sonic_whistle_full", &"weapon", [&"wpn_train_whistle_cannon_fire_full"], {"priority": 70}],
	[&"wpn_sonic_drone_crash", &"impact", [&"wpn_sonic_drone_crash"], {"priority": 50}],
	[&"wpn_sonic_charge_regen", &"weapon_foley", [&"wpn_sonic_charge_regen"], {"spatial": false}],
	[&"wpn_rail_fire", &"weapon", [&"wpn_lorentz_railgun_fire"], {"priority": 70}],
	[&"wpn_rail_overcharge", &"weapon_foley", [&"wpn_rail_overcharge"], {"spatial": false, "volume_db": -2.0}],
	[&"wpn_rail_sticky", &"impact", [&"wpn_rail_sticky"], {}],
	[&"wpn_grill_loop", &"weapon", [&"wpn_grill_loop"], {"max_instances": 2, "min_retrigger_ms": 200}],
	[&"wpn_grill_ignite", &"weapon", [&"wpn_grill_ignite"], {}],
	[&"wpn_grill_whoosh", &"weapon", [&"wpn_tailgate_grill_fire"], {}],
	[&"wpn_grill_briquette", &"weapon", [&"wpn_grill_briquette"], {}],
	[&"wpn_grill_refuel", &"weapon_foley", [&"wpn_tailgate_grill_reload"], {}],
	[&"wpn_grill_sputter", &"weapon_foley", [&"wpn_grill_sputter"], {}],
	[&"wpn_grill_sizzle", &"impact", [&"wpn_grill_sizzle"], {"min_retrigger_ms": 90}],
	[&"wpn_drum_launch", &"weapon", [&"wpn_drum_mortar_fire"], {}],
	[&"mortar_whistle", &"world", [&"mortar_whistle"], {"cooldown_ms": 0, "max_instances": 4, "max_distance": 120.0}],
	[&"wpn_drum_whistle", &"world", [&"mortar_whistle"], {"cooldown_ms": 0, "max_instances": 4, "max_distance": 120.0}],
	[&"wpn_drum_boom", &"explosion", [&"wpn_drum_boom", &"wpn_drum_mortar_impact"], {}],
	[&"wpn_sledge_swing", &"weapon_foley", [[&"wpn_gadget_throw", 0.7, 0.0]], {"cooldown_ms": 0, "pitch": 0.7}],
	[&"wpn_sledge_slam", &"impact", [&"wpn_boilermaker_sledge_impact"], {"priority": 60, "volume_db": 0.0}],
	[&"wpn_sledge_anvil", &"impact", [[&"wpn_boilermaker_sledge_impact", 1.2, -2.0]], {"priority": 60, "pitch": 1.2, "volume_db": -2.0}],
	[&"wpn_sledge_rivet", &"impact", [&"wpn_sledge_rivet"], {}],
	[&"wpn_boomerang_throw", &"weapon", [&"wpn_unfinished_p_boomerang_fire"], {}],
	[&"wpn_boomerang_whistle", &"weapon", [&"wpn_boomerang_whistle"], {"priority": 40, "max_instances": 2, "volume_db": -4.0}],
	[&"wpn_boomerang_hit", &"impact", [&"wpn_unfinished_p_boomerang_impact"], {}],
	[&"wpn_boomerang_catch", &"weapon_foley", [&"wpn_unfinished_p_boomerang_catch"], {"spatial": false}],
	[&"wpn_boomerang_catch_perfect", &"weapon_foley", [&"wpn_boomerang_catch_perfect"], {"spatial": false, "priority": 60}],
	[&"wpn_petebot_deploy", &"weapon_foley", [&"wpn_petebot_deploy"], {"max_distance": 40.0}],
	[&"wpn_petebot_turret", &"weapon", [&"wpn_pete_bot_drone_fire"], {}],
	[&"wpn_petebot_taunt", &"weapon_foley", [&"wpn_petebot_taunt"], {"max_distance": 50.0, "cooldown_ms": 600}],
	[&"wpn_petebot_hammer", &"impact", [&"wpn_petebot_hammer"], {}],
	[&"wpn_petebot_destroyed", &"enemy_death", [&"wpn_petebot_destroyed"], {}],
	[&"wpn_petebot_ready", &"weapon_foley", [&"wpn_petebot_ready"], {"spatial": false}],
	[&"wpn_textbook_bounce", &"impact", [&"wpn_textbook_bounce"], {}],
	[&"wpn_textbook_boom", &"explosion", [&"wpn_textbook_grenade_impact"], {}],
	[&"wpn_textbook_pages", &"impact", [&"wpn_textbook_pages"], {"volume_db": -6.0}],
	[&"wpn_emp_beep", &"weapon_foley", [&"wpn_emp_beep"], {"max_distance": 30.0}],
	[&"wpn_emp_burst", &"explosion", [&"wpn_bluelight_emp_impact"], {}],
	[&"wpn_emp_strobe", &"impact", [&"wpn_emp_strobe"], {"volume_db": -6.0}],
	[&"wpn_detour_thunk", &"impact", [&"wpn_detour_thunk", &"wpn_detour_wall_fire"], {"priority": 55}],
	[&"wpn_detour_blink", &"impact", [&"wpn_detour_blink"], {"volume_db": -10.0, "max_distance": 25.0, "min_retrigger_ms": 200}],
	[&"wpn_detour_hit", &"impact", [&"wpn_detour_hit"], {}],
	[&"wpn_detour_stun", &"impact", [&"wpn_detour_stun"], {}],
	[&"wpn_detour_collapse", &"impact", [&"wpn_detour_collapse"], {"priority": 50}],
	# combat_to_audio_player_sfx_ids
	[&"sfx_player_downed", &"player", [&"player_downed_sting"], {"priority": 90, "cooldown_ms": 1000, "max_instances": 1}],
	[&"sfx_player_revived", &"player", [&"revive_done"], {"priority": 82, "cooldown_ms": 500}],
	[&"sfx_player_died", &"player", [[&"player_downed_sting", 0.8, 0.0]], {"priority": 92, "cooldown_ms": 1500, "max_instances": 1, "pitch": 0.8}],
	# enemies_to_audio (combat SFX)
	[&"enemy_shoot", &"weapon", [&"enemy_shoot", [&"zucrow_carbine", 1.3, -4.0]], {"priority": 45, "max_instances": 8, "min_retrigger_ms": 40, "volume_db": -3.0, "max_distance": 120.0}],
	[&"enemy_laser_charge", &"impact", [&"enemy_laser_charge"], {"priority": 60, "max_instances": 3, "volume_db": 0.0, "max_distance": 90.0}],
	[&"enemy_explosion", &"explosion", [&"explosion_small"], {"priority": 68, "max_distance": 180.0}],
	[&"mortar_launch", &"weapon", [&"wpn_drum_mortar_fire"], {"priority": 50, "max_distance": 140.0}],
	[&"hound_pounce", &"impact", [&"hound_pounce"], {"priority": 55, "volume_db": 0.0}],
	[&"shield_up", &"impact", [&"shield_up"], {"priority": 50, "volume_db": -2.0}],
	[&"dozer_charge", &"boss", [&"dozer_charge"], {"cooldown_ms": 600, "max_distance": 120.0}],
	[&"leafblower_loop", &"impact", [&"leafblower_loop"], {"max_instances": 2, "min_retrigger_ms": 300, "volume_db": -3.0, "max_distance": 50.0}],
	[&"minigun", &"weapon", [&"minigun"], {"priority": 58, "max_instances": 2, "min_retrigger_ms": 150, "max_distance": 140.0}],
	[&"sniper_charge", &"impact", [&"sniper_charge"], {"priority": 75, "max_instances": 2, "volume_db": 0.0, "max_distance": 200.0}],
	[&"boss_death", &"boss", [&"explosion_large"], {"priority": 95, "cooldown_ms": 2000, "max_instances": 1}],
	[&"boss_phase", &"boss", [&"boss_roar_generic"], {"cooldown_ms": 2500, "max_instances": 1}],
	[&"boss_slam", &"boss", [&"boss_slam", &"sfx_pete_stomp"], {"cooldown_ms": 200}],
	# life_to_audio: vehicles / traffic
	[&"vehicle_horn", &"vehicle", [&"vehicle_horn", [&"train_horn", 1.4, -6.0]], {"cooldown_ms": 400}],
	[&"sfx_vehicle_horn", &"vehicle", [&"vehicle_horn"], {"cooldown_ms": 400}],
	[&"traffic_horn_far", &"vehicle", [[&"vehicle_horn", 0.95, -6.0]], {"cooldown_ms": 1500, "max_distance": 140.0, "pitch": 0.95, "volume_db": -8.0}],
	[&"vehicle_train_horn", &"world", [&"train_horn"], {"max_instances": 1, "cooldown_ms": 2000}],
	[&"train_whistle", &"world", [&"train_whistle_steam"], {"max_instances": 1, "cooldown_ms": 1500, "max_distance": 400.0}],
	[&"train_bell", &"world", [&"train_bell"], {"max_instances": 1, "cooldown_ms": 900, "max_distance": 150.0}],
	[&"train_chuff", &"world", [&"train_chuff"], {"cooldown_ms": 0, "min_retrigger_ms": 120, "max_instances": 3, "max_distance": 120.0, "volume_db": -3.0}],
	[&"citybus_depart", &"vehicle", [&"bus_door_close", [&"bus_kneel_hiss", 0.9, -3.0]], {"cooldown_ms": 800, "max_distance": 40.0}],	[&"vehicle_brake_screech", &"vehicle", [&"vehicle_brake_screech"], {"cooldown_ms": 800}],
	[&"traffic_brake_screech", &"vehicle", [&"vehicle_brake_screech"], {"cooldown_ms": 1200, "max_distance": 120.0}],
	[&"vehicle_skid", &"vehicle", [&"vehicle_skid"], {"cooldown_ms": 500}],
	[&"vehicle_impact", &"vehicle", [&"vehicle_impact", &"explosion_small"], {"priority": 65, "cooldown_ms": 120, "max_distance": 120.0}],
	[&"sfx_cowcatcher_ram", &"vehicle", [&"vehicle_impact"], {"priority": 65, "cooldown_ms": 120, "max_distance": 120.0}],
	[&"vehicle_explode", &"explosion", [&"explosion_large"], {}],
	[&"sfx_vehicle_explode", &"explosion", [&"explosion_large"], {}],
	[&"bus_door_open", &"vehicle", [&"bus_door_open"], {"max_distance": 40.0}],
	[&"bus_door_close", &"vehicle", [&"bus_door_close"], {"max_distance": 40.0}],
	[&"bus_kneel_hiss", &"vehicle", [&"bus_kneel_hiss"], {"max_distance": 40.0}],
	[&"delivery_bot_chirp", &"vehicle", [&"delivery_bot_chirp"], {"cooldown_ms": 600, "max_instances": 3, "max_distance": 30.0, "volume_db": -4.0}],
	[&"vehicle_hazard_tick", &"vehicle", [&"vehicle_hazard_tick"], {"cooldown_ms": 0, "min_retrigger_ms": 200, "max_instances": 2, "max_distance": 25.0, "volume_db": -8.0}],
	# match_to_audio: objective / alarm stingers
	[&"objective_complete", &"objective", [&"capture_complete"], {"cooldown_ms": 2000, "max_instances": 1, "priority": 85}],
	[&"sector_liberated_stinger", &"objective", [&"sfx_mission_complete"], {"cooldown_ms": 3000, "max_instances": 1, "priority": 88}],
	[&"hack_progress_tick", &"objective", [[&"capture_tick", 1.25, 0.0]], {"cooldown_ms": 300, "max_instances": 1, "pitch": 1.25}],
	[&"boss_alarm", &"objective", [&"boss_alarm"], {"cooldown_ms": 3000, "max_instances": 1, "priority": 86}],
	[&"raid_siren", &"world", [&"sfx_siren_wail"], {"cooldown_ms": 3000, "max_instances": 1}],
	[&"wipe_sting", &"objective", [&"wipe_sting", &"player_downed_sting"], {"cooldown_ms": 4000, "max_instances": 1, "priority": 92}],
	# frontend_to_audio: UI
	[&"ui_toast", &"ui", [&"ui_toast"], {"min_retrigger_ms": 120}],
	[&"ui_tab", &"ui", [&"ui_tab"], {"min_retrigger_ms": 40, "volume_db": -5.0}],
	[&"ui_start", &"ui", [[&"ui_ready", 1.12, 0.0]], {"min_retrigger_ms": 200, "pitch": 1.12}],
	[&"ui_join", &"ui", [[&"ui_confirm", 1.1, 0.0]], {"min_retrigger_ms": 120, "pitch": 1.1}],
	[&"ui_leave", &"ui", [[&"ui_back", 0.85, 0.0]], {"min_retrigger_ms": 120, "pitch": 0.85}],
	[&"ui_unready", &"ui", [[&"ui_back", 0.92, 0.0]], {"min_retrigger_ms": 80, "pitch": 0.92}],
	# cinematics_to_audio
	[&"cine_bell_gong", &"world", [[&"bell_toll", 0.75, 0.0]], {"spatial": false, "cooldown_ms": 800, "priority": 80, "pitch": 0.75}],
	[&"cine_grate_clang", &"world", [&"cine_grate_clang"], {"spatial": false, "cooldown_ms": 300}],
	[&"cine_radio_static", &"world", [&"cine_radio_static"], {"spatial": false, "cooldown_ms": 300, "volume_db": -4.0}],
	[&"cine_carillon", &"world", [&"cine_carillon", &"bell_toll"], {"spatial": false, "cooldown_ms": 1500, "priority": 80}],
]

## Alias overrides layered on top of SFXPatches.PATCH_ALIASES (alias -> sound id).
const ALIAS_OVERRIDES: Dictionary = {
	&"sfx_weapon_reload": &"wpn_generic_reload",
	&"weapon_reload": &"wpn_generic_reload",
	&"reload": &"wpn_generic_reload",
	&"sfx_weapon_dry_fire": &"wpn_generic_empty",
	&"empty_click": &"wpn_generic_empty",
	&"dry_fire": &"wpn_generic_empty",
	&"weapon_equip": &"wpn_generic_equip",
	&"sfx_explosion": &"explosion_large",
	&"explosion": &"explosion_large",
	&"sfx_explosion_small": &"explosion_small",
	&"ui_error": &"ui_deny",
	&"ui_select": &"ui_confirm",
	&"ui_accept": &"ui_confirm",
	&"ui_cancel": &"ui_back",
	&"ui_purchase": &"ui_buy",
	&"ui_hover_tick": &"ui_hover",
	&"sfx_player_jump": &"player_jump",
	&"sfx_player_slide": &"player_slide",
	&"sfx_player_mantle": &"player_mantle",
	&"sfx_player_land": &"player_land",
	&"sfx_scooter_hop": &"player_jump",
	&"sfx_grenade_throw": &"grenade_throw",
	&"sfx_vehicle_disabled": &"explosion_small",
	&"sfx_pa_chime": &"pa_chime",
	&"sfx_bell_toll": &"bell_toll",
	&"sfx_capture_tick": &"capture_tick",
	&"sfx_capture_complete": &"capture_complete",
	&"sfx_revive_tick": &"revive_tick",
	&"sfx_revive_done": &"revive_done",
	&"sfx_pickup_bb": &"pickup_bb",
	&"sfx_pickup_ammo": &"pickup_ammo",
	&"sfx_pickup_health": &"pickup_health",
	&"hit_hull": &"enemy_hit_hull",
	&"hit_shield": &"enemy_hit_shield",
	&"sfx_shield_break": &"shield_break",
	# cross-team request aliases (audio, 2026-12-07)
	&"player_downed": &"sfx_player_downed",
	&"player_revived": &"sfx_player_revived",
	&"player_died": &"sfx_player_died",
	&"sfx_mortar_whistle": &"mortar_whistle",
	&"sfx_boss_slam": &"boss_slam",
	&"sfx_boss_alarm": &"boss_alarm",
	&"sfx_wipe_sting": &"wipe_sting",
	&"ui_notify": &"ui_toast",
	&"ui_tab_switch": &"ui_tab",
	&"player_footstep": &"sfx_player_footstep",
	&"remote_footstep": &"sfx_player_footstep",
	&"player_hurt": &"sfx_player_hurt",
}

const GDD_WEAPON_IDS: Array[StringName] = [
	&"zucrow_carbine", &"coil_nailer_2k1", &"cryo_scatter_12", &"tesla_arc_rifle",
	&"slide_rule_sidearm", &"grade_curve_revolver", &"train_whistle_cannon", &"lorentz_railgun",
	&"tailgate_grill", &"drum_mortar", &"boilermaker_sledge", &"unfinished_p_boomerang",
	&"pete_bot_drone", &"textbook_grenade", &"bluelight_emp", &"detour_wall",
]

const WEAPON_EVENTS: Array[StringName] = [&"fire", &"alt_fire", &"charge", &"reload", &"equip", &"empty", &"impact"]

const EVENT_ALIASES: Dictionary = {
	&"fire": &"fire", &"shoot": &"fire", &"shot": &"fire", &"primary": &"fire", &"attack": &"fire",
	&"swing": &"fire", &"throw": &"fire", &"deploy": &"fire", &"use": &"fire",
	&"alt_fire": &"alt_fire", &"alt": &"alt_fire", &"altfire": &"alt_fire", &"secondary": &"alt_fire", &"special": &"alt_fire",
	&"charge": &"charge", &"charging": &"charge", &"windup": &"charge", &"spinup": &"charge",
	&"reload": &"reload", &"reload_start": &"reload", &"reload_end": &"reload",
	&"equip": &"equip", &"switch": &"equip", &"draw": &"equip", &"swap": &"equip",
	&"empty": &"empty", &"dry": &"empty", &"dry_fire": &"empty", &"dryfire": &"empty", &"no_ammo": &"empty",
	&"impact": &"impact", &"hit": &"impact", &"explode": &"impact", &"explosion": &"impact", &"detonate": &"impact",
}

## Weapon audio profiles. kind drives retrigger/instance limits; fire/impact are the
## fallback chains used until wpn_<id>_<event> patches exist.
const WEAPON_PROFILES: Dictionary = {
	&"zucrow_carbine": {"kind": &"auto", "fire": [[&"zucrow_carbine", 1.0, 0.0]], "impact": [&"enemy_hit_hull", [&"weakpoint_crit", 0.85, -8.0]]},
	&"coil_nailer_2k1": {"kind": &"semi", "fire": [[&"coil_nailer_2k1", 1.0, 0.0]], "impact": [&"enemy_hit_hull", [&"weakpoint_crit", 0.95, -7.0]]},
	&"cryo_scatter_12": {"kind": &"heavy", "fire": [[&"cryo_scatter_12", 1.0, 0.0]], "impact": [[&"weakpoint_crit", 1.2, -6.0]]},
	&"tesla_arc_rifle": {"kind": &"beam", "fire": [[&"hack_execute", 0.85, -3.0]], "impact": [[&"hack_visor", 0.7, -8.0]]},
	&"slide_rule_sidearm": {"kind": &"semi", "fire": [[&"coil_nailer_2k1", 1.18, -2.0]], "impact": [&"enemy_hit_hull", [&"weakpoint_crit", 1.0, -8.0]]},
	&"grade_curve_revolver": {"kind": &"heavy", "fire": [[&"coil_nailer_2k1", 0.72, 1.0]], "impact": [&"enemy_hit_hull", [&"weakpoint_crit", 0.8, -5.0]]},
	&"train_whistle_cannon": {"kind": &"heavy", "fire": [[&"train_horn", 1.0, -1.0]], "impact": [[&"sfx_pete_stomp", 0.9, -3.0]]},
	&"lorentz_railgun": {"kind": &"heavy", "fire": [[&"lorentz_railgun", 1.0, 0.0]], "impact": [[&"weakpoint_crit", 0.7, -3.0]]},
	&"tailgate_grill": {"kind": &"beam", "fire": [[&"thermite_blast", 1.7, -12.0]], "impact": [[&"thermite_blast", 2.0, -14.0]]},
	&"drum_mortar": {"kind": &"heavy", "fire": [[&"thermite_blast", 0.75, -4.0]], "impact": [&"explosion_large", [&"thermite_blast", 0.9, 0.0]]},
	&"boilermaker_sledge": {"kind": &"melee", "fire": [[&"sfx_pete_stomp", 1.3, -2.0]], "impact": [[&"sfx_pete_stomp", 1.0, 0.0]]},
	&"unfinished_p_boomerang": {"kind": &"melee", "fire": [[&"hack_visor", 0.8, -2.0]], "impact": [&"enemy_hit_hull", [&"weakpoint_crit", 0.9, -6.0]]},
	&"pete_bot_drone": {"kind": &"auto", "fire": [[&"coil_nailer_2k1", 1.35, -7.0]], "impact": [&"enemy_hit_hull", [&"weakpoint_crit", 1.1, -10.0]]},
	&"textbook_grenade": {"kind": &"throw", "fire": [[&"sfx_weapon_switch", 0.9, -3.0]], "impact": [&"explosion_small", [&"thermite_blast", 1.15, -2.0]]},
	&"bluelight_emp": {"kind": &"throw", "fire": [[&"sfx_weapon_switch", 0.8, -3.0]], "impact": [[&"emp_blast", 1.0, 0.0]]},
	&"detour_wall": {"kind": &"throw", "fire": [[&"sfx_pete_stomp", 1.5, -4.0]], "impact": [[&"sfx_pete_stomp", 1.2, -4.0]]},
}

const WEAPON_KIND_PARAMS: Dictionary = {
	&"auto": {"min_retrigger_ms": 40, "max_instances": 6, "priority": 62},
	&"semi": {"min_retrigger_ms": 50, "max_instances": 6, "priority": 62},
	&"heavy": {"min_retrigger_ms": 60, "max_instances": 4, "priority": 70},
	&"beam": {"min_retrigger_ms": 110, "max_instances": 3, "priority": 60},
	&"throw": {"min_retrigger_ms": 90, "max_instances": 3, "priority": 55},
	&"melee": {"min_retrigger_ms": 70, "max_instances": 3, "priority": 58},
}

## Weapon-id aliases (legacy ids, shorthand, old Schemas ids). Short keys (< 5 chars)
## are only matched as whole tokens in fuzzy mode.
const WEAPON_ALIASES: Dictionary = {
	&"carbine": &"zucrow_carbine", &"pulse_carbine": &"zucrow_carbine", &"zucrow": &"zucrow_carbine",
	&"zucrow_pulse_carbine": &"zucrow_carbine", &"plasma_carbine": &"zucrow_carbine", &"plasma": &"zucrow_carbine",
	&"coil_nailer": &"coil_nailer_2k1", &"nailer": &"coil_nailer_2k1", &"2k1": &"coil_nailer_2k1", &"coil_gun": &"coil_nailer_2k1",
	&"cryo": &"cryo_scatter_12", &"cryo_scatter": &"cryo_scatter_12", &"cryo_12": &"cryo_scatter_12",
	&"scattergun": &"cryo_scatter_12", &"shotgun": &"cryo_scatter_12", &"ln2": &"cryo_scatter_12",
	&"tesla": &"tesla_arc_rifle", &"arc_rifle": &"tesla_arc_rifle", &"tesla_coil": &"tesla_arc_rifle", &"tesla_rifle": &"tesla_arc_rifle",
	&"slide_rule": &"slide_rule_sidearm", &"sidearm": &"slide_rule_sidearm", &"pistol": &"slide_rule_sidearm",
	&"revolver": &"grade_curve_revolver", &"grade_curve": &"grade_curve_revolver",
	&"train_whistle": &"train_whistle_cannon", &"whistle": &"train_whistle_cannon", &"sonic_cannon": &"train_whistle_cannon", &"sonic": &"train_whistle_cannon",
	&"railgun": &"lorentz_railgun", &"lorentz": &"lorentz_railgun", &"rail_gun": &"lorentz_railgun",
	&"grill": &"tailgate_grill", &"tailgate": &"tailgate_grill", &"flamethrower": &"tailgate_grill", &"flame": &"tailgate_grill",
	&"drum": &"drum_mortar", &"mortar": &"drum_mortar",
	&"sledge": &"boilermaker_sledge", &"hammer": &"boilermaker_sledge", &"sledgehammer": &"boilermaker_sledge",
	&"boomerang": &"unfinished_p_boomerang", &"unfinished_p": &"unfinished_p_boomerang",
	&"pete_bot": &"pete_bot_drone", &"petebot": &"pete_bot_drone", &"drone": &"pete_bot_drone", &"sidekick": &"pete_bot_drone",
	&"textbook": &"textbook_grenade", &"calculus": &"textbook_grenade", &"grenade_thermite": &"textbook_grenade",
	&"thermite_grenade": &"textbook_grenade", &"grenade": &"textbook_grenade",
	&"bluelight": &"bluelight_emp", &"blue_light": &"bluelight_emp", &"emp": &"bluelight_emp", &"grenade_emp": &"bluelight_emp",
	&"emp_charge": &"bluelight_emp", &"emp_grenade": &"bluelight_emp",
	&"detour": &"detour_wall", &"barrel": &"detour_wall", &"barrels": &"detour_wall", &"detour_wall_gadget": &"detour_wall",
	&"orange_barrel": &"detour_wall",
}

const ENEMY_DEATH_MAP: Dictionary = {
	&"scooter": &"enemy_death_small", &"scooter_swarmer": &"enemy_death_small",
	&"delivery": &"enemy_death_small", &"delivery_bot": &"enemy_death_small", &"starship": &"enemy_death_small",
	&"drone": &"enemy_death_air", &"spotlight_drone": &"enemy_death_air", &"valkyrie": &"enemy_death_air", &"panopticon": &"enemy_death_air",
	&"hound": &"enemy_death_heavy", &"boiler_hound": &"enemy_death_heavy", &"quad": &"enemy_death_heavy", &"mech": &"enemy_death_heavy",
	&"mortar": &"enemy_death_heavy", &"hot_box": &"enemy_death_heavy", &"hotbox": &"enemy_death_heavy",
	&"dozer": &"enemy_death_heavy", &"bulldozer": &"enemy_death_heavy",
	&"sentry": &"enemy_death_heavy", &"turnstile": &"enemy_death_heavy",
}

var _director: Object = null
var _sfx_script: Script = null
var _sfx_methods: Dictionary = {}
var _defs: Dictionary = {}
var _aliases: Dictionary = {}
var _weapon_runtime_aliases: Dictionary = {}
var _weapon_resolve_cache: Dictionary = {}
var _weapon_data_ids: Array[String] = []
var _weapon_data_unmapped: Array[String] = []
var _warned: Dictionary = {}
var _fallback_count: int = 0


func is_music_cue(id: StringName) -> bool:
	return MUSIC_CUE_IDS.has(id)


func _init() -> void:
	_load_sfx_script()
	_build_defs()
	_build_aliases()
	_load_weapon_runtime_ids()


func setup(director: Object) -> void:
	_director = director


# ------------------------------------------------------------------ public API

func get_def(id: StringName) -> Dictionary:
	if _defs.has(id):
		return _defs[id]
	var canon: StringName = canonical_id(id)
	if canon != &"" and _defs.has(canon):
		return _defs[canon]
	# Unknown: create a quiet fallback def once and cache it under the requested id.
	_warn_once(&"unknown_" + id, "AudioDirector: unknown sound id '%s' (using quiet fallback)." % String(id))
	_fallback_count += 1
	var patch_guess: StringName = _normalize_patch(id)
	var chain: Array = []
	if patch_guess != &"":
		chain.append(patch_guess)
	chain.append([FALLBACK_PATCH, 1.0, -6.0])
	var def: Dictionary = _make_def(id, &"misc", chain, {"unknown": true})
	_defs[id] = def
	return def


func has_id(id: StringName) -> bool:
	return canonical_id(id) != &""


func canonical_id(id: StringName) -> StringName:
	if _defs.has(id) and not bool(_defs[id].get("unknown", false)):
		return id
	if _aliases.has(id):
		return _aliases[id]
	var s: String = String(id).strip_edges().to_lower().replace("-", "_").replace(" ", "_")
	var candidates: Array[String] = [s]
	if s.begins_with("sfx_"):
		candidates.append(s.substr(4))
	else:
		candidates.append("sfx_" + s)
	for c: String in candidates:
		var sn := StringName(c)
		if _defs.has(sn) and not bool(_defs[sn].get("unknown", false)):
			return sn
		if _aliases.has(sn):
			return _aliases[sn]
	if s.begins_with("wpn_"):
		var rest: String = s.substr(4)
		for ev: StringName in WEAPON_EVENTS:
			var suffix: String = "_" + String(ev)
			if rest.ends_with(suffix):
				return resolve_weapon(StringName(rest.substr(0, rest.length() - suffix.length())), ev)
	var patch: StringName = _normalize_patch(StringName(s))
	if patch != &"" and _defs.has(patch):
		return patch
	return &""


func get_streams(id: StringName) -> Array:
	## Explicit request: always returns real streams (bakes synchronously if needed). Tests/tools ONLY:
	## no gameplay path calls this (it would hitch the main thread for up to ~2 s on heavy patches).
	var def: Dictionary = get_def(id)
	return _bake_streams_sync(def)


## Play path (SfxPlayer). `nonblocking` is ON by default (every driver, Dummy/headless and servers too):
## it never bakes on the calling thread. When the patch is not cached yet it kicks an urgent async bake
## and returns placeholder streams (silent, same variant count, so shuffle bags and bookkeeping stay
## intact); def["_placeholder"] is true then. Sync baking only when explicitly forced (nonblocking=false,
## set by tests or the --audio_sync_bake command-line flag).
func ensure_streams(def: Dictionary) -> Array:
	var cached: Array = def.get("streams", [])
	if not cached.is_empty():
		return cached
	if not nonblocking:
		return _bake_streams_sync(def)
	return _ensure_streams_nonblocking(def)


func _ensure_streams_nonblocking(def: Dictionary) -> Array:
	if not bool(def.get("_resolved", false)):
		_resolve_patch(def)
	var patch: StringName = def.get("_resolved_patch", FALLBACK_PATCH)
	if patch == FALLBACK_PATCH or _sfx_script == null or not _sfx_methods.has(&"peek_variant_streams") \
			or not _sfx_methods.has(&"bake_async"):
		return _fallback_streams_nonblocking(def, patch)
	var count: int = clampi(int(def.get("variants", DEFAULT_VARIANTS)), 1, 8)
	var got: Array = []
	var peeked: Variant = _sfx_script.call(&"peek_variant_streams", patch, count)
	if peeked is Array:
		for s: Variant in peeked:
			if s is AudioStream:
				got.append(s)
	if got.size() >= count:
		bake_stats["cache_hits"] += 1
		return _store_streams(def, got, "sfx_patches")
	request_bake(patch, count, true)
	if got.is_empty():
		bake_stats["placeholder_plays"] += 1
		def["_placeholder"] = true
		if placeholder_log.size() < 512:
			placeholder_log.append([String(def.get("id", "")), String(patch), Time.get_ticks_msec()])
	else:
		# Some real variants are cached (another id sharing the patch baked fewer): audible, just less varied.
		bake_stats["partial_plays"] = int(bake_stats.get("partial_plays", 0)) + 1
		def.erase("_placeholder")
	if not def.has("_duration_ms") and _sfx_methods.has(&"get_natural_duration_sec"):
		def["_duration_ms"] = int(round(float(_sfx_script.call(&"get_natural_duration_sec", patch)) * 1000.0))
	var out: Array = []
	if not got.is_empty():
		for k: int in range(count):
			out.append(got[k % got.size()])
	else:
		var ph: AudioStreamWAV = _placeholder_stream()
		for k: int in range(count):
			out.append(ph)
	return out


## Non-blocking counterpart of the generic fallback in _bake_streams_sync: the ui_click stream if it is
## already cached (stored on the def), otherwise the built-in tick for now (not stored, so the next play
## picks up ui_click once its urgent async bake lands).
func _fallback_streams_nonblocking(def: Dictionary, patch: StringName) -> Array:
	if _sfx_script != null and _sfx_methods.has(&"peek_variant_streams"):
		var probe: StringName = &"ui_click" if patch == FALLBACK_PATCH else patch
		var peeked: Variant = _sfx_script.call(&"peek_variant_streams", probe, 1)
		if peeked is Array and not (peeked as Array).is_empty() and (peeked as Array)[0] is AudioStream:
			bake_stats["cache_hits"] += 1
			return _store_streams(def, [(peeked as Array)[0]], "ui_click_fallback" if patch == FALLBACK_PATCH else "sfx_patches")
		request_bake(probe, 1, true)
	else:
		_warn_once(&"no_async_bake", "AudioDirector: SFXPatches has no async bake API; '%s' plays the built-in tick (no main-thread bake)." % String(def.get("id", "")))
	bake_stats["fallback_plays"] = int(bake_stats.get("fallback_plays", 0)) + 1
	def["_patch_volume_db"] = -14.0
	return [_builtin_fallback_stream()]


func _store_streams(def: Dictionary, out: Array, source: String) -> Array:
	if not def.has("_stream_source") or str(def["_stream_source"]) == "":
		def["_stream_source"] = source
	def.erase("_placeholder")
	def["streams"] = out
	def["variants_baked"] = out.size()
	var longest: float = 0.0
	for s: Variant in out:
		longest = maxf(longest, (s as AudioStream).get_length())
	if longest > 0.01:
		def["_duration_ms"] = int(round(longest * 1000.0))
	return out


func _bake_streams_sync(def: Dictionary) -> Array:
	var cached: Array = def.get("streams", [])
	if not cached.is_empty():
		return cached
	var sb_t0: int = Time.get_ticks_usec()
	var sb_main: bool = OS.get_thread_caller_id() == OS.get_main_thread_id()
	def.erase("_placeholder")
	if not bool(def.get("_resolved", false)):
		_resolve_patch(def)
	var patch: StringName = def.get("_resolved_patch", FALLBACK_PATCH)
	var count: int = clampi(int(def.get("variants", DEFAULT_VARIANTS)), 1, 8)
	var out: Array = []
	if _sfx_script != null:
		if patch != FALLBACK_PATCH and _sfx_methods.has(&"get_variant_streams"):
			var arr: Variant = _sfx_script.call(&"get_variant_streams", patch, count)
			if arr is Array:
				for s: Variant in arr:
					if s is AudioStream:
						out.append(s)
		if out.is_empty() and patch != FALLBACK_PATCH and _sfx_methods.has(&"get_wav_stream"):
			var one: Variant = _sfx_script.call(&"get_wav_stream", patch)
			if one is AudioStream:
				out.append(one)
	if out.is_empty() and patch == FALLBACK_PATCH and _sfx_script != null and _sfx_methods.has(&"get_wav_stream"):
		# Generic fallback: the softest existing UI patch, if SFXPatches can bake it.
		var soft: Variant = _sfx_script.call(&"get_wav_stream", &"ui_click")
		if soft is AudioStream:
			out.append(soft)
			def["_stream_source"] = "ui_click_fallback"
	if out.is_empty():
		# SFXPatches missing or broken: a quiet built-in tick keeps the logic (cooldowns, instances,
		# stats) running and makes the problem audible-but-unobtrusive instead of silently dropping.
		out.append(_builtin_fallback_stream())
		def["_stream_source"] = "builtin"
		def["_patch_volume_db"] = -14.0
		_warn_once(&"builtin_stream", "AudioDirector: SFXPatches produced no stream for '%s'; using the built-in fallback tick." % String(def.get("id", "")))
	elif not def.has("_stream_source"):
		def["_stream_source"] = "sfx_patches"
	def["streams"] = out
	def["variants_baked"] = out.size()
	var longest: float = 0.0
	for s: Variant in out:
		longest = maxf(longest, (s as AudioStream).get_length())
	if longest > 0.01:
		def["_duration_ms"] = int(round(longest * 1000.0))
	var sb_us: int = Time.get_ticks_usec() - sb_t0
	bake_stats["sync_bakes"] = int(bake_stats.get("sync_bakes", 0)) + 1
	if sb_main:
		bake_stats["sync_bakes_main"] = int(bake_stats.get("sync_bakes_main", 0)) + 1
		bake_stats["sync_bake_main_max_usec"] = maxi(int(bake_stats.get("sync_bake_main_max_usec", 0)), sb_us)
	if sync_bake_log.size() < 256:
		sync_bake_log.append([String(def.get("id", "")), String(patch), sb_main, sb_us, "forced" if not nonblocking else "explicit"])
	return out


func prewarm(id: StringName) -> void:
	## Always async (never blocks the main thread). Without the SFXPatches async API it is a no-op:
	## the id then plays the built-in tick until something bakes it explicitly.
	if _sfx_methods.has(&"bake_async"):
		request_prewarm_ids([id], false)


# ------------------------------------------------------------------ async bake queue (integration)
## Patches are baked on the WorkerThreadPool, at most MAX_INFLIGHT_BAKES at a time so the pool stays
## available for music/vocoder work. Urgent requests (a play hit an uncached patch) jump the queue.
## The director calls pump_bakes() every frame (cheap: a few dictionary ops) and wait_all_bakes() on exit.
const MAX_INFLIGHT_BAKES: int = 2

## ON by default on every driver (Dummy/headless/servers included): the play path never bakes on the
## main thread. Only tests (or --audio_sync_bake via the director) set it false to force sync baking.
var nonblocking: bool = true
var sync_bake_log: Array = []                # [id, patch, on_main_thread, usec, mode] of the first 256 sync bakes
var max_inflight: int = MAX_INFLIGHT_BAKES   # raised by the director during the match-load prewarm
var low_priority_threads: bool = false       # bake on dedicated Thread.PRIORITY_LOW threads instead of the pool
var placeholder_log: Array = []              # [id, patch, ticks_msec] of the first 512 placeholder plays
var bake_stats: Dictionary = {
	"queued": 0, "submitted": 0, "completed": 0, "urgent": 0, "placeholder_plays": 0, "cache_hits": 0,
	"already_cached": 0, "max_pump_usec": 0, "bake_wall_ms": {}, "partial_plays": 0,
}
var _bake_queue: Array = []          # [[patch, count], ...]
var _bake_queued: Dictionary = {}    # patch -> true
var _bake_inflight: Dictionary = {}  # patch -> {task, count, t0}
var _bake_done: Dictionary = {}      # patch -> variant count baked (completed or already cached)
var _bake_want: Dictionary = {}      # patch -> max variant count requested by any id sharing the patch


## [patch, variant_count] for a sound id (resolves aliases and the patch chain; no baking).
func patch_for(id: StringName) -> Array:
	var canon: StringName = canonical_id(id)
	if canon == &"" or not _defs.has(canon):
		return [FALLBACK_PATCH, 1]
	var def: Dictionary = _defs[canon]
	if not bool(def.get("_resolved", false)):
		_resolve_patch(def)
	return [def.get("_resolved_patch", FALLBACK_PATCH), clampi(int(def.get("variants", DEFAULT_VARIANTS)), 1, 8)]


func request_prewarm_ids(ids: Array, urgent: bool = false) -> int:
	var n: int = 0
	var order: Array = []
	var counts: Dictionary = {}
	for id: Variant in ids:
		var pc: Array = patch_for(StringName(str(id)))
		var patch: StringName = pc[0]
		if patch == FALLBACK_PATCH:
			continue
		if not counts.has(patch):
			order.append(patch)
		counts[patch] = maxi(int(counts.get(patch, 0)), int(pc[1]))
	for p: Variant in order:
		if request_bake(p, int(counts[p]), urgent):
			n += 1
	return n


## Several ids can share one patch with different variant counts: the bake always covers the largest
## count requested so far (_bake_want); a patch counts as baked only once that many variants exist.
func request_bake(patch: StringName, count: int, urgent: bool = false) -> bool:
	if patch == FALLBACK_PATCH or _sfx_script == null or not _sfx_methods.has(&"bake_async"):
		return false
	_bake_want[patch] = maxi(int(_bake_want.get(patch, 0)), count)
	if int(_bake_done.get(patch, 0)) >= count:
		return false
	if _bake_inflight.has(patch):
		return false   # the completion re-queues it if the in-flight bake is short of _bake_want
	if _bake_queued.has(patch):
		for i: int in range(_bake_queue.size()):
			if _bake_queue[i][0] == patch:
				var item: Array = _bake_queue[i]
				item[1] = maxi(int(item[1]), count)
				if urgent:
					_bake_queue.remove_at(i)
					_bake_queue.push_front(item)
					bake_stats["urgent"] += 1
				break
		return false
	_bake_queued[patch] = true
	bake_stats["queued"] += 1
	if urgent:
		bake_stats["urgent"] += 1
		_bake_queue.push_front([patch, count])
	else:
		_bake_queue.append([patch, count])
	return true


## Collects finished tasks and submits queued ones. Returns the number of patches still pending.
func pump_bakes() -> int:
	if _bake_inflight.is_empty() and _bake_queue.is_empty():
		return 0
	var t0: int = Time.get_ticks_usec()
	for patch: Variant in _bake_inflight.keys():
		var rec: Dictionary = _bake_inflight[patch]
		if not _bake_rec_finished(rec):
			continue
		_bake_rec_join(rec)
		_bake_inflight.erase(patch)
		var got: int = int(rec["count"])
		_bake_done[patch] = maxi(int(_bake_done.get(patch, 0)), got)
		bake_stats["completed"] += 1
		(bake_stats["bake_wall_ms"] as Dictionary)[String(patch)] = Time.get_ticks_msec() - int(rec["t0"])
		var want: int = int(_bake_want.get(patch, 0))
		if want > got and not _bake_queued.has(patch):
			_bake_queued[patch] = true
			_bake_queue.push_front([patch, want])
	while _bake_inflight.size() < max_inflight and not _bake_queue.is_empty():
		var item: Array = _bake_queue.pop_front()
		var p: StringName = item[0]
		_bake_queued.erase(p)
		var rec2: Dictionary = _bake_submit(p, int(item[1]))
		if rec2.is_empty():
			_bake_done[p] = maxi(int(_bake_done.get(p, 0)), int(item[1]))
			bake_stats["already_cached"] += 1
			continue
		_bake_inflight[p] = rec2
		bake_stats["submitted"] += 1
	var dt: int = Time.get_ticks_usec() - t0
	if dt > int(bake_stats["max_pump_usec"]):
		bake_stats["max_pump_usec"] = dt
	return _bake_inflight.size() + _bake_queue.size()


## Starts one patch bake. WorkerThreadPool task (high_priority=false) by default; with
## low_priority_threads a dedicated Thread at Thread.PRIORITY_LOW (OS-level low priority).
## Returns {} when the patch is already cached.
func _bake_submit(p: StringName, c: int) -> Dictionary:
	if low_priority_threads and _sfx_methods.has(&"_bake_task") and _sfx_methods.has(&"peek_variant_streams"):
		var have: Variant = _sfx_script.call(&"peek_variant_streams", p, c)
		if have is Array and (have as Array).size() >= c:
			return {}
		var th := Thread.new()
		if th.start(Callable(_sfx_script, &"_bake_task").bind(p, c), Thread.PRIORITY_LOW) == OK:
			bake_stats["low_threads"] = int(bake_stats.get("low_threads", 0)) + 1
			return {"thread": th, "count": c, "t0": Time.get_ticks_msec()}
	var tid: int = int(_sfx_script.call(&"bake_async", p, c))
	if tid < 0:
		return {}
	return {"task": tid, "count": c, "t0": Time.get_ticks_msec()}


func _bake_rec_finished(rec: Dictionary) -> bool:
	if rec.has("thread"):
		return not (rec["thread"] as Thread).is_alive()
	return WorkerThreadPool.is_task_completed(int(rec["task"]))


func _bake_rec_join(rec: Dictionary) -> void:
	if rec.has("thread"):
		(rec["thread"] as Thread).wait_to_finish()
	else:
		WorkerThreadPool.wait_for_task_completion(int(rec["task"]))


## Queues these ids' patches at the FRONT of the bake queue, in the given order (match-load prewarm:
## combat-critical first; also the combat-start re-prioritisation). Already baked / in-flight patches
## are skipped. Returns the number of patches placed at the front.
func request_prewarm_front(ids: Array) -> int:
	if _sfx_script == null or not _sfx_methods.has(&"bake_async"):
		return 0
	var order: Array = []
	var counts: Dictionary = {}
	for id: Variant in ids:
		var pc: Array = patch_for(StringName(str(id)))
		var patch: StringName = pc[0]
		if patch == FALLBACK_PATCH:
			continue
		if not counts.has(patch):
			order.append(patch)
		counts[patch] = maxi(int(counts.get(patch, 0)), int(pc[1]))
	var front: Array = []
	var seen: Dictionary = {}
	for p: Variant in order:
		var c: int = int(counts[p])
		_bake_want[p] = maxi(int(_bake_want.get(p, 0)), c)
		if _bake_inflight.has(p) or int(_bake_done.get(p, 0)) >= c:
			continue
		seen[p] = true
		front.append([p, c])
	if front.is_empty():
		return 0
	var rest: Array = []
	for item: Variant in _bake_queue:
		var ia: Array = item
		if seen.has(ia[0]):
			var fi: int = front.find_custom(func(f: Array) -> bool: return f[0] == ia[0])
			if fi >= 0:
				front[fi][1] = maxi(int(front[fi][1]), int(ia[1]))
		else:
			rest.append(item)
	for item2: Variant in front:
		var p2: StringName = (item2 as Array)[0]
		if not _bake_queued.has(p2):
			bake_stats["queued"] += 1
			_bake_queued[p2] = true
	_bake_queue = front + rest
	return front.size()


## True when the id's patch has all the variants that id needs (or it has no bakeable patch).
func is_id_baked(id: StringName) -> bool:
	var pc: Array = patch_for(id)
	return pc[0] == FALLBACK_PATCH or int(_bake_done.get(pc[0], 0)) >= int(pc[1])


func bakes_pending() -> int:
	return _bake_inflight.size() + _bake_queue.size()


func is_patch_baked(patch: StringName) -> bool:
	return _bake_done.has(patch) and int(_bake_done[patch]) >= int(_bake_want.get(patch, 0))


## Drops the queue and blocks until in-flight tasks finish (exit / tests). Never call per frame.
func wait_all_bakes(drop_queue: bool = true) -> void:
	if drop_queue:
		_bake_queue.clear()
		_bake_queued.clear()
	while true:
		for patch: Variant in _bake_inflight.keys():
			_bake_rec_join(_bake_inflight[patch])
			_bake_done[patch] = maxi(int(_bake_done.get(patch, 0)), int(_bake_inflight[patch]["count"]))
			bake_stats["completed"] += 1
		_bake_inflight.clear()
		if drop_queue or _bake_queue.is_empty():
			break
		pump_bakes()


func get_bake_report() -> Dictionary:
	var r: Dictionary = bake_stats.duplicate(true)
	r["pending"] = bakes_pending()
	r["inflight"] = _bake_inflight.size()
	r["done_patches"] = _bake_done.size()
	r["nonblocking"] = nonblocking
	return r


static var _placeholder: AudioStreamWAV = null


## 50 ms of silence: stands in for a sound whose bake is still pending (logic keeps running).
static func _placeholder_stream() -> AudioStreamWAV:
	if _placeholder != null:
		return _placeholder
	var data := PackedByteArray()
	data.resize(1103 * 2)
	data.fill(0)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.stereo = false
	wav.data = data
	_placeholder = wav
	return wav


static var _builtin_stream: AudioStreamWAV = null


## 70 ms soft sine tick (880 Hz, exponential decay), 22.05 kHz mono 16-bit. Built once.
static func _builtin_fallback_stream() -> AudioStreamWAV:
	if _builtin_stream != null:
		return _builtin_stream
	var rate: int = 22050
	var n: int = int(rate * 0.07)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in range(n):
		var t: float = float(i) / float(rate)
		var env: float = exp(-t * 60.0) * minf(1.0, float(i) / 40.0)
		var v: int = int(round(sin(TAU * 880.0 * t) * env * 0.35 * 32767.0))
		data.encode_s16(i * 2, clampi(v, -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	_builtin_stream = wav
	return wav


func resolve_weapon(weapon_id: StringName, event: StringName = &"fire") -> StringName:
	var ev: StringName = normalize_event(event)
	var w: StringName = canonical_weapon(weapon_id)
	if w == &"":
		_warn_once(&"unknown_weapon_" + weapon_id, "AudioDirector: unknown weapon id '%s' (generic weapon sounds)." % String(weapon_id))
		return StringName("wpn_generic_" + String(ev))
	var sid := StringName("wpn_%s_%s" % [String(w), String(ev)])
	if _defs.has(sid):
		return sid
	return StringName("wpn_generic_" + String(ev))


func normalize_event(event: StringName) -> StringName:
	var e := StringName(String(event).strip_edges().to_lower())
	if EVENT_ALIASES.has(e):
		return EVENT_ALIASES[e]
	return &"fire"


func canonical_weapon(weapon_id: StringName) -> StringName:
	if weapon_id == &"":
		return &""
	if _weapon_resolve_cache.has(weapon_id):
		return _weapon_resolve_cache[weapon_id]
	var result: StringName = _fuzzy_weapon(String(weapon_id))
	_weapon_resolve_cache[weapon_id] = result
	return result


func resolve_enemy_death(enemy_type: StringName) -> StringName:
	var s: String = String(enemy_type).to_lower()
	if ENEMY_DEATH_MAP.has(StringName(s)):
		return ENEMY_DEATH_MAP[StringName(s)]
	var best_key: String = ""
	for k: StringName in ENEMY_DEATH_MAP.keys():
		var ks: String = String(k)
		if s.find(ks) >= 0 and ks.length() > best_key.length():
			best_key = ks
	if best_key != "":
		return ENEMY_DEATH_MAP[StringName(best_key)]
	return &"enemy_death"


func all_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: Variant in _defs.keys():
		if not bool(_defs[k].get("unknown", false)):
			out.append(k)
	return out


func alias_count() -> int:
	return _aliases.size()


func weapon_map_report() -> Dictionary:
	var mapped: Dictionary = {}
	for k: Variant in _weapon_runtime_aliases.keys():
		mapped[String(k)] = String(_weapon_runtime_aliases[k])
	return {"data_ids": _weapon_data_ids.duplicate(), "runtime_aliases": mapped, "unmapped": _weapon_data_unmapped.duplicate()}


func patch_status() -> Dictionary:
	## {sound_id: resolved patch or "" if not resolved yet}. Resolves every def (cheap; no baking).
	var out: Dictionary = {}
	for k: Variant in _defs.keys():
		var d: Dictionary = _defs[k]
		if not bool(d.get("_resolved", false)):
			_resolve_patch(d)
		out[String(k)] = {"patch": String(d.get("_resolved_patch", "")), "fallback": bool(d.get("_using_fallback", false))}
	return out


func patch_exists(patch: StringName) -> bool:
	return _patch_exists(patch)


# ------------------------------------------------------------------ internals

func _load_sfx_script() -> void:
	if not ResourceLoader.exists(SFX_PATCHES_PATH):
		push_warning("AudioDirector: SFXPatches.gd missing; SFX will be silent.")
		return
	var s: Variant = load(SFX_PATCHES_PATH)
	if not (s is Script) or not (s as Script).can_instantiate():
		push_warning("AudioDirector: SFXPatches.gd failed to load; SFX will be silent.")
		return
	_sfx_script = s
	for m: Dictionary in _sfx_script.get_script_method_list():
		_sfx_methods[StringName(m.get("name", ""))] = true


func _sfx_constant(name: String, default_value: Variant) -> Variant:
	if _sfx_script == null:
		return default_value
	var consts: Dictionary = _sfx_script.get_script_constant_map()
	return consts.get(name, default_value)


func _normalize_patch(id: StringName) -> StringName:
	if _sfx_script == null or not _sfx_methods.has(&"normalize_patch_id"):
		return &""
	var r: Variant = _sfx_script.call(&"normalize_patch_id", id)
	return StringName(r) if r != null else &""


func _patch_exists(patch: StringName) -> bool:
	if patch == FALLBACK_PATCH:
		return true
	if _sfx_script == null:
		return false
	if _sfx_methods.has(&"has_patch"):
		return bool(_sfx_script.call(&"has_patch", patch))
	return _normalize_patch(patch) == patch


func _resolve_patch(def: Dictionary) -> void:
	var chain: Array = def.get("patch_chain", [])
	var picked: Dictionary = {}
	var idx: int = 0
	for item: Variant in chain:
		var c: Dictionary = item
		if _patch_exists(c["patch"]):
			picked = c
			break
		idx += 1
	if picked.is_empty():
		picked = {"patch": FALLBACK_PATCH, "pitch": 1.0, "volume_db": -6.0}
		idx = chain.size()
	def["_resolved"] = true
	def["_resolved_patch"] = picked["patch"]
	def["_using_fallback"] = idx > 0
	# Tweaks only apply to fallback candidates; the primary patch is authored for the id.
	def["_patch_pitch"] = float(picked.get("pitch", 1.0)) if idx > 0 else 1.0
	def["_patch_volume_db"] = float(picked.get("volume_db", 0.0)) if idx > 0 else 0.0
	if not def.has("_duration_ms"):
		var nat: Dictionary = _sfx_constant("NATURAL_DURATIONS_SEC", {})
		var dur: float = float(nat.get(picked["patch"], 0.0))
		if dur > 0.0:
			def["_duration_ms"] = int(round(dur * 1000.0))


func _normalize_chain(chain: Array) -> Array:
	var out: Array = []
	for item: Variant in chain:
		if item is Array:
			var a: Array = item
			out.append({"patch": StringName(a[0]), "pitch": float(a[1]) if a.size() > 1 else 1.0, "volume_db": float(a[2]) if a.size() > 2 else 0.0})
		elif item is Dictionary:
			out.append(item)
		else:
			out.append({"patch": StringName(item), "pitch": 1.0, "volume_db": 0.0})
	return out


func _make_def(id: StringName, category: StringName, chain: Array, overrides: Dictionary) -> Dictionary:
	var base: Dictionary = CATEGORY_DEFAULTS.get(category, CATEGORY_DEFAULTS[&"misc"])
	var def: Dictionary = base.duplicate(true)
	var norm: Array = _normalize_chain(chain)
	def["id"] = id
	def["category"] = category
	def["patch_chain"] = norm
	def["patch"] = norm[0]["patch"] if not norm.is_empty() else FALLBACK_PATCH
	def["variants"] = DEFAULT_VARIANTS
	def["streams"] = []
	def["pitch"] = 1.0
	for k: Variant in overrides.keys():
		def[k] = overrides[k]
	return def


func _build_defs() -> void:
	var default_variants: int = DEFAULT_VARIANTS
	for row: Variant in SOUND_TABLE:
		var r: Array = row
		var def: Dictionary = _make_def(r[0], r[1], r[2], r[3])
		_defs[def["id"]] = def
	# Any canonical SFXPatches patch we didn't list explicitly still gets a def.
	if _sfx_script != null and _sfx_methods.has(&"get_all_canonical_patch_ids"):
		var all_ids: Variant = _sfx_script.call(&"get_all_canonical_patch_ids")
		if all_ids is Array:
			for p: Variant in all_ids:
				var pid := StringName(p)
				if not _defs.has(pid):
					_defs[pid] = _make_def(pid, _guess_category(pid), [pid], {})
	if _sfx_script != null and _sfx_methods.has(&"get_all_patch_ids"):
		var more: Variant = _sfx_script.call(&"get_all_patch_ids")
		if more is Array:
			for p2: Variant in more:
				var pid2 := StringName(p2)
				if not _defs.has(pid2) and not String(pid2).begins_with("wpn_"):
					_defs[pid2] = _make_def(pid2, _guess_category(pid2), [pid2], {})
	_build_weapon_defs()
	if _sfx_script != null and _sfx_methods.has(&"get_variant_count_default"):
		for k: Variant in _defs.keys():
			var d: Dictionary = _defs[k]
			if not _patch_exists(d["patch"]):
				continue
			var n: Variant = _sfx_script.call(&"get_variant_count_default", d["patch"])
			if typeof(n) == TYPE_INT and int(n) > 0:
				d["variants"] = clampi(int(n), 1, 8)
	else:
		for k2: Variant in _defs.keys():
			_defs[k2]["variants"] = default_variants


func _build_weapon_defs() -> void:
	# Generic per-event defs used for unknown weapons.
	var generic_fire: Array = [&"wpn_generic_fire", [&"coil_nailer_2k1", 1.0, -1.0]]
	_defs[&"wpn_generic_fire"] = _make_def(&"wpn_generic_fire", &"weapon", generic_fire, {})
	_defs[&"wpn_generic_alt_fire"] = _make_def(&"wpn_generic_alt_fire", &"weapon", [&"wpn_generic_alt_fire", [&"hack_execute", 1.0, -2.0]], {})
	_defs[&"wpn_generic_charge"] = _make_def(&"wpn_generic_charge", &"weapon_foley", [&"wpn_generic_charge", [&"sfx_heat_escalate", 1.0, -4.0]], {"cooldown_ms": 150, "max_instances": 2})
	_defs[&"wpn_generic_reload"] = _make_def(&"wpn_generic_reload", &"weapon_foley", [&"wpn_generic_reload", [&"sfx_weapon_switch", 0.92, 0.0]], {})
	_defs[&"wpn_generic_equip"] = _make_def(&"wpn_generic_equip", &"weapon_foley", [&"wpn_generic_equip", [&"sfx_weapon_switch", 1.05, 0.0]], {"cooldown_ms": 150})
	_defs[&"wpn_generic_empty"] = _make_def(&"wpn_generic_empty", &"weapon_foley", [&"wpn_generic_empty", [&"hack_error", 1.3, -6.0]], {"cooldown_ms": 180, "max_instances": 1})
	_defs[&"wpn_generic_impact"] = _make_def(&"wpn_generic_impact", &"impact", [&"enemy_hit_hull", [&"weakpoint_crit", 0.85, -8.0]], {})
	for w: StringName in GDD_WEAPON_IDS:
		var prof: Dictionary = WEAPON_PROFILES.get(w, {})
		var kind: StringName = prof.get("kind", &"semi")
		var kp: Dictionary = WEAPON_KIND_PARAMS.get(kind, WEAPON_KIND_PARAMS[&"semi"])
		var ws: String = String(w)
		var fire_fb: Array = prof.get("fire", [[&"coil_nailer_2k1", 1.0, 0.0]])
		# fire
		var fire_chain: Array = [StringName("wpn_%s_fire" % ws)]
		fire_chain.append_array(fire_fb)
		_defs[StringName("wpn_%s_fire" % ws)] = _make_def(StringName("wpn_%s_fire" % ws), &"weapon", fire_chain, kp.duplicate())
		# alt_fire
		var alt_chain: Array = [StringName("wpn_%s_alt_fire" % ws), StringName("wpn_%s_fire" % ws)]
		if w == &"coil_nailer_2k1":
			alt_chain.append([&"hack_execute", 1.1, 0.0])
		alt_chain.append_array(fire_fb)
		_defs[StringName("wpn_%s_alt_fire" % ws)] = _make_def(StringName("wpn_%s_alt_fire" % ws), &"weapon", alt_chain, kp.duplicate())
		# charge (rising whine; railgun fallback is quieter so the shot reads on top)
		var charge_over: Dictionary = {"cooldown_ms": 150, "max_instances": 2, "min_retrigger_ms": 120, "priority": int(kp["priority"]) - 5}
		_defs[StringName("wpn_%s_charge" % ws)] = _make_def(StringName("wpn_%s_charge" % ws), &"weapon_foley", [StringName("wpn_%s_charge" % ws), &"wpn_generic_charge", [&"sfx_heat_escalate", 1.0, -4.0]], charge_over)
		# foley
		_defs[StringName("wpn_%s_reload" % ws)] = _make_def(StringName("wpn_%s_reload" % ws), &"weapon_foley", [StringName("wpn_%s_reload" % ws), &"wpn_generic_reload", [&"sfx_weapon_switch", 0.92, 0.0]], {})
		_defs[StringName("wpn_%s_equip" % ws)] = _make_def(StringName("wpn_%s_equip" % ws), &"weapon_foley", [StringName("wpn_%s_equip" % ws), &"wpn_generic_equip", [&"sfx_weapon_switch", 1.05, 0.0]], {"cooldown_ms": 150})
		_defs[StringName("wpn_%s_empty" % ws)] = _make_def(StringName("wpn_%s_empty" % ws), &"weapon_foley", [StringName("wpn_%s_empty" % ws), &"wpn_generic_empty", [&"hack_error", 1.3, -6.0]], {"cooldown_ms": 180, "max_instances": 1})
		# impact
		var imp_chain: Array = [StringName("wpn_%s_impact" % ws)]
		imp_chain.append_array(prof.get("impact", [&"enemy_hit_hull"]))
		var imp_cat: StringName = &"impact"
		var imp_over: Dictionary = {}
		if w in [&"drum_mortar", &"textbook_grenade", &"bluelight_emp"]:
			imp_cat = &"explosion"
		elif w in [&"boilermaker_sledge", &"train_whistle_cannon", &"lorentz_railgun"]:
			imp_over = {"priority": 60, "max_instances": 3, "volume_db": -1.0}
		_defs[StringName("wpn_%s_impact" % ws)] = _make_def(StringName("wpn_%s_impact" % ws), imp_cat, imp_chain, imp_over)


func _guess_category(pid: StringName) -> StringName:
	var s: String = String(pid)
	if s.begins_with("ui_") or s.find("_ui_") >= 0:
		return &"ui"
	if s.begins_with("wpn_"):
		return &"weapon"
	if s.find("explosion") >= 0 or s.find("blast") >= 0:
		return &"explosion"
	if s.find("pickup") >= 0:
		return &"pickup"
	if s.find("death") >= 0:
		return &"enemy_death"
	if s.find("hit") >= 0:
		return &"impact"
	if s.find("vehicle") >= 0:
		return &"vehicle"
	if s.find("step") >= 0:
		return &"footstep"
	return &"misc"


func _build_aliases() -> void:
	var patch_aliases: Dictionary = _sfx_constant("PATCH_ALIASES", {})
	for k: Variant in patch_aliases.keys():
		var target := StringName(patch_aliases[k])
		var key := StringName(k)
		if key == target:
			continue
		if _defs.has(target):
			_aliases[key] = target
	for k2: Variant in ALIAS_OVERRIDES.keys():
		var t2: StringName = ALIAS_OVERRIDES[k2]
		if _defs.has(t2):
			_aliases[StringName(k2)] = t2
	# Bare weapon ids used as SFX ids map to their fire sound.
	for w: StringName in GDD_WEAPON_IDS:
		if not _defs.has(w) and not _aliases.has(w):
			_aliases[w] = StringName("wpn_%s_fire" % String(w))


func _fuzzy_weapon(raw: String) -> StringName:
	var s: String = raw.strip_edges().to_lower().replace("-", "_").replace(" ", "_").replace(".", "_")
	for prefix: String in ["wpn_", "weapon_", "w_", "sfx_", "gadget_", "item_"]:
		if s.begins_with(prefix):
			s = s.substr(prefix.length())
	var sn := StringName(s)
	if sn in GDD_WEAPON_IDS:
		return sn
	if _weapon_runtime_aliases.has(sn):
		return _weapon_runtime_aliases[sn]
	if WEAPON_ALIASES.has(sn):
		return WEAPON_ALIASES[sn]
	# Strip rarity/tier suffixes.
	for suffix: String in ["_common", "_uncommon", "_rare", "_epic", "_legendary", "_freshman", "_sophomore", "_junior", "_senior", "_grad", "_t1", "_t2", "_t3", "_t4", "_t5", "_mk1", "_mk2", "_mk3"]:
		if s.ends_with(suffix):
			return _fuzzy_weapon(s.substr(0, s.length() - suffix.length()))
	# Substring match against the canonical ids (longest wins).
	var best: StringName = &""
	var best_len: int = 0
	for gid: StringName in GDD_WEAPON_IDS:
		var g: String = String(gid)
		if s.find(g) >= 0 and g.length() > best_len:
			best = gid
			best_len = g.length()
	if best != &"":
		return best
	var tokens: PackedStringArray = s.split("_", false)
	for k: Variant in WEAPON_ALIASES.keys():
		var ks: String = String(k)
		var hit: bool = false
		if ks.length() >= 5:
			hit = s.find(ks) >= 0
		else:
			hit = ks in tokens
		if hit and ks.length() > best_len:
			best = WEAPON_ALIASES[k]
			best_len = ks.length()
	return best


func _load_weapon_runtime_ids() -> void:
	_weapon_data_ids.clear()
	_weapon_data_unmapped.clear()
	var dir := DirAccess.open(WEAPONS_DATA_DIR)
	if dir != null:
		dir.list_dir_begin()
		var f: String = dir.get_next()
		while f != "":
			if not dir.current_is_dir() and f.to_lower().ends_with(".json"):
				_ingest_weapon_json(WEAPONS_DATA_DIR + "/" + f)
			f = dir.get_next()
		dir.list_dir_end()
	if FileAccess.file_exists(WEAPONS_REQUEST_DOC):
		_ingest_weapon_doc(WEAPONS_REQUEST_DOC)
	_weapon_resolve_cache.clear()


func _ingest_weapon_json(path: String) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		return
	var parsed: Variant = JSON.parse_string(text)
	var entries: Array = []
	if parsed is Dictionary:
		var d: Dictionary = parsed
		if d.has("id"):
			entries.append(d)
		for key: String in ["weapons", "items", "entries", "list"]:
			if d.get(key) is Array:
				entries.append_array(d[key])
		if entries.is_empty():
			# {"zucrow_carbine": {...}, ...}
			for k: Variant in d.keys():
				if d[k] is Dictionary:
					var e: Dictionary = (d[k] as Dictionary).duplicate()
					if not e.has("id"):
						e["id"] = String(k)
					entries.append(e)
	elif parsed is Array:
		entries = parsed
	if entries.is_empty() and parsed == null:
		# Fall back to the file name as the id.
		entries.append({"id": path.get_file().get_basename()})
	for e2: Variant in entries:
		if not (e2 is Dictionary):
			continue
		var ed: Dictionary = e2
		var wid: String = String(ed.get("id", "")).strip_edges()
		if wid == "":
			continue
		_weapon_data_ids.append(wid)
		var target: StringName = &""
		for field: String in ["audio_id", "sound_id", "sfx_id", "audio", "sfx_patch_id", "sound"]:
			var v: Variant = ed.get(field)
			if v is String or v is StringName:
				target = _fuzzy_weapon(String(v))
				if target != &"":
					break
		if target == &"":
			target = _fuzzy_weapon(wid)
		if target == &"":
			var nm: Variant = ed.get("name", ed.get("display_name", ""))
			if nm is String:
				target = _fuzzy_weapon(String(nm))
		if target != &"":
			if StringName(wid.to_lower()) != target:
				_weapon_runtime_aliases[StringName(wid.to_lower())] = target
		else:
			_weapon_data_unmapped.append(wid)


func _ingest_weapon_doc(path: String) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	var re := RegEx.new()
	re.compile("`?([A-Za-z0-9_\\-]+)`?\\s*(?:->|â†’|=>|=|:|\\|)\\s*`?([A-Za-z0-9_\\-]+)`?")
	for line: String in text.split("\n"):
		for m: RegExMatch in re.search_all(line):
			var a: StringName = StringName(m.get_string(1).to_lower())
			var b: StringName = StringName(m.get_string(2).to_lower())
			if b in GDD_WEAPON_IDS and not (a in GDD_WEAPON_IDS):
				_weapon_runtime_aliases[a] = b
			elif a in GDD_WEAPON_IDS and not (b in GDD_WEAPON_IDS) and String(b).length() >= 3:
				_weapon_runtime_aliases[b] = a


func _warn_once(key: StringName, msg: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning(msg)
