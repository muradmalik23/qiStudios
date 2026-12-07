extends RefCounted
## Shared helpers for weapon behaviors (owner: Weapons worker B). Behaviors may `const Base := preload(this)`.
## Everything is static, null-safe and headless-safe.

const WeaponFXPath := "res://entities/weapons/fx/WeaponFX.gd"

static var _fx_script: Script = null
static var _fx_checked: bool = false


## WeaponFX static library (null if missing).
static func fx() -> Script:
	if not _fx_checked:
		_fx_checked = true
		if ResourceLoader.exists(WeaponFXPath):
			var s: Resource = load(WeaponFXPath)
			if s is Script:
				_fx_script = s
	return _fx_script


static var _fx_methods: Dictionary = {}


static func fx_call(fn: StringName, args: Array) -> Variant:
	var s := fx()
	if s == null:
		return null
	if _fx_methods.is_empty():
		for m in s.get_script_method_list():
			_fx_methods[StringName(m.get("name", ""))] = true
		if _fx_methods.is_empty():
			_fx_methods[&"__none__"] = true
	if _fx_methods.has(fn):
		return s.callv(fn, args)
	return null


static func headless() -> bool:
	return DisplayServer.get_name() == "headless"


## Parse a hex color from stats (`color`/`color2`), with fallback.
static func color(stats: Dictionary, key: String = "color", fallback: Color = Color(1.0, 0.8, 0.3)) -> Color:
	var v: Variant = stats.get(key, null)
	if v is Color:
		return v
	if v is String and Color.html_is_valid(v):
		return Color.html(v)
	return fallback


static func param(stats: Dictionary, key: String, default: Variant = 0.0) -> Variant:
	var p: Variant = stats.get("params", {})
	if p is Dictionary and (p as Dictionary).has(key):
		return p[key]
	return default


static func fparam(stats: Dictionary, key: String, default: float = 0.0) -> float:
	var v: Variant = param(stats, key, default)
	return float(v) if (v is float or v is int) else default


## World parent for FX near `rig` (current scene or WeaponFX.world_parent).
static func world_parent(rig: Node) -> Node:
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree():
		return null
	var r: Variant = fx_call(&"world_parent", [rig])
	if r is Node:
		return r
	var tree := rig.get_tree()
	return tree.current_scene if tree.current_scene != null else tree.root


## Best muzzle position for the shooter's rig. Local rig: viewmodel muzzle (rig.get_muzzle_world_position()).
## Remote rigs: fx.origin if provided, else the owner's head/aim origin.
static func muzzle_pos(rig: Node, fx_d: Dictionary = {}, is_shooter: bool = true) -> Vector3:
	if rig != null and is_instance_valid(rig):
		if is_shooter and rig.has_method("get_muzzle_world_position"):
			return rig.call("get_muzzle_world_position")
		if not is_shooter and rig.has_method("get_remote_muzzle_position"):
			var o: Variant = fx_d.get("origin", null)
			if o is Vector3:
				return rig.call("get_remote_muzzle_position", o)
			return rig.call("get_remote_muzzle_position")
	var o2: Variant = fx_d.get("origin", null)
	if o2 is Vector3:
		return o2
	if rig is Node3D and is_instance_valid(rig) and rig.is_inside_tree():
		return (rig as Node3D).global_position
	return Vector3.ZERO


static func sfx_weapon(rig: Node, weapon_id: StringName, event: StringName, pos: Variant = null) -> void:
	if rig != null and is_instance_valid(rig) and rig.has_method("sfx_weapon"):
		rig.call("sfx_weapon", weapon_id, event, pos)


static func sfx(rig: Node, id: StringName, pos: Variant = null, opts: Dictionary = {}) -> void:
	if rig != null and is_instance_valid(rig) and rig.has_method("sfx"):
		rig.call("sfx", id, pos, opts)


## Muzzle flash: viewmodel flash on the local shooter (rig.flash_muzzle), world flash for remote shooters.
static func muzzle_flash(rig: Node, stats: Dictionary, dir: Vector3, is_shooter: bool, fx_d: Dictionary = {}, scale: float = 1.0) -> void:
	var c := color(stats)
	if is_shooter and rig != null and is_instance_valid(rig) and rig.has_method("flash_muzzle"):
		rig.call("flash_muzzle", c, scale)
		return
	var parent := world_parent(rig)
	if parent == null:
		return
	fx_call(&"muzzle_world", [parent, muzzle_pos(rig, fx_d, false), dir, c, scale])


static func tracer(rig: Node, from: Vector3, to: Vector3, c: Color, width: float = 0.02, life: float = 0.08) -> void:
	var parent := world_parent(rig)
	if parent != null:
		fx_call(&"tracer", [parent, from, to, c, width, life])


static func impact(rig: Node, pos: Vector3, normal: Vector3, c: Color, kind: StringName = &"spark", scale: float = 1.0) -> void:
	var parent := world_parent(rig)
	if parent != null:
		fx_call(&"impact", [parent, pos, normal, c, kind, scale])


## Recoil/kick on the local shooter's rig (no-op elsewhere). `mult` scales the def's recoil block.
static func kick(rig: Node, stats: Dictionary, mult: float = 1.0) -> void:
	if rig != null and is_instance_valid(rig) and rig.has_method("apply_recoil"):
		rig.call("apply_recoil", stats, mult)


## Plain-type helpers for fx payloads.
static func v3(v: Variant, default: Vector3 = Vector3.ZERO) -> Vector3:
	return v if v is Vector3 else default


static func node_from_path(rig: Node, path: Variant) -> Node:
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree():
		return null
	var s := str(path)
	if s.is_empty():
		return null
	return rig.get_node_or_null(NodePath(s))


static func path_of(n: Node) -> String:
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return ""
	return String(n.get_path())


## Apply bloom/spread cone (degrees) to a direction with an RNG (deterministic when seeded).
static func spread_dir(dir: Vector3, spread_deg: float, rng: RandomNumberGenerator = null) -> Vector3:
	if spread_deg <= 0.0:
		return dir.normalized()
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var d := dir.normalized()
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var right := d.cross(up).normalized()
	var up2 := right.cross(d).normalized()
	var ang := deg_to_rad(spread_deg) * sqrt(r.randf())
	var phi := r.randf() * TAU
	return (d + (right * cos(phi) + up2 * sin(phi)) * tan(ang)).normalized()


## Ammo helpers on an entry dict.
static func mag(entry: Dictionary) -> float:
	return float(entry.get("mag", 0.0))


static func has_ammo(entry: Dictionary, stats: Dictionary, amount: float = -1.0) -> bool:
	var need := amount if amount >= 0.0 else float(stats.get("ammo_per_shot", 1.0))
	return need <= 0.0 or mag(entry) + 0.0001 >= need


static func spend(entry: Dictionary, amount: float, max_mag: float = -1.0) -> void:
	var m := mag(entry) - amount
	if max_mag > 0.0:
		m = minf(m, max_mag)
	entry["mag"] = maxf(0.0, m)


static func state(entry: Dictionary) -> Dictionary:
	if not (entry.get("state", null) is Dictionary):
		entry["state"] = {}
	return entry["state"]


static func now_sec() -> float:
	return Time.get_ticks_msec() / 1000.0
