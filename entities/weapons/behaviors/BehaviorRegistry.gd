extends RefCounted
## BehaviorRegistry (owner: Weapons worker B). Maps behavior kind -> script path and loads lazily.
## A missing/broken behavior file disables that weapon with ONE warning (never crashes).
## Usage:  const Reg := preload("res://entities/weapons/behaviors/BehaviorRegistry.gd")
##         var b: Script = Reg.behavior(&"hitscan")        # null if missing
##         Reg.call_static(b, &"server_fire", [ctx, stats, entry, origin, dir, params])
## NOTE: there is no static `get()` (it would collide with Object.get); use behavior(kind).

const BASE_DIR := "res://entities/weapons/behaviors/"

const KINDS := {
	&"hitscan": BASE_DIR + "hitscan.gd",
	&"projectile": BASE_DIR + "projectile.gd",
	&"pellets": BASE_DIR + "pellets.gd",
	&"rail": BASE_DIR + "rail.gd",
	&"beam": BASE_DIR + "beam.gd",
	&"cone": BASE_DIR + "cone.gd",
	&"stream": BASE_DIR + "stream.gd",
	&"lob": BASE_DIR + "lob.gd",
	&"melee": BASE_DIR + "melee.gd",
	&"boomerang": BASE_DIR + "boomerang.gd",
	&"deploy_drone": BASE_DIR + "deploy_drone.gd",
	&"throwable": BASE_DIR + "throwable.gd",
	&"deploy_wall": BASE_DIR + "deploy_wall.gd",
}

## World-entity kind (rig.replicate_world kind) -> behavior kind, used when the payload has no `behavior`.
const WORLD_KIND_TO_BEHAVIOR := {
	&"briquette": &"stream", &"cookout_smoke": &"stream", &"smoke": &"stream",
	&"mortar_shell": &"lob", &"shell": &"lob",
	&"boomerang": &"boomerang",
	&"petebot": &"deploy_drone", &"drone": &"deploy_drone", &"pete_bot": &"deploy_drone",
	&"detour_wall": &"deploy_wall", &"wall": &"deploy_wall",
	&"thrown_gadget": &"throwable", &"textbook": &"throwable", &"emp_puck": &"throwable", &"gadget": &"throwable",
	&"nail": &"projectile", &"projectile": &"projectile",
}

static var _cache: Dictionary = {}       # kind -> Script (or null when missing)
static var _warned: Dictionary = {}
static var _overrides: Dictionary = {}   # kind -> path or Script (tests)


## Register a test/override behavior (path String or Script). Pass null to clear.
static func register(kind: StringName, path_or_script: Variant) -> void:
	_cache.erase(kind)
	_warned.erase(kind)
	if path_or_script == null:
		_overrides.erase(kind)
	else:
		_overrides[kind] = path_or_script


static func clear_cache() -> void:
	_cache.clear()
	_warned.clear()
	_fn_cache.clear()


static func path_for(kind: StringName) -> String:
	var o: Variant = _overrides.get(kind, null)
	if o is String:
		return o
	return String(KINDS.get(kind, BASE_DIR + String(kind) + ".gd"))


static func behavior(kind: Variant) -> Script:
	var k := StringName(str(kind))
	if k == &"":
		return null
	if _cache.has(k):
		return _cache[k]
	var s: Script = null
	var o: Variant = _overrides.get(k, null)
	if o is Script:
		s = o
	else:
		var p := path_for(k)
		if ResourceLoader.exists(p):
			var r: Resource = load(p)
			if r is Script and (r as Script).can_instantiate():
				s = r
			elif r is Script:
				# Parse error in behavior: script loads but can't instantiate. Static calls may still fail.
				_warn(k, "behavior '%s' failed to compile (%s); weapon disabled" % [k, p])
		else:
			_warn(k, "behavior '%s' missing (%s); weapons of this kind are disabled" % [k, p])
	_cache[k] = s
	return s


static func has_behavior(kind: Variant) -> bool:
	return behavior(kind) != null


## Behavior for a weapon: looks up def.kind through weapon_db when available, else `stats.kind`.
static func for_stats(stats: Dictionary) -> Script:
	return behavior(stats.get("kind", &""))


static func for_world_kind(world_kind: StringName, data: Dictionary = {}) -> Script:
	var b: Variant = data.get("behavior", data.get("_b", null))
	if b != null and str(b) != "":
		return behavior(StringName(str(b)))
	return behavior(WORLD_KIND_TO_BEHAVIOR.get(world_kind, world_kind))


static var _fn_cache: Dictionary = {}   # script instance id -> {fn: true}


static func has_fn(s: Script, fn: StringName) -> bool:
	if s == null:
		return false
	var id := s.get_instance_id()
	var fns: Variant = _fn_cache.get(id, null)
	if fns == null:
		fns = {}
		for m in s.get_script_method_list():
			fns[StringName(m.get("name", ""))] = true
		_fn_cache[id] = fns
	return (fns as Dictionary).has(fn)


## Calls a static function on a behavior script when present. Returns `default` otherwise.
static func call_static(s: Script, fn: StringName, args: Array = [], default: Variant = null) -> Variant:
	if s == null or not has_fn(s, fn):
		return default
	return s.callv(fn, args)


static func _warn(k: StringName, msg: String) -> void:
	if _warned.has(k):
		return
	_warned[k] = true
	push_warning("BehaviorRegistry: " + msg)
