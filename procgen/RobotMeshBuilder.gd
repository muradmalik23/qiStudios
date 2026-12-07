class_name RobotMeshBuilder
extends RefCounted
## Articulated procedural ArrayMesh builder for all 5 canonical robotics archetypes:
##   1. &"enemy_star_stalker"   — MK-IV Star-Stalker (6-wheeled armored courier + orange LIDAR flag)
##   2. &"enemy_valkyrie_drone" — Valkyrie Hunter-Seeker Quad-Rotor Drone + downward gimbal & spotlight
##   3. &"enemy_boiler_hound"   — Boiler-Hound Enforcer quadruped + exposed rear battery spine
##   4. &"enemy_hotbox_mortar"  — MK-VI Hot-Box Mortar tracked oven bot + hinged dorsal mortar hatch
##   5. &"boss_pete_omega"      — PETE-OMEGA / WARDEN-1869 (exact 4.100m titanium Boilermaker juggernaut)
##
## Architecture Rules:
## - Zero parse-time dependency on M2 graphics/material modules or sibling M3 tracks.
## - Every vertex of every generated ArrayMesh carries finite ARRAY_COLOR in [0.0, 1.0]:
##     R = Geometric AO, G = Weathering/Soot, B = PAL-9000 Corruption, A = Material Sub-ID.
## - Every surface uses rich metallic/armored/HDR-emissive StandardMaterial3D with
##   vertex_color_use_as_albedo = false so data channels remain intact in the mesh buffer.
## - Outward CW winding enforced on every triangle for Godot 4.6 Vulkan Forward+ cull_back.

static var _part_mesh_cache: Dictionary = {}  # StringName -> ArrayMesh
static var _material_cache: Dictionary = {}  # StringName -> Material


# ==============================================================================
# 1. Public Static API
# ==============================================================================

static func get_supported_ids() -> Array[StringName]:
	return [
		Schemas.ENEMY_STAR_STALKER,
		Schemas.ENEMY_VALKYRIE_DRONE,
		Schemas.ENEMY_BOILER_HOUND,
		Schemas.ENEMY_HOTBOX_MORTAR,
		Schemas.BOSS_PETE_OMEGA,
	]


static func build_robot(asset_id: StringName) -> Node3D:
	match asset_id:
		Schemas.ENEMY_STAR_STALKER:
			return build_star_stalker()
		Schemas.ENEMY_VALKYRIE_DRONE:
			return build_valkyrie_drone()
		Schemas.ENEMY_BOILER_HOUND:
			return build_boiler_hound()
		Schemas.ENEMY_HOTBOX_MORTAR:
			return build_hotbox_mortar()
		Schemas.BOSS_PETE_OMEGA:
			return build_pete_omega()
		_:
			push_warning("RobotMeshBuilder: Unknown robot asset_id '%s'." % String(asset_id))
			return null


static func clear_mesh_cache() -> void:
	_part_mesh_cache.clear()
	_material_cache.clear()


static func compute_combined_aabb(root: Node3D) -> AABB:
	if root == null:
		return AABB()
	var state: Dictionary = {"has_any": false, "aabb": AABB()}
	_accumulate_aabb(root, Transform3D.IDENTITY, state)
	return state["aabb"] as AABB


# ==============================================================================
# 2. Robot Builders (All 5 Canonical Archetypes)
# ==============================================================================

static func build_star_stalker() -> Node3D:
	var root := Node3D.new()
	root.name = "StarStalkerVisual"
	root.set_meta(&"asset_id", Schemas.ENEMY_STAR_STALKER)

	var hull_mi := _make_mesh_node("HullMesh", _get_or_build_mesh(&"star_stalker_hull", _mesh_star_stalker_hull))
	root.add_child(hull_mi)

	var mast_mi := _make_mesh_node("LidarMastMesh", _get_or_build_mesh(&"star_stalker_lidar", _mesh_star_stalker_lidar))
	root.add_child(mast_mi)

	var wheels_root := Node3D.new()
	wheels_root.name = "Wheels"
	root.add_child(wheels_root)

	var wheel_mesh: ArrayMesh = _get_or_build_mesh(&"star_stalker_wheel", _mesh_star_stalker_wheel)
	var wheel_specs: Array = [
		["Wheel_FL", Vector3(-0.33, 0.13, -0.28)],
		["Wheel_ML", Vector3(-0.33, 0.13, 0.00)],
		["Wheel_RL", Vector3(-0.33, 0.13, 0.28)],
		["Wheel_FR", Vector3(0.33, 0.13, -0.28)],
		["Wheel_MR", Vector3(0.33, 0.13, 0.00)],
		["Wheel_RR", Vector3(0.33, 0.13, 0.28)],
	]
	for spec_var: Variant in wheel_specs:
		var spec: Array = spec_var as Array
		var w_mi := _make_mesh_node(String(spec[0]), wheel_mesh, spec[1] as Vector3)
		w_mi.add_to_group(&"wheels")
		wheels_root.add_child(w_mi)

	var sock_wp := _make_socket("Socket_Weakpoint", Vector3(0.0, 1.34, 0.26))
	sock_wp.set_meta(&"weakpoint_radius", 0.28)
	sock_wp.set_meta(&"weakpoint_multiplier", 2.0)
	sock_wp.set_meta(&"weakpoint_id", &"lidar_flag_pod")
	root.add_child(sock_wp)

	root.add_child(_make_socket("Socket_Muzzle", Vector3(0.0, 0.68, -0.48)))
	root.add_child(_make_socket("Socket_Eye", Vector3(0.0, 0.44, -0.44)))
	return root


static func build_valkyrie_drone() -> Node3D:
	var root := Node3D.new()
	root.name = "ValkyrieDroneVisual"
	root.set_meta(&"asset_id", Schemas.ENEMY_VALKYRIE_DRONE)

	root.add_child(_make_mesh_node("ChassisMesh", _get_or_build_mesh(&"valkyrie_chassis", _mesh_valkyrie_chassis)))
	root.add_child(_make_mesh_node("GimbalPodMesh", _get_or_build_mesh(&"valkyrie_gimbal", _mesh_valkyrie_gimbal)))

	var rotor_mesh: ArrayMesh = _get_or_build_mesh(&"valkyrie_rotor", _mesh_valkyrie_rotor)
	var rotor_specs: Array = [
		["Rotor_FL", Vector3(-0.48, 0.06, -0.48)],
		["Rotor_FR", Vector3(0.48, 0.06, -0.48)],
		["Rotor_RL", Vector3(-0.48, 0.06, 0.48)],
		["Rotor_RR", Vector3(0.48, 0.06, 0.48)],
	]
	for spec_var: Variant in rotor_specs:
		var spec: Array = spec_var as Array
		root.add_child(_make_mesh_node(String(spec[0]), rotor_mesh, spec[1] as Vector3))

	var cone_mi := _make_mesh_node(
		"SpotlightCone",
		_get_or_build_mesh(&"valkyrie_spotlight", _mesh_valkyrie_spotlight),
		Vector3(0.0, -0.34, -0.08)
	)
	cone_mi.rotation = Vector3(deg_to_rad(22.0), 0.0, 0.0)
	cone_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(cone_mi)

	var sock_wp := _make_socket("Socket_Weakpoint", Vector3(0.0, -0.26, -0.06))
	sock_wp.set_meta(&"weakpoint_radius", 0.30)
	sock_wp.set_meta(&"weakpoint_multiplier", 2.0)
	sock_wp.set_meta(&"weakpoint_id", &"bottom_gimbal")
	root.add_child(sock_wp)

	root.add_child(_make_socket("Socket_Muzzle", Vector3(0.0, -0.10, -0.48)))
	root.add_child(_make_socket("Socket_Eye", Vector3(0.0, 0.02, -0.42)))
	return root


static func build_boiler_hound() -> Node3D:
	var root := Node3D.new()
	root.name = "BoilerHoundVisual"
	root.set_meta(&"asset_id", Schemas.ENEMY_BOILER_HOUND)

	root.add_child(_make_mesh_node("TorsoMesh", _get_or_build_mesh(&"boiler_hound_torso", _mesh_boiler_hound_torso)))
	root.add_child(_make_mesh_node("BatterySpineMesh", _get_or_build_mesh(&"boiler_hound_battery", _mesh_boiler_hound_battery)))

	var front_leg_mesh: ArrayMesh = _get_or_build_mesh(&"boiler_hound_leg_front", _mesh_boiler_hound_leg_front)
	var rear_leg_mesh: ArrayMesh = _get_or_build_mesh(&"boiler_hound_leg_rear", _mesh_boiler_hound_leg_rear)
	root.add_child(_make_mesh_node("Leg_FL", front_leg_mesh, Vector3(-0.31, 0.68, -0.38)))
	root.add_child(_make_mesh_node("Leg_FR", front_leg_mesh, Vector3(0.31, 0.68, -0.38)))
	root.add_child(_make_mesh_node("Leg_RL", rear_leg_mesh, Vector3(-0.31, 0.68, 0.38)))
	root.add_child(_make_mesh_node("Leg_RR", rear_leg_mesh, Vector3(0.31, 0.68, 0.38)))

	var sock_wp := _make_socket("Socket_Weakpoint", Vector3(0.0, 1.04, 0.30))
	sock_wp.set_meta(&"weakpoint_radius", 0.34)
	sock_wp.set_meta(&"weakpoint_multiplier", 2.2)
	sock_wp.set_meta(&"weakpoint_id", &"rear_battery_spine")
	root.add_child(sock_wp)

	root.add_child(_make_socket("Socket_Muzzle", Vector3(0.0, 0.78, -0.80)))
	root.add_child(_make_socket("Socket_Eye", Vector3(0.0, 0.88, -0.72)))
	return root


static func build_hotbox_mortar() -> Node3D:
	var root := Node3D.new()
	root.name = "HotBoxMortarVisual"
	root.set_meta(&"asset_id", Schemas.ENEMY_HOTBOX_MORTAR)

	root.add_child(_make_mesh_node("HullMesh", _get_or_build_mesh(&"hotbox_hull", _mesh_hotbox_hull)))
	root.add_child(_make_mesh_node("MortarCoreMesh", _get_or_build_mesh(&"hotbox_core", _mesh_hotbox_core)))

	var hatch_pivot := Node3D.new()
	hatch_pivot.name = "MortarHatchPivot"
	hatch_pivot.position = Vector3(0.0, 1.24, 0.40)
	root.add_child(hatch_pivot)

	hatch_pivot.add_child(_make_mesh_node("HatchLidMesh", _get_or_build_mesh(&"hotbox_hatch", _mesh_hotbox_hatch)))

	root.add_child(_make_mesh_node(
		"Stabilizer_L",
		_get_or_build_mesh(&"hotbox_stab_l", func() -> ArrayMesh: return _mesh_hotbox_stabilizer(-1.0)),
		Vector3(-0.62, 0.38, 0.0)
	))
	root.add_child(_make_mesh_node(
		"Stabilizer_R",
		_get_or_build_mesh(&"hotbox_stab_r", func() -> ArrayMesh: return _mesh_hotbox_stabilizer(1.0)),
		Vector3(0.62, 0.38, 0.0)
	))

	var sock_wp := _make_socket("Socket_Weakpoint", Vector3(0.0, 1.14, 0.04))
	sock_wp.set_meta(&"weakpoint_radius", 0.42)
	sock_wp.set_meta(&"weakpoint_multiplier", 2.5)
	sock_wp.set_meta(&"weakpoint_id", &"dorsal_mortar_hatch")
	root.add_child(sock_wp)

	root.add_child(_make_socket("Socket_Muzzle", Vector3(0.0, 1.38, 0.04)))
	root.add_child(_make_socket("Socket_Eye", Vector3(0.0, 0.80, -0.82)))
	root.add_child(_make_socket("Socket_Exhaust", Vector3(0.0, 1.34, 0.76)))
	return root


static func build_pete_omega() -> Node3D:
	var root := Node3D.new()
	root.name = "PeteOmegaVisual"
	root.set_meta(&"asset_id", Schemas.BOSS_PETE_OMEGA)

	# Grounded legs: pivot Y = 1.56, boot sole local Y = -1.560 => world Y = 0.000m exactly.
	root.add_child(_make_mesh_node(
		"Leg_L",
		_get_or_build_mesh(&"pete_leg_l", func() -> ArrayMesh: return _mesh_pete_leg(-1.0)),
		Vector3(-0.46, 1.56, 0.0)
	))
	root.add_child(_make_mesh_node(
		"Leg_R",
		_get_or_build_mesh(&"pete_leg_r", func() -> ArrayMesh: return _mesh_pete_leg(1.0)),
		Vector3(0.46, 1.56, 0.0)
	))

	root.add_child(_make_mesh_node("TorsoMesh", _get_or_build_mesh(&"pete_torso", _mesh_pete_torso)))
	root.add_child(_make_mesh_node(
		"ReactorCore",
		_get_or_build_mesh(&"pete_reactor", _mesh_pete_reactor),
		Vector3(0.0, 2.58, -0.44)
	))
	root.add_child(_make_mesh_node("SteamStacksMesh", _get_or_build_mesh(&"pete_stacks", _mesh_pete_stacks)))

	# HeadMesh at Y = 3.22, hard-hat crest top local Y = +0.880 => exact world Y = 4.100m!
	root.add_child(_make_mesh_node(
		"HeadMesh",
		_get_or_build_mesh(&"pete_head", _mesh_pete_head),
		Vector3(0.0, 3.22, -0.04)
	))

	var arm_left_pivot := Node3D.new()
	arm_left_pivot.name = "Arm_Left_Pivot"
	arm_left_pivot.position = Vector3(-1.04, 2.94, 0.0)
	root.add_child(arm_left_pivot)
	arm_left_pivot.add_child(_make_mesh_node("ArmLeftMesh", _get_or_build_mesh(&"pete_arm_left", _mesh_pete_arm_left)))

	var arm_right_pivot := Node3D.new()
	arm_right_pivot.name = "Arm_Right_Pivot"
	arm_right_pivot.position = Vector3(1.04, 2.94, 0.0)
	root.add_child(arm_right_pivot)
	arm_right_pivot.add_child(_make_mesh_node("ArmRightMesh", _get_or_build_mesh(&"pete_arm_right", _mesh_pete_arm_right)))

	# 2.5m Forge-Breaker Hydraulic Hammer bounded strictly inside world Y in [1.48, 2.38]m.
	arm_right_pivot.add_child(_make_mesh_node(
		"HammerMesh",
		_get_or_build_mesh(&"pete_hammer", _mesh_pete_hammer),
		Vector3(0.06, -1.26, -0.34)
	))
	arm_right_pivot.add_child(_make_socket("Socket_Hammer", Vector3(0.06, -0.92, -2.09)))

	var sock_eye_wp := _make_socket("Socket_Weakpoint_Eye", Vector3(0.14, 3.60, -0.38))
	sock_eye_wp.set_meta(&"weakpoint_radius", 0.48)
	sock_eye_wp.set_meta(&"weakpoint_multiplier", 2.0)
	sock_eye_wp.set_meta(&"weakpoint_id", &"cracked_eye")
	root.add_child(sock_eye_wp)

	var sock_stacks_wp := _make_socket("Socket_Weakpoint_Stacks", Vector3(0.0, 3.48, 0.54))
	sock_stacks_wp.set_meta(&"weakpoint_radius", 0.65)
	sock_stacks_wp.set_meta(&"weakpoint_multiplier", 2.0)
	sock_stacks_wp.set_meta(&"weakpoint_id", &"dorsal_steam_stacks")
	root.add_child(sock_stacks_wp)

	var sock_wp_alias := _make_socket("Socket_Weakpoint", Vector3(0.0, 3.48, 0.54))
	sock_wp_alias.set_meta(&"weakpoint_radius", 0.65)
	sock_wp_alias.set_meta(&"weakpoint_multiplier", 2.0)
	sock_wp_alias.set_meta(&"weakpoint_id", &"dorsal_steam_stacks")
	root.add_child(sock_wp_alias)

	root.add_child(_make_socket("Socket_Eye", Vector3(0.0, 3.60, -0.40)))
	root.add_child(_make_socket("Socket_Muzzle", Vector3(0.14, 3.60, -0.44)))
	root.add_child(_make_socket("Socket_Exhaust", Vector3(0.0, 3.94, 0.50)))
	return root


# ==============================================================================
# 3. Part Mesh Builders — MK-IV Star-Stalker
# ==============================================================================

static func _mesh_star_stalker_hull() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_carbon := _make_st()
	var st_gold := _make_st()
	var st_chrome := _make_st()
	var st_visor := _make_st()

	# Lower armored cooler tub (Y = 0.14..0.38)
	_add_beveled_box(
		st_carbon,
		Vector3(0.0, 0.26, 0.0),
		Vector3(0.54, 0.24, 0.84),
		0.035,
		Transform3D.IDENTITY,
		_vc(0.76, 0.35, 0.42, 0.0),
		_vc(0.42, 0.72, 0.36, 0.0)
	)
	# Sloped upper lid shell (Y = 0.38..0.60)
	_add_tapered_frustum(
		st_carbon,
		Vector3(0.0, 0.49, 0.01),
		Vector2(0.54, 0.82),
		Vector2(0.44, 0.68),
		0.22,
		Transform3D.IDENTITY,
		_vc(0.95, 0.14, 0.48, 0.0),
		_vc(0.72, 0.30, 0.44, 0.0)
	)
	# Armored top lid cap plate (Y = 0.58..0.62)
	_add_beveled_box(
		st_carbon,
		Vector3(0.0, 0.60, 0.01),
		Vector3(0.42, 0.04, 0.64),
		0.012,
		Transform3D.IDENTITY,
		_vc(0.98, 0.12, 0.50, 0.0),
		_vc(0.84, 0.20, 0.45, 0.0)
	)
	# Recessed visor bezel & rear cooling louvers
	_add_beveled_box(
		st_carbon,
		Vector3(0.0, 0.44, -0.40),
		Vector3(0.36, 0.11, 0.07),
		0.015,
		Transform3D.IDENTITY,
		_vc(0.68, 0.24, 0.52, 0.0),
		_vc(0.46, 0.36, 0.44, 0.0)
	)
	for i: int in range(3):
		var vy: float = 0.26 + float(i) * 0.065
		_add_beveled_box(
			st_carbon,
			Vector3(0.0, vy, 0.42),
			Vector3(0.34, 0.035, 0.04),
			0.008,
			Transform3D.IDENTITY,
			_vc(0.62, 0.48, 0.35, 0.0),
			_vc(0.42, 0.62, 0.30, 0.0)
		)
	# Pop-up dorsal flechette turret housing (Y = 0.62..0.74)
	_add_beveled_box(
		st_carbon,
		Vector3(0.0, 0.68, -0.06),
		Vector3(0.24, 0.12, 0.26),
		0.022,
		Transform3D.IDENTITY,
		_vc(0.96, 0.12, 0.55, 0.0),
		_vc(0.72, 0.24, 0.45, 0.0)
	)

	# Old Gold side hazard bands, front bumper guard & turret crest
	for sx: float in [-1.0, 1.0]:
		_add_beveled_box(
			st_gold,
			Vector3(sx * 0.275, 0.39, 0.0),
			Vector3(0.035, 0.065, 0.72),
			0.008,
			Transform3D.IDENTITY,
			_vc(0.92, 0.22, 0.72, 0.5),
			_vc(0.74, 0.38, 0.66, 0.5)
		)
		# Rocker-bogie suspension beams linking wheel axles
		_add_cylinder(
			st_chrome,
			Vector3(sx * 0.27, 0.15, -0.28),
			Vector3(sx * 0.27, 0.15, 0.28),
			0.022,
			0.022,
			10,
			true,
			true,
			_vc(0.50, 0.68, 0.0, 0.25),
			_vc(0.55, 0.68, 0.0, 0.25)
		)
		for wz: float in [-0.28, 0.0, 0.28]:
			_add_cylinder(
				st_chrome,
				Vector3(sx * 0.24, 0.13, wz),
				Vector3(sx * 0.31, 0.13, wz),
				0.024,
				0.024,
				10,
				true,
				true,
				_vc(0.44, 0.74, 0.0, 0.25),
				_vc(0.56, 0.72, 0.0, 0.25)
			)
	_add_beveled_box(
		st_gold,
		Vector3(0.0, 0.20, -0.43),
		Vector3(0.46, 0.07, 0.05),
		0.012,
		Transform3D.IDENTITY,
		_vc(0.84, 0.58, 0.68, 0.5),
		_vc(0.56, 0.76, 0.60, 0.5)
	)
	_add_beveled_box(
		st_gold,
		Vector3(0.0, 0.735, -0.04),
		Vector3(0.14, 0.025, 0.18),
		0.005,
		Transform3D.IDENTITY,
		_vc(0.98, 0.10, 0.76, 0.5),
		_vc(0.88, 0.16, 0.70, 0.5)
	)

	# Twin chrome flechette barrels projecting forward to Z = -0.47
	for bx: float in [-0.055, 0.055]:
		_add_cylinder(
			st_chrome,
			Vector3(bx, 0.68, -0.14),
			Vector3(bx, 0.68, -0.47),
			0.020,
			0.016,
			10,
			true,
			true,
			_vc(0.82, 0.22, 0.0, 0.25),
			_vc(0.92, 0.42, 0.0, 0.25)
		)

	# Glowing crimson optical visor slit
	_add_beveled_box(
		st_visor,
		Vector3(0.0, 0.44, -0.432),
		Vector3(0.30, 0.055, 0.03),
		0.006,
		Transform3D.IDENTITY,
		_vc(1.0, 0.08, 0.96, 1.0),
		_vc(0.90, 0.12, 0.92, 1.0)
	)

	_commit_st(mesh, st_carbon, &"carbon_armor")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	_commit_st(mesh, st_visor, &"visor_crimson")
	return mesh


static func _mesh_star_stalker_lidar() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_chrome := _make_st()
	var st_carbon := _make_st()
	var st_orange := _make_st()

	# Mast base collar
	_add_cylinder(
		st_carbon,
		Vector3(0.0, 0.58, 0.26),
		Vector3(0.0, 0.66, 0.26),
		0.055,
		0.040,
		12,
		true,
		true,
		_vc(0.62, 0.28, 0.42, 0.0),
		_vc(0.84, 0.18, 0.48, 0.0)
	)
	# Towering whip mast (Y = 0.64..1.48)
	_add_cylinder(
		st_chrome,
		Vector3(0.0, 0.64, 0.26),
		Vector3(0.0, 1.48, 0.26),
		0.016,
		0.012,
		10,
		true,
		true,
		_vc(0.74, 0.25, 0.0, 0.25),
		_vc(0.96, 0.10, 0.0, 0.25)
	)
	# Carbon LIDAR collar ring around pod
	_add_hollow_ring(
		st_carbon,
		Vector3(0.0, 1.34, 0.26),
		0.105,
		0.082,
		0.036,
		14,
		Transform3D.IDENTITY,
		_vc(0.88, 0.12, 0.52, 0.0),
		_vc(0.55, 0.20, 0.45, 0.0)
	)
	# Glowing bright-orange LIDAR weakpoint sensor pod
	_add_ellipsoid(
		st_orange,
		Vector3(0.0, 1.34, 0.26),
		Vector3(0.095, 0.11, 0.095),
		8,
		14,
		_vc(1.0, 0.06, 0.98, 1.0),
		_vc(0.88, 0.14, 0.92, 1.0),
		0.0,
		PI,
		Transform3D.IDENTITY
	)
	# Bright-orange pennant safety flag fin projecting toward +Z (Y = 1.22..1.46)
	_add_beveled_box(
		st_orange,
		Vector3(0.0, 1.34, 0.36),
		Vector3(0.022, 0.22, 0.16),
		0.005,
		Transform3D.IDENTITY,
		_vc(1.0, 0.08, 0.96, 1.0),
		_vc(0.90, 0.16, 0.90, 1.0)
	)

	_commit_st(mesh, st_chrome, &"steel_chrome")
	_commit_st(mesh, st_carbon, &"carbon_armor")
	_commit_st(mesh, st_orange, &"lidar_orange")
	return mesh


static func _mesh_star_stalker_wheel() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_tire := _make_st()
	var st_hub := _make_st()
	var st_gold := _make_st()
	_add_grooved_wheel(st_tire, st_hub, st_gold, 0.13, 0.12, 16)
	_commit_st(mesh, st_tire, &"rubber_tread")
	_commit_st(mesh, st_hub, &"titanium_dark")
	_commit_st(mesh, st_gold, &"purdue_gold")
	return mesh


# ==============================================================================
# 4. Part Mesh Builders — Valkyrie Hunter-Seeker Drone
# ==============================================================================

static func _mesh_valkyrie_chassis() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_carbon := _make_st()
	var st_gold := _make_st()
	var st_chrome := _make_st()
	var st_visor := _make_st()

	# Core faceted fuselage
	_add_beveled_box(
		st_carbon,
		Vector3(0.0, 0.00, 0.02),
		Vector3(0.52, 0.24, 0.72),
		0.045,
		Transform3D.IDENTITY,
		_vc(0.90, 0.14, 0.48, 0.0),
		_vc(0.46, 0.34, 0.40, 0.0)
	)
	# Upper angular dorsal canopy
	_add_tapered_frustum(
		st_carbon,
		Vector3(0.0, 0.15, 0.03),
		Vector2(0.46, 0.64),
		Vector2(0.28, 0.42),
		0.12,
		Transform3D.IDENTITY,
		_vc(0.98, 0.08, 0.52, 0.0),
		_vc(0.76, 0.18, 0.46, 0.0)
	)
	# Old Gold dorsal chevron spine & tail stabilizer fins
	_add_beveled_box(
		st_gold,
		Vector3(0.0, 0.21, 0.02),
		Vector3(0.16, 0.035, 0.48),
		0.008,
		Transform3D.IDENTITY,
		_vc(0.98, 0.08, 0.78, 0.5),
		_vc(0.84, 0.16, 0.70, 0.5)
	)
	for sx: float in [-1.0, 1.0]:
		_add_beveled_box(
			st_gold,
			Vector3(sx * 0.18, 0.14, 0.34),
			Vector3(0.04, 0.10, 0.16),
			0.008,
			Transform3D.IDENTITY,
			_vc(0.94, 0.12, 0.74, 0.5),
			_vc(0.76, 0.20, 0.66, 0.5)
		)

	# 4 diagonal X-arms + hollow ducted rotor shrouds + central motors
	var arm_targets: Array[Vector3] = [
		Vector3(-0.48, 0.06, -0.48),
		Vector3(0.48, 0.06, -0.48),
		Vector3(-0.48, 0.06, 0.48),
		Vector3(0.48, 0.06, 0.48),
	]
	for pos: Vector3 in arm_targets:
		var root_pt := Vector3(signf(pos.x) * 0.18, 0.03, signf(pos.z) * 0.22)
		var shroud_attach := pos - (pos - root_pt).normalized() * 0.22
		_add_cylinder(
			st_carbon,
			root_pt,
			shroud_attach,
			0.044,
			0.034,
			10,
			true,
			true,
			_vc(0.68, 0.24, 0.46, 0.0),
			_vc(0.84, 0.18, 0.50, 0.0)
		)
		_add_hollow_ring(
			st_carbon,
			pos,
			0.25,
			0.205,
			0.11,
			16,
			Transform3D.IDENTITY,
			_vc(0.92, 0.16, 0.48, 0.0),
			_vc(0.46, 0.32, 0.42, 0.0)
		)
		_add_hollow_ring(
			st_gold,
			pos + Vector3(0.0, 0.056, 0.0),
			0.248,
			0.214,
			0.018,
			16,
			Transform3D.IDENTITY,
			_vc(0.98, 0.10, 0.76, 0.5),
			_vc(0.84, 0.16, 0.68, 0.5)
		)
		# Motor hub + 2 cross-struts inside shroud
		_add_cylinder(
			st_chrome,
			pos + Vector3(0.0, -0.055, 0.0),
			pos + Vector3(0.0, 0.045, 0.0),
			0.048,
			0.040,
			10,
			true,
			true,
			_vc(0.56, 0.30, 0.0, 0.25),
			_vc(0.88, 0.14, 0.0, 0.25)
		)
		_add_cylinder(
			st_chrome,
			pos + Vector3(-0.205, -0.025, 0.0),
			pos + Vector3(0.205, -0.025, 0.0),
			0.012,
			0.012,
			8,
			false,
			false,
			_vc(0.54, 0.28, 0.0, 0.25),
			_vc(0.54, 0.28, 0.0, 0.25)
		)

	# Twin cheek pulse-blaster barrels (X = +-0.22, Y = -0.10, Z = -0.18..-0.48)
	for sx: float in [-1.0, 1.0]:
		_add_cylinder(
			st_chrome,
			Vector3(sx * 0.22, -0.10, -0.16),
			Vector3(sx * 0.22, -0.10, -0.48),
			0.028,
			0.022,
			10,
			true,
			true,
			_vc(0.72, 0.22, 0.0, 0.25),
			_vc(0.88, 0.38, 0.0, 0.25)
		)
		_add_cylinder(
			st_visor,
			Vector3(sx * 0.22, -0.10, -0.45),
			Vector3(sx * 0.22, -0.10, -0.485),
			0.025,
			0.025,
			10,
			true,
			true,
			_vc(0.96, 0.10, 0.96, 1.0),
			_vc(1.0, 0.08, 1.0, 1.0)
		)

	# Glowing crimson front brow sensor bar
	_add_beveled_box(
		st_visor,
		Vector3(0.0, 0.02, -0.375),
		Vector3(0.32, 0.05, 0.04),
		0.008,
		Transform3D.IDENTITY,
		_vc(1.0, 0.08, 0.96, 1.0),
		_vc(0.88, 0.14, 0.90, 1.0)
	)

	_commit_st(mesh, st_carbon, &"carbon_armor")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	_commit_st(mesh, st_visor, &"visor_crimson")
	return mesh


static func _mesh_valkyrie_gimbal() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_tit := _make_st()
	var st_amber := _make_st()
	var st_visor := _make_st()

	# Dual mounting yoke arms
	for sx: float in [-1.0, 1.0]:
		_add_beveled_box(
			st_tit,
			Vector3(sx * 0.115, -0.18, -0.06),
			Vector3(0.036, 0.15, 0.06),
			0.006,
			Transform3D.IDENTITY,
			_vc(0.68, 0.24, 0.42, 0.0),
			_vc(0.50, 0.30, 0.38, 0.0)
		)
	# Spherical optical turret housing
	_add_ellipsoid(
		st_tit,
		Vector3(0.0, -0.26, -0.06),
		Vector3(0.115, 0.105, 0.115),
		8,
		14,
		_vc(0.76, 0.20, 0.48, 0.0),
		_vc(0.48, 0.32, 0.40, 0.0),
		0.0,
		PI,
		Transform3D.IDENTITY
	)
	# Glowing amber downward optic bezel ring
	_add_hollow_ring(
		st_amber,
		Vector3.ZERO,
		0.085,
		0.052,
		0.042,
		14,
		Transform3D(Basis(Vector3.RIGHT, deg_to_rad(22.0)), Vector3(0.0, -0.32, -0.085)),
		_vc(1.0, 0.08, 0.96, 1.0),
		_vc(0.88, 0.14, 0.90, 1.0)
	)
	# Glowing crimson central scanner iris
	_add_ellipsoid(
		st_visor,
		Vector3(0.0, -0.325, -0.095),
		Vector3(0.055, 0.045, 0.055),
		6,
		12,
		_vc(1.0, 0.06, 1.0, 1.0),
		_vc(0.92, 0.10, 0.95, 1.0),
		0.0,
		PI,
		Transform3D.IDENTITY
	)

	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_amber, &"weakpoint_amber")
	_commit_st(mesh, st_visor, &"visor_crimson")
	return mesh


static func _mesh_valkyrie_rotor() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_tit := _make_st()
	var st_gold := _make_st()

	# Central rotor spinner cap
	_add_cylinder(
		st_gold,
		Vector3(0.0, -0.015, 0.0),
		Vector3(0.0, 0.045, 0.0),
		0.036,
		0.014,
		10,
		true,
		true,
		_vc(0.80, 0.18, 0.68, 0.5),
		_vc(0.98, 0.08, 0.76, 0.5)
	)
	# 3 pitched rotor blades (radius 0.192 < shroud inner radius 0.205)
	for i: int in range(3):
		var angle: float = TAU * float(i) / 3.0
		var rot_y := Basis(Vector3.UP, angle)
		var pitch := Basis(Vector3.RIGHT, deg_to_rad(14.0))
		var blade_xf := Transform3D(rot_y * pitch, rot_y * Vector3(0.0, 0.01, -0.108))
		_add_beveled_box(
			st_tit,
			Vector3.ZERO,
			Vector3(0.044, 0.010, 0.168),
			0.002,
			blade_xf,
			_vc(0.90, 0.14, 0.36, 0.0),
			_vc(0.68, 0.22, 0.30, 0.0)
		)

	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_gold, &"purdue_gold")
	return mesh


static func _mesh_valkyrie_spotlight() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_cone := _make_st()
	_add_open_cone(
		st_cone,
		Vector3.ZERO,
		Vector3(0.0, -6.0, 0.0),
		0.09,
		1.60,
		16,
		_vc(1.0, 0.05, 0.95, 0.75),
		_vc(0.45, 0.35, 0.65, 0.75)
	)
	_commit_st(mesh, st_cone, &"spotlight_cone")
	return mesh


# ==============================================================================
# 5. Part Mesh Builders — Boiler-Hound Enforcer
# ==============================================================================

static func _mesh_boiler_hound_torso() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_carbon := _make_st()
	var st_tit := _make_st()
	var st_gold := _make_st()
	var st_chrome := _make_st()
	var st_visor := _make_st()

	# Core armored quadruped thorax/spine (Y = 0.58..0.94, Z = -0.50..+0.56)
	_add_beveled_box(
		st_carbon,
		Vector3(0.0, 0.76, 0.02),
		Vector3(0.44, 0.32, 1.02),
		0.045,
		Transform3D.IDENTITY,
		_vc(0.90, 0.18, 0.48, 0.0),
		_vc(0.44, 0.48, 0.38, 0.0)
	)
	# Heavy chest sternum keel
	_add_tapered_frustum(
		st_tit,
		Vector3(0.0, 0.68, -0.34),
		Vector2(0.32, 0.32),
		Vector2(0.48, 0.40),
		0.22,
		Transform3D.IDENTITY,
		_vc(0.86, 0.22, 0.44, 0.0),
		_vc(0.48, 0.52, 0.38, 0.0)
	)
	# Wide angled Old Gold & Titanium shoulder pauldrons & rear haunch guards
	for sx: float in [-1.0, 1.0]:
		var sh_xf := Transform3D(Basis(Vector3.FORWARD, sx * deg_to_rad(-14.0)), Vector3(sx * 0.31, 0.87, -0.34))
		_add_beveled_box(
			st_gold,
			Vector3.ZERO,
			Vector3(0.18, 0.22, 0.34),
			0.025,
			sh_xf,
			_vc(0.96, 0.14, 0.76, 0.5),
			_vc(0.72, 0.32, 0.66, 0.5)
		)
		_add_beveled_box(
			st_tit,
			Vector3(sx * 0.27, 0.79, 0.34),
			Vector3(0.14, 0.20, 0.30),
			0.022,
			Transform3D.IDENTITY,
			_vc(0.86, 0.22, 0.46, 0.0),
			_vc(0.58, 0.42, 0.38, 0.0)
		)
		# Neck hydraulic pistons
		_add_cylinder(
			st_chrome,
			Vector3(sx * 0.11, 0.82, -0.44),
			Vector3(sx * 0.09, 0.86, -0.60),
			0.024,
			0.020,
			10,
			true,
			true,
			_vc(0.66, 0.28, 0.0, 0.25),
			_vc(0.86, 0.16, 0.0, 0.25)
		)

	# Angular predator sensor head (Z = -0.54..-0.78, Y = 0.74..0.96)
	_add_tapered_frustum(
		st_carbon,
		Vector3(0.0, 0.88, -0.66),
		Vector2(0.28, 0.28),
		Vector2(0.20, 0.20),
		0.14,
		Transform3D.IDENTITY,
		_vc(0.96, 0.10, 0.54, 0.0),
		_vc(0.74, 0.22, 0.46, 0.0)
	)
	_add_beveled_box(
		st_gold,
		Vector3(0.0, 0.94, -0.64),
		Vector3(0.12, 0.036, 0.20),
		0.008,
		Transform3D.IDENTITY,
		_vc(0.98, 0.08, 0.78, 0.5),
		_vc(0.86, 0.16, 0.70, 0.5)
	)
	# Articulated hydraulic shock-bite lower jaw + chrome fangs
	_add_beveled_box(
		st_tit,
		Vector3(0.0, 0.75, -0.68),
		Vector3(0.22, 0.07, 0.22),
		0.012,
		Transform3D.IDENTITY,
		_vc(0.76, 0.26, 0.46, 0.0),
		_vc(0.50, 0.40, 0.40, 0.0)
	)
	for sx: float in [-1.0, 1.0]:
		_add_cylinder(
			st_chrome,
			Vector3(sx * 0.075, 0.78, -0.76),
			Vector3(sx * 0.070, 0.83, -0.77),
			0.016,
			0.004,
			8,
			true,
			false,
			_vc(0.80, 0.20, 0.0, 0.25),
			_vc(0.96, 0.10, 0.0, 0.25)
		)
		# Twin glowing crimson slit eyes
		_add_beveled_box(
			st_visor,
			Vector3(sx * 0.085, 0.88, -0.775),
			Vector3(0.075, 0.032, 0.028),
			0.004,
			Transform3D.IDENTITY,
			_vc(1.0, 0.06, 0.98, 1.0),
			_vc(0.90, 0.12, 0.92, 1.0)
		)

	_commit_st(mesh, st_carbon, &"carbon_armor")
	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	_commit_st(mesh, st_visor, &"visor_crimson")
	return mesh


static func _mesh_boiler_hound_battery() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_tit := _make_st()
	var st_cyan := _make_st()
	var st_amber := _make_st()

	# Cradle rail frame along rear dorsal spine (Z = +0.08..+0.56, Y = 0.90..1.14)
	for sx: float in [-1.0, 1.0]:
		_add_beveled_box(
			st_tit,
			Vector3(sx * 0.14, 0.97, 0.30),
			Vector3(0.045, 0.12, 0.48),
			0.008,
			Transform3D.IDENTITY,
			_vc(0.86, 0.16, 0.56, 0.0),
			_vc(0.56, 0.30, 0.44, 0.0)
		)
	# Tidy single battery cell lying along the spine (axis Z, centred on Socket_Weakpoint (0, 1.04, 0.30)):
	# dark base cap -> emissive cyan core -> 3 dark coil rings -> bright amber terminal cap + post.
	var vc_tit: Color = _vc(0.92, 0.14, 0.58, 0.0)
	var vc_tit2: Color = _vc(0.58, 0.28, 0.46, 0.0)
	var vc_cy: Color = _vc(0.94, 0.08, 0.96, 1.0)
	var vc_am: Color = _vc(1.0, 0.08, 0.98, 1.0)
	var cy_y: float = 1.04
	# Saddle block between the rails so the cell reads as mounted, not floating.
	_add_beveled_box(st_tit, Vector3(0.0, 0.935, 0.30), Vector3(0.24, 0.05, 0.40), 0.008,
		Transform3D.IDENTITY, vc_tit, vc_tit2)
	# Base cap (rear end of the cell) with a small chamfer.
	_add_cylinder(st_tit, Vector3(0.0, cy_y, 0.065), Vector3(0.0, cy_y, 0.08), 0.085, 0.106, 16, true, false, vc_tit2, vc_tit)
	_add_cylinder(st_tit, Vector3(0.0, cy_y, 0.08), Vector3(0.0, cy_y, 0.115), 0.106, 0.106, 16, false, true, vc_tit, vc_tit)
	# Emissive core.
	_add_cylinder(st_cyan, Vector3(0.0, cy_y, 0.115), Vector3(0.0, cy_y, 0.49), 0.08, 0.08, 16, true, true, vc_cy, vc_cy)
	# 3 dark coil rings (chamfered bands).
	for cz: float in [0.19, 0.30, 0.41]:
		_add_cylinder(st_tit, Vector3(0.0, cy_y, cz - 0.026), Vector3(0.0, cy_y, cz - 0.014), 0.088, 0.104, 16, true, false, vc_tit2, vc_tit)
		_add_cylinder(st_tit, Vector3(0.0, cy_y, cz - 0.014), Vector3(0.0, cy_y, cz + 0.014), 0.104, 0.104, 16, false, false, vc_tit, vc_tit)
		_add_cylinder(st_tit, Vector3(0.0, cy_y, cz + 0.014), Vector3(0.0, cy_y, cz + 0.026), 0.104, 0.088, 16, false, true, vc_tit, vc_tit2)
	# Bright terminal cap + post (front end).
	_add_cylinder(st_amber, Vector3(0.0, cy_y, 0.49), Vector3(0.0, cy_y, 0.52), 0.098, 0.098, 16, true, false, vc_am, vc_am)
	_add_cylinder(st_amber, Vector3(0.0, cy_y, 0.52), Vector3(0.0, cy_y, 0.535), 0.098, 0.06, 16, false, true, vc_am, vc_am)
	_add_cylinder(st_amber, Vector3(0.0, cy_y, 0.535), Vector3(0.0, cy_y, 0.575), 0.034, 0.03, 10, true, true, vc_am, vc_am)

	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_cyan, &"battery_cyan")
	_commit_st(mesh, st_amber, &"weakpoint_amber")
	return mesh


static func _mesh_boiler_hound_leg_front() -> ArrayMesh:
	return _build_boiler_hound_leg_mesh(0.08)


static func _mesh_boiler_hound_leg_rear() -> ArrayMesh:
	return _build_boiler_hound_leg_mesh(0.13)


static func _build_boiler_hound_leg_mesh(knee_z_offset: float) -> ArrayMesh:
	# Pivoted at hip joint (world Y = 0.68). Paw sole strictly at local Y = -0.680 => world Y = 0.000m.
	var mesh := ArrayMesh.new()
	var st_tit := _make_st()
	var st_chrome := _make_st()
	var st_gold := _make_st()
	var st_rubber := _make_st()

	# Hip actuator drum
	_add_cylinder(
		st_tit,
		Vector3(-0.07, 0.0, 0.0),
		Vector3(0.07, 0.0, 0.0),
		0.095,
		0.095,
		12,
		true,
		true,
		_vc(0.70, 0.24, 0.42, 0.0),
		_vc(0.84, 0.20, 0.46, 0.0)
	)
	var knee_pt := Vector3(0.0, -0.32, knee_z_offset)
	var ankle_pt := Vector3(0.0, -0.62, -0.02)

	# Upper thigh armored strut
	_add_cylinder(
		st_tit,
		Vector3(0.0, -0.03, 0.0),
		knee_pt,
		0.072,
		0.056,
		10,
		true,
		true,
		_vc(0.82, 0.26, 0.45, 0.0),
		_vc(0.68, 0.40, 0.40, 0.0)
	)
	# Old Gold knee armor cap
	_add_cylinder(
		st_gold,
		knee_pt + Vector3(-0.068, 0.0, 0.0),
		knee_pt + Vector3(0.068, 0.0, 0.0),
		0.066,
		0.066,
		12,
		true,
		true,
		_vc(0.84, 0.36, 0.70, 0.5),
		_vc(0.92, 0.32, 0.72, 0.5)
	)
	# Hydraulic chrome piston behind knee
	_add_cylinder(
		st_chrome,
		Vector3(0.0, -0.10, -0.04),
		knee_pt + Vector3(0.0, -0.12, -0.04),
		0.024,
		0.020,
		8,
		true,
		true,
		_vc(0.76, 0.36, 0.0, 0.25),
		_vc(0.64, 0.52, 0.0, 0.25)
	)
	# Lower shin actuator strut
	_add_cylinder(
		st_chrome,
		knee_pt,
		ankle_pt,
		0.048,
		0.038,
		10,
		true,
		true,
		_vc(0.72, 0.48, 0.0, 0.25),
		_vc(0.56, 0.74, 0.0, 0.25)
	)
	# Beveled rubberized grip paw strictly grounded at local Y = -0.680 (center -0.650, height 0.060)
	_add_beveled_box(
		st_rubber,
		Vector3(0.0, -0.650, -0.04),
		Vector3(0.14, 0.060, 0.22),
		0.012,
		Transform3D.IDENTITY,
		_vc(0.62, 0.74, 0.0, 0.25),
		_vc(0.40, 0.88, 0.0, 0.25)
	)

	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_rubber, &"rubber_tread")
	return mesh


# ==============================================================================
# 6. Part Mesh Builders — MK-VI Hot-Box Mortar Bot
# ==============================================================================

static func _mesh_hotbox_hull() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_carbon := _make_st()
	var st_tit := _make_st()
	var st_rubber := _make_st()
	var st_yellow := _make_st()
	var st_chrome := _make_st()
	var st_visor := _make_st()

	# Dual heavy rubberized track pods strictly grounded at Y = 0.000 (center 0.18, height 0.36)
	for sx: float in [-1.0, 1.0]:
		_add_beveled_box(
			st_rubber,
			Vector3(sx * 0.52, 0.18, 0.0),
			Vector3(0.28, 0.36, 1.52),
			0.045,
			Transform3D.IDENTITY,
			_vc(0.66, 0.68, 0.0, 0.25),
			_vc(0.38, 0.88, 0.0, 0.25)
		)
		# Armored track side skirt
		_add_beveled_box(
			st_tit,
			Vector3(sx * 0.58, 0.32, 0.0),
			Vector3(0.14, 0.16, 1.44),
			0.020,
			Transform3D.IDENTITY,
			_vc(0.84, 0.42, 0.42, 0.0),
			_vc(0.54, 0.68, 0.36, 0.0)
		)
		# 4 visible titanium road/drive sprockets per side
		for sz: float in [-0.54, -0.18, 0.18, 0.54]:
			_add_cylinder(
				st_chrome,
				Vector3(sx * 0.65, 0.16, sz),
				Vector3(sx * 0.69, 0.16, sz),
				0.105,
				0.105,
				12,
				true,
				true,
				_vc(0.62, 0.72, 0.0, 0.25),
				_vc(0.78, 0.66, 0.0, 0.25)
			)

	# Wide sloped armored mobile-oven main hull (Y = 0.28..1.14)
	_add_beveled_box(
		st_carbon,
		Vector3(0.0, 0.62, -0.02),
		Vector3(1.06, 0.68, 1.54),
		0.055,
		Transform3D.IDENTITY,
		_vc(0.86, 0.30, 0.46, 0.0),
		_vc(0.46, 0.62, 0.38, 0.0)
	)
	_add_tapered_frustum(
		st_tit,
		Vector3(0.0, 1.04, -0.02),
		Vector2(1.04, 1.48),
		Vector2(0.88, 1.24),
		0.20,
		Transform3D.IDENTITY,
		_vc(0.95, 0.22, 0.50, 0.0),
		_vc(0.78, 0.32, 0.44, 0.0)
	)
	# Hydraulic yellow hazard bumpers & side flank trim
	_add_beveled_box(
		st_yellow,
		Vector3(0.0, 0.36, -0.80),
		Vector3(0.96, 0.12, 0.08),
		0.015,
		Transform3D.IDENTITY,
		_vc(0.90, 0.52, 0.68, 0.5),
		_vc(0.62, 0.74, 0.60, 0.5)
	)
	for sx: float in [-1.0, 1.0]:
		_add_beveled_box(
			st_yellow,
			Vector3(sx * 0.545, 0.72, -0.02),
			Vector3(0.04, 0.09, 1.22),
			0.008,
			Transform3D.IDENTITY,
			_vc(0.94, 0.30, 0.72, 0.5),
			_vc(0.76, 0.44, 0.66, 0.5)
		)
		# Twin rear vertical soot-blackened exhaust stacks (Y = 0.72..1.34, Z = +0.76)
		_add_cylinder(
			st_tit,
			Vector3(sx * 0.34, 0.72, 0.74),
			Vector3(sx * 0.34, 1.34, 0.74),
			0.072,
			0.064,
			12,
			true,
			true,
			_vc(0.60, 0.78, 0.40, 0.0),
			_vc(0.84, 0.88, 0.48, 0.0)
		)
		_add_hollow_ring(
			st_chrome,
			Vector3(sx * 0.34, 1.31, 0.74),
			0.084,
			0.052,
			0.06,
			12,
			Transform3D.IDENTITY,
			_vc(0.88, 0.82, 0.0, 0.25),
			_vc(0.44, 0.92, 0.0, 0.25)
		)

	# Glowing crimson cyclops front visor & armored eyebrow shroud
	_add_beveled_box(
		st_tit,
		Vector3(0.0, 0.87, -0.78),
		Vector3(0.46, 0.06, 0.12),
		0.012,
		Transform3D.IDENTITY,
		_vc(0.88, 0.24, 0.46, 0.0),
		_vc(0.54, 0.38, 0.40, 0.0)
	)
	_add_beveled_box(
		st_visor,
		Vector3(0.0, 0.80, -0.805),
		Vector3(0.38, 0.085, 0.04),
		0.008,
		Transform3D.IDENTITY,
		_vc(1.0, 0.08, 0.98, 1.0),
		_vc(0.88, 0.14, 0.92, 1.0)
	)

	_commit_st(mesh, st_carbon, &"carbon_armor")
	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_rubber, &"rubber_tread")
	_commit_st(mesh, st_yellow, &"hydraulic_yellow")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	_commit_st(mesh, st_visor, &"visor_crimson")
	return mesh


static func _mesh_hotbox_core() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st_tit := _make_st()
	var st_amber := _make_st()
	var st_hot := _make_st()

	# Flanged mortar launch collar ring
	_add_hollow_ring(
		st_tit,
		Vector3(0.0, 1.12, 0.04),
		0.32,
		0.22,
		0.16,
		16,
		Transform3D.IDENTITY,
		_vc(0.86, 0.38, 0.52, 0.0),
		_vc(0.44, 0.56, 0.46, 0.0)
	)
	# Blazing HDR thermobaric core cylinder + dome inside the mortar bay
	_add_cylinder(
		st_hot,
		Vector3(0.0, 0.92, 0.04),
		Vector3(0.0, 1.14, 0.04),
		0.195,
		0.195,
		16,
		true,
		true,
		_vc(0.92, 0.14, 0.96, 1.0),
		_vc(1.0, 0.06, 1.0, 1.0)
	)
	_add_ellipsoid(
		st_amber,
		Vector3(0.0, 1.14, 0.04),
		Vector3(0.18, 0.08, 0.18),
		6,
		14,
		_vc(1.0, 0.05, 1.0, 1.0),
		_vc(0.92, 0.12, 0.95, 1.0),
		0.0,
		PI * 0.5,
		Transform3D.IDENTITY
	)

	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_amber, &"weakpoint_amber")
	_commit_st(mesh, st_hot, &"reactor_hot")
	return mesh


static func _mesh_hotbox_hatch() -> ArrayMesh:
	# Local origin is MortarHatchPivot (0.0, 1.24, +0.40). Lid extends Z in [-0.72, 0.00].
	var mesh := ArrayMesh.new()
	var st_carbon := _make_st()
	var st_gold := _make_st()
	var st_chrome := _make_st()

	_add_beveled_box(
		st_carbon,
		Vector3(0.0, 0.0, -0.36),
		Vector3(0.72, 0.08, 0.72),
		0.018,
		Transform3D.IDENTITY,
		_vc(0.96, 0.18, 0.50, 0.0),
		_vc(0.58, 0.36, 0.44, 0.0)
	)
	_add_beveled_box(
		st_gold,
		Vector3(0.0, 0.044, -0.36),
		Vector3(0.56, 0.024, 0.14),
		0.005,
		Transform3D.IDENTITY,
		_vc(0.98, 0.12, 0.76, 0.5),
		_vc(0.86, 0.20, 0.70, 0.5)
	)
	# Dual rear hinge knuckles at Z = 0.0
	for sx: float in [-1.0, 1.0]:
		_add_cylinder(
			st_chrome,
			Vector3(sx * 0.24 - 0.05, -0.01, 0.0),
			Vector3(sx * 0.24 + 0.05, -0.01, 0.0),
			0.042,
			0.042,
			10,
			true,
			true,
			_vc(0.74, 0.30, 0.0, 0.25),
			_vc(0.86, 0.24, 0.0, 0.25)
		)

	_commit_st(mesh, st_carbon, &"carbon_armor")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	return mesh


static func _mesh_hotbox_stabilizer(side_sign: float) -> ArrayMesh:
	# Pivoted at (+-0.62, 0.38, 0.00). Local bottom at Y = -0.34 => world Y = 0.04m (>= 0.0).
	var mesh := ArrayMesh.new()
	var st_yellow := _make_st()
	var st_chrome := _make_st()
	var st_tit := _make_st()

	# Upper hydraulic yellow housing angled outward
	_add_cylinder(
		st_yellow,
		Vector3(0.0, 0.06, 0.0),
		Vector3(side_sign * 0.10, -0.14, 0.0),
		0.062,
		0.052,
		10,
		true,
		true,
		_vc(0.88, 0.32, 0.68, 0.5),
		_vc(0.72, 0.54, 0.62, 0.5)
	)
	# Lower chrome ram piston
	_add_cylinder(
		st_chrome,
		Vector3(side_sign * 0.09, -0.12, 0.0),
		Vector3(side_sign * 0.12, -0.29, 0.0),
		0.036,
		0.032,
		10,
		true,
		true,
		_vc(0.74, 0.52, 0.0, 0.25),
		_vc(0.58, 0.72, 0.0, 0.25)
	)
	# Armored ground anchor foot pad (local Y = -0.34..-0.28)
	_add_beveled_box(
		st_tit,
		Vector3(side_sign * 0.12, -0.31, 0.0),
		Vector3(0.20, 0.06, 0.28),
		0.012,
		Transform3D.IDENTITY,
		_vc(0.68, 0.72, 0.42, 0.0),
		_vc(0.42, 0.88, 0.36, 0.0)
	)

	_commit_st(mesh, st_yellow, &"hydraulic_yellow")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	_commit_st(mesh, st_tit, &"titanium_dark")
	return mesh


# ==============================================================================
# 7. Part Mesh Builders — PETE-OMEGA / WARDEN-1869 (Exact 4.100m Height!)
# ==============================================================================

static func _mesh_pete_leg(side_sign: float) -> ArrayMesh:
	# Pivot at (side_sign * 0.46, 1.56, 0.00).
	# Local Y strictly in [-1.560, +0.160] => world Y strictly in [0.000, 1.720]m!
	var mesh := ArrayMesh.new()
	var st_tit := _make_st()
	var st_gold := _make_st()
	var st_chrome := _make_st()
	var st_rubber := _make_st()

	# Heavy armored boot rubberized tread sole: local Y = -1.560..-1.480 (world 0.000..0.080)
	_add_beveled_box(
		st_rubber,
		Vector3(0.0, -1.520, -0.06),
		Vector3(0.44, 0.080, 0.68),
		0.014,
		Transform3D.IDENTITY,
		_vc(0.56, 0.80, 0.0, 0.25),
		_vc(0.38, 0.92, 0.0, 0.25)
	)
	# Titanium armored boot sabaton & toe wedge (local Y = -1.480..-1.300)
	_add_beveled_box(
		st_tit,
		Vector3(0.0, -1.390, -0.05),
		Vector3(0.42, 0.180, 0.64),
		0.030,
		Transform3D.IDENTITY,
		_vc(0.80, 0.64, 0.44, 0.0),
		_vc(0.52, 0.82, 0.38, 0.0)
	)
	_add_beveled_box(
		st_gold,
		Vector3(0.0, -1.410, -0.37),
		Vector3(0.32, 0.120, 0.12),
		0.018,
		Transform3D.IDENTITY,
		_vc(0.88, 0.60, 0.72, 0.5),
		_vc(0.60, 0.80, 0.64, 0.5)
	)
	# Lower shin greave + twin hydraulic ankle pistons (local Y = -1.320..-0.660)
	_add_tapered_frustum(
		st_tit,
		Vector3(0.0, -0.990, 0.0),
		Vector2(0.34, 0.36),
		Vector2(0.40, 0.42),
		0.660,
		Transform3D.IDENTITY,
		_vc(0.86, 0.42, 0.48, 0.0),
		_vc(0.62, 0.68, 0.42, 0.0)
	)
	_add_beveled_box(
		st_gold,
		Vector3(0.0, -0.980, -0.20),
		Vector3(0.18, 0.50, 0.08),
		0.015,
		Transform3D.IDENTITY,
		_vc(0.94, 0.36, 0.76, 0.5),
		_vc(0.76, 0.56, 0.68, 0.5)
	)
	for px: float in [-0.15, 0.15]:
		_add_cylinder(
			st_chrome,
			Vector3(px, -1.34, 0.16),
			Vector3(px, -0.78, 0.18),
			0.034,
			0.030,
			10,
			true,
			true,
			_vc(0.58, 0.74, 0.0, 0.25),
			_vc(0.76, 0.52, 0.0, 0.25)
		)
	# Heavy Old Gold knee guard shield (local Y = -0.740..-0.440)
	_add_beveled_box(
		st_gold,
		Vector3(0.0, -0.590, -0.18),
		Vector3(0.32, 0.30, 0.16),
		0.028,
		Transform3D.IDENTITY,
		_vc(0.96, 0.28, 0.78, 0.5),
		_vc(0.74, 0.44, 0.70, 0.5)
	)
	# Heavy thigh armor block & hip cylinder (local Y = -0.520..+0.160)
	_add_beveled_box(
		st_tit,
		Vector3(0.0, -0.200, 0.0),
		Vector3(0.44, 0.640, 0.48),
		0.048,
		Transform3D.IDENTITY,
		_vc(0.90, 0.24, 0.50, 0.0),
		_vc(0.66, 0.38, 0.44, 0.0)
	)
	_add_beveled_box(
		st_gold,
		Vector3(side_sign * 0.23, -0.180, 0.0),
		Vector3(0.07, 0.46, 0.28),
		0.014,
		Transform3D.IDENTITY,
		_vc(0.94, 0.22, 0.76, 0.5),
		_vc(0.78, 0.34, 0.68, 0.5)
	)
	_add_cylinder(
		st_chrome,
		Vector3(-0.18, 0.0, 0.0),
		Vector3(0.18, 0.0, 0.0),
		0.155,
		0.155,
		12,
		true,
		true,
		_vc(0.68, 0.30, 0.0, 0.25),
		_vc(0.84, 0.24, 0.0, 0.25)
	)

	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	_commit_st(mesh, st_rubber, &"rubber_tread")
	return mesh


static func _mesh_pete_torso() -> ArrayMesh:
	# World Y in [1.480, 3.260]m.
	var mesh := ArrayMesh.new()
	var st_carbon := _make_st()
	var st_tit := _make_st()
	var st_gold := _make_st()
	var st_yellow := _make_st()
	var st_chrome := _make_st()

	# Pelvis / waist block (Y = 1.48..1.90)
	_add_beveled_box(
		st_tit,
		Vector3(0.0, 1.69, 0.0),
		Vector3(1.18, 0.42, 0.72),
		0.055,
		Transform3D.IDENTITY,
		_vc(0.84, 0.30, 0.46, 0.0),
		_vc(0.50, 0.46, 0.40, 0.0)
	)
	_add_beveled_box(
		st_gold,
		Vector3(0.0, 1.72, -0.37),
		Vector3(0.36, 0.32, 0.10),
		0.020,
		Transform3D.IDENTITY,
		_vc(0.94, 0.24, 0.76, 0.5),
		_vc(0.72, 0.38, 0.68, 0.5)
	)
	# Abdominal core + twin hydraulic waist pistons (Y = 1.88..2.18)
	_add_beveled_box(
		st_carbon,
		Vector3(0.0, 2.03, 0.02),
		Vector3(0.88, 0.30, 0.62),
		0.040,
		Transform3D.IDENTITY,
		_vc(0.78, 0.24, 0.48, 0.0),
		_vc(0.54, 0.36, 0.42, 0.0)
	)
	for sx: float in [-1.0, 1.0]:
		_add_cylinder(
			st_yellow,
			Vector3(sx * 0.42, 1.88, -0.18),
			Vector3(sx * 0.48, 2.22, -0.22),
			0.068,
			0.062,
			10,
			true,
			true,
			_vc(0.78, 0.30, 0.62, 0.5),
			_vc(0.92, 0.20, 0.68, 0.5)
		)

	# Massive tapered titanium-aluminide chest carapace (Y = 2.14..3.14)
	_add_tapered_frustum(
		st_tit,
		Vector3(0.0, 2.64, -0.02),
		Vector2(1.16, 0.74),
		Vector2(1.72, 0.96),
		1.00,
		Transform3D.IDENTITY,
		_vc(0.96, 0.16, 0.54, 0.0),
		_vc(0.68, 0.28, 0.46, 0.0)
	)
	# Heavy Old Gold pectoral armor plates (left & right flanking ReactorCore)
	for sx: float in [-1.0, 1.0]:
		_add_beveled_box(
			st_gold,
			Vector3(sx * 0.50, 2.74, -0.45),
			Vector3(0.52, 0.56, 0.16),
			0.032,
			Transform3D.IDENTITY,
			_vc(0.98, 0.14, 0.80, 0.5),
			_vc(0.78, 0.26, 0.72, 0.5)
		)
		# Layered broad Boilermaker shoulder pauldrons (X in [-1.18, +1.18], Y in [2.68, 3.22])
		var p_xf := Transform3D(Basis(Vector3.FORWARD, sx * deg_to_rad(-10.0)), Vector3(sx * 0.94, 2.96, 0.0))
		_add_beveled_box(
			st_gold,
			Vector3.ZERO,
			Vector3(0.46, 0.44, 0.84),
			0.055,
			p_xf,
			_vc(0.98, 0.14, 0.78, 0.5),
			_vc(0.74, 0.28, 0.70, 0.5)
		)
		_add_beveled_box(
			st_carbon,
			Vector3(sx * 0.96, 3.16, 0.0),
			Vector3(0.32, 0.12, 0.62),
			0.025,
			Transform3D.IDENTITY,
			_vc(0.96, 0.12, 0.54, 0.0),
			_vc(0.76, 0.22, 0.48, 0.0)
		)

	# Iconic steel locomotive chains draped in X-bandoliers across the chest
	for band_sign: float in [-1.0, 1.0]:
		for i: int in range(7):
			var t: float = float(i) / 6.0
			var lx: float = lerpf(-0.62 * band_sign, 0.62 * band_sign, t)
			var ly: float = lerpf(3.04, 2.24, t)
			# Skip direct center overlap over ReactorCore so reactor stays blazingly legible
			if absf(lx) < 0.24 and absf(ly - 2.58) < 0.24:
				continue
			var link_rot := Basis(Vector3.BACK, band_sign * deg_to_rad(34.0))
			if (i % 2) == 1:
				link_rot = link_rot * Basis(Vector3.UP, deg_to_rad(55.0))
			_add_beveled_box(
				st_chrome,
				Vector3.ZERO,
				Vector3(0.15, 0.065, 0.075),
				0.012,
				Transform3D(link_rot, Vector3(lx, ly, -0.52)),
				_vc(0.94, 0.26, 0.0, 0.25),
				_vc(0.68, 0.42, 0.0, 0.25)
			)

	# Armored gorilla-neck gorget collar (Y = 3.10..3.26)
	_add_hollow_ring(
		st_carbon,
		Vector3(0.0, 3.18, -0.04),
		0.42,
		0.28,
		0.16,
		16,
		Transform3D.IDENTITY,
		_vc(0.92, 0.14, 0.52, 0.0),
		_vc(0.52, 0.26, 0.44, 0.0)
	)

	_commit_st(mesh, st_carbon, &"carbon_armor")
	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_yellow, &"hydraulic_yellow")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	return mesh


static func _mesh_pete_reactor() -> ArrayMesh:
	# Positioned at (0.0, 2.58, -0.44). World Y in [2.34, 2.82]m.
	var mesh := ArrayMesh.new()
	var st_tit := _make_st()
	var st_hot := _make_st()
	var st_gold := _make_st()

	var face_front := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	_add_hollow_ring(
		st_tit,
		Vector3.ZERO,
		0.24,
		0.16,
		0.14,
		16,
		face_front,
		_vc(0.88, 0.18, 0.58, 0.0),
		_vc(0.46, 0.30, 0.50, 0.0)
	)
	_add_hollow_ring(
		st_gold,
		Vector3.ZERO,
		0.23,
		0.185,
		0.05,
		16,
		Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, -0.05)),
		_vc(0.96, 0.12, 0.80, 0.5),
		_vc(0.76, 0.22, 0.72, 0.5)
	)
	_add_ellipsoid(
		st_hot,
		Vector3(0.0, 0.0, -0.03),
		Vector3(0.165, 0.165, 0.10),
		8,
		16,
		_vc(1.0, 0.05, 1.0, 1.0),
		_vc(0.92, 0.12, 0.96, 1.0),
		0.0,
		PI,
		Transform3D.IDENTITY
	)

	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_hot, &"reactor_hot")
	_commit_st(mesh, st_gold, &"purdue_gold")
	return mesh


static func _mesh_pete_stacks() -> ArrayMesh:
	# Dual pressurized dorsal steam boiler stacks strictly capped at world Y = 3.940m (< 4.100m!).
	var mesh := ArrayMesh.new()
	var st_tit := _make_st()
	var st_gold := _make_st()
	var st_chrome := _make_st()
	var st_amber := _make_st()

	# Cross-manifold pressure bridge linking both tanks
	_add_cylinder(
		st_chrome,
		Vector3(-0.46, 2.86, 0.50),
		Vector3(0.46, 2.86, 0.50),
		0.09,
		0.09,
		12,
		true,
		true,
		_vc(0.74, 0.52, 0.0, 0.25),
		_vc(0.74, 0.52, 0.0, 0.25)
	)
	# Central pressure regulator block
	_add_beveled_box(
		st_tit,
		Vector3(0.0, 2.86, 0.52),
		Vector3(0.32, 0.42, 0.28),
		0.030,
		Transform3D.IDENTITY,
		_vc(0.86, 0.48, 0.52, 0.0),
		_vc(0.56, 0.64, 0.44, 0.0)
	)

	for sx: float in [-1.0, 1.0]:
		var bx: float = sx * 0.46
		# Main boiler drum (Y = 2.30..3.42)
		_add_cylinder(
			st_tit,
			Vector3(bx, 2.30, 0.50),
			Vector3(bx, 3.42, 0.50),
			0.22,
			0.21,
			14,
			true,
			true,
			_vc(0.62, 0.62, 0.48, 0.0),
			_vc(0.88, 0.72, 0.56, 0.0)
		)
		# Old Gold boiler reinforcement straps
		for ry: float in [2.56, 3.16]:
			_add_hollow_ring(
				st_gold,
				Vector3(bx, ry, 0.50),
				0.238,
				0.205,
				0.075,
				14,
				Transform3D.IDENTITY,
				_vc(0.94, 0.44, 0.78, 0.5),
				_vc(0.74, 0.58, 0.70, 0.5)
			)
		# Upper exhaust stack pipe (Y = 3.42..3.88)
		_add_cylinder(
			st_chrome,
			Vector3(bx, 3.42, 0.50),
			Vector3(bx, 3.88, 0.50),
			0.145,
			0.125,
			14,
			true,
			true,
			_vc(0.78, 0.76, 0.0, 0.25),
			_vc(0.92, 0.86, 0.0, 0.25)
		)
		# Blazing HDR amber steam exhaust vent collar strictly capped at Y = 3.940m!
		_add_hollow_ring(
			st_amber,
			Vector3(bx, 3.890, 0.50),
			0.155,
			0.088,
			0.100,
			14,
			Transform3D.IDENTITY,
			_vc(1.0, 0.14, 0.98, 1.0),
			_vc(0.88, 0.22, 0.94, 1.0)
		)
		# Rear glowing boiler sight-glass slit facing +Z (weakpoint cue)
		_add_beveled_box(
			st_amber,
			Vector3(bx, 3.22, 0.72),
			Vector3(0.11, 0.36, 0.05),
			0.008,
			Transform3D.IDENTITY,
			_vc(1.0, 0.10, 0.98, 1.0),
			_vc(0.90, 0.18, 0.92, 1.0)
		)

	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	_commit_st(mesh, st_amber, &"weakpoint_amber")
	return mesh


static func _mesh_pete_head() -> ArrayMesh:
	# Positioned at (0.0, 3.22, -0.04).
	# Local Y strictly in [0.000, +0.880] => exact world Y max = 3.22 + 0.880 = 4.100m!
	var mesh := ArrayMesh.new()
	var st_resin := _make_st()
	var st_hardhat := _make_st()
	var st_gold := _make_st()
	var st_carbon := _make_st()
	var st_chrome := _make_st()
	var st_eye_gold := _make_st()
	var st_visor := _make_st()

	# Armored neck post (local Y = 0.00..0.14)
	_add_cylinder(
		st_carbon,
		Vector3(0.0, 0.00, 0.0),
		Vector3(0.0, 0.14, 0.0),
		0.17,
		0.15,
		12,
		true,
		true,
		_vc(0.46, 0.26, 0.44, 0.0),
		_vc(0.68, 0.18, 0.48, 0.0)
	)
	# Oversized angular sculpted Purdue Pete resin jaw & cranium (local Y = 0.04..0.56)
	_add_tapered_frustum(
		st_resin,
		Vector3(0.0, 0.18, -0.05),
		Vector2(0.40, 0.46),
		Vector2(0.52, 0.56),
		0.26,
		Transform3D.IDENTITY,
		_vc(0.90, 0.16, 0.52, 0.5),
		_vc(0.68, 0.26, 0.44, 0.5)
	)
	_add_beveled_box(
		st_resin,
		Vector3(0.0, 0.40, -0.02),
		Vector3(0.54, 0.30, 0.58),
		0.055,
		Transform3D.IDENTITY,
		_vc(0.96, 0.10, 0.56, 0.5),
		_vc(0.78, 0.18, 0.48, 0.5)
	)
	# Prominent sculpted nose ridge
	_add_tapered_frustum(
		st_resin,
		Vector3(0.0, 0.31, -0.34),
		Vector2(0.11, 0.10),
		Vector2(0.07, 0.06),
		0.12,
		Transform3D.IDENTITY,
		_vc(0.94, 0.12, 0.52, 0.5),
		_vc(0.74, 0.20, 0.46, 0.5)
	)
	# Frozen wide mascot metallic grin grill (local Y = 0.14..0.22, Z = -0.32)
	_add_beveled_box(
		st_chrome,
		Vector3(0.0, 0.175, -0.315),
		Vector3(0.32, 0.075, 0.05),
		0.010,
		Transform3D.IDENTITY,
		_vc(0.92, 0.18, 0.0, 0.25),
		_vc(0.72, 0.26, 0.0, 0.25)
	)
	# Scorched cracked right cheek revealing internal titanium/carbon cavity (+X, -Z)
	_add_beveled_box(
		st_carbon,
		Vector3(0.15, 0.33, -0.31),
		Vector3(0.20, 0.22, 0.05),
		0.012,
		Transform3D.IDENTITY,
		_vc(0.52, 0.46, 0.72, 0.0),
		_vc(0.38, 0.58, 0.64, 0.0)
	)
	# Right cracked blazing 1,000W Old Gold targeting laser eye (local Y = 0.38 => world Y = 3.60!)
	_add_ellipsoid(
		st_eye_gold,
		Vector3(0.14, 0.38, -0.33),
		Vector3(0.088, 0.062, 0.055),
		6,
		12,
		_vc(1.0, 0.04, 1.0, 1.0),
		_vc(0.94, 0.08, 0.96, 1.0),
		0.0,
		PI,
		Transform3D.IDENTITY
	)
	# Jagged laser crack accent beneath right eye
	_add_beveled_box(
		st_eye_gold,
		Vector3.ZERO,
		Vector3(0.11, 0.024, 0.025),
		0.004,
		Transform3D(Basis(Vector3.BACK, deg_to_rad(-28.0)), Vector3(0.17, 0.29, -0.335)),
		_vc(1.0, 0.06, 1.0, 1.0),
		_vc(0.92, 0.10, 0.96, 1.0)
	)
	# Left blazing crimson mascot eye
	_add_ellipsoid(
		st_visor,
		Vector3(-0.14, 0.38, -0.32),
		Vector3(0.068, 0.046, 0.045),
		6,
		12,
		_vc(1.0, 0.05, 0.98, 1.0),
		_vc(0.90, 0.10, 0.94, 1.0),
		0.0,
		PI,
		Transform3D.IDENTITY
	)

	# Iconic angular Boilermaker Hard-Hat:
	# 1) Full wrap-around brim + bold forward visor peak (local Y = 0.52..0.60, Z = -0.52..+0.36)
	_add_beveled_box(
		st_hardhat,
		Vector3(0.0, 0.56, -0.02),
		Vector3(0.72, 0.075, 0.74),
		0.018,
		Transform3D.IDENTITY,
		_vc(0.98, 0.10, 0.72, 0.5),
		_vc(0.76, 0.22, 0.64, 0.5)
	)
	_add_tapered_frustum(
		st_gold,
		Vector3(0.0, 0.555, -0.43),
		Vector2(0.56, 0.22),
		Vector2(0.46, 0.18),
		0.06,
		Transform3D.IDENTITY,
		_vc(0.98, 0.08, 0.78, 0.5),
		_vc(0.78, 0.18, 0.70, 0.5)
	)
	# 2) Dome hemisphere (local Y = 0.560..0.840 => world 3.780..4.060m, strictly < 4.100m)
	_add_ellipsoid(
		st_hardhat,
		Vector3(0.0, 0.560, 0.0),
		Vector3(0.33, 0.280, 0.36),
		8,
		16,
		_vc(1.0, 0.06, 0.76, 0.5),
		_vc(0.84, 0.16, 0.68, 0.5),
		0.0,
		PI * 0.5,
		Transform3D.IDENTITY
	)
	# 3) Central longitudinal Boilermaker hard-hat ridge crest:
	#    center Y = 0.820, height = 0.120 => exact top plane at local Y = +0.880 => WORLD Y = 4.100m!
	_add_beveled_box(
		st_gold,
		Vector3(0.0, 0.820, 0.0),
		Vector3(0.14, 0.120, 0.60),
		0.024,
		Transform3D.IDENTITY,
		_vc(1.0, 0.05, 0.82, 0.5),
		_vc(0.86, 0.14, 0.72, 0.5)
	)

	_commit_st(mesh, st_resin, &"mascot_resin")
	_commit_st(mesh, st_hardhat, &"hardhat_gold")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_carbon, &"carbon_armor")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	_commit_st(mesh, st_eye_gold, &"eye_gold_laser")
	_commit_st(mesh, st_visor, &"visor_crimson")
	return mesh


static func _mesh_pete_arm_left() -> ArrayMesh:
	# Pivot at (-1.04, 2.94, 0.00). Local Y in [-1.52, +0.22] => world Y in [1.42, 3.16]m.
	var mesh := ArrayMesh.new()
	var st_tit := _make_st()
	var st_gold := _make_st()
	var st_yellow := _make_st()
	var st_chrome := _make_st()

	# Shoulder actuator drum
	_add_cylinder(
		st_tit,
		Vector3(-0.14, 0.0, 0.0),
		Vector3(0.14, 0.0, 0.0),
		0.22,
		0.22,
		12,
		true,
		true,
		_vc(0.76, 0.22, 0.48, 0.0),
		_vc(0.90, 0.16, 0.52, 0.0)
	)
	# Armored bicep (local Y = -0.66..0.00)
	_add_beveled_box(
		st_tit,
		Vector3(-0.04, -0.34, 0.0),
		Vector3(0.32, 0.62, 0.34),
		0.040,
		Transform3D.IDENTITY,
		_vc(0.90, 0.20, 0.50, 0.0),
		_vc(0.68, 0.34, 0.44, 0.0)
	)
	# Elbow drum
	_add_cylinder(
		st_chrome,
		Vector3(-0.18, -0.66, 0.0),
		Vector3(0.10, -0.66, 0.0),
		0.14,
		0.14,
		12,
		true,
		true,
		_vc(0.70, 0.28, 0.0, 0.25),
		_vc(0.86, 0.22, 0.0, 0.25)
	)
	# Heavy armored forearm + twin yellow hydraulic rams (local Y = -1.20..-0.64)
	_add_beveled_box(
		st_gold,
		Vector3(-0.06, -0.94, -0.08),
		Vector3(0.36, 0.54, 0.38),
		0.042,
		Transform3D.IDENTITY,
		_vc(0.94, 0.22, 0.78, 0.5),
		_vc(0.72, 0.38, 0.68, 0.5)
	)
	for rz: float in [-0.22, 0.08]:
		_add_cylinder(
			st_yellow,
			Vector3(-0.22, -0.66, rz),
			Vector3(-0.24, -1.14, rz - 0.04),
			0.050,
			0.044,
			10,
			true,
			true,
			_vc(0.92, 0.24, 0.68, 0.5),
			_vc(0.76, 0.38, 0.62, 0.5)
		)
	# Demolition gauntlet + 3 articulated steel claws (local Y = -1.52..-1.16)
	_add_beveled_box(
		st_tit,
		Vector3(-0.06, -1.26, -0.10),
		Vector3(0.30, 0.22, 0.32),
		0.025,
		Transform3D.IDENTITY,
		_vc(0.82, 0.34, 0.46, 0.0),
		_vc(0.58, 0.48, 0.40, 0.0)
	)
	for cz: float in [-0.20, -0.10, 0.0]:
		_add_beveled_box(
			st_chrome,
			Vector3(-0.08, -1.44, cz),
			Vector3(0.08, 0.16, 0.06),
			0.010,
			Transform3D.IDENTITY,
			_vc(0.86, 0.34, 0.0, 0.25),
			_vc(0.62, 0.50, 0.0, 0.25)
		)

	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_yellow, &"hydraulic_yellow")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	return mesh


static func _mesh_pete_arm_right() -> ArrayMesh:
	# Pivot at (+1.04, 2.94, 0.00). Grips HammerMesh at local (+0.06, -1.26, -0.34).
	# Local Y in [-1.44, +0.22] => world Y in [1.50, 3.16]m.
	var mesh := ArrayMesh.new()
	var st_tit := _make_st()
	var st_gold := _make_st()
	var st_yellow := _make_st()
	var st_chrome := _make_st()

	_add_cylinder(
		st_tit,
		Vector3(-0.14, 0.0, 0.0),
		Vector3(0.14, 0.0, 0.0),
		0.22,
		0.22,
		12,
		true,
		true,
		_vc(0.76, 0.22, 0.48, 0.0),
		_vc(0.90, 0.16, 0.52, 0.0)
	)
	# Upper bicep
	_add_beveled_box(
		st_tit,
		Vector3(0.04, -0.34, 0.0),
		Vector3(0.32, 0.62, 0.34),
		0.040,
		Transform3D.IDENTITY,
		_vc(0.90, 0.20, 0.50, 0.0),
		_vc(0.68, 0.34, 0.44, 0.0)
	)
	# Elbow actuator
	_add_cylinder(
		st_chrome,
		Vector3(-0.10, -0.66, 0.0),
		Vector3(0.18, -0.66, 0.0),
		0.14,
		0.14,
		12,
		true,
		true,
		_vc(0.70, 0.28, 0.0, 0.25),
		_vc(0.86, 0.22, 0.0, 0.25)
	)
	# Forward-angled forearm reaching hammer grip (+0.06, -1.26, -0.34)
	_add_cylinder(
		st_gold,
		Vector3(0.05, -0.66, -0.02),
		Vector3(0.06, -1.16, -0.28),
		0.19,
		0.17,
		12,
		true,
		true,
		_vc(0.94, 0.22, 0.78, 0.5),
		_vc(0.76, 0.36, 0.70, 0.5)
	)
	# Twin yellow hydraulic forearm rams
	for sx_off: float in [-0.15, 0.15]:
		_add_cylinder(
			st_yellow,
			Vector3(0.06 + sx_off, -0.66, 0.06),
			Vector3(0.06 + sx_off, -1.16, -0.22),
			0.048,
			0.044,
			10,
			true,
			true,
			_vc(0.92, 0.24, 0.68, 0.5),
			_vc(0.78, 0.38, 0.62, 0.5)
		)
	# Armored gauntlet clamping hammer shaft (local Y = -1.44..-1.12)
	_add_beveled_box(
		st_tit,
		Vector3(0.06, -1.26, -0.34),
		Vector3(0.32, 0.30, 0.32),
		0.035,
		Transform3D.IDENTITY,
		_vc(0.84, 0.30, 0.48, 0.0),
		_vc(0.58, 0.46, 0.42, 0.0)
	)

	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_yellow, &"hydraulic_yellow")
	_commit_st(mesh, st_chrome, &"steel_chrome")
	return mesh


static func _mesh_pete_hammer() -> ArrayMesh:
	# Mounted under Arm_Right_Pivot at local (+0.06, -1.26, -0.34) => world origin (+1.10, 1.68, -0.34).
	# Total length ~2.55m (pommel Z = +0.58 to head front Z = -1.99).
	# Local Y strictly in [-0.20, +0.70] => world Y strictly in [1.48, 2.38]m (inside [1.40, 2.50]m!).
	var mesh := ArrayMesh.new()
	var st_chrome := _make_st()
	var st_tit := _make_st()
	var st_gold := _make_st()
	var st_yellow := _make_st()
	var st_hot := _make_st()
	var st_reactor := _make_st()

	var p_pommel := Vector3(0.0, -0.11, 0.54)
	var p_head := Vector3(0.0, 0.34, -1.75)

	# Weighted rear counterweight pommel (world Y >= 1.48m)
	_add_cylinder(
		st_gold,
		Vector3(0.0, -0.13, 0.62),
		Vector3(0.0, -0.09, 0.44),
		0.090,
		0.075,
		12,
		true,
		true,
		_vc(0.88, 0.32, 0.74, 0.5),
		_vc(0.76, 0.40, 0.68, 0.5)
	)
	# Heavy chrome/titanium sledgehammer shaft (2.33m span)
	_add_cylinder(
		st_chrome,
		p_pommel,
		p_head,
		0.060,
		0.072,
		12,
		true,
		true,
		_vc(0.76, 0.34, 0.0, 0.25),
		_vc(0.94, 0.28, 0.0, 0.25)
	)
	# Hydraulic yellow boost sleeve & Old Gold collar near hammer head
	_add_cylinder(
		st_yellow,
		Vector3(0.0, 0.16, -0.82),
		Vector3(0.0, 0.28, -1.42),
		0.105,
		0.115,
		12,
		true,
		true,
		_vc(0.92, 0.28, 0.68, 0.5),
		_vc(0.84, 0.36, 0.64, 0.5)
	)
	_add_cylinder(
		st_gold,
		Vector3(0.0, 0.27, -1.38),
		Vector3(0.0, 0.31, -1.56),
		0.135,
		0.145,
		12,
		true,
		true,
		_vc(0.96, 0.24, 0.78, 0.5),
		_vc(0.88, 0.32, 0.74, 0.5)
	)

	# Massive beveled 900C cherry-red induction-heated Forge-Breaker hammer head
	# Center (0.0, +0.34, -1.75), size (0.56, 0.62, 0.48) => local Y in [+0.03, +0.65] (world 1.71..2.33m)
	_add_beveled_box(
		st_hot,
		p_head,
		Vector3(0.56, 0.62, 0.48),
		0.065,
		Transform3D.IDENTITY,
		_vc(1.0, 0.12, 0.98, 1.0),
		_vc(0.88, 0.24, 0.92, 1.0)
	)
	# Dark titanium structural clamping ribs framing the incandescent head
	for sx: float in [-1.0, 1.0]:
		_add_beveled_box(
			st_tit,
			p_head + Vector3(sx * 0.27, 0.0, 0.0),
			Vector3(0.08, 0.54, 0.40),
			0.016,
			Transform3D.IDENTITY,
			_vc(0.84, 0.42, 0.54, 0.0),
			_vc(0.54, 0.58, 0.46, 0.0)
		)
	# Embedded slag-mortar bore ring on upper face of Forge-Breaker (local Y = +0.64..+0.70 => world 2.38m)
	_add_hollow_ring(
		st_tit,
		p_head + Vector3(0.0, 0.33, 0.0),
		0.17,
		0.10,
		0.06,
		14,
		Transform3D.IDENTITY,
		_vc(0.88, 0.56, 0.56, 0.0),
		_vc(0.46, 0.68, 0.48, 0.0)
	)
	_add_cylinder(
		st_reactor,
		p_head + Vector3(0.0, 0.30, 0.0),
		p_head + Vector3(0.0, 0.355, 0.0),
		0.098,
		0.098,
		12,
		true,
		true,
		_vc(0.96, 0.08, 1.0, 1.0),
		_vc(1.0, 0.04, 1.0, 1.0)
	)

	_commit_st(mesh, st_chrome, &"steel_chrome")
	_commit_st(mesh, st_tit, &"titanium_dark")
	_commit_st(mesh, st_gold, &"purdue_gold")
	_commit_st(mesh, st_yellow, &"hydraulic_yellow")
	_commit_st(mesh, st_hot, &"hammer_hot")
	_commit_st(mesh, st_reactor, &"reactor_hot")
	return mesh


# ==============================================================================
# 8. Internal Material Library (Zero M2 Dependency)
# ==============================================================================

static func _get_material(mat_id: StringName) -> Material:
	if _material_cache.has(mat_id):
		return _material_cache[mat_id] as Material

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false

	match mat_id:
		&"carbon_armor":
			mat.albedo_color = Color(0.106, 0.118, 0.141)
			mat.metallic = 0.78
			mat.roughness = 0.34
		&"titanium_dark":
			mat.albedo_color = Color(0.176, 0.196, 0.231)
			mat.metallic = 0.88
			mat.roughness = 0.28
		&"purdue_gold":
			mat.albedo_color = Color(0.808, 0.722, 0.533)
			mat.metallic = 0.86
			mat.roughness = 0.25
		&"hardhat_gold":
			mat.albedo_color = Color(0.835, 0.700, 0.410)
			mat.metallic = 0.64
			mat.roughness = 0.24
		&"mascot_resin":
			mat.albedo_color = Color(0.847, 0.780, 0.659)
			mat.metallic = 0.16
			mat.roughness = 0.38
		&"hydraulic_yellow":
			mat.albedo_color = Color(0.898, 0.659, 0.137)
			mat.metallic = 0.45
			mat.roughness = 0.34
		&"steel_chrome":
			mat.albedo_color = Color(0.553, 0.588, 0.639)
			mat.metallic = 0.94
			mat.roughness = 0.18
		&"rubber_tread":
			mat.albedo_color = Color(0.067, 0.071, 0.086)
			mat.metallic = 0.08
			mat.roughness = 0.86
		&"visor_crimson":
			mat.albedo_color = Color(0.16, 0.02, 0.04)
			mat.metallic = 0.20
			mat.roughness = 0.12
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.09, 0.18)
			mat.emission_energy_multiplier = 4.2
		&"lidar_orange":
			mat.albedo_color = Color(1.0, 0.42, 0.02)
			mat.metallic = 0.15
			mat.roughness = 0.22
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.34, 0.0)
			mat.emission_energy_multiplier = 4.6
		&"weakpoint_amber":
			mat.albedo_color = Color(1.0, 0.58, 0.08)
			mat.metallic = 0.25
			mat.roughness = 0.16
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.46, 0.04)
			mat.emission_energy_multiplier = 5.0
		&"eye_gold_laser":
			mat.albedo_color = Color(1.0, 0.82, 0.30)
			mat.metallic = 0.15
			mat.roughness = 0.10
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.72, 0.11)
			mat.emission_energy_multiplier = 6.2
		&"reactor_hot":
			mat.albedo_color = Color(0.95, 0.36, 0.08)
			mat.metallic = 0.20
			mat.roughness = 0.14
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.34, 0.06)
			mat.emission_energy_multiplier = 5.5
		&"battery_cyan":
			mat.albedo_color = Color(0.16, 0.88, 1.0)
			mat.metallic = 0.20
			mat.roughness = 0.14
			mat.emission_enabled = true
			mat.emission = Color(0.14, 0.86, 1.0)
			mat.emission_energy_multiplier = 4.5
		&"hammer_hot":
			mat.albedo_color = Color(0.32, 0.07, 0.04)
			mat.metallic = 0.72
			mat.roughness = 0.26
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.17, 0.04)
			mat.emission_energy_multiplier = 5.8
		&"spotlight_cone":
			if ResourceLoader.exists("res://materials/MaterialLibrary.gd"):
				var mat_lib: Resource = ResourceLoader.load("res://materials/MaterialLibrary.gd")
				if mat_lib != null and mat_lib.has_method(&"get_volumetric_beam"):
					var beam_mat: Variant = mat_lib.call(&"get_volumetric_beam", true)
					if beam_mat is Material and not (
						beam_mat is ShaderMaterial and (beam_mat as ShaderMaterial).shader == null
					):
						_material_cache[mat_id] = beam_mat
						return beam_mat as Material
			mat.albedo_color = Color(1.0, 0.26, 0.20, 0.24)
			mat.metallic = 0.0
			mat.roughness = 1.0
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_:
			mat.albedo_color = Color(0.25, 0.27, 0.31)
			mat.metallic = 0.75
			mat.roughness = 0.35

	# PBR polish (EnemyMeshKit): shared triplanar albedo/roughness noise on every opaque,
	# non-emissive surface, plus a light clearcoat on painted armour so bevels catch highlights.
	if not mat.emission_enabled and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
		preload("res://entities/enemies/EnemyMeshKit.gd").apply_variation(mat, 1.1)
		if mat_id == &"carbon_armor" or mat_id == &"titanium_dark":
			mat.albedo_color = mat.albedo_color.lightened(0.12)
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.35
			mat.clearcoat_roughness = 0.2

	_material_cache[mat_id] = mat
	return mat


# ==============================================================================
# 9. Core SurfaceTool CW-Winding Geometry Primitive Kit
# ==============================================================================

static func _vc(ao: float, weather: float, corruption: float, sub_id: float) -> Color:
	return Color(
		clampf(ao, 0.0, 1.0),
		clampf(weather, 0.0, 1.0),
		clampf(corruption, 0.0, 1.0),
		clampf(sub_id, 0.0, 1.0)
	)


static func _clamp_color(c: Color) -> Color:
	return Color(
		clampf(c.r if is_finite(c.r) else 1.0, 0.0, 1.0),
		clampf(c.g if is_finite(c.g) else 0.0, 0.0, 1.0),
		clampf(c.b if is_finite(c.b) else 0.0, 0.0, 1.0),
		clampf(c.a if is_finite(c.a) else 0.0, 0.0, 1.0)
	)


static func _make_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _commit_st(mesh: ArrayMesh, st: SurfaceTool, mat_id: StringName) -> void:
	st.index()
	st.set_material(_get_material(mat_id))
	st.commit(mesh)


static func _get_or_build_mesh(cache_key: StringName, builder: Callable) -> ArrayMesh:
	if _part_mesh_cache.has(cache_key):
		return _part_mesh_cache[cache_key] as ArrayMesh
	var built: ArrayMesh = builder.call() as ArrayMesh
	_part_mesh_cache[cache_key] = built
	return built


static func _make_mesh_node(
	node_name: String,
	mesh: ArrayMesh,
	pos: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	return mi


static func _make_socket(socket_name: String, pos: Vector3) -> Marker3D:
	var mk := Marker3D.new()
	mk.name = socket_name
	mk.position = pos
	mk.gizmo_extents = 0.25
	return mk


static func _emit_tri(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	n0: Vector3,
	n1: Vector3,
	n2: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	c0: Color,
	c1: Color,
	c2: Color,
	expected_n: Vector3
) -> void:
	if not (v0.is_finite() and v1.is_finite() and v2.is_finite()):
		return
	var cross_n: Vector3 = (v2 - v0).cross(v1 - v0)
	if not cross_n.is_finite() or cross_n.length_squared() <= 1e-12:
		return

	if expected_n.is_finite() and expected_n.length_squared() > 1e-12:
		if cross_n.dot(expected_n) < 0.0:
			var tv: Vector3 = v1
			v1 = v2
			v2 = tv
			var tn: Vector3 = n1
			n1 = n2
			n2 = tn
			var tuv: Vector2 = uv1
			uv1 = uv2
			uv2 = tuv
			var tc: Color = c1
			c1 = c2
			c2 = tc
			cross_n = -cross_n

	var flat_n: Vector3 = cross_n.normalized()
	var fn0: Vector3 = n0.normalized() if (n0.is_finite() and n0.length_squared() > 1e-8) else flat_n
	var fn1: Vector3 = n1.normalized() if (n1.is_finite() and n1.length_squared() > 1e-8) else flat_n
	var fn2: Vector3 = n2.normalized() if (n2.is_finite() and n2.length_squared() > 1e-8) else flat_n
	if fn0.dot(flat_n) <= 0.0:
		fn0 = flat_n
	if fn1.dot(flat_n) <= 0.0:
		fn1 = flat_n
	if fn2.dot(flat_n) <= 0.0:
		fn2 = flat_n

	st.set_color(_clamp_color(c0))
	st.set_normal(fn0)
	st.set_uv(uv0 if uv0.is_finite() else Vector2.ZERO)
	st.add_vertex(v0)

	st.set_color(_clamp_color(c1))
	st.set_normal(fn1)
	st.set_uv(uv1 if uv1.is_finite() else Vector2.ZERO)
	st.add_vertex(v1)

	st.set_color(_clamp_color(c2))
	st.set_normal(fn2)
	st.set_uv(uv2 if uv2.is_finite() else Vector2.ZERO)
	st.add_vertex(v2)


static func _emit_quad_flat(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	normal: Vector3,
	c0: Color,
	c1: Color,
	c2: Color,
	c3: Color
) -> void:
	_emit_tri(
		st,
		p0, p3, p2,
		normal, normal, normal,
		Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0),
		c0, c3, c2,
		normal
	)
	_emit_tri(
		st,
		p0, p2, p1,
		normal, normal, normal,
		Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0),
		c0, c2, c1,
		normal
	)


static func _add_beveled_box(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	bevel: float,
	xform: Transform3D,
	vc_top: Color,
	vc_bot: Color
) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	if hx <= 1e-5 or hy <= 1e-5 or hz <= 1e-5:
		return

	var b: float = clampf(bevel, 0.0, minf(minf(hx, hy), hz) * 0.70)
	var xf := Transform3D(xform.basis, xform.origin + xform.basis * center)
	var n_basis: Basis = xf.basis.orthonormalized()

	if b <= 1e-4:
		var q_faces: Array = [
			[Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3.RIGHT],
			[Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3.LEFT],
			[Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz), Vector3.UP],
			[Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3.DOWN],
			[Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz), Vector3.BACK],
			[Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3.FORWARD],
		]
		for f_var: Variant in q_faces:
			var f: Array = f_var as Array
			var lp0: Vector3 = f[0] as Vector3
			var lp1: Vector3 = f[1] as Vector3
			var lp2: Vector3 = f[2] as Vector3
			var lp3: Vector3 = f[3] as Vector3
			var wn: Vector3 = (n_basis * (f[4] as Vector3)).normalized()
			_emit_quad_flat(
				st,
				xf * lp0, xf * lp1, xf * lp2, xf * lp3,
				wn,
				vc_bot.lerp(vc_top, (lp0.y + hy) / size.y),
				vc_bot.lerp(vc_top, (lp1.y + hy) / size.y),
				vc_bot.lerp(vc_top, (lp2.y + hy) / size.y),
				vc_bot.lerp(vc_top, (lp3.y + hy) / size.y)
			)
		return

	var ix: float = hx - b
	var iy: float = hy - b
	var iz: float = hz - b

	# 6 main inset faces
	var main_faces: Array = [
		[Vector3(hx, -iy, -iz), Vector3(hx, -iy, iz), Vector3(hx, iy, iz), Vector3(hx, iy, -iz), Vector3.RIGHT],
		[Vector3(-hx, -iy, iz), Vector3(-hx, -iy, -iz), Vector3(-hx, iy, -iz), Vector3(-hx, iy, iz), Vector3.LEFT],
		[Vector3(-ix, hy, -iz), Vector3(ix, hy, -iz), Vector3(ix, hy, iz), Vector3(-ix, hy, iz), Vector3.UP],
		[Vector3(-ix, -hy, iz), Vector3(ix, -hy, iz), Vector3(ix, -hy, -iz), Vector3(-ix, -hy, -iz), Vector3.DOWN],
		[Vector3(-ix, -iy, hz), Vector3(ix, -iy, hz), Vector3(ix, iy, hz), Vector3(-ix, iy, hz), Vector3.BACK],
		[Vector3(ix, -iy, -hz), Vector3(-ix, -iy, -hz), Vector3(-ix, iy, -hz), Vector3(ix, iy, -hz), Vector3.FORWARD],
	]
	for mf_var: Variant in main_faces:
		var mf: Array = mf_var as Array
		var lp0: Vector3 = mf[0] as Vector3
		var lp1: Vector3 = mf[1] as Vector3
		var lp2: Vector3 = mf[2] as Vector3
		var lp3: Vector3 = mf[3] as Vector3
		var wn: Vector3 = (n_basis * (mf[4] as Vector3)).normalized()
		_emit_quad_flat(
			st,
			xf * lp0, xf * lp1, xf * lp2, xf * lp3,
			wn,
			vc_bot.lerp(vc_top, (lp0.y + hy) / size.y),
			vc_bot.lerp(vc_top, (lp1.y + hy) / size.y),
			vc_bot.lerp(vc_top, (lp2.y + hy) / size.y),
			vc_bot.lerp(vc_top, (lp3.y + hy) / size.y)
		)

	# 4 vertical edge chamfers
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var xb := Vector3(sx * hx, -iy, sz * iz)
			var xt := Vector3(sx * hx, iy, sz * iz)
			var zb := Vector3(sx * ix, -iy, sz * hz)
			var zt := Vector3(sx * ix, iy, sz * hz)
			var wn: Vector3 = (n_basis * Vector3(sx, 0.0, sz).normalized()).normalized()
			var cb: Color = vc_bot.lerp(vc_top, (-iy + hy) / size.y)
			var ct: Color = vc_bot.lerp(vc_top, (iy + hy) / size.y)
			_emit_quad_flat(st, xf * xb, xf * zb, xf * zt, xf * xt, wn, cb, cb, ct, ct)

	# 4 X-parallel edge chamfers
	for sy: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var yl := Vector3(-ix, sy * hy, sz * iz)
			var yr := Vector3(ix, sy * hy, sz * iz)
			var zl := Vector3(-ix, sy * iy, sz * hz)
			var zr := Vector3(ix, sy * iy, sz * hz)
			var wn: Vector3 = (n_basis * Vector3(0.0, sy, sz).normalized()).normalized()
			var cy: Color = vc_bot.lerp(vc_top, (sy * hy + hy) / size.y)
			var cz: Color = vc_bot.lerp(vc_top, (sy * iy + hy) / size.y)
			_emit_quad_flat(st, xf * yl, xf * yr, xf * zr, xf * zl, wn, cy, cy, cz, cz)

	# 4 Z-parallel edge chamfers
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var xf_pt := Vector3(sx * hx, sy * iy, -iz)
			var xb_pt := Vector3(sx * hx, sy * iy, iz)
			var yf_pt := Vector3(sx * ix, sy * hy, -iz)
			var yb_pt := Vector3(sx * ix, sy * hy, iz)
			var wn: Vector3 = (n_basis * Vector3(sx, sy, 0.0).normalized()).normalized()
			var cx: Color = vc_bot.lerp(vc_top, (sy * iy + hy) / size.y)
			var cy: Color = vc_bot.lerp(vc_top, (sy * hy + hy) / size.y)
			_emit_quad_flat(st, xf * xf_pt, xf * xb_pt, xf * yb_pt, xf * yf_pt, wn, cx, cx, cy, cy)

	# 8 corner chamfer triangles
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var px := Vector3(sx * hx, sy * iy, sz * iz)
				var py := Vector3(sx * ix, sy * hy, sz * iz)
				var pz := Vector3(sx * ix, sy * iy, sz * hz)
				var wn: Vector3 = (n_basis * Vector3(sx, sy, sz).normalized()).normalized()
				_emit_tri(
					st,
					xf * px, xf * py, xf * pz,
					wn, wn, wn,
					Vector2(0.0, 0.0), Vector2(0.5, 1.0), Vector2(1.0, 0.0),
					vc_bot.lerp(vc_top, (px.y + hy) / size.y),
					vc_bot.lerp(vc_top, (py.y + hy) / size.y),
					vc_bot.lerp(vc_top, (pz.y + hy) / size.y),
					wn
				)


static func _add_tapered_frustum(
	st: SurfaceTool,
	center: Vector3,
	bot_size: Vector2,
	top_size: Vector2,
	height: float,
	xform: Transform3D,
	vc_top: Color,
	vc_bot: Color
) -> void:
	var hy: float = height * 0.5
	var bx: float = bot_size.x * 0.5
	var bz: float = bot_size.y * 0.5
	var tx: float = top_size.x * 0.5
	var tz: float = top_size.y * 0.5
	var xf := Transform3D(xform.basis, xform.origin + xform.basis * center)

	var b0 := xf * Vector3(-bx, -hy, -bz)
	var b1 := xf * Vector3(bx, -hy, -bz)
	var b2 := xf * Vector3(bx, -hy, bz)
	var b3 := xf * Vector3(-bx, -hy, bz)

	var t0 := xf * Vector3(-tx, hy, -tz)
	var t1 := xf * Vector3(tx, hy, -tz)
	var t2 := xf * Vector3(tx, hy, tz)
	var t3 := xf * Vector3(-tx, hy, tz)

	var w_center: Vector3 = xf.origin
	var n_basis: Basis = xf.basis.orthonormalized()

	_emit_quad_flat(st, b0, b1, b2, b3, (n_basis * Vector3.DOWN).normalized(), vc_bot, vc_bot, vc_bot, vc_bot)
	_emit_quad_flat(st, t0, t3, t2, t1, (n_basis * Vector3.UP).normalized(), vc_top, vc_top, vc_top, vc_top)

	var side_quads: Array = [
		[b0, b1, t1, t0],
		[b1, b2, t2, t1],
		[b2, b3, t3, t2],
		[b3, b0, t0, t3],
	]
	for sq_var: Variant in side_quads:
		var sq: Array = sq_var as Array
		var p0: Vector3 = sq[0] as Vector3
		var p1: Vector3 = sq[1] as Vector3
		var p2: Vector3 = sq[2] as Vector3
		var p3: Vector3 = sq[3] as Vector3
		var face_mid: Vector3 = (p0 + p1 + p2 + p3) * 0.25
		var raw_n: Vector3 = (p2 - p0).cross(p3 - p0)
		if raw_n.length_squared() <= 1e-12:
			continue
		var out_n: Vector3 = raw_n.normalized()
		if out_n.dot(face_mid - w_center) < 0.0:
			out_n = -out_n
		_emit_quad_flat(st, p0, p1, p2, p3, out_n, vc_bot, vc_bot, vc_top, vc_top)


static func _add_cylinder(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	r0: float,
	r1: float,
	segments: int,
	cap0: bool,
	cap1: bool,
	vc_start: Color,
	vc_end: Color
) -> void:
	var delta: Vector3 = p1 - p0
	var length: float = delta.length()
	if length <= 1e-5 or segments < 3:
		return
	var axis: Vector3 = delta / length
	var ref_up: Vector3 = Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var tangent: Vector3 = ref_up.cross(axis).normalized()
	var bitangent: Vector3 = axis.cross(tangent).normalized()

	for i: int in range(segments):
		var u0: float = float(i) / float(segments)
		var u1: float = float(i + 1) / float(segments)
		var a0: float = TAU * u0
		var a1: float = TAU * u1

		var rad0: Vector3 = tangent * cos(a0) + bitangent * sin(a0)
		var rad1: Vector3 = tangent * cos(a1) + bitangent * sin(a1)

		var n0: Vector3 = (rad0 * length - axis * (r1 - r0)).normalized()
		var n1: Vector3 = (rad1 * length - axis * (r1 - r0)).normalized()
		var n_mid: Vector3 = (n0 + n1).normalized()

		var v00: Vector3 = p0 + rad0 * r0
		var v01: Vector3 = p0 + rad1 * r0
		var v10: Vector3 = p1 + rad0 * r1
		var v11: Vector3 = p1 + rad1 * r1

		if r0 > 1e-5 and r1 > 1e-5:
			_emit_tri(
				st,
				v00, v10, v11,
				n0, n0, n1,
				Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0),
				vc_start, vc_end, vc_end,
				n_mid
			)
			_emit_tri(
				st,
				v00, v11, v01,
				n0, n1, n1,
				Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0),
				vc_start, vc_end, vc_start,
				n_mid
			)
		elif r0 > 1e-5:
			_emit_tri(
				st,
				v00, p1, v01,
				n0, n_mid, n1,
				Vector2(u0, 0.0), Vector2((u0 + u1) * 0.5, 1.0), Vector2(u1, 0.0),
				vc_start, vc_end, vc_start,
				n_mid
			)
		elif r1 > 1e-5:
			_emit_tri(
				st,
				p0, v10, v11,
				n_mid, n0, n1,
				Vector2((u0 + u1) * 0.5, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0),
				vc_start, vc_end, vc_end,
				n_mid
			)

		if cap0 and r0 > 1e-5:
			_emit_tri(
				st,
				p0, v00, v01,
				-axis, -axis, -axis,
				Vector2(0.5, 0.5), Vector2(0.5 + 0.5 * cos(a0), 0.5 + 0.5 * sin(a0)), Vector2(0.5 + 0.5 * cos(a1), 0.5 + 0.5 * sin(a1)),
				vc_start, vc_start, vc_start,
				-axis
			)
		if cap1 and r1 > 1e-5:
			_emit_tri(
				st,
				p1, v11, v10,
				axis, axis, axis,
				Vector2(0.5, 0.5), Vector2(0.5 + 0.5 * cos(a1), 0.5 + 0.5 * sin(a1)), Vector2(0.5 + 0.5 * cos(a0), 0.5 + 0.5 * sin(a0)),
				vc_end, vc_end, vc_end,
				axis
			)


static func _add_hollow_ring(
	st: SurfaceTool,
	center: Vector3,
	r_outer: float,
	r_inner: float,
	height: float,
	segments: int,
	xform: Transform3D,
	vc_outer: Color,
	vc_inner: Color
) -> void:
	if r_outer <= r_inner + 1e-4 or height <= 1e-4 or segments < 3:
		return
	var hy: float = height * 0.5
	var xf := Transform3D(xform.basis, xform.origin + xform.basis * center)
	var n_basis: Basis = xf.basis.orthonormalized()
	var up_n: Vector3 = (n_basis * Vector3.UP).normalized()
	var dn_n: Vector3 = -up_n

	for i: int in range(segments):
		var u0: float = float(i) / float(segments)
		var u1: float = float(i + 1) / float(segments)
		var a0: float = TAU * u0
		var a1: float = TAU * u1

		var r_dir0 := Vector3(cos(a0), 0.0, sin(a0))
		var r_dir1 := Vector3(cos(a1), 0.0, sin(a1))

		var ob0 := xf * Vector3(r_dir0.x * r_outer, -hy, r_dir0.z * r_outer)
		var ob1 := xf * Vector3(r_dir1.x * r_outer, -hy, r_dir1.z * r_outer)
		var ot0 := xf * Vector3(r_dir0.x * r_outer, hy, r_dir0.z * r_outer)
		var ot1 := xf * Vector3(r_dir1.x * r_outer, hy, r_dir1.z * r_outer)

		var ib0 := xf * Vector3(r_dir0.x * r_inner, -hy, r_dir0.z * r_inner)
		var ib1 := xf * Vector3(r_dir1.x * r_inner, -hy, r_dir1.z * r_inner)
		var it0 := xf * Vector3(r_dir0.x * r_inner, hy, r_dir0.z * r_inner)
		var it1 := xf * Vector3(r_dir1.x * r_inner, hy, r_dir1.z * r_inner)

		var on0: Vector3 = (n_basis * r_dir0).normalized()
		var on1: Vector3 = (n_basis * r_dir1).normalized()
		var on_mid: Vector3 = (on0 + on1).normalized()

		# Outer cylindrical wall
		_emit_tri(st, ob0, ot0, ot1, on0, on0, on1, Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0), vc_inner, vc_outer, vc_outer, on_mid)
		_emit_tri(st, ob0, ot1, ob1, on0, on1, on1, Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0), vc_inner, vc_outer, vc_inner, on_mid)

		# Inner bore wall (inward radial normals!)
		_emit_tri(st, ib0, it1, it0, -on0, -on1, -on0, Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0), vc_inner, vc_inner, vc_inner, -on_mid)
		_emit_tri(st, ib0, ib1, it1, -on0, -on1, -on1, Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), vc_inner, vc_inner, vc_inner, -on_mid)

		# Top annulus (+Y)
		_emit_quad_flat(st, it0, ot0, ot1, it1, up_n, vc_inner, vc_outer, vc_outer, vc_inner)
		# Bottom annulus (-Y)
		_emit_quad_flat(st, ob0, ib0, ib1, ob1, dn_n, vc_inner, vc_inner, vc_inner, vc_inner)


static func _add_ellipsoid(
	st: SurfaceTool,
	center: Vector3,
	radii: Vector3,
	rings: int,
	sectors: int,
	vc_top: Color,
	vc_bot: Color,
	phi_start: float,
	phi_end: float,
	xform: Transform3D
) -> void:
	if radii.x <= 1e-5 or radii.y <= 1e-5 or radii.z <= 1e-5:
		return
	var xf := Transform3D(xform.basis, xform.origin + xform.basis * center)
	var n_basis: Basis = xf.basis.orthonormalized()
	var inv_r2 := Vector3(1.0 / (radii.x * radii.x), 1.0 / (radii.y * radii.y), 1.0 / (radii.z * radii.z))

	for r: int in range(rings):
		var tr0: float = float(r) / float(rings)
		var tr1: float = float(r + 1) / float(rings)
		var phi0: float = lerpf(phi_start, phi_end, tr0)
		var phi1: float = lerpf(phi_start, phi_end, tr1)

		var sp0: float = sin(phi0)
		var cp0: float = cos(phi0)
		var sp1: float = sin(phi1)
		var cp1: float = cos(phi1)

		var c_row0: Color = vc_bot.lerp(vc_top, clampf(0.5 * (cp0 + 1.0), 0.0, 1.0))
		var c_row1: Color = vc_bot.lerp(vc_top, clampf(0.5 * (cp1 + 1.0), 0.0, 1.0))

		for s: int in range(sectors):
			var ts0: float = float(s) / float(sectors)
			var ts1: float = float(s + 1) / float(sectors)
			var th0: float = TAU * ts0
			var th1: float = TAU * ts1

			var lp00 := Vector3(sp0 * cos(th0) * radii.x, cp0 * radii.y, sp0 * sin(th0) * radii.z)
			var lp01 := Vector3(sp0 * cos(th1) * radii.x, cp0 * radii.y, sp0 * sin(th1) * radii.z)
			var lp10 := Vector3(sp1 * cos(th0) * radii.x, cp1 * radii.y, sp1 * sin(th0) * radii.z)
			var lp11 := Vector3(sp1 * cos(th1) * radii.x, cp1 * radii.y, sp1 * sin(th1) * radii.z)

			var n00: Vector3 = (n_basis * (lp00 * inv_r2)).normalized()
			var n01: Vector3 = (n_basis * (lp01 * inv_r2)).normalized()
			var n10: Vector3 = (n_basis * (lp10 * inv_r2)).normalized()
			var n11: Vector3 = (n_basis * (lp11 * inv_r2)).normalized()

			var v00: Vector3 = xf * lp00
			var v01: Vector3 = xf * lp01
			var v10: Vector3 = xf * lp10
			var v11: Vector3 = xf * lp11

			if sp0 < 1e-4:
				var exp_n: Vector3 = (n00 + n10 + n11).normalized()
				_emit_tri(
					st,
					v00, v11, v10,
					n00, n11, n10,
					Vector2((ts0 + ts1) * 0.5, tr0), Vector2(ts1, tr1), Vector2(ts0, tr1),
					c_row0, c_row1, c_row1,
					exp_n
				)
			elif sp1 < 1e-4:
				var exp_n: Vector3 = (n00 + n01 + n10).normalized()
				_emit_tri(
					st,
					v00, v01, v10,
					n00, n01, n10,
					Vector2(ts0, tr0), Vector2(ts1, tr0), Vector2((ts0 + ts1) * 0.5, tr1),
					c_row0, c_row0, c_row1,
					exp_n
				)
			else:
				var exp_n: Vector3 = (n00 + n01 + n10 + n11).normalized()
				_emit_tri(
					st,
					v00, v01, v11,
					n00, n01, n11,
					Vector2(ts0, tr0), Vector2(ts1, tr0), Vector2(ts1, tr1),
					c_row0, c_row0, c_row1,
					exp_n
				)
				_emit_tri(
					st,
					v00, v11, v10,
					n00, n11, n10,
					Vector2(ts0, tr0), Vector2(ts1, tr1), Vector2(ts0, tr1),
					c_row0, c_row1, c_row1,
					exp_n
				)


static func _add_open_cone(
	st: SurfaceTool,
	apex: Vector3,
	base_center: Vector3,
	r_apex: float,
	r_base: float,
	segments: int,
	vc_apex: Color,
	vc_base: Color
) -> void:
	_add_cylinder(st, apex, base_center, r_apex, r_base, segments, false, false, vc_apex, vc_base)


static func _add_grooved_wheel(
	st_tire: SurfaceTool,
	st_hub: SurfaceTool,
	st_gold: SurfaceTool,
	radius: float,
	width: float,
	segments: int = 16
) -> void:
	# Symmetric grooved wheel centered at (0, 0, 0) with axle along X.
	# Outer tread lugs at k * 45 deg sit flush at exact radial distance == radius,
	# guaranteeing exact min_y == -radius and max_y == +radius!
	var hw: float = width * 0.5
	var carcass_r: float = radius - 0.008

	_add_cylinder(
		st_tire,
		Vector3(-hw, 0.0, 0.0),
		Vector3(hw, 0.0, 0.0),
		carcass_r,
		carcass_r,
		segments,
		true,
		true,
		_vc(0.46, 0.80, 0.0, 0.25),
		_vc(0.56, 0.78, 0.0, 0.25)
	)
	# 8 raised rubber tread lugs around perimeter
	var lug_h: float = 0.014
	var lug_r_center: float = radius - lug_h * 0.5
	for i: int in range(8):
		var a: float = TAU * float(i) / 8.0
		var lug_rot := Basis(Vector3.RIGHT, a)
		var lug_pos: Vector3 = lug_rot * Vector3(0.0, lug_r_center, 0.0)
		_add_beveled_box(
			st_tire,
			Vector3.ZERO,
			Vector3(width * 0.92, lug_h, 0.032),
			0.002,
			Transform3D(lug_rot, lug_pos),
			_vc(0.62, 0.86, 0.0, 0.25),
			_vc(0.40, 0.90, 0.0, 0.25)
		)
	# Metallic rim barrel & dual-sided Old Gold hubcaps (symmetric for identical +X/-X wheel spin)
	_add_cylinder(
		st_hub,
		Vector3(-(hw + 0.003), 0.0, 0.0),
		Vector3(hw + 0.003, 0.0, 0.0),
		radius * 0.56,
		radius * 0.56,
		segments,
		true,
		true,
		_vc(0.72, 0.54, 0.36, 0.0),
		_vc(0.76, 0.52, 0.36, 0.0)
	)
	_add_cylinder(
		st_gold,
		Vector3(-(hw + 0.008), 0.0, 0.0),
		Vector3(hw + 0.008, 0.0, 0.0),
		radius * 0.30,
		radius * 0.30,
		12,
		true,
		true,
		_vc(0.84, 0.46, 0.68, 0.5),
		_vc(0.96, 0.36, 0.74, 0.5)
	)


# ==============================================================================
# 10. Combined AABB Computation Helpers (Works Unmounted Outside SceneTree)
# ==============================================================================

static func _accumulate_aabb(node: Node, local_xform: Transform3D, state: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var mesh_aabb: AABB = mi.mesh.get_aabb()
			if mesh_aabb.size.length_squared() > 0.0:
				var transformed: AABB = _transform_aabb(mesh_aabb, local_xform)
				if not (state["has_any"] as bool):
					state["aabb"] = transformed
					state["has_any"] = true
				else:
					state["aabb"] = (state["aabb"] as AABB).merge(transformed)
	for child: Node in node.get_children():
		var child_xform: Transform3D = local_xform
		if child is Node3D:
			child_xform = local_xform * (child as Node3D).transform
		_accumulate_aabb(child, child_xform, state)


static func _transform_aabb(aabb: AABB, xform: Transform3D) -> AABB:
	var min_pt: Vector3 = xform * aabb.get_endpoint(0)
	var max_pt: Vector3 = min_pt
	for i: int in range(1, 8):
		var pt: Vector3 = xform * aabb.get_endpoint(i)
		min_pt = min_pt.min(pt)
		max_pt = max_pt.max(pt)
	return AABB(min_pt, max_pt - min_pt)
