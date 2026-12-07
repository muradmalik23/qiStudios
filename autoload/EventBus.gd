extends Node
## BOILER DOWN global EventBus (Autoload #1). Co-op PvE signals live in the
## "BOILER DOWN co-op PvE" block at the bottom (ARCHITECTURE §4).
## DEPRECATED (story, no emitters remain): mission_started, mission_objective_updated,
## mission_completed, advisor_message, advisor_dismissed, audio_log_collected,
## ending_triggered, minigame_completed, stunt_jump_completed, npc_interaction_started.
## They are kept only because legacy listeners (HUDController, MenusOverlay,
## AudioSynthesizer, MinimapSubViewport, PanopticonEyeController, HackableTerminal)
## still reference them directly; removing them would be a parse error. Delete once
## those listeners are retired.
## IMPORTANT: Must NOT declare `class_name` (would collide with [autoload] EventBus singleton).

@warning_ignore_start("unused_signal")

# ==============================================================================
# Combat, Health & Cyber-Deck (docs/03 §3.3 — 7 signals)
# ==============================================================================
signal player_health_changed(current: float, maximum: float, armor: float)
signal player_damaged(amount: float, world_source: Vector3, is_emp: bool)
signal weapon_fired(weapon_id: StringName, muzzle_pos: Vector3, ammo_in_mag: int, reserve: int)
signal cyber_ram_changed(current_ram: float, max_ram: float)
signal hack_mode_toggled(active: bool)
signal hack_executed(target_node: Node3D, hack_action: StringName)
signal emp_detonated(world_pos: Vector3, radius: float)

# ==============================================================================
# Vehicles (docs/03 §3.3 — 3 signals)
# ==============================================================================
signal vehicle_entered(vehicle: Node3D, vehicle_spec_id: StringName)
signal vehicle_exited(vehicle: Node3D, exit_pos: Vector3)
signal vehicle_telemetry_updated(speed_mph: float, rpm_norm: float, gear: int, hull_ratio: float)

# ==============================================================================
# Panopticon Heat & AI Director (docs/03 §3.3 — 3 signals)
# ==============================================================================
signal heat_level_changed(stars: int, heat_score: float)
signal panopticon_lock_changed(is_tracking_player: bool, lock_progress: float)
signal enemy_eliminated(enemy_type: StringName, world_pos: Vector3, bounty_credits: int)

# ==============================================================================
# Missions, Narrative & PA Audio (docs/03 §3.3 — 4 signals)
# ==============================================================================
signal mission_started(mission_id: StringName, title: String, objective_text: String)
signal mission_objective_updated(mission_id: StringName, step_index: int, objective_text: String, waypoint: Vector3)
signal mission_completed(mission_id: StringName, reward_credits: int)
signal aurelius_broadcast(speaker: String, line_text: String, priority: int, duration_sec: float)

# ==============================================================================
# Graphics & Environment (docs/03 §3.3 — 2 signals)
# ==============================================================================
signal graphics_preset_changed(preset_name: StringName)
signal weather_state_changed(weather_id: StringName, rain_wetness: float)

# ==============================================================================
# Professor Witt Wise Advisor (R4 — 2 signals)
# ==============================================================================
signal advisor_message(advisor_id: StringName, expression: StringName, line_text: String, audio_clip_id: StringName, duration_sec: float)
signal advisor_dismissed()

# ==============================================================================
# Sandbox, Arsenal, Collectibles, Camera & Endings (R2–R3 — 10 signals)
# ==============================================================================
signal weapon_switched(weapon_id: StringName, ammo_in_mag: int, reserve: int)
signal quickhack_selected(hack_id: StringName, ram_cost: float)
signal vehicle_camera_mode_changed(is_third_person: bool)
signal grit_tokens_changed(total_tokens: int, delta: int)
signal audio_log_collected(log_id: StringName, title: String, total_found: int)
signal radio_station_changed(station_name: String, track_or_line: String)
signal boss_health_changed(boss_name: String, hp: float, max_hp: float, shield: float, max_shield: float, phase: int)
signal ending_triggered(ending_id: StringName)
signal garage_opened(vehicle_id: StringName)
signal interaction_prompt_changed(visible: bool, key_hint: String, label: String)

# ==============================================================================
# Minigames, Stunt Jumps, Custom GPS Waypoint & Story Allies (M_CONTENT_NPCS — 4 signals)
# ==============================================================================
signal minigame_completed(minigame_id: StringName, score: int, medal: String, reward_grit: int)
signal stunt_jump_completed(jump_id: StringName, distance_m: float, reward_grit: int, total_completed: int)
signal custom_waypoint_changed(active: bool, world_pos: Vector3, label: String)
signal npc_interaction_started(npc_id: StringName, display_name: String)

# ==============================================================================
# BOILER DOWN — PvE LAN co-op (docs/pve/ARCHITECTURE.md §4)
# Emitted on host; mirrored to clients via the emitter's RPC where noted.
# ==============================================================================
# Players / life
signal player_spawned(peer_id: int, node: Node)
signal player_downed(peer_id: int)
signal player_revived(peer_id: int, by_peer: int)
signal player_died(peer_id: int)
signal player_respawned(peer_id: int)
signal squad_wiped()
signal local_player_ready(node: Node)  # client-side: your own player exists (HUD binds here)
# Economy / combat feedback
signal currency_changed(peer_id: int, amount: int)
signal enemy_killed(enemy_type: StringName, killer_peer: int, pos: Vector3, bounty: int, weakpoint: bool)
signal damage_dealt(peer_id: int, target: Node, amount: float, crit: bool, pos: Vector3)
signal player_hurt(peer_id: int, amount: float, from_pos: Vector3)
signal weapon_changed(peer_id: int, slot: StringName, weapon_id: StringName)
signal ammo_changed(peer_id: int, mag: int, reserve: int)
# Match flow
signal match_state_changed(state: StringName)  # lobby|intro|sector|boss|extract|results|failed
signal sector_state_changed(sector_id: StringName, state: StringName, progress: float)  # locked|contested|liberated
signal objective_changed(text: String, progress: float)
signal rest_stop_state_changed(stop_id: StringName, state: StringName)  # occupied|capturing|open|raided|closed
signal boss_spawned(boss_id: StringName, display_name: String)
signal boss_defeated(boss_id: StringName)
# Voice / feed / settings
signal announcer_line(line_id: StringName, text: String)
signal bark(speaker: StringName, line_id: StringName, text: String, pos: Vector3)
signal kill_feed(entry: Dictionary)  # {killer, weapon, victim, headshot}
signal settings_changed(section: StringName, key: StringName, value: Variant)

@warning_ignore_restore("unused_signal")
