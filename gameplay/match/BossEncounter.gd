extends Node
## Landmark boss fight controller (no class_name; preload this file). Created by Match under
## World/Systems/Match on the host (and optionally on clients for the arena ring + text via net state).
##
## setup() accepts both shapes:
##   setup(world, match_node, boss_id, def:Dictionary{name, display_name, arena, radius}, is_final:bool, mode)
##   setup(world, match_node, boss_id, arena:Vector3, opts:Dictionary{final, mode, display_name, radius})
## start(); host_tick(delta, players); on_squad_wiped(); cleanup()
## Signals: defeated/boss_defeated(boss_id), failed/boss_failed(boss_id), wipe_retake(boss_id), boss_spawned(boss_id, node)
## GDD §7 (as revised by the lead): every mode, Dead Week included, gets one "Retake the Exam"
## (boss heals 50% of the damage dealt so far; Match handles the respawn), the second wipe = failed.

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")
const Scaling := preload("res://gameplay/match/Scaling.gd")
const BoilermakerSpecial := preload("res://gameplay/match/BoilermakerSpecial.gd")
const FINALE_BOSS_ID: StringName = &"carillon_overlord"
const FINALE_MUSIC_IDS: Array = [&"hail_purdue_real", &"hail_purdue"]
const ENEMY_API_PATH: String = "res://gameplay/match/EnemyApi.gd"

signal defeated(boss_id: StringName)
signal boss_defeated(boss_id: StringName)
signal failed(boss_id: StringName)
signal boss_failed(boss_id: StringName)
signal wipe_retake(boss_id: StringName)
signal boss_spawned(boss_id: StringName, node: Node)

enum BState { IDLE, ACTIVE, DEFEATED, FAILED }

const DISPLAY_NAMES: Dictionary = {
	&"hydra_pump": "Hydra Pump",
	&"apollo_mech": "Apollo Mech",
	&"gridiron_juggernaut": "Gridiron Juggernaut",
	&"phantom_elliott": "Phantom of Elliott",
	&"union_mainframe": "Union Mainframe",
	&"carillon_overlord": "Carillon Overlord",
}
## Base add-wave compositions (scaled by Scaling boss_adds). Themed per GDD §4.
const ADD_COMPS: Dictionary = {
	&"hydra_pump": {&"scooter": 5},
	&"apollo_mech": {&"spotlight_drone": 2, &"delivery_bot": 2},
	&"gridiron_juggernaut": {&"delivery_bot": 3, &"boiler_hound": 1},
	&"phantom_elliott": {&"ta_bot": 2},
	&"union_mainframe": {&"delivery_bot": 4},
	&"carillon_overlord": {&"scooter": 3, &"delivery_bot": 2, &"boiler_hound": 1, &"spotlight_drone": 1},
}
const DEFAULT_ADDS: Dictionary = {&"scooter": 3, &"delivery_bot": 2}
const DEFAULT_RADIUS: float = 40.0
const ADD_FIRST_SEC: float = 25.0
const ADD_INTERVAL_SEC: float = 32.0
const ADD_INTERVAL_FINAL_SEC: float = 26.0
const TWO_MIN_WARNING_SEC: float = 600.0
const TWO_MIN_MAX_SCALE: float = 1.6
const SOLO_ADDS_MULT: float = 0.75
const SPAWN_RETRY_SEC: float = 3.0
const SPAWN_MAX_TRIES: int = 3
const RETAKE_HEAL_FRAC: float = 0.5
const ADD_TAG: StringName = &"boss_adds"
const BOSS_TAG: StringName = &"boss"
const RING_SEGMENTS: int = 72

## A minimal stand-in boss used only when no spawn path exists (tests / broken spawner offline).
class FakeBoss extends StaticBody3D:
	var enemy_type: StringName = &"fake_boss"
	var boss_display_name: String = "Boss"
	var max_hp: float = 5000.0
	var hp: float = 5000.0
	var max_shield: float = 0.0
	var shield: float = 0.0
	var is_dead: bool = false
	var is_fake_boss: bool = true

	func _ready() -> void:
		add_to_group(&"enemies")
		add_to_group(&"boss")
		collision_layer = 0x08
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(5.0, 7.0, 3.2)
		cs.shape = sh
		cs.position = Vector3(0, 3.5, 0)
		add_child(cs)
		_build_visual()

	## Procedural "mainframe" placeholder: a dark server cabinet with old-gold trim, emissive red
	## rack lights and a pulsing core, so a missing boss scene is still obvious in captures.
	func _build_visual() -> void:
		var body_mat := StandardMaterial3D.new()
		body_mat.albedo_color = Color(0.07, 0.07, 0.08)
		body_mat.metallic = 0.6
		body_mat.roughness = 0.35
		var trim_mat := StandardMaterial3D.new()
		trim_mat.albedo_color = Color(0.81, 0.72, 0.45)       # old gold
		trim_mat.metallic = 0.8
		trim_mat.roughness = 0.3
		var led_mat := StandardMaterial3D.new()
		led_mat.albedo_color = Color(1.0, 0.15, 0.1)
		led_mat.emission_enabled = true
		led_mat.emission = Color(1.0, 0.12, 0.06)
		led_mat.emission_energy_multiplier = 3.0
		var core_mat := StandardMaterial3D.new()
		core_mat.albedo_color = Color(1.0, 0.3, 0.1)
		core_mat.emission_enabled = true
		core_mat.emission = Color(1.0, 0.25, 0.05)
		core_mat.emission_energy_multiplier = 6.0
		_part(BoxMesh.new(), Vector3(5.0, 7.0, 3.2), Vector3(0, 3.5, 0), body_mat)
		_part(BoxMesh.new(), Vector3(5.4, 0.35, 3.6), Vector3(0, 0.18, 0), trim_mat)
		_part(BoxMesh.new(), Vector3(5.4, 0.35, 3.6), Vector3(0, 7.1, 0), trim_mat)
		for i in range(6):
			var y: float = 1.0 + float(i) * 0.95
			_part(BoxMesh.new(), Vector3(3.6, 0.12, 0.05), Vector3(0, y, 1.63), led_mat)
			_part(BoxMesh.new(), Vector3(3.6, 0.12, 0.05), Vector3(0, y, -1.63), led_mat)
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		_core = _part(sm, Vector3.ONE, Vector3(0, 8.4, 0), core_mat)
		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.3, 0.1)
		lt.light_energy = 4.0
		lt.omni_range = 18.0
		lt.position = Vector3(0, 8.4, 0)
		add_child(lt)
		var lbl := Label3D.new()
		lbl.text = boss_display_name.to_upper()
		lbl.font_size = 96
		lbl.pixel_size = 0.02
		lbl.modulate = Color(1.0, 0.85, 0.4)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(0, 10.2, 0)
		add_child(lbl)

	var _core: MeshInstance3D = null
	var _pulse: float = 0.0

	func _part(mesh: Mesh, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
		if mesh is BoxMesh:
			(mesh as BoxMesh).size = size
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = pos
		add_child(mi)
		return mi

	func _process(delta: float) -> void:
		_pulse += delta
		if _core != null:
			_core.scale = Vector3.ONE * (1.0 + 0.12 * sin(_pulse * 5.0))
			_core.rotation.y += delta * 1.5

	func apply_damage(amount: float, _dmg_type: StringName = &"kinetic", _source: Node = null, _hit_pos: Vector3 = Vector3.ZERO) -> void:
		if is_dead or amount <= 0.0:
			return
		var s: float = minf(shield, amount)
		shield -= s
		hp = maxf(0.0, hp - (amount - s))
		MatchUtil.emit_bus(&"boss_health_changed", [boss_display_name, hp, max_hp, shield, max_shield, 1])
		if hp <= 0.0:
			is_dead = true

	func heal(amount: float) -> void:
		hp = minf(max_hp, hp + maxf(0.0, amount))

	func is_alive() -> bool:
		return not is_dead


var world: Node = null
var match_node: Node = null
var boss_id: StringName = &""
var display_name: String = ""
var arena: Vector3 = Vector3.ZERO
var radius: float = DEFAULT_RADIUS
var is_final: bool = false
var mode: StringName = &"full"

var bstate: int = BState.IDLE
var elapsed: float = 0.0
var retakes_used: int = 0
var adds_sent: int = 0
var boss_node: Node = null
var hp_ratio: float = 1.0                     ## (hp+shield)/(max_hp+max_shield); mirrored to clients
var scaled_players: int = 0
var used_fake: bool = false

var _add_timer: float = ADD_FIRST_SEC
var spawn_rate_mult: float = 1.0                 ## last boss.get_spawn_rate_mult() (Carillon P2)
var finale_music_used: StringName = &""          ## id used for the finale music request
var _finale_music_done: bool = false
var _spawn_retry: float = 0.0
var _spawn_tries: int = 0
var _warned_two_min: bool = false
var _cleaning: bool = false
## Vanish guard (docs/pve/requests/enemies_to_match_unstreamed_spawns.md): a boss that leaves the tree
## without dying (kill plane, streaming despawn) is respawned at the arena with its HP fraction.
var respawns: int = 0
var _bus_defeat_seen: bool = false
var _last_seen_dead: bool = false
var _last_hp_frac: float = 1.0
var _last_shield_frac: float = 1.0
var _pending_hp_frac: float = -1.0
var _pending_shield_frac: float = -1.0
## EnemyBase applies spawn hp_mult on its first physics tick, which can overwrite the restored HP
## fraction; re-apply it once after REAPPLY_SEC.
const REAPPLY_SEC: float = 0.5
var _reapply_hp_frac: float = -1.0
var _reapply_sh_frac: float = -1.0
var _reapply_t: float = 0.0
var _enemy_api: Object = null
var landmark_pos: Vector3 = Vector3.ZERO           ## arena as passed in by Match (landmark point)
var spawn_pos: Vector3 = Vector3.ZERO              ## where the boss is spawned (EnemyService arena spawn)
var arena_source: StringName = &"match"
var spawn_path: StringName = &""                   ## spawn_at / enemy_api / existing / fake (diagnostics)
var _ring: Node3D = null
var _ring_mat: StandardMaterial3D = null
var _t: float = 0.0


func setup(p_world: Node, p_match: Node, p_boss_id: StringName, def_or_arena: Variant = {}, final_or_opts: Variant = false, p_mode: StringName = &"") -> void:
	world = p_world
	match_node = p_match
	boss_id = p_boss_id
	name = "Boss_%s" % String(p_boss_id)
	var def: Dictionary = {}
	if def_or_arena is Dictionary:
		def = def_or_arena
	elif def_or_arena is Vector3:
		def = {"arena": def_or_arena}
	if final_or_opts is Dictionary:
		var o: Dictionary = final_or_opts
		for k: Variant in o.keys():
			def[k] = o[k]
		is_final = bool(o.get("final", o.get("is_final", false)))
		if o.has("mode"):
			mode = StringName(String(o["mode"]))
	else:
		is_final = bool(final_or_opts)
	if p_mode != &"":
		mode = p_mode
	if def.get("arena") is Vector3:
		arena = def["arena"]
	elif def.get("pos") is Vector3:
		arena = def["pos"]
	radius = float(def.get("radius", DEFAULT_RADIUS))
	display_name = String(def.get("display_name", def.get("name", DISPLAY_NAMES.get(boss_id, String(boss_id).capitalize()))))
	if boss_id == &"carillon_overlord":
		is_final = is_final or bool(def.get("final", false))
	arena = _snap_ground(arena)
	landmark_pos = arena
	spawn_pos = arena
	if not bool(def.get("no_arena_resolve", false)):
		_resolve_enemy_arena()


## The Enemies team owns the real open-ground fight spot for each boss (EnemyService.get_arena:
## centre/spawn/radius). Match's landmark points (MatchRoute.BOSS_ARENAS) sit inside buildings, and
## EnemyService relocates bosses spawned there onto its arena -- up to ~100 m away (Union Mainframe:
## PMU (260,286) -> (184,166)), leaving our ring / marker / travel point on an empty plaza. So adopt
## EnemyService's arena up front when it has a real one for this boss.
func _resolve_enemy_arena() -> void:
	var es: Node = _enemy_service()
	if es == null or not es.has_method(&"get_arena"):
		return
	var v: Variant = es.call(&"get_arena", boss_id)
	if not (v is Dictionary):
		return
	var d: Dictionary = v
	var c: Variant = d.get("center")
	if not (c is Vector3) or not (c as Vector3).is_finite():
		return
	if String(d.get("source", "")) == "fallback" and (c as Vector3).is_equal_approx(Vector3.ZERO) \
			and boss_id != FINALE_BOSS_ID:
		return   # unknown boss id: EnemyService has no arena for it
	var old: Vector3 = arena
	arena = _snap_ground(c)
	var sp: Variant = d.get("spawn")
	spawn_pos = _snap_ground(sp) if (sp is Vector3 and (sp as Vector3).is_finite()) else arena
	var r: Variant = d.get("radius")
	if (r is float or r is int) and float(r) > 5.0:
		radius = float(r)
	arena_source = StringName("enemy_service:%s" % String(d.get("source", "")))
	if Vector2(old.x - arena.x, old.z - arena.z).length() > 1.0:
		print("[BossEncounter] %s arena: landmark %s -> EnemyService arena %s (spawn %s, r %.0f, %s)" % [
			String(boss_id), str(old), str(arena), str(spawn_pos), radius, String(d.get("source", ""))])


## EnemyService is NOT an autoload: enemy_mount.gd adds it under the world (group "enemy_service").
## Works before this node is in the tree (setup runs first).
static func _enemy_service() -> Node:
	var es: Node = MatchUtil.get_autoload("EnemyService")
	if es != null:
		return es
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		for n: Node in (loop as SceneTree).get_nodes_in_group(&"enemy_service"):
			if is_instance_valid(n) and not n.is_queued_for_deletion():
				return n
	return null


## Authoritative fight centre (Match should use this for its ring/marker/travel point).
func get_arena() -> Vector3:
	return arena


func get_arena_radius() -> float:
	return radius


func get_spawn_pos() -> Vector3:
	return spawn_pos


## Ground point under p: EnemyService.ground_at (terrain + raycast) when it finds something, else
## MatchUtil.snap_to_ground. Both guarded; returns p unchanged if neither knows better.
func _snap_ground(p: Vector3) -> Vector3:
	if not p.is_finite():
		return p
	var es: Node = _enemy_service()
	if es != null and es.has_method(&"ground_at"):
		var g: Variant = es.call(&"ground_at", p)
		if g is Vector3 and (g as Vector3).is_finite() and not (g as Vector3).is_equal_approx(p) \
				and not (g as Vector3).is_equal_approx(Vector3.ZERO):
			return g
	var s: Variant = MatchUtil.snap_to_ground(world, p)
	if s is Vector3 and (s as Vector3).is_finite():
		return s
	return p


func is_host() -> bool:
	return MatchUtil.is_server_now()


func is_active() -> bool:
	return bstate == BState.ACTIVE


func is_done() -> bool:
	return bstate == BState.DEFEATED or bstate == BState.FAILED


# ---- start --------------------------------------------------------------------------------
func start() -> void:
	if bstate != BState.IDLE:
		return
	bstate = BState.ACTIVE
	elapsed = 0.0
	_build_ring()
	if not is_host():
		return
	MatchUtil.connect_bus(&"boss_defeated", _on_bus_boss_defeated)
	var wd: Object = _wd()
	if wd != null:
		if wd.has_method(&"set_intensity"):
			wd.call(&"set_intensity", &"boss")
		if wd.has_method(&"set_focus"):
			wd.call(&"set_focus", arena, radius)
	_try_spawn()
	announce(&"announcer_07", "Boss engagement detected. Recommend dropping out now.")
	if is_final and boss_id == FINALE_BOSS_ID:
		announce(&"announcer_13", "Final exam begins at the Bell Tower. No calculators. Lots of lasers.")
	elif is_final:
		announce(&"ann_final_exam_union", "Final exam relocated to the Union. Open book. The book is on fire.")
	var ad: Node = MatchUtil.get_autoload("AudioDirector")
	if ad != null and ad.has_method(&"set_music_state"):
		ad.call(&"set_music_state", &"boss")


func _player_count(players: Array = []) -> int:
	if not players.is_empty():
		return clampi(players.size(), 1, 5)
	if match_node != null and match_node.has_method(&"player_count"):
		var v: Variant = match_node.call(&"player_count")
		if v is int and int(v) > 0:
			return clampi(int(v), 1, 5)
	if is_inside_tree():
		return clampi(MatchUtil.get_players(get_tree()).size(), 1, 5)
	return 1


func _try_spawn() -> void:
	_spawn_tries += 1
	_spawn_retry = SPAWN_RETRY_SEC
	var n: Node = null
	var path: StringName = &""
	# x.arena_center/arena_radius: EnemyService then keeps the boss on OUR arena instead of relocating it.
	var opts: Dictionary = {"boss": true, "tag": BOSS_TAG, "x": {"arena_center": arena, "arena_radius": radius}}
	var wd: Object = _wd()
	if wd != null and wd.has_method(&"spawn_at"):
		var r: Variant = wd.call(&"spawn_at", boss_id, spawn_pos, opts)
		if r is Node and is_instance_valid(r):
			n = r
			path = &"spawn_at"
	elif ResourceLoader.exists(ENEMY_API_PATH):
		if _enemy_api == null:
			var scr: Variant = load(ENEMY_API_PATH)
			if scr is GDScript and (scr as GDScript).can_instantiate():
				_enemy_api = (scr as GDScript).new()
		if _enemy_api != null and _enemy_api.has_method(&"spawn"):
			var r2: Variant = _enemy_api.call(&"spawn", boss_id, spawn_pos, opts, world, _player_count())
			if r2 is Node and is_instance_valid(r2):
				n = r2
				path = &"enemy_api"
	if n == null:
		n = _find_existing_boss()
		if n != null:
			path = &"existing"
	if n == null and _spawn_tries >= SPAWN_MAX_TRIES:
		n = _spawn_fake()
		path = &"fake"
	if n != null:
		spawn_path = path
		var at: String = str((n as Node3D).global_position) if (n is Node3D and n.is_inside_tree()) else "?"
		print("[BossEncounter] %s spawned via %s (%s) at %s; arena %s r %.0f (%s)" % [
			String(boss_id), String(path), n.get_class() if n.get_script() == null else str(n.get_script().resource_path),
			at, str(arena), radius, String(arena_source)])
		_adopt_boss(n)


func _find_existing_boss() -> Node:
	if not is_inside_tree():
		return null
	for b: Node in get_tree().get_nodes_in_group(&"boss"):
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			continue
		var et: Variant = b.get("enemy_type")
		var wt: Variant = b.get_meta(&"wd_type", &"")
		if (et != null and StringName(str(et)) == boss_id) or StringName(str(wt)) == boss_id:
			return b
		if b is Node3D and (b as Node3D).global_position.distance_to(arena) <= radius:
			return b
	return null


func _spawn_fake() -> Node:
	var fb := FakeBoss.new()
	fb.name = "FakeBoss_%s" % String(boss_id)
	fb.enemy_type = boss_id
	fb.boss_display_name = display_name
	var parent: Node = world if (world != null and is_instance_valid(world)) else self
	parent.add_child(fb)
	fb.global_position = spawn_pos
	used_fake = true
	push_warning("BossEncounter: no spawn path for %s; using a placeholder boss (procedural mainframe) at %s." % [String(boss_id), str(spawn_pos)])
	return fb


func _adopt_boss(n: Node) -> void:
	if boss_node == n:
		return
	boss_node = n
	_last_seen_dead = false
	if not n.tree_exited.is_connected(_on_boss_tree_exited):
		n.tree_exited.connect(_on_boss_tree_exited)
	_apply_scaling(n)
	if _pending_hp_frac >= 0.0:
		_reapply_hp_frac = _pending_hp_frac
		_reapply_sh_frac = _pending_shield_frac
		_reapply_t = REAPPLY_SEC
		_restore_fraction(n)
	_recenter_on_boss(n)
	_update_ratio()
	# EnemyBase bosses emit EventBus.boss_spawned themselves (EnemyBase.gd ~:318); only fill in for
	# nodes that don't (fakes / non-EnemyBase stubs). Same rule as boss_defeated below.
	if not _self_reports(n):
		MatchUtil.emit_bus(&"boss_spawned", [boss_id, display_name])
	boss_spawned.emit(boss_id, n)


## If the spawner put the boss somewhere other than our arena (EnemyService relocation, an adopted
## existing boss), the boss position wins: move the arena (ring / marker / adds) onto it.
func _recenter_on_boss(n: Node) -> void:
	if not (n is Node3D) or not n.is_inside_tree():
		return
	var bp: Vector3 = (n as Node3D).global_position
	if not bp.is_finite():
		return
	if Vector2(bp.x - arena.x, bp.z - arena.z).length() <= radius:
		return
	var target: Vector3 = bp
	for key: String in ["arena_center", "_arena_center"]:
		var ac: Variant = n.get(key)
		if ac is Vector3 and (ac as Vector3).is_finite() and Vector2((ac as Vector3).x - bp.x, (ac as Vector3).z - bp.z).length() <= radius * 1.5:
			target = ac
			break
	push_warning("BossEncounter: boss %s is %.0f m from the arena %s; re-centring the arena on %s." % [
		String(boss_id), Vector2(bp.x - arena.x, bp.z - arena.z).length(), str(arena), str(target)])
	arena = _snap_ground(target)
	arena_source = &"boss_position"
	_rebuild_ring()


func _rebuild_ring() -> void:
	if _ring != null and is_instance_valid(_ring):
		remove_child(_ring)
		_ring.queue_free()
	_ring = null
	_ring_mat = null
	if bstate == BState.ACTIVE:
		_build_ring()


func _self_reports(n: Node) -> bool:
	if used_fake or n == null or not is_instance_valid(n):
		return false
	var ib: Variant = n.get("is_boss")
	return ib is bool and bool(ib)


## Re-applies the HP/shield fraction a vanished boss had to its respawned replacement.
func _restore_fraction(n: Node) -> void:
	var hf: float = clampf(_pending_hp_frac, 0.01, 1.0)
	var sf: float = clampf(_pending_shield_frac, 0.0, 1.0)
	_pending_hp_frac = -1.0
	_pending_shield_frac = -1.0
	var mh: float = _num(n, "max_hp")
	if mh > 0.0:
		var target: float = maxf(1.0, mh * hf)
		if n.has_method(&"set_health"):
			n.call(&"set_health", target)
		elif n.get("hp") != null:
			n.set("hp", target)
	var ms: float = _num(n, "max_shield")
	if ms > 0.0 and n.get("shield") != null:
		n.set("shield", ms * sf)
	if n.has_method(&"emit_boss_health"):
		var ph: Variant = n.get("net_phase")
		n.call(&"emit_boss_health", int(ph) if ph is int else 1)


## GDD §8 boss HP. Skips nodes the spawner already scaled (EnemyApi sets meta wd_scaled).
func _apply_scaling(n: Node) -> void:
	var players: int = _player_count()
	scaled_players = players
	if n.has_meta(&"wd_scaled") and bool(n.get_meta(&"wd_scaled")):
		return
	n.set_meta(&"wd_scaled", true)
	if n.has_method(&"apply_player_scaling"):
		n.call(&"apply_player_scaling", players)
		return
	var mult: float = Scaling.get_value(&"boss_hp", players)
	if absf(mult - 1.0) < 0.0001:
		return
	for pair: Array in [[&"max_hp", &"hp"], [&"max_shield", &"shield"]]:
		var mv: Variant = n.get(pair[0])
		if mv is float or mv is int:
			n.set(pair[0], float(mv) * mult)
			var cv: Variant = n.get(pair[1])
			if cv is float or cv is int:
				n.set(pair[1], float(cv) * mult)
	if n.has_method(&"emit_boss_health"):
		var ph: Variant = n.get("net_phase")
		n.call(&"emit_boss_health", int(ph) if ph is int else 1)


# ---- host tick ----------------------------------------------------------------------------
func host_tick(delta: float, players: Array) -> void:
	if bstate != BState.ACTIVE:
		return
	elapsed += delta
	if boss_node == null:
		_spawn_retry -= delta
		var found: Node = _find_existing_boss()
		if found != null:
			_adopt_boss(found)
		elif _spawn_retry <= 0.0:
			_try_spawn()
		return
	if not is_instance_valid(boss_node) or boss_node.is_queued_for_deletion():
		# Gone without a death report (kill plane / streaming despawn) -> respawn, not a victory.
		if _boss_confirmed_dead(boss_node):
			_on_defeat_detected(true)
		else:
			_on_boss_vanished()
		return
	if not _boss_alive(boss_node):
		_on_defeat_detected(true)
		return
	if _reapply_t > 0.0:
		_reapply_t -= delta
		if _reapply_t <= 0.0 and _reapply_hp_frac >= 0.0:
			_pending_hp_frac = _reapply_hp_frac
			_pending_shield_frac = _reapply_sh_frac
			_reapply_hp_frac = -1.0
			_restore_fraction(boss_node)
	_update_ratio()
	if not _warned_two_min and elapsed >= get_two_minute_warning_sec():
		_warned_two_min = true
		announce(&"two_minute_warning", "Two-minute warning. The robots have stopped pretending to be fair.")
	spawn_rate_mult = _poll_spawn_rate_mult()
	_add_timer -= delta * spawn_rate_mult
	if _add_timer <= 0.0:
		_add_timer = ADD_INTERVAL_FINAL_SEC if is_final else ADD_INTERVAL_SEC
		_spawn_adds(players)


## Two-minute warning time scaled by the boss HP multiplier (more HP -> more time before the warning),
## clamped so it always lands between 10 and 16 minutes.
func get_two_minute_warning_sec() -> float:
	var hm: float = Scaling.get_value(&"boss_hp", maxi(1, scaled_players))
	return TWO_MIN_WARNING_SEC * clampf(hm, 1.0, TWO_MIN_MAX_SCALE)


func _boss_alive(n: Node) -> bool:
	if n.is_queued_for_deletion():
		return false
	var d: Variant = n.get("is_dead")
	if d is bool and bool(d):
		return false
	if n.has_method(&"is_alive"):
		return bool(n.call(&"is_alive"))
	var hpv: Variant = n.get("hp")
	if (hpv is float or hpv is int) and float(hpv) <= 0.0:
		return false
	return true


func _spawn_adds(players: Array) -> void:
	var wd: Object = _wd()
	if wd == null or not wd.has_method(&"spawn_squad"):
		return
	var n: int = _player_count(players)
	if wd.has_method(&"alive_count"):
		var cap: float = Scaling.get_value(&"max_enemies", n) * 0.7
		if float(wd.call(&"alive_count")) >= cap:
			return
	var mult: float = Scaling.get_value(&"boss_adds", n)
	if n <= 1:
		mult *= SOLO_ADDS_MULT                        # solo players get lighter add waves
	if hp_ratio < 0.4:
		mult *= 1.25                                  # late phases get spicier
	var base: Dictionary = ADD_COMPS.get(boss_id, DEFAULT_ADDS)
	var comp: Dictionary = {}
	for k: Variant in base.keys():
		comp[k] = maxi(1, int(round(float(base[k]) * mult)))
	wd.call(&"spawn_squad", comp, arena, {
		"min_dist": radius * 0.6, "max_dist": radius * 1.1, "tag": ADD_TAG, "target_pos": arena,
	})
	adds_sent += 1


func _update_ratio() -> void:
	if boss_node == null or not is_instance_valid(boss_node):
		return
	var h: float = _num(boss_node, "hp")
	var mh: float = _num(boss_node, "max_hp")
	var s: float = _num(boss_node, "shield")
	var ms: float = _num(boss_node, "max_shield")
	if mh + ms > 0.0:
		hp_ratio = clampf((h + s) / (mh + ms), 0.0, 1.0)
	if mh > 0.0:
		_last_hp_frac = clampf(h / mh, 0.0, 1.0)
	if ms > 0.0:
		_last_shield_frac = clampf(s / ms, 0.0, 1.0)
	_last_seen_dead = _node_reports_dead(boss_node)


## True if the node itself says it is dead (is_dead, is_alive()==false or hp<=0). Ignores
## queue_free state on purpose: being freed is not the same as being killed.
func _node_reports_dead(n: Node) -> bool:
	if n == null or not is_instance_valid(n):
		return false
	var d: Variant = n.get("is_dead")
	if d is bool and bool(d):
		return true
	if n.has_method(&"is_alive"):
		var a: Variant = n.call(&"is_alive")
		if a is bool and not bool(a):
			return true
	var hpv: Variant = n.get("hp")
	return (hpv is float or hpv is int) and float(hpv) <= 0.0


## Death is confirmed by EventBus.boss_defeated, a dead report seen on a previous tick, or the node
## (if still readable) reporting dead right now.
func _boss_confirmed_dead(n: Node) -> bool:
	return _bus_defeat_seen or _last_seen_dead or _node_reports_dead(n)


## The boss left without dying: drop it and respawn at the (re-snapped) arena with its HP fraction.
func _on_boss_vanished() -> void:
	if bstate != BState.ACTIVE:
		return
	var old: Node = boss_node
	if old != null and is_instance_valid(old) and old.tree_exited.is_connected(_on_boss_tree_exited):
		old.tree_exited.disconnect(_on_boss_tree_exited)
	boss_node = null
	_pending_hp_frac = _last_hp_frac
	_pending_shield_frac = _last_shield_frac
	respawns += 1
	_spawn_tries = 0
	_spawn_retry = 0.0
	arena = _snap_ground(arena)
	spawn_pos = _snap_ground(spawn_pos)
	push_warning("BossEncounter: boss %s vanished without dying (fell out / despawned); respawning at %s with %d%% HP." \
			% [String(boss_id), str(arena), int(round(_pending_hp_frac * 100.0))])


static func _num(n: Object, key: String) -> float:
	var v: Variant = n.get(key)
	return float(v) if (v is float or v is int) else 0.0


# ---- defeat -------------------------------------------------------------------------------
func _on_bus_boss_defeated(id: StringName) -> void:
	if bstate != BState.ACTIVE:
		return
	var match_id: bool = id == boss_id
	if not match_id and boss_node != null and is_instance_valid(boss_node):
		var et: Variant = boss_node.get("enemy_type")
		match_id = et != null and StringName(str(et)) == id
		if not match_id and not _boss_alive(boss_node):
			match_id = true
	if match_id:
		_bus_defeat_seen = true
		_on_defeat_detected(false)


func _on_boss_tree_exited() -> void:
	if _cleaning or bstate != BState.ACTIVE:
		return
	if _boss_confirmed_dead(boss_node):
		_on_defeat_detected(true)
	else:
		_on_boss_vanished()


func _on_defeat_detected(from_node: bool) -> void:
	if bstate != BState.ACTIVE:
		return
	bstate = BState.DEFEATED
	hp_ratio = 0.0
	# EnemyBase bosses emit EventBus.boss_defeated themselves; only fill in for nodes that don't.
	if from_node:
		if not _self_reports(boss_node):
			MatchUtil.emit_bus(&"boss_defeated", [boss_id])
	var wd: Object = _wd()
	if wd != null and wd.has_method(&"despawn_tag"):
		wd.call(&"despawn_tag", ADD_TAG)
	_hide_ring()
	_play_finale_music()
	defeated.emit(boss_id)
	boss_defeated.emit(boss_id)


## Finale (docs/pve/requests/enemies_to_match_carillon_finale.md §2): when the Carillon Overlord falls,
## request the real Hail Purdue. hail_purdue_real is not registered with AudioDirector yet (see
## docs/pve/requests/match_to_audio_train_sfx.md), so until Audio adds it this is a silent no-op
## (EventRouter still plays the boss_down stinger). Match then proceeds to extraction as before.
func _play_finale_music() -> void:
	if _finale_music_done or boss_id != FINALE_BOSS_ID:
		return
	_finale_music_done = true
	finale_music_used = BoilermakerSpecial.audio_request_music(FINALE_MUSIC_IDS)


## Carillon Overlord P2 beat meter: boss.get_spawn_rate_mult() (1.0 normally, 1.25..2.0 in P2).
## Polled every host tick; the add timer runs that much faster (= interval / mult).
func _poll_spawn_rate_mult() -> float:
	var m: float = 1.0
	if boss_node != null and is_instance_valid(boss_node) and boss_node.has_method(&"get_spawn_rate_mult"):
		var v: Variant = boss_node.call(&"get_spawn_rate_mult")
		if (v is float or v is int) and is_finite(float(v)):
			m = clampf(float(v), 0.25, 4.0)
	return m


## Match calls this (guarded) when a peer disconnects.
func on_peer_left(_peer_id: int) -> void:
	# Boss HP stays scaled to the player count at spawn (no mid-fight rescale);
	# add waves already use the live player count each wave.
	pass


## Called by Match (host) when EventBus.squad_wiped fires during this fight.
func on_squad_wiped() -> void:
	if bstate != BState.ACTIVE:
		return
	if retakes_used >= 1:
		# Every mode (Dead Week included, per lead pacing review) gets exactly one Retake.
		_fail()
		return
	retakes_used += 1
	_heal_for_retake()
	_add_timer = ADD_FIRST_SEC
	var wd: Object = _wd()
	if wd != null and wd.has_method(&"despawn_tag"):
		wd.call(&"despawn_tag", ADD_TAG)
	announce(&"retake_exam", "Retake the Exam. The boss got its notes back. Half of them.")
	wipe_retake.emit(boss_id)


func _heal_for_retake() -> void:
	var n: Node = boss_node
	if n == null or not is_instance_valid(n):
		return
	var h: float = _num(n, "hp")
	var mh: float = _num(n, "max_hp")
	var s: float = _num(n, "shield")
	var ms: float = _num(n, "max_shield")
	var hp_gain: float = maxf(0.0, (mh - h) * RETAKE_HEAL_FRAC)
	var sh_gain: float = maxf(0.0, (ms - s) * RETAKE_HEAL_FRAC)
	if n.has_method(&"heal"):
		n.call(&"heal", hp_gain)
	elif n.has_method(&"set_health"):
		n.call(&"set_health", h + hp_gain)
	elif n.get("hp") != null:
		n.set("hp", minf(mh if mh > 0.0 else h + hp_gain, h + hp_gain))
	if sh_gain > 0.0 and n.get("shield") != null:
		n.set("shield", minf(ms, s + sh_gain))
	if n.has_method(&"emit_boss_health"):
		var ph: Variant = n.get("net_phase")
		n.call(&"emit_boss_health", int(ph) if ph is int else 1)
	_update_ratio()


func _fail() -> void:
	bstate = BState.FAILED
	_hide_ring()
	failed.emit(boss_id)
	boss_failed.emit(boss_id)


func cleanup() -> void:
	_cleaning = true
	if boss_node != null and is_instance_valid(boss_node) and used_fake:
		boss_node.queue_free()
	_hide_ring()


func _exit_tree() -> void:
	_cleaning = true


# ---- presentation -------------------------------------------------------------------------
## HUD rule: the part before " (" is the HUD title and stays <= HUD_TITLE_MAX chars (PveHUD strips a
## trailing "(...)"); details go in the parentheses / get_hud_detail().
const HUD_TITLE_MAX: int = 24


func get_hud_title() -> String:
	match bstate:
		BState.ACTIVE:
			return _fit("Defeat %s" % display_name, display_name)
		BState.DEFEATED:
			return _fit("%s down!" % display_name, "Boss down!")
		BState.FAILED:
			return "Exam failed"
	return _fit("Approach %s" % display_name, display_name)


func get_hud_detail() -> String:
	match bstate:
		BState.ACTIVE:
			var t: String = "%d%%" % int(ceil(hp_ratio * 100.0))
			if retakes_used > 0:
				t += ", Retake"
			return t
		BState.FAILED:
			return display_name
	return ""


static func _fit(full: String, short: String) -> String:
	if full.length() <= HUD_TITLE_MAX:
		return full
	if short.length() <= HUD_TITLE_MAX:
		return short
	return short.substr(0, HUD_TITLE_MAX - 1) + "…"


func get_display_text() -> String:
	var d: String = get_hud_detail()
	return get_hud_title() if d == "" else "%s (%s)" % [get_hud_title(), d]


func get_progress() -> float:
	return 1.0 - hp_ratio


func get_marker_points() -> Array:
	return [arena]


func get_net_state() -> Dictionary:
	return {"st": bstate, "t": elapsed, "rt": retakes_used, "r": hp_ratio, "a": arena, "rad": radius}


func apply_net_state(d: Dictionary) -> void:
	var prev: int = bstate
	bstate = int(d.get("st", bstate))
	elapsed = float(d.get("t", elapsed))
	retakes_used = int(d.get("rt", retakes_used))
	hp_ratio = float(d.get("r", hp_ratio))
	var na: Variant = d.get("a")
	var nr: float = float(d.get("rad", radius))
	if na is Vector3 and ((na as Vector3).distance_to(arena) > 1.0 or absf(nr - radius) > 0.5):
		arena = na
		radius = nr
		if _ring != null:
			_rebuild_ring()
	if prev != bstate:
		if bstate == BState.DEFEATED:
			_play_finale_music()          # clients hear the real Hail Purdue too
		if bstate == BState.ACTIVE:
			_build_ring()
		elif bstate == BState.DEFEATED or bstate == BState.FAILED:
			_hide_ring()


func announce(line_id: StringName, text: String) -> void:
	if match_node != null and is_instance_valid(match_node) and match_node.has_method(&"announce"):
		match_node.call(&"announce", line_id, text)
	else:
		MatchUtil.emit_bus(&"announcer_line", [line_id, text])


func _wd() -> Object:
	if match_node == null or not is_instance_valid(match_node):
		return null
	var wd: Variant = match_node.get("wave_director")
	return wd if (wd is Object and is_instance_valid(wd)) else null


## Red dashed ground ring (MultiMesh of short emissive dashes, each Y-snapped to the ground).
func _build_ring() -> void:
	if _ring != null:
		_ring.visible = true
		return
	_ring = Node3D.new()
	_ring.name = "ArenaRing"
	add_child(_ring)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = Color(1.0, 0.12, 0.08)
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(1.0, 0.1, 0.05)
	_ring_mat.emission_energy_multiplier = 3.0
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dash := BoxMesh.new()
	var circ: float = TAU * radius
	dash.size = Vector3(0.35, 0.06, circ / float(RING_SEGMENTS) * 0.55)
	dash.material = _ring_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dash
	mm.instance_count = RING_SEGMENTS
	for i in range(RING_SEGMENTS):
		var a: float = TAU * float(i) / float(RING_SEGMENTS)
		var p := Vector3(arena.x + cos(a) * radius, 0.0, arena.z + sin(a) * radius)
		p.y = MatchUtil.ground_y(world, Vector2(p.x, p.z), arena.y) + 0.08
		var b := Basis(Vector3.UP, -a)            # dash long axis (Z) tangent to the circle
		mm.set_instance_transform(i, Transform3D(b, p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.add_child(mmi)


func _hide_ring() -> void:
	if _ring != null:
		_ring.visible = false


func _process(delta: float) -> void:
	_t += delta
	if _ring_mat != null and _ring != null and _ring.visible:
		_ring_mat.emission_energy_multiplier = 2.5 + sin(_t * 4.0) * 1.0
