class_name CircuitWorkbench
extends StaticBody3D
## Grounded Purdue ECE 2k1 Electronics Lab Workbench Interactable (Milestone M_CONTENT_NPCS).
## Mounted at BHEE Courtyard NE (151.6, 0.04, -161.2, yaw=180 deg) as ActivityWorkbench_Circuit.
## Pressing [E] opens the playable ECE 2k1 Circuit Overclock minigame via HUDController.
## Uses PhysicsLayers constants, cast_shadow = OFF, 0 shadow lights, and CyberDeck immunity.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")

const PROMPT_TEXT: String = "ECE 2k1 Circuit Workbench"
const PROMPT_TEXT_M01_EQUIP: String = "Faraday Workbench · Equip BoilerBreaker & Coil-Nailer"
const M01_EQUIP_CONFIRM_TOAST: String = "Faraday Workbench — BoilerBreaker Cyberdeck & Coil-Nailer Equipped!"
const M01_MISSION_ID: StringName = &"M01_dead_week_wakeup"
const KEY_HINT_INTERACT: String = "[E]"
const HUB_ID: String = "circuit_workbench"
const HUB_LABEL: String = "ECE 2k1 Circuit Workbench"
const MINIGAME_ID: StringName = &"circuit_overclock"

const LABEL_FADE_START_M: float = 9.0
const LABEL_FADE_END_M: float = 14.0
const VISIBILITY_RANGE_END_M: float = 90.0

static var _cached_bench_mesh: ArrayMesh = null


static func clear_cache() -> void:
	_cached_bench_mesh = null

@export var default_board: int = 1

@onready var _interact_area: Area3D = get_node_or_null("InteractArea") as Area3D
@onready var _visual_mount: Node3D = get_node_or_null("VisualMount") as Node3D
@onready var _overhead_name: Label3D = get_node_or_null("OverheadName") as Label3D

var _cached_player: Node3D = null
var _pulse_time: float = 0.0

var world_position: Vector3:
	get:
		if is_inside_tree():
			return global_position
		return position


func _ready() -> void:
	for grp: StringName in [&"interactable", &"activity_hub_marker"]:
		if not is_in_group(grp):
			add_to_group(grp)

	_configure_physics()
	_build_visuals()
	_configure_overhead_label()
	_refresh_metadata()


func _exit_tree() -> void:
	_cached_player = null


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_pulse_time = fmod(_pulse_time + delta, TAU * 10.0)
	_update_overhead_label_fade()


# ==============================================================================
# Public Interaction, Minimap & CyberDeck Immunity Contracts
# ==============================================================================

func can_interact(_actor: Variant = null) -> bool:
	return true


func get_interaction_key_hint() -> String:
	return KEY_HINT_INTERACT


func get_key_hint() -> String:
	return KEY_HINT_INTERACT


func get_interaction_prompt() -> String:
	var prompt: String = PROMPT_TEXT_M01_EQUIP if _is_m01_equip_rig_active() else PROMPT_TEXT
	set_meta(&"interaction_label", prompt)
	return prompt


func get_prompt_text() -> String:
	return get_interaction_prompt()


## Mandatory CyberDeck friendly immunity: prevents quickhack fallback to interact().
func apply_quickhack(
	_hack_id: StringName,
	_source: Variant = null,
	_params: Dictionary = {}
) -> bool:
	return false


func interact(_actor: Node = null) -> bool:
	if _is_m01_equip_rig_active():
		_play_sfx(&"sfx_brightspace_chime", -3.0, 1.06)
		var hud_m01: Node = _resolve_hud()
		if hud_m01 != null and hud_m01.has_method(&"_show_status_toast"):
			hud_m01.call(&"_show_status_toast", M01_EQUIP_CONFIRM_TOAST, 4.5)
		else:
			var bus: Node = get_node_or_null("/root/EventBus") if is_inside_tree() else null
			if bus != null and bus.has_signal(&"aurelius_broadcast"):
				bus.emit_signal(&"aurelius_broadcast", "FARADAY WORKBENCH", M01_EQUIP_CONFIRM_TOAST, 1, 4.0)
		var mm: Node = get_node_or_null("/root/MissionManager") if is_inside_tree() else null
		if mm != null and is_instance_valid(mm) and mm.has_method(&"advance_objective"):
			mm.call(&"advance_objective", {"event": &"workbench_equipped", "workbench": self})
		set_meta(&"interaction_label", PROMPT_TEXT)
		return true

	_play_sfx(&"sfx_ui_click", -5.0, 1.04)
	var hud: Node = _resolve_hud()
	if hud != null and hud.has_method(&"open_minigame"):
		var board_idx: int = clampi(default_board, 1, 3)
		var opened: Variant = hud.call(&"open_minigame", MINIGAME_ID, {"board": board_idx})
		if opened is bool:
			return opened as bool
		return true
	return false


func _is_m01_equip_rig_active() -> bool:
	if not is_inside_tree():
		return false
	var mm: Node = get_node_or_null("/root/MissionManager")
	if mm == null or not is_instance_valid(mm):
		return false
	if not mm.has_method(&"get_current_mission_id") or not mm.has_method(&"get_current_objective_index"):
		return false
	var mid: StringName = StringName(str(mm.call(&"get_current_mission_id")))
	if mid != M01_MISSION_ID:
		return false
	return int(mm.call(&"get_current_objective_index")) == 0


func get_hub_id() -> String:
	return HUB_ID


func get_hub_label() -> String:
	return HUB_LABEL


func get_world_position() -> Vector3:
	return world_position


func get_minimap_world_position() -> Vector3:
	return world_position


func is_underground_hub() -> bool:
	return world_position.y < -5.0


# ==============================================================================
# Physics, Procedural Visuals & Metadata
# ==============================================================================

func _configure_physics() -> void:
	PhysicsLayersScript.apply(
		self,
		PhysicsLayersScript.WORLD_STATIC | PhysicsLayersScript.INTERACT_HACK,
		PhysicsLayersScript.MASK_WORLD_STATIC
	)
	if _interact_area != null:
		PhysicsLayersScript.configure_interactable(_interact_area)
		_interact_area.monitoring = true
		_interact_area.monitorable = true
		if not _interact_area.is_in_group(&"interactable"):
			_interact_area.add_to_group(&"interactable")


func _refresh_metadata() -> void:
	set_meta(&"interaction_label", PROMPT_TEXT)
	set_meta(&"label", HUB_LABEL)
	set_meta(&"id", HUB_ID)
	set_meta(&"minigame_id", MINIGAME_ID)
	set_meta(&"activity_hub", {
		"label": HUB_LABEL,
		"id": HUB_ID,
		"minigame_id": MINIGAME_ID,
		"world_pos": world_position,
	})


func _configure_overhead_label() -> void:
	if _overhead_name == null:
		return
	_overhead_name.text = "ECE 2k1 WORKBENCH"
	_overhead_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_overhead_name.no_depth_test = false
	_overhead_name.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overhead_name.modulate = Color(0.941, 0.769, 0.318, 0.0)
	_overhead_name.outline_modulate = Color(0.04, 0.06, 0.09, 0.0)
	_overhead_name.visible = false


func _update_overhead_label_fade() -> void:
	if _overhead_name == null or not is_instance_valid(_overhead_name):
		return
	var p: Node3D = _find_player_node()
	if p == null or not is_inside_tree() or not p.is_inside_tree():
		_overhead_name.visible = false
		return
	var dist: float = global_position.distance_to(p.global_position)
	if not is_finite(dist) or dist >= LABEL_FADE_END_M:
		_overhead_name.visible = false
		return
	var alpha: float = 1.0
	if dist > LABEL_FADE_START_M:
		alpha = clampf(
			1.0 - (dist - LABEL_FADE_START_M) / maxf(0.1, LABEL_FADE_END_M - LABEL_FADE_START_M),
			0.0,
			1.0
		)
	_overhead_name.visible = alpha > 0.02
	_overhead_name.modulate = Color(0.941, 0.769, 0.318, alpha * 0.92)
	_overhead_name.outline_modulate = Color(0.03, 0.05, 0.08, alpha * 0.85)


func _build_visuals() -> void:
	if _visual_mount == null:
		_visual_mount = Node3D.new()
		_visual_mount.name = "VisualMount"
		add_child(_visual_mount)

	if _visual_mount.get_node_or_null("WorkbenchMesh") != null:
		return

	var mesh: ArrayMesh = _get_or_build_bench_mesh()
	var mi := MeshInstance3D.new()
	mi.name = "WorkbenchMesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	mi.visibility_range_end = VISIBILITY_RANGE_END_M
	mi.visibility_range_end_margin = 10.0
	_visual_mount.add_child(mi)


static func _get_or_build_bench_mesh() -> ArrayMesh:
	if _cached_bench_mesh != null and _cached_bench_mesh.get_surface_count() > 0:
		return _cached_bench_mesh

	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_slate := SurfaceTool.new()
	st_slate.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_gold := SurfaceTool.new()
	st_gold.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_pcb := SurfaceTool.new()
	st_pcb.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_cyan := SurfaceTool.new()
	st_cyan.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_amber := SurfaceTool.new()
	st_amber.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Grounded steel leg frame & cross-braces (min_y = 0.000m)
	for sx: float in [-0.82, 0.82]:
		_add_box(st_steel, Vector3(sx, 0.43, -0.36), Vector3(0.07, 0.86, 0.07))
		_add_box(st_steel, Vector3(sx, 0.43, 0.36), Vector3(0.07, 0.86, 0.07))
		_add_box(st_steel, Vector3(sx, 0.025, 0.0), Vector3(0.09, 0.05, 0.80))
		_add_box(st_steel, Vector3(sx, 0.24, 0.0), Vector3(0.05, 0.05, 0.72))
		# Vertical riser uprights for upper instrument riser
		_add_box(st_steel, Vector3(sx, 1.12, 0.34), Vector3(0.06, 0.56, 0.06))
	# Lower rear crossbar & footrest rail
	_add_box(st_steel, Vector3(0.0, 0.24, 0.34), Vector3(1.62, 0.055, 0.055))
	_add_box(st_steel, Vector3(0.0, 0.19, -0.26), Vector3(1.62, 0.04, 0.04))
	# Under-desk equipment drawer housing
	_add_box(st_steel, Vector3(0.50, 0.72, 0.02), Vector3(0.56, 0.22, 0.68))

	# 2. ESD anti-static worktop & upper instrument riser shelf
	_add_box(st_slate, Vector3(0.0, 0.885, 0.0), Vector3(1.80, 0.055, 0.86))
	_add_box(st_slate, Vector3(0.0, 1.38, 0.22), Vector3(1.76, 0.04, 0.34))
	# Oscilloscope & DC Power Supply housings on upper shelf
	_add_box(st_steel, Vector3(-0.44, 1.54, 0.22), Vector3(0.46, 0.28, 0.28))
	_add_box(st_steel, Vector3(0.36, 1.52, 0.23), Vector3(0.38, 0.24, 0.26))
	# Solder station iron cradle on right worktop
	_add_box(st_steel, Vector3(0.64, 0.96, -0.10), Vector3(0.18, 0.10, 0.16))

	# 3. Purdue Old Gold anodized front edge trim, handles & brass task lamp arm
	_add_box(st_gold, Vector3(0.0, 0.885, -0.435), Vector3(1.81, 0.05, 0.018))
	_add_box(st_gold, Vector3(0.50, 0.72, -0.33), Vector3(0.18, 0.024, 0.025))
	_add_box(st_gold, Vector3(-0.76, 1.18, 0.14), Vector3(0.032, 0.56, 0.032))
	_add_box(st_gold, Vector3(-0.70, 1.46, 0.02), Vector3(0.24, 0.045, 0.28))
	# Gold test banana jacks & rotary knobs
	for kx: float in [-0.28, -0.22, 0.44, 0.50]:
		_add_box(st_gold, Vector3(kx, 1.50, 0.075), Vector3(0.03, 0.03, 0.025))

	# 4. ECE 2k1 PCB Breadboard & Test Jig on worktop
	_add_box(st_pcb, Vector3(-0.08, 0.925, -0.06), Vector3(0.58, 0.028, 0.36))
	_add_box(st_steel, Vector3(-0.08, 0.946, -0.06), Vector3(0.14, 0.018, 0.14))
	_add_box(st_gold, Vector3(-0.26, 0.944, -0.06), Vector3(0.16, 0.012, 0.03))
	_add_box(st_gold, Vector3(0.10, 0.944, -0.06), Vector3(0.16, 0.012, 0.03))
	_add_box(st_gold, Vector3(-0.08, 0.944, 0.06), Vector3(0.03, 0.012, 0.14))

	# 5. Subtle emissive oscilloscope CRT trace & DC readout (low energy, 0 lights!)
	_add_box(st_cyan, Vector3(-0.52, 1.55, 0.076), Vector3(0.22, 0.16, 0.012))
	_add_box(st_cyan, Vector3(-0.08, 0.942, -0.18), Vector3(0.46, 0.008, 0.014))
	_add_box(st_amber, Vector3(0.28, 1.54, 0.095), Vector3(0.16, 0.065, 0.012))
	_add_box(st_amber, Vector3(-0.70, 1.43, 0.02), Vector3(0.18, 0.015, 0.22))

	var mat_steel: Material = MaterialLibraryScript.get_dark_metal()
	var mat_gold: Material = MaterialLibraryScript.get_bronze_gold_metal()

	var mat_slate := StandardMaterial3D.new()
	mat_slate.albedo_color = Color(0.11, 0.13, 0.16, 1.0)
	mat_slate.roughness = 0.68
	mat_slate.metallic = 0.12
	mat_slate.vertex_color_use_as_albedo = false

	var mat_pcb := StandardMaterial3D.new()
	mat_pcb.albedo_color = Color(0.055, 0.22, 0.14, 1.0)
	mat_pcb.roughness = 0.42
	mat_pcb.metallic = 0.18
	mat_pcb.vertex_color_use_as_albedo = false

	var mat_cyan := StandardMaterial3D.new()
	mat_cyan.albedo_color = Color(0.16, 0.72, 0.86, 1.0)
	mat_cyan.emission_enabled = true
	mat_cyan.emission = Color(0.22, 0.82, 0.96, 1.0)
	mat_cyan.emission_energy_multiplier = 1.15
	mat_cyan.roughness = 0.28
	mat_cyan.vertex_color_use_as_albedo = false

	var mat_amber := StandardMaterial3D.new()
	mat_amber.albedo_color = Color(0.92, 0.72, 0.30, 1.0)
	mat_amber.emission_enabled = true
	mat_amber.emission = Color(0.96, 0.74, 0.30, 1.0)
	mat_amber.emission_energy_multiplier = 1.10
	mat_amber.roughness = 0.32
	mat_amber.vertex_color_use_as_albedo = false

	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st_steel, mat_steel)
	_commit_surface(mesh, st_slate, mat_slate)
	_commit_surface(mesh, st_gold, mat_gold)
	_commit_surface(mesh, st_pcb, mat_pcb)
	_commit_surface(mesh, st_cyan, mat_cyan)
	_commit_surface(mesh, st_amber, mat_amber)

	_cached_bench_mesh = mesh
	return mesh


static func _commit_surface(mesh: ArrayMesh, st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	var idx: int = mesh.get_surface_count()
	st.set_material(mat)
	st.commit(mesh)
	if mesh.get_surface_count() > idx:
		mesh.surface_set_material(idx, mat)


static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h: Vector3 = size * 0.5
	var x0: float = center.x - h.x
	var x1: float = center.x + h.x
	var y0: float = center.y - h.y
	var y1: float = center.y + h.y
	var z0: float = center.z - h.z
	var z1: float = center.z + h.z

	var p000 := Vector3(x0, y0, z0)
	var p100 := Vector3(x1, y0, z0)
	var p110 := Vector3(x1, y1, z0)
	var p010 := Vector3(x0, y1, z0)
	var p001 := Vector3(x0, y0, z1)
	var p101 := Vector3(x1, y0, z1)
	var p111 := Vector3(x1, y1, z1)
	var p011 := Vector3(x0, y1, z1)

	# Outward CW winding in Godot
	_add_quad(st, p010, p110, p111, p011, Vector3.UP)
	_add_quad(st, p001, p101, p100, p000, Vector3.DOWN)
	_add_quad(st, p000, p100, p110, p010, Vector3.FORWARD)
	_add_quad(st, p101, p001, p011, p111, Vector3.BACK)
	_add_quad(st, p001, p000, p010, p011, Vector3.LEFT)
	_add_quad(st, p100, p101, p111, p110, Vector3.RIGHT)


static func _add_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	normal: Vector3
) -> void:
	var n: Vector3 = normal.normalized()
	var c0: Vector3 = (p2 - p0).cross(p1 - p0)
	if c0.dot(n) >= 0.0:
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p3)
	else:
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p3)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)


# ==============================================================================
# Internal Resolvers
# ==============================================================================

func _resolve_hud() -> Node:
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var mw: Node = tree.get_first_node_in_group(&"main_world")
	if mw != null and mw.has_method(&"get_hud"):
		var h: Variant = mw.call(&"get_hud")
		if is_instance_valid(h) and h is Node:
			return h as Node
	var grp_hud: Node = tree.get_first_node_in_group(&"hud")
	if grp_hud != null and is_instance_valid(grp_hud):
		return grp_hud
	var root_node: Node = tree.current_scene
	if root_node != null:
		var found: Node = root_node.find_child("HUD", true, false)
		if found != null and is_instance_valid(found):
			return found
	return null


func _find_player_node() -> Node3D:
	if _cached_player != null and is_instance_valid(_cached_player) and _cached_player.is_inside_tree():
		return _cached_player
	_cached_player = null
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var p: Node = tree.get_first_node_in_group(&"player")
	if is_instance_valid(p) and p is Node3D:
		_cached_player = p as Node3D
		return _cached_player
	return null


func _play_sfx(patch_id: StringName, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, volume_db, pitch)
