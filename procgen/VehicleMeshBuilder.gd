class_name VehicleMeshBuilder
extends RefCounted
## Parametric multi-part procedural 3D vehicle & cockpit mesh builder for all 4
## canonical Purdue West Lafayette vehicles.
##
## Coordinate Convention (Godot 4.6.3 Jolt VehicleBody3D Native):
##   +Z = Forward (nose / cowcatcher / headlights)
##   -Z = Rear (tail / exhaust / chase boom)
##   +X = Driver's Left (US driver side, FL/RL wheels, HeadlightL)
##   -X = Driver's Right (passenger side, FR/RR wheels, HeadlightR)
##   +Y = Up (Y = 0.0 nominal equilibrium ground plane)
##
## Winding & Vertex Color Invariants:
##   - 100% CW outward winding verified per triangle via (v2 - v0).cross(v1 - v0).
##   - Every vertex packs R=AO, G=Weather, B=Corruption, A=SubID via MathGeo.pack_vertex_color.
##   - All StandardMaterial3D instances keep vertex_color_use_as_albedo = false.
##   - Zero parse-time dependency on M2 materials/shaders or M3B/M3C/M3A-1 modules.

const SchemasScript = preload("res://core/Schemas.gd")
const MathGeoScript = preload("res://core/MathGeo.gd")

const WORLD_LIGHT_CULL_MASK: int = 0x7FFFF  # Layers 1..19 (excludes Layer 20 FP viewmodels)

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


# ==============================================================================
# 1. Public API
# ==============================================================================

static func get_supported_ids() -> Array[StringName]:
	return [
		SchemasScript.VEH_SPIN_SCOOTER,
		SchemasScript.VEH_TURBO_GATOR,
		SchemasScript.VEH_PUPD_INTERCEPTOR,
		SchemasScript.VEH_BOILERMAKER_SPECIAL,
	]


static func clear_cache() -> void:
	_mesh_cache.clear()
	_mat_cache.clear()


static func get_vehicle_bounds_spec(spec_id: StringName) -> Dictionary:
	match spec_id:
		SchemasScript.VEH_SPIN_SCOOTER:
			return {
				"width": 0.72,
				"height": 1.24,
				"length": 1.38,
				"wheel_radius": 0.18,
				"tire_width": 0.09,
				"half_width": 0.36,
				"half_length": 0.69,
				"roof_y": 1.24,
			}
		SchemasScript.VEH_TURBO_GATOR:
			return {
				"width": 1.68,
				"height": 1.86,
				"length": 3.12,
				"wheel_radius": 0.34,
				"tire_width": 0.26,
				"half_width": 0.84,
				"half_length": 1.56,
				"roof_y": 1.86,
			}
		SchemasScript.VEH_PUPD_INTERCEPTOR:
			return {
				"width": 2.02,
				"height": 1.48,
				"length": 4.72,
				"wheel_radius": 0.38,
				"tire_width": 0.28,
				"half_width": 1.01,
				"half_length": 2.36,
				"roof_y": 1.48,
			}
		SchemasScript.VEH_BOILERMAKER_SPECIAL:
			return {
				"width": 2.66,
				"height": 2.92,
				"length": 6.48,
				"wheel_radius": 0.56,
				"tire_width": 0.38,
				"half_width": 1.33,
				"half_length": 3.24,
				"roof_y": 2.74,
			}
		_:
			return get_vehicle_bounds_spec(SchemasScript.VEH_TURBO_GATOR)


static func build_vehicle_visual(spec_id: StringName) -> Node3D:
	return build_vehicle(spec_id)


static func build_vehicle(spec_id: StringName) -> Node3D:
	var resolved_id: StringName = spec_id
	if not get_supported_ids().has(resolved_id):
		resolved_id = SchemasScript.VEH_TURBO_GATOR

	match resolved_id:
		SchemasScript.VEH_SPIN_SCOOTER:
			return _build_hover_micro()
		SchemasScript.VEH_TURBO_GATOR:
			return _build_starship_carrier()
		SchemasScript.VEH_PUPD_INTERCEPTOR:
			return _build_interceptor_ev()
		SchemasScript.VEH_BOILERMAKER_SPECIAL:
			return _build_boilermaker_special()
		_:
			return _build_starship_carrier()


static func build_wheel_mesh(spec_id: StringName, is_left_side: bool = true) -> ArrayMesh:
	var resolved_id: StringName = spec_id if get_supported_ids().has(spec_id) else SchemasScript.VEH_TURBO_GATOR
	var side_tag: String = "L" if is_left_side else "R"
	var cache_key := StringName("wheel::%s::%s" % [String(resolved_id), side_tag])
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh

	var bounds: Dictionary = get_vehicle_bounds_spec(resolved_id)
	var radius: float = float(bounds["wheel_radius"])
	var width: float = float(bounds["tire_width"])
	var half_w: float = width * 0.5
	var out_sign: float = 1.0 if is_left_side else -1.0

	var rim_mat_key: StringName = &"boilermaker_gold"
	var hub_mat_key: StringName = &"polished_brass"
	var spoke_count: int = 6
	var tread_count: int = 14
	var corruption: float = 0.08
	match resolved_id:
		SchemasScript.VEH_SPIN_SCOOTER:
			rim_mat_key = &"safety_orange"
			hub_mat_key = &"gold_hdr"
			spoke_count = 5
			tread_count = 10
		SchemasScript.VEH_TURBO_GATOR:
			rim_mat_key = &"boilermaker_gold"
			hub_mat_key = &"gunmetal_steel"
			spoke_count = 6
			tread_count = 14
		SchemasScript.VEH_PUPD_INTERCEPTOR:
			rim_mat_key = &"gunmetal_steel"
			hub_mat_key = &"boilermaker_gold"
			spoke_count = 7
			tread_count = 16
			corruption = 0.40
		SchemasScript.VEH_BOILERMAKER_SPECIAL:
			rim_mat_key = &"boilermaker_gold"
			hub_mat_key = &"polished_brass"
			spoke_count = 8
			tread_count = 18
			corruption = 0.35

	var mesh := ArrayMesh.new()

	# Surface 0: Chamfered rubber tire carcass + alternating radial tread lugs (axle = X)
	var st_tire := SurfaceTool.new()
	st_tire.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_tire_outer: Color = MathGeoScript.pack_vertex_color(0.72, 0.78, corruption, 0.35)
	var c_tire_inner: Color = MathGeoScript.pack_vertex_color(0.48, 0.85, corruption, 0.35)
	var carcass_r: float = radius * 0.955
	var inner_r: float = radius * 0.62
	var bevel_x: float = half_w * 0.82
	var segs: int = 20

	# Central tire crown + left/right sidewall bevels
	_add_cylinder_cw(st_tire, Vector3(-bevel_x, 0.0, 0.0), Vector3(bevel_x, 0.0, 0.0), carcass_r, carcass_r, segs, false, false, c_tire_outer)
	_add_cylinder_cw(st_tire, Vector3(-half_w, 0.0, 0.0), Vector3(-bevel_x, 0.0, 0.0), radius * 0.86, carcass_r, segs, true, false, c_tire_inner)
	_add_cylinder_cw(st_tire, Vector3(bevel_x, 0.0, 0.0), Vector3(half_w, 0.0, 0.0), carcass_r, radius * 0.86, segs, false, true, c_tire_inner)

	# Radial tread lugs seated cleanly at max radius = spec.wheel_radius
	var lug_h: float = radius * 0.045
	var lug_len: float = (TAU * carcass_r / float(tread_count)) * 0.44
	var lug_w: float = width * 0.40
	var lug_r: float = radius - lug_h * 0.5
	for i: int in range(tread_count):
		var angle: float = (float(i) / float(tread_count)) * TAU
		var radial := Vector3(0.0, cos(angle), sin(angle))
		var tangent := Vector3(0.0, -sin(angle), cos(angle))
		var x_off: float = (width * 0.16) * (1.0 if (i % 2) == 0 else -1.0)
		var lug_basis := Basis(Vector3.RIGHT, radial, tangent)
		_add_box_cw(
			st_tire,
			Vector3(x_off, radial.y * lug_r, radial.z * lug_r),
			Vector3(lug_w, lug_h, lug_len),
			c_tire_outer,
			c_tire_inner,
			lug_basis
		)

	_commit_surface(st_tire, mesh, _get_material(&"rubber_tire"))

	# Surface 1: Recessed rim barrel + radial alloy spokes biased toward outward face
	var st_rim := SurfaceTool.new()
	st_rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_rim_hi: Color = MathGeoScript.pack_vertex_color(0.92, 0.30, corruption, 0.50)
	var c_rim_lo: Color = MathGeoScript.pack_vertex_color(0.60, 0.45, corruption, 0.50)
	_add_cylinder_cw(
		st_rim,
		Vector3(-half_w * 0.90, 0.0, 0.0),
		Vector3(half_w * 0.90, 0.0, 0.0),
		inner_r,
		inner_r,
		18,
		true,
		true,
		c_rim_lo
	)
	_add_torus_cw(
		st_rim,
		Vector3(out_sign * half_w * 0.72, 0.0, 0.0),
		Vector3(out_sign, 0.0, 0.0),
		inner_r * 0.94,
		radius * 0.055,
		18,
		8,
		c_rim_hi
	)
	var spoke_thick: float = maxf(0.014, radius * 0.09)
	var spoke_len: float = inner_r * 0.88
	for s: int in range(spoke_count):
		var a: float = (float(s) / float(spoke_count)) * TAU
		var dir := Vector3(0.0, cos(a), sin(a))
		var perp := Vector3(0.0, -sin(a), cos(a))
		var s_basis := Basis(Vector3.RIGHT, dir, perp)
		_add_box_cw(
			st_rim,
			Vector3(out_sign * half_w * 0.68, dir.y * (spoke_len * 0.52), dir.z * (spoke_len * 0.52)),
			Vector3(maxf(0.018, width * 0.16), spoke_len, spoke_thick),
			c_rim_hi,
			c_rim_lo,
			s_basis
		)

	_commit_surface(st_rim, mesh, _get_material(rim_mat_key))

	# Surface 2: Outward center hubcap & lug ring
	var st_hub := SurfaceTool.new()
	st_hub.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_hub: Color = MathGeoScript.pack_vertex_color(0.96, 0.22, corruption, 0.50)
	_add_cylinder_cw(
		st_hub,
		Vector3(out_sign * half_w * 0.50, 0.0, 0.0),
		Vector3(out_sign * half_w * 0.98, 0.0, 0.0),
		inner_r * 0.34,
		inner_r * 0.25,
		12,
		true,
		true,
		c_hub
	)
	_commit_surface(st_hub, mesh, _get_material(hub_mat_key))

	_mesh_cache[cache_key] = mesh
	return mesh


static func update_dashboard_oled(
	visual_root: Node3D,
	speed_mph: float,
	rpm_norm: float,
	gear: int,
	hull_ratio: float,
	boost_active: bool = false,
	special_active: bool = false
) -> void:
	if visual_root == null:
		return
	var oled_node: Node = visual_root.find_child("DashboardOLED", true, false)
	if oled_node == null:
		return

	var safe_mph: float = clampf(speed_mph if is_finite(speed_mph) else 0.0, 0.0, 299.0)
	var safe_rpm: float = clampf(rpm_norm if is_finite(rpm_norm) else 0.0, 0.0, 1.0)
	var safe_hull: float = clampf(hull_ratio if is_finite(hull_ratio) else 1.0, 0.0, 1.0)

	var speed_bar := oled_node.get_node_or_null("OLEDSpeedBar") as MeshInstance3D
	if speed_bar != null:
		speed_bar.scale.x = clampf(safe_mph / 100.0, 0.03, 1.0)
		var smat := speed_bar.material_override as StandardMaterial3D
		if smat != null:
			smat.emission_energy_multiplier = 1.85 if boost_active else 1.15

	var rpm_bar := oled_node.get_node_or_null("OLEDRPMBar") as MeshInstance3D
	if rpm_bar != null:
		rpm_bar.scale.x = clampf(safe_rpm, 0.03, 1.0)
		var rmat := rpm_bar.material_override as StandardMaterial3D
		if rmat != null:
			if safe_rpm > 0.85:
				rmat.emission = Color(1.0, 0.24, 0.12)
				rmat.emission_energy_multiplier = 1.80
			else:
				rmat.emission = Color(0.28, 0.80, 0.90) if bool(oled_node.get_meta(&"oled_is_cyan", false)) else Color(0.96, 0.74, 0.30)
				rmat.emission_energy_multiplier = 1.10

	var hull_bar := oled_node.get_node_or_null("OLEDHullBar") as MeshInstance3D
	if hull_bar != null:
		hull_bar.scale.x = clampf(safe_hull, 0.02, 1.0)
		var hmat := hull_bar.material_override as StandardMaterial3D
		if hmat != null:
			if safe_hull < 0.30:
				hmat.albedo_color = Color(0.96, 0.18, 0.18)
				hmat.emission = Color(0.96, 0.20, 0.20)
				hmat.emission_energy_multiplier = 1.90
			elif safe_hull < 0.55:
				hmat.albedo_color = Color(0.96, 0.54, 0.16)
				hmat.emission = Color(0.96, 0.54, 0.16)
				hmat.emission_energy_multiplier = 1.45
			else:
				var ok_col: Color = Color(0.26, 0.82, 0.74) if bool(oled_node.get_meta(&"oled_is_cyan", false)) else Color(0.96, 0.74, 0.30)
				hmat.albedo_color = ok_col
				hmat.emission = ok_col
				hmat.emission_energy_multiplier = 1.10

	var label := oled_node.get_node_or_null("OLEDLabel") as Label3D
	if label != null:
		var gear_str: String = "R" if gear < 0 else ("N" if gear == 0 else "G%d" % gear)
		var status_tag: String = "OK"
		if safe_hull <= 0.001:
			status_tag = "DEAD"
		elif boost_active:
			status_tag = "LN2"
		elif special_active:
			status_tag = String(oled_node.get_meta(&"special_tag", "ACT"))
		var next_text: String = "%02d MPH  %s\nHP %3d%%  %s" % [
			int(round(safe_mph)),
			gear_str,
			int(round(safe_hull * 100.0)),
			status_tag,
		]
		if label.text != next_text:
			label.text = next_text


static func update_steering_visual(visual_root: Node3D, steer_norm: float) -> void:
	if visual_root == null:
		return
	var steer_node := visual_root.find_child("SteeringWheel", true, false) as Node3D
	if steer_node == null:
		return
	var clamped: float = clampf(steer_norm if is_finite(steer_norm) else 0.0, -1.0, 1.0)
	var axis: StringName = StringName(String(steer_node.get_meta(&"steer_axis", &"z")).to_lower())
	var max_rad: float = float(steer_node.get_meta(&"max_steer_visual_rad", 1.85))
	if not steer_node.has_meta(&"base_rotation"):
		steer_node.set_meta(&"base_rotation", steer_node.rotation)
	var base_rot: Vector3 = steer_node.get_meta(&"base_rotation", steer_node.rotation) as Vector3
	if axis == &"y":
		steer_node.rotation = Vector3(base_rot.x, base_rot.y + clamped * max_rad, base_rot.z)
	else:
		steer_node.rotation = Vector3(base_rot.x, base_rot.y, base_rot.z + clamped * max_rad)


static func update_siren_visual(visual_root: Node3D, active: bool, elapsed_sec: float) -> void:
	if visual_root == null:
		return
	var siren_bar := visual_root.find_child("SirenBar", true, false) as Node3D
	if siren_bar == null:
		return

	var light_l := siren_bar.get_node_or_null("SirenLightL") as MeshInstance3D
	var light_r := siren_bar.get_node_or_null("SirenLightR") as MeshInstance3D
	var omni_l := siren_bar.get_node_or_null("SirenOmniL") as OmniLight3D
	var omni_r := siren_bar.get_node_or_null("SirenOmniR") as OmniLight3D

	var phase_a: bool = fmod(maxf(0.0, elapsed_sec) * 6.5, 1.0) < 0.5
	var energy_l: float = 0.20
	var energy_r: float = 0.20
	var omni_e_l: float = 0.0
	var omni_e_r: float = 0.0
	if active:
		if phase_a:
			energy_l = 3.4
			energy_r = 0.30
			omni_e_l = 2.1
			omni_e_r = 0.08
		else:
			energy_l = 0.30
			energy_r = 3.4
			omni_e_l = 0.08
			omni_e_r = 2.1

	if light_l != null and light_l.material_override is StandardMaterial3D:
		(light_l.material_override as StandardMaterial3D).emission_energy_multiplier = energy_l
	if light_r != null and light_r.material_override is StandardMaterial3D:
		(light_r.material_override as StandardMaterial3D).emission_energy_multiplier = energy_r
	if omni_l != null:
		omni_l.light_energy = omni_e_l
	if omni_r != null:
		omni_r.light_energy = omni_e_r


static func update_brake_and_boost_visuals(visual_root: Node3D, braking: bool, boosting: bool) -> void:
	if visual_root == null:
		return
	var tail := visual_root.find_child("TaillightBars", true, false) as MeshInstance3D
	if tail != null and tail.material_override is StandardMaterial3D:
		(tail.material_override as StandardMaterial3D).emission_energy_multiplier = 3.0 if braking else 1.35

	var boost := visual_root.find_child("BoostGlow", true, false) as MeshInstance3D
	if boost != null and boost.material_override is StandardMaterial3D:
		(boost.material_override as StandardMaterial3D).emission_energy_multiplier = 2.8 if boosting else 0.25


static func update_damage_visuals(visual_root: Node3D, hull_ratio: float, is_destroyed: bool) -> void:
	if visual_root == null:
		return
	var safe_hull: float = clampf(hull_ratio if is_finite(hull_ratio) else 1.0, 0.0, 1.0)
	var show_smoke: bool = is_destroyed or safe_hull < 0.35
	var plume := visual_root.find_child("DamageSmokePlume", true, false) as Node3D
	if plume != null:
		plume.visible = show_smoke
		if show_smoke:
			var intensity: float = 1.0 if is_destroyed else clampf((0.35 - safe_hull) / 0.35, 0.25, 1.0)
			var t: float = float(Time.get_ticks_msec()) * 0.003
			for i: int in range(3):
				var puff := plume.get_node_or_null("DamageSmokePuff%d" % i) as MeshInstance3D
				if puff == null:
					continue
				var base_y: float = float(puff.get_meta(&"base_y", 0.05 * float(i + 1)))
				var bob: float = sin(t + float(i) * 2.1) * 0.03
				puff.position.y = base_y + bob
				var s: float = lerpf(0.65, 1.15, intensity)
				puff.scale = Vector3(s, s, s)
				var pmat := puff.material_override as StandardMaterial3D
				if pmat != null:
					pmat.emission_enabled = is_destroyed or safe_hull < 0.18
					pmat.emission = Color(1.0, 0.32, 0.06)
					pmat.emission_energy_multiplier = 2.8 if is_destroyed else 1.1

	var headlights := visual_root.find_child("HeadlightLenses", true, false) as MeshInstance3D
	if headlights != null and headlights.material_override is StandardMaterial3D:
		var hmat := headlights.material_override as StandardMaterial3D
		var base_e: float = float(headlights.get_meta(&"base_emission", 2.6))
		hmat.emission_energy_multiplier = 0.0 if is_destroyed else base_e


static func augment_glb_interactive_nodes(visual_root: Node3D, spec_id: StringName) -> void:
	if visual_root == null:
		return
	var resolved_id: StringName = spec_id if get_supported_ids().has(spec_id) else SchemasScript.VEH_TURBO_GATOR

	# 1. Optional compact Label3D on .glb DashboardOLED if absent.
	var oled_node := visual_root.find_child("DashboardOLED", true, false) as Node3D
	if oled_node != null and oled_node.get_node_or_null("OLEDLabel") == null:
		var is_cyan: bool = bool(oled_node.get_meta(&"oled_is_cyan", false))
		var label_y: float = -0.0170
		var label_z: float = 0.0175
		var pixel_sz: float = 0.00038
		var font_sz: int = 24
		match resolved_id:
			SchemasScript.VEH_SPIN_SCOOTER:
				label_y = 0.0160
				label_z = 0.0165
				pixel_sz = 0.00060
				font_sz = 26
			SchemasScript.VEH_TURBO_GATOR:
				label_y = -0.0170
				label_z = 0.0175
				pixel_sz = 0.00038
				font_sz = 24
			SchemasScript.VEH_PUPD_INTERCEPTOR:
				label_y = -0.0380
				label_z = 0.0200
				pixel_sz = 0.00072
				font_sz = 26
			SchemasScript.VEH_BOILERMAKER_SPECIAL:
				label_y = 0.0110
				label_z = 0.0180
				pixel_sz = 0.00065
				font_sz = 26
		var label := Label3D.new()
		label.name = "OLEDLabel"
		label.position = Vector3(0.0, label_y, label_z)
		label.pixel_size = pixel_sz
		label.font_size = font_sz
		label.outline_size = 3
		label.line_spacing = -4.0
		label.shaded = false
		label.double_sided = false
		label.modulate = Color(0.32, 0.88, 0.96, 1.0) if is_cyan else Color(0.96, 0.78, 0.34, 1.0)
		label.text = "00 MPH  N\nHP 100%  OK"
		oled_node.add_child(label)

	# 2. Optional non-shadow emergency OmniLight3Ds under .glb SirenBar (Interceptor).
	var siren_bar := visual_root.find_child("SirenBar", true, false) as Node3D
	if siren_bar != null:
		if siren_bar.get_node_or_null("SirenOmniL") == null:
			var omni_l := OmniLight3D.new()
			omni_l.name = "SirenOmniL"
			omni_l.position = Vector3(0.34, 0.12, 0.0)
			omni_l.light_color = Color(0.063, 0.439, 1.0)
			omni_l.omni_range = 6.5
			omni_l.light_energy = 0.0
			omni_l.shadow_enabled = false
			omni_l.distance_fade_enabled = true
			omni_l.distance_fade_begin = 45.0
			omni_l.distance_fade_length = 20.0
			omni_l.light_volumetric_fog_energy = 0.25
			omni_l.light_cull_mask = WORLD_LIGHT_CULL_MASK
			siren_bar.add_child(omni_l)
		if siren_bar.get_node_or_null("SirenOmniR") == null:
			var omni_r := OmniLight3D.new()
			omni_r.name = "SirenOmniR"
			omni_r.position = Vector3(-0.34, 0.12, 0.0)
			omni_r.light_color = Color(1.0, 0.094, 0.188)
			omni_r.omni_range = 6.5
			omni_r.light_energy = 0.0
			omni_r.shadow_enabled = false
			omni_r.distance_fade_enabled = true
			omni_r.distance_fade_begin = 45.0
			omni_r.distance_fade_length = 20.0
			omni_r.light_volumetric_fog_energy = 0.25
			omni_r.light_cull_mask = WORLD_LIGHT_CULL_MASK
			siren_bar.add_child(omni_r)

	# 3. Optional low-hull / wreck smoke cluster under .glb DamageSmokeOrigin.
	var smoke_origin := visual_root.find_child("DamageSmokeOrigin", true, false) as Node3D
	if smoke_origin != null and smoke_origin.get_node_or_null("DamageSmokePlume") == null:
		var smoke_r: float = 0.22
		match resolved_id:
			SchemasScript.VEH_SPIN_SCOOTER:
				smoke_r = 0.075
			SchemasScript.VEH_TURBO_GATOR:
				smoke_r = 0.22
			SchemasScript.VEH_PUPD_INTERCEPTOR:
				smoke_r = 0.25
			SchemasScript.VEH_BOILERMAKER_SPECIAL:
				smoke_r = 0.34
		_build_damage_smoke_plume(smoke_origin, resolved_id, smoke_r)


# ==============================================================================
# 2. Pure StandardMaterial3D PBR Palette (Zero M2 Dependency)
# ==============================================================================

static func _get_material(key: StringName) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D

	var mat := StandardMaterial3D.new()
	mat.resource_name = String(key)
	mat.vertex_color_use_as_albedo = false
	mat.cull_mode = BaseMaterial3D.CULL_BACK

	match key:
		&"obsidian_body":
			mat.albedo_color = Color(0.155, 0.168, 0.195)
			mat.metallic = 0.44
			mat.roughness = 0.38
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.25
			mat.clearcoat_roughness = 0.24
		&"boilermaker_gold":
			mat.albedo_color = Color(0.812, 0.725, 0.569)
			mat.metallic = 0.86
			mat.roughness = 0.24
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.45
			mat.clearcoat_roughness = 0.15
		&"polished_brass":
			mat.albedo_color = Color(0.820, 0.635, 0.255)
			mat.metallic = 0.90
			mat.roughness = 0.30
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.28
			mat.clearcoat_roughness = 0.26
		&"gunmetal_steel":
			mat.albedo_color = Color(0.270, 0.292, 0.328)
			mat.metallic = 0.80
			mat.roughness = 0.36
		&"rubber_tire":
			mat.albedo_color = Color(0.145, 0.152, 0.165)
			mat.metallic = 0.0
			mat.roughness = 0.82
		&"stitched_leather":
			mat.albedo_color = Color(0.095, 0.090, 0.085)
			mat.metallic = 0.04
			mat.roughness = 0.70
		&"pupd_white":
			mat.albedo_color = Color(0.910, 0.925, 0.937)
			mat.metallic = 0.22
			mat.roughness = 0.22
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.70
		&"pupd_matte_black":
			mat.albedo_color = Color(0.165, 0.178, 0.205)
			mat.metallic = 0.34
			mat.roughness = 0.36
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.25
		&"turf_green":
			mat.albedo_color = Color(0.114, 0.302, 0.169)
			mat.metallic = 0.22
			mat.roughness = 0.38
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.25
		&"safety_orange":
			mat.albedo_color = Color(0.910, 0.365, 0.102)
			mat.metallic = 0.35
			mat.roughness = 0.32
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.25
		&"cryo_cyan":
			mat.albedo_color = Color(0.133, 0.533, 0.667)
			mat.metallic = 0.65
			mat.roughness = 0.26
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.30
		&"cockpit_interior":
			mat.albedo_color = Color(0.195, 0.210, 0.238)
			mat.metallic = 0.22
			mat.roughness = 0.56
		&"oled_backplane":
			mat.albedo_color = Color(0.035, 0.043, 0.059)
			mat.metallic = 0.10
			mat.roughness = 0.45
		&"windshield_glass":
			mat.albedo_color = Color(0.06, 0.09, 0.13, 0.12)
			mat.metallic = 0.10
			mat.roughness = 0.06
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.disable_fog = true
			mat.disable_ambient_light = true
			mat.disable_receive_shadows = true
			mat.cull_mode = BaseMaterial3D.CULL_BACK
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		&"headlight_warm":
			mat.albedo_color = Color(1.0, 0.961, 0.847)
			mat.roughness = 0.10
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.930, 0.780)
			mat.emission_energy_multiplier = 2.6
		&"headlight_led":
			mat.albedo_color = Color(0.918, 0.965, 1.0)
			mat.roughness = 0.10
			mat.emission_enabled = true
			mat.emission = Color(0.784, 0.925, 1.0)
			mat.emission_energy_multiplier = 2.5
		&"taillight_red":
			mat.albedo_color = Color(1.0, 0.102, 0.165)
			mat.roughness = 0.12
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.078, 0.141)
			mat.emission_energy_multiplier = 1.35
		&"gold_hdr":
			mat.albedo_color = Color(1.0, 0.722, 0.110)
			mat.metallic = 0.25
			mat.roughness = 0.20
			mat.emission_enabled = true
			mat.emission = Color(0.96, 0.74, 0.30)
			mat.emission_energy_multiplier = 1.25
		&"oled_amber":
			mat.albedo_color = Color(1.0, 0.722, 0.110)
			mat.roughness = 0.15
			mat.emission_enabled = true
			mat.emission = Color(0.96, 0.74, 0.30)
			mat.emission_energy_multiplier = 1.15
		&"oled_cyan":
			mat.albedo_color = Color(0.122, 0.910, 1.0)
			mat.roughness = 0.15
			mat.emission_enabled = true
			mat.emission = Color(0.28, 0.80, 0.90)
			mat.emission_energy_multiplier = 1.15
		&"siren_blue":
			mat.albedo_color = Color(0.039, 0.251, 1.0)
			mat.roughness = 0.10
			mat.emission_enabled = true
			mat.emission = Color(0.063, 0.376, 1.0)
			mat.emission_energy_multiplier = 0.20
		&"siren_red":
			mat.albedo_color = Color(1.0, 0.039, 0.141)
			mat.roughness = 0.10
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.071, 0.157)
			mat.emission_energy_multiplier = 0.20
		&"boost_glow":
			mat.albedo_color = Color(0.149, 0.902, 1.0)
			mat.roughness = 0.15
			mat.emission_enabled = true
			mat.emission = Color(0.149, 0.902, 1.0)
			mat.emission_energy_multiplier = 0.25
		&"damage_smoke":
			mat.albedo_color = Color(0.14, 0.15, 0.17, 0.68)
			mat.roughness = 0.92
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_:
			mat.albedo_color = Color(0.35, 0.35, 0.38)
			mat.roughness = 0.5

	_mat_cache[key] = mat
	return mat


# ==============================================================================
# 3. Vehicle 1 — HoverMicro / Spin-X Overvolted Scooter (&"veh_spin_scooter")
#    HARD INVARIANT: Combined visual + wheel AABB strictly <= 0.90m W x 1.40m H
#    Target envelope: 0.72m W x 1.24m H x 1.38m L
# ==============================================================================

static func _build_hover_micro() -> Node3D:
	var root := _make_visual_root(SchemasScript.VEH_SPIN_SCOOTER)
	var id := SchemasScript.VEH_SPIN_SCOOTER

	# 1. ChassisDeck (chamfered obsidian deck + wheel axle mounts)
	var mesh_deck := _get_or_build(id, &"ChassisDeck", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_top := MathGeoScript.pack_vertex_color(0.92, 0.25, 0.08, 0.0)
		var c_bot := MathGeoScript.pack_vertex_color(0.55, 0.72, 0.08, 0.0)
		_add_tapered_prism_cw(st, -0.52, 0.42, 0.40, 0.36, 0.15, 0.22, 0.38, 0.34, 0.15, 0.22, c_top, c_bot)
		# Grip tape center inlay strip
		_add_box_cw(st, Vector3(0.0, 0.225, -0.05), Vector3(0.28, 0.012, 0.80), c_top, c_bot)
		_commit_surface(st, m, _get_material(&"obsidian_body"))

		# Swing-arm / axle beams out to +/-0.25m so wheels seat cleanly without gaps
		var st_ax := SurfaceTool.new()
		st_ax.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_ax := MathGeoScript.pack_vertex_color(0.62, 0.65, 0.10, 0.35)
		_add_box_cw(st_ax, Vector3(0.0, 0.22, 0.46), Vector3(0.54, 0.045, 0.055), c_ax, c_ax)
		_add_box_cw(st_ax, Vector3(0.0, 0.22, -0.46), Vector3(0.54, 0.045, 0.055), c_ax, c_ax)
		_commit_surface(st_ax, m, _get_material(&"gunmetal_steel"))
		return m
	)
	_attach_mesh(root, "ChassisDeck", mesh_deck)

	# 2. DeckRails (Spin-X Safety Orange beveled side bumper rails)
	var mesh_rails := _get_or_build(id, &"DeckRails", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.94, 0.35, 0.05, 0.50)
		var c_lo := MathGeoScript.pack_vertex_color(0.64, 0.60, 0.05, 0.50)
		_add_box_cw(st, Vector3(0.215, 0.19, -0.05), Vector3(0.045, 0.058, 0.90), c_hi, c_lo)
		_add_box_cw(st, Vector3(-0.215, 0.19, -0.05), Vector3(0.045, 0.058, 0.90), c_hi, c_lo)
		_add_box_cw(st, Vector3(0.0, 0.19, 0.42), Vector3(0.46, 0.055, 0.05), c_hi, c_lo)
		_commit_surface(st, m, _get_material(&"safety_orange"))
		return m
	)
	_attach_mesh(root, "DeckRails", mesh_rails)

	# 3. BatteryPack (under-deck 48V overvolted cell housing)
	var mesh_bat := _get_or_build(id, &"BatteryPack", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.68, 0.72, 0.15, 0.35)
		var c_lo := MathGeoScript.pack_vertex_color(0.42, 0.85, 0.15, 0.35)
		_add_box_cw(st, Vector3(0.0, 0.13, -0.04), Vector3(0.30, 0.06, 0.60), c_hi, c_lo)
		_commit_surface(st, m, _get_material(&"gunmetal_steel"))
		return m
	)
	_attach_mesh(root, "BatteryPack", mesh_bat)

	# 4. BatteryCells (glowing gold HDR overvolt strips)
	var mesh_cells := _get_or_build(id, &"BatteryCells", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.10, 0.25, 1.0)
		_add_box_cw(st, Vector3(0.165, 0.135, -0.04), Vector3(0.025, 0.028, 0.50), c_em, c_em)
		_add_box_cw(st, Vector3(-0.165, 0.135, -0.04), Vector3(0.025, 0.028, 0.50), c_em, c_em)
		_commit_surface(st, m, _get_material(&"gold_hdr"))
		return m
	)
	_attach_mesh(root, "BatteryCells", mesh_cells)

	# 5. DeckNeck (swept gooseneck joining deck to steering head tube)
	var mesh_neck := _get_or_build(id, &"DeckNeck", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.90, 0.30, 0.08, 0.35)
		var c_lo := MathGeoScript.pack_vertex_color(0.62, 0.55, 0.08, 0.35)
		_add_tapered_prism_cw(st, 0.34, 0.50, 0.14, 0.12, 0.18, 0.28, 0.10, 0.10, 0.30, 0.44, c_hi, c_lo)
		_add_cylinder_cw(st, Vector3(0.0, 0.28, 0.48), Vector3(0.0, 0.46, 0.48), 0.048, 0.044, 12, true, true, c_hi)
		_commit_surface(st, m, _get_material(&"obsidian_body"))
		return m
	)
	_attach_mesh(root, "DeckNeck", mesh_neck)

	# 6. RearFender (arched rear splash guard + kicktail)
	var mesh_fender := _get_or_build(id, &"RearFender", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.88, 0.42, 0.05, 0.0)
		var c_lo := MathGeoScript.pack_vertex_color(0.56, 0.70, 0.05, 0.0)
		_add_tapered_prism_cw(st, -0.64, -0.32, 0.24, 0.20, 0.28, 0.35, 0.30, 0.26, 0.20, 0.29, c_hi, c_lo)
		_commit_surface(st, m, _get_material(&"safety_orange"))
		return m
	)
	_attach_mesh(root, "RearFender", mesh_fender)

	# 7. TaillightBars (per-instance material_override)
	var mesh_tail := _get_or_build(id, &"TaillightBars", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.10, 0.05, 1.0)
		_add_box_cw(st, Vector3(0.0, 0.31, -0.645), Vector3(0.18, 0.038, 0.025), c_em, c_em)
		_commit_surface(st, m, _get_material(&"taillight_red"))
		return m
	)
	_attach_mesh(root, "TaillightBars", mesh_tail, Vector3.ZERO, Vector3.ZERO, &"taillight_red")

	# 8. BoostGlow (per-instance material_override)
	var mesh_boost := _get_or_build(id, &"BoostGlow", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.10, 0.20, 1.0)
		_add_box_cw(st, Vector3(0.0, 0.19, -0.55), Vector3(0.22, 0.036, 0.04), c_em, c_em)
		_commit_surface(st, m, _get_material(&"boost_glow"))
		return m
	)
	_attach_mesh(root, "BoostGlow", mesh_boost, Vector3.ZERO, Vector3.ZERO, &"boost_glow")

	# 9. SteeringWheel (handlebar assembly, pivot at (0, 0.38, +0.48), width strictly 0.72m, top Y <= 1.24m)
	var steer_pivot := Node3D.new()
	steer_pivot.name = "SteeringWheel"
	steer_pivot.position = Vector3(0.0, 0.38, 0.48)
	steer_pivot.set_meta(&"steer_axis", &"y")
	steer_pivot.set_meta(&"max_steer_visual_rad", 0.50)
	steer_pivot.set_meta(&"base_rotation", Vector3.ZERO)
	root.add_child(steer_pivot)

	var mesh_stem := _get_or_build(id, &"HandlebarStem", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		# Carbon steering column + dual fork struts
		var st_col := SurfaceTool.new()
		st_col.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.92, 0.20, 0.08, 0.35)
		var c_lo := MathGeoScript.pack_vertex_color(0.65, 0.45, 0.08, 0.35)
		_add_cylinder_cw(st_col, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.74, -0.06), 0.032, 0.028, 12, true, true, c_hi)
		# Fork tubes down toward front wheel hub
		_add_cylinder_cw(st_col, Vector3(0.08, 0.02, 0.0), Vector3(0.16, -0.18, -0.02), 0.020, 0.018, 8, true, true, c_lo)
		_add_cylinder_cw(st_col, Vector3(-0.08, 0.02, 0.0), Vector3(-0.16, -0.18, -0.02), 0.020, 0.018, 8, true, true, c_lo)
		# Crossbar T-stem (X in [-0.24, +0.24])
		_add_cylinder_cw(st_col, Vector3(-0.24, 0.73, -0.06), Vector3(0.24, 0.73, -0.06), 0.020, 0.020, 10, true, true, c_hi)
		_commit_surface(st_col, m, _get_material(&"gunmetal_steel"))

		# Rubber grips extending strictly to X = +/-0.355m (total width = 0.71m <= 0.90m!)
		var st_grip := SurfaceTool.new()
		st_grip.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_g := MathGeoScript.pack_vertex_color(0.84, 0.35, 0.05, 0.35)
		_add_cylinder_cw(st_grip, Vector3(0.22, 0.73, -0.06), Vector3(0.355, 0.73, -0.08), 0.026, 0.026, 10, true, true, c_g)
		_add_cylinder_cw(st_grip, Vector3(-0.22, 0.73, -0.06), Vector3(-0.355, 0.73, -0.08), 0.026, 0.026, 10, true, true, c_g)
		_commit_surface(st_grip, m, _get_material(&"rubber_tire"))

		# Safety orange collar & brake levers
		var st_acc := SurfaceTool.new()
		st_acc.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_a := MathGeoScript.pack_vertex_color(0.95, 0.20, 0.05, 0.50)
		_add_cylinder_cw(st_acc, Vector3(0.0, 0.64, -0.05), Vector3(0.0, 0.72, -0.06), 0.040, 0.038, 10, true, true, c_a)
		_add_box_cw(st_acc, Vector3(0.24, 0.71, -0.01), Vector3(0.09, 0.015, 0.028), c_a, c_a)
		_add_box_cw(st_acc, Vector3(-0.24, 0.71, -0.01), Vector3(0.09, 0.015, 0.028), c_a, c_a)
		_commit_surface(st_acc, m, _get_material(&"safety_orange"))
		return m
	)
	_attach_mesh(steer_pivot, "HandlebarStem", mesh_stem)

	# 10. HeadlightLenses (twin micro-LED stem lamps, per-instance override)
	var mesh_hl := _get_or_build(id, &"HeadlightLenses", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.05, 0.15, 1.0)
		_add_box_cw(st, Vector3(0.07, 0.62, 0.01), Vector3(0.06, 0.04, 0.03), c_em, c_em)
		_add_box_cw(st, Vector3(-0.07, 0.62, 0.01), Vector3(0.06, 0.04, 0.03), c_em, c_em)
		_commit_surface(st, m, _get_material(&"headlight_led"))
		return m
	)
	var hl_node := _attach_mesh(steer_pivot, "HeadlightLenses", mesh_hl, Vector3.ZERO, Vector3.ZERO, &"headlight_led")
	hl_node.set_meta(&"base_emission", 2.5)

	# 11. DashboardOLED (compact micro-OLED mounted at local (0, 0.78, -0.10) -> world Y <= 1.21m!)
	_build_oled_cluster(
		steer_pivot,
		id,
		Vector3(0.0, 0.78, -0.10),
		Vector3(deg_to_rad(-28.0), PI, 0.0),
		0.18,
		0.08,
		true,
		"HOP",
		0.0014
	)

	# Sockets & Damage Smoke Plume (compact so hover micro stays <= 0.72 x 1.24m)
	_add_socket(root, "Socket_CockpitCam", Vector3(0.0, 1.32, -0.05), Vector3(deg_to_rad(-8.0), PI, 0.0))
	_add_socket(root, "Socket_ChasePivot", Vector3(0.0, 1.22, -0.25), Vector3(deg_to_rad(-12.0), PI, 0.0))
	_add_socket(root, "Socket_HeadlightL", Vector3(0.08, 1.00, 0.52), Vector3(deg_to_rad(-7.0), PI, 0.0))
	_add_socket(root, "Socket_HeadlightR", Vector3(-0.08, 1.00, 0.52), Vector3(deg_to_rad(-7.0), PI, 0.0))
	_add_socket(root, "Socket_Exhaust", Vector3(0.0, 0.20, -0.60), Vector3.ZERO)
	_add_socket(root, "Socket_Driver", Vector3(0.0, 0.24, -0.10), Vector3.ZERO)
	var smoke_origin := _add_socket(root, "DamageSmokeOrigin", Vector3(0.0, 0.25, 0.10), Vector3.ZERO)
	_build_damage_smoke_plume(smoke_origin, id, 0.075)

	return root


# ==============================================================================
# 4. Vehicle 2 — StarshipCarrier / Turbo Groundskeeping Gator (&"veh_turbo_gator")
#    Envelope: 1.68m W x 1.86m H x 3.12m L
# ==============================================================================

static func _build_starship_carrier() -> Node3D:
	var root := _make_visual_root(SchemasScript.VEH_TURBO_GATOR)
	var id := SchemasScript.VEH_TURBO_GATOR

	# 1. ChassisFrame (gunmetal steel ladder chassis & underbody skid plate)
	var mesh_frame := _get_or_build(id, &"ChassisFrame", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.75, 0.65, 0.06, 0.35)
		var c_lo := MathGeoScript.pack_vertex_color(0.45, 0.80, 0.06, 0.35)
		_add_box_cw(st, Vector3(0.0, 0.36, 0.02), Vector3(1.24, 0.18, 2.86), c_hi, c_lo)
		_add_box_cw(st, Vector3(0.0, 0.45, 0.05), Vector3(1.42, 0.08, 1.20), c_hi, c_lo)
		# Front and rear heavy steel bumpers
		_add_box_cw(st, Vector3(0.0, 0.44, 1.50), Vector3(1.46, 0.14, 0.14), c_hi, c_lo)
		_add_box_cw(st, Vector3(0.0, 0.44, -1.50), Vector3(1.52, 0.14, 0.14), c_hi, c_lo)
		_commit_surface(st, m, _get_material(&"gunmetal_steel"))
		return m
	)
	_attach_mesh(root, "ChassisFrame", mesh_frame)

	# 2. FrontHood (sloped Turf Green hood + flared wheel arches + Boilermaker Gold center stripe)
	var mesh_hood := _get_or_build(id, &"FrontHood", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st_grn := SurfaceTool.new()
		st_grn.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.95, 0.25, 0.05, 0.0)
		var c_lo := MathGeoScript.pack_vertex_color(0.65, 0.58, 0.05, 0.0)
		_add_tapered_prism_cw(st_grn, 0.56, 1.50, 1.38, 1.30, 0.44, 1.00, 1.32, 1.18, 0.48, 0.84, c_hi, c_lo)
		# Flared front fenders over wheels at Z = +1.00
		_add_box_cw(st_grn, Vector3(0.75, 0.80, 1.00), Vector3(0.18, 0.08, 0.72), c_hi, c_lo)
		_add_box_cw(st_grn, Vector3(-0.75, 0.80, 1.00), Vector3(0.18, 0.08, 0.72), c_hi, c_lo)
		# Side sill panels
		_add_box_cw(st_grn, Vector3(0.72, 0.50, 0.08), Vector3(0.10, 0.24, 1.10), c_hi, c_lo)
		_add_box_cw(st_grn, Vector3(-0.72, 0.50, 0.08), Vector3(0.10, 0.24, 1.10), c_hi, c_lo)
		_commit_surface(st_grn, m, _get_material(&"turf_green"))

		var st_gld := SurfaceTool.new()
		st_gld.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_g := MathGeoScript.pack_vertex_color(0.98, 0.20, 0.05, 0.50)
		_add_tapered_prism_cw(st_gld, 0.58, 1.49, 0.30, 0.26, 0.99, 1.02, 0.26, 0.22, 0.83, 0.86, c_g, c_g)
		# Radiator grille surround
		_add_box_cw(st_gld, Vector3(0.0, 0.66, 1.505), Vector3(0.78, 0.26, 0.03), c_g, c_g)
		_commit_surface(st_gld, m, _get_material(&"boilermaker_gold"))
		return m
	)
	_attach_mesh(root, "FrontHood", mesh_hood)

	# 3. FrontBullBar (multi-tube steel & gold brush guard)
	var mesh_bull := _get_or_build(id, &"FrontBullBar", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_st := MathGeoScript.pack_vertex_color(0.86, 0.55, 0.08, 0.35)
		_add_cylinder_cw(st, Vector3(-0.70, 0.52, 1.54), Vector3(0.70, 0.52, 1.54), 0.032, 0.032, 10, true, true, c_st)
		_add_cylinder_cw(st, Vector3(-0.66, 0.80, 1.55), Vector3(0.66, 0.80, 1.55), 0.030, 0.030, 10, true, true, c_st)
		for sx: float in [-0.62, -0.26, 0.26, 0.62]:
			_add_cylinder_cw(st, Vector3(sx, 0.44, 1.52), Vector3(sx, 0.82, 1.55), 0.026, 0.026, 8, true, true, c_st)
		_commit_surface(st, m, _get_material(&"gunmetal_steel"))
		return m
	)
	_attach_mesh(root, "FrontBullBar", mesh_bull)

	# 4. ROPSCage (tubular roll-cage + compact roof canopy + amber roof beacon)
	var mesh_rops := _get_or_build(id, &"ROPSCage", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_r := MathGeoScript.pack_vertex_color(0.90, 0.25, 0.08, 0.35)
		# A-pillars (front left/right)
		_add_cylinder_cw(st, Vector3(0.66, 0.98, 0.58), Vector3(0.62, 1.80, 0.36), 0.028, 0.028, 8, true, true, c_r)
		_add_cylinder_cw(st, Vector3(-0.66, 0.98, 0.58), Vector3(-0.62, 1.80, 0.36), 0.028, 0.028, 8, true, true, c_r)
		# B-pillars (rear cab)
		_add_cylinder_cw(st, Vector3(0.68, 0.96, -0.34), Vector3(0.62, 1.80, -0.32), 0.030, 0.030, 8, true, true, c_r)
		_add_cylinder_cw(st, Vector3(-0.68, 0.96, -0.34), Vector3(-0.62, 1.80, -0.32), 0.030, 0.030, 8, true, true, c_r)
		# Roof longitudinal & cross rails
		_add_cylinder_cw(st, Vector3(0.62, 1.80, -0.34), Vector3(0.62, 1.80, 0.38), 0.028, 0.028, 8, true, true, c_r)
		_add_cylinder_cw(st, Vector3(-0.62, 1.80, -0.34), Vector3(-0.62, 1.80, 0.38), 0.028, 0.028, 8, true, true, c_r)
		_add_cylinder_cw(st, Vector3(-0.62, 1.80, 0.38), Vector3(0.62, 1.80, 0.38), 0.028, 0.028, 8, true, true, c_r)
		_add_cylinder_cw(st, Vector3(-0.62, 1.80, -0.34), Vector3(0.62, 1.80, -0.34), 0.028, 0.028, 8, true, true, c_r)
		_commit_surface(st, m, _get_material(&"gunmetal_steel"))

		# Roof canopy panel
		var st_roof := SurfaceTool.new()
		st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_rf := MathGeoScript.pack_vertex_color(0.95, 0.15, 0.05, 0.0)
		_add_box_cw(st_roof, Vector3(0.0, 1.825, 0.02), Vector3(1.28, 0.045, 0.78), c_rf, c_rf)
		_commit_surface(st_roof, m, _get_material(&"obsidian_body"))

		# Amber work beacon on front roof edge
		var st_bc := SurfaceTool.new()
		st_bc.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.05, 0.15, 1.0)
		_add_cylinder_cw(st_bc, Vector3(0.0, 1.84, 0.34), Vector3(0.0, 1.92, 0.34), 0.065, 0.055, 10, true, true, c_em)
		_commit_surface(st_bc, m, _get_material(&"gold_hdr"))
		return m
	)
	_attach_mesh(root, "ROPSCage", mesh_rops)

	# 5. CargoFlatbed (ribbed rear utility bed + Turf Green side walls + gold trim)
	var mesh_bed := _get_or_build(id, &"CargoFlatbed", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st_bed := SurfaceTool.new()
		st_bed.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.90, 0.45, 0.06, 0.0)
		var c_lo := MathGeoScript.pack_vertex_color(0.58, 0.70, 0.06, 0.0)
		# Floor deck
		_add_box_cw(st_bed, Vector3(0.0, 0.62, -0.92), Vector3(1.50, 0.12, 1.14), c_hi, c_lo)
		# Side walls & rear tailgate
		_add_box_cw(st_bed, Vector3(0.74, 0.86, -0.92), Vector3(0.08, 0.38, 1.16), c_hi, c_lo)
		_add_box_cw(st_bed, Vector3(-0.74, 0.86, -0.92), Vector3(0.08, 0.38, 1.16), c_hi, c_lo)
		_add_box_cw(st_bed, Vector3(0.0, 0.86, -1.48), Vector3(1.52, 0.38, 0.08), c_hi, c_lo)
		_add_box_cw(st_bed, Vector3(0.0, 0.86, -0.36), Vector3(1.52, 0.38, 0.08), c_hi, c_lo)
		_commit_surface(st_bed, m, _get_material(&"turf_green"))

		var st_trim := SurfaceTool.new()
		st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_t := MathGeoScript.pack_vertex_color(0.96, 0.25, 0.05, 0.50)
		_add_box_cw(st_trim, Vector3(0.79, 0.84, -0.92), Vector3(0.03, 0.06, 1.10), c_t, c_t)
		_add_box_cw(st_trim, Vector3(-0.79, 0.84, -0.92), Vector3(0.03, 0.06, 1.10), c_t, c_t)
		_commit_surface(st_trim, m, _get_material(&"boilermaker_gold"))
		return m
	)
	_attach_mesh(root, "CargoFlatbed", mesh_bed)

	# 6. CargoCryoTanks (twin horizontal LN2 cylinders + brass collars)
	var mesh_tanks := _get_or_build(id, &"CargoCryoTanks", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st_tk := SurfaceTool.new()
		st_tk.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_tk := MathGeoScript.pack_vertex_color(0.92, 0.30, 0.25, 0.50)
		_add_cylinder_cw(st_tk, Vector3(0.32, 0.90, -1.36), Vector3(0.32, 0.90, -0.48), 0.20, 0.20, 14, true, true, c_tk)
		_add_cylinder_cw(st_tk, Vector3(-0.32, 0.90, -1.36), Vector3(-0.32, 0.90, -0.48), 0.20, 0.20, 14, true, true, c_tk)
		_commit_surface(st_tk, m, _get_material(&"cryo_cyan"))

		var st_br := SurfaceTool.new()
		st_br.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_br := MathGeoScript.pack_vertex_color(0.96, 0.22, 0.10, 0.50)
		for tx: float in [-0.32, 0.32]:
			_add_cylinder_cw(st_br, Vector3(tx, 0.90, -0.48), Vector3(tx, 0.90, -0.42), 0.08, 0.06, 10, true, true, c_br)
			_add_torus_cw(st_br, Vector3(tx, 0.90, -0.68), Vector3(0.0, 0.0, 1.0), 0.21, 0.022, 14, 6, c_br)
			_add_torus_cw(st_br, Vector3(tx, 0.90, -1.16), Vector3(0.0, 0.0, 1.0), 0.21, 0.022, 14, 6, c_br)
		_commit_surface(st_br, m, _get_material(&"polished_brass"))
		return m
	)
	_attach_mesh(root, "CargoCryoTanks", mesh_tanks)

	# 7. CockpitInterior (dual bucket seats + utility dash + center console)
	var mesh_cockpit := _get_or_build(id, &"CockpitInterior", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.80, 0.20, 0.05, 0.35)
		var c_lo := MathGeoScript.pack_vertex_color(0.50, 0.35, 0.05, 0.35)
		# Dashboard shroud
		_add_box_cw(st, Vector3(0.0, 0.90, 0.54), Vector3(1.30, 0.26, 0.24), c_hi, c_lo)
		# Driver & passenger seats
		for sx: float in [0.34, -0.34]:
			_add_box_cw(st, Vector3(sx, 0.60, -0.08), Vector3(0.46, 0.14, 0.46), c_hi, c_lo)
			_add_box_cw(st, Vector3(sx, 0.90, -0.28), Vector3(0.44, 0.52, 0.12), c_hi, c_lo)
		# Center console & shifter
		_add_box_cw(st, Vector3(0.0, 0.64, 0.08), Vector3(0.18, 0.24, 0.62), c_hi, c_lo)
		_add_cylinder_cw(st, Vector3(0.0, 0.76, 0.18), Vector3(0.0, 0.96, 0.22), 0.018, 0.016, 8, true, true, c_hi)
		_commit_surface(st, m, _get_material(&"cockpit_interior"))
		return m
	)
	_attach_mesh(root, "CockpitInterior", mesh_cockpit)

	# 8. WindshieldFrame (open-frame translucent polycarbonate half-windshield)
	var mesh_glass := _get_or_build(id, &"WindshieldFrame", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_gl := MathGeoScript.pack_vertex_color(0.96, 0.15, 0.05, 0.75)
		_add_tapered_prism_cw(st, 0.44, 0.58, 1.24, 1.20, 1.02, 1.56, 1.24, 1.20, 1.02, 1.06, c_gl, c_gl)
		_commit_surface(st, m, _get_material(&"windshield_glass"))
		return m
	)
	_attach_mesh(root, "WindshieldFrame", mesh_glass)

	# 9. HeadlightLenses (per-instance material_override)
	var mesh_hl := _get_or_build(id, &"HeadlightLenses", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.05, 0.05, 1.0)
		_add_box_cw(st, Vector3(0.50, 0.78, 1.51), Vector3(0.22, 0.10, 0.04), c_em, c_em)
		_add_box_cw(st, Vector3(-0.50, 0.78, 1.51), Vector3(0.22, 0.10, 0.04), c_em, c_em)
		_commit_surface(st, m, _get_material(&"headlight_warm"))
		return m
	)
	var hl_node := _attach_mesh(root, "HeadlightLenses", mesh_hl, Vector3.ZERO, Vector3.ZERO, &"headlight_warm")
	hl_node.set_meta(&"base_emission", 2.6)

	# 10. TaillightBars (per-instance material_override)
	var mesh_tail := _get_or_build(id, &"TaillightBars", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.10, 0.05, 1.0)
		_add_box_cw(st, Vector3(0.60, 0.74, -1.53), Vector3(0.24, 0.09, 0.03), c_em, c_em)
		_add_box_cw(st, Vector3(-0.60, 0.74, -1.53), Vector3(0.24, 0.09, 0.03), c_em, c_em)
		_commit_surface(st, m, _get_material(&"taillight_red"))
		return m
	)
	_attach_mesh(root, "TaillightBars", mesh_tail, Vector3.ZERO, Vector3.ZERO, &"taillight_red")

	# 11. BoostGlow (rear exhaust nitrous pipe glow, per-instance override)
	var mesh_boost := _get_or_build(id, &"BoostGlow", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.10, 0.25, 1.0)
		_add_cylinder_cw(st, Vector3(-0.38, 0.38, -1.56), Vector3(-0.38, 0.38, -1.44), 0.055, 0.055, 10, true, true, c_em)
		_commit_surface(st, m, _get_material(&"boost_glow"))
		return m
	)
	_attach_mesh(root, "BoostGlow", mesh_boost, Vector3.ZERO, Vector3.ZERO, &"boost_glow")

	# 12. SteeringWheel (3-spoke UTV steering wheel)
	_build_steering_wheel(
		root,
		id,
		Vector3(0.34, 0.96, 0.34),
		Vector3(deg_to_rad(-22.0), PI, 0.0),
		0.17,
		3,
		&"boilermaker_gold"
	)

	# 13. DashboardOLED (gold/amber utility telemetry cluster)
	_build_oled_cluster(
		root,
		id,
		Vector3(0.34, 1.03, 0.50),
		Vector3(deg_to_rad(-18.0), PI, 0.0),
		0.30,
		0.11,
		false,
		"DRFT",
		0.0018
	)

	# Standardized Sockets & Damage Smoke Plume
	_add_socket(root, "Socket_CockpitCam", Vector3(0.34, 1.44, -0.06), Vector3(deg_to_rad(-6.0), PI, 0.0))
	_add_socket(root, "Socket_ChasePivot", Vector3(0.0, 1.65, -0.30), Vector3(deg_to_rad(-13.0), PI, 0.0))
	_add_socket(root, "Socket_HeadlightL", Vector3(0.50, 0.78, 1.55), Vector3(deg_to_rad(-7.0), PI, 0.0))
	_add_socket(root, "Socket_HeadlightR", Vector3(-0.50, 0.78, 1.55), Vector3(deg_to_rad(-7.0), PI, 0.0))
	_add_socket(root, "Socket_Exhaust", Vector3(-0.38, 0.38, -1.52), Vector3.ZERO)
	_add_socket(root, "Socket_Driver", Vector3(0.34, 0.62, -0.15), Vector3.ZERO)
	var smoke_origin := _add_socket(root, "DamageSmokeOrigin", Vector3(0.0, 0.98, 1.10), Vector3.ZERO)
	_build_damage_smoke_plume(smoke_origin, id, 0.22)

	return root


# ==============================================================================
# 5. Vehicle 3 — InterceptorEV / PUPD Autonomous Pursuit EV (&"veh_pupd_interceptor")
#    Envelope: 2.02m W x 1.48m H x 4.72m L (includes SirenBar + SirenOmniL/R)
# ==============================================================================

static func _build_interceptor_ev() -> Node3D:
	var root := _make_visual_root(SchemasScript.VEH_PUPD_INTERCEPTOR)
	var id := SchemasScript.VEH_PUPD_INTERCEPTOR

	# 1. LowerChassis (matte-black aero splitter, side skirts & rear diffuser fins)
	var mesh_lower := _get_or_build(id, &"LowerChassis", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.80, 0.62, 0.45, 0.35)
		var c_lo := MathGeoScript.pack_vertex_color(0.46, 0.80, 0.45, 0.35)
		_add_box_cw(st, Vector3(0.0, 0.32, 0.02), Vector3(1.88, 0.22, 4.54), c_hi, c_lo)
		# Front aero splitter lip
		_add_tapered_prism_cw(st, 2.00, 2.38, 1.94, 1.90, 0.20, 0.30, 1.76, 1.72, 0.22, 0.28, c_hi, c_lo)
		# Rear diffuser & vertical strakes
		_add_box_cw(st, Vector3(0.0, 0.28, -2.26), Vector3(1.76, 0.18, 0.22), c_hi, c_lo)
		for fx: float in [-0.52, -0.26, 0.0, 0.26, 0.52]:
			_add_box_cw(st, Vector3(fx, 0.24, -2.30), Vector3(0.03, 0.14, 0.24), c_hi, c_lo)
		_commit_surface(st, m, _get_material(&"pupd_matte_black"))
		return m
	)
	_attach_mesh(root, "LowerChassis", mesh_lower)

	# 2. FrontHoodAndFenders (sculpted matte-black tapered hood + flared fenders)
	var mesh_hood := _get_or_build(id, &"FrontHoodAndFenders", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.95, 0.22, 0.52, 0.0)
		var c_lo := MathGeoScript.pack_vertex_color(0.65, 0.52, 0.52, 0.0)
		_add_tapered_prism_cw(st, 0.78, 2.34, 1.94, 1.78, 0.42, 0.90, 1.84, 1.66, 0.38, 0.64, c_hi, c_lo)
		# Flared front & rear wheel arch haunches
		for sx: float in [-1.0, 1.0]:
			_add_box_cw(st, Vector3(sx * 0.95, 0.72, 1.46), Vector3(0.12, 0.24, 0.88), c_hi, c_lo)
			_add_box_cw(st, Vector3(sx * 0.95, 0.74, -1.42), Vector3(0.12, 0.26, 0.92), c_hi, c_lo)
		# Rear trunk deck
		_add_tapered_prism_cw(st, -2.28, -0.82, 1.86, 1.72, 0.42, 0.88, 1.94, 1.80, 0.42, 0.94, c_hi, c_lo)
		_commit_surface(st, m, _get_material(&"pupd_matte_black"))
		return m
	)
	_attach_mesh(root, "FrontHoodAndFenders", mesh_hood)

	# 3. PursuitPitBumper (heavy steel PUPD push-bar with twin ram uprights)
	var mesh_pit := _get_or_build(id, &"PursuitPitBumper", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_st := MathGeoScript.pack_vertex_color(0.86, 0.58, 0.40, 0.35)
		_add_box_cw(st, Vector3(0.42, 0.52, 2.38), Vector3(0.10, 0.40, 0.14), c_st, c_st)
		_add_box_cw(st, Vector3(-0.42, 0.52, 2.38), Vector3(0.10, 0.40, 0.14), c_st, c_st)
		_add_cylinder_cw(st, Vector3(-0.56, 0.42, 2.40), Vector3(0.56, 0.42, 2.40), 0.032, 0.032, 10, true, true, c_st)
		_add_cylinder_cw(st, Vector3(-0.52, 0.66, 2.39), Vector3(0.52, 0.66, 2.39), 0.032, 0.032, 10, true, true, c_st)
		_commit_surface(st, m, _get_material(&"gunmetal_steel"))
		return m
	)
	_attach_mesh(root, "PursuitPitBumper", mesh_pit)

	# 4. CrispWhiteDoors (glossy PUPD white side doors + razor Boilermaker Gold pursuit stripe)
	var mesh_doors := _get_or_build(id, &"CrispWhiteDoors", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st_w := SurfaceTool.new()
		st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.96, 0.22, 0.30, 0.0)
		var c_lo := MathGeoScript.pack_vertex_color(0.72, 0.48, 0.30, 0.0)
		_add_box_cw(st_w, Vector3(0.95, 0.64, -0.02), Vector3(0.10, 0.52, 1.62), c_hi, c_lo)
		_add_box_cw(st_w, Vector3(-0.95, 0.64, -0.02), Vector3(0.10, 0.52, 1.62), c_hi, c_lo)
		_commit_surface(st_w, m, _get_material(&"pupd_white"))

		var st_g := SurfaceTool.new()
		st_g.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_g := MathGeoScript.pack_vertex_color(0.98, 0.15, 0.35, 0.50)
		_add_box_cw(st_g, Vector3(1.005, 0.72, -0.02), Vector3(0.02, 0.075, 3.60), c_g, c_g)
		_add_box_cw(st_g, Vector3(-1.005, 0.72, -0.02), Vector3(0.02, 0.075, 3.60), c_g, c_g)
		_commit_surface(st_g, m, _get_material(&"boilermaker_gold"))
		return m
	)
	_attach_mesh(root, "CrispWhiteDoors", mesh_doors)

	# 5. FastbackGreenhouse (raked A-pillars, white roof, swept C-pillars & clear panoramic glass)
	var mesh_green := _get_or_build(id, &"FastbackGreenhouse", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		# Roof panel in PUPD crisp white
		var st_rf := SurfaceTool.new()
		st_rf.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_rf := MathGeoScript.pack_vertex_color(0.98, 0.12, 0.40, 0.0)
		_add_tapered_prism_cw(st_rf, -0.96, 0.22, 1.38, 1.32, 1.32, 1.38, 1.36, 1.30, 1.32, 1.38, c_rf, c_rf)
		_commit_surface(st_rf, m, _get_material(&"pupd_white"))

		# Thin raked matte-black A-pillars, B-pillars & fastback C-pillars
		var st_p := SurfaceTool.new()
		st_p.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_p := MathGeoScript.pack_vertex_color(0.86, 0.20, 0.45, 0.35)
		for sx: float in [-1.0, 1.0]:
			_add_cylinder_cw(st_p, Vector3(sx * 0.80, 0.88, 0.82), Vector3(sx * 0.66, 1.35, 0.20), 0.032, 0.028, 8, true, true, c_p)
			_add_cylinder_cw(st_p, Vector3(sx * 0.82, 0.90, -0.92), Vector3(sx * 0.66, 1.35, -0.94), 0.042, 0.036, 8, true, true, c_p)
			_add_cylinder_cw(st_p, Vector3(sx * 0.78, 0.90, -1.86), Vector3(sx * 0.66, 1.34, -0.94), 0.055, 0.042, 8, true, true, c_p)
		_commit_surface(st_p, m, _get_material(&"pupd_matte_black"))

		# Ultra-clear panoramic front & rear glass
		var st_gl := SurfaceTool.new()
		st_gl.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_gl := MathGeoScript.pack_vertex_color(0.96, 0.12, 0.25, 0.75)
		_add_tapered_prism_cw(st_gl, 0.22, 0.80, 1.30, 1.26, 1.33, 1.35, 1.54, 1.50, 0.90, 0.92, c_gl, c_gl)
		_add_tapered_prism_cw(st_gl, -1.82, -0.96, 1.48, 1.44, 0.90, 0.92, 1.30, 1.26, 1.33, 1.35, c_gl, c_gl)
		_commit_surface(st_gl, m, _get_material(&"windshield_glass"))
		return m
	)
	_attach_mesh(root, "FastbackGreenhouse", mesh_green)

	# 6. RearSpoiler (twin-pylon carbon pursuit wing)
	var mesh_wing := _get_or_build(id, &"RearSpoiler", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.94, 0.18, 0.50, 0.35)
		var c_lo := MathGeoScript.pack_vertex_color(0.65, 0.30, 0.50, 0.35)
		_add_box_cw(st, Vector3(0.0, 1.12, -2.06), Vector3(1.82, 0.05, 0.24), c_hi, c_lo)
		_add_box_cw(st, Vector3(0.91, 1.12, -2.06), Vector3(0.03, 0.16, 0.28), c_hi, c_lo)
		_add_box_cw(st, Vector3(-0.91, 1.12, -2.06), Vector3(0.03, 0.16, 0.28), c_hi, c_lo)
		_add_box_cw(st, Vector3(0.54, 0.99, -2.04), Vector3(0.04, 0.22, 0.14), c_hi, c_lo)
		_add_box_cw(st, Vector3(-0.54, 0.99, -2.04), Vector3(0.04, 0.22, 0.14), c_hi, c_lo)
		_commit_surface(st, m, _get_material(&"obsidian_body"))
		return m
	)
	_attach_mesh(root, "RearSpoiler", mesh_wing)

	# 7. HeadlightLenses (angled xenon LED lightblades, per-instance override)
	var mesh_hl := _get_or_build(id, &"HeadlightLenses", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.05, 0.40, 1.0)
		_add_box_cw(st, Vector3(0.68, 0.64, 2.34), Vector3(0.36, 0.075, 0.05), c_em, c_em)
		_add_box_cw(st, Vector3(-0.68, 0.64, 2.34), Vector3(0.36, 0.075, 0.05), c_em, c_em)
		_commit_surface(st, m, _get_material(&"headlight_led"))
		return m
	)
	var hl_node := _attach_mesh(root, "HeadlightLenses", mesh_hl, Vector3.ZERO, Vector3.ZERO, &"headlight_led")
	hl_node.set_meta(&"base_emission", 2.5)

	# 8. TaillightBars (full-width crimson LED rear blade, per-instance override)
	var mesh_tail := _get_or_build(id, &"TaillightBars", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.08, 0.30, 1.0)
		_add_box_cw(st, Vector3(0.0, 0.78, -2.295), Vector3(1.72, 0.07, 0.04), c_em, c_em)
		_commit_surface(st, m, _get_material(&"taillight_red"))
		return m
	)
	_attach_mesh(root, "TaillightBars", mesh_tail, Vector3.ZERO, Vector3.ZERO, &"taillight_red")

	# 9. BoostGlow (rear diffuser EV overcharge strip, per-instance override)
	var mesh_boost := _get_or_build(id, &"BoostGlow", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.10, 0.50, 1.0)
		_add_box_cw(st, Vector3(0.0, 0.30, -2.35), Vector3(0.90, 0.045, 0.04), c_em, c_em)
		_commit_surface(st, m, _get_material(&"boost_glow"))
		return m
	)
	_attach_mesh(root, "BoostGlow", mesh_boost, Vector3.ZERO, Vector3.ZERO, &"boost_glow")

	# 10. CockpitInterior (wrap-around carbon dash + sport seats)
	var mesh_cockpit := _get_or_build(id, &"CockpitInterior", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.80, 0.15, 0.30, 0.35)
		var c_lo := MathGeoScript.pack_vertex_color(0.48, 0.30, 0.30, 0.35)
		_add_box_cw(st, Vector3(0.0, 0.78, 0.56), Vector3(1.56, 0.24, 0.42), c_hi, c_lo)
		for sx: float in [0.40, -0.40]:
			_add_box_cw(st, Vector3(sx, 0.48, -0.22), Vector3(0.48, 0.14, 0.52), c_hi, c_lo)
			_add_box_cw(st, Vector3(sx, 0.80, -0.46), Vector3(0.46, 0.54, 0.12), c_hi, c_lo)
		_add_box_cw(st, Vector3(0.0, 0.56, -0.05), Vector3(0.24, 0.24, 0.90), c_hi, c_lo)
		_commit_surface(st, m, _get_material(&"cockpit_interior"))
		return m
	)
	_attach_mesh(root, "CockpitInterior", mesh_cockpit)

	# 11. SirenBar (sleek roof bar + Blue/Red emissives with per-instance override + OmniLight3Ds)
	var siren_bar := Node3D.new()
	siren_bar.name = "SirenBar"
	siren_bar.position = Vector3(0.0, 1.42, -0.18)
	root.add_child(siren_bar)

	var mesh_siren_housing := _get_or_build(id, &"SirenHousing", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_sh := MathGeoScript.pack_vertex_color(0.90, 0.15, 0.72, 0.35)
		_add_box_cw(st, Vector3(0.0, 0.0, 0.0), Vector3(1.18, 0.075, 0.24), c_sh, c_sh)
		_commit_surface(st, m, _get_material(&"obsidian_body"))

		var st_lidar := SurfaceTool.new()
		st_lidar.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_ld := MathGeoScript.pack_vertex_color(0.98, 0.10, 0.85, 1.0)
		_add_cylinder_cw(st_lidar, Vector3(0.0, 0.03, 0.0), Vector3(0.0, 0.10, 0.0), 0.075, 0.068, 12, true, true, c_ld)
		_commit_surface(st_lidar, m, _get_material(&"gold_hdr"))
		return m
	)
	_attach_mesh(siren_bar, "SirenHousing", mesh_siren_housing)

	var mesh_siren_l := _get_or_build(id, &"SirenLightL", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.05, 0.80, 1.0)
		_add_box_cw(st, Vector3(0.32, 0.015, 0.0), Vector3(0.42, 0.072, 0.22), c_em, c_em)
		_commit_surface(st, m, _get_material(&"siren_blue"))
		return m
	)
	_attach_mesh(siren_bar, "SirenLightL", mesh_siren_l, Vector3.ZERO, Vector3.ZERO, &"siren_blue")

	var mesh_siren_r := _get_or_build(id, &"SirenLightR", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.05, 0.80, 1.0)
		_add_box_cw(st, Vector3(-0.32, 0.015, 0.0), Vector3(0.42, 0.072, 0.22), c_em, c_em)
		_commit_surface(st, m, _get_material(&"siren_red"))
		return m
	)
	_attach_mesh(siren_bar, "SirenLightR", mesh_siren_r, Vector3.ZERO, Vector3.ZERO, &"siren_red")

	var omni_l := OmniLight3D.new()
	omni_l.name = "SirenOmniL"
	omni_l.position = Vector3(0.34, 0.12, 0.0)
	omni_l.light_color = Color(0.063, 0.439, 1.0)
	omni_l.omni_range = 14.0
	omni_l.light_energy = 0.0
	omni_l.shadow_enabled = false
	omni_l.distance_fade_enabled = true
	omni_l.distance_fade_begin = 45.0
	omni_l.distance_fade_length = 20.0
	omni_l.light_volumetric_fog_energy = 0.25
	omni_l.light_cull_mask = WORLD_LIGHT_CULL_MASK
	siren_bar.add_child(omni_l)

	var omni_r := OmniLight3D.new()
	omni_r.name = "SirenOmniR"
	omni_r.position = Vector3(-0.34, 0.12, 0.0)
	omni_r.light_color = Color(1.0, 0.094, 0.188)
	omni_r.omni_range = 14.0
	omni_r.light_energy = 0.0
	omni_r.shadow_enabled = false
	omni_r.distance_fade_enabled = true
	omni_r.distance_fade_begin = 45.0
	omni_r.distance_fade_length = 20.0
	omni_r.light_volumetric_fog_energy = 0.25
	omni_r.light_cull_mask = WORLD_LIGHT_CULL_MASK
	siren_bar.add_child(omni_r)

	# 12. SteeringWheel (pursuit sports wheel with cyan top accent)
	_build_steering_wheel(
		root,
		id,
		Vector3(0.40, 0.84, 0.22),
		Vector3(deg_to_rad(-20.0), PI, 0.0),
		0.165,
		3,
		&"oled_cyan"
	)

	# 13. DashboardOLED (cyan/gold pursuit telemetry cluster)
	_build_oled_cluster(
		root,
		id,
		Vector3(0.40, 0.91, 0.44),
		Vector3(deg_to_rad(-18.0), PI, 0.0),
		0.34,
		0.12,
		true,
		"SRN",
		0.0019
	)

	# Standardized Sockets & Damage Smoke Plume
	_add_socket(root, "Socket_CockpitCam", Vector3(0.40, 1.16, -0.18), Vector3(deg_to_rad(-4.5), PI, 0.0))
	_add_socket(root, "Socket_ChasePivot", Vector3(0.0, 1.55, -0.45), Vector3(deg_to_rad(-11.0), PI, 0.0))
	_add_socket(root, "Socket_HeadlightL", Vector3(0.72, 0.66, 2.38), Vector3(deg_to_rad(-7.0), PI, 0.0))
	_add_socket(root, "Socket_HeadlightR", Vector3(-0.72, 0.66, 2.38), Vector3(deg_to_rad(-7.0), PI, 0.0))
	_add_socket(root, "Socket_Exhaust", Vector3(0.0, 0.30, -2.34), Vector3.ZERO)
	_add_socket(root, "Socket_Driver", Vector3(0.40, 0.56, -0.28), Vector3.ZERO)
	var smoke_origin := _add_socket(root, "DamageSmokeOrigin", Vector3(0.0, 0.88, 1.65), Vector3.ZERO)
	_build_damage_smoke_plume(smoke_origin, id, 0.25)

	return root


# ==============================================================================
# 6. Vehicle 4 — BoilermakerSpecial Mk-II / VII (&"veh_boilermaker_special")
#    Hero Viewpoint 05 Showcase: 2.48m W x 2.92m H x 6.48m L
# ==============================================================================

static func _build_boilermaker_special() -> Node3D:
	var root := _make_visual_root(SchemasScript.VEH_BOILERMAKER_SPECIAL)
	var id := SchemasScript.VEH_BOILERMAKER_SPECIAL

	# 1. LocomotiveFrame (heavy steel I-beam rail chassis, running boards & gold skirt)
	var mesh_frame := _get_or_build(id, &"LocomotiveFrame", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st_st := SurfaceTool.new()
		st_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.78, 0.62, 0.32, 0.35)
		var c_lo := MathGeoScript.pack_vertex_color(0.44, 0.82, 0.32, 0.35)
		_add_box_cw(st_st, Vector3(0.0, 0.56, 0.04), Vector3(2.14, 0.36, 5.44), c_hi, c_lo)
		# Side running boards
		_add_box_cw(st_st, Vector3(1.12, 0.76, 0.10), Vector3(0.24, 0.08, 5.36), c_hi, c_lo)
		_add_box_cw(st_st, Vector3(-1.12, 0.76, 0.10), Vector3(0.24, 0.08, 5.36), c_hi, c_lo)
		# Rear armored bumper
		_add_box_cw(st_st, Vector3(0.0, 0.66, -2.74), Vector3(2.38, 0.26, 0.18), c_hi, c_lo)
		_commit_surface(st_st, m, _get_material(&"gunmetal_steel"))

		var st_gld := SurfaceTool.new()
		st_gld.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_g := MathGeoScript.pack_vertex_color(0.95, 0.32, 0.25, 0.50)
		_add_box_cw(st_gld, Vector3(1.245, 0.76, 0.10), Vector3(0.03, 0.09, 5.32), c_g, c_g)
		_add_box_cw(st_gld, Vector3(-1.245, 0.76, 0.10), Vector3(0.03, 0.09, 5.32), c_g, c_g)
		_commit_surface(st_gld, m, _get_material(&"boilermaker_gold"))
		return m
	)
	_attach_mesh(root, "LocomotiveFrame", mesh_frame)

	# 2. BoilerCyl (24-seg horizontal locomotive boiler + domed smokebox + glowing Gold "P" medallion)
	var mesh_boiler := _get_or_build(id, &"BoilerCyl", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st_ob := SurfaceTool.new()
		st_ob.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_ob := MathGeoScript.pack_vertex_color(0.92, 0.28, 0.42, 0.0)
		# Main horizontal cylinder (crown at Y = 1.34 + 0.62 = 1.96m, cleanly below cockpit sightline!)
		_add_cylinder_cw(st_ob, Vector3(0.0, 1.34, 0.48), Vector3(0.0, 1.34, 2.68), 0.62, 0.62, 24, true, true, c_ob)
		# Tapered domed smokebox front nose
		_add_cylinder_cw(st_ob, Vector3(0.0, 1.34, 2.68), Vector3(0.0, 1.34, 2.82), 0.58, 0.44, 20, false, true, c_ob)
		# Boiler saddle support onto frame
		_add_box_cw(st_ob, Vector3(0.0, 0.90, 1.60), Vector3(1.12, 0.40, 2.08), c_ob, MathGeoScript.pack_vertex_color(0.54, 0.62, 0.42, 0.0))
		_commit_surface(st_ob, m, _get_material(&"obsidian_body"))

		# Glowing Gold "P" crest medallion on front smokebox door
		var st_crest := SurfaceTool.new()
		st_crest.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.08, 0.30, 1.0)
		_add_cylinder_cw(st_crest, Vector3(0.0, 1.34, 2.81), Vector3(0.0, 1.34, 2.86), 0.24, 0.22, 14, true, true, c_em)
		_commit_surface(st_crest, m, _get_material(&"gold_hdr"))
		return m
	)
	_attach_mesh(root, "BoilerCyl", mesh_boiler)

	# 3. BrassBoilerBands (4 gleaming circumferential brass rings + handrails)
	var mesh_bands := _get_or_build(id, &"BrassBoilerBands", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_br := MathGeoScript.pack_vertex_color(0.98, 0.18, 0.20, 0.50)
		for bz: float in [0.72, 1.34, 1.96, 2.54]:
			_add_torus_cw(st, Vector3(0.0, 1.34, bz), Vector3(0.0, 0.0, 1.0), 0.635, 0.028, 22, 8, c_br)
		# Brass side handrails along boiler flanks
		_add_cylinder_cw(st, Vector3(0.68, 1.62, 0.52), Vector3(0.68, 1.62, 2.66), 0.022, 0.022, 8, true, true, c_br)
		_add_cylinder_cw(st, Vector3(-0.68, 1.62, 0.52), Vector3(-0.68, 1.62, 2.66), 0.022, 0.022, 8, true, true, c_br)
		_commit_surface(st, m, _get_material(&"polished_brass"))
		return m
	)
	_attach_mesh(root, "BrassBoilerBands", mesh_bands)

	# 4. Smokestack (tall flared locomotive stack with polished brass crown lip)
	var mesh_stack := _get_or_build(id, &"Smokestack", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st_ob := SurfaceTool.new()
		st_ob.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_st := MathGeoScript.pack_vertex_color(0.88, 0.68, 0.35, 0.0)
		_add_cylinder_cw(st_ob, Vector3(0.0, 1.88, 2.28), Vector3(0.0, 2.52, 2.28), 0.20, 0.21, 16, true, false, c_st)
		_add_cylinder_cw(st_ob, Vector3(0.0, 2.52, 2.28), Vector3(0.0, 2.86, 2.28), 0.21, 0.29, 16, false, true, c_st)
		_commit_surface(st_ob, m, _get_material(&"obsidian_body"))

		var st_br := SurfaceTool.new()
		st_br.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_br := MathGeoScript.pack_vertex_color(0.98, 0.22, 0.15, 0.50)
		_add_torus_cw(st_br, Vector3(0.0, 2.86, 2.28), Vector3(0.0, 1.0, 0.0), 0.295, 0.032, 18, 8, c_br)
		_commit_surface(st_br, m, _get_material(&"polished_brass"))
		return m
	)
	_attach_mesh(root, "Smokestack", mesh_stack)

	# 5. LocomotiveBell & TrainHornCluster (brass yoke + flared bell + 4-chime horn trumpets)
	var mesh_bell := _get_or_build(id, &"LocomotiveBell", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_br := MathGeoScript.pack_vertex_color(0.98, 0.16, 0.10, 0.50)
		# Bell yoke pillars
		_add_cylinder_cw(st, Vector3(0.18, 1.92, 1.52), Vector3(0.18, 2.34, 1.52), 0.026, 0.022, 8, true, true, c_br)
		_add_cylinder_cw(st, Vector3(-0.18, 1.92, 1.52), Vector3(-0.18, 2.34, 1.52), 0.026, 0.022, 8, true, true, c_br)
		_add_cylinder_cw(st, Vector3(-0.20, 2.34, 1.52), Vector3(0.20, 2.34, 1.52), 0.022, 0.022, 8, true, true, c_br)
		# Flared brass locomotive bell
		_add_cylinder_cw(st, Vector3(0.0, 2.04, 1.52), Vector3(0.0, 2.28, 1.52), 0.16, 0.08, 14, true, true, c_br)
		# Steam dome behind bell
		_add_cylinder_cw(st, Vector3(0.0, 1.90, 0.96), Vector3(0.0, 2.22, 0.96), 0.24, 0.20, 14, true, true, c_br)
		# 4-Chime B-Maj-6 Railroad Horn Cluster mounted on cab brow
		var horn_specs: Array = [
			[Vector3(0.32, 2.74, 0.20), 0.36],
			[Vector3(0.12, 2.74, 0.22), 0.44],
			[Vector3(-0.12, 2.74, 0.22), 0.40],
			[Vector3(-0.32, 2.74, 0.20), 0.32],
		]
		for hs: Variant in horn_specs:
			var hp: Vector3 = hs[0]
			var hl_len: float = float(hs[1])
			_add_cylinder_cw(st, hp, hp + Vector3(0.0, 0.0, hl_len), 0.032, 0.068, 10, true, true, c_br)
		_commit_surface(st, m, _get_material(&"polished_brass"))
		return m
	)
	_attach_mesh(root, "LocomotiveBell", mesh_bell)

	# 6. CowcatcherVisual (massive slanted steel wedge plow + 11 cylindrical ram bars + flared wings)
	#    Extends to Z = +3.72m; left wing at X = +0.92..+1.22, Y = 1.18..1.24 is visible from CockpitCam!
	var mesh_plow := _get_or_build(id, &"CowcatcherVisual", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st_st := SurfaceTool.new()
		st_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.86, 0.65, 0.30, 0.35)
		var c_lo := MathGeoScript.pack_vertex_color(0.50, 0.85, 0.30, 0.35)
		# Heavy upper bumper beam
		_add_box_cw(st_st, Vector3(0.0, 1.06, 2.78), Vector3(2.44, 0.22, 0.24), c_hi, c_lo)
		# Slanted armored wedge core
		_add_tapered_prism_cw(st_st, 2.74, 3.72, 2.40, 2.28, 0.36, 0.96, 0.32, 0.24, 0.34, 0.88, c_hi, c_lo)
		# Flared steel side ram-wings (explicitly visible past boiler flank in Viewpoint 05!)
		_add_tapered_prism_cw(st_st, 2.76, 3.36, 0.26, 0.22, 0.86, 1.24, 0.16, 0.12, 0.66, 1.16, c_hi, c_lo, 1.08)
		_add_tapered_prism_cw(st_st, 2.76, 3.36, 0.26, 0.22, 0.86, 1.24, 0.16, 0.12, 0.66, 1.16, c_hi, c_lo, -1.08)
		# 11 individual cylindrical steel cowcatcher ram bars
		for i: int in range(11):
			var frac: float = (float(i) / 10.0) * 2.0 - 1.0  # -1.0 .. +1.0
			var bx_top: float = frac * 1.12
			var bx_bot: float = frac * 1.14
			var bz_bot: float = 3.72 - absf(frac) * 0.78
			_add_cylinder_cw(
				st_st,
				Vector3(bx_top, 1.04, 2.84),
				Vector3(bx_bot, 0.38, bz_bot),
				0.036,
				0.038,
				8,
				true,
				true,
				c_hi
			)
		_commit_surface(st_st, m, _get_material(&"gunmetal_steel"))

		# Boilermaker Gold hazard stripe across upper cowcatcher beam + wing tips
		var st_gld := SurfaceTool.new()
		st_gld.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_g := MathGeoScript.pack_vertex_color(0.96, 0.35, 0.20, 0.50)
		_add_box_cw(st_gld, Vector3(0.0, 1.17, 2.86), Vector3(2.44, 0.06, 0.12), c_g, c_g)
		_add_box_cw(st_gld, Vector3(1.08, 1.24, 3.06), Vector3(0.18, 0.045, 0.56), c_g, c_g)
		_add_box_cw(st_gld, Vector3(-1.08, 1.24, 3.06), Vector3(0.18, 0.045, 0.56), c_g, c_g)
		_commit_surface(st_gld, m, _get_material(&"boilermaker_gold"))
		return m
	)
	_attach_mesh(root, "CowcatcherVisual", mesh_plow)

	# 7. LocomotiveCab (riveted Obsidian Black cab, Old Gold inlays, glowing "P" crests, roof & windshield)
	var mesh_cab := _get_or_build(id, &"LocomotiveCab", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st_ob := SurfaceTool.new()
		st_ob.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.92, 0.22, 0.38, 0.0)
		var c_lo := MathGeoScript.pack_vertex_color(0.56, 0.52, 0.38, 0.0)
		# Lower cab sidewalls & rear armored tender bulkhead (leaving panoramic upper greenhouse open)
		_add_box_cw(st_ob, Vector3(1.06, 1.32, -1.04), Vector3(0.14, 1.18, 3.04), c_hi, c_lo)
		_add_box_cw(st_ob, Vector3(-1.06, 1.32, -1.04), Vector3(0.14, 1.18, 3.04), c_hi, c_lo)
		_add_box_cw(st_ob, Vector3(0.0, 1.32, 0.44), Vector3(2.14, 1.12, 0.14), c_hi, c_lo)
		_add_box_cw(st_ob, Vector3(0.0, 1.66, -2.54), Vector3(2.18, 1.88, 0.18), c_hi, c_lo)
		# Thin corner windshield & side-window pillars
		for sx: float in [-1.04, 1.04]:
			_add_box_cw(st_ob, Vector3(sx, 2.26, 0.42), Vector3(0.09, 0.76, 0.10), c_hi, c_lo)
			_add_box_cw(st_ob, Vector3(sx, 2.26, -0.82), Vector3(0.10, 0.76, 0.14), c_hi, c_lo)
			_add_box_cw(st_ob, Vector3(sx, 2.26, -2.44), Vector3(0.12, 0.76, 0.18), c_hi, c_lo)
		# Overhanging locomotive cab roof visor (Y = 2.64..2.74, Z = -2.68..+0.62)
		_add_tapered_prism_cw(st_ob, -2.68, 0.62, 2.34, 2.16, 2.64, 2.74, 2.34, 2.16, 2.64, 2.74, c_hi, c_lo)
		_commit_surface(st_ob, m, _get_material(&"obsidian_body"))

		# Old Gold cab beltline trim & brass roof visor trim
		var st_gld := SurfaceTool.new()
		st_gld.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_g := MathGeoScript.pack_vertex_color(0.96, 0.20, 0.25, 0.50)
		_add_box_cw(st_gld, Vector3(1.14, 1.56, -1.04), Vector3(0.03, 0.14, 2.98), c_g, c_g)
		_add_box_cw(st_gld, Vector3(-1.14, 1.56, -1.04), Vector3(0.03, 0.14, 2.98), c_g, c_g)
		_add_box_cw(st_gld, Vector3(0.0, 2.68, 0.63), Vector3(2.34, 0.06, 0.04), c_g, c_g)
		_commit_surface(st_gld, m, _get_material(&"boilermaker_gold"))

		# Glowing HDR Gold Purdue "P" emblem plates on both cab flanks
		var st_em := SurfaceTool.new()
		st_em.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.06, 0.20, 1.0)
		_add_box_cw(st_em, Vector3(1.15, 1.32, -0.36), Vector3(0.03, 0.36, 0.42), c_em, c_em)
		_add_box_cw(st_em, Vector3(-1.15, 1.32, -0.36), Vector3(0.03, 0.36, 0.42), c_em, c_em)
		_commit_surface(st_em, m, _get_material(&"gold_hdr"))

		# Ultra-clear wet panoramic locomotive windshield glass (alpha 0.13)
		var st_gl := SurfaceTool.new()
		st_gl.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_gl := MathGeoScript.pack_vertex_color(0.96, 0.15, 0.10, 0.75)
		_add_box_cw(st_gl, Vector3(0.0, 2.26, 0.43), Vector3(2.00, 0.74, 0.03), c_gl, c_gl)
		_commit_surface(st_gl, m, _get_material(&"windshield_glass"))
		return m
	)
	_attach_mesh(root, "LocomotiveCab", mesh_cab)

	# 8. HeadlightLenses (oversized brass-bezeled twin headlamps + boiler brow lamp)
	var mesh_hl := _get_or_build(id, &"HeadlightLenses", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st_em := SurfaceTool.new()
		st_em.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.05, 0.10, 1.0)
		_add_cylinder_cw(st_em, Vector3(0.88, 1.38, 2.66), Vector3(0.88, 1.38, 2.78), 0.17, 0.17, 14, true, true, c_em)
		_add_cylinder_cw(st_em, Vector3(-0.88, 1.38, 2.66), Vector3(-0.88, 1.38, 2.78), 0.17, 0.17, 14, true, true, c_em)
		_add_cylinder_cw(st_em, Vector3(0.0, 2.08, 2.60), Vector3(0.0, 2.08, 2.74), 0.15, 0.15, 14, true, true, c_em)
		_commit_surface(st_em, m, _get_material(&"headlight_warm"))
		return m
	)
	var hl_node := _attach_mesh(root, "HeadlightLenses", mesh_hl, Vector3.ZERO, Vector3.ZERO, &"headlight_warm")
	hl_node.set_meta(&"base_emission", 2.6)

	# 9. HeadlightBezels (polished brass locomotive headlamp housings)
	var mesh_bezels := _get_or_build(id, &"HeadlightBezels", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_br := MathGeoScript.pack_vertex_color(0.96, 0.22, 0.15, 0.50)
		_add_cylinder_cw(st, Vector3(0.88, 1.38, 2.48), Vector3(0.88, 1.38, 2.72), 0.20, 0.21, 14, true, false, c_br)
		_add_cylinder_cw(st, Vector3(-0.88, 1.38, 2.48), Vector3(-0.88, 1.38, 2.72), 0.20, 0.21, 14, true, false, c_br)
		_add_cylinder_cw(st, Vector3(0.0, 2.08, 2.42), Vector3(0.0, 2.08, 2.68), 0.18, 0.19, 14, true, false, c_br)
		_commit_surface(st, m, _get_material(&"polished_brass"))
		return m
	)
	_attach_mesh(root, "HeadlightBezels", mesh_bezels)

	# 10. CockpitInterior (brass-trimmed instrument desk, twin bench seats, brass throttle quadrant)
	var mesh_cockpit := _get_or_build(id, &"CockpitInterior", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_hi := MathGeoScript.pack_vertex_color(0.82, 0.18, 0.20, 0.35)
		var c_lo := MathGeoScript.pack_vertex_color(0.50, 0.34, 0.20, 0.35)
		# Instrument desk
		_add_box_cw(st, Vector3(0.0, 1.60, 0.24), Vector3(1.94, 0.44, 0.36), c_hi, c_lo)
		# Cab floor
		_add_box_cw(st, Vector3(0.0, 0.80, -0.96), Vector3(2.00, 0.12, 2.86), c_hi, c_lo)
		# Driver & co-driver bench seats
		_add_box_cw(st, Vector3(0.0, 1.24, -0.58), Vector3(1.88, 0.18, 0.56), c_hi, c_lo)
		_add_box_cw(st, Vector3(0.0, 1.62, -0.84), Vector3(1.88, 0.62, 0.16), c_hi, c_lo)
		_commit_surface(st, m, _get_material(&"cockpit_interior"))

		# Brass throttle quadrant lever on left of center console
		var st_br := SurfaceTool.new()
		st_br.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_br := MathGeoScript.pack_vertex_color(0.98, 0.12, 0.15, 0.50)
		_add_box_cw(st_br, Vector3(0.06, 1.84, 0.16), Vector3(0.08, 0.12, 0.20), c_br, c_br)
		_add_cylinder_cw(st_br, Vector3(0.06, 1.84, 0.16), Vector3(0.06, 2.04, 0.10), 0.016, 0.022, 8, true, true, c_br)
		_commit_surface(st_br, m, _get_material(&"polished_brass"))
		return m
	)
	_attach_mesh(root, "CockpitInterior", mesh_cockpit)

	# 11. TaillightBars (per-instance material_override)
	var mesh_tail := _get_or_build(id, &"TaillightBars", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.10, 0.10, 1.0)
		_add_box_cw(st, Vector3(0.84, 1.08, -2.65), Vector3(0.34, 0.14, 0.05), c_em, c_em)
		_add_box_cw(st, Vector3(-0.84, 1.08, -2.65), Vector3(0.34, 0.14, 0.05), c_em, c_em)
		_commit_surface(st, m, _get_material(&"taillight_red"))
		return m
	)
	_attach_mesh(root, "TaillightBars", mesh_tail, Vector3.ZERO, Vector3.ZERO, &"taillight_red")

	# 12. BoostGlow (rear dual exhaust nitrous vents, per-instance override)
	var mesh_boost := _get_or_build(id, &"BoostGlow", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.10, 0.30, 1.0)
		_add_cylinder_cw(st, Vector3(0.42, 0.56, -2.84), Vector3(0.42, 0.56, -2.70), 0.09, 0.09, 10, true, true, c_em)
		_add_cylinder_cw(st, Vector3(-0.42, 0.56, -2.84), Vector3(-0.42, 0.56, -2.70), 0.09, 0.09, 10, true, true, c_em)
		_commit_surface(st, m, _get_material(&"boost_glow"))
		return m
	)
	_attach_mesh(root, "BoostGlow", mesh_boost, Vector3.ZERO, Vector3.ZERO, &"boost_glow")

	# 13. SteeringWheel (iconic 4-spoke brass-and-ebony locomotive helm at (+0.48, 1.82, +0.02))
	_build_steering_wheel(
		root,
		id,
		Vector3(0.48, 1.82, 0.02),
		Vector3(deg_to_rad(-22.0), PI, 0.0),
		0.20,
		4,
		&"polished_brass"
	)

	# 14. DashboardOLED (wide brass/amber locomotive cluster at (+0.48, 1.88, +0.20))
	_build_oled_cluster(
		root,
		id,
		Vector3(0.48, 1.88, 0.20),
		Vector3(deg_to_rad(-20.0), PI, 0.0),
		0.38,
		0.14,
		false,
		"HORN",
		0.0022
	)

	# Standardized Sockets (including frustum-verified Viewpoint 05 CockpitCam!) & Smoke Plume
	_add_socket(root, "Socket_CockpitCam", Vector3(0.48, 2.28, -0.46), Vector3(deg_to_rad(-8.5), PI, 0.0))
	_add_socket(root, "Socket_ChasePivot", Vector3(0.0, 2.55, -0.80), Vector3(deg_to_rad(-13.0), PI, 0.0))
	_add_socket(root, "Socket_HeadlightL", Vector3(0.88, 1.38, 2.78), Vector3(deg_to_rad(-7.0), PI, 0.0))
	_add_socket(root, "Socket_HeadlightR", Vector3(-0.88, 1.38, 2.78), Vector3(deg_to_rad(-7.0), PI, 0.0))
	_add_socket(root, "Socket_Exhaust", Vector3(0.0, 0.56, -2.76), Vector3.ZERO)
	_add_socket(root, "Socket_Driver", Vector3(0.48, 1.48, -0.58), Vector3.ZERO)
	_add_socket(root, "SmokestackTop", Vector3(0.0, 2.90, 2.28), Vector3.ZERO)
	var smoke_origin := _add_socket(root, "DamageSmokeOrigin", Vector3(0.0, 2.04, 1.85), Vector3.ZERO)
	_build_damage_smoke_plume(smoke_origin, id, 0.34)

	return root


# ==============================================================================
# 7. Shared Sub-Rig Builders (OLED Cluster, Steering Wheel, Damage Smoke Plume)
# ==============================================================================

static func _build_steering_wheel(
	parent: Node3D,
	spec_id: StringName,
	pos: Vector3,
	rot_rad: Vector3,
	major_r: float,
	spoke_count: int,
	spoke_mat_key: StringName
) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "SteeringWheel"
	pivot.position = pos
	pivot.rotation = rot_rad
	pivot.set_meta(&"steer_axis", &"z")
	pivot.set_meta(&"max_steer_visual_rad", 1.85)
	pivot.set_meta(&"base_rotation", rot_rad)
	parent.add_child(pivot)

	var mesh := _get_or_build(spec_id, &"SteeringWheelMesh", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		# Rim torus (local Z points toward driver) — dark stitched cockpit leather
		var st_rim := SurfaceTool.new()
		st_rim.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_r := MathGeoScript.pack_vertex_color(0.88, 0.15, 0.08, 0.35)
		_add_torus_cw(st_rim, Vector3.ZERO, Vector3.BACK, major_r, 0.019, 24, 10, c_r)
		# Steering column shaft extending forward away from driver (-Z local)
		_add_cylinder_cw(st_rim, Vector3(0.0, 0.0, -0.24), Vector3(0.0, 0.0, 0.01), 0.028, 0.032, 10, true, true, c_r)
		_commit_surface(st_rim, m, _get_material(&"stitched_leather"))

		# Spokes & center hub
		var st_sp := SurfaceTool.new()
		st_sp.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_sp := MathGeoScript.pack_vertex_color(0.96, 0.12, 0.12, 0.50)
		_add_cylinder_cw(st_sp, Vector3(0.0, 0.0, -0.015), Vector3(0.0, 0.0, 0.025), 0.044, 0.036, 12, true, true, c_sp)
		for i: int in range(spoke_count):
			var a: float = (float(i) / float(spoke_count)) * TAU + (PI * 0.25 if spoke_count == 4 else PI * 0.5)
			var dir := Vector3(cos(a), sin(a), 0.0)
			var perp := Vector3(-sin(a), cos(a), 0.0)
			var b := Basis(dir, perp, Vector3.BACK)
			_add_box_cw(
				st_sp,
				dir * (major_r * 0.50),
				Vector3(major_r * 0.92, 0.022, 0.016),
				c_sp,
				c_sp,
				b
			)
		# Top-center alignment marker at +Y on rim
		_add_box_cw(st_sp, Vector3(0.0, major_r, 0.008), Vector3(0.024, 0.036, 0.036), c_sp, c_sp)
		_commit_surface(st_sp, m, _get_material(spoke_mat_key))
		return m
	)
	_attach_mesh(pivot, "SteeringWheelMesh", mesh)
	return pivot


static func _build_oled_cluster(
	parent: Node3D,
	spec_id: StringName,
	pos: Vector3,
	rot_rad: Vector3,
	panel_w: float,
	panel_h: float,
	is_cyan: bool,
	special_tag: String,
	label_pixel_size: float
) -> Node3D:
	var oled := Node3D.new()
	oled.name = "DashboardOLED"
	oled.position = pos
	oled.rotation = rot_rad
	oled.set_meta(&"oled_is_cyan", is_cyan)
	oled.set_meta(&"special_tag", special_tag)
	parent.add_child(oled)

	var bar_mat_key: StringName = &"oled_cyan" if is_cyan else &"oled_amber"

	# Backplane
	var mesh_bp := _get_or_build(spec_id, &"OLEDBackplane", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c := MathGeoScript.pack_vertex_color(0.75, 0.08, 0.15, 0.35)
		_add_box_cw(st, Vector3(0.0, 0.0, 0.0), Vector3(panel_w, panel_h, 0.020), c, c)
		_commit_surface(st, m, _get_material(&"oled_backplane"))
		return m
	)
	_attach_mesh(oled, "OLEDBackplane", mesh_bp)

	# Slim brass/gold outer bezel frame
	var mesh_bz := _get_or_build(spec_id, &"OLEDBezel", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c := MathGeoScript.pack_vertex_color(0.96, 0.10, 0.15, 0.50)
		var t: float = 0.010
		_add_box_cw(st, Vector3(0.0, panel_h * 0.5 + t * 0.5, 0.004), Vector3(panel_w + t * 2.0, t, 0.026), c, c)
		_add_box_cw(st, Vector3(0.0, -panel_h * 0.5 - t * 0.5, 0.004), Vector3(panel_w + t * 2.0, t, 0.026), c, c)
		_add_box_cw(st, Vector3(panel_w * 0.5 + t * 0.5, 0.0, 0.004), Vector3(t, panel_h, 0.026), c, c)
		_add_box_cw(st, Vector3(-panel_w * 0.5 - t * 0.5, 0.0, 0.004), Vector3(t, panel_h, 0.026), c, c)
		_commit_surface(st, m, _get_material(&"polished_brass"))
		return m
	)
	_attach_mesh(oled, "OLEDBezel", mesh_bz)

	# Left-anchored emissive telemetry bars (grow left -> right along local +X)
	var bar_w: float = panel_w * 0.84
	var bar_h: float = maxf(0.008, panel_h * 0.095)
	var mesh_bar := _get_or_build(spec_id, &"OLEDBarUnit", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_em := MathGeoScript.pack_vertex_color(1.0, 0.05, 0.25, 1.0)
		# Spans X in [0.0, bar_w] so scale.x fills cleanly left-to-right!
		_add_box_cw(st, Vector3(bar_w * 0.5, 0.0, 0.0), Vector3(bar_w, bar_h, 0.006), c_em, c_em)
		_commit_surface(st, m, _get_material(bar_mat_key))
		return m
	)

	var left_x: float = -bar_w * 0.5
	var speed_bar := _attach_mesh(oled, "OLEDSpeedBar", mesh_bar, Vector3(left_x, -panel_h * 0.16, 0.013), Vector3.ZERO, bar_mat_key)
	speed_bar.scale.x = 0.05
	var rpm_bar := _attach_mesh(oled, "OLEDRPMBar", mesh_bar, Vector3(left_x, -panel_h * 0.29, 0.013), Vector3.ZERO, bar_mat_key)
	rpm_bar.scale.x = 0.12
	var hull_bar := _attach_mesh(oled, "OLEDHullBar", mesh_bar, Vector3(left_x, -panel_h * 0.41, 0.013), Vector3.ZERO, bar_mat_key)
	hull_bar.scale.x = 1.0

	# Crisp unshaded Label3D facing local +Z (toward driver!)
	var label := Label3D.new()
	label.name = "OLEDLabel"
	label.position = Vector3(0.0, panel_h * 0.18, 0.015)
	label.pixel_size = label_pixel_size
	label.font_size = 22
	label.outline_size = 4
	label.shaded = false
	label.double_sided = false
	label.modulate = Color(0.32, 0.88, 0.96, 1.0) if is_cyan else Color(0.96, 0.78, 0.34, 1.0)
	label.text = "00 MPH  N\nHP 100%  OK"
	oled.add_child(label)

	return oled


static func _build_damage_smoke_plume(smoke_origin: Node3D, spec_id: StringName, base_radius: float) -> Node3D:
	var plume := Node3D.new()
	plume.name = "DamageSmokePlume"
	plume.visible = false
	smoke_origin.add_child(plume)

	var r: float = clampf(base_radius, 0.05, 0.45)
	var mesh_puff := _get_or_build(spec_id, &"DamageSmokePuffMesh", func() -> ArrayMesh:
		var m := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c := MathGeoScript.pack_vertex_color(0.45, 0.90, 0.20, 0.35)
		_add_cylinder_cw(st, Vector3(0.0, -r * 0.55, 0.0), Vector3(0.0, r * 0.55, 0.0), r * 0.72, r * 0.95, 10, true, true, c)
		_commit_surface(st, m, _get_material(&"damage_smoke"))
		return m
	)

	for i: int in range(3):
		var y_off: float = r * (0.45 + float(i) * 0.70)
		var x_off: float = (r * 0.22) * (1.0 if i == 1 else -0.5)
		var puff := _attach_mesh(
			plume,
			"DamageSmokePuff%d" % i,
			mesh_puff,
			Vector3(x_off, y_off, -r * 0.20 * float(i)),
			Vector3.ZERO,
			&"damage_smoke"
		)
		puff.set_meta(&"base_y", y_off)

	return plume


# ==============================================================================
# 8. Node & Cache Helpers
# ==============================================================================

static func _make_visual_root(spec_id: StringName) -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	root.set_meta(&"vehicle_spec_id", spec_id)
	return root


static func _add_socket(parent: Node3D, socket_name: String, pos: Vector3, rot_rad: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = socket_name
	marker.position = pos
	marker.rotation = rot_rad
	parent.add_child(marker)
	return marker


static func _attach_mesh(
	parent: Node3D,
	node_name: String,
	mesh: ArrayMesh,
	pos: Vector3 = Vector3.ZERO,
	rot_rad: Vector3 = Vector3.ZERO,
	per_instance_mat_key: StringName = &""
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot_rad
	if per_instance_mat_key != &"":
		var dup_mat := _get_material(per_instance_mat_key).duplicate() as StandardMaterial3D
		dup_mat.vertex_color_use_as_albedo = false
		dup_mat.resource_local_to_scene = true
		mi.material_override = dup_mat
	parent.add_child(mi)
	return mi


static func _get_or_build(spec_id: StringName, part_name: StringName, builder: Callable) -> ArrayMesh:
	var key := StringName("%s::%s" % [String(spec_id), String(part_name)])
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var mesh: ArrayMesh = builder.call() as ArrayMesh
	_mesh_cache[key] = mesh
	return mesh


static func _commit_surface(st: SurfaceTool, mesh: ArrayMesh, mat: StandardMaterial3D) -> void:
	var surf_idx: int = mesh.get_surface_count()
	st.commit(mesh)
	if mesh.get_surface_count() > surf_idx and mat != null:
		mesh.surface_set_material(surf_idx, mat)


# ==============================================================================
# 9. Verified CW Outward Procedural Primitive Suite (Godot 4.6.3 cull_back)
#    Outward normal of triangle (v0, v1, v2) is normalize((v2 - v0).cross(v1 - v0)).
# ==============================================================================

static func _push_vert(st: SurfaceTool, pos: Vector3, norm: Vector3, col: Color, uv: Vector2) -> void:
	st.set_normal(norm)
	st.set_color(col)
	st.set_uv(uv)
	st.add_vertex(pos)


static func _emit_tri_cw(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	expected_out_n: Vector3,
	c0: Color,
	c1: Color,
	c2: Color,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	smooth_n0: Vector3 = Vector3.ZERO,
	smooth_n1: Vector3 = Vector3.ZERO,
	smooth_n2: Vector3 = Vector3.ZERO
) -> void:
	var cross_n: Vector3 = (v2 - v0).cross(v1 - v0)
	if cross_n.length_squared() <= MathGeoScript.AREA_EPSILON:
		return
	var flip: bool = expected_out_n.length_squared() > MathGeoScript.AREA_EPSILON and cross_n.dot(expected_out_n) < 0.0
	var flat_n: Vector3 = (-cross_n if flip else cross_n).normalized()

	var n0: Vector3 = smooth_n0.normalized() if smooth_n0.length_squared() > MathGeoScript.AREA_EPSILON else flat_n
	var n1: Vector3 = smooth_n1.normalized() if smooth_n1.length_squared() > MathGeoScript.AREA_EPSILON else flat_n
	var n2: Vector3 = smooth_n2.normalized() if smooth_n2.length_squared() > MathGeoScript.AREA_EPSILON else flat_n

	# Guarantee smooth normals stay strictly aligned with outward geometric face normal
	if n0.dot(flat_n) <= 0.05:
		n0 = flat_n
	if n1.dot(flat_n) <= 0.05:
		n1 = flat_n
	if n2.dot(flat_n) <= 0.05:
		n2 = flat_n

	if flip:
		_push_vert(st, v0, n0, c0, uv0)
		_push_vert(st, v2, n2, c2, uv2)
		_push_vert(st, v1, n1, c1, uv1)
	else:
		_push_vert(st, v0, n0, c0, uv0)
		_push_vert(st, v1, n1, c1, uv1)
		_push_vert(st, v2, n2, c2, uv2)


static func _emit_quad_cw(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	expected_out_n: Vector3,
	ca: Color,
	cb: Color,
	cc: Color,
	cd: Color,
	na: Vector3 = Vector3.ZERO,
	nb: Vector3 = Vector3.ZERO,
	nc: Vector3 = Vector3.ZERO,
	nd: Vector3 = Vector3.ZERO
) -> void:
	_emit_tri_cw(st, a, b, c, expected_out_n, ca, cb, cc, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), na, nb, nc)
	_emit_tri_cw(st, a, c, d, expected_out_n, ca, cc, cd, Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), na, nc, nd)


static func _add_box_cw(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	col_top: Color,
	col_bot: Color,
	basis: Basis = Basis.IDENTITY
) -> void:
	var h: Vector3 = size * 0.5
	var p_nnn: Vector3 = center + basis * Vector3(-h.x, -h.y, -h.z)
	var p_pnn: Vector3 = center + basis * Vector3(h.x, -h.y, -h.z)
	var p_ppn: Vector3 = center + basis * Vector3(h.x, h.y, -h.z)
	var p_npn: Vector3 = center + basis * Vector3(-h.x, h.y, -h.z)
	var p_nnp: Vector3 = center + basis * Vector3(-h.x, -h.y, h.z)
	var p_pnp: Vector3 = center + basis * Vector3(h.x, -h.y, h.z)
	var p_ppp: Vector3 = center + basis * Vector3(h.x, h.y, h.z)
	var p_npp: Vector3 = center + basis * Vector3(-h.x, h.y, h.z)

	var nx: Vector3 = basis.x.normalized()
	var ny: Vector3 = basis.y.normalized()
	var nz: Vector3 = basis.z.normalized()

	# +Z (Front), -Z (Rear), +X (Left), -X (Right), +Y (Top), -Y (Bottom)
	_emit_quad_cw(st, p_nnp, p_npp, p_ppp, p_pnp, nz, col_bot, col_top, col_top, col_bot)
	_emit_quad_cw(st, p_pnn, p_ppn, p_npn, p_nnn, -nz, col_bot, col_top, col_top, col_bot)
	_emit_quad_cw(st, p_pnp, p_ppp, p_ppn, p_pnn, nx, col_bot, col_top, col_top, col_bot)
	_emit_quad_cw(st, p_nnn, p_npn, p_npp, p_nnp, -nx, col_bot, col_top, col_top, col_bot)
	_emit_quad_cw(st, p_npn, p_ppn, p_ppp, p_npp, ny, col_top, col_top, col_top, col_top)
	_emit_quad_cw(st, p_nnp, p_pnp, p_pnn, p_nnn, -ny, col_bot, col_bot, col_bot, col_bot)


static func _add_tapered_prism_cw(
	st: SurfaceTool,
	z0: float,
	z1: float,
	bot_w0: float,
	top_w0: float,
	y_bot0: float,
	y_top0: float,
	bot_w1: float,
	top_w1: float,
	y_bot1: float,
	y_top1: float,
	col_top: Color,
	col_bot: Color,
	x_offset: float = 0.0
) -> void:
	var bl0 := Vector3(x_offset + bot_w0 * 0.5, y_bot0, z0)
	var br0 := Vector3(x_offset - bot_w0 * 0.5, y_bot0, z0)
	var tl0 := Vector3(x_offset + top_w0 * 0.5, y_top0, z0)
	var tr0 := Vector3(x_offset - top_w0 * 0.5, y_top0, z0)

	var bl1 := Vector3(x_offset + bot_w1 * 0.5, y_bot1, z1)
	var br1 := Vector3(x_offset - bot_w1 * 0.5, y_bot1, z1)
	var tl1 := Vector3(x_offset + top_w1 * 0.5, y_top1, z1)
	var tr1 := Vector3(x_offset - top_w1 * 0.5, y_top1, z1)

	var center: Vector3 = (bl0 + br0 + tl0 + tr0 + bl1 + br1 + tl1 + tr1) * 0.125

	# Rear face (z0)
	_emit_quad_cw(st, bl0, tl0, tr0, br0, ((bl0 + tl0 + tr0 + br0) * 0.25 - center).normalized(), col_bot, col_top, col_top, col_bot)
	# Front face (z1)
	_emit_quad_cw(st, br1, tr1, tl1, bl1, ((br1 + tr1 + tl1 + bl1) * 0.25 - center).normalized(), col_bot, col_top, col_top, col_bot)
	# Left face (+X)
	_emit_quad_cw(st, bl1, tl1, tl0, bl0, ((bl1 + tl1 + tl0 + bl0) * 0.25 - center).normalized(), col_bot, col_top, col_top, col_bot)
	# Right face (-X)
	_emit_quad_cw(st, br0, tr0, tr1, br1, ((br0 + tr0 + tr1 + br1) * 0.25 - center).normalized(), col_bot, col_top, col_top, col_bot)
	# Top face (+Y)
	_emit_quad_cw(st, tr0, tl0, tl1, tr1, ((tr0 + tl0 + tl1 + tr1) * 0.25 - center).normalized(), col_top, col_top, col_top, col_top)
	# Bottom face (-Y)
	_emit_quad_cw(st, br1, bl1, bl0, br0, ((br1 + bl1 + bl0 + br0) * 0.25 - center).normalized(), col_bot, col_bot, col_bot, col_bot)


static func _make_orthonormal_uv(axis: Vector3) -> Array[Vector3]:
	var ref_vec: Vector3 = Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
	var u: Vector3 = ref_vec.cross(axis).normalized()
	var v: Vector3 = axis.cross(u).normalized()
	return [u, v]


static func _add_cylinder_cw(
	st: SurfaceTool,
	p_start: Vector3,
	p_end: Vector3,
	r_start: float,
	r_end: float,
	segs: int,
	cap_start: bool,
	cap_end: bool,
	col: Color
) -> void:
	var delta: Vector3 = p_end - p_start
	var length: float = delta.length()
	if length <= MathGeoScript.EPSILON or segs < 3:
		return
	var axis: Vector3 = delta / length
	var uv_basis: Array[Vector3] = _make_orthonormal_uv(axis)
	var u: Vector3 = uv_basis[0]
	var v: Vector3 = uv_basis[1]
	var slope: float = (r_start - r_end) / length

	for i: int in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var rad0: Vector3 = u * cos(a0) + v * sin(a0)
		var rad1: Vector3 = u * cos(a1) + v * sin(a1)
		var n0: Vector3 = (rad0 + axis * slope).normalized()
		var n1: Vector3 = (rad1 + axis * slope).normalized()

		var s0: Vector3 = p_start + rad0 * r_start
		var s1: Vector3 = p_start + rad1 * r_start
		var e0: Vector3 = p_end + rad0 * r_end
		var e1: Vector3 = p_end + rad1 * r_end

		var out_mid: Vector3 = (n0 + n1).normalized()
		_emit_tri_cw(st, s0, e0, e1, out_mid, col, col, col, Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), n0, n0, n1)
		_emit_tri_cw(st, s0, e1, s1, out_mid, col, col, col, Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), n0, n1, n1)

		if cap_end and r_end > MathGeoScript.EPSILON:
			_emit_tri_cw(st, p_end, e1, e0, axis, col, col, col, Vector2(0.5, 0.5), Vector2(1.0, 0.0), Vector2(0.0, 1.0), axis, axis, axis)
		if cap_start and r_start > MathGeoScript.EPSILON:
			_emit_tri_cw(st, p_start, s0, s1, -axis, col, col, col, Vector2(0.5, 0.5), Vector2(0.0, 1.0), Vector2(1.0, 0.0), -axis, -axis, -axis)


static func _add_torus_cw(
	st: SurfaceTool,
	center: Vector3,
	axis_in: Vector3,
	major_r: float,
	minor_r: float,
	major_segs: int,
	minor_segs: int,
	col: Color
) -> void:
	if axis_in.length_squared() <= MathGeoScript.EPSILON or major_segs < 4 or minor_segs < 3:
		return
	var axis: Vector3 = axis_in.normalized()
	var uv_basis: Array[Vector3] = _make_orthonormal_uv(axis)
	var u: Vector3 = uv_basis[0]
	var v: Vector3 = uv_basis[1]

	for i: int in range(major_segs):
		var a0: float = (float(i) / float(major_segs)) * TAU
		var a1: float = (float(i + 1) / float(major_segs)) * TAU
		var r_dir0: Vector3 = u * cos(a0) + v * sin(a0)
		var r_dir1: Vector3 = u * cos(a1) + v * sin(a1)
		var c0: Vector3 = center + r_dir0 * major_r
		var c1: Vector3 = center + r_dir1 * major_r

		for j: int in range(minor_segs):
			var b0: float = (float(j) / float(minor_segs)) * TAU
			var b1: float = (float(j + 1) / float(minor_segs)) * TAU

			var n00: Vector3 = (r_dir0 * cos(b0) + axis * sin(b0)).normalized()
			var n10: Vector3 = (r_dir1 * cos(b0) + axis * sin(b0)).normalized()
			var n11: Vector3 = (r_dir1 * cos(b1) + axis * sin(b1)).normalized()
			var n01: Vector3 = (r_dir0 * cos(b1) + axis * sin(b1)).normalized()

			var p00: Vector3 = c0 + n00 * minor_r
			var p10: Vector3 = c1 + n10 * minor_r
			var p11: Vector3 = c1 + n11 * minor_r
			var p01: Vector3 = c0 + n01 * minor_r

			var out_tri1: Vector3 = (n00 + n01 + n11).normalized()
			var out_tri2: Vector3 = (n00 + n11 + n10).normalized()
			_emit_tri_cw(st, p00, p01, p11, out_tri1, col, col, col, Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), n00, n01, n11)
			_emit_tri_cw(st, p00, p11, p10, out_tri2, col, col, col, Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), n00, n11, n10)
