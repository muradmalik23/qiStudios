extends RefCounted
## lob.gd: behavior for the World's Largest Drum Mortar (weapon #10, kind "lob"). Owner: weapons worker E.
## Contract: entities/weapons/WEAPONS_CONTRACT.md §4. Static functions only.
##
## server_fire spawns a host-simulated MortarShell (entities/weapons/world/MortarShell.gd) that arcs under
## `params.gravity` from the muzzle at `params.shell_speed`, explodes on contact with world / robots / an open
## Hot-Box hatch, deals flat `damage` in `params.aoe_radius` and reveals robots within `params.reveal_radius`.
## Mag / reload / reserve / RPM are generic rig mechanics read from the def (mag 4, 2.8 s, reserve 16, 60 RPM).
## Clients see a cosmetic replica: replicate(rig, &"mortar_shell", {ev:"spawn"|"boom", ...}).

const SHELL_PATH := "res://entities/weapons/world/MortarShell.gd"
const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const KIND := &"mortar_shell"
const DEFAULT_COLOR := Color(1.0, 0.76, 0.18)
## Launch is pitched up a little from the aim ray so a level shot still lobs (feels like a mortar, not a rocket).
const LOFT_DEG := 6.0


static func _p(stats: Dictionary, key: String, fallback: float) -> float:
	var params: Variant = stats.get("params", {})
	if params is Dictionary and (params as Dictionary).has(key):
		return float(params[key])
	return fallback


static func _color(stats: Dictionary, key: String, fallback: Color) -> Color:
	var v: Variant = stats.get(key, "")
	if v is Color:
		return v
	if v is String and String(v).length() > 0:
		return Color.from_string(String(v), fallback)
	return fallback


## Launch velocity from aim: aim direction pitched up by LOFT_DEG (clamped to straight up) times shell_speed.
static func launch_velocity(dir: Vector3, speed: float) -> Vector3:
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var flat := Vector3(d.x, 0.0, d.z)
	if flat.length_squared() < 0.0001:
		return d * speed
	var axis := flat.normalized().cross(Vector3.UP).normalized()
	var lofted := d.rotated(axis, deg_to_rad(LOFT_DEG))
	if lofted.y > 0.999:
		lofted = d
	return lofted.normalized() * speed


## True when perk `id` is active on these stats (compute_stats.active_perks).
static func has_perk(stats: Dictionary, id: String) -> bool:
	var active: Variant = stats.get("active_perks", [])
	if not (active is Array):
		return false
	for p: Variant in active:
		if str(p) == id:
			return true
	return false


## A perk's own params (def.perks.<tier>.params), looked up by perk id across tiers.
static func perk_param(stats: Dictionary, id: String, key: String, fallback: float) -> float:
	var perks: Variant = stats.get("perks", {})
	if perks is Dictionary:
		for tier: Variant in (perks as Dictionary).keys():
			var pd: Variant = perks[tier]
			if pd is Dictionary and str((pd as Dictionary).get("id", "")) == id:
				var pp: Variant = (pd as Dictionary).get("params", {})
				if pp is Dictionary and (pp as Dictionary).has(key):
					return float(pp[key])
	return _p(stats, key, fallback)


## Senior perk Big Ten Encore: the last shell in the magazine (entry.mag is PRE-spend inside server_fire;
## params.mag_before wins when the rig passes it).
static func is_finale(stats: Dictionary, entry: Dictionary, params: Dictionary) -> bool:
	if not has_perk(stats, "big_ten_encore"):
		return false
	var m := float(params.get("mag_before", entry.get("mag", 0.0)))
	return m > 0.0 and m <= 1.0001


static func shell_init(ctx: Variant, stats: Dictionary, origin: Vector3, dir: Vector3, entry: Dictionary = {}, params: Dictionary = {}) -> Dictionary:
	var speed := _p(stats, "shell_speed", 28.0)
	var dmg := float(stats.get("damage", 180.0))
	var radius := _p(stats, "aoe_radius", 5.0)
	var finale := is_finale(stats, entry, params)
	if finale:
		dmg *= perk_param(stats, "big_ten_encore", "finale_dmg_mult", 1.5)
		radius *= perk_param(stats, "big_ten_encore", "finale_radius_mult", 1.5)
	var echo_mult := 0.0
	var echo_delay := 0.0
	if has_perk(stats, "worlds_largest"):
		echo_mult = perk_param(stats, "worlds_largest", "echo_dmg_mult", 0.5)
		echo_delay = perk_param(stats, "worlds_largest", "echo_delay", 0.4)
	var owner_node: Variant = ctx.get("owner") if ctx != null else null
	# NOTE: keys are applied by ctx.spawn_world via set() before setup(); values must match the shell's
	# typed properties (Color / StringName / float) and must never be "owner" (that is Node.owner).
	return {
		"uid": randi() & 0x7fffffff,
		"origin": origin,
		"velocity": launch_velocity(dir, speed),
		"gravity": _p(stats, "gravity", 14.0),
		"damage": dmg,
		"damage_type": str(stats.get("damage_type", "thermite")),
		"aoe_radius": radius,
		"reveal_radius": _p(stats, "reveal_radius", 20.0),
		"reveal_sec": _p(stats, "reveal_sec", 4.0),
		"hatch_mult": _p(stats, "hatch_mult", 2.5),
		"weapon_id": StringName(str(stats.get("id", "drum_mortar"))),
		"color": _color(stats, "color", DEFAULT_COLOR),
		"color2": _color(stats, "color2", Color(1.0, 0.84, 0.0)),
		"finale": finale,
		"echo_mult": echo_mult,
		"echo_delay": echo_delay,
		"peer_id": int(ctx.get("peer_id")) if (ctx != null and ctx.get("peer_id") != null) else 1,
		"owner_node": owner_node if owner_node is Node3D else null,
	}


static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	if dir.length_squared() < 0.0001:
		return {"ok": false}
	var init := shell_init(ctx, stats, origin, dir, entry, params)
	var shell: Node = spawn_shell(ctx, init)
	if shell == null:
		return {"ok": false}
	var net := init.duplicate()
	net.erase("owner_node")
	net["ev"] = "spawn"
	net["behavior"] = "lob"
	var rig: Variant = ctx.get("rig") if ctx != null else null
	if rig != null and is_instance_valid(rig) and (rig as Object).has_method(&"replicate_world"):
		rig.call(&"replicate_world", KIND, net, &"lob")
	return {"ok": true, "o": origin, "d": dir.normalized(), "uid": int(init["uid"]), "finale": bool(init["finale"])}


static func spawn_shell(ctx, init: Dictionary) -> Node:
	if ctx != null and ctx.has_method(&"spawn_world"):
		var n: Variant = ctx.spawn_world(SHELL_PATH, init)
		if n is Node:
			var nn: Node = n
			# Make sure the init landed even if spawn_world only injected rig/ctx.
			if nn.has_method(&"setup") and int(nn.get(&"uid")) != int(init["uid"]):
				nn.call(&"setup", init)
			return nn
	# Fallback: build + parent it ourselves.
	var script: Script = load(SHELL_PATH) as Script
	if script == null:
		return null
	var shell: Node3D = script.new()
	var full := init.duplicate()
	if ctx != null:
		full["ctx"] = ctx
		full["rig"] = ctx.get("rig")
	shell.call(&"setup", full)
	var parent: Node = null
	if ctx != null:
		parent = ctx.get("world") as Node
		if parent == null and ctx.get("rig") is Node:
			parent = FX.world_parent(ctx.get("rig"))
	if parent == null:
		return null
	parent.add_child(shell)
	shell.global_position = init["origin"]
	return shell


static func predict(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void:
	_sfx_weapon(rig, stats, &"fire", origin)
	_launch_fx(rig, stats, origin, dir)


static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if is_shooter:
		return  # predicted already; the shell itself is replicated via replicate()
	var o: Vector3 = fx.get("o", Vector3.ZERO)
	var d: Vector3 = fx.get("d", Vector3.FORWARD)
	_sfx_weapon(rig, stats, &"fire", o)
	_launch_fx(rig, stats, o, d)


static func _launch_fx(rig, stats: Dictionary, origin: Vector3, dir: Vector3) -> void:
	if rig == null or not (rig is Node) or not (rig as Node).is_inside_tree():
		return
	var parent := FX.world_parent(rig)
	var c := _color(stats, "color", DEFAULT_COLOR)
	FX.muzzle_world(parent, origin, dir, c, 1.6)
	FX.smoke_puff(parent, origin + dir * 0.4, Color(0.3, 0.28, 0.26, 0.6), 0.6, 1.0)
	FX.light_flash(parent, origin, Color(1.0, 0.55, 0.2), 4.0, 5.0, 0.1)


## Client replica handler for rig._world_fx / rig._world_state.
static func replicate(rig, kind: StringName, data: Dictionary) -> void:
	if kind != KIND or rig == null or not (rig is Node) or not (rig as Node).is_inside_tree():
		return
	var parent := FX.world_parent(rig)
	if parent == null:
		return
	var uid := int(data.get("uid", 0))
	var ev := str(data.get("ev", "spawn"))
	var existing := parent.get_node_or_null(NodePath("MortarShell_%d" % uid))
	match ev:
		"spawn":
			if existing != null:
				return
			var script: Script = load(SHELL_PATH) as Script
			if script == null:
				return
			var shell: Node3D = script.new()
			var init := data.duplicate()
			init["replica"] = true
			init["rig"] = rig
			init.erase("owner_node")
			shell.call(&"setup", init)
			parent.add_child(shell)
			shell.global_position = data.get("origin", Vector3.ZERO)
		"boom":
			if existing != null:
				existing.set(&"exploded", true)
				existing.queue_free()
			var script2: Script = load(SHELL_PATH) as Script
			if script2 != null:
				script2.call(&"play_boom", parent, data)


static func _sfx_weapon(rig, stats: Dictionary, event: StringName, pos: Vector3) -> void:
	if rig == null or not (rig is Node) or not (rig as Node).is_inside_tree():
		return
	var ad := (rig as Node).get_tree().root.get_node_or_null(^"AudioDirector")
	if ad != null and ad.has_method(&"play_weapon"):
		ad.call(&"play_weapon", StringName(str(stats.get("id", "drum_mortar"))), event, pos)


static func _sfx(rig, id: StringName, pos: Variant = null, opts: Dictionary = {}) -> void:
	if rig == null or not (rig is Node) or not (rig as Node).is_inside_tree():
		return
	var ad := (rig as Node).get_tree().root.get_node_or_null(^"AudioDirector")
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", id, pos, opts)
