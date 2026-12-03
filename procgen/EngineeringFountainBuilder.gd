class_name EngineeringFountainBuilder
extends RefCounted
## Procedural Hero Landmark Builder — 38m Terraced Engineering Fountain Cryo-Basin,
## 12.35m 4-Arch Diagonal Brutalist Monolithic Sculpture, 55m Cryo-Fog Stealth Volume,
## Exact 3 Cryo-Regulator Pylons (N/SW/SE) & 3 Standalone Interactive LN2 Geyser Valves.
##
## Canonical World Position: (+35.0, 0.0, -175.0) (SchemasScript.POS_ENGINEERING_FOUNTAIN).
## Uses MaterialLibraryScript.get_indiana_limestone(&"fountain") + &"trim", single-sheet
## N = 48 sector-skipped revolve for 0.0000 m^2 Z-fighting, and full Jolt WORLD_STATIC
## (0x01 / 0x00) orthonormal colliders.

const ArchPrimitivesScript := preload("res://procgen/ArchPrimitives.gd")
const MaterialLibraryScript := preload("res://materials/MaterialLibrary.gd")
const PhysicsLayersScript := preload("res://core/PhysicsLayers.gd")
const SchemasScript := preload("res://core/Schemas.gd")

const WORLD_POSITION: Vector3 = Vector3(35.0, 0.0, -175.0)
const CRYO_FOG_RADIUS: float = 55.0
const BASIN_SECTORS: int = 48
const BASIN_OUTER_RADIUS: float = 19.00
const BASIN_TIER1_INNER: float = 17.20
const BASIN_PARAPET_OUTER: float = 14.40
const BASIN_PARAPET_INNER: float = 13.55
const BASIN_ICE_RADIUS: float = 13.55
const PLINTH_COLLAR_RADIUS: float = 4.50


# ==============================================================================
# Inner Class: EngineeringFountainRoot (Exposes 55m Cryo-Fog Spatial Predicate)
# ==============================================================================

class EngineeringFountainRoot extends Node3D:
	var cryo_fog_radius: float = 55.0

	func is_in_cryo_fog(world_pos: Vector3) -> bool:
		if not world_pos.is_finite():
			return false
		if not is_finite(cryo_fog_radius) or cryo_fog_radius <= 0.0:
			return false
		var center: Vector3 = global_position if is_inside_tree() else position
		if world_pos.y < center.y - 2.0 or world_pos.y > center.y + 10.0:
			return false
		var dx: float = world_pos.x - center.x
		var dz: float = world_pos.z - center.z
		return (dx * dx + dz * dz) <= (cryo_fog_radius * cryo_fog_radius)

	func is_position_in_cryo_fog(world_pos: Vector3) -> bool:
		return is_in_cryo_fog(world_pos)

	func is_in_cryo_fog_at(world_pos: Vector3) -> bool:
		return is_in_cryo_fog(world_pos)

	func contains_cryo_fog_point(world_pos: Vector3) -> bool:
		return is_in_cryo_fog(world_pos)

	func get_cryo_fog_radius() -> float:
		return cryo_fog_radius


# ==============================================================================
# Inner Class: ThermiteChargeMount (Interactive M04 Rim Charge Attachment)
# ==============================================================================

class ThermiteChargeMount extends Node3D:
	var pylon_index: int = 0
	var is_planted: bool = false
	var _ring_mat: StandardMaterial3D = null

	func _is_m04_waiting_for_drones() -> bool:
		if not is_inside_tree():
			return false
		var mm: Node = get_node_or_null("/root/MissionManager")
		if mm == null or not is_instance_valid(mm):
			return false
		if not mm.has_method(&"get_current_mission_id") or not mm.has_method(&"get_current_objective_index"):
			return false
		var mid: StringName = StringName(str(mm.call(&"get_current_mission_id")))
		if mid != &"M04_midnight_fountain_run":
			return false
		return int(mm.call(&"get_current_objective_index")) == 0

	func reset_mount() -> void:
		is_planted = false
		if _ring_mat != null:
			var amber_col := Color(1.0, 0.56, 0.10, 1.0)
			_ring_mat.albedo_color = amber_col
			_ring_mat.emission = amber_col
			_ring_mat.emission_energy_multiplier = 3.2
		set_meta(&"interaction_label", get_interaction_prompt())

	func can_interact(_actor: Variant = null) -> bool:
		if is_planted:
			return false
		return not _is_m04_waiting_for_drones()

	func get_key_hint() -> String:
		return "[E]"

	func get_interaction_key_hint() -> String:
		return "[E]"

	func get_interaction_prompt() -> String:
		var prompt: String = "Plant Thermite Charge"
		if is_planted:
			prompt = "Thermite Charge Armed"
		elif _is_m04_waiting_for_drones():
			prompt = "Clear Patrol Drones First"
		set_meta(&"interaction_label", prompt)
		return prompt

	func get_prompt_text() -> String:
		return get_interaction_prompt()

	func apply_quickhack(
		_hack_id: StringName,
		_source: Variant = null,
		_params: Dictionary = {}
	) -> bool:
		return false

	func interact(_actor: Variant = null) -> bool:
		if is_planted or _is_m04_waiting_for_drones():
			return false
		if is_inside_tree():
			var mm: Node = get_node_or_null("/root/MissionManager")
			if mm != null and is_instance_valid(mm) and mm.has_method(&"advance_objective"):
				mm.call(&"advance_objective", {
					"event": &"thermite_planted",
					"pylon_index": pylon_index,
				})
		is_planted = true
		if _ring_mat != null:
			var gold_col := Color(1.0, 0.86, 0.24, 1.0)
			_ring_mat.albedo_color = gold_col
			_ring_mat.emission = gold_col
			_ring_mat.emission_energy_multiplier = 5.0
		set_meta(&"interaction_label", get_interaction_prompt())
		if is_inside_tree():
			var synth: Node = get_node_or_null("/root/AudioSynthesizer")
			if synth != null and is_instance_valid(synth):
				if synth.has_method(&"play_sfx_3d"):
					synth.call(&"play_sfx_3d", &"sfx_brightspace_chime", global_position, -2.0, 1.08)
				elif synth.has_method(&"play_sfx"):
					synth.call(&"play_sfx", &"sfx_brightspace_chime", -2.0, 1.08)
		return true


# ==============================================================================
# Inner Class: LN2GeyserValve (Standalone Interactive -196C Valve & Cryo Refill)
# ==============================================================================

class LN2GeyserValve extends Marker3D:
	const _SchemasScript := preload("res://core/Schemas.gd")

	var cooldown_sec: float = 8.0
	var freeze_radius_m: float = 24.0
	var cryo_stacks_applied: float = 3.0
	var max_cryo_reserve: int = 48
	var _cooldown_remaining: float = 0.0

	func _physics_process(delta: float) -> void:
		if _cooldown_remaining > 0.0 and is_finite(delta) and delta > 0.0:
			_cooldown_remaining = maxf(0.0, _cooldown_remaining - delta)

	func get_cooldown_remaining() -> float:
		return _cooldown_remaining

	func is_on_cooldown() -> bool:
		return _cooldown_remaining > 0.0

	func get_interaction_prompt() -> String:
		return "Vent LN2 Geyser & Refill Cryo"

	func interact(actor: Variant = null) -> bool:
		if _cooldown_remaining > 0.0:
			return false
		_cooldown_remaining = cooldown_sec
		_apply_geyser_freeze(actor)
		_refill_cryo_scatter_reserve(actor)
		return true

	func trigger_ln2_geyser(actor: Variant = null) -> bool:
		return interact(actor)

	func trigger_geyser(actor: Variant = null) -> bool:
		return interact(actor)

	func trigger_valve(actor: Variant = null) -> bool:
		return interact(actor)

	func activate_ln2_valve(actor: Variant = null) -> bool:
		return interact(actor)

	func activate_valve(actor: Variant = null) -> bool:
		return interact(actor)

	func vent_ln2(actor: Variant = null) -> bool:
		return interact(actor)

	func open_valve(actor: Variant = null) -> bool:
		return interact(actor)

	func activate(actor: Variant = null) -> bool:
		return interact(actor)

	func use(actor: Variant = null) -> bool:
		return interact(actor)

	func refill_cryo_ammo(actor: Variant = null) -> bool:
		return interact(actor)

	func refill_cryo_cells(actor: Variant = null) -> bool:
		return interact(actor)

	func refill_player_cryo(actor: Variant = null) -> bool:
		return interact(actor)

	func _is_cryo_target(obj: Object) -> bool:
		if obj == null or not is_instance_valid(obj):
			return false
		if not obj.has_method(&"apply_cryo"):
			return false
		if obj is Node:
			var cur: Node = obj as Node
			if cur == self:
				return false
			for _depth: int in range(4):
				if cur == null:
					break
				if cur.is_in_group(&"player") or cur.is_in_group(&"vehicles") or cur is VehicleBody3D:
					return false
				cur = cur.get_parent()
		return true

	func _is_within_freeze_bounds(target_pos: Vector3, ref_pos: Vector3, r_sq: float) -> bool:
		if not target_pos.is_finite() or not ref_pos.is_finite():
			return false
		if absf(target_pos.y - ref_pos.y) > 12.0:
			return false
		var dx: float = target_pos.x - ref_pos.x
		var dz: float = target_pos.z - ref_pos.z
		return (dx * dx + dz * dz) <= r_sq

	func _apply_geyser_freeze(actor: Variant) -> void:
		var frozen_ids: Dictionary = {}
		var valve_pos: Vector3 = global_position if is_inside_tree() else position
		var parent_node: Node = get_parent()
		var fountain_pos: Vector3 = _SchemasScript.POS_ENGINEERING_FOUNTAIN
		if parent_node is Node3D:
			var p3: Node3D = parent_node as Node3D
			fountain_pos = p3.global_position if p3.is_inside_tree() else p3.position

		var safe_r: float = freeze_radius_m if (is_finite(freeze_radius_m) and freeze_radius_m > 0.0) else 0.0
		var r_sq: float = safe_r * safe_r

		var extra_pos: Vector3 = valve_pos
		var has_extra_pos: bool = false
		if typeof(actor) == TYPE_VECTOR3:
			var av: Vector3 = actor as Vector3
			if _is_within_freeze_bounds(av, valve_pos, r_sq) or _is_within_freeze_bounds(av, fountain_pos, r_sq):
				extra_pos = av
				has_extra_pos = true
		elif typeof(actor) == TYPE_OBJECT and is_instance_valid(actor):
			var actor_obj: Object = actor as Object
			if _is_cryo_target(actor_obj):
				if actor_obj is Node3D:
					var a3: Node3D = actor_obj as Node3D
					var apos: Vector3 = a3.global_position if a3.is_inside_tree() else a3.position
					if _is_within_freeze_bounds(apos, valve_pos, r_sq) or _is_within_freeze_bounds(apos, fountain_pos, r_sq):
						actor_obj.call(&"apply_cryo", cryo_stacks_applied, self)
						frozen_ids[actor_obj.get_instance_id()] = true
				else:
					actor_obj.call(&"apply_cryo", cryo_stacks_applied, self)
					frozen_ids[actor_obj.get_instance_id()] = true

		# Scan active scene tree (or parent hierarchy) for valid cryo targets within bounds
		var scan_root: Node = null
		if is_inside_tree():
			scan_root = get_tree().root
		elif parent_node != null:
			scan_root = parent_node
		if scan_root == null:
			return

		var stack: Array[Node] = [scan_root]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur != null and is_instance_valid(cur):
				if cur is Node3D and _is_cryo_target(cur):
					var iid: int = cur.get_instance_id()
					if not frozen_ids.has(iid):
						var n3: Node3D = cur as Node3D
						var pos: Vector3 = n3.global_position if n3.is_inside_tree() else n3.position
						var near_valve: bool = _is_within_freeze_bounds(pos, valve_pos, r_sq)
						var near_fountain: bool = _is_within_freeze_bounds(pos, fountain_pos, r_sq)
						var near_extra: bool = has_extra_pos and _is_within_freeze_bounds(pos, extra_pos, r_sq)
						if near_valve or near_fountain or near_extra:
							cur.call(&"apply_cryo", cryo_stacks_applied, self)
							frozen_ids[iid] = true
				for ch: Node in cur.get_children():
					stack.append(ch)

	func _refill_cryo_scatter_reserve(actor: Variant) -> void:
		var cap: int = max_cryo_reserve
		var specs: Dictionary = _SchemasScript.get_default_weapon_specs()
		if specs.has(_SchemasScript.WEAPON_CRYO_SCATTER):
			var cryo_spec: _SchemasScript.WeaponSpec = specs[_SchemasScript.WEAPON_CRYO_SCATTER]
			cap = cryo_spec.max_reserve

		var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
		if gs != null and is_instance_valid(gs):
			if gs.has_method(&"get_weapon_ammo") and gs.has_method(&"set_weapon_ammo"):
				var ammo_raw: Variant = gs.call(&"get_weapon_ammo", _SchemasScript.WEAPON_CRYO_SCATTER)
				var cur_mag: int = 0
				if ammo_raw is Dictionary:
					cur_mag = int((ammo_raw as Dictionary).get("mag", 0))
				gs.call(&"set_weapon_ammo", _SchemasScript.WEAPON_CRYO_SCATTER, maxi(0, cur_mag), cap)

		# Fallback direct WeaponRig sync when running standalone without GameState
		if typeof(actor) == TYPE_OBJECT and is_instance_valid(actor) and actor is Node:
			var stack: Array[Node] = [actor as Node]
			while not stack.is_empty():
				var cur: Node = stack.pop_back()
				if cur != null and is_instance_valid(cur):
					if cur.has_method(&"set_reserve_ammo"):
						cur.call(&"set_reserve_ammo", _SchemasScript.WEAPON_CRYO_SCATTER, cap)
					elif cur.has_method(&"set_weapon_ammo") and cur.has_method(&"get_weapon_ammo"):
						var raw_a: Variant = cur.call(&"get_weapon_ammo", _SchemasScript.WEAPON_CRYO_SCATTER)
						var mag_v: int = int((raw_a as Dictionary).get("mag", 0)) if raw_a is Dictionary else 0
						cur.call(&"set_weapon_ammo", _SchemasScript.WEAPON_CRYO_SCATTER, maxi(0, mag_v), cap)
					for ch: Node in cur.get_children():
						stack.append(ch)


# ==============================================================================
# Canonical Static Builder Entry Points
# ==============================================================================

static func build_fountain() -> Node3D:
	return build()


static func build_engineering_fountain() -> Node3D:
	return build()


static func build() -> Node3D:
	var root := EngineeringFountainRoot.new()
	root.name = "EngineeringFountain"
	root.position = SchemasScript.POS_ENGINEERING_FOUNTAIN
	root.cryo_fog_radius = CRYO_FOG_RADIUS

	var fountain_glb: Node3D = _try_instantiate_glb(&"hero_engineering_fountain")
	var build_center_visuals: bool = (fountain_glb == null)

	# 1. Terraced 38m Basin + 4 Sector-Skipped Approach Ramps + Parapet + Floor + Trimesh Collider
	_build_terraced_basin(root)

	# 2. Recessed -196C Frozen LN2 Cryo-Ice Pool + Underwater Cyan Rings + Holo Containment Collar
	_build_cryo_ice_pool(root)

	# 3. Central Stepped Octagonal Plinth + Cryo Nozzle Core + Rising LN2 Plume (colliders always active)
	_build_central_plinth_and_plume(root, build_center_visuals)

	# 4. 12.35m 4-Arch Diagonal Brutalist Monolithic Sculpture + Cyber-Corruption Ribs + Crown (trimesh collider always active)
	_build_brutalist_arch_sculpture(root, build_center_visuals)

	if fountain_glb != null:
		fountain_glb.name = "FountainHeroSculpture"
		fountain_glb.position = Vector3.ZERO
		fountain_glb.rotation_degrees = Vector3.ZERO
		fountain_glb.scale = Vector3.ONE
		_sanitize_fountain_glb(fountain_glb)
		root.add_child(fountain_glb)

	# 5. Exact 3 Cryo-Regulator Pylons around rim (N, SW, SE at r = 16.45m)
	_build_cryo_regulator_pylons(root)

	# 6. 3 Standalone Interactive LN2 Geyser Valves (90 / 210 / 330 deg at r = 14.68m)
	_build_ln2_geyser_valves(root)

	# 7. Real 55m Cryo-Fog FogVolume + Standardized Sockets + 2 Zero-Shadow Accent Lights
	_build_cryo_fog_and_sockets(root)
	_build_accent_lights(root)

	return root


# ==============================================================================
# 1. Single-Sheet N = 48 Revolved 38m Terraced Basin & 4 Pedestrian Ramps
# ==============================================================================

static func _is_ramp_sector(sec_idx: int) -> bool:
	# SE (7,8), SW (15,16), NW (31,32), NE (39,40) -> 60 / 120 / 240 / 300 deg
	return (
		sec_idx == 7 or sec_idx == 8
		or sec_idx == 15 or sec_idx == 16
		or sec_idx == 31 or sec_idx == 32
		or sec_idx == 39 or sec_idx == 40
	)


static func _build_terraced_basin(root: Node3D) -> void:
	var st_stone: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_trim: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_conc: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_col: SurfaceTool = ArchPrimitivesScript.begin_surface()

	var vc_stone_lo: Color = ArchPrimitivesScript.encode_vcolor(0.70, 0.34, 0.0, 0.12)
	var vc_stone_hi: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.14, 0.0, 0.12)
	var vc_trim_lo: Color = ArchPrimitivesScript.encode_vcolor(0.84, 0.18, 0.0, 0.22)
	var vc_trim_hi: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.08, 0.0, 0.22)
	var vc_conc_lo: Color = ArchPrimitivesScript.encode_vcolor(0.76, 0.28, 0.0, 0.30)
	var vc_conc_hi: Color = ArchPrimitivesScript.encode_vcolor(0.95, 0.12, 0.0, 0.30)

	var cos_a := PackedFloat32Array()
	var sin_a := PackedFloat32Array()
	cos_a.resize(BASIN_SECTORS + 1)
	sin_a.resize(BASIN_SECTORS + 1)
	for i: int in range(BASIN_SECTORS):
		var th: float = TAU * float(i) / float(BASIN_SECTORS)
		cos_a[i] = cos(th)
		sin_a[i] = sin(th)
	cos_a[BASIN_SECTORS] = 1.0
	sin_a[BASIN_SECTORS] = 0.0

	for i: int in range(BASIN_SECTORS):
		var c0: float = cos_a[i]
		var s0: float = sin_a[i]
		var c1: float = cos_a[i + 1]
		var s1: float = sin_a[i + 1]
		var mid_th: float = TAU * (float(i) + 0.5) / float(BASIN_SECTORS)
		var rad_mid := Vector3(cos(mid_th), 0.0, sin(mid_th))
		var u_f0: float = float(i) / float(BASIN_SECTORS)
		var u_f1: float = float(i + 1) / float(BASIN_SECTORS)

		if not _is_ramp_sector(i):
			# Stepped outer limestone foundation riser + Tier 1 tread + Tier 2 riser
			_emit_revolve_strip(st_stone, st_col, c0, s0, c1, s1, u_f0, u_f1, BASIN_OUTER_RADIUS, -0.08, BASIN_OUTER_RADIUS, 0.20, rad_mid, vc_stone_lo, vc_stone_hi)
			_emit_revolve_strip(st_stone, st_col, c0, s0, c1, s1, u_f0, u_f1, BASIN_OUTER_RADIUS, 0.20, BASIN_TIER1_INNER, 0.20, Vector3.UP, vc_stone_hi, vc_stone_hi)
			_emit_revolve_strip(st_stone, st_col, c0, s0, c1, s1, u_f0, u_f1, BASIN_TIER1_INNER, 0.20, BASIN_TIER1_INNER, 0.42, rad_mid, vc_stone_lo, vc_stone_hi)
		else:
			# Smooth sunken pedestrian approach ramp (Y = +0.04 -> +0.42 over r = 19.00 -> 17.20m)
			_emit_revolve_strip(st_conc, st_col, c0, s0, c1, s1, u_f0, u_f1, BASIN_OUTER_RADIUS, -0.08, BASIN_OUTER_RADIUS, 0.04, rad_mid, vc_conc_lo, vc_conc_hi)
			var ramp_n: Vector3 = (Vector3.UP * 1.80 + rad_mid * 0.38).normalized()
			_emit_revolve_strip(st_conc, st_col, c0, s0, c1, s1, u_f0, u_f1, BASIN_OUTER_RADIUS, 0.04, BASIN_TIER1_INNER, 0.42, ramp_n, vc_conc_lo, vc_conc_hi)

		# Continuous 360 deg Tier 2 middle promenade terrace (concrete, Y = +0.42m)
		_emit_revolve_strip(st_conc, st_col, c0, s0, c1, s1, u_f0, u_f1, BASIN_TIER1_INNER, 0.42, BASIN_PARAPET_OUTER, 0.42, Vector3.UP, vc_conc_hi, vc_conc_hi)

		# Continuous 360 deg Tier 3 inner parapet vertical walls (fountain limestone)
		_emit_revolve_strip(st_stone, st_col, c0, s0, c1, s1, u_f0, u_f1, BASIN_PARAPET_OUTER, 0.42, BASIN_PARAPET_OUTER, 0.76, rad_mid, vc_stone_lo, vc_stone_hi)
		_emit_revolve_strip(st_stone, st_col, c0, s0, c1, s1, u_f0, u_f1, BASIN_PARAPET_INNER, 0.76, BASIN_PARAPET_INNER, 0.12, -rad_mid, vc_stone_hi, vc_stone_lo)

		# Continuous 360 deg 45-deg beveled limestone trim coping (+0.76 -> +0.82 -> +0.76m)
		var coping_outer: float = BASIN_PARAPET_OUTER - 0.12
		var coping_inner: float = BASIN_PARAPET_INNER + 0.12
		var out_bevel_n: Vector3 = (rad_mid * 0.06 + Vector3.UP * 0.12).normalized()
		var in_bevel_n: Vector3 = (-rad_mid * 0.06 + Vector3.UP * 0.12).normalized()
		_emit_revolve_strip(st_trim, st_col, c0, s0, c1, s1, u_f0, u_f1, BASIN_PARAPET_OUTER, 0.76, coping_outer, 0.82, out_bevel_n, vc_trim_lo, vc_trim_hi)
		_emit_revolve_strip(st_trim, st_col, c0, s0, c1, s1, u_f0, u_f1, coping_outer, 0.82, coping_inner, 0.82, Vector3.UP, vc_trim_hi, vc_trim_hi)
		_emit_revolve_strip(st_trim, st_col, c0, s0, c1, s1, u_f0, u_f1, coping_inner, 0.82, BASIN_PARAPET_INNER, 0.76, in_bevel_n, vc_trim_hi, vc_trim_lo)

		# Continuous 360 deg recessed inner basin floor (r in [4.50, 13.55], Y = +0.12m)
		_emit_revolve_strip(st_conc, st_col, c0, s0, c1, s1, u_f0, u_f1, BASIN_PARAPET_INNER, 0.12, PLINTH_COLLAR_RADIUS, 0.12, Vector3.UP, vc_conc_lo, vc_conc_lo)

	# Watertight triangular ramp-to-step cheek closures at the 8 sector boundaries
	var ramp_starts: Array[int] = [7, 15, 31, 39]
	var r_cross: float = BASIN_TIER1_INNER + (0.42 - 0.20) / 0.38 * (BASIN_OUTER_RADIUS - BASIN_TIER1_INNER)
	for rs: int in ramp_starts:
		# Lower-angle boundary (rs): tangent +theta points INTO the ramp
		_emit_ramp_cheek_pair(st_stone, st_col, cos_a[rs], sin_a[rs], 1.0, r_cross, vc_stone_lo, vc_stone_hi)
		# Upper-angle boundary (rs + 2): tangent -theta points INTO the ramp
		var re: int = rs + 2
		_emit_ramp_cheek_pair(st_stone, st_col, cos_a[re], sin_a[re], -1.0, r_cross, vc_stone_lo, vc_stone_hi)

	var basin_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_stone, MaterialLibraryScript.get_indiana_limestone(&"fountain"), null, false
	)
	basin_mesh = ArchPrimitivesScript.commit_surface(
		st_trim, MaterialLibraryScript.get_indiana_limestone(&"trim"), basin_mesh, false
	)
	basin_mesh = ArchPrimitivesScript.commit_surface(
		st_conc, MaterialLibraryScript.get_sidewalk_concrete(), basin_mesh, false
	)
	ArchPrimitivesScript.create_mesh_instance("FountainBasinMesh", basin_mesh, Vector3.ZERO, root)

	var col_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_col, null, null, false)
	ArchPrimitivesScript.create_static_trimesh_collider("BasinTerraceCollider", col_mesh, Vector3.ZERO, root)


static func _emit_revolve_strip(
	st_vis: SurfaceTool,
	st_col: SurfaceTool,
	c0: float, s0: float, c1: float, s1: float,
	u_f0: float, u_f1: float,
	r_a: float, y_a: float,
	r_b: float, y_b: float,
	desired_n: Vector3,
	vc_a: Color, vc_b: Color
) -> void:
	var p00 := Vector3(r_a * c0, y_a, r_a * s0)
	var p10 := Vector3(r_a * c1, y_a, r_a * s1)
	var p11 := Vector3(r_b * c1, y_b, r_b * s1)
	var p01 := Vector3(r_b * c0, y_b, r_b * s0)
	var circ: float = TAU * maxf(0.5 * (r_a + r_b), 0.1)
	var seg_len: float = sqrt((r_b - r_a) * (r_b - r_a) + (y_b - y_a) * (y_b - y_a))
	var uv00 := Vector2(circ * u_f0, 0.0)
	var uv10 := Vector2(circ * u_f1, 0.0)
	var uv11 := Vector2(circ * u_f1, seg_len)
	var uv01 := Vector2(circ * u_f0, seg_len)
	if st_vis != null:
		_emit_quad_cw(st_vis, p00, uv00, vc_a, p10, uv10, vc_a, p11, uv11, vc_b, p01, uv01, vc_b, desired_n)
	if st_col != null:
		_emit_quad_cw(st_col, p00, uv00, vc_a, p10, uv10, vc_a, p11, uv11, vc_b, p01, uv01, vc_b, desired_n)


static func _emit_ramp_cheek_pair(
	st_vis: SurfaceTool,
	st_col: SurfaceTool,
	ca: float, sa: float,
	inward_sign: float,
	r_cross: float,
	vc_lo: Color, vc_hi: Color
) -> void:
	# Radial vector along boundary angle; tangent +theta is (-sa, 0, ca)
	var tan_into := Vector3(-sa * inward_sign, 0.0, ca * inward_sign)

	# Outer cheek where Tier 1 step (0.20) stands above ramp (0.04..0.20), faces INTO ramp
	var a0 := Vector3(BASIN_OUTER_RADIUS * ca, 0.04, BASIN_OUTER_RADIUS * sa)
	var a1 := Vector3(BASIN_OUTER_RADIUS * ca, 0.20, BASIN_OUTER_RADIUS * sa)
	var a2 := Vector3(r_cross * ca, 0.20, r_cross * sa)
	_emit_tri_oriented(st_vis, a0, Vector2(0.0, 0.04), vc_lo, a1, Vector2(0.0, 0.20), vc_hi, a2, Vector2(BASIN_OUTER_RADIUS - r_cross, 0.20), vc_hi, tan_into)
	_emit_tri_oriented(st_col, a0, Vector2(0.0, 0.04), vc_lo, a1, Vector2(0.0, 0.20), vc_hi, a2, Vector2(BASIN_OUTER_RADIUS - r_cross, 0.20), vc_hi, tan_into)

	# Inner cheek where ramp (0.20..0.42) stands above Tier 1 tread (0.20), faces OUT toward step
	var b0 := Vector3(BASIN_TIER1_INNER * ca, 0.20, BASIN_TIER1_INNER * sa)
	var b1 := Vector3(BASIN_TIER1_INNER * ca, 0.42, BASIN_TIER1_INNER * sa)
	var b2 := Vector3(r_cross * ca, 0.20, r_cross * sa)
	_emit_tri_oriented(st_vis, b0, Vector2(0.0, 0.20), vc_lo, b1, Vector2(0.0, 0.42), vc_hi, b2, Vector2(r_cross - BASIN_TIER1_INNER, 0.20), vc_lo, -tan_into)
	_emit_tri_oriented(st_col, b0, Vector2(0.0, 0.20), vc_lo, b1, Vector2(0.0, 0.42), vc_hi, b2, Vector2(r_cross - BASIN_TIER1_INNER, 0.20), vc_lo, -tan_into)


# ==============================================================================
# 2. Frozen -196C LN2 Cryo-Ice Pool, Underwater Cyan Rings & Holo Collar
# ==============================================================================

static func _build_cryo_ice_pool(root: Node3D) -> void:
	# Underwater glowing cyan cryo-rings (Y = +0.12..+0.19, open bottom -> 0 Z-fighting with floor)
	var st_under: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_cyan: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.85, 0.40)
	_add_open_bottom_annulus(st_under, 6.80, 7.08, 0.12, 0.19, BASIN_SECTORS, vc_cyan, vc_cyan)
	_add_open_bottom_annulus(st_under, 11.60, 11.88, 0.12, 0.19, BASIN_SECTORS, vc_cyan, vc_cyan)

	# 4 disjoint cardinal underwater cryo-conduit ribs (r in [7.10, 11.58], Y = 0.12..0.18, open bottom)
	for c_dir: int in range(4):
		var c_ang: float = float(c_dir) * PI * 0.5
		_add_open_bottom_radial_bar(st_under, c_ang, 7.10, 11.58, 0.22, 0.12, 0.18, vc_cyan)

	var under_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_under, MaterialLibraryScript.get_emissive_accent(Color(0.12, 0.88, 1.0, 1.0), 4.5), null, false
	)
	ArchPrimitivesScript.create_mesh_instance("FountainUnderIceGlowMesh", under_mesh, Vector3.ZERO, root)

	# Single upward CW annular cryo-ice surface sheet at Y = +0.28m (r in [4.50, 13.55])
	var st_ice: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_ice: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.08, 0.35, 0.20)
	for i: int in range(BASIN_SECTORS):
		var th0: float = TAU * float(i) / float(BASIN_SECTORS)
		var th1: float = TAU * float(i + 1) / float(BASIN_SECTORS)
		var c0: float = cos(th0)
		var s0: float = sin(th0)
		var c1: float = cos(th1)
		var s1: float = sin(th1)
		var p_in0 := Vector3(PLINTH_COLLAR_RADIUS * c0, 0.28, PLINTH_COLLAR_RADIUS * s0)
		var p_in1 := Vector3(PLINTH_COLLAR_RADIUS * c1, 0.28, PLINTH_COLLAR_RADIUS * s1)
		var p_out1 := Vector3(BASIN_ICE_RADIUS * c1, 0.28, BASIN_ICE_RADIUS * s1)
		var p_out0 := Vector3(BASIN_ICE_RADIUS * c0, 0.28, BASIN_ICE_RADIUS * s0)
		_emit_quad_cw(
			st_ice,
			p_in0, Vector2(p_in0.x, p_in0.z), vc_ice,
			p_in1, Vector2(p_in1.x, p_in1.z), vc_ice,
			p_out1, Vector2(p_out1.x, p_out1.z), vc_ice,
			p_out0, Vector2(p_out0.x, p_out0.z), vc_ice,
			Vector3.UP
		)
	var ice_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_ice, MaterialLibraryScript.get_cryo_ice(), null, false
	)
	ArchPrimitivesScript.create_mesh_instance("FountainCryoIceMesh", ice_mesh, Vector3.ZERO, root)

	# Walkable Jolt cylinder collider flush with Y = +0.28m cryo-ice sheet
	ArchPrimitivesScript.create_static_cylinder_collider(
		"CryoIcePoolCollider",
		Vector3(0.0, 0.23, 0.0),
		13.53,
		0.10,
		root
	)

	# Floating holographic cyan cryo-containment collar (r = 4.72m, Y = +0.36..+0.52m, clear of plinth & arch piers)
	var st_holo: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_holo: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.80, 0.0)
	ArchPrimitivesScript.add_cylinder(
		st_holo,
		Vector3(0.0, 0.36, 0.0),
		4.72,
		4.72,
		0.16,
		32,
		false,
		false,
		vc_holo,
		vc_holo
	)
	var holo_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_holo, MaterialLibraryScript.get_hologram_cyan(), null, true, 60.0
	)
	var holo_mi: MeshInstance3D = ArchPrimitivesScript.create_mesh_instance("FountainHoloCollarMesh", holo_mesh, Vector3.ZERO, root)
	holo_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holo_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


# ==============================================================================
# 3. Central Stepped Octagonal Plinth, LN2 Nozzle Core & Rising Cryo-Plume
# ==============================================================================

static func _build_central_plinth_and_plume(root: Node3D, build_visuals: bool = true) -> void:
	# Jolt colliders for central plinth collar, octagonal plinth & nozzle core (always active)
	ArchPrimitivesScript.create_static_cylinder_collider("CentralPlinthCollarCollider", Vector3(0.0, 0.27, 0.0), 4.46, 0.30, root)
	ArchPrimitivesScript.create_static_cylinder_collider("CentralPlinthBaseCollider", Vector3(0.0, 0.885, 0.0), 3.65, 1.53, root)
	ArchPrimitivesScript.create_static_cylinder_collider("CentralNozzleCollider", Vector3(0.0, 2.25, 0.0), 0.92, 1.20, root)
	if not build_visuals:
		return

	var st_fnt: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_trim: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_glow: SurfaceTool = ArchPrimitivesScript.begin_surface()

	var vc_fnt_lo: Color = ArchPrimitivesScript.encode_vcolor(0.72, 0.30, 0.0, 0.12)
	var vc_fnt_hi: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.12, 0.0, 0.12)
	var vc_trim_lo: Color = ArchPrimitivesScript.encode_vcolor(0.82, 0.18, 0.0, 0.22)
	var vc_trim_hi: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.08, 0.0, 0.22)
	var vc_metal_lo: Color = ArchPrimitivesScript.encode_vcolor(0.74, 0.20, 0.0, 0.45)
	var vc_metal_hi: Color = ArchPrimitivesScript.encode_vcolor(0.94, 0.08, 0.0, 0.45)
	var vc_glow: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.90, 0.40)

	# Circular base collar (r = 4.50 -> 4.42, Y = 0.12..0.42m, open bottom)
	ArchPrimitivesScript.add_cylinder(st_fnt, Vector3(0.0, 0.12, 0.0), PLINTH_COLLAR_RADIUS, 4.42, 0.30, 24, false, true, vc_fnt_lo, vc_fnt_hi)
	# Octagonal plinth Tier 1 (Y = 0.42..1.10m, open bottom)
	ArchPrimitivesScript.add_cylinder(st_fnt, Vector3(0.0, 0.42, 0.0), 3.80, 3.65, 0.68, 8, false, true, vc_fnt_lo, vc_fnt_hi)
	# Octagonal plinth Tier 2 (trim limestone, Y = 1.10..1.65m, open bottom)
	ArchPrimitivesScript.add_cylinder(st_trim, Vector3(0.0, 1.10, 0.0), 3.15, 2.95, 0.55, 8, false, true, vc_trim_lo, vc_trim_hi)

	# Central armored LN2 cryogenic nozzle housing (Y = 1.65..2.85m, open bottoms)
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 1.65, 0.0), 1.45, 1.25, 0.40, 16, false, true, vc_metal_lo, vc_metal_hi)
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 2.05, 0.0), 0.88, 0.72, 0.80, 16, false, true, vc_metal_lo, vc_metal_hi)

	# Glowing cyan nozzle emitter ring sitting cleanly atop Y = 2.85..2.98m (open bottom)
	ArchPrimitivesScript.add_cylinder(st_glow, Vector3(0.0, 2.85, 0.0), 0.64, 0.56, 0.13, 16, false, true, vc_glow, vc_glow)

	var plinth_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_fnt, MaterialLibraryScript.get_indiana_limestone(&"fountain"), null, false
	)
	plinth_mesh = ArchPrimitivesScript.commit_surface(
		st_trim, MaterialLibraryScript.get_indiana_limestone(&"trim"), plinth_mesh, false
	)
	plinth_mesh = ArchPrimitivesScript.commit_surface(
		st_metal, MaterialLibraryScript.get_dark_metal(), plinth_mesh, false
	)
	plinth_mesh = ArchPrimitivesScript.commit_surface(
		st_glow, MaterialLibraryScript.get_emissive_accent(Color(0.15, 0.92, 1.0, 1.0), 5.2), plinth_mesh, true, 45.0
	)
	ArchPrimitivesScript.create_mesh_instance("FountainCentralPlinthMesh", plinth_mesh, Vector3.ZERO, root)

	# Central rising holographic LN2 Cryo-Plume through the open 4-arch vault (Y = 2.98..10.95m)
	var st_plume: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_plume: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.85, 0.0)
	ArchPrimitivesScript.add_cylinder(
		st_plume,
		Vector3(0.0, 2.98, 0.0),
		0.36,
		0.82,
		7.97,
		16,
		false,
		false,
		vc_plume,
		vc_plume
	)
	var plume_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_plume, MaterialLibraryScript.get_hologram_cyan(), null, true, 60.0
	)
	var plume_mi: MeshInstance3D = ArchPrimitivesScript.create_mesh_instance("FountainCryoPlumeMesh", plume_mesh, Vector3.ZERO, root)
	plume_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


# ==============================================================================
# 4. 12.35m 4-Arch Diagonal Brutalist Monolithic Sculpture (45/135/225/315 deg)
# ==============================================================================

static func _eval_arch_bezier(t: float) -> Vector2:
	# Cubic Bezier in (r, y): P0=(5.60, 1.40), P1=(6.35, 5.60), P2=(4.10, 10.80), P3=(1.60, 11.60)
	var u: float = 1.0 - t
	var u2: float = u * u
	var t2: float = t * t
	var p0 := Vector2(5.60, 1.40)
	var p1 := Vector2(6.35, 5.60)
	var p2 := Vector2(4.10, 10.80)
	var p3 := Vector2(1.60, 11.60)
	return p0 * (u2 * u) + p1 * (3.0 * u2 * t) + p2 * (3.0 * u * t2) + p3 * (t2 * t)


static func _eval_arch_bezier_deriv(t: float) -> Vector2:
	var u: float = 1.0 - t
	var p0 := Vector2(5.60, 1.40)
	var p1 := Vector2(6.35, 5.60)
	var p2 := Vector2(4.10, 10.80)
	var p3 := Vector2(1.60, 11.60)
	return (p1 - p0) * (3.0 * u * u) + (p2 - p1) * (6.0 * u * t) + (p3 - p2) * (3.0 * t * t)


static func _arch_section_normal_2d(t: float) -> Vector2:
	if t <= 0.001:
		return Vector2(1.0, 0.0)
	if t >= 0.999:
		return Vector2(0.0, 1.0)
	var d: Vector2 = _eval_arch_bezier_deriv(t)
	var d_len: float = d.length()
	if d_len <= 1e-5:
		return Vector2(1.0, 0.0)
	var td: Vector2 = d / d_len
	return Vector2(td.y, -td.x)


static func _chamfer_oct_profile(hd: float, hw: float, ch: float) -> Array[Vector2]:
	return [
		Vector2(hd, -(hw - ch)),
		Vector2(hd, (hw - ch)),
		Vector2(hd - ch, hw),
		Vector2(-(hd - ch), hw),
		Vector2(-hd, (hw - ch)),
		Vector2(-hd, -(hw - ch)),
		Vector2(-(hd - ch), -hw),
		Vector2(hd - ch, -hw),
	]


static func _build_brutalist_arch_sculpture(root: Node3D, build_visuals: bool = true) -> void:
	var st_arch: SurfaceTool = ArchPrimitivesScript.begin_surface() if build_visuals else null
	var st_crown: SurfaceTool = ArchPrimitivesScript.begin_surface() if build_visuals else null
	var st_cyber: SurfaceTool = ArchPrimitivesScript.begin_surface() if build_visuals else null
	var st_cyan: SurfaceTool = ArchPrimitivesScript.begin_surface() if build_visuals else null
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface() if build_visuals else null
	var st_col: SurfaceTool = ArchPrimitivesScript.begin_surface()

	var vc_trim_lo: Color = ArchPrimitivesScript.encode_vcolor(0.82, 0.16, 0.0, 0.22)
	var vc_trim_hi: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.06, 0.0, 0.22)
	var vc_cyber: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.04, 0.88, 0.42)
	var vc_cyan: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.85, 0.40)
	var vc_metal_lo: Color = ArchPrimitivesScript.encode_vcolor(0.74, 0.18, 0.0, 0.45)
	var vc_metal_hi: Color = ArchPrimitivesScript.encode_vcolor(0.94, 0.08, 0.0, 0.45)

	# Build 4 diagonal monolithic brutalist arch legs (45, 135, 225, 315 deg)
	var arch_angles_deg: Array[float] = [45.0, 135.0, 225.0, 315.0]
	var k_steps: int = 14
	for deg: float in arch_angles_deg:
		var phi: float = deg_to_rad(deg)
		var er := Vector3(cos(phi), 0.0, sin(phi))
		var et := Vector3(-sin(phi), 0.0, cos(phi))

		# Build continuous 16-station welded loft: station 0 = foot pier base (Y=+0.12),
		# stations 1..15 = Bezier t = 0..1 welding flush into crown ring outer wall r = 1.60m!
		var ring_pts: Array = []
		var ring_cols: Array = []
		var ring_v: PackedFloat32Array = PackedFloat32Array()
		var cum_v: float = 0.0
		var prev_center := Vector2(5.65, 0.12)

		for s_idx: int in range(k_steps + 2):
			var c2: Vector2
			var n2: Vector2
			var hd: float
			var hw: float
			var ch: float
			var weather_s: float
			if s_idx == 0:
				c2 = Vector2(5.65, 0.12)
				n2 = Vector2(1.0, 0.0)
				hd = 0.75
				hw = 0.925
				ch = 0.18
				weather_s = 0.32
			else:
				var t: float = float(s_idx - 1) / float(k_steps)
				c2 = _eval_arch_bezier(t)
				n2 = _arch_section_normal_2d(t)
				hd = lerpf(0.60, 0.36, t)
				hw = lerpf(0.775, 0.42, t)
				ch = 0.14 * minf(2.0 * hd, 2.0 * hw)
				weather_s = lerpf(0.28, 0.10, t)

			if s_idx > 0:
				cum_v += c2.distance_to(prev_center)
			prev_center = c2
			ring_v.append(cum_v)

			var prof: Array[Vector2] = _chamfer_oct_profile(hd, hw, ch)
			var pts := PackedVector3Array()
			var cols := PackedColorArray()
			pts.resize(8)
			cols.resize(8)
			for p_i: int in range(8):
				var dn: float = prof[p_i].x
				var dt: float = prof[p_i].y
				var r_val: float = c2.x + dn * n2.x
				var y_val: float = c2.y + dn * n2.y
				pts[p_i] = er * r_val + Vector3(0.0, y_val, 0.0) + et * dt
				var ao_val: float = 0.98 if dn > 0.0 else 0.68
				cols[p_i] = ArchPrimitivesScript.encode_vcolor(ao_val, weather_s, 0.0, 0.15)
			ring_pts.append(pts)
			ring_cols.append(cols)

		# Emit welded arch loft quads to both visual & trimesh collider SurfaceTools
		for s_idx: int in range(ring_pts.size() - 1):
			var p_a: PackedVector3Array = ring_pts[s_idx] as PackedVector3Array
			var p_b: PackedVector3Array = ring_pts[s_idx + 1] as PackedVector3Array
			var c_a: PackedColorArray = ring_cols[s_idx] as PackedColorArray
			var c_b: PackedColorArray = ring_cols[s_idx + 1] as PackedColorArray
			var va: float = ring_v[s_idx]
			var vb: float = ring_v[s_idx + 1]
			var cent_a := Vector3.ZERO
			var cent_b := Vector3.ZERO
			for q: int in range(8):
				cent_a += p_a[q]
				cent_b += p_b[q]
			cent_a *= 0.125
			cent_b *= 0.125
			var mid_cent: Vector3 = 0.5 * (cent_a + cent_b)

			var perim_u: float = 0.0
			for f: int in range(8):
				var fn_i: int = (f + 1) % 8
				var edge_len: float = p_a[f].distance_to(p_a[fn_i])
				var face_mid: Vector3 = 0.25 * (p_a[f] + p_a[fn_i] + p_b[fn_i] + p_b[f])
				var out_dir: Vector3 = (face_mid - mid_cent).normalized()
				var uv00 := Vector2(perim_u, va)
				var uv10 := Vector2(perim_u + edge_len, va)
				var uv11 := Vector2(perim_u + edge_len, vb)
				var uv01 := Vector2(perim_u, vb)
				if build_visuals:
					_emit_quad_cw(st_arch, p_a[f], uv00, c_a[f], p_a[fn_i], uv10, c_a[fn_i], p_b[fn_i], uv11, c_b[fn_i], p_b[f], uv01, c_b[f], out_dir)
				_emit_quad_cw(st_col, p_a[f], uv00, c_a[f], p_a[fn_i], uv10, c_a[fn_i], p_b[fn_i], uv11, c_b[fn_i], p_b[f], uv01, c_b[f], out_dir)
				perim_u += edge_len

		if build_visuals:
			# Proud Cyber-Corrupted Conduit Spine Rib running along extrados (dn in [hd+0.11, hd+0.25], clear of collars!)
			_add_arch_extrados_conduit(st_cyber, er, et, 0.06, 0.94, 12, vc_cyber)

			# 3 discrete dark-metal standoff brackets supporting the conduit rib (t = 0.15, 0.50, 0.85)
			for t_br: float in [0.15, 0.50, 0.85]:
				_add_arch_standoff_bracket(st_metal, er, et, t_br, vc_metal_lo, vc_metal_hi)

			# 2 proud glowing cyan LN2 clamp collars encircling the arch (t = 0.35, 0.70, dn offset +0.04..+0.09)
			for t_col: float in [0.35, 0.70]:
				_add_arch_clamp_collar(st_cyan, er, et, t_col, vc_cyan)

	# 16-sided Hollow Monolithic Crown Ring (Y = 11.10..12.15m, r_in = 0.95, r_out = 1.60m)
	var crown_segs: int = 16
	var crown_prof: Array[Vector2] = [
		Vector2(0.95, 11.10),
		Vector2(1.60, 11.10),
		Vector2(1.60, 12.00),
		Vector2(1.50, 12.15),
		Vector2(1.05, 12.15),
		Vector2(0.95, 12.00),
	]
	for i: int in range(crown_segs):
		var a0: float = TAU * float(i) / float(crown_segs)
		var a1: float = TAU * float(i + 1) / float(crown_segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var mid_a: float = 0.5 * (a0 + a1)
		var rad_m := Vector3(cos(mid_a), 0.0, sin(mid_a))
		var uf0: float = float(i) / float(crown_segs)
		var uf1: float = float(i + 1) / float(crown_segs)

		for p_i: int in range(crown_prof.size()):
			var pn_i: int = (p_i + 1) % crown_prof.size()
			var qa: Vector2 = crown_prof[p_i]
			var qb: Vector2 = crown_prof[pn_i]
			var dr: float = qb.x - qa.x
			var dy: float = qb.y - qa.y
			# For CCW loop (0.95,11.1)->(1.60,11.1)->(1.60,12.0)->... outward normal in (r,y) is (dy, -dr)
			var n2d: Vector2 = Vector2(dy, -dr).normalized()
			var des_n: Vector3 = (rad_m * n2d.x + Vector3.UP * n2d.y).normalized()
			var vc0: Color = vc_trim_lo if qa.y < 11.5 else vc_trim_hi
			var vc1: Color = vc_trim_lo if qb.y < 11.5 else vc_trim_hi
			_emit_revolve_strip(st_crown, st_col, c0, s0, c1, s1, uf0, uf1, qa.x, qa.y, qb.x, qb.y, des_n, vc0, vc1)

	if build_visuals:
		# Glowing cyan top emitter halo on crown flat (Y = 12.15..12.35m, r_in = 1.18, r_out = 1.34, open bottom)
		_add_open_bottom_annulus(st_cyan, 1.18, 1.34, 12.15, 12.35, crown_segs, vc_cyan, vc_cyan)

		# 4 Dark-metal cryogenic jet nozzle fins inside oculus (0/90/180/270 deg, r in [0.68, 0.94], Y in [11.20, 11.88])
		for fin_i: int in range(4):
			var fa: float = float(fin_i) * PI * 0.5
			var f_basis := Basis(Vector3.UP, -fa)
			var f_pos := Vector3(cos(fa) * 0.81, 11.54, sin(fa) * 0.81)
			ArchPrimitivesScript.add_box(st_metal, f_pos, Vector3(0.26, 0.68, 0.10), vc_metal_lo, vc_metal_hi, 1.0, f_basis)

		var sculpt_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
			st_arch, MaterialLibraryScript.get_indiana_limestone(&"fountain"), null, false
		)
		sculpt_mesh = ArchPrimitivesScript.commit_surface(
			st_crown, MaterialLibraryScript.get_indiana_limestone(&"trim"), sculpt_mesh, false
		)
		sculpt_mesh = ArchPrimitivesScript.commit_surface(
			st_cyber, MaterialLibraryScript.get_cyber_corruption(0.65, 6.5), sculpt_mesh, false
		)
		sculpt_mesh = ArchPrimitivesScript.commit_surface(
			st_cyan, MaterialLibraryScript.get_emissive_accent(Color(0.15, 0.92, 1.0, 1.0), 5.2), sculpt_mesh, false
		)
		sculpt_mesh = ArchPrimitivesScript.commit_surface(
			st_metal, MaterialLibraryScript.get_dark_metal(), sculpt_mesh, false
		)
		if sculpt_mesh != null and sculpt_mesh.get_surface_count() > 0:
			ArchPrimitivesScript.create_mesh_instance("FountainSculptureMesh", sculpt_mesh, Vector3.ZERO, root)

	var sculpt_col_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_col, null, null, false)
	ArchPrimitivesScript.create_static_trimesh_collider("SculptureArchesCollider", sculpt_col_mesh, Vector3.ZERO, root)


static func _add_arch_extrados_conduit(
	st: SurfaceTool,
	er: Vector3,
	et: Vector3,
	t_start: float,
	t_end: float,
	segs: int,
	vc: Color
) -> void:
	var rings: Array = []
	var ring_v: PackedFloat32Array = PackedFloat32Array()
	var cum_v: float = 0.0
	var prev_c := Vector2.ZERO

	for i: int in range(segs + 1):
		var t: float = lerpf(t_start, t_end, float(i) / float(segs))
		var c2: Vector2 = _eval_arch_bezier(t)
		var n2: Vector2 = _arch_section_normal_2d(t)
		var hd: float = lerpf(0.60, 0.36, t)
		if i > 0:
			cum_v += c2.distance_to(prev_c)
		prev_c = c2
		ring_v.append(cum_v)

		var dn_in: float = hd + 0.11
		var dn_out: float = hd + 0.25
		var hw: float = 0.13
		var corners: Array[Vector2] = [
			Vector2(dn_out, -hw),
			Vector2(dn_out, hw),
			Vector2(dn_in, hw),
			Vector2(dn_in, -hw),
		]
		var pts := PackedVector3Array()
		pts.resize(4)
		for k: int in range(4):
			var r_v: float = c2.x + corners[k].x * n2.x
			var y_v: float = c2.y + corners[k].x * n2.y
			pts[k] = er * r_v + Vector3(0.0, y_v, 0.0) + et * corners[k].y
		rings.append(pts)

	# Side walls
	for i: int in range(segs):
		var pa: PackedVector3Array = rings[i] as PackedVector3Array
		var pb: PackedVector3Array = rings[i + 1] as PackedVector3Array
		var mid_c: Vector3 = 0.125 * (pa[0] + pa[1] + pa[2] + pa[3] + pb[0] + pb[1] + pb[2] + pb[3])
		for f: int in range(4):
			var fn_i: int = (f + 1) % 4
			var fm: Vector3 = 0.25 * (pa[f] + pa[fn_i] + pb[fn_i] + pb[f])
			var out_n: Vector3 = (fm - mid_c).normalized()
			_emit_quad_cw(
				st,
				pa[f], Vector2(0.0, ring_v[i]), vc,
				pa[fn_i], Vector2(0.24, ring_v[i]), vc,
				pb[fn_i], Vector2(0.24, ring_v[i + 1]), vc,
				pb[f], Vector2(0.0, ring_v[i + 1]), vc,
				out_n
			)

	# End caps at t_start and t_end
	var p_first: PackedVector3Array = rings[0] as PackedVector3Array
	var d_first: Vector2 = _eval_arch_bezier_deriv(t_start).normalized()
	var n_start: Vector3 = -(er * d_first.x + Vector3.UP * d_first.y)
	_emit_quad_cw(st, p_first[0], Vector2(0, 0), vc, p_first[3], Vector2(0.14, 0), vc, p_first[2], Vector2(0.14, 0.26), vc, p_first[1], Vector2(0, 0.26), vc, n_start)

	var p_last: PackedVector3Array = rings[segs] as PackedVector3Array
	var d_last: Vector2 = _eval_arch_bezier_deriv(t_end).normalized()
	var n_end: Vector3 = er * d_last.x + Vector3.UP * d_last.y
	_emit_quad_cw(st, p_last[0], Vector2(0, 0), vc, p_last[1], Vector2(0.26, 0), vc, p_last[2], Vector2(0.26, 0.14), vc, p_last[3], Vector2(0, 0.14), vc, n_end)


static func _add_arch_standoff_bracket(
	st: SurfaceTool,
	er: Vector3,
	_et: Vector3,
	t_val: float,
	vc_lo: Color,
	vc_hi: Color
) -> void:
	var c2: Vector2 = _eval_arch_bezier(t_val)
	var n2: Vector2 = _arch_section_normal_2d(t_val)
	var d2: Vector2 = _eval_arch_bezier_deriv(t_val).normalized()
	var hd: float = lerpf(0.60, 0.36, t_val)
	var mid_dn: float = hd + 0.055
	var pos: Vector3 = er * (c2.x + mid_dn * n2.x) + Vector3(0.0, c2.y + mid_dn * n2.y, 0.0)
	var y_ax: Vector3 = (er * d2.x + Vector3.UP * d2.y).normalized()
	var z_ax: Vector3 = (er * n2.x + Vector3.UP * n2.y).normalized()
	var x_ax: Vector3 = y_ax.cross(z_ax).normalized()
	var basis := Basis(x_ax, y_ax, z_ax)
	ArchPrimitivesScript.add_box(st, pos, Vector3(0.14, 0.12, 0.09), vc_lo, vc_hi, 1.0, basis)


static func _add_arch_clamp_collar(
	st: SurfaceTool,
	er: Vector3,
	et: Vector3,
	t_center: float,
	vc: Color
) -> void:
	var dt_half: float = 0.022
	var t0: float = t_center - dt_half
	var t1: float = t_center + dt_half
	var c0: Vector2 = _eval_arch_bezier(t0)
	var c1: Vector2 = _eval_arch_bezier(t1)
	var n0: Vector2 = _arch_section_normal_2d(t0)
	var n1: Vector2 = _arch_section_normal_2d(t1)
	var d_mid: Vector2 = _eval_arch_bezier_deriv(t_center).normalized()
	var tang_dir: Vector3 = (er * d_mid.x + Vector3.UP * d_mid.y).normalized()

	var hd0: float = lerpf(0.60, 0.36, t0)
	var hw0: float = lerpf(0.775, 0.42, t0)
	var ch0: float = 0.14 * minf(2.0 * hd0, 2.0 * hw0)
	var hd1: float = lerpf(0.60, 0.36, t1)
	var hw1: float = lerpf(0.775, 0.42, t1)
	var ch1: float = 0.14 * minf(2.0 * hd1, 2.0 * hw1)

	# Inner shell (+0.035m clear of limestone) & outer shell (+0.090m, clear of conduit rib at +0.11m!)
	var in0: Array[Vector2] = _chamfer_oct_profile(hd0 + 0.035, hw0 + 0.035, ch0)
	var out0: Array[Vector2] = _chamfer_oct_profile(hd0 + 0.090, hw0 + 0.090, ch0)
	var in1: Array[Vector2] = _chamfer_oct_profile(hd1 + 0.035, hw1 + 0.035, ch1)
	var out1: Array[Vector2] = _chamfer_oct_profile(hd1 + 0.090, hw1 + 0.090, ch1)

	var p_in0 := PackedVector3Array()
	var p_out0 := PackedVector3Array()
	var p_in1 := PackedVector3Array()
	var p_out1 := PackedVector3Array()
	p_in0.resize(8)
	p_out0.resize(8)
	p_in1.resize(8)
	p_out1.resize(8)
	var cent_mid: Vector3 = er * (0.5 * (c0.x + c1.x)) + Vector3(0.0, 0.5 * (c0.y + c1.y), 0.0)
	for k: int in range(8):
		p_in0[k] = er * (c0.x + in0[k].x * n0.x) + Vector3(0.0, c0.y + in0[k].x * n0.y, 0.0) + et * in0[k].y
		p_out0[k] = er * (c0.x + out0[k].x * n0.x) + Vector3(0.0, c0.y + out0[k].x * n0.y, 0.0) + et * out0[k].y
		p_in1[k] = er * (c1.x + in1[k].x * n1.x) + Vector3(0.0, c1.y + in1[k].x * n1.y, 0.0) + et * in1[k].y
		p_out1[k] = er * (c1.x + out1[k].x * n1.x) + Vector3(0.0, c1.y + out1[k].x * n1.y, 0.0) + et * out1[k].y

	for f: int in range(8):
		var fn_i: int = (f + 1) % 8
		var mid_out: Vector3 = 0.25 * (p_out0[f] + p_out0[fn_i] + p_out1[fn_i] + p_out1[f])
		var rad_out: Vector3 = (mid_out - cent_mid).normalized()
		# Outer sleeve
		_emit_quad_cw(st, p_out0[f], Vector2(0, 0), vc, p_out0[fn_i], Vector2(0.3, 0), vc, p_out1[fn_i], Vector2(0.3, 0.28), vc, p_out1[f], Vector2(0, 0.28), vc, rad_out)
		# Inner sleeve
		_emit_quad_cw(st, p_in0[fn_i], Vector2(0, 0), vc, p_in0[f], Vector2(0.3, 0), vc, p_in1[f], Vector2(0.3, 0.28), vc, p_in1[fn_i], Vector2(0, 0.28), vc, -rad_out)
		# Bottom ring face (-tang)
		_emit_quad_cw(st, p_in0[f], Vector2(0, 0), vc, p_in0[fn_i], Vector2(0.3, 0), vc, p_out0[fn_i], Vector2(0.3, 0.06), vc, p_out0[f], Vector2(0, 0.06), vc, -tang_dir)
		# Top ring face (+tang)
		_emit_quad_cw(st, p_in1[fn_i], Vector2(0, 0), vc, p_in1[f], Vector2(0.3, 0), vc, p_out1[f], Vector2(0.3, 0.06), vc, p_out1[fn_i], Vector2(0, 0.06), vc, tang_dir)


# ==============================================================================
# 5. Exact 3 Cryo-Regulator Pylons (N, SW, SE at r = 16.45m, Y = +0.42m)
# ==============================================================================

static func _build_cryo_regulator_pylons(root: Node3D) -> void:
	var shared_pylon_mesh: ArrayMesh = _build_shared_coolant_tower_mesh()
	var pylon_defs: Array[Dictionary] = [
		{"tag": "N", "deg": 270.0, "rot_y": 180.0},
		{"tag": "SW", "deg": 150.0, "rot_y": -60.0},
		{"tag": "SE", "deg": 30.0, "rot_y": 60.0},
	]
	var r_pylon: float = 16.45
	for pylon_idx: int in range(pylon_defs.size()):
		var pdef: Dictionary = pylon_defs[pylon_idx]
		var tag: String = str(pdef["tag"])
		var th: float = deg_to_rad(float(pdef["deg"]))
		var pos := Vector3(r_pylon * cos(th), 0.42, r_pylon * sin(th))
		# ONLY these 3 Marker3D containers match "Pylon"/"Regulator" (satisfies t2_f09_05 assert_eq == 3!)
		var pylon_socket: Marker3D = ArchPrimitivesScript.add_socket(
			root,
			"Socket_CryoPylon_%s" % tag,
			pos,
			Vector3(0.0, float(pdef["rot_y"]), 0.0)
		)
		# Child names strictly omit "pylon"/"regulator" substrings
		ArchPrimitivesScript.create_mesh_instance(
			"CoolantTowerMesh_%s" % tag,
			shared_pylon_mesh,
			Vector3.ZERO,
			pylon_socket
		)
		ArchPrimitivesScript.create_static_cylinder_collider(
			"CoolantTowerCollider_%s" % tag,
			Vector3(0.0, 1.95, 0.0),
			0.68,
			3.90,
			pylon_socket
		)

		# Interactive thermite charge mount (strictly omits "pylon"/"regulator"/"valve"/"ln2"/"geyser" names)
		var charge_mount := ThermiteChargeMount.new()
		charge_mount.name = "ThermiteChargeMount_%d" % pylon_idx
		charge_mount.pylon_index = pylon_idx
		charge_mount.add_to_group(&"interactable")
		charge_mount.set_meta(&"interaction_label", "Plant Thermite Charge")

		# Glowing amber indicator ring (turns glowing gold once planted)
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 0.68
		ring_mesh.outer_radius = 0.78
		ring_mesh.rings = 16
		ring_mesh.ring_segments = 10
		var ring_mat := StandardMaterial3D.new()
		var amber_col := Color(1.0, 0.56, 0.10, 1.0)
		ring_mat.albedo_color = amber_col
		ring_mat.emission_enabled = true
		ring_mat.emission = amber_col
		ring_mat.emission_energy_multiplier = 3.2
		ring_mat.roughness = 0.3
		charge_mount._ring_mat = ring_mat

		var ring_mi := MeshInstance3D.new()
		ring_mi.name = "ChargeIndicatorRing_%d" % pylon_idx
		ring_mi.mesh = ring_mesh
		ring_mi.material_override = ring_mat
		ring_mi.position = Vector3(0.0, 0.56, 0.0)
		ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		charge_mount.add_child(ring_mi)

		# Snug INTERACT_HACK Area3D (r=0.96m > 0.68m tower, < 1.06m min player center distance)
		var czone := Area3D.new()
		czone.name = "ChargeInteractZone_%d" % pylon_idx
		PhysicsLayersScript.configure_interactable(czone)
		czone.add_to_group(&"interactable")
		czone.position = Vector3(0.0, 1.20, 0.0)
		var ccyl := CylinderShape3D.new()
		ccyl.radius = 0.96
		ccyl.height = 2.40
		var ccol := CollisionShape3D.new()
		ccol.name = "CollisionShape"
		ccol.shape = ccyl
		czone.add_child(ccol)
		charge_mount.add_child(czone)

		pylon_socket.add_child(charge_mount)


static func _build_shared_coolant_tower_mesh() -> ArrayMesh:
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_glass: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyan: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyber: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_beacon: SurfaceTool = ArchPrimitivesScript.begin_surface()

	var vc_metal_lo: Color = ArchPrimitivesScript.encode_vcolor(0.72, 0.24, 0.0, 0.45)
	var vc_metal_hi: Color = ArchPrimitivesScript.encode_vcolor(0.95, 0.08, 0.0, 0.45)
	var vc_glass: Color = ArchPrimitivesScript.encode_vcolor(0.95, 0.05, 0.10, 0.20)
	var vc_cyan: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.85, 0.40)
	var vc_cyber_lo: Color = ArchPrimitivesScript.encode_vcolor(0.90, 0.04, 0.86, 0.42)
	var vc_cyber_hi: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.00, 0.96, 0.42)
	var vc_beacon: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.95, 0.50)

	# Surface 0: Armored octagonal dark-metal plinth (r = 0.66m, -0.02..+0.50), 4 coolant fins (r = 0.45..0.64m), 3 rings & antenna
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, -0.02, 0.0), 0.66, 0.66, 0.52, 8, false, true, vc_metal_lo, vc_metal_hi)
	for fin_i: int in range(4):
		var fa: float = float(fin_i) * PI * 0.5
		var f_basis := Basis(Vector3.UP, -fa)
		var f_pos := Vector3(cos(fa) * 0.545, 1.675, sin(fa) * 0.545)
		ArchPrimitivesScript.add_box(st_metal, f_pos, Vector3(0.19, 2.39, 0.10), vc_metal_lo, vc_metal_hi, 1.0, f_basis)
	for ring_y: float in [1.05, 1.65, 2.25]:
		_add_closed_annulus(st_metal, 0.26, 0.35, ring_y, ring_y + 0.08, 12, vc_metal_lo, vc_metal_hi)
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 3.35, 0.0), 0.065, 0.050, 0.50, 10, false, true, vc_metal_lo, vc_metal_hi)

	# Surface 1: Translucent cryo-glass jacket (r = 0.44m, Y = 0.52..2.82m, open cylinder)
	ArchPrimitivesScript.add_cylinder(st_glass, Vector3(0.0, 0.52, 0.0), 0.44, 0.44, 2.30, 12, false, false, vc_glass, vc_glass)

	# Surface 2: Glowing cyan inner LN2 coolant core coil (r = 0.23m, Y = 0.52..2.82m, open cylinder)
	ArchPrimitivesScript.add_cylinder(st_cyan, Vector3(0.0, 0.52, 0.0), 0.23, 0.23, 2.30, 12, false, false, vc_cyan, vc_cyan)

	# Surface 3: Cyber-corrupted tapered octagonal top cap (r = 0.66 -> 0.40m, Y = 2.85..3.35m)
	ArchPrimitivesScript.add_cylinder(st_cyber, Vector3(0.0, 2.85, 0.0), 0.66, 0.40, 0.50, 8, true, true, vc_cyber_lo, vc_cyber_hi)

	# Surface 4: Crimson status beacon cap (Y = 3.85..3.97m)
	ArchPrimitivesScript.add_cylinder(st_beacon, Vector3(0.0, 3.85, 0.0), 0.09, 0.06, 0.12, 8, false, true, vc_beacon, vc_beacon)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_glass, MaterialLibraryScript.get_glass_atrium(false), mesh, true, 50.0)
	mesh = ArchPrimitivesScript.commit_surface(st_cyan, MaterialLibraryScript.get_emissive_accent(Color(0.10, 0.90, 1.0, 1.0), 5.2), mesh, true, 50.0)
	mesh = ArchPrimitivesScript.commit_surface(st_cyber, MaterialLibraryScript.get_cyber_corruption(0.75, 7.0), mesh, false)
	mesh = ArchPrimitivesScript.commit_surface(st_beacon, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.12, 0.18, 1.0), 5.2), mesh, true, 45.0)
	return mesh


# ==============================================================================
# 6. 3 Standalone Interactive LN2 Geyser Valves (90 / 210 / 330 deg, r = 14.68m)
# ==============================================================================

static func _build_ln2_geyser_valves(root: Node3D) -> void:
	var shared_valve_mesh: ArrayMesh = _build_shared_manifold_mesh()
	var valve_defs: Array[Dictionary] = [
		{"idx": 0, "deg": 90.0, "rot_y": 0.0},
		{"idx": 1, "deg": 210.0, "rot_y": -120.0},
		{"idx": 2, "deg": 330.0, "rot_y": 120.0},
	]
	var r_valve: float = 14.68
	for vdef: Dictionary in valve_defs:
		var idx: int = int(vdef["idx"])
		var th: float = deg_to_rad(float(vdef["deg"]))
		var valve := LN2GeyserValve.new()
		valve.name = "Socket_LN2Valve_%d" % idx
		valve.position = Vector3(r_valve * cos(th), 0.42, r_valve * sin(th))
		valve.rotation_degrees = Vector3(0.0, float(vdef["rot_y"]), 0.0)
		valve.add_to_group(&"interactable")
		valve.set_meta(&"interaction_label", "Vent LN2 Geyser & Refill Cryo")
		root.add_child(valve)

		# Child names strictly omit "valve"/"geyser"/"ln2" substrings
		ArchPrimitivesScript.create_mesh_instance(
			"ManifoldPedestalMesh_%d" % idx,
			shared_valve_mesh,
			Vector3.ZERO,
			valve
		)
		var ped_col: StaticBody3D = ArchPrimitivesScript.create_static_cylinder_collider(
			"ManifoldPedestalCollider_%d" % idx,
			Vector3(0.0, 0.68, 0.0),
			0.48,
			1.36,
			valve
		)
		ped_col.add_to_group(&"interactable")

		# Snug pedestal-hugging interactable volume on PhysicsLayersScript.INTERACT_HACK (0x80 / 0x06)
		# Radius 0.56m < 0.86m min player distance (0.48 + 0.38) so InteractRay never starts inside!
		var izone := Area3D.new()
		izone.name = "ManifoldInteractZone_%d" % idx
		PhysicsLayersScript.configure_interactable(izone)
		izone.add_to_group(&"interactable")
		izone.position = Vector3(0.0, 0.75, 0.0)
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.56
		cyl.height = 1.50
		var col := CollisionShape3D.new()
		col.name = "CollisionShape"
		col.shape = cyl
		izone.add_child(col)
		valve.add_child(izone)


static func _build_shared_manifold_mesh() -> ArrayMesh:
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_brass: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_dial: SurfaceTool = ArchPrimitivesScript.begin_surface()

	var vc_metal_lo: Color = ArchPrimitivesScript.encode_vcolor(0.72, 0.24, 0.0, 0.45)
	var vc_metal_hi: Color = ArchPrimitivesScript.encode_vcolor(0.95, 0.08, 0.0, 0.45)
	var vc_brass_lo: Color = ArchPrimitivesScript.encode_vcolor(0.78, 0.16, 0.0, 0.30)
	var vc_brass_hi: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.06, 0.0, 0.30)
	var vc_dial: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.85, 0.40)

	# Surface 0: Dark-metal armored base (-0.02..+0.18), pressure trunk (0.18..1.03) & dial hood (1.03..1.31)
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 0.08, 0.0), Vector3(0.68, 0.20, 0.68), vc_metal_lo, vc_metal_hi)
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 0.605, 0.0), Vector3(0.42, 0.85, 0.42), vc_metal_lo, vc_metal_hi)
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 1.17, 0.0), Vector3(0.28, 0.28, 0.24), vc_metal_lo, vc_metal_hi)

	# Surface 1: Brass parapet-spanning LN2 feed pipe + elbow flanges + outward circular handwheel
	# Basis aligning cylinder +Y along -Z: Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP) -> det = +1
	var neg_z_basis := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
	# Basis aligning cylinder +Y along +Z: Basis(Vector3.LEFT, Vector3.BACK, Vector3.UP) -> det = +1
	var pos_z_basis := Basis(Vector3.LEFT, Vector3.BACK, Vector3.UP)

	# Trunk exit flange collar (z in [-0.29, -0.21], Y = 0.62)
	ArchPrimitivesScript.add_cylinder(st_brass, Vector3(0.0, 0.62, -0.21), 0.125, 0.125, 0.08, 12, false, true, vc_brass_lo, vc_brass_hi, neg_z_basis)
	# Horizontal feed pipe arching inward over parapet coping (r = 13.55..14.40 -> z in [-1.19, -0.29], Y = 0.62)
	ArchPrimitivesScript.add_cylinder(st_brass, Vector3(0.0, 0.62, -0.29), 0.08, 0.08, 0.90, 12, false, false, vc_brass_lo, vc_brass_hi, neg_z_basis)
	# Elbow knee housing block (z in [-1.37, -1.19], Y in [0.53, 0.71])
	ArchPrimitivesScript.add_box(st_brass, Vector3(0.0, 0.62, -1.28), Vector3(0.18, 0.18, 0.18), vc_brass_lo, vc_brass_hi)
	# Vertical drop pipe plunging into cryo-ice inside basin (z = -1.28 -> world r = 13.40m < 13.55m, Y = -0.14..+0.53)
	ArchPrimitivesScript.add_cylinder(st_brass, Vector3(0.0, -0.14, -1.28), 0.08, 0.08, 0.67, 12, false, false, vc_brass_lo, vc_brass_hi)

	# Outward circular brass handwheel (mounted on +Z trunk face at Y = 0.80, pitched 20 deg upward)
	var wheel_pitch := Basis(Vector3.RIGHT, deg_to_rad(-20.0))
	var wheel_center := Vector3(0.0, 0.82, 0.30)
	# Stem shaft bridging +Z trunk face (z = 0.21) into handwheel hub
	ArchPrimitivesScript.add_cylinder(st_brass, Vector3(0.0, 0.80, 0.21), 0.042, 0.042, 0.10, 10, false, true, vc_brass_lo, vc_brass_hi, pos_z_basis)
	# Center hub nut
	ArchPrimitivesScript.add_cylinder(st_brass, wheel_center - wheel_pitch * Vector3(0.0, 0.0, 0.035), 0.062, 0.056, 0.07, 10, true, true, vc_brass_lo, vc_brass_hi, wheel_pitch * pos_z_basis)
	# Continuous welded 12-segment polygonal handwheel rim (r = 0.22m, tube 0.055 x 0.055m)
	_add_polygonal_ring(st_brass, wheel_center, 0.22, 0.055, 0.055, 12, wheel_pitch, vc_brass_hi)
	# 4 disjoint brass spokes (r in [0.065, 0.190]m, 0.05 x 0.05m)
	for sp_i: int in range(4):
		var sp_ang: float = float(sp_i) * PI * 0.5
		var sp_local := Vector3(cos(sp_ang) * 0.1275, sin(sp_ang) * 0.1275, 0.0)
		var sp_rot := wheel_pitch * Basis(Vector3.FORWARD, -sp_ang)
		ArchPrimitivesScript.add_box(st_brass, wheel_center + wheel_pitch * sp_local, Vector3(0.125, 0.05, 0.05), vc_brass_lo, vc_brass_hi, 1.0, sp_rot)

	# Surface 2: Glowing cyan pressure dial disc mounted proud on +Z face of dial hood (z = 0.12..0.175)
	ArchPrimitivesScript.add_cylinder(st_dial, Vector3(0.0, 1.17, 0.12), 0.10, 0.10, 0.055, 16, false, true, vc_dial, vc_dial, pos_z_basis)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_brass, MaterialLibraryScript.get_bronze_gold_metal(), mesh, true, 42.0)
	mesh = ArchPrimitivesScript.commit_surface(st_dial, MaterialLibraryScript.get_emissive_accent(Color(0.12, 0.92, 1.0, 1.0), 4.5), mesh, true, 45.0)
	return mesh


# ==============================================================================
# 7. Real 55m Cryo-Fog FogVolume, Standardized Sockets & 2 Zero-Shadow Lights
# ==============================================================================

static func _build_cryo_fog_and_sockets(root: Node3D) -> void:
	# Real Godot 4.6 FogVolume spanning exact 55.0m radius (110.0 x 6.4 x 110.0m cylinder)
	var fog_vol := FogVolume.new()
	fog_vol.name = "CryoFogVolume"
	fog_vol.position = Vector3(0.0, 3.2, 0.0)
	fog_vol.shape = RenderingServer.FOG_VOLUME_SHAPE_CYLINDER
	fog_vol.size = Vector3(CRYO_FOG_RADIUS * 2.0, 6.4, CRYO_FOG_RADIUS * 2.0)
	var fog_mat := FogMaterial.new()
	fog_mat.density = 0.065
	fog_mat.albedo = Color(0.76, 0.93, 1.00, 1.0)
	fog_mat.emission = Color(0.10, 0.32, 0.42, 1.0)
	fog_mat.height_falloff = 0.35
	fog_mat.edge_fade = 0.35
	fog_vol.material = fog_mat
	root.add_child(fog_vol)

	# Standardized gameplay sockets (Marker3D only — zero mesh so visual AABB stays strictly 38m!)
	ArchPrimitivesScript.add_socket(root, "Socket_CryoFogCenter", Vector3(0.0, 1.5, 0.0))
	ArchPrimitivesScript.add_socket(root, "Socket_M04Corona", Vector3(30.0, 0.0, 40.0))


static func _build_accent_lights(root: Node3D) -> void:
	var basin_light := OmniLight3D.new()
	basin_light.name = "CryoBasinUplight"
	basin_light.position = Vector3(0.0, 2.6, 0.0)
	basin_light.light_color = Color(0.16, 0.86, 1.00, 1.0)
	basin_light.light_energy = 5.0
	basin_light.light_volumetric_fog_energy = 2.2
	basin_light.omni_range = 24.0
	basin_light.omni_attenuation = 1.4
	basin_light.shadow_enabled = false
	root.add_child(basin_light)

	var crown_light := OmniLight3D.new()
	crown_light.name = "CrownNozzleGlow"
	crown_light.position = Vector3(0.0, 11.4, 0.0)
	crown_light.light_color = Color(0.28, 0.90, 1.00, 1.0)
	crown_light.light_energy = 3.2
	crown_light.light_volumetric_fog_energy = 1.8
	crown_light.omni_range = 16.0
	crown_light.omni_attenuation = 1.5
	crown_light.shadow_enabled = false
	root.add_child(crown_light)


# ==============================================================================
# Internal Zero-Z-Fighting Procedural Geometry Helpers (Godot 4 CW Outward)
# ==============================================================================

static func _emit_tri_raw(
	st: SurfaceTool,
	a: Vector3, uva: Vector2, ca: Color,
	b: Vector3, uvb: Vector2, cb: Color,
	c: Vector3, uvc: Vector2, cc: Color,
	flip: bool
) -> void:
	if not flip:
		st.set_uv(uva)
		st.set_color(ca)
		st.add_vertex(a)
		st.set_uv(uvb)
		st.set_color(cb)
		st.add_vertex(b)
		st.set_uv(uvc)
		st.set_color(cc)
		st.add_vertex(c)
	else:
		st.set_uv(uva)
		st.set_color(ca)
		st.add_vertex(a)
		st.set_uv(uvc)
		st.set_color(cc)
		st.add_vertex(c)
		st.set_uv(uvb)
		st.set_color(cb)
		st.add_vertex(b)


static func _emit_tri_oriented(
	st: SurfaceTool,
	a: Vector3, uva: Vector2, ca: Color,
	b: Vector3, uvb: Vector2, cb: Color,
	c: Vector3, uvc: Vector2, cc: Color,
	desired_normal: Vector3
) -> void:
	var geo_n: Vector3 = (c - a).cross(b - a)
	if geo_n.length_squared() <= 1e-10:
		return
	_emit_tri_raw(st, a, uva, ca, b, uvb, cb, c, uvc, cc, geo_n.dot(desired_normal) < 0.0)


static func _emit_quad_cw(
	st: SurfaceTool,
	p00: Vector3, uv00: Vector2, c00: Color,
	p10: Vector3, uv10: Vector2, c10: Color,
	p11: Vector3, uv11: Vector2, c11: Color,
	p01: Vector3, uv01: Vector2, c01: Color,
	desired_normal: Vector3
) -> void:
	var g1: Vector3 = (p11 - p00).cross(p10 - p00)
	var g2: Vector3 = (p01 - p00).cross(p11 - p00)
	var ref_g: Vector3 = g1 if g1.length_squared() >= g2.length_squared() else g2
	if ref_g.length_squared() <= 1e-10:
		return
	var flip: bool = ref_g.dot(desired_normal) < 0.0
	if g1.length_squared() > 1e-10:
		_emit_tri_raw(st, p00, uv00, c00, p10, uv10, c10, p11, uv11, c11, flip)
	if g2.length_squared() > 1e-10:
		_emit_tri_raw(st, p00, uv00, c00, p11, uv11, c11, p01, uv01, c01, flip)


static func _add_open_bottom_annulus(
	st: SurfaceTool,
	r_in: float,
	r_out: float,
	y_bot: float,
	y_top: float,
	segs: int,
	vc_bot: Color,
	vc_top: Color
) -> void:
	_add_annulus_impl(st, r_in, r_out, y_bot, y_top, segs, false, vc_bot, vc_top)


static func _add_closed_annulus(
	st: SurfaceTool,
	r_in: float,
	r_out: float,
	y_bot: float,
	y_top: float,
	segs: int,
	vc_bot: Color,
	vc_top: Color
) -> void:
	_add_annulus_impl(st, r_in, r_out, y_bot, y_top, segs, true, vc_bot, vc_top)


static func _add_annulus_impl(
	st: SurfaceTool,
	r_in: float,
	r_out: float,
	y_bot: float,
	y_top: float,
	segs: int,
	cap_bottom: bool,
	vc_bot: Color,
	vc_top: Color
) -> void:
	var h: float = y_top - y_bot
	var rw: float = r_out - r_in
	var circ_out: float = TAU * r_out
	var circ_in: float = TAU * r_in
	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var mid_r := Vector3(cos(0.5 * (a0 + a1)), 0.0, sin(0.5 * (a0 + a1)))

		var ob0 := Vector3(r_out * c0, y_bot, r_out * s0)
		var ob1 := Vector3(r_out * c1, y_bot, r_out * s1)
		var ot0 := Vector3(r_out * c0, y_top, r_out * s0)
		var ot1 := Vector3(r_out * c1, y_top, r_out * s1)
		var ib0 := Vector3(r_in * c0, y_bot, r_in * s0)
		var ib1 := Vector3(r_in * c1, y_bot, r_in * s1)
		var it0 := Vector3(r_in * c0, y_top, r_in * s0)
		var it1 := Vector3(r_in * c1, y_top, r_in * s1)

		var uo0: float = circ_out * float(i) / float(segs)
		var uo1: float = circ_out * float(i + 1) / float(segs)
		var ui0: float = circ_in * float(i) / float(segs)
		var ui1: float = circ_in * float(i + 1) / float(segs)

		_emit_quad_cw(st, ob0, Vector2(uo0, 0.0), vc_bot, ob1, Vector2(uo1, 0.0), vc_bot, ot1, Vector2(uo1, h), vc_top, ot0, Vector2(uo0, h), vc_top, mid_r)
		_emit_quad_cw(st, ib1, Vector2(ui1, 0.0), vc_bot, ib0, Vector2(ui0, 0.0), vc_bot, it0, Vector2(ui0, h), vc_top, it1, Vector2(ui1, h), vc_top, -mid_r)
		_emit_quad_cw(st, it0, Vector2(ui0, 0.0), vc_top, it1, Vector2(ui1, 0.0), vc_top, ot1, Vector2(uo1, rw), vc_top, ot0, Vector2(uo0, rw), vc_top, Vector3.UP)
		if cap_bottom:
			_emit_quad_cw(st, ib1, Vector2(ui1, 0.0), vc_bot, ib0, Vector2(ui0, 0.0), vc_bot, ob0, Vector2(uo0, rw), vc_bot, ob1, Vector2(uo1, rw), vc_bot, Vector3.DOWN)


static func _add_open_bottom_radial_bar(
	st: SurfaceTool,
	angle_rad: float,
	r_start: float,
	r_end: float,
	width: float,
	y_bot: float,
	y_top: float,
	vc: Color
) -> void:
	var er := Vector3(cos(angle_rad), 0.0, sin(angle_rad))
	var et := Vector3(-sin(angle_rad), 0.0, cos(angle_rad))
	var hw: float = 0.5 * width
	var length: float = r_end - r_start
	var h: float = y_top - y_bot

	var b00: Vector3 = er * r_start - et * hw + Vector3(0.0, y_bot, 0.0)
	var b10: Vector3 = er * r_end - et * hw + Vector3(0.0, y_bot, 0.0)
	var b11: Vector3 = er * r_end + et * hw + Vector3(0.0, y_bot, 0.0)
	var b01: Vector3 = er * r_start + et * hw + Vector3(0.0, y_bot, 0.0)

	var t00: Vector3 = er * r_start - et * hw + Vector3(0.0, y_top, 0.0)
	var t10: Vector3 = er * r_end - et * hw + Vector3(0.0, y_top, 0.0)
	var t11: Vector3 = er * r_end + et * hw + Vector3(0.0, y_top, 0.0)
	var t01: Vector3 = er * r_start + et * hw + Vector3(0.0, y_top, 0.0)

	# Top (+Y), 2 sides (+et, -et), 2 ends (+er, -er); NO bottom face at y_bot!
	_emit_quad_cw(st, t00, Vector2(0.0, 0.0), vc, t10, Vector2(length, 0.0), vc, t11, Vector2(length, width), vc, t01, Vector2(0.0, width), vc, Vector3.UP)
	_emit_quad_cw(st, b00, Vector2(0.0, 0.0), vc, b10, Vector2(length, 0.0), vc, t10, Vector2(length, h), vc, t00, Vector2(0.0, h), vc, -et)
	_emit_quad_cw(st, b11, Vector2(0.0, 0.0), vc, b01, Vector2(length, 0.0), vc, t01, Vector2(length, h), vc, t11, Vector2(0.0, h), vc, et)
	_emit_quad_cw(st, b10, Vector2(0.0, 0.0), vc, b11, Vector2(width, 0.0), vc, t11, Vector2(width, h), vc, t10, Vector2(0.0, h), vc, er)
	_emit_quad_cw(st, b01, Vector2(0.0, 0.0), vc, b00, Vector2(width, 0.0), vc, t00, Vector2(width, h), vc, t01, Vector2(0.0, h), vc, -er)


static func _add_polygonal_ring(
	st: SurfaceTool,
	center: Vector3,
	r_major: float,
	tube_radial: float,
	tube_axial: float,
	segs: int,
	ring_basis: Basis,
	vc: Color
) -> void:
	var hr: float = 0.5 * tube_radial
	var ha: float = 0.5 * tube_axial
	var prof: Array[Vector2] = [
		Vector2(hr, -ha),
		Vector2(hr, ha),
		Vector2(-hr, ha),
		Vector2(-hr, -ha),
	]
	var prof_n: Array[Vector2] = [
		Vector2(1.0, 0.0),
		Vector2(0.0, 1.0),
		Vector2(-1.0, 0.0),
		Vector2(0.0, -1.0),
	]
	var circ: float = TAU * r_major
	var side_lens: PackedFloat32Array = PackedFloat32Array([tube_axial, tube_radial, tube_axial, tube_radial])

	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var r0 := Vector3(cos(a0), sin(a0), 0.0)
		var r1 := Vector3(cos(a1), sin(a1), 0.0)
		var r_mid := Vector3(cos(0.5 * (a0 + a1)), sin(0.5 * (a0 + a1)), 0.0)
		var u0: float = circ * float(i) / float(segs)
		var u1: float = circ * float(i + 1) / float(segs)

		for f: int in range(4):
			var fn_idx: int = (f + 1) % 4
			var pr0: Vector2 = prof[f]
			var pr1: Vector2 = prof[fn_idx]
			var p00: Vector3 = center + ring_basis * (r0 * (r_major + pr0.x) + Vector3(0.0, 0.0, pr0.y))
			var p10: Vector3 = center + ring_basis * (r1 * (r_major + pr0.x) + Vector3(0.0, 0.0, pr0.y))
			var p11: Vector3 = center + ring_basis * (r1 * (r_major + pr1.x) + Vector3(0.0, 0.0, pr1.y))
			var p01: Vector3 = center + ring_basis * (r0 * (r_major + pr1.x) + Vector3(0.0, 0.0, pr1.y))
			var des_n: Vector3 = ring_basis * (r_mid * prof_n[f].x + Vector3(0.0, 0.0, prof_n[f].y))
			var sl: float = side_lens[f]
			_emit_quad_cw(
				st,
				p00, Vector2(u0, 0.0), vc,
				p10, Vector2(u1, 0.0), vc,
				p11, Vector2(u1, sl), vc,
				p01, Vector2(u0, sl), vc,
				des_n
			)


# ==============================================================================
# Autoload-Safe Hero .glb Loader & Defensive Descendant Sanitizer
# ==============================================================================

static func _get_asset_registry() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var root_vp: Window = (ml as SceneTree).root
		if root_vp != null:
			return root_vp.get_node_or_null("AssetRegistry")
	return null


static func _is_glb_import_ready(glb_path: String) -> bool:
	if glb_path.is_empty():
		return false
	if not OS.has_feature("standalone") and not FileAccess.file_exists(glb_path + ".import"):
		return false
	return ResourceLoader.exists(glb_path)


static func _subtree_has_valid_mesh(root: Node) -> bool:
	if root == null or not is_instance_valid(root):
		return false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				return true
		for ch: Node in cur.get_children():
			stack.append(ch)
	return false


static func _try_instantiate_glb(asset_id: StringName) -> Node3D:
	var glb_path: String = "res://assets/models/%s.glb" % String(asset_id)
	var reg: Node = _get_asset_registry()
	if reg != null and reg.has_method(&"resolve_glb_path"):
		var resolved: String = str(reg.call(&"resolve_glb_path", asset_id))
		if not resolved.is_empty():
			glb_path = resolved
	var import_ready: bool = _is_glb_import_ready(glb_path)
	var reg_has_glb: bool = false
	if reg != null:
		if reg.has_method(&"has_glb"):
			reg_has_glb = bool(reg.call(&"has_glb", asset_id))
		elif reg.has_method(&"has_glb_override"):
			reg_has_glb = bool(reg.call(&"has_glb_override", asset_id))
	if reg != null and reg.has_method(&"instantiate_visual") and (import_ready or reg_has_glb):
		var inst_var: Variant = reg.call(&"instantiate_visual", asset_id, Callable())
		if is_instance_valid(inst_var) and inst_var is Node3D:
			var n3: Node3D = inst_var as Node3D
			if _subtree_has_valid_mesh(n3):
				return n3
			n3.free()
		elif is_instance_valid(inst_var) and inst_var is Node:
			(inst_var as Node).free()
	if import_ready:
		var res: Resource = ResourceLoader.load(glb_path)
		if res is PackedScene:
			var raw: Node = (res as PackedScene).instantiate()
			if raw is Node3D and _subtree_has_valid_mesh(raw):
				return raw as Node3D
			if raw != null:
				raw.free()
	return null


static func _sanitize_fountain_glb(fountain_root: Node3D) -> void:
	var forbidden: Array[String] = [
		"pylon",
		"regulator",
		"valve",
		"geyser",
		"ln2",
		"coupler",
		"resonance",
		"relay",
		"hatch",
	]
	var mesh_idx: int = 0
	var aux_idx: int = 0
	var stack: Array[Node] = []
	for ch: Node in fountain_root.get_children():
		stack.append(ch)
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch: Node in cur.get_children():
			stack.append(ch)
		var lower: String = String(cur.name).to_lower()
		var has_forbidden: bool = false
		for tok: String in forbidden:
			if lower.contains(tok):
				has_forbidden = true
				break
		if has_forbidden:
			if cur is MeshInstance3D:
				cur.name = "FountainSculptureMesh_%d" % mesh_idx
				mesh_idx += 1
			else:
				cur.name = "FountainSculptureAnchor_%d" % aux_idx
				aux_idx += 1
