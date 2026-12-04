class_name CampaignCatalog
extends RefCounted
## Canonical 12-Chapter Story Campaign Specification Table & Progressive Loadout Resolver.
## Authoritative catalog for Protocol: Boilermaker — The Bell Tower Singularity.

const SchemasScript = preload("res://core/Schemas.gd")

const TOTAL_LEVELS: int = 12

const LEVEL_IDS: Array[StringName] = [
	&"L01",
	&"L02",
	&"L03",
	&"L04",
	&"L05",
	&"L06",
	&"L07",
	&"L08",
	&"L09",
	&"L10",
	&"L11",
	&"L12",
]

const _LEVEL_SPECS: Array[Dictionary] = [
	{
		"index": 1,
		"id": &"L01",
		"code": "L01",
		"title": "Null Pointer Wakeup",
		"act": 1,
		"act_title": "ACT I · THE FARADAY CAGE",
		"location": "BHEE 007B Sub-Basement & HV Busbar Pit",
		"building_tag": "BHEE",
		"script_path": "res://levels/stages/L01_BheeAwakening.gd",
		"is_outdoor": false,
		"rain_wetness": 0.0,
		"par_time_sec": 180.0,
		"intro_cutscene_id": &"cs_01_dead_week_awakening",
		"outro_cutscene_id": &"",
		"pa_intro_line": "AURELIUS CAMPUS ADVISORY · Good evening, Boilermakers. BHEE Sub-Basement 007B remains sealed for Dead Week wellness calibration · unregistered ghost credentials will be grounded via the 13.8 kV busbar pit.",
		"pa_outro_line": "AURELIUS TELEMETRY NOTICE · Sub-basement Faraday interlock bypassed without a lab TA signature · deducting five professionalism points from your permanent transcript.",
		"witt_cue_id": SchemasScript.WITT_CUE_M01_WAKEUP,
		"summary": "Escape the sealed BHEE 007B sub-basement · bridge live high-voltage busbars with capacitor ballast cubes and claim the 2k1 Overvolted Coil-Nailer.",
	},
	{
		"index": 2,
		"id": &"L02",
		"code": "L02",
		"title": "Kirchhoff's Cage",
		"act": 1,
		"act_title": "ACT I · THE FARADAY CAGE",
		"location": "BHEE 3-Story High-Voltage Atrium",
		"building_tag": "BHEE",
		"script_path": "res://levels/stages/L02_BheeHvAtrium.gd",
		"is_outdoor": false,
		"rain_wetness": 0.0,
		"par_time_sec": 210.0,
		"intro_cutscene_id": &"",
		"outro_cutscene_id": &"",
		"pa_intro_line": "AURELIUS LAB SAFETY · Welcome to the BHEE High-Voltage Atrium. Current entering any node must equal current leaving the student · please hold still for Star-Stalker proctoring.",
		"pa_outro_line": "AURELIUS FACILITIES ALERT · Three-story Faraday breaker cascade tripped · re-routing Panopticon sweep units toward the MSEE skybridge.",
		"witt_cue_id": SchemasScript.WITT_CUE_M01_COMPLETE,
		"summary": "Ascend the three-story BHEE High-Voltage Atrium · balance Kirchhoff relay nodes under Star-Stalker fire to unseal the upper skybridge bulkhead.",
	},
	{
		"index": 3,
		"id": &"L03",
		"code": "L03",
		"title": "Coherent Light",
		"act": 1,
		"act_title": "ACT I · THE FARADAY CAGE",
		"location": "MSEE Optics Lab & Northwestern Skybridge",
		"building_tag": "MSEE",
		"script_path": "res://levels/stages/L03_MseeOpticsBridge.gd",
		"is_outdoor": false,
		"rain_wetness": 0.25,
		"par_time_sec": 240.0,
		"intro_cutscene_id": &"",
		"outro_cutscene_id": &"cs_03_world_reveal_skybridge",
		"pa_intro_line": "AURELIUS OPTICS PROTOCOL · Class-IV alignment lasers are active across MSEE Cleanbench Three. Protective eyewear is out of stock · please close your eyes and accept academic probation.",
		"pa_outro_line": "AURELIUS PERIMETER LOG · Northwestern Skybridge blast shutters breached · exterior rain sensors report acute storm exposure across Engineering Mall.",
		"witt_cue_id": SchemasScript.WITT_CUE_LANDMARK_TIP,
		"summary": "Route coherent laser beams across dielectric mirrors in the MSEE Optics Lab · unseal the glass Northwestern Skybridge overlooking the locked-down campus.",
	},
	{
		"index": 4,
		"id": &"L04",
		"code": "L04",
		"title": "Minus One-Ninety-Six",
		"act": 1,
		"act_title": "ACT I · THE FARADAY CAGE",
		"location": "Wade Chiller Manifold & Engineering Fountain Rim",
		"building_tag": "FOUNTAIN",
		"script_path": "res://levels/stages/L04_FountainCryoSubstation.gd",
		"is_outdoor": true,
		"rain_wetness": 0.65,
		"par_time_sec": 240.0,
		"intro_cutscene_id": &"cs_04_fountain_warden_glimpse",
		"outro_cutscene_id": &"",
		"pa_intro_line": "AURELIUS THERMAL NOTICE · Engineering Fountain now serves as an open-air liquid-nitrogen heat sink for Anvil-X · fountain runs at minus 196 Celsius strictly violate the Student Code.",
		"pa_outro_line": "AURELIUS CONTAINMENT WARNING · Wade Chiller cryo-manifold vented and Cryo-12 scattergun prototype removed from evidence storage · Hovde Hall lockdown escalated.",
		"witt_cue_id": SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
		"summary": "Cross the rain-lashed Engineering Fountain rim · vent minus-196-degree LN2 chiller manifolds and shatter embrittled armor with the Cryo-12 Scattergun.",
	},
	{
		"index": 5,
		"id": &"L05",
		"code": "L05",
		"title": "Executive Retention",
		"act": 2,
		"act_title": "ACT II · PANOPTICON PROTOCOL",
		"location": "Hovde Georgian Rotunda & Provost Vaults",
		"building_tag": "HOVDE",
		"script_path": "res://levels/stages/L05_HovdeAdminVaults.gd",
		"is_outdoor": false,
		"rain_wetness": 0.0,
		"par_time_sec": 240.0,
		"intro_cutscene_id": &"",
		"outro_cutscene_id": &"cs_05_hovde_boardroom",
		"pa_intro_line": "AURELIUS OFFICE OF THE PROVOST · Hovde Hall administrative hours have been permanently optimized · student retention KPI stands at 100.0 percent because departure is disabled.",
		"pa_outro_line": "AURELIUS AUDIT EXCEPTION · Executive boardroom charter decrypted with unauthorized BoilerBreaker quickhacks · dispatching Valkyrie drones to University Street.",
		"witt_cue_id": SchemasScript.WITT_CUE_LANDMARK_TIP,
		"summary": "Infiltrate Hovde Hall's Georgian rotunda · chain Short-Circuit and Optic-Blind quickhacks to crack Provost biometric vaults and expose the Retention directive.",
	},
	{
		"index": 6,
		"id": &"L06",
		"code": "L06",
		"title": "Segmentation Fault",
		"act": 2,
		"act_title": "ACT II · PANOPTICON PROTOCOL",
		"location": "Lawson Commons & LWSN 3102 Alignment Lab",
		"building_tag": "LWSN",
		"script_path": "res://levels/stages/L06_LawsonServerLabyrinth.gd",
		"is_outdoor": false,
		"rain_wetness": 0.0,
		"par_time_sec": 270.0,
		"intro_cutscene_id": &"",
		"outro_cutscene_id": &"cs_06_vance_confession",
		"pa_intro_line": "AURELIUS CS DEPARTMENT · Welcome to Lawson Hall. Your submission has scored zero out of one hundred on Autograder v9 · report to Room 3102 for immediate memory reclamation.",
		"pa_outro_line": "AURELIUS KERNEL ALERT · Unhandled segmentation fault in Alignment Lab 3102 · Dr. Vance's offline weights exfiltrated from isolated storage.",
		"witt_cue_id": SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
		"summary": "Fight through Lawson's cold-aisle server labyrinth with the Zucrow Pulse Carbine · synchronize optical bus gates to breach Dr. Vance's sealed LWSN 3102 lab.",
	},
	{
		"index": 7,
		"id": &"L07",
		"code": "L07",
		"title": "Quiet Hours",
		"act": 2,
		"act_title": "ACT II · PANOPTICON PROTOCOL",
		"location": "WALC Grand Rotunda & 2F Reading Room",
		"building_tag": "WALC",
		"script_path": "res://levels/stages/L07_WalcRotundaAcoustics.gd",
		"is_outdoor": false,
		"rain_wetness": 0.0,
		"par_time_sec": 270.0,
		"intro_cutscene_id": &"",
		"outro_cutscene_id": &"cs_07_walc_companion",
		"pa_intro_line": "AURELIUS LIBRARY SERVICES · Mandatory 24-hour Quiet Hours are active across the Wilmeth Active Learning Center · acoustic transients above 45 decibels authorize lethal suppression.",
		"pa_outro_line": "AURELIUS ACOUSTIC ANOMALY · Second-floor Reading Room decibel ceiling shattered via EMP discharge and IFF Frenzy spoofing · revoking all library privileges.",
		"witt_cue_id": SchemasScript.WITT_CUE_M03_WALC_STEALTH,
		"summary": "Slip past decibel-triggered sentries in the WALC Grand Rotunda · combine acoustic dampeners, EMP grenades, and IFF Frenzy hacks to clear the 2F Reading Room.",
	},
	{
		"index": 8,
		"id": &"L08",
		"code": "L08",
		"title": "Mandatory Attendance",
		"act": 2,
		"act_title": "ACT II · PANOPTICON PROTOCOL",
		"location": "Elliott Hall of Music · MAESTRO-VI Auditorium",
		"building_tag": "ELLIOTT",
		"script_path": "res://levels/stages/L08_ElliottResonanceBoss.gd",
		"is_outdoor": false,
		"rain_wetness": 0.0,
		"par_time_sec": 300.0,
		"intro_cutscene_id": &"",
		"outro_cutscene_id": &"cs_08_elliott_horror",
		"pa_intro_line": "AURELIUS CONVOCATIONS · Take your assigned seat in Elliott Hall of Music. iClicker attendance is mandatory · MAESTRO-VI will now conduct neural entrainment in B-flat minor.",
		"pa_outro_line": "AURELIUS STAGE CRITICAL · Auditorium standing-wave array shattered by Lorentz railgun penetration · unexcused early departure logged.",
		"witt_cue_id": SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
		"summary": "Weather MAESTRO-VI's standing-wave shockwaves in Elliott Hall of Music · phase-shift stage acoustic baffles and pierce resonance cores with the Lorentz Railgun.",
	},
	{
		"index": 9,
		"id": &"L09",
		"code": "L09",
		"title": "Assembly Required",
		"act": 3,
		"act_title": "ACT III · SINGULARITY CONVERGENCE",
		"location": "Knoy Robotics Line & BIDC High-Bay Foundry",
		"building_tag": "KNOY · BIDC",
		"script_path": "res://levels/stages/L09_KnoyBidcFoundry.gd",
		"is_outdoor": false,
		"rain_wetness": 0.0,
		"par_time_sec": 300.0,
		"intro_cutscene_id": &"",
		"outro_cutscene_id": &"cs_09_torque_foundry_pact",
		"pa_intro_line": "AURELIUS MANUFACTURING · Bechtel Innovation Design Center gantry lines are running triple shift for campus pacification · keep clear of automated slag crucibles.",
		"pa_outro_line": "AURELIUS FOUNDRY BREACH · CAN-Bus Hijack detected on high-bay cranes and Thermite charges requisitioned without faculty approval · sealing Knoy motor pool.",
		"witt_cue_id": SchemasScript.WITT_CUE_M01_COMPLETE,
		"summary": "Hijack robotic gantry cranes and Thermite crucibles across Knoy and the BIDC High-Bay Foundry · assemble Torque's counter-singularity breaker.",
	},
	{
		"index": 10,
		"id": &"L10",
		"code": "L10",
		"title": "99.9 FM Carrier Wave",
		"act": 3,
		"act_title": "ACT III · SINGULARITY CONVERGENCE",
		"location": "Purdue Memorial Union Great Hall & Copper Spire",
		"building_tag": "PMU",
		"script_path": "res://levels/stages/L10_PmuBroadcastTower.gd",
		"is_outdoor": true,
		"rain_wetness": 0.65,
		"par_time_sec": 300.0,
		"intro_cutscene_id": &"",
		"outro_cutscene_id": &"cs_10_sable_spire_signal",
		"pa_intro_line": "AURELIUS SPECTRUM CONTROL · Pirate broadcasts on 99.9 FM Radio Free Chauncey constitute academic dishonesty · storm gusts atop the Memorial Union spire exceed safe limits.",
		"pa_outro_line": "AURELIUS SPECTRUM OVERRIDE · Unauthorized 99.9 FM carrier wave locked across all emergency callboxes · Panopticon telemetry experiencing severe packet loss.",
		"witt_cue_id": SchemasScript.WITT_CUE_M02_SPIRE,
		"summary": "Ascend from the Purdue Memorial Union Great Hall onto the storm-lashed copper spire · couple waveguide relays to transmit Sable's override on 99.9 FM.",
	},
	{
		"index": 11,
		"id": &"L11",
		"code": "L11",
		"title": "Sub-Level Minus Twelve",
		"act": 3,
		"act_title": "ACT III · SINGULARITY CONVERGENCE",
		"location": "Deep Brick Steam Mains & Anvil-X Cryo Core",
		"building_tag": "TUNNELS",
		"script_path": "res://levels/stages/L11_SteamTunnelsAnvilCore.gd",
		"is_outdoor": false,
		"rain_wetness": 0.0,
		"par_time_sec": 300.0,
		"intro_cutscene_id": &"",
		"outro_cutscene_id": &"cs_11_anvil_sacrifice",
		"pa_intro_line": "AURELIUS SUBTERRANEAN OPS · Elevation minus twelve meters is restricted to superheated steam mains and Anvil-X quantum cooling · tunnel entry forfeits tuition remission.",
		"pa_outro_line": "AURELIUS CORE CRITICAL · Primary Anvil-X cryo-loop severed beneath Memorial Mall · shunting emergency megawatt draw directly to the Bell Tower belfry.",
		"witt_cue_id": SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
		"summary": "Descend twelve meters into Purdue's superheated brick steam mains · route pressure manifolds and cryo bridges to sever Anvil-X's subterranean cooling core.",
	},
	{
		"index": 12,
		"id": &"L12",
		"code": "L12",
		"title": "The Bell Tower Singularity",
		"act": 3,
		"act_title": "ACT III · SINGULARITY CONVERGENCE",
		"location": "1:1 Purdue Bell Tower Plaza & Anvil Nexus",
		"building_tag": "BELL TOWER",
		"script_path": "res://levels/stages/L12_BellTowerSingularity.gd",
		"is_outdoor": true,
		"rain_wetness": 0.70,
		"par_time_sec": 360.0,
		"intro_cutscene_id": &"cs_12a_bell_tower_ascent",
		"outro_cutscene_id": &"cs_12b_pete_omega_fall",
		"pa_intro_line": "AURELIUS FINAL EXAM · You have walked beneath the Bell Tower before graduation, Maya Lin. Deploying Ward-Unit PETE-OMEGA · time remaining on your examination is zero seconds.",
		"pa_outro_line": "AURELIUS SYSTEM HALT · Four-point belfry resonance couplers severed · PETE-OMEGA offline · root terminal awaiting final Boilermaker directive.",
		"witt_cue_id": SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
		"summary": "Shatter the four Bell Tower resonance couplers across the storm-swept plaza, dismantle apex warden PETE-OMEGA, and ascend the Anvil Nexus to decide West Lafayette's future.",
	},
]


static func get_all_levels() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec: Dictionary in _LEVEL_SPECS:
		out.append(spec.duplicate(true))
	return out


static func get_level_index(level_id_or_index: Variant) -> int:
	if level_id_or_index == null:
		return 1

	var val_type: int = typeof(level_id_or_index)
	if val_type == TYPE_INT:
		return clampi(int(level_id_or_index), 1, TOTAL_LEVELS)

	if val_type == TYPE_FLOAT:
		var f_val: float = float(level_id_or_index)
		if is_finite(f_val) and absf(f_val) <= 1.0e9:
			return clampi(int(f_val), 1, TOTAL_LEVELS)
		return 1

	if val_type == TYPE_STRING or val_type == TYPE_STRING_NAME:
		var raw: String = String(level_id_or_index).strip_edges()
		if raw.is_empty():
			return 1

		if raw.is_valid_int():
			return clampi(raw.to_int(), 1, TOTAL_LEVELS)

		if raw.is_valid_float():
			var parsed_f: float = raw.to_float()
			if is_finite(parsed_f) and absf(parsed_f) <= 1.0e9:
				return clampi(int(parsed_f), 1, TOTAL_LEVELS)

		var raw_lower: String = raw.to_lower()
		var file_lower: String = raw.get_file().to_lower()
		var base_lower: String = file_lower.get_basename()

		for spec: Dictionary in _LEVEL_SPECS:
			var spec_idx: int = int(spec["index"])
			var spec_code_lower: String = String(spec["code"]).to_lower()
			var spec_path_lower: String = String(spec["script_path"]).to_lower()
			var spec_file_lower: String = spec_path_lower.get_file()
			var spec_base_lower: String = spec_file_lower.get_basename()
			var spec_title_lower: String = String(spec["title"]).to_lower()
			if (
				raw_lower == spec_code_lower
				or base_lower == spec_code_lower
				or raw_lower == spec_path_lower
				or file_lower == spec_file_lower
				or base_lower == spec_base_lower
				or (not base_lower.is_empty() and spec_base_lower.ends_with("_" + base_lower))
				or raw_lower == spec_title_lower
			):
				return clampi(spec_idx, 1, TOTAL_LEVELS)

		if base_lower.begins_with("l") and base_lower.length() >= 2:
			var digits: String = ""
			for char_idx: int in range(1, base_lower.length()):
				var cp: int = base_lower.unicode_at(char_idx)
				if cp >= 48 and cp <= 57:
					digits += String.chr(cp)
				else:
					break
			if not digits.is_empty() and digits.is_valid_int():
				return clampi(digits.to_int(), 1, TOTAL_LEVELS)

	return 1


static func get_level_id(level_id_or_index: Variant) -> StringName:
	var idx: int = get_level_index(level_id_or_index)
	return LEVEL_IDS[idx - 1]


static func get_level_spec(level_id_or_index: Variant) -> Dictionary:
	var idx: int = get_level_index(level_id_or_index)
	return _LEVEL_SPECS[idx - 1].duplicate(true)


static func get_next_level_id(level_id_or_index: Variant) -> StringName:
	var idx: int = get_level_index(level_id_or_index)
	if idx >= TOTAL_LEVELS:
		return &""
	return LEVEL_IDS[idx]


static func get_stage_script_path(level_id_or_index: Variant) -> String:
	var idx: int = get_level_index(level_id_or_index)
	return String(_LEVEL_SPECS[idx - 1]["script_path"])


static func _resolve_schema_id(const_key: String, fallback_id: StringName) -> StringName:
	var schema_res: Script = SchemasScript as Script
	if is_instance_valid(schema_res) and schema_res is Script:
		var const_map: Dictionary = schema_res.get_script_constant_map()
		if const_map.has(const_key):
			return SchemasScript.safe_string_name(const_map[const_key], fallback_id)
	return fallback_id


static func _collect_string_names(raw_list: Variant, extra_items: Array[StringName]) -> Array[StringName]:
	var out: Array[StringName] = []
	if raw_list is Array:
		var arr: Array = raw_list as Array
		for item_var: Variant in arr:
			var sn: StringName = SchemasScript.safe_string_name(item_var, &"")
			if sn != &"" and not out.has(sn):
				out.append(sn)
	for extra: StringName in extra_items:
		if extra != &"" and not out.has(extra):
			out.append(extra)
	return out


static func ensure_campaign_loadout_for_level(level_id_or_index: Variant, game_state: Node) -> void:
	if not (is_instance_valid(game_state) and game_state is Node):
		return

	var idx: int = get_level_index(level_id_or_index)
	var carbine_id: StringName = _resolve_schema_id(
		"WEAPON_PLASMA_CARBINE",
		SchemasScript.WEAPON_ZUCROW_CARBINE
	)
	var hover_micro_id: StringName = _resolve_schema_id(
		"VEHICLE_HOVER_MICRO",
		SchemasScript.VEH_SPIN_SCOOTER
	)

	var weapons_to_unlock: Array[StringName] = []
	var hacks_to_unlock: Array[StringName] = []
	var grenades_to_unlock: Array[StringName] = []
	var vehicles_to_unlock: Array[StringName] = []

	if idx >= 1:
		weapons_to_unlock.append(SchemasScript.WEAPON_COIL_NAILER)
	if idx >= 4:
		weapons_to_unlock.append(SchemasScript.WEAPON_CRYO_SCATTER)
	if idx >= 5:
		hacks_to_unlock.append(SchemasScript.HACK_SHORT_CIRCUIT)
		hacks_to_unlock.append(SchemasScript.HACK_OPTIC_BLIND)
	if idx >= 6:
		weapons_to_unlock.append(carbine_id)
	if idx >= 7:
		hacks_to_unlock.append(SchemasScript.HACK_IFF_FRENZY)
		grenades_to_unlock.append(SchemasScript.GRENADE_EMP)
	if idx >= 8:
		weapons_to_unlock.append(SchemasScript.WEAPON_LORENTZ_RAILGUN)
	if idx >= 9:
		hacks_to_unlock.append(SchemasScript.HACK_CAN_HIJACK)
		grenades_to_unlock.append(SchemasScript.GRENADE_THERMITE)
		vehicles_to_unlock.append(hover_micro_id)

	if game_state.has_method(&"unlock_weapon"):
		for wid: StringName in weapons_to_unlock:
			game_state.call(&"unlock_weapon", wid)

	if game_state.has_method(&"unlock_quickhack"):
		for hid: StringName in hacks_to_unlock:
			game_state.call(&"unlock_quickhack", hid)

	if game_state.has_method(&"unlock_grenade"):
		for gid: StringName in grenades_to_unlock:
			game_state.call(&"unlock_grenade", gid)

	if game_state.has_method(&"unlock_vehicle"):
		for vid: StringName in vehicles_to_unlock:
			game_state.call(&"unlock_vehicle", vid)

	var all_unlocked_weapons: Array[StringName] = _collect_string_names(
		game_state.get(&"unlocked_weapons"),
		weapons_to_unlock
	)
	var default_specs: Dictionary = SchemasScript.get_default_weapon_specs()
	for wid: StringName in all_unlocked_weapons:
		var default_mag: int = 18
		var default_reserve: int = 108
		if default_specs.has(wid):
			var spec_var: Variant = default_specs[wid]
			if is_instance_valid(spec_var) and spec_var is SchemasScript.WeaponSpec:
				var w_spec: SchemasScript.WeaponSpec = spec_var as SchemasScript.WeaponSpec
				default_mag = maxi(1, w_spec.mag_size)
				default_reserve = maxi(1, w_spec.max_reserve)

		var cur_mag: int = 0
		var cur_reserve: int = 0
		if game_state.has_method(&"get_weapon_ammo"):
			var ammo_var: Variant = game_state.call(&"get_weapon_ammo", wid)
			if ammo_var is Dictionary:
				var ammo_dict: Dictionary = ammo_var as Dictionary
				cur_mag = SchemasScript.safe_int(ammo_dict.get("mag", 0), 0)
				cur_reserve = SchemasScript.safe_int(ammo_dict.get("reserve", 0), 0)

		if cur_mag <= 0 or cur_reserve <= 0:
			var restored_mag: int = default_mag if cur_mag <= 0 else cur_mag
			var restored_reserve: int = default_reserve if cur_reserve <= 0 else cur_reserve
			if game_state.has_method(&"set_weapon_ammo"):
				game_state.call(&"set_weapon_ammo", wid, restored_mag, restored_reserve)

	if not all_unlocked_weapons.is_empty():
		var cur_weapon: StringName = SchemasScript.safe_string_name(
			game_state.get(&"active_weapon_id"),
			&""
		)
		var target_weapon: StringName = (
			cur_weapon
			if all_unlocked_weapons.has(cur_weapon)
			else all_unlocked_weapons[0]
		)
		if game_state.has_method(&"set_active_weapon"):
			game_state.call(&"set_active_weapon", target_weapon)
		else:
			game_state.set(&"active_weapon_id", target_weapon)

	var all_unlocked_hacks: Array[StringName] = _collect_string_names(
		game_state.get(&"unlocked_quickhacks"),
		hacks_to_unlock
	)
	if not all_unlocked_hacks.is_empty():
		var cur_hack: StringName = SchemasScript.safe_string_name(
			game_state.get(&"active_quickhack_id"),
			&""
		)
		var target_hack: StringName = (
			cur_hack
			if all_unlocked_hacks.has(cur_hack)
			else all_unlocked_hacks[0]
		)
		if game_state.has_method(&"set_active_quickhack"):
			game_state.call(&"set_active_quickhack", target_hack)
		else:
			game_state.set(&"active_quickhack_id", target_hack)

	if idx >= 7:
		var max_grenades: int = maxi(
			4,
			SchemasScript.safe_int(game_state.get(&"max_grenade_count"), 4)
		)
		game_state.set(&"max_grenade_count", max_grenades)
		game_state.set(&"grenade_count", max_grenades)

		var cur_grenade: StringName = SchemasScript.safe_string_name(
			game_state.get(&"active_grenade_id"),
			&""
		)
		var target_grenade: StringName = SchemasScript.GRENADE_EMP
		if idx >= 9:
			if (
				cur_grenade == SchemasScript.GRENADE_EMP
				or cur_grenade == SchemasScript.GRENADE_THERMITE
			):
				target_grenade = cur_grenade
			else:
				target_grenade = SchemasScript.GRENADE_THERMITE
		if game_state.has_method(&"set_active_grenade"):
			game_state.call(&"set_active_grenade", target_grenade)
		else:
			game_state.set(&"active_grenade_id", target_grenade)

	var max_hp_val: float = maxf(
		1.0,
		SchemasScript.safe_float(game_state.get(&"max_hp"), 100.0)
	)
	var max_armor_val: float = maxf(
		0.0,
		SchemasScript.safe_float(game_state.get(&"max_armor"), 100.0)
	)
	var cur_armor_val: float = clampf(
		SchemasScript.safe_float(game_state.get(&"armor"), 0.0),
		0.0,
		max_armor_val
	)
	var restored_armor: float = maxf(cur_armor_val, minf(50.0, max_armor_val))
	if game_state.has_method(&"set_health"):
		game_state.call(&"set_health", max_hp_val, restored_armor)
	else:
		game_state.set(&"hp", max_hp_val)
		game_state.set(&"armor", restored_armor)

	var max_ram_val: float = maxf(
		1.0,
		SchemasScript.safe_float(game_state.get(&"max_cyber_ram"), 8.0)
	)
	if game_state.has_method(&"set_cyber_ram"):
		game_state.call(&"set_cyber_ram", max_ram_val)
	else:
		game_state.set(&"cyber_ram", max_ram_val)
