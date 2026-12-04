class_name StageVistaBuilder
extends RefCounted
## Stage Vista & Outdoor Landmark Builder for interior chamber rain windows,
## elevated Northwestern Ave skybridge dioramas, and safe dynamic mounting of
## procedural Purdue campus landmarks with strict non-shadow-casting lights.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")

const _PATH_BELL_TOWER: String = "res://procgen/BellTowerBuilder.gd"
const _PATH_FOUNTAIN: String = "res://procgen/EngineeringFountainBuilder.gd"
const _PATH_HOVDE: String = "res://procgen/HovdeHallBuilder.gd"
const _PATH_WALC: String = "res://procgen/WalcBuilder.gd"
const _PATH_LANDMARK_BUILDERS: String = "res://procgen/LandmarkBuilders.gd"
const _PATH_OSM_EXTRUDER: String = "res://world/osm/OsmBuildingExtruder.gd"
const _PATH_OSM_JSON: String = "res://world/osm/purdue_osm_1to1.json"


# ==============================================================================
# 1. Rain Window Vista (Framed Safety Glass + Collider + Purdue Storm Diorama)
# ==============================================================================

static func build_rain_window_vista(
	parent: Node3D,
	window_center: Vector3,
	window_size: Vector2,
	outward_normal: Vector3,
	landmark_theme: StringName = &"engineering_mall"
) -> Node3D:
	var vista_root: Node3D = Node3D.new()
	vista_root.name = "RainWindowVista"
	var safe_center: Vector3 = window_center if window_center.is_finite() else Vector3.ZERO
	vista_root.position = safe_center
	vista_root.basis = _build_outward_basis(outward_normal)
	vista_root.set_meta(&"landmark_theme", landmark_theme)

	var raw_w: float = window_size.x if is_finite(window_size.x) else 4.0
	var raw_h: float = window_size.y if is_finite(window_size.y) else 3.0
	var win_w: float = maxf(0.5, raw_w)
	var win_h: float = maxf(0.5, raw_h)

	_build_framed_safety_window(vista_root, win_w, win_h)
	_build_storm_window_diorama(vista_root, win_w, win_h, landmark_theme)

	if is_instance_valid(parent) and parent is Node:
		parent.add_child(vista_root)

	return vista_root


# ==============================================================================
# 2. Skybridge Exterior Vista (Northwestern Ave + BHEE & MSEE + Bell Tower)
# ==============================================================================

static func build_skybridge_exterior_vista(
	parent: Node3D,
	bridge_center: Vector3,
	bridge_length: float = 28.0
) -> Node3D:
	var vista_root: Node3D = Node3D.new()
	vista_root.name = "SkybridgeExteriorVista"
	var safe_center: Vector3 = bridge_center if bridge_center.is_finite() else Vector3.ZERO
	vista_root.position = safe_center

	var raw_len: float = bridge_length if is_finite(bridge_length) else 28.0
	var safe_len: float = maxf(12.0, raw_len)
	var half_len: float = safe_len * 0.5
	var street_y: float = -10.5
	vista_root.set_meta(&"bridge_length", safe_len)

	var mat_asphalt: StandardMaterial3D = _create_material(
		Color(0.055, 0.062, 0.076, 1.0),
		0.14,
		0.18
	)
	var mat_sidewalk: StandardMaterial3D = _create_material(
		Color(0.35, 0.36, 0.38, 1.0),
		0.28,
		0.05
	)
	var mat_amber_dash: StandardMaterial3D = _create_emissive_material(
		Color(0.94, 0.66, 0.14, 1.0),
		Color(0.90, 0.58, 0.10, 1.0),
		0.55,
		0.14,
		0.10
	)
	var mat_edge_line: StandardMaterial3D = _create_material(
		Color(0.68, 0.72, 0.76, 1.0),
		0.22,
		0.08
	)
	var mat_lamp_metal: StandardMaterial3D = _create_material(
		Color(0.13, 0.15, 0.18, 1.0),
		0.36,
		0.80
	)
	var mat_sodium_bulb: StandardMaterial3D = _create_emissive_material(
		Color(1.0, 0.76, 0.36, 1.0),
		Color(1.0, 0.66, 0.22, 1.0),
		3.2,
		0.18,
		0.05
	)
	var mat_brick: StandardMaterial3D = _create_material(
		Color(0.42, 0.17, 0.13, 1.0),
		0.78,
		0.02
	)
	var mat_brick_dark: StandardMaterial3D = _create_material(
		Color(0.31, 0.13, 0.10, 1.0),
		0.82,
		0.02
	)
	var mat_limestone: StandardMaterial3D = _create_material(
		Color(0.74, 0.71, 0.64, 1.0),
		0.62,
		0.03
	)
	var mat_win_warm: StandardMaterial3D = _create_emissive_material(
		Color(1.0, 0.80, 0.48, 1.0),
		Color(1.0, 0.74, 0.38, 1.0),
		2.35,
		0.18,
		0.05
	)
	var mat_win_lab: StandardMaterial3D = _create_emissive_material(
		Color(0.66, 0.86, 1.0, 1.0),
		Color(0.48, 0.76, 1.0, 1.0),
		1.85,
		0.18,
		0.05
	)

	# 1. Northwestern Ave wet asphalt corridor, concrete sidewalks, and wet amber markings
	var street_group: Node3D = Node3D.new()
	street_group.name = "NorthwesternAveCorridor"
	vista_root.add_child(street_group)

	var road_len: float = 168.0
	var road_w: float = clampf(safe_len - 8.0, 10.0, 18.0)
	_add_box_mesh(
		street_group,
		"NorthwesternAveAsphalt",
		Vector3(road_len, 0.24, road_w),
		Vector3(0.0, street_y - 0.12, 0.0),
		mat_asphalt
	)

	var sidewalk_w: float = 4.2
	var sidewalk_z: float = road_w * 0.5 + sidewalk_w * 0.5 + 0.03
	_add_box_mesh(
		street_group,
		"SidewalkNorth",
		Vector3(road_len, 0.30, sidewalk_w),
		Vector3(0.0, street_y - 0.01, -sidewalk_z),
		mat_sidewalk
	)
	_add_box_mesh(
		street_group,
		"SidewalkSouth",
		Vector3(road_len, 0.30, sidewalk_w),
		Vector3(0.0, street_y - 0.01, sidewalk_z),
		mat_sidewalk
	)

	# Wet edge stripes and amber center-line dashes (>= 0.05m thickness, 0.02m non-coplanar offset)
	var edge_z: float = road_w * 0.5 - 0.45
	_add_box_mesh(
		street_group,
		"LaneEdgeNorth",
		Vector3(road_len - 8.0, 0.05, 0.14),
		Vector3(0.0, street_y + 0.045, -edge_z),
		mat_edge_line
	)
	_add_box_mesh(
		street_group,
		"LaneEdgeSouth",
		Vector3(road_len - 8.0, 0.05, 0.14),
		Vector3(0.0, street_y + 0.045, edge_z),
		mat_edge_line
	)

	var dash_count: int = 25
	var dash_spacing: float = 6.0
	var dash_start_x: float = -float(dash_count - 1) * 0.5 * dash_spacing
	for i: int in range(dash_count):
		var dx: float = dash_start_x + float(i) * dash_spacing
		_add_box_mesh(
			street_group,
			"AmberCenterDash_%d" % i,
			Vector3(2.8, 0.05, 0.22),
			Vector3(dx, street_y + 0.045, 0.0),
			mat_amber_dash
		)

	# Warm sodium streetlamp posts (strictly shadow_enabled = false)
	var lamp_x_positions: Array[float] = [-48.0, -22.0, 22.0, 48.0]
	var lamp_z_offsets: Array[float] = [-(road_w * 0.5 + 0.90), road_w * 0.5 + 0.90]
	var lamp_idx: int = 0
	for lx: float in lamp_x_positions:
		for side_i: int in range(lamp_z_offsets.size()):
			var lz: float = lamp_z_offsets[side_i]
			var inward_sign: float = 1.0 if lz < 0.0 else -1.0
			var lamp_root: Node3D = Node3D.new()
			lamp_root.name = "SodiumStreetlamp_%d" % lamp_idx
			lamp_root.position = Vector3(lx, street_y + 0.16, lz)
			street_group.add_child(lamp_root)

			var pole_h: float = 6.0
			_add_box_mesh(
				lamp_root,
				"LampPole",
				Vector3(0.16, pole_h, 0.16),
				Vector3(0.0, pole_h * 0.5, 0.0),
				mat_lamp_metal
			)
			_add_box_mesh(
				lamp_root,
				"LampArm",
				Vector3(0.12, 0.12, 1.40),
				Vector3(0.0, pole_h + 0.08, inward_sign * 0.62),
				mat_lamp_metal
			)
			_add_box_mesh(
				lamp_root,
				"SodiumLuminaire",
				Vector3(0.42, 0.12, 0.28),
				Vector3(0.0, pole_h - 0.06, inward_sign * 1.16),
				mat_sodium_bulb
			)
			if absf(lx) < 30.0:
				_create_omni_light(
					lamp_root,
					"SodiumLampGlow",
					Vector3(0.0, pole_h - 0.30, inward_sign * 1.16),
					Color(1.0, 0.68, 0.28, 1.0),
					1.10,
					22.0
				)
			lamp_idx += 1

	# 2. Monumental BHEE & MSEE facades framing both ends of the skybridge
	var facade_offset: float = half_len + 6.0
	_build_skybridge_end_facade(
		vista_root,
		"MSEEFacade",
		-facade_offset,
		1.0,
		street_y,
		mat_brick,
		mat_limestone,
		mat_win_warm,
		mat_win_lab
	)
	_build_skybridge_end_facade(
		vista_root,
		"BHEEFacade",
		facade_offset,
		-1.0,
		street_y,
		mat_brick_dark,
		mat_limestone,
		mat_win_warm,
		mat_win_lab
	)

	# Distant street-wall campus wings lining Northwestern Ave
	_build_campus_wing_silhouette(
		vista_root,
		"AvenueWingWestNorth",
		Vector3(-46.0, street_y, -(facade_offset + 8.0)),
		Vector3(24.0, 18.0, 12.0),
		1.0,
		mat_brick_dark,
		mat_limestone,
		mat_win_warm,
		3
	)
	_build_campus_wing_silhouette(
		vista_root,
		"AvenueWingEastNorth",
		Vector3(46.0, street_y, -(facade_offset + 8.0)),
		Vector3(24.0, 16.5, 12.0),
		1.0,
		mat_brick,
		mat_limestone,
		mat_win_warm,
		3
	)

	# 3. Distant Purdue Bell Tower silhouette + crimson/gold Panopticon beacon on horizon
	_build_bell_tower_silhouette(
		vista_root,
		"HorizonBellTower",
		Vector3(-68.0, street_y, -16.0),
		1.15
	)

	if is_instance_valid(parent) and parent is Node:
		parent.add_child(vista_root)

	return vista_root


# ==============================================================================
# 3. Safe Outdoor Landmark Mounter (Dynamic Loader + Stand-In + Shadow Scrubber)
# ==============================================================================

static func mount_outdoor_landmark(
	parent: Node3D,
	landmark_id: StringName,
	local_pos: Vector3 = Vector3.ZERO
) -> Node3D:
	var safe_pos: Vector3 = local_pos if local_pos.is_finite() else Vector3.ZERO
	var spec: Dictionary = _resolve_landmark_spec(landmark_id)
	var script_path: String = String(spec.get("script_path", ""))
	var methods_raw: Variant = spec.get("methods", [])
	var candidate_methods: Array[StringName] = []
	if methods_raw is Array:
		for item: Variant in (methods_raw as Array):
			candidate_methods.append(StringName(str(item)))

	var landmark_node: Node3D = null
	if not script_path.is_empty() and ResourceLoader.exists(script_path):
		var loaded_res: Resource = ResourceLoader.load(script_path)
		if is_instance_valid(loaded_res) and loaded_res is Script:
			landmark_node = _invoke_landmark_script(loaded_res as Script, candidate_methods, safe_pos)

	if not (is_instance_valid(landmark_node) and landmark_node is Node3D):
		landmark_node = _build_procedural_landmark_standin(landmark_id)

	# CRITICAL: Override canonical campus world coords set internally by builders
	landmark_node.position = safe_pos
	landmark_node.set_meta(&"mounted_landmark_id", landmark_id)

	# Force shadow_enabled = false on EVERY OmniLight3D, SpotLight3D, and DirectionalLight3D
	_disable_descendant_light_shadows(landmark_node)

	if is_instance_valid(parent) and parent is Node:
		if landmark_node.get_parent() == null:
			parent.add_child(landmark_node)

	return landmark_node


# ==============================================================================
# Internal Helpers: Window Frame, Glass Collider & Storm Diorama
# ==============================================================================

static func _build_outward_basis(outward_normal: Vector3) -> Basis:
	var horiz: Vector3 = Vector3.FORWARD
	if outward_normal.is_finite():
		var proj: Vector3 = Vector3(outward_normal.x, 0.0, outward_normal.z)
		if proj.length_squared() >= 0.000001:
			horiz = proj.normalized()
	var z_axis: Vector3 = -horiz
	var y_axis: Vector3 = Vector3.UP
	var x_raw: Vector3 = y_axis.cross(z_axis)
	var x_axis: Vector3 = x_raw.normalized() if x_raw.length_squared() >= 0.000001 else Vector3.RIGHT
	return Basis(x_axis, y_axis, z_axis).orthonormalized()


static func _build_framed_safety_window(vista_root: Node3D, win_w: float, win_h: float) -> void:
	var frame_group: Node3D = Node3D.new()
	frame_group.name = "WindowFrameAssembly"
	vista_root.add_child(frame_group)

	var mat_dark_steel: StandardMaterial3D = _create_material(
		Color(0.14, 0.16, 0.19, 1.0),
		0.32,
		0.84
	)
	var mat_old_gold: StandardMaterial3D = _create_material(
		Color(0.81, 0.72, 0.53, 1.0),
		0.28,
		0.78
	)
	var mat_safety_glass: StandardMaterial3D = _create_material(
		Color(0.18, 0.27, 0.35, 0.26),
		0.08,
		0.15
	)
	mat_safety_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_safety_glass.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mat_rain_streak: StandardMaterial3D = _create_emissive_material(
		Color(0.58, 0.74, 0.88, 0.20),
		Color(0.30, 0.45, 0.60, 1.0),
		0.22,
		0.05,
		0.10
	)
	mat_rain_streak.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var border_t: float = 0.12
	var frame_d: float = 0.18

	# Perimeter dark-steel mullions
	_add_box_mesh(
		frame_group,
		"FrameHeader",
		Vector3(win_w + border_t * 2.0, border_t, frame_d),
		Vector3(0.0, win_h * 0.5 + border_t * 0.5, 0.0),
		mat_dark_steel
	)
	_add_box_mesh(
		frame_group,
		"FrameSill",
		Vector3(win_w + border_t * 2.0 + 0.08, border_t, frame_d + 0.06),
		Vector3(0.0, -win_h * 0.5 - border_t * 0.5, 0.02),
		mat_dark_steel
	)
	_add_box_mesh(
		frame_group,
		"FrameJambLeft",
		Vector3(border_t, win_h, frame_d),
		Vector3(-win_w * 0.5 - border_t * 0.5, 0.0, 0.0),
		mat_dark_steel
	)
	_add_box_mesh(
		frame_group,
		"FrameJambRight",
		Vector3(border_t, win_h, frame_d),
		Vector3(win_w * 0.5 + border_t * 0.5, 0.0, 0.0),
		mat_dark_steel
	)

	# Purdue Old Gold architectural accent reveals (>= 0.05m dims, >= 0.02m non-coplanar offsets)
	_add_box_mesh(
		frame_group,
		"HeaderGoldTrim",
		Vector3(win_w + border_t * 1.5, 0.05, 0.05),
		Vector3(0.0, win_h * 0.5 + border_t * 0.5, frame_d * 0.5 + 0.045),
		mat_old_gold
	)
	_add_box_mesh(
		frame_group,
		"SillGoldTrim",
		Vector3(win_w + border_t * 1.7, 0.05, 0.05),
		Vector3(0.0, -win_h * 0.5 - border_t * 0.4, (frame_d + 0.06) * 0.5 + 0.065),
		mat_old_gold
	)

	# Vertical mullions for wide windows (window_size.x >= 4.0)
	var mullion_xs: Array[float] = []
	if win_w >= 4.0:
		var mullion_count: int = maxi(1, int(round(win_w / 2.2)) - 1)
		for i: int in range(mullion_count):
			var mx: float = -win_w * 0.5 + win_w * float(i + 1) / float(mullion_count + 1)
			mullion_xs.append(mx)
			_add_box_mesh(
				frame_group,
				"VerticalMullion_%d" % i,
				Vector3(0.08, maxf(0.4, win_h - 0.04), 0.14),
				Vector3(mx, 0.0, 0.0),
				mat_dark_steel
			)
			_add_box_mesh(
				frame_group,
				"VerticalMullionGold_%d" % i,
				Vector3(0.05, maxf(0.36, win_h - 0.08), 0.05),
				Vector3(mx, 0.0, 0.115),
				mat_old_gold
			)

	# Translucent wet-slate safety-glass pane (SHADOW_CASTING_SETTING_OFF)
	_add_box_mesh(
		frame_group,
		"SafetyGlassPane",
		Vector3(maxf(0.4, win_w - 0.04), maxf(0.4, win_h - 0.04), 0.05),
		Vector3.ZERO,
		mat_safety_glass
	)

	# Subtle vertical rain-streak trim accents on exterior glass face
	var streak_count: int = clampi(int(round(win_w * 1.8)), 4, 10)
	for s_idx: int in range(streak_count):
		var frac: float = (float(s_idx) + 0.5) / float(streak_count)
		var sx: float = lerpf(-win_w * 0.44, win_w * 0.44, frac)
		var near_mullion: bool = false
		for mx_check: float in mullion_xs:
			if absf(sx - mx_check) < 0.09:
				near_mullion = true
				break
		if near_mullion:
			sx += 0.12
		var len_ratio: float = 0.36 + 0.28 * float((s_idx * 3 + 1) % 4) / 3.0
		var streak_h: float = maxf(0.24, win_h * len_ratio)
		var y_bias: float = (float((s_idx * 5) % 5) - 2.0) * 0.08 * win_h
		var sy: float = clampf(y_bias, -win_h * 0.44 + streak_h * 0.5, win_h * 0.44 - streak_h * 0.5)
		_add_box_mesh(
			frame_group,
			"RainStreak_%d" % s_idx,
			Vector3(0.05, streak_h, 0.05),
			Vector3(sx, sy, -0.075),
			mat_rain_streak
		)

	# StaticBody3D WORLD_STATIC safety collider so player cannot fall through window
	var glass_body: StaticBody3D = StaticBody3D.new()
	glass_body.name = "SafetyGlassBody"
	PhysicsLayersScript.configure_static(glass_body)

	var col_shape: CollisionShape3D = CollisionShape3D.new()
	col_shape.name = "SafetyGlassCollision"
	var box_shape: BoxShape3D = BoxShape3D.new()
	box_shape.size = Vector3(win_w, win_h, 0.16)
	col_shape.shape = box_shape
	glass_body.add_child(col_shape)
	vista_root.add_child(glass_body)


static func _build_storm_window_diorama(
	vista_root: Node3D,
	_win_w: float,
	win_h: float,
	landmark_theme: StringName
) -> void:
	var diorama_root: Node3D = Node3D.new()
	diorama_root.name = "ExteriorStormDiorama"
	vista_root.add_child(diorama_root)

	var ground_y: float = -win_h * 0.5 - 2.4

	# Wet-ground reflection plane (roughness = 0.14 dark wet slate asphalt, z <= -3.0 < -1.5m)
	var mat_wet_ground: StandardMaterial3D = _create_material(
		Color(0.052, 0.062, 0.078, 1.0),
		0.14,
		0.20
	)
	var mat_walkway: StandardMaterial3D = _create_material(
		Color(0.32, 0.34, 0.37, 1.0),
		0.22,
		0.06
	)
	var mat_brick: StandardMaterial3D = _create_material(
		Color(0.42, 0.17, 0.13, 1.0),
		0.78,
		0.02
	)
	var mat_brick_weathered: StandardMaterial3D = _create_material(
		Color(0.32, 0.13, 0.11, 1.0),
		0.82,
		0.02
	)
	var mat_limestone: StandardMaterial3D = _create_material(
		Color(0.74, 0.71, 0.64, 1.0),
		0.62,
		0.03
	)
	var mat_study_win: StandardMaterial3D = _create_emissive_material(
		Color(1.0, 0.78, 0.46, 1.0),
		Color(1.0, 0.72, 0.36, 1.0),
		2.35,
		0.18,
		0.05
	)
	var mat_cryo_accent: StandardMaterial3D = _create_emissive_material(
		Color(0.56, 0.88, 1.0, 1.0),
		Color(0.38, 0.80, 1.0, 1.0),
		2.10,
		0.15,
		0.08
	)

	_add_box_mesh(
		diorama_root,
		"WetGroundReflectionPlane",
		Vector3(92.0, 0.24, 78.0),
		Vector3(0.0, ground_y - 0.12, -42.0),
		mat_wet_ground
	)
	_add_box_mesh(
		diorama_root,
		"MallLimestonePromenade",
		Vector3(10.0, 0.08, 64.0),
		Vector3(1.8, ground_y + 0.06, -38.0),
		mat_walkway
	)

	var theme_key: String = String(landmark_theme).strip_edges().to_lower()
	match theme_key:
		"engineering_mall":
			_build_campus_wing_silhouette(
				diorama_root,
				"MSEENorthWing",
				Vector3(-16.5, ground_y, -24.0),
				Vector3(16.0, 15.5, 11.0),
				1.0,
				mat_brick,
				mat_limestone,
				mat_study_win,
				3
			)
			_build_campus_wing_silhouette(
				diorama_root,
				"ArmstrongHallWing",
				Vector3(17.5, ground_y, -26.0),
				Vector3(18.0, 17.5, 11.0),
				1.0,
				mat_brick_weathered,
				mat_limestone,
				mat_study_win,
				4
			)
			_build_fountain_silhouette(
				diorama_root,
				"MallFountainSilhouette",
				Vector3(-3.2, ground_y, -21.0),
				mat_limestone,
				mat_cryo_accent
			)
		"hovde_plaza":
			_build_campus_wing_silhouette(
				diorama_root,
				"HovdeGeorgianWing",
				Vector3(-15.5, ground_y, -25.0),
				Vector3(18.0, 16.5, 11.0),
				1.0,
				mat_brick,
				mat_limestone,
				mat_study_win,
				3
			)
			_build_portico_columns(
				diorama_root,
				"HovdeIonicPortico",
				Vector3(-15.5, ground_y, -18.2),
				4,
				8.4,
				9.2,
				mat_limestone
			)
			_add_box_mesh(
				diorama_root,
				"HovdeRoofCupola",
				Vector3(3.2, 3.8, 3.2),
				Vector3(-15.5, ground_y + 19.3, -25.0),
				mat_limestone
			)
			_build_campus_wing_silhouette(
				diorama_root,
				"SchlemanAdminWing",
				Vector3(17.0, ground_y, -28.0),
				Vector3(16.5, 15.8, 11.0),
				1.0,
				mat_brick_weathered,
				mat_limestone,
				mat_study_win,
				3
			)
		"memorial_mall":
			_build_campus_wing_silhouette(
				diorama_root,
				"StewartCenterWing",
				Vector3(-17.0, ground_y, -25.0),
				Vector3(17.5, 15.0, 11.0),
				1.0,
				mat_brick,
				mat_limestone,
				mat_study_win,
				3
			)
			_build_campus_wing_silhouette(
				diorama_root,
				"MemorialUnionWing",
				Vector3(16.5, ground_y, -27.0),
				Vector3(18.0, 16.5, 11.5),
				1.0,
				mat_brick_weathered,
				mat_limestone,
				mat_study_win,
				3
			)
			_add_box_mesh(
				diorama_root,
				"MemorialUnionTower",
				Vector3(4.4, 6.2, 4.4),
				Vector3(12.5, ground_y + 20.4, -27.0),
				mat_brick
			)
		"walc_promenade":
			_build_campus_wing_silhouette(
				diorama_root,
				"WalcReadingPavilion",
				Vector3(15.5, ground_y, -24.0),
				Vector3(18.0, 18.0, 12.0),
				1.0,
				mat_brick,
				mat_limestone,
				mat_study_win,
				4
			)
			_build_portico_columns(
				diorama_root,
				"WalcCorinthianPortico",
				Vector3(15.5, ground_y, -16.8),
				6,
				12.5,
				11.0,
				mat_limestone
			)
			_build_campus_wing_silhouette(
				diorama_root,
				"PotterEngineeringWing",
				Vector3(-16.5, ground_y, -27.0),
				Vector3(16.0, 15.0, 11.0),
				1.0,
				mat_brick_weathered,
				mat_limestone,
				mat_study_win,
				3
			)
		"lawson_quad":
			_build_campus_wing_silhouette(
				diorama_root,
				"LawsonCSWing",
				Vector3(-15.5, ground_y, -23.0),
				Vector3(17.0, 14.8, 10.5),
				1.0,
				mat_brick,
				mat_limestone,
				mat_study_win,
				3
			)
			_add_box_mesh(
				diorama_root,
				"LawsonLabAtriumBand",
				Vector3(11.0, 1.2, 0.14),
				Vector3(-15.5, ground_y + 13.0, -17.65),
				mat_cryo_accent
			)
			_build_campus_wing_silhouette(
				diorama_root,
				"HaasHallWing",
				Vector3(16.0, ground_y, -28.0),
				Vector3(15.5, 16.5, 11.0),
				1.0,
				mat_brick_weathered,
				mat_limestone,
				mat_study_win,
				3
			)
		_:
			_build_campus_wing_silhouette(
				diorama_root,
				"CampusQuadWingWest",
				Vector3(-16.0, ground_y, -25.0),
				Vector3(16.5, 15.5, 11.0),
				1.0,
				mat_brick,
				mat_limestone,
				mat_study_win,
				3
			)
			_build_campus_wing_silhouette(
				diorama_root,
				"CampusQuadWingEast",
				Vector3(16.5, ground_y, -27.0),
				Vector3(17.0, 16.5, 11.0),
				1.0,
				mat_brick_weathered,
				mat_limestone,
				mat_study_win,
				3
			)

	# Distant Purdue Bell Tower Neo-Gothic brick shaft + limestone clock tier + Panopticon beacon
	_build_bell_tower_silhouette(
		diorama_root,
		"DistantBellTower",
		Vector3(2.4, ground_y, -54.0),
		1.0
	)


# ==============================================================================
# Internal Helpers: Purdue Architectural Silhouettes
# ==============================================================================

static func _build_campus_wing_silhouette(
	parent: Node3D,
	wing_name: String,
	base_pos: Vector3,
	dims: Vector3,
	front_z_sign: float,
	mat_brick: StandardMaterial3D,
	mat_limestone: StandardMaterial3D,
	mat_window: StandardMaterial3D,
	floor_rows: int
) -> Node3D:
	var wing: Node3D = Node3D.new()
	wing.name = wing_name
	wing.position = base_pos
	parent.add_child(wing)

	var w: float = maxf(4.0, dims.x)
	var h: float = maxf(6.0, dims.y)
	var d: float = maxf(4.0, dims.z)
	var f_sign: float = 1.0 if front_z_sign >= 0.0 else -1.0

	var plinth_h: float = 1.15
	var brick_bot_y: float = plinth_h + 0.02
	var brick_h: float = maxf(3.0, h - brick_bot_y)

	_add_box_mesh(
		wing,
		"LimestoneWatertable",
		Vector3(w + 0.32, plinth_h, d + 0.32),
		Vector3(0.0, plinth_h * 0.5, 0.0),
		mat_limestone
	)
	_add_box_mesh(
		wing,
		"BrickMass",
		Vector3(w, brick_h, d),
		Vector3(0.0, brick_bot_y + brick_h * 0.5, 0.0),
		mat_brick
	)
	_add_box_mesh(
		wing,
		"LimestoneBeltcourse",
		Vector3(w + 0.28, 0.36, d + 0.28),
		Vector3(0.0, h * 0.44, 0.0),
		mat_limestone
	)
	_add_box_mesh(
		wing,
		"LimestoneCornice",
		Vector3(w + 0.48, 0.72, d + 0.48),
		Vector3(0.0, h + 0.38, 0.0),
		mat_limestone
	)

	var safe_rows: int = clampi(floor_rows, 1, 6)
	var band_w: float = maxf(2.0, w - 2.6)
	var win_z: float = f_sign * (d * 0.5 + 0.08)
	for r: int in range(safe_rows):
		var frac_y: float = (float(r) + 0.85) / (float(safe_rows) + 0.8)
		var wy: float = clampf(frac_y * h, 2.3, h - 1.3)
		if absf(wy - h * 0.44) < 0.65:
			wy += 0.72
		_add_box_mesh(
			wing,
			"StudyWindowBand_%d" % r,
			Vector3(band_w, 0.92, 0.10),
			Vector3(0.0, wy, win_z),
			mat_window
		)

	return wing


static func _build_portico_columns(
	parent: Node3D,
	portico_name: String,
	base_pos: Vector3,
	col_count: int,
	span_w: float,
	col_h: float,
	mat_limestone: StandardMaterial3D
) -> void:
	var portico: Node3D = Node3D.new()
	portico.name = portico_name
	portico.position = base_pos
	parent.add_child(portico)

	var count: int = maxi(2, col_count)
	for i: int in range(count):
		var t: float = float(i) / float(count - 1)
		var cx: float = lerpf(-span_w * 0.5, span_w * 0.5, t)
		_add_cylinder_mesh(
			portico,
			"Column_%d" % i,
			0.38,
			0.44,
			col_h,
			Vector3(cx, col_h * 0.5, 0.0),
			mat_limestone
		)

	_add_box_mesh(
		portico,
		"PorticoEntablature",
		Vector3(span_w + 1.4, 1.1, 1.4),
		Vector3(0.0, col_h + 0.57, 0.0),
		mat_limestone
	)


static func _build_fountain_silhouette(
	parent: Node3D,
	node_name: String,
	base_pos: Vector3,
	mat_limestone: StandardMaterial3D,
	mat_cryo: StandardMaterial3D
) -> void:
	var ftn: Node3D = Node3D.new()
	ftn.name = node_name
	ftn.position = base_pos
	parent.add_child(ftn)

	_add_cylinder_mesh(
		ftn,
		"BasinTerrace",
		5.2,
		5.8,
		0.55,
		Vector3(0.0, 0.275, 0.0),
		mat_limestone
	)
	_add_cylinder_mesh(
		ftn,
		"CryoPoolSurface",
		4.1,
		4.1,
		0.14,
		Vector3(0.0, 0.64, 0.0),
		mat_cryo
	)
	var pier_offsets: Array[Vector3] = [
		Vector3(-1.1, 4.35, -1.1),
		Vector3(1.1, 4.35, -1.1),
		Vector3(-1.1, 4.35, 1.1),
		Vector3(1.1, 4.35, 1.1),
	]
	for i: int in range(pier_offsets.size()):
		_add_box_mesh(
			ftn,
			"SculptureArchPier_%d" % i,
			Vector3(0.68, 7.2, 0.68),
			pier_offsets[i],
			mat_limestone
		)
	_add_box_mesh(
		ftn,
		"SculptureCrownRing",
		Vector3(3.1, 0.95, 3.1),
		Vector3(0.0, 8.45, 0.0),
		mat_limestone
	)


static func _build_bell_tower_silhouette(
	parent: Node3D,
	node_name: String,
	base_pos: Vector3,
	scale_factor: float = 1.0
) -> Node3D:
	var s: float = maxf(0.5, scale_factor)
	var tower: Node3D = Node3D.new()
	tower.name = node_name
	tower.position = base_pos
	parent.add_child(tower)

	var mat_brick: StandardMaterial3D = _create_material(
		Color(0.43, 0.17, 0.13, 1.0),
		0.76,
		0.02
	)
	var mat_limestone: StandardMaterial3D = _create_material(
		Color(0.76, 0.73, 0.66, 1.0),
		0.58,
		0.03
	)
	var mat_clock_gold: StandardMaterial3D = _create_emissive_material(
		Color(1.0, 0.84, 0.44, 1.0),
		Color(1.0, 0.78, 0.30, 1.0),
		2.6,
		0.20,
		0.30
	)
	var mat_beacon_crimson: StandardMaterial3D = _create_emissive_material(
		Color(1.0, 0.24, 0.26, 1.0),
		Color(1.0, 0.14, 0.18, 1.0),
		4.4,
		0.12,
		0.10
	)
	var mat_beacon_gold: StandardMaterial3D = _create_emissive_material(
		Color(1.0, 0.82, 0.28, 1.0),
		Color(1.0, 0.74, 0.18, 1.0),
		3.4,
		0.18,
		0.65
	)

	var plinth_h: float = 2.4 * s
	var shaft_bot_y: float = plinth_h + 0.02
	var shaft_h: float = 26.0 * s
	var shaft_w: float = 3.8 * s
	var clock_h: float = 4.8 * s
	var clock_w: float = 4.2 * s

	_add_box_mesh(
		tower,
		"LimestonePlinth",
		Vector3(shaft_w + 1.0 * s, plinth_h, shaft_w + 1.0 * s),
		Vector3(0.0, plinth_h * 0.5, 0.0),
		mat_limestone
	)
	_add_box_mesh(
		tower,
		"NeoGothicBrickShaft",
		Vector3(shaft_w, shaft_h, shaft_w),
		Vector3(0.0, shaft_bot_y + shaft_h * 0.5, 0.0),
		mat_brick
	)

	var buttress_h: float = shaft_h * 0.82
	var b_off: float = shaft_w * 0.5 + 0.36 * s
	var corners: Array[Vector2] = [
		Vector2(-b_off, -b_off),
		Vector2(b_off, -b_off),
		Vector2(-b_off, b_off),
		Vector2(b_off, b_off),
	]
	for i: int in range(corners.size()):
		var c2: Vector2 = corners[i]
		_add_box_mesh(
			tower,
			"CornerButtress_%d" % i,
			Vector3(0.64 * s, buttress_h, 0.64 * s),
			Vector3(c2.x, shaft_bot_y + 0.02 + buttress_h * 0.5, c2.y),
			mat_brick
		)

	var clock_base_y: float = shaft_bot_y + shaft_h + 0.02
	_add_box_mesh(
		tower,
		"LimestoneClockTier",
		Vector3(clock_w, clock_h, clock_w),
		Vector3(0.0, clock_base_y + clock_h * 0.5, 0.0),
		mat_limestone
	)

	var face_size: float = 1.75 * s
	var face_y: float = clock_base_y + clock_h * 0.52
	var face_out: float = clock_w * 0.5 + 0.08 * s
	_add_box_mesh(
		tower,
		"ClockFaceNorth",
		Vector3(face_size, face_size, 0.10 * s),
		Vector3(0.0, face_y, -face_out),
		mat_clock_gold
	)
	_add_box_mesh(
		tower,
		"ClockFaceSouth",
		Vector3(face_size, face_size, 0.10 * s),
		Vector3(0.0, face_y, face_out),
		mat_clock_gold
	)
	_add_box_mesh(
		tower,
		"ClockFaceEast",
		Vector3(0.10 * s, face_size, face_size),
		Vector3(face_out, face_y, 0.0),
		mat_clock_gold
	)
	_add_box_mesh(
		tower,
		"ClockFaceWest",
		Vector3(0.10 * s, face_size, face_size),
		Vector3(-face_out, face_y, 0.0),
		mat_clock_gold
	)

	var spire_base_y: float = clock_base_y + clock_h + 0.02
	var spire_h: float = 5.4 * s
	_add_cylinder_mesh(
		tower,
		"LimestoneSpireCrown",
		0.45 * s,
		2.1 * s,
		spire_h,
		Vector3(0.0, spire_base_y + spire_h * 0.5, 0.0),
		mat_limestone
	)

	var beacon_y: float = spire_base_y + spire_h + 1.35 * s
	_add_box_mesh(
		tower,
		"PanopticonGoldContainmentRing",
		Vector3(2.1 * s, 0.34 * s, 2.1 * s),
		Vector3(0.0, beacon_y, 0.0),
		mat_beacon_gold
	)
	_add_cylinder_mesh(
		tower,
		"PanopticonSpireBeacon",
		0.72 * s,
		0.72 * s,
		1.45 * s,
		Vector3(0.0, beacon_y, 0.0),
		mat_beacon_crimson
	)
	_create_omni_light(
		tower,
		"PanopticonBeaconGlow",
		Vector3(0.0, beacon_y, 0.0),
		Color(1.0, 0.26, 0.20, 1.0),
		0.95,
		26.0 * s
	)

	return tower


static func _build_skybridge_end_facade(
	parent: Node3D,
	facade_name: String,
	center_z: float,
	inward_z_sign: float,
	street_y: float,
	mat_brick: StandardMaterial3D,
	mat_limestone: StandardMaterial3D,
	mat_win_warm: StandardMaterial3D,
	mat_win_lab: StandardMaterial3D
) -> void:
	var facade: Node3D = Node3D.new()
	facade.name = facade_name
	facade.position = Vector3(0.0, 0.0, center_z)
	parent.add_child(facade)

	# Keep inner face 0.30m clear of +-half_len so chamber end bulkheads never Z-fight
	var depth: float = 11.4
	var plinth_h: float = 1.35
	var brick_bot_y: float = street_y + plinth_h + 0.02
	var top_y: float = 14.5
	var brick_h: float = top_y - brick_bot_y
	var brick_mid_y: float = (brick_bot_y + top_y) * 0.5
	var portal_half_w: float = 3.4
	var portal_bot_y: float = -0.6
	var portal_top_y: float = 4.4
	var wing_w: float = 19.6
	var wing_cx: float = portal_half_w + 0.02 + wing_w * 0.5

	# Left & Right monumental brick masses (ZERO colliders so doors/interior never blocked)
	_add_box_mesh(
		facade,
		"WestWingBrick",
		Vector3(wing_w, brick_h, depth),
		Vector3(-wing_cx, brick_mid_y, 0.0),
		mat_brick
	)
	_add_box_mesh(
		facade,
		"EastWingBrick",
		Vector3(wing_w, brick_h, depth),
		Vector3(wing_cx, brick_mid_y, 0.0),
		mat_brick
	)

	# Lower spandrel beneath skybridge & upper spandrel above skybridge
	var lower_h: float = portal_bot_y - brick_bot_y
	_add_box_mesh(
		facade,
		"LowerPortalSpandrel",
		Vector3(portal_half_w * 2.0, lower_h, depth),
		Vector3(0.0, brick_bot_y + lower_h * 0.5, 0.0),
		mat_brick
	)
	var upper_h: float = top_y - portal_top_y
	_add_box_mesh(
		facade,
		"UpperPortalSpandrel",
		Vector3(portal_half_w * 2.0, upper_h, depth),
		Vector3(0.0, portal_top_y + upper_h * 0.5, 0.0),
		mat_brick
	)

	# Indiana-limestone watertable, cornice, and skybridge portal collar
	var full_w: float = portal_half_w * 2.0 + wing_w * 2.0 + 0.04
	_add_box_mesh(
		facade,
		"LimestoneBasePlinth",
		Vector3(full_w + 0.40, plinth_h, depth + 0.30),
		Vector3(0.0, street_y + plinth_h * 0.5, 0.0),
		mat_limestone
	)
	_add_box_mesh(
		facade,
		"LimestoneRoofCornice",
		Vector3(full_w + 0.60, 0.85, depth + 0.50),
		Vector3(0.0, top_y + 0.445, 0.0),
		mat_limestone
	)

	var face_z: float = inward_z_sign * (depth * 0.5 + 0.08)
	var collar_z: float = inward_z_sign * (depth * 0.5 + 0.22)
	_add_box_mesh(
		facade,
		"PortalLimestoneLintel",
		Vector3(portal_half_w * 2.0 + 1.2, 0.65, 0.36),
		Vector3(0.0, portal_top_y + 0.35, collar_z),
		mat_limestone
	)
	_add_box_mesh(
		facade,
		"PortalLimestoneSill",
		Vector3(portal_half_w * 2.0 + 1.2, 0.55, 0.36),
		Vector3(0.0, portal_bot_y - 0.30, collar_z),
		mat_limestone
	)

	# Lit laboratory window grids across West & East wings (5 stories x 3 bays per wing)
	var row_ys: Array[float] = [-6.8, -2.4, 2.2, 7.0, 11.2]
	var col_offsets: Array[float] = [-5.8, 0.0, 5.8]
	for r_idx: int in range(row_ys.size()):
		var wy: float = row_ys[r_idx]
		for c_idx: int in range(col_offsets.size()):
			var use_lab: bool = ((r_idx + c_idx) % 3 == 1)
			var win_mat: StandardMaterial3D = mat_win_lab if use_lab else mat_win_warm
			var wx_west: float = -wing_cx + col_offsets[c_idx]
			var wx_east: float = wing_cx + col_offsets[c_idx]
			_add_box_mesh(
				facade,
				"LabWindowW_%d_%d" % [r_idx, c_idx],
				Vector3(3.6, 1.55, 0.10),
				Vector3(wx_west, wy, face_z),
				win_mat
			)
			_add_box_mesh(
				facade,
				"LabWindowE_%d_%d" % [r_idx, c_idx],
				Vector3(3.6, 1.55, 0.10),
				Vector3(wx_east, wy, face_z),
				win_mat
			)


# ==============================================================================
# Internal Helpers: Landmark Resolution, Safe Invocation & Stand-In Fallback
# ==============================================================================

static func _resolve_landmark_spec(landmark_id: StringName) -> Dictionary:
	var raw: String = String(landmark_id).strip_edges()
	var norm: String = raw.to_lower()

	if norm.begins_with("res://"):
		return {
			"script_path": raw,
			"methods": [
				&"build",
				&"build_bell_tower",
				&"build_fountain",
				&"build_engineering_fountain",
				&"build_hovde_hall",
				&"build_walc",
				&"extrude_campus",
				&"build_buildings",
			],
		}

	match norm:
		"bell_tower", "landmark_bell_tower", "purdue_bell_tower", "tower":
			return {
				"script_path": _PATH_BELL_TOWER,
				"methods": [&"build", &"build_bell_tower"],
			}
		"engineering_fountain", "fountain", "landmark_engineering_fountain", "cryo_fountain":
			return {
				"script_path": _PATH_FOUNTAIN,
				"methods": [&"build", &"build_engineering_fountain", &"build_fountain"],
			}
		"hovde", "hovde_hall", "landmark_hovde_hall", "hovde_admin":
			return {
				"script_path": _PATH_HOVDE,
				"methods": [&"build", &"build_hovde_hall", &"build_hovde"],
			}
		"walc", "landmark_walc", "wilmeth":
			return {
				"script_path": _PATH_WALC,
				"methods": [&"build", &"build_walc"],
			}
		"osm", "osm_buildings", "osm_campus", "campus_context", "campus_osm", "purdue_osm":
			return {
				"script_path": _PATH_OSM_EXTRUDER,
				"methods": [
					&"build",
					&"extrude_campus",
					&"build_buildings",
					&"extrude_buildings",
					&"build_osm_buildings",
				],
			}
		"lawson", "lawson_cs":
			return {
				"script_path": _PATH_LANDMARK_BUILDERS,
				"methods": [&"build_lawson_cs", &"build"],
			}
		"msee", "msee_knoy_bidc":
			return {
				"script_path": _PATH_LANDMARK_BUILDERS,
				"methods": [&"build_msee_knoy_bidc", &"build"],
			}
		"pmu", "pmu_stewart":
			return {
				"script_path": _PATH_LANDMARK_BUILDERS,
				"methods": [&"build_pmu_stewart", &"build"],
			}
		"birck", "birck_nanotech":
			return {
				"script_path": _PATH_LANDMARK_BUILDERS,
				"methods": [&"build_birck_nanotech", &"build"],
			}
		"bhee":
			return {
				"script_path": _PATH_LANDMARK_BUILDERS,
				"methods": [&"build_bhee", &"build"],
			}
		"math":
			return {
				"script_path": _PATH_LANDMARK_BUILDERS,
				"methods": [&"build_math", &"build"],
			}
		"elliott", "elliott_hall":
			return {
				"script_path": _PATH_LANDMARK_BUILDERS,
				"methods": [&"build_elliott", &"build"],
			}
		"armory":
			return {
				"script_path": _PATH_LANDMARK_BUILDERS,
				"methods": [&"build_armory", &"build"],
			}
		_:
			return {
				"script_path": "",
				"methods": [],
			}


static func _invoke_landmark_script(
	scr: Script,
	candidate_methods: Array[StringName],
	safe_pos: Vector3
) -> Node3D:
	if not (is_instance_valid(scr) and scr is Script):
		return null

	var method_meta: Dictionary = {}
	for m_entry: Dictionary in scr.get_script_method_list():
		var m_name: String = String(m_entry.get("name", ""))
		if not m_name.is_empty():
			method_meta[StringName(m_name)] = m_entry

	# 1. Try static methods exposed directly on the Script resource
	for method_name: StringName in candidate_methods:
		if scr.has_method(method_name):
			var built_static: Node3D = _call_builder_target(scr, method_name, method_meta, safe_pos)
			if is_instance_valid(built_static) and built_static is Node3D:
				return built_static

	# 2. If script uses instance methods and can_instantiate(), instantiate safely
	if scr.can_instantiate():
		var inst: Variant = scr.new()
		if typeof(inst) == TYPE_OBJECT and is_instance_valid(inst):
			var inst_obj: Object = inst as Object
			var built_inst: Node3D = null
			for method_name: StringName in candidate_methods:
				if inst_obj.has_method(method_name):
					built_inst = _call_builder_target(inst_obj, method_name, method_meta, safe_pos)
					if is_instance_valid(built_inst) and built_inst is Node3D:
						break
			if not (is_instance_valid(built_inst) and built_inst is Node3D):
				if is_instance_valid(inst_obj) and inst_obj is Node3D:
					var self_node3d: Node3D = inst_obj as Node3D
					if self_node3d.get_child_count() > 0:
						built_inst = self_node3d
			if is_instance_valid(inst_obj) and inst_obj is Node:
				var inst_node: Node = inst_obj as Node
				if inst_node != built_inst and inst_node.get_parent() == null:
					inst_node.free()
			if is_instance_valid(built_inst) and built_inst is Node3D:
				return built_inst

	return null


static func _call_builder_target(
	target: Object,
	method_name: StringName,
	method_meta: Dictionary,
	safe_pos: Vector3
) -> Node3D:
	if not (is_instance_valid(target) and target is Object):
		return null

	var required_args: int = 0
	var first_arg_type: int = TYPE_NIL
	if method_meta.has(method_name):
		var info: Dictionary = method_meta[method_name] as Dictionary
		var args_arr: Array = info.get("args", []) as Array
		var def_arr: Array = info.get("default_args", []) as Array
		required_args = maxi(0, args_arr.size() - def_arr.size())
		if not args_arr.is_empty() and args_arr[0] is Dictionary:
			first_arg_type = int((args_arr[0] as Dictionary).get("type", TYPE_NIL))

	var raw_ret: Variant = null
	if required_args == 0:
		raw_ret = target.call(method_name)
	elif required_args == 1:
		if first_arg_type == TYPE_VECTOR3:
			raw_ret = target.call(method_name, safe_pos)
		elif first_arg_type == TYPE_STRING or first_arg_type == TYPE_STRING_NAME:
			raw_ret = target.call(method_name, _PATH_OSM_JSON)
		else:
			return null
	else:
		return null

	if typeof(raw_ret) == TYPE_OBJECT and is_instance_valid(raw_ret) and raw_ret is Node3D:
		return raw_ret as Node3D
	if typeof(raw_ret) == TYPE_OBJECT and is_instance_valid(raw_ret) and raw_ret is Node:
		var orphan_node: Node = raw_ret as Node
		if orphan_node.get_parent() == null:
			orphan_node.free()
	return null


static func _build_procedural_landmark_standin(landmark_id: StringName) -> Node3D:
	var norm: String = String(landmark_id).strip_edges().to_lower()
	var mat_brick: StandardMaterial3D = _create_material(
		Color(0.42, 0.17, 0.13, 1.0),
		0.78,
		0.02
	)
	var mat_brick_dark: StandardMaterial3D = _create_material(
		Color(0.32, 0.13, 0.11, 1.0),
		0.82,
		0.02
	)
	var mat_limestone: StandardMaterial3D = _create_material(
		Color(0.74, 0.71, 0.64, 1.0),
		0.60,
		0.03
	)
	var mat_win_warm: StandardMaterial3D = _create_emissive_material(
		Color(1.0, 0.78, 0.46, 1.0),
		Color(1.0, 0.72, 0.36, 1.0),
		2.2,
		0.18,
		0.05
	)
	var mat_cryo: StandardMaterial3D = _create_emissive_material(
		Color(0.56, 0.88, 1.0, 1.0),
		Color(0.38, 0.80, 1.0, 1.0),
		2.0,
		0.15,
		0.08
	)

	match norm:
		"bell_tower", "landmark_bell_tower", "purdue_bell_tower", "tower":
			var bt_root: Node3D = Node3D.new()
			bt_root.name = "BellTowerStandIn"
			_build_bell_tower_silhouette(bt_root, "BellTowerMonument", Vector3.ZERO, 1.0)
			return bt_root
		"engineering_fountain", "fountain", "landmark_engineering_fountain", "cryo_fountain":
			var ftn_root: Node3D = Node3D.new()
			ftn_root.name = "EngineeringFountainStandIn"
			_build_fountain_silhouette(ftn_root, "FountainMonument", Vector3.ZERO, mat_limestone, mat_cryo)
			return ftn_root
		"hovde", "hovde_hall", "landmark_hovde_hall", "hovde_admin":
			var hovde_root: Node3D = Node3D.new()
			hovde_root.name = "HovdeHallStandIn"
			_build_campus_wing_silhouette(
				hovde_root,
				"HovdeMainHall",
				Vector3.ZERO,
				Vector3(32.0, 16.5, 16.0),
				1.0,
				mat_brick,
				mat_limestone,
				mat_win_warm,
				3
			)
			_build_portico_columns(
				hovde_root,
				"HovdePortico",
				Vector3(0.0, 0.0, 9.2),
				4,
				9.0,
				9.5,
				mat_limestone
			)
			return hovde_root
		"walc", "landmark_walc", "wilmeth":
			var walc_root: Node3D = Node3D.new()
			walc_root.name = "WalcStandIn"
			_build_campus_wing_silhouette(
				walc_root,
				"WalcMainHall",
				Vector3.ZERO,
				Vector3(30.0, 18.5, 22.0),
				1.0,
				mat_brick,
				mat_limestone,
				mat_win_warm,
				4
			)
			_build_portico_columns(
				walc_root,
				"WalcPortico",
				Vector3(0.0, 0.0, 12.2),
				6,
				14.0,
				11.5,
				mat_limestone
			)
			return walc_root
		"osm", "osm_buildings", "osm_campus", "campus_context", "campus_osm", "purdue_osm":
			var osm_root: Node3D = Node3D.new()
			osm_root.name = "OsmCampusStandIn"
			_build_campus_wing_silhouette(
				osm_root,
				"OsmHallNorth",
				Vector3(0.0, 0.0, -26.0),
				Vector3(28.0, 16.0, 14.0),
				1.0,
				mat_brick,
				mat_limestone,
				mat_win_warm,
				3
			)
			_build_campus_wing_silhouette(
				osm_root,
				"OsmHallWest",
				Vector3(-26.0, 0.0, 4.0),
				Vector3(16.0, 14.5, 24.0),
				1.0,
				mat_brick_dark,
				mat_limestone,
				mat_win_warm,
				3
			)
			_build_campus_wing_silhouette(
				osm_root,
				"OsmHallEast",
				Vector3(26.0, 0.0, 4.0),
				Vector3(16.0, 17.0, 24.0),
				-1.0,
				mat_brick,
				mat_limestone,
				mat_win_warm,
				4
			)
			return osm_root
		_:
			var fallback_root: Node3D = Node3D.new()
			fallback_root.name = "PurdueLandmarkStandIn"
			_build_campus_wing_silhouette(
				fallback_root,
				"CollegiateHall",
				Vector3.ZERO,
				Vector3(22.0, 15.0, 14.0),
				1.0,
				mat_brick,
				mat_limestone,
				mat_win_warm,
				3
			)
			return fallback_root


static func _disable_descendant_light_shadows(root_node: Node) -> void:
	if not (is_instance_valid(root_node) and root_node is Node):
		return
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if is_instance_valid(cur) and cur is Node:
			if is_instance_valid(cur) and cur is OmniLight3D:
				(cur as OmniLight3D).shadow_enabled = false
			elif is_instance_valid(cur) and cur is SpotLight3D:
				(cur as SpotLight3D).shadow_enabled = false
			elif is_instance_valid(cur) and cur is DirectionalLight3D:
				(cur as DirectionalLight3D).shadow_enabled = false
			elif is_instance_valid(cur) and cur is Light3D:
				(cur as Light3D).shadow_enabled = false
			for child: Node in cur.get_children():
				if is_instance_valid(child) and child is Node:
					stack.append(child)


# ==============================================================================
# Internal Helpers: Materials, Primitive Meshes & Non-Shadow Lights
# ==============================================================================

static func _create_material(
	albedo: Color,
	roughness_val: float,
	metallic_val: float
) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.albedo_color = albedo
	mat.roughness = clampf(roughness_val, 0.0, 1.0)
	mat.metallic = clampf(metallic_val, 0.0, 1.0)
	return mat


static func _create_emissive_material(
	albedo: Color,
	emission_col: Color,
	emission_energy: float,
	roughness_val: float,
	metallic_val: float
) -> StandardMaterial3D:
	var mat: StandardMaterial3D = _create_material(albedo, roughness_val, metallic_val)
	mat.emission_enabled = true
	mat.emission = emission_col
	mat.emission_energy_multiplier = maxf(0.0, emission_energy)
	return mat


static func _add_box_mesh(
	parent: Node3D,
	mesh_name: String,
	size_vec: Vector3,
	local_pos: Vector3,
	mat: Material
) -> MeshInstance3D:
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.name = mesh_name
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(
		maxf(0.05, size_vec.x),
		maxf(0.05, size_vec.y),
		maxf(0.05, size_vec.z)
	)
	inst.mesh = box
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position = local_pos
	parent.add_child(inst)
	return inst


static func _add_cylinder_mesh(
	parent: Node3D,
	mesh_name: String,
	top_r: float,
	bot_r: float,
	height_val: float,
	local_pos: Vector3,
	mat: Material
) -> MeshInstance3D:
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.name = mesh_name
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = maxf(0.05, top_r)
	cyl.bottom_radius = maxf(0.05, bot_r)
	cyl.height = maxf(0.05, height_val)
	cyl.radial_segments = 16
	cyl.rings = 1
	inst.mesh = cyl
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position = local_pos
	parent.add_child(inst)
	return inst


static func _create_omni_light(
	parent: Node3D,
	light_name: String,
	local_pos: Vector3,
	color_val: Color,
	energy_val: float,
	range_val: float
) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	light.name = light_name
	light.shadow_enabled = false
	light.light_color = color_val
	light.light_energy = maxf(0.0, energy_val)
	light.omni_range = maxf(0.5, range_val)
	light.omni_attenuation = 1.35
	light.position = local_pos
	parent.add_child(light)
	return light
