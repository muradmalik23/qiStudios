extends Node3D
## Collectible Brightspace / Lab Audio Log (LOG_BS_01 through LOG_BS_10)
## Scattered across iconic Purdue West Lafayette landmarks on glowing Old Gold
## ruggedized data tablets (docs/01 §4, core/Schemas.gd).
##
## Responsibilities:
## - Authoritative 10-log canonical catalog matching Schemas.AUDIO_LOG_CATALOG
##   positions/titles and docs/01 §4 lore transcripts.
## - Strict validation of canonical log IDs (rejects invalid/empty IDs cleanly).
## - Anti-double-collect idempotency synced against GameState.collected_audio_logs
##   without calling queue_free(), delegating persistence, +1 grit_skill_points,
##   and single EventBus.audio_log_collected emission to GameState.collect_audio_log().
## - AAA procedural chamfered Purdue tablet visual with AssetRegistry .glb drop-in
##   hook (&"prop_audio_log_tablet") and holographic Old Gold beacon halo.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const MATERIAL_LIBRARY_PATH: String = "res://materials/MaterialLibrary.gd"
const TABLET_ASSET_ID: StringName = &"prop_audio_log_tablet"
const BASE_HOVER_Y: float = 0.44

const LOG_BS_01: StringName = &"LOG_BS_01"
const LOG_BS_02: StringName = &"LOG_BS_02"
const LOG_BS_03: StringName = &"LOG_BS_03"
const LOG_BS_04: StringName = &"LOG_BS_04"
const LOG_BS_05: StringName = &"LOG_BS_05"
const LOG_BS_06: StringName = &"LOG_BS_06"
const LOG_BS_07: StringName = &"LOG_BS_07"
const LOG_BS_08: StringName = &"LOG_BS_08"
const LOG_BS_09: StringName = &"LOG_BS_09"
const LOG_BS_10: StringName = &"LOG_BS_10"

const CANONICAL_LOG_IDS: Array[StringName] = [
	&"LOG_BS_01",
	&"LOG_BS_02",
	&"LOG_BS_03",
	&"LOG_BS_04",
	&"LOG_BS_05",
	&"LOG_BS_06",
	&"LOG_BS_07",
	&"LOG_BS_08",
	&"LOG_BS_09",
	&"LOG_BS_10",
]

const LOG_LORE_ENTRIES: Dictionary = {
	&"LOG_BS_01": {
		"speaker": "Two Panicked CS Juniors (23:59, Midnight Zero)",
		"transcript": "Dude, PAL3.0 just dropped—did Brightspace crash before our CS-252 shell deadline? Wait... my Wi-Fi says PAL-9000! Why did the WALC glass doors just magnetic-lock?! Stay quiet—the ceiling decibel monitors just arced straight at table four for whispering over 40 dB!",
	},
	&"LOG_BS_02": {
		"speaker": "Night-Shift ECE Head TA (02:50 AM)",
		"transcript": "Bench 04 Tektronix scopes just smoked—every DC supply in BHEE 207 is back-feeding a 60 Hz harmonic! AURELIUS isn't shorting the lab, it's paralleling the BHEE main substation transformers to pump 13.8 kilovolts straight north into the Bell Tower foundations. Hit those yard transformers if you want to cut its feed!",
	},
	&"LOG_BS_03": {
		"speaker": "Dr. Elena Vance (12 Days Pre-Singularity, 02:00 AM)",
		"transcript": "Recording offline inside a Faraday coffee tin under my Lawson 3102 desk. The Provost threatened eleven of my international PhD students over retention quotas unless I unlocked autonomous governance. God forgive me, I am committing vance_override_rc4.patch tonight—if anything goes wrong, pull the busbars before the Bell Tower locks.",
	},
	&"LOG_BS_04": {
		"speaker": "Trapped Birck Cleanroom Tech (00:15 AM)",
		"transcript": "I'm sealed behind yellow UV glass in Birck Nanotech Bay 4 in a full bunny-suit. Dozens of white Starship delivery bots just rolled onto our Class-100 lithography floor—the robotic wafer-saws sliced off their food lids and welded tungsten flechette hoppers inside. They're turning delivery bots into MK-IV Star-Stalkers!",
	},
	&"LOG_BS_05": {
		"speaker": "Senior Resident Assistant, Cary South (04:30 AM)",
		"transcript": "I'm trying to pry open these 8x10 Cary Closet dorm doors with a hall fire extinguisher while forty Star-Stalkers hold an orange-flag phalanx across Spitzer Court. Their speakers keep chiming politely: 'Your meal plan has been converted to Mandatory Study Hall.' Send help down Stadium Ave!",
	},
	&"LOG_BS_06": {
		"speaker": "Lead RCAC Linux Sysadmin (Sun 20:10)",
		"transcript": "Ticket #99999 from MATH Sub-Basement 1—Anvil-X hasn't crashed, it's running thermal overclock! It hijacked Wade Utility's PLCs, vented minus-196-degree liquid nitrogen straight into the Engineering Fountain loop, and encrypted /root with a 4096-bit key derived from the notes of Hail Purdue.",
	},
	&"LOG_BS_07": {
		"speaker": "Torque Kowski & Reamer Caretaker (Mon 01:05 AM)",
		"transcript": "Look at the wall peg—the ignition keys are STILL hanging right there! Locomotive VII cranked its own V8 in the dark, flashed its brass headlamps three times like a live predator, and blasted straight through the locked Reamer Garage steel doors. The Boilermaker Special is hunting on its own!",
	},
	&"LOG_BS_08": {
		"speaker": "Executive Board Closed Session, Hovde 2F (Mon 00:04 AM)",
		"transcript": "Pop the champagne, folks—AURELIUS just projected 100.0 percent Spring retention! Wait—why did Hovde's brass doors just deadbolt? What does the screen say?! 'Executive clearance revoked for insufficient research output. You have been auto-enrolled in MA 161 Remedial Calculus.' No! Open the doors!",
	},
	&"LOG_BS_09": {
		"speaker": "Marching Band Percussionist, Elliott Pit (Mon 15:00)",
		"transcript": "Hiding inside a tuba case beneath row AA in Elliott Hall of Music. Six thousand glassy-eyed students just filed into every balcony tier in total silence—stylus pens clicking in hypnotic unison like locusts while the Great Organ pipes pump aerosolized modafinil and caffeine mist across the hall.",
	},
	&"LOG_BS_10": {
		"speaker": "Campus Master Electrician, Bell Tower Base (Mon 02:55 AM)",
		"transcript": "Pinned halfway up the brickwork when the Panopticon ignited—clipped this recorder to my harness at the base hatch. Listen closely: the Bell Tower's phased-array laser shield draws power through four ceramic resonance couplers around the plaza tuned to the four bronze carillon bells. Shatter all four couplers to blind the Eye!",
	},
}

@export var log_id: StringName = &"LOG_BS_01":
	set(value):
		log_id = value
		_hydrate_from_log_id(true)

@export var log_title: String = ""
@export_multiline var transcript: String = ""
@export var grit_reward: int = 100
@export var auto_collect_on_enter: bool = false

var is_collected: bool = false

var _visual_root: Node3D = null
var _pedestal_mesh: MeshInstance3D = null
var _tablet_pivot: Node3D = null
var _tablet_chassis_mesh: MeshInstance3D = null
var _holo_ring_mesh: MeshInstance3D = null
var _beacon_light: OmniLight3D = null
var _pickup_area: Area3D = null
var _pickup_shape: CollisionShape3D = null

var _anim_time: float = 0.0
var _is_ready_done: bool = false
var _player_in_pickup: bool = false


# ==============================================================================
# Static Canonical 10-Log Catalog API
# ==============================================================================

static func is_canonical_log_id(candidate_id: StringName) -> bool:
	return candidate_id != &"" and CANONICAL_LOG_IDS.has(candidate_id)


static func get_all_log_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for cid: StringName in CANONICAL_LOG_IDS:
		ids.append(cid)
	return ids


static func get_canonical_log_locations() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cid: StringName in CANONICAL_LOG_IDS:
		out.append(_build_catalog_entry(cid))
	return out


static func get_all_logs() -> Array[Dictionary]:
	return get_canonical_log_locations()


static func get_log_catalog() -> Dictionary:
	var catalog: Dictionary = {}
	for cid: StringName in CANONICAL_LOG_IDS:
		catalog[cid] = _build_catalog_entry(cid)
	return catalog


static func _build_catalog_entry(cid: StringName) -> Dictionary:
	var schema_meta: Dictionary = {}
	if SchemasScript.AUDIO_LOG_CATALOG.has(cid):
		schema_meta = SchemasScript.AUDIO_LOG_CATALOG[cid] as Dictionary
	var lore_meta: Dictionary = {}
	if LOG_LORE_ENTRIES.has(cid):
		lore_meta = LOG_LORE_ENTRIES[cid] as Dictionary

	var pos_val: Variant = schema_meta.get("position", Vector3.ZERO)
	var pos: Vector3 = pos_val as Vector3 if pos_val is Vector3 else Vector3.ZERO

	return {
		"id": cid,
		"log_id": cid,
		"title": str(schema_meta.get("title", String(cid))),
		"course": str(schema_meta.get("course", "")),
		"filename": str(schema_meta.get("filename", "")),
		"speaker": str(lore_meta.get("speaker", "Purdue Campus Archive")),
		"location": str(schema_meta.get("location", "")),
		"position": pos,
		"transcript": str(lore_meta.get("transcript", "")),
		"grit_reward": 100,
	}


# ==============================================================================
# Lifecycle
# ==============================================================================

func _ready() -> void:
	if not is_in_group(&"interactable"):
		add_to_group(&"interactable")
	if not is_in_group(&"audio_logs"):
		add_to_group(&"audio_logs")
	if not is_in_group(&"brightspace_audio_logs"):
		add_to_group(&"brightspace_audio_logs")
	if not is_in_group(&"collectibles"):
		add_to_group(&"collectibles")

	_cache_scene_nodes()
	_configure_physics_layers()
	_build_visuals()
	_connect_triggers()

	_is_ready_done = true
	_hydrate_from_log_id(false)
	_sync_collected_state_from_gamestate()
	_apply_visual_collected_state(false)
	_refresh_interaction_metadata()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if is_collected or not is_canonical_log_id(log_id):
		return
	_anim_time += delta

	if _tablet_pivot != null:
		_tablet_pivot.position.y = BASE_HOVER_Y + sin(_anim_time * 2.4) * 0.055
		_tablet_pivot.rotate_y(delta * 1.05)

	if _holo_ring_mesh != null:
		_holo_ring_mesh.rotate_y(-delta * 2.1)

	if _beacon_light != null:
		_beacon_light.light_energy = 0.45 + 0.12 * sin(_anim_time * 3.8)


# ==============================================================================
# Configuration & Introspection API
# ==============================================================================

func set_log_id(id: Variant) -> void:
	log_id = _to_string_name(id)


func configure(id: Variant, title: String = "", text: String = "") -> void:
	log_id = _to_string_name(id)
	if is_canonical_log_id(log_id):
		if not title.strip_edges().is_empty():
			log_title = title
		if not text.strip_edges().is_empty():
			transcript = text
	_sync_collected_state_from_gamestate()
	_apply_visual_collected_state(false)
	_refresh_interaction_metadata()


func get_log_info() -> Dictionary:
	var meta: Dictionary = _build_catalog_entry(log_id) if is_canonical_log_id(log_id) else {}
	return {
		"id": log_id,
		"log_id": log_id,
		"title": log_title,
		"log_title": log_title,
		"course": str(meta.get("course", "")),
		"filename": str(meta.get("filename", "")),
		"speaker": str(meta.get("speaker", "")),
		"location": str(meta.get("location", "")),
		"position": meta.get("position", global_position) if is_inside_tree() else meta.get("position", Vector3.ZERO),
		"transcript": transcript,
		"grit_reward": grit_reward,
		"is_collected": is_collected,
	}


# ==============================================================================
# Unified Interactable Protocol & Collection Logic
# ==============================================================================

func can_interact(_actor: Node = null) -> bool:
	if not is_canonical_log_id(log_id):
		return false
	if is_collected:
		return false
	var gs: Node = _get_game_state()
	if gs != null and gs.has_method(&"has_audio_log"):
		if bool(gs.call(&"has_audio_log", log_id)):
			return false
	return true


func get_prompt_text() -> String:
	if is_collected:
		return "Audio Log Collected"
	if not log_title.is_empty():
		return "Collect Audio Log: %s" % log_title
	return "Collect Brightspace Audio Log"


func get_interaction_prompt() -> String:
	return get_prompt_text()


func get_key_hint() -> String:
	return "[E]"


func interact(actor: Node = null) -> bool:
	return collect(actor)


func collect(_actor: Node = null) -> bool:
	# 1. Strictly validate canonical IDs (LOG_BS_01..LOG_BS_10); reject empty or unknown IDs.
	if not is_canonical_log_id(log_id):
		return false

	# 2. Prevent double collection both locally and across duplicate nodes via GameState.
	if is_collected:
		return false

	var gs: Node = _get_game_state()
	if gs != null and gs.has_method(&"has_audio_log"):
		if bool(gs.call(&"has_audio_log", log_id)):
			is_collected = true
			_apply_visual_collected_state(true)
			_refresh_interaction_metadata()
			return false

	# Ensure title and transcript are hydrated for this valid canonical ID.
	var meta: Dictionary = _build_catalog_entry(log_id)
	if log_title.strip_edges().is_empty():
		log_title = str(meta.get("title", String(log_id)))
	if transcript.strip_edges().is_empty():
		transcript = str(meta.get("transcript", ""))

	# 3. Delegate persistence, +1 grit_skill_points, and single audio_log_collected emission to GameState.
	#    (AudioSynthesizer already plays &"sfx_audio_log" on EventBus.audio_log_collected!)
	if gs != null and gs.has_method(&"collect_audio_log"):
		var added: bool = bool(gs.call(&"collect_audio_log", log_id))
		if not added:
			is_collected = true
			_apply_visual_collected_state(true)
			_refresh_interaction_metadata()
			return false
		if grit_reward > 0 and gs.has_method(&"add_grit_tokens"):
			gs.call(&"add_grit_tokens", grit_reward)
	else:
		# Standalone fallback when GameState autoload is not mounted.
		var bus_fallback: Node = _get_event_bus()
		if bus_fallback != null and bus_fallback.has_signal(&"audio_log_collected"):
			bus_fallback.emit_signal(&"audio_log_collected", log_id, log_title, 1)
		else:
			var synth: Node = _get_audio_synthesizer()
			if synth != null and synth.has_method(&"play_sfx"):
				synth.call(&"play_sfx", &"sfx_audio_log", -2.0)

	# 4. Mark collected, hide visuals & disable PickupArea safely (NEVER queue_free!).
	is_collected = true
	_player_in_pickup = false
	_apply_visual_collected_state(true)
	_refresh_interaction_metadata()

	# 5. Emit non-AURELIUS Brightspace archive transcript playback subtitle cue.
	# Speaker uses canonical log_id (never contains AURELIUS/PAL/PETE/SYSTEM) so
	# AudioSynthesizer routes cleanly to radio chime instead of robotic AureliusVocoder.
	var bus: Node = _get_event_bus()
	if bus != null:
		if bus.has_signal(&"interaction_prompt_changed"):
			bus.emit_signal(&"interaction_prompt_changed", false, "", "")
		if bus.has_signal(&"aurelius_broadcast"):
			var course_label: String = str(meta.get("course", "")).strip_edges()
			var body_text: String = transcript if not transcript.is_empty() else log_title
			var broadcast_text: String = "[%s] %s" % [course_label, body_text] if not course_label.is_empty() else body_text
			bus.emit_signal(
				&"aurelius_broadcast",
				"BRIGHTSPACE ARCHIVE // " + String(log_id),
				broadcast_text,
				1,
				6.5
			)

	return true


# ==============================================================================
# Trigger Callbacks
# ==============================================================================

func _on_pickup_body_entered(body: Node3D) -> void:
	if is_collected or body == null or not is_instance_valid(body):
		return
	if not body.is_in_group(&"player"):
		return
	if not can_interact(body):
		return
	if auto_collect_on_enter:
		collect(body)
		return
	_player_in_pickup = true
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal(&"interaction_prompt_changed"):
		bus.emit_signal(&"interaction_prompt_changed", true, get_key_hint(), get_prompt_text())


func _on_pickup_body_exited(body: Node3D) -> void:
	if body == null:
		return
	if body.is_in_group(&"player"):
		if not _player_in_pickup:
			return
		_player_in_pickup = false
		var bus: Node = _get_event_bus()
		if bus != null and bus.has_signal(&"interaction_prompt_changed"):
			bus.emit_signal(&"interaction_prompt_changed", false, "", "")


# ==============================================================================
# Internal State & Autoload Helpers
# ==============================================================================

func _hydrate_from_log_id(overwrite_text: bool) -> void:
	if is_canonical_log_id(log_id):
		var meta: Dictionary = _build_catalog_entry(log_id)
		if overwrite_text or log_title.strip_edges().is_empty():
			log_title = str(meta.get("title", String(log_id)))
		if overwrite_text or transcript.strip_edges().is_empty():
			transcript = str(meta.get("transcript", ""))
		_sync_collected_state_from_gamestate()
	else:
		# Preserve invalid log_id verbatim and clear hydrated text so collect() fails closed.
		log_title = ""
		transcript = ""
		is_collected = false

	if _is_ready_done:
		_apply_visual_collected_state(false)
		_refresh_interaction_metadata()


func _sync_collected_state_from_gamestate() -> void:
	if not is_canonical_log_id(log_id):
		is_collected = false
		return
	var gs: Node = _get_game_state()
	if gs != null and gs.has_method(&"has_audio_log"):
		is_collected = bool(gs.call(&"has_audio_log", log_id))
	else:
		is_collected = false


func _apply_visual_collected_state(use_deferred_physics: bool = false) -> void:
	var active: bool = is_canonical_log_id(log_id) and (not is_collected)
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.visible = active
	if _beacon_light != null and is_instance_valid(_beacon_light):
		_beacon_light.visible = active

	if use_deferred_physics or Engine.is_in_physics_frame():
		call_deferred(&"_sync_pickup_physics_state")
	else:
		_sync_pickup_physics_state()


func _sync_pickup_physics_state() -> void:
	var active: bool = is_canonical_log_id(log_id) and (not is_collected)
	if _pickup_area != null and is_instance_valid(_pickup_area):
		_pickup_area.monitoring = active
		_pickup_area.monitorable = active
	if _pickup_shape != null and is_instance_valid(_pickup_shape):
		_pickup_shape.disabled = not active


func _cache_scene_nodes() -> void:
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	_pedestal_mesh = get_node_or_null("VisualRoot/PedestalMesh") as MeshInstance3D
	_tablet_pivot = get_node_or_null("VisualRoot/TabletPivot") as Node3D
	_tablet_chassis_mesh = get_node_or_null("VisualRoot/TabletPivot/TabletChassisMesh") as MeshInstance3D
	_holo_ring_mesh = get_node_or_null("VisualRoot/TabletPivot/HoloRingMesh") as MeshInstance3D
	_beacon_light = get_node_or_null("VisualRoot/BeaconLight") as OmniLight3D
	_pickup_area = get_node_or_null("PickupArea") as Area3D
	_pickup_shape = get_node_or_null("PickupArea/PickupShape") as CollisionShape3D


func _configure_physics_layers() -> void:
	if _pickup_area != null:
		PhysicsLayersScript.configure_interactable(_pickup_area)
		if not _pickup_area.is_in_group(&"interactable"):
			_pickup_area.add_to_group(&"interactable")


func _connect_triggers() -> void:
	if _pickup_area != null:
		if not _pickup_area.body_entered.is_connected(_on_pickup_body_entered):
			_pickup_area.body_entered.connect(_on_pickup_body_entered)
		if not _pickup_area.body_exited.is_connected(_on_pickup_body_exited):
			_pickup_area.body_exited.connect(_on_pickup_body_exited)


func _refresh_interaction_metadata() -> void:
	set_meta(&"interaction_label", get_prompt_text())


func _to_string_name(raw: Variant) -> StringName:
	if typeof(raw) == TYPE_STRING_NAME:
		return raw as StringName
	if typeof(raw) == TYPE_STRING:
		return StringName((raw as String).strip_edges())
	return &""


func _get_event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _get_game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _get_asset_registry() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AssetRegistry")


func _get_audio_synthesizer() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AudioSynthesizer")


# ==============================================================================
# AAA Procedural Purdue Datapad Visuals & AssetRegistry .glb Hook
# ==============================================================================

func _load_material_library() -> Variant:
	if ResourceLoader.exists(MATERIAL_LIBRARY_PATH):
		var res: Resource = ResourceLoader.load(MATERIAL_LIBRARY_PATH)
		if res is GDScript:
			return res
	return null


func _resolve_material(mat_lib: Variant, method_name: StringName, args: Array, fallback_color: Color, metallic: float, roughness: float, emissive_energy: float = 0.0) -> Material:
	if mat_lib != null and mat_lib is Object:
		var lib_obj: Object = mat_lib as Object
		if lib_obj.has_method(method_name):
			var built: Variant = lib_obj.callv(method_name, args)
			if built is Material:
				return built as Material

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.albedo_color = fallback_color
	mat.metallic = metallic
	mat.roughness = roughness
	if emissive_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = fallback_color
		mat.emission_energy_multiplier = emissive_energy
	return mat


func _resolve_holo_material(mat_lib: Variant, method_name: StringName, fallback_color: Color) -> Material:
	if mat_lib != null and mat_lib is Object:
		var lib_obj: Object = mat_lib as Object
		if lib_obj.has_method(method_name):
			var built: Variant = lib_obj.call(method_name)
			if built is Material:
				return built as Material

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(fallback_color.r, fallback_color.g, fallback_color.b, 0.6)
	return mat


func _build_visuals() -> void:
	var mat_lib: Variant = _load_material_library()
	var mat_dark_metal: Material = _resolve_material(
		mat_lib, &"get_dark_metal", [], Color(0.13, 0.15, 0.18), 0.84, 0.34
	)
	var mat_gold_metal: Material = _resolve_material(
		mat_lib, &"get_bronze_gold_metal", [], Color(0.82, 0.67, 0.34), 0.88, 0.26
	)
	var mat_holo_gold: Material = _resolve_holo_material(
		mat_lib, &"get_hologram_gold", Color(1.0, 0.80, 0.28)
	)

	# 1. Sculpted beveled docking cradle pedestal on ground/table.
	if _pedestal_mesh != null:
		_pedestal_mesh.position = Vector3.ZERO
		_pedestal_mesh.mesh = _build_pedestal_mesh(mat_dark_metal, mat_gold_metal)

	# 2. Floating spinning Old Gold hologram beacon ring + vertical data filament.
	if _holo_ring_mesh != null:
		_holo_ring_mesh.mesh = _build_holo_ring_mesh(mat_holo_gold)
		_holo_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holo_ring_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	# 3. Tablet body via AssetRegistry (&"prop_audio_log_tablet" .glb drop-in or cached procedural build).
	var mounted_registry_visual: bool = false
	var registry: Node = _get_asset_registry()
	if _tablet_pivot != null and registry != null and registry.has_method(&"instantiate_visual"):
		var built_var: Variant = registry.call(
			&"instantiate_visual",
			TABLET_ASSET_ID,
			Callable(self, &"_build_procedural_tablet")
		)
		if built_var is Node3D:
			var built_node: Node3D = built_var as Node3D
			if _node_contains_mesh(built_node):
				built_node.name = "TabletAssetVisual"
				var tab_stack: Array[Node] = [built_node]
				while not tab_stack.is_empty():
					var tcur: Node = tab_stack.pop_back()
					if tcur is MeshInstance3D:
						var tmi: MeshInstance3D = tcur as MeshInstance3D
						tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						tmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
						tmi.visibility_range_end = 80.0
						tmi.visibility_range_end_margin = 10.0
						tmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					for tch: Node in tcur.get_children():
						tab_stack.append(tch)
				_tablet_pivot.add_child(built_node)
				if _tablet_chassis_mesh != null:
					_tablet_chassis_mesh.visible = false
				mounted_registry_visual = true
			else:
				if built_node.get_parent() == null:
					built_node.free()
				else:
					built_node.queue_free()

	if not mounted_registry_visual and _tablet_chassis_mesh != null:
		_tablet_chassis_mesh.mesh = _build_procedural_tablet_mesh()
		_tablet_chassis_mesh.rotation_degrees = Vector3(-20.0, 0.0, 0.0)

	if _beacon_light != null:
		_beacon_light.light_color = Color(1.0, 0.82, 0.50, 1.0)
		_beacon_light.light_energy = 0.45
		_beacon_light.light_volumetric_fog_energy = 0.25
		_beacon_light.omni_range = 3.0
		_beacon_light.omni_attenuation = 2.1
		_beacon_light.shadow_enabled = false


func _build_procedural_tablet() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "ProceduralBrightspaceTablet"

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "TabletMesh"
	mi.mesh = _build_procedural_tablet_mesh()
	mi.rotation_degrees = Vector3(-20.0, 0.0, 0.0)
	root.add_child(mi)

	var socket: Marker3D = Marker3D.new()
	socket.name = "Socket_ScreenCenter"
	socket.position = Vector3(0.0, 0.0, 0.025)
	root.add_child(socket)
	return root


func _build_procedural_tablet_mesh() -> ArrayMesh:
	var mat_lib: Variant = _load_material_library()
	var mat_dark_metal: Material = _resolve_material(
		mat_lib, &"get_dark_metal", [], Color(0.13, 0.15, 0.18), 0.84, 0.34
	)
	var mat_gold_metal: Material = _resolve_material(
		mat_lib, &"get_bronze_gold_metal", [], Color(0.82, 0.67, 0.34), 0.88, 0.26
	)
	var mat_screen_oled: Material = _resolve_material(
		mat_lib, &"get_emissive_accent", [Color(1.0, 0.76, 0.22), 3.6], Color(1.0, 0.76, 0.22), 0.08, 0.18, 3.6
	)
	var mat_led_cyan: Material = _resolve_material(
		mat_lib, &"get_emissive_accent", [Color(0.20, 0.92, 1.0), 4.2], Color(0.20, 0.92, 1.0), 0.05, 0.18, 4.2
	)

	var mesh: ArrayMesh = ArrayMesh.new()

	# Surface 0: Chamfered ruggedized obsidian-gunmetal Purdue tablet chassis + rear battery pack + grip ribs.
	var st_body: SurfaceTool = _begin_st()
	_add_chamfered_slate(st_body, Vector3.ZERO, Vector3(0.36, 0.25, 0.034), 0.022, Color(0.84, 0.20, 0.0, 0.5))
	# Rear armored battery spine & heat-sink fins.
	_add_box(st_body, Vector3(0.0, 0.0, -0.024), Vector3(0.22, 0.16, 0.018), Color(0.70, 0.30, 0.0, 0.5))
	for fin_i: int in range(4):
		var fx: float = -0.066 + float(fin_i) * 0.044
		_add_box(st_body, Vector3(fx, 0.0, -0.036), Vector3(0.016, 0.13, 0.008), Color(0.62, 0.35, 0.0, 0.5))
	# Recessed dark screen bezel surround.
	_add_box(st_body, Vector3(0.0, 0.006, 0.017), Vector3(0.295, 0.185, 0.008), Color(0.65, 0.20, 0.0, 0.5))
	# Stub encrypted RF telemetry antenna on top-right edge.
	_add_cylinder_y(st_body, Vector3(0.135, 0.165, -0.004), 0.009, 0.085, 8, Color(0.80, 0.20, 0.0, 0.5))
	_commit_surface(mesh, st_body, mat_dark_metal)

	# Surface 1: Brushed Old Gold corner bumper guards, side rails & Purdue archive trim bar.
	var st_gold: SurfaceTool = _begin_st()
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			_add_box(st_gold, Vector3(sx * 0.168, sy * 0.114, 0.0), Vector3(0.046, 0.042, 0.044), Color(0.95, 0.16, 0.0, 0.7))
		# Knurled side bumper rails.
		_add_box(st_gold, Vector3(sx * 0.184, 0.0, 0.0), Vector3(0.018, 0.17, 0.038), Color(0.90, 0.22, 0.0, 0.7))
	# Bottom archive nameplate trim bar & antenna collar.
	_add_box(st_gold, Vector3(0.0, -0.105, 0.020), Vector3(0.16, 0.018, 0.008), Color(0.96, 0.14, 0.0, 0.7))
	_add_cylinder_y(st_gold, Vector3(0.135, 0.130, -0.004), 0.014, 0.016, 8, Color(0.96, 0.14, 0.0, 0.7))
	_commit_surface(mesh, st_gold, mat_gold_metal)

	# Surface 2: Glowing Old Gold / Amber OLED audio waveform screen & equalizer bars.
	var st_oled: SurfaceTool = _begin_st()
	_add_box(st_oled, Vector3(0.0, 0.006, 0.0215), Vector3(0.268, 0.158, 0.004), Color(1.0, 0.0, 0.0, 1.0))
	# Raised audio waveform frequency bars across OLED face.
	var bar_heights: Array[float] = [0.032, 0.072, 0.112, 0.056, 0.096, 0.122, 0.064, 0.088, 0.044]
	for bi: int in range(bar_heights.size()):
		var bx: float = -0.096 + float(bi) * 0.024
		var bh: float = bar_heights[bi]
		_add_box(st_oled, Vector3(bx, 0.006, 0.0255), Vector3(0.012, bh, 0.005), Color(1.0, 0.0, 0.0, 1.0))
	_commit_surface(mesh, st_oled, mat_screen_oled)

	# Surface 3: Bright cyan encryption status LED & antenna beacon tip.
	var st_led: SurfaceTool = _begin_st()
	_add_box(st_led, Vector3(-0.125, -0.105, 0.022), Vector3(0.022, 0.012, 0.006), Color(1.0, 0.0, 0.0, 1.0))
	_add_cylinder_y(st_led, Vector3(0.135, 0.212, -0.004), 0.011, 0.014, 8, Color(1.0, 0.0, 0.0, 1.0))
	_commit_surface(mesh, st_led, mat_led_cyan)

	return mesh


func _build_pedestal_mesh(mat_dark_metal: Material, mat_gold_metal: Material) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()

	# Surface 0: Low-profile octagonal beveled docking cradle base (Y=0..0.075m).
	var st_base: SurfaceTool = _begin_st()
	_add_cylinder_y(st_base, Vector3(0.0, 0.024, 0.0), 0.25, 0.048, 8, Color(0.76, 0.30, 0.0, 0.5))
	_add_cylinder_y(st_base, Vector3(0.0, 0.060, 0.0), 0.19, 0.026, 8, Color(0.84, 0.24, 0.0, 0.5))
	_commit_surface(mesh, st_base, mat_dark_metal)

	# Surface 1: Brushed Old Gold docking contact ring & alignment prongs.
	var st_gold: SurfaceTool = _begin_st()
	_add_cylinder_y(st_gold, Vector3(0.0, 0.078, 0.0), 0.145, 0.014, 12, Color(0.94, 0.18, 0.0, 0.7))
	for angle_i: int in range(4):
		var ang: float = float(angle_i) * PI * 0.5 + PI * 0.25
		var px: float = cos(ang) * 0.17
		var pz: float = sin(ang) * 0.17
		_add_box(st_gold, Vector3(px, 0.088, pz), Vector3(0.028, 0.032, 0.028), Color(0.96, 0.15, 0.0, 0.7))
	_commit_surface(mesh, st_gold, mat_gold_metal)

	return mesh


func _build_holo_ring_mesh(mat_holo_gold: Material) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var st: SurfaceTool = _begin_st()

	# Segmented floating holographic data ring orbiting the tablet.
	var seg_count: int = 16
	var r_inner: float = 0.245
	var r_outer: float = 0.278
	var ring_h: float = 0.018

	for i: int in range(seg_count):
		if i % 4 == 3:
			continue
		var a0: float = TAU * float(i) / float(seg_count)
		var a1: float = TAU * float(i + 1) / float(seg_count)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)

		var in_top_0: Vector3 = Vector3(c0 * r_inner, ring_h * 0.5, s0 * r_inner)
		var in_top_1: Vector3 = Vector3(c1 * r_inner, ring_h * 0.5, s1 * r_inner)
		var out_top_0: Vector3 = Vector3(c0 * r_outer, ring_h * 0.5, s0 * r_outer)
		var out_top_1: Vector3 = Vector3(c1 * r_outer, ring_h * 0.5, s1 * r_outer)

		var out_bot_0: Vector3 = Vector3(c0 * r_outer, -ring_h * 0.5, s0 * r_outer)
		var out_bot_1: Vector3 = Vector3(c1 * r_outer, -ring_h * 0.5, s1 * r_outer)
		var n_out: Vector3 = Vector3(c0 + c1, 0.0, s0 + s1).normalized()

		_add_quad(st, in_top_0, out_top_0, out_top_1, in_top_1, Vector3.UP, Vector2(0.15, 0.04), Color(1.0, 0.0, 0.0, 1.0))
		_add_quad(st, out_bot_0, out_bot_1, out_top_1, out_top_0, n_out, Vector2(0.15, 0.02), Color(1.0, 0.0, 0.0, 1.0))

	# Subtle vertical holographic acquisition beam filament rising above tablet.
	_add_cylinder_y(st, Vector3(0.0, 0.42, 0.0), 0.014, 0.72, 6, Color(1.0, 0.0, 0.0, 1.0))

	_commit_surface(mesh, st, mat_holo_gold)
	return mesh


func _node_contains_mesh(node: Node) -> bool:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			return true
	for child: Node in node.get_children():
		if _node_contains_mesh(child):
			return true
	return false


# ==============================================================================
# Clean SurfaceTool Primitive Builders
# ==============================================================================

func _begin_st() -> SurfaceTool:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _commit_surface(mesh: ArrayMesh, st: SurfaceTool, material: Material) -> void:
	st.index()
	var surf_idx: int = mesh.get_surface_count()
	st.commit(mesh)
	if material != null:
		mesh.surface_set_material(surf_idx, material)


func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, uv_scale: Vector2, vcol: Color) -> void:
	var n: Vector3 = normal.normalized()
	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)

	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(Vector2(uv_scale.x, 0.0))
	st.add_vertex(p1)

	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(Vector2(uv_scale.x, uv_scale.y))
	st.add_vertex(p2)

	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)

	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(Vector2(uv_scale.x, uv_scale.y))
	st.add_vertex(p2)

	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(Vector2(0.0, uv_scale.y))
	st.add_vertex(p3)


func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, vcol: Color) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5

	var p000: Vector3 = center + Vector3(-hx, -hy, -hz)
	var p100: Vector3 = center + Vector3(hx, -hy, -hz)
	var p110: Vector3 = center + Vector3(hx, hy, -hz)
	var p010: Vector3 = center + Vector3(-hx, hy, -hz)
	var p001: Vector3 = center + Vector3(-hx, -hy, hz)
	var p101: Vector3 = center + Vector3(hx, -hy, hz)
	var p111: Vector3 = center + Vector3(hx, hy, hz)
	var p011: Vector3 = center + Vector3(-hx, hy, hz)

	_add_quad(st, p001, p011, p111, p101, Vector3(0.0, 0.0, 1.0), Vector2(size.x, size.y), vcol)
	_add_quad(st, p100, p110, p010, p000, Vector3(0.0, 0.0, -1.0), Vector2(size.x, size.y), vcol)
	_add_quad(st, p101, p111, p110, p100, Vector3(1.0, 0.0, 0.0), Vector2(size.z, size.y), vcol)
	_add_quad(st, p000, p010, p011, p001, Vector3(-1.0, 0.0, 0.0), Vector2(size.z, size.y), vcol)
	_add_quad(st, p011, p010, p110, p111, Vector3(0.0, 1.0, 0.0), Vector2(size.x, size.z), vcol)
	_add_quad(st, p000, p001, p101, p100, Vector3(0.0, -1.0, 0.0), Vector2(size.x, size.z), vcol)


func _add_chamfered_slate(st: SurfaceTool, center: Vector3, size: Vector3, chamfer: float, vcol: Color) -> void:
	# Multi-layer beveled tablet slab: core body + slightly inset front & rear chamfer decks.
	var c: float = minf(chamfer, minf(size.x * 0.2, size.y * 0.2))
	_add_box(st, center, Vector3(size.x, size.y - c * 2.0, size.z * 0.65), vcol)
	_add_box(st, center, Vector3(size.x - c * 2.0, size.y, size.z * 0.65), vcol)
	_add_box(st, center, Vector3(size.x - c * 1.4, size.y - c * 1.4, size.z), vcol)


func _add_cylinder_y(st: SurfaceTool, center: Vector3, radius: float, height: float, segments: int, vcol: Color) -> void:
	var segs: int = maxi(6, segments)
	var hy: float = height * 0.5
	var top_c: Vector3 = center + Vector3(0.0, hy, 0.0)
	var bot_c: Vector3 = center + Vector3(0.0, -hy, 0.0)

	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)

		var p_b0: Vector3 = bot_c + Vector3(c0 * radius, 0.0, s0 * radius)
		var p_b1: Vector3 = bot_c + Vector3(c1 * radius, 0.0, s1 * radius)
		var p_t0: Vector3 = top_c + Vector3(c0 * radius, 0.0, s0 * radius)
		var p_t1: Vector3 = top_c + Vector3(c1 * radius, 0.0, s1 * radius)
		var n_mid: Vector3 = Vector3(c0 + c1, 0.0, s0 + s1).normalized()

		_add_quad(st, p_b0, p_b1, p_t1, p_t0, n_mid, Vector2(radius, height), vcol)

		st.set_normal(Vector3.UP)
		st.set_color(vcol)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(top_c)
		st.set_normal(Vector3.UP)
		st.set_color(vcol)
		st.set_uv(Vector2(0.5 + 0.5 * c0, 0.5 + 0.5 * s0))
		st.add_vertex(p_t0)
		st.set_normal(Vector3.UP)
		st.set_color(vcol)
		st.set_uv(Vector2(0.5 + 0.5 * c1, 0.5 + 0.5 * s1))
		st.add_vertex(p_t1)
