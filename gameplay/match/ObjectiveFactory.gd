extends RefCounted
## Builds sector objectives by type (no class_name; preload this file).
##   const ObjectiveFactory := preload("res://gameplay/match/ObjectiveFactory.gd")
##   var obj: Node = ObjectiveFactory.create(&"hold_zone", &"S4_obj2", &"S4", pos, params)
##   obj.match_node = match; sector.add_child(obj)
## create() calls setup() but never add_child(); the caller owns the node.
## escort_train belongs to the escort worker and is loaded lazily (guarded); if that
## script is missing or broken, it falls back to hold_zone so a sector can always finish.

const HackSentryObjective := preload("res://gameplay/match/objectives/HackSentryObjective.gd")
const FixConstructionObjective := preload("res://gameplay/match/objectives/FixConstructionObjective.gd")
const SquirrelRescueObjective := preload("res://gameplay/match/objectives/SquirrelRescueObjective.gd")
const HoldZoneObjective := preload("res://gameplay/match/objectives/HoldZoneObjective.gd")

const ESCORT_PATH: String = "res://gameplay/match/objectives/EscortTrainObjective.gd"
const FALLBACK_TYPE: StringName = &"hold_zone"

static var _escort_script: Script = null
static var _escort_checked: bool = false


static func _load_escort() -> Script:
	if _escort_checked:
		return _escort_script
	_escort_checked = true
	if ResourceLoader.exists(ESCORT_PATH):
		var s: Variant = load(ESCORT_PATH)
		if s is Script and (s as Script).can_instantiate():
			_escort_script = s
	if _escort_script == null:
		push_warning("[ObjectiveFactory] EscortTrainObjective unavailable; escort falls back to hold_zone")
	return _escort_script


## Script for a type, or null if unknown / unavailable.
static func script_for(type: StringName) -> Script:
	match StringName(type):
		&"hack_sentry":
			return HackSentryObjective
		&"fix_construction":
			return FixConstructionObjective
		&"squirrel_rescue":
			return SquirrelRescueObjective
		&"hold_zone":
			return HoldZoneObjective
		&"escort_train":
			return _load_escort()
	return null


static func has_type(type: StringName) -> bool:
	return script_for(type) != null


## Type that will actually be built for `type` (after fallbacks).
static func resolve_type(type: StringName) -> StringName:
	return StringName(type) if has_type(type) else FALLBACK_TYPE


## Returns a set-up (not yet added) objective node. Never returns null.
static func create(type: StringName, objective_id: StringName, sector_id: StringName,
		anchor: Vector3, params: Dictionary = {}) -> Node:
	var real_type: StringName = resolve_type(type)
	var p: Dictionary = params.duplicate(true)
	if real_type != StringName(type):
		p["fallback_from"] = String(type)
		if real_type == &"hold_zone":
			p["duration"] = float(p.get("duration", 75.0))
			if not p.has("label") or String(p.get("label", "")) == "":
				p["label"] = "Hold the line"
	var scr: Script = script_for(real_type)
	var node: Node = scr.new() as Node
	if node == null:
		node = HoldZoneObjective.new()
		real_type = &"hold_zone"
	if node.has_method(&"setup"):
		node.call(&"setup", StringName(objective_id), real_type, StringName(sector_id), anchor, p)
	return node
