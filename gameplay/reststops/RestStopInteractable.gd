extends Node3D
## RestStopInteractable — generic interact proxy used by rest stop parts (Workbench, BusStop, Respawn kiosk, ...).
## Follows the PlayerController interaction contract: a collider on PhysicsLayers.INTERACT_HACK in group
## "interactable", parented (<= 4 hops) under a node with interact(actor) + get_interaction_prompt().
## Supports both a single interact(actor) press and per-frame interact_hold(actor, delta) (Combat may switch).
## The proxy forwards to `handler` (usually the RestStop): handler.on_part_interact(kind, actor),
## handler.on_part_hold(kind, actor, delta) (optional), handler.get_part_prompt(kind) (optional).

const INTERACT_LAYER: int = 0x80  # PhysicsLayers.INTERACT_HACK
const INTERACT_MASK: int = 0x06   # PLAYER_BODY | VEHICLES

var kind: StringName = &"generic"
var handler: Node = null
var prompt_text: String = "Interact"
var area_size: Vector3 = Vector3(1.6, 2.2, 1.6)
var area_offset: Vector3 = Vector3(0, 1.1, 0)


func setup(p_handler: Node, p_kind: StringName, p_prompt: String, p_size: Vector3 = Vector3(1.6, 2.2, 1.6), p_offset: Vector3 = Vector3(0, 1.1, 0)) -> void:
	handler = p_handler
	kind = p_kind
	prompt_text = p_prompt
	area_size = p_size
	area_offset = p_offset


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"reststop_interactable")
	if get_node_or_null("InteractArea") == null:
		make_area(self, area_size, area_offset)


func interact(actor: Node = null) -> void:
	if handler != null and is_instance_valid(handler) and handler.has_method(&"on_part_interact"):
		handler.call(&"on_part_interact", kind, actor)


func interact_hold(actor: Node, delta: float) -> void:
	if handler != null and is_instance_valid(handler):
		if handler.has_method(&"on_part_hold"):
			handler.call(&"on_part_hold", kind, actor, delta)
		elif handler.has_method(&"on_part_interact"):
			# Hold-to-interact callers: treat the first frame as a press.
			if not has_meta(&"_held_ms") or Time.get_ticks_msec() - int(get_meta(&"_held_ms")) > 400:
				handler.call(&"on_part_interact", kind, actor)
			set_meta(&"_held_ms", Time.get_ticks_msec())


func get_interaction_prompt() -> String:
	if handler != null and is_instance_valid(handler) and handler.has_method(&"get_part_prompt"):
		var s: String = str(handler.call(&"get_part_prompt", kind))
		if not s.is_empty():
			return s
	return prompt_text


## Adds an Area3D "InteractArea" (layer INTERACT_HACK, group interactable) with a box shape under `parent`.
static func make_area(parent: Node3D, size: Vector3, offset: Vector3) -> Area3D:
	var area := Area3D.new()
	area.name = "InteractArea"
	area.collision_layer = INTERACT_LAYER
	area.collision_mask = INTERACT_MASK
	area.monitoring = false
	area.monitorable = true
	area.add_to_group(&"interactable")
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = offset
	area.add_child(cs)
	parent.add_child(area)
	return area
