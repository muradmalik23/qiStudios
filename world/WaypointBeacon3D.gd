class_name WaypointBeacon3D
extends Node3D
## 3D Purdue-Gold World Waypoint Sky-Beam & Smart Steam-Tunnel Hatch Router.
## Mounted directly under MainWorld (zero autoloads).
##
## Renders a sleek translucent Purdue-Gold vertical sky-pillar (95m height, 0.55m radius,
## soft Fresnel + vertical taper + close-range <8m proximity fade) and an animated pulsing
## ground target ring at Y + 0.12m.
## Automatically tracks:
##   1. Active mission objective waypoint via MissionManager.get_active_mission_step_info()
##   2. Next unlocked campaign story mission via MissionManager.get_next_campaign_mission_info()
##   3. Smart Underground Routing: when the target is subterranean (requires_underground or y < -5m)
##      and the player is on the surface (y > -3m), routes the beacon to the nearest unlocked
##      surface Steam Tunnel Hatch from MainWorld until the player descends underground.
## Automatically hidden during cutscenes, VisualCaptureHarness captures, and idle Free-Roam.

const SchemasScript = preload("res://core/Schemas.gd")

const PILLAR_HEIGHT_M: float = 95.0
const PILLAR_RADIUS_TOP_M: float = 0.44
const PILLAR_RADIUS_BOT_M: float = 0.58
const RING_HEIGHT_OFFSET_M: float = 0.12
const UNDERGROUND_PILLAR_SCALE_Y: float = 0.055  # ~5.2m ceiling fit inside -12m Steam Tunnels

const PROXIMITY_FADE_MIN_M: float = 3.0
const PROXIMITY_FADE_MAX_M: float = 8.0
const TARGET_REFRESH_INTERVAL_SEC: float = 0.15

const COLOR_PURDUE_GOLD: Color = Color(0.812, 0.655, 0.322, 1.0)    # #CFA752
const COLOR_HATCH_AMBER: Color = Color(0.920, 0.720, 0.280, 1.0)    # Subtle hatch routing gold

const _BEAM_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 beam_color : source_color = vec4(0.812, 0.655, 0.322, 1.0);
uniform float base_alpha : hint_range(0.0, 1.0) = 0.24;
uniform float proximity_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float pulse_speed : hint_range(0.0, 6.0) = 1.35;

void fragment() {
	float v = clamp(1.0 - UV.y, 0.0, 1.0);
	float vert_fade = smoothstep(0.0, 0.04, v) * pow(1.0 - v, 1.55);
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fresnel_core = pow(ndv, 1.55);
	float shimmer = 0.84 + 0.16 * sin(v * 26.0 - TIME * pulse_speed * 2.2);
	float alpha = base_alpha * vert_fade * fresnel_core * shimmer * proximity_alpha;
	ALBEDO = beam_color.rgb * (0.95 + 0.25 * (1.0 - v));
	ALPHA = clamp(alpha, 0.0, 0.48);
}
"""

var _world: Node3D = null
var _player: Node3D = null

var _suppressed: bool = false
var _capture_harness_detected: bool = false
var _refresh_accum: float = 0.0
var _pulse_time: float = 0.0

var _has_active_target: bool = false
var _target_world_pos: Vector3 = Vector3.ZERO
var _raw_target_pos: Vector3 = Vector3.ZERO
var _is_routed_to_hatch: bool = false
var _routed_hatch_id: StringName = &""
var _target_source: StringName = &""
var _target_label: String = ""

var _pillar_mesh: MeshInstance3D = null
var _pillar_mat: ShaderMaterial = null
var _ring_outer_mesh: MeshInstance3D = null
var _ring_outer_mat: StandardMaterial3D = null
var _ring_pulse_mesh: MeshInstance3D = null
var _ring_pulse_mat: StandardMaterial3D = null


func _ready() -> void:
	visible = false
	_capture_harness_detected = _detect_visual_capture_harness()
	_build_beacon_visuals()
	refresh_target(true)


func _exit_tree() -> void:
	_world = null
	_player = null
	_pillar_mat = null
	_ring_outer_mat = null
	_ring_pulse_mat = null
	_pillar_mesh = null
	_ring_outer_mesh = null
	_ring_pulse_mesh = null


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	_refresh_accum += dt
	if _refresh_accum >= TARGET_REFRESH_INTERVAL_SEC:
		_refresh_accum = 0.0
		refresh_target(false)

	if visible and _has_active_target:
		_animate_visuals(dt)


# ==============================================================================
# Public API
# ==============================================================================

func setup(world: Node3D, player: Node3D) -> void:
	_world = world if is_instance_valid(world) else null
	_player = player if is_instance_valid(player) else null
	_capture_harness_detected = _detect_visual_capture_harness()
	if _pillar_mesh == null:
		_build_beacon_visuals()
	refresh_target(true)


func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed
	if _suppressed:
		visible = false
	else:
		refresh_target(true)


func is_suppressed() -> bool:
	return _suppressed


func is_routed_to_hatch() -> bool:
	return _is_routed_to_hatch


func get_target_info() -> Dictionary:
	return {
		"active": _has_active_target and visible,
		"world_pos": _target_world_pos,
		"raw_target_pos": _raw_target_pos,
		"routed_to_hatch": _is_routed_to_hatch,
		"hatch_id": _routed_hatch_id,
		"source": _target_source,
		"label": _target_label,
	}


func refresh_target(force_update: bool = false) -> Dictionary:
	if force_update:
		_capture_harness_detected = _detect_visual_capture_harness()

	if _suppressed or _capture_harness_detected:
		_clear_target()
		return get_target_info()

	var resolved: Dictionary = _query_desired_target()
	if not bool(resolved.get("valid", false)):
		_clear_target()
		return get_target_info()

	var raw_pos: Vector3 = resolved.get("position", Vector3.ZERO) as Vector3
	if not raw_pos.is_finite():
		_clear_target()
		return get_target_info()

	var req_ug: bool = bool(resolved.get("requires_underground", false)) or (raw_pos.y < -5.0)
	var source: StringName = resolved.get("source", &"") as StringName
	var label: String = str(resolved.get("label", ""))

	var display_pos: Vector3 = raw_pos
	var routed_hatch: bool = false
	var hatch_id: StringName = &""

	if req_ug and _is_player_on_surface():
		var hatch_res: Dictionary = _find_nearest_surface_hatch(raw_pos)
		if bool(hatch_res.get("found", false)):
			display_pos = hatch_res.get("surface_pos", raw_pos) as Vector3
			routed_hatch = true
			hatch_id = hatch_res.get("hatch_id", &"") as StringName

	_has_active_target = true
	_raw_target_pos = raw_pos
	_target_world_pos = display_pos
	_is_routed_to_hatch = routed_hatch
	_routed_hatch_id = hatch_id
	_target_source = source
	_target_label = label

	if is_inside_tree():
		global_position = display_pos
	else:
		position = display_pos

	visible = true
	_apply_beam_scale_and_tint()
	_update_proximity_fade()
	return get_target_info()


# ==============================================================================
# Target Resolution & Smart Underground Steam-Tunnel Routing
# ==============================================================================

func _query_desired_target() -> Dictionary:
	var mm: Node = _get_autoload(&"MissionManager")
	var gs: Node = _get_autoload(&"GameState")

	# 1. Active mission objective waypoint
	if mm != null and mm.has_method(&"get_active_mission_step_info"):
		var active_var: Variant = mm.call(&"get_active_mission_step_info")
		if active_var is Dictionary and not (active_var as Dictionary).is_empty():
			var info: Dictionary = active_var as Dictionary
			var wp_var: Variant = info.get("waypoint", null)
			if wp_var is Vector3 and (wp_var as Vector3).is_finite():
				var wp: Vector3 = wp_var as Vector3
				var req_ug: bool = bool(info.get("requires_underground", false)) or (wp.y < -5.0)
				return {
					"valid": true,
					"position": wp,
					"requires_underground": req_ug,
					"source": &"active_mission",
					"label": str(info.get("objective_text", info.get("title", ""))),
				}

	# 2. Next unlocked campaign story mission (when no mission is active in Campaign)
	if mm != null and mm.has_method(&"get_next_campaign_mission_info"):
		var next_var: Variant = mm.call(&"get_next_campaign_mission_info")
		if next_var is Dictionary and not (next_var as Dictionary).is_empty():
			var next_info: Dictionary = next_var as Dictionary
			var pos_var: Variant = next_info.get("position", null)
			if pos_var is Vector3 and (pos_var as Vector3).is_finite():
				var pos: Vector3 = pos_var as Vector3
				var req_ug_next: bool = bool(next_info.get("requires_underground", false)) or (pos.y < -5.0)
				return {
					"valid": true,
					"position": pos,
					"requires_underground": req_ug_next,
					"source": &"next_campaign_mission",
					"label": str(next_info.get("title", "")),
				}

	# 3. Custom player GPS waypoint in Free-Roam (hidden when unset)
	if gs != null and ("custom_waypoint_active" in gs) and bool(gs.get("custom_waypoint_active")):
		var cpos_var: Variant = gs.get("custom_waypoint_pos")
		if cpos_var is Vector3 and (cpos_var as Vector3).is_finite():
			var cpos: Vector3 = cpos_var as Vector3
			return {
				"valid": true,
				"position": cpos,
				"requires_underground": cpos.y < -5.0,
				"source": &"custom_waypoint",
				"label": str(gs.get("custom_waypoint_label")) if ("custom_waypoint_label" in gs) else "Custom Waypoint",
			}

	return {"valid": false}


func _is_player_on_surface() -> bool:
	var p_pos: Vector3 = _resolve_player_pos()
	return p_pos.y > -3.0


func _resolve_player_pos() -> Vector3:
	if is_instance_valid(_player):
		var p: Vector3 = _player.global_position if _player.is_inside_tree() else _player.position
		if p.is_finite():
			return p
	var gs: Node = _get_autoload(&"GameState")
	if gs != null and ("player_position" in gs):
		var gp: Variant = gs.get("player_position")
		if gp is Vector3 and (gp as Vector3).is_finite():
			return gp as Vector3
	return SchemasScript.POS_BHEE_SPAWN


func _find_nearest_surface_hatch(underground_target: Vector3) -> Dictionary:
	var candidates: Array[Dictionary] = _collect_surface_hatches()
	if candidates.is_empty():
		return {"found": false}

	var ref_pos: Vector3 = _resolve_player_pos()
	var best_unlocked: Dictionary = {}
	var best_unlocked_score: float = INF
	var best_any: Dictionary = {}
	var best_any_score: float = INF

	for rec: Dictionary in candidates:
		var spos: Vector3 = rec["surface_pos"] as Vector3
		var is_locked: bool = bool(rec["is_locked"])
		var d_player: float = Vector2(spos.x - ref_pos.x, spos.z - ref_pos.z).length()
		var d_target: float = Vector2(spos.x - underground_target.x, spos.z - underground_target.z).length()
		# Prioritize nearest surface hatch to the player while gently favoring hatches toward the target.
		var score: float = d_player + d_target * 0.15
		if not is_locked and score < best_unlocked_score:
			best_unlocked_score = score
			best_unlocked = rec
		if score < best_any_score:
			best_any_score = score
			best_any = rec

	var chosen: Dictionary = best_unlocked if not best_unlocked.is_empty() else best_any
	if chosen.is_empty():
		return {"found": false}
	return {
		"found": true,
		"hatch_id": chosen["hatch_id"],
		"surface_pos": chosen["surface_pos"],
	}


func _collect_surface_hatches() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var gs: Node = _get_autoload(&"GameState")

	if is_instance_valid(_world) and _world.has_method(&"get_tunnel_hatches"):
		var raw_hatches: Variant = _world.call(&"get_tunnel_hatches")
		if raw_hatches is Array:
			for h_var: Variant in (raw_hatches as Array):
				if not (is_instance_valid(h_var) and h_var is Node3D):
					continue
				var h: Node3D = h_var as Node3D
				var hid: StringName = StringName(h.name)
				if h.has_meta(&"hatch_id"):
					hid = StringName(str(h.get_meta(&"hatch_id")))
				elif "hatch_id" in h and (h.get("hatch_id") is StringName):
					var raw_hid: StringName = h.get("hatch_id") as StringName
					if raw_hid != &"":
						hid = raw_hid

				var spos: Vector3 = Vector3.ZERO
				var has_spos: bool = false
				if "surface_pos" in h and (h.get("surface_pos") is Vector3):
					var cand_sp: Vector3 = h.get("surface_pos") as Vector3
					if cand_sp.is_finite() and cand_sp.y > -3.0:
						spos = cand_sp
						has_spos = true
				if not has_spos:
					var hpos: Vector3 = h.global_position if h.is_inside_tree() else h.position
					if hpos.is_finite() and hpos.y > -3.0:
						spos = hpos
						has_spos = true
				if not has_spos:
					continue

				var locked: bool = bool(h.get("is_locked")) if ("is_locked" in h) else false
				if locked and "required_unlock_flag" in h and gs != null and gs.has_method(&"get_mission_flag"):
					var uflag: String = str(h.get("required_unlock_flag"))
					if not uflag.is_empty() and bool(gs.call(&"get_mission_flag", uflag, false)):
						locked = false

				out.append({
					"hatch_id": hid,
					"surface_pos": spos,
					"is_locked": locked,
				})

	# Fallback to canonical surface Steam Tunnel Hatch coordinates if world hatches were not mounted yet
	if out.is_empty():
		for h_key: Variant in SchemasScript.STEAM_HATCH_POSITIONS.keys():
			var hid_fb: StringName = h_key as StringName
			var hpos_fb: Vector3 = SchemasScript.STEAM_HATCH_POSITIONS[h_key] as Vector3
			if hpos_fb.y <= -3.0:
				continue
			var locked_fb: bool = false
			if hid_fb == &"HATCH_LWSN" and gs != null and gs.has_method(&"get_mission_flag"):
				locked_fb = not bool(gs.call(&"get_mission_flag", "hatch_lwsn_unlocked", false))
			out.append({
				"hatch_id": hid_fb,
				"surface_pos": hpos_fb,
				"is_locked": locked_fb,
			})

	return out


func _clear_target() -> void:
	_has_active_target = false
	_is_routed_to_hatch = false
	_routed_hatch_id = &""
	_target_source = &""
	_target_label = ""
	visible = false


# ==============================================================================
# Procedural Purdue-Gold Sky-Pillar & Ground Target Ring Construction
# ==============================================================================

func _build_beacon_visuals() -> void:
	if _pillar_mesh != null and is_instance_valid(_pillar_mesh):
		return

	# 1. Translucent Purdue-Gold Vertical Sky-Pillar (95m height, ~0.55m radius)
	var cyl := CylinderMesh.new()
	cyl.top_radius = PILLAR_RADIUS_TOP_M
	cyl.bottom_radius = PILLAR_RADIUS_BOT_M
	cyl.height = PILLAR_HEIGHT_M
	cyl.radial_segments = 24
	cyl.rings = 4
	cyl.cap_top = false
	cyl.cap_bottom = false

	var sh := Shader.new()
	sh.code = _BEAM_SHADER_CODE
	_pillar_mat = ShaderMaterial.new()
	_pillar_mat.shader = sh
	_pillar_mat.set_shader_parameter(&"beam_color", COLOR_PURDUE_GOLD)
	_pillar_mat.set_shader_parameter(&"base_alpha", 0.24)
	_pillar_mat.set_shader_parameter(&"proximity_alpha", 1.0)
	_pillar_mat.set_shader_parameter(&"pulse_speed", 1.35)

	_pillar_mesh = MeshInstance3D.new()
	_pillar_mesh.name = "WaypointSkyPillar"
	_pillar_mesh.mesh = cyl
	_pillar_mesh.material_override = _pillar_mat
	_pillar_mesh.position = Vector3(0.0, PILLAR_HEIGHT_M * 0.5, 0.0)
	_pillar_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pillar_mesh.layers = 1
	add_child(_pillar_mesh)

	# 2. Primary Ground Target Ring (Y + 0.12m)
	var outer_torus := TorusMesh.new()
	outer_torus.inner_radius = 1.26
	outer_torus.outer_radius = 1.48
	outer_torus.rings = 28
	outer_torus.ring_segments = 12

	_ring_outer_mat = StandardMaterial3D.new()
	_ring_outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_outer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_outer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_outer_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ring_outer_mat.albedo_color = Color(COLOR_PURDUE_GOLD.r, COLOR_PURDUE_GOLD.g, COLOR_PURDUE_GOLD.b, 0.52)

	_ring_outer_mesh = MeshInstance3D.new()
	_ring_outer_mesh.name = "WaypointGroundRing"
	_ring_outer_mesh.mesh = outer_torus
	_ring_outer_mesh.material_override = _ring_outer_mat
	_ring_outer_mesh.position = Vector3(0.0, RING_HEIGHT_OFFSET_M, 0.0)
	_ring_outer_mesh.scale = Vector3(1.0, 0.22, 1.0)
	_ring_outer_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_outer_mesh.layers = 1
	add_child(_ring_outer_mesh)

	# 3. Animated Expanding Inner Pulse Ring
	var pulse_torus := TorusMesh.new()
	pulse_torus.inner_radius = 0.68
	pulse_torus.outer_radius = 0.80
	pulse_torus.rings = 24
	pulse_torus.ring_segments = 10

	_ring_pulse_mat = StandardMaterial3D.new()
	_ring_pulse_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_pulse_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_pulse_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_pulse_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_pulse_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ring_pulse_mat.albedo_color = Color(COLOR_PURDUE_GOLD.r, COLOR_PURDUE_GOLD.g, COLOR_PURDUE_GOLD.b, 0.42)

	_ring_pulse_mesh = MeshInstance3D.new()
	_ring_pulse_mesh.name = "WaypointPulseRing"
	_ring_pulse_mesh.mesh = pulse_torus
	_ring_pulse_mesh.material_override = _ring_pulse_mat
	_ring_pulse_mesh.position = Vector3(0.0, RING_HEIGHT_OFFSET_M + 0.02, 0.0)
	_ring_pulse_mesh.scale = Vector3(1.0, 0.22, 1.0)
	_ring_pulse_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_pulse_mesh.layers = 1
	add_child(_ring_pulse_mesh)


func _apply_beam_scale_and_tint() -> void:
	var col: Color = COLOR_HATCH_AMBER if _is_routed_to_hatch else COLOR_PURDUE_GOLD
	if _pillar_mat != null:
		_pillar_mat.set_shader_parameter(&"beam_color", col)
		_pillar_mat.set_shader_parameter(&"pulse_speed", 1.85 if _is_routed_to_hatch else 1.35)

	if is_instance_valid(_pillar_mesh):
		var is_ug_display: bool = _target_world_pos.y < -5.0
		var sy: float = UNDERGROUND_PILLAR_SCALE_Y if is_ug_display else 1.0
		_pillar_mesh.scale = Vector3(1.0, sy, 1.0)
		_pillar_mesh.position = Vector3(0.0, PILLAR_HEIGHT_M * 0.5 * sy, 0.0)


func _animate_visuals(dt: float) -> void:
	_pulse_time = fmod(_pulse_time + dt, 60.0)
	var col: Color = COLOR_HATCH_AMBER if _is_routed_to_hatch else COLOR_PURDUE_GOLD
	var prox: float = _update_proximity_fade()

	# Gentle breathing outer ground ring
	if is_instance_valid(_ring_outer_mesh) and _ring_outer_mat != null:
		var breathe: float = 1.0 + 0.06 * sin(_pulse_time * 2.4)
		_ring_outer_mesh.scale = Vector3(breathe, 0.22, breathe)
		_ring_outer_mesh.rotation.y = fmod(_pulse_time * 0.45, TAU)
		var ring_alpha: float = (0.38 + 0.14 * (0.5 + 0.5 * sin(_pulse_time * 2.4))) * lerpf(0.45, 1.0, prox)
		_ring_outer_mat.albedo_color = Color(col.r, col.g, col.b, ring_alpha)

	# Expanding ripple ring
	if is_instance_valid(_ring_pulse_mesh) and _ring_pulse_mat != null:
		var cycle_speed: float = 0.72 if _is_routed_to_hatch else 0.55
		var phase: float = fmod(_pulse_time * cycle_speed, 1.0)
		var expand: float = lerpf(0.75, 2.05, phase)
		_ring_pulse_mesh.scale = Vector3(expand, 0.22, expand)
		var ripple_alpha: float = sin(phase * PI) * (1.0 - phase) * 0.55 * lerpf(0.35, 1.0, prox)
		_ring_pulse_mat.albedo_color = Color(col.r, col.g, col.b, ripple_alpha)


func _update_proximity_fade() -> float:
	var p_pos: Vector3 = _resolve_player_pos()
	var dist_xz: float = Vector2(p_pos.x - _target_world_pos.x, p_pos.z - _target_world_pos.z).length()
	var prox_alpha: float = smoothstep(PROXIMITY_FADE_MIN_M, PROXIMITY_FADE_MAX_M, dist_xz)
	if _pillar_mat != null:
		_pillar_mat.set_shader_parameter(&"proximity_alpha", prox_alpha)
	return prox_alpha


# ==============================================================================
# VisualCaptureHarness Guard & Autoload Lookup
# ==============================================================================

func _detect_visual_capture_harness() -> bool:
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		var root_node: Node = get_tree().root
		if root_node.find_child("VisualCaptureHarness", true, false) != null:
			return true
		var cur_p: Node = get_parent()
		while cur_p != null:
			if String(cur_p.name).contains("VisualCaptureHarness"):
				return true
			var scr: Variant = cur_p.get_script()
			if scr is Script and (scr as Script).resource_path.ends_with("VisualCaptureHarness.gd"):
				return true
			cur_p = cur_p.get_parent()

	var args: PackedStringArray = OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	for raw_arg: String in args:
		var low: String = raw_arg.strip_edges().to_lower()
		if (
			low.contains("visualcaptureharness")
			or low.begins_with("--output-dir")
			or low == "--poc-mode"
			or low == "--ui-remaster-showcase"
			or low == "--witt-showcase"
			or low == "--witt-npc-showcase"
			or low == "--allies-showcase"
			or low == "--minigames-showcase"
			or low == "--content-npcs-showcase"
		):
			return true
	return false


func _get_autoload(autoload_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(autoload_name))
