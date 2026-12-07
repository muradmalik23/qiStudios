extends SceneTree
## Foundation boot test (BOILER DOWN).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/foundation/boot_test.gd
## Prints PASS:/FAIL: lines; exits 0 when every check passes, 1 otherwise.
## Script errors are not visible to GDScript; the wrapper (run_boot_test.ps1)
## greps the log for "SCRIPT ERROR" / "Parse Error".

const AUTOLOADS: Array[String] = [
	"EventBus", "Settings", "GameState", "GraphicsPresetManager", "AssetRegistry",
	"AudioSynthesizer", "AudioDirector", "Net", "LanDiscovery", "Match", "SaveManager",
]
const REMOVED_AUTOLOADS: Array[String] = ["MissionManager", "CampusDirector", "ProfessorWittAdvisor"]
const TITLE_SCENE: String = "res://ui/frontend/FrontEnd.tscn"
const WORLD_SCENE: String = "res://world/PurdueOneToOneWorld.tscn"
const WORLD_CONTAINERS: Array[String] = ["Players", "Enemies", "Pickups", "Vehicles", "NPCs", "Systems"]
const TITLE_FRAMES: int = 30
const WORLD_FRAMES: int = 240

var _fails: int = 0
var _passes: int = 0


class FakePlayer extends Node:
	var hp: float = 100.0
	var shield: float = 50.0
	var last_amount: float = -1.0
	var last_type: StringName = &""
	func is_local() -> bool:
		return true
	func apply_damage(amount: float, dmg_type: StringName = &"kinetic", _source: Variant = null, _hit_pos: Variant = null) -> float:
		last_amount = amount
		last_type = dmg_type
		hp = maxf(0.0, hp - amount)
		return amount


func _check(ok: bool, label: String) -> void:
	if ok:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _wait_frames(n: int) -> void:
	for i: int in range(n):
		await process_frame


func _run() -> void:
	await _wait_frames(2)
	for a: String in AUTOLOADS:
		_check(root.get_node_or_null(NodePath(a)) != null, "autoload present: " + a)
	for a: String in REMOVED_AUTOLOADS:
		_check(root.get_node_or_null(NodePath(a)) == null, "story autoload removed: " + a)

	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null:
		for s: String in ["player_spawned", "player_downed", "player_revived", "enemy_killed",
				"sector_state_changed", "match_state_changed"]:
			_check(bus.has_signal(StringName(s)), "EventBus signal: " + s)

	_test_gamestate_shim()
	_test_savemanager_profile()

	# TitleScreen boot.
	var title_ok: bool = await _boot_scene(TITLE_SCENE, TITLE_FRAMES)
	_check(title_ok, "FrontEnd (main scene) instanced and ran %d frames" % TITLE_FRAMES)

	# World boot (offline: Net peer 1 expected to spawn via net_mount).
	var world: Node = await _boot_scene_keep(WORLD_SCENE)
	_check(world != null, "World scene instanced")
	if world != null:
		await _wait_frames(WORLD_FRAMES)
		for c: String in WORLD_CONTAINERS:
			_check(world.get_node_or_null(NodePath(c)) != null, "world container: " + c)
		if "mounts_complete" in world:
			_check(bool(world.get("mounts_complete")), "world mounts_complete == true")
		else:
			_check(false, "world exposes mounts_complete")
		if world.has_method(&"get_player_spawn_points"):
			var pts: Variant = world.call(&"get_player_spawn_points")
			_check(pts is Array and (pts as Array).size() >= 4, "world has >=4 player spawn points")
		else:
			_check(false, "world has get_player_spawn_points()")
		var players: Array[Node] = get_nodes_in_group(&"player")
		print("INFO: players in group 'player' after boot: ", players.size())
		_check(players.size() == 1, "exactly one player offline (no legacy duplicate), got %d" % players.size())
		world.queue_free()
		await _wait_frames(3)

	print("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)


func _test_gamestate_shim() -> void:
	var gs: Node = root.get_node_or_null(^"GameState")
	if gs == null:
		_check(false, "GameState exists for shim test")
		return
	for prop: String in ["mode", "difficulty", "run_seed", "threat", "sectors"]:
		_check(prop in gs, "GameState RunState field: " + prop)
	var fake := FakePlayer.new()
	fake.name = "9999"
	root.add_child(fake)
	fake.add_to_group(&"player")
	gs.call(&"apply_player_damage", 10.0)
	_check(is_equal_approx(fake.last_amount, 10.0), "apply_player_damage forwards to local player.apply_damage")
	_check(is_equal_approx(float(gs.get("hp")), 90.0), "GameState.hp mirrors local player hp")
	root.remove_child(fake)
	fake.free()


func _test_savemanager_profile() -> void:
	var sm: Node = root.get_node_or_null(^"SaveManager")
	if sm == null:
		_check(false, "SaveManager exists")
		return
	for m: String in ["get_profile", "add_credit_hours", "unlock", "has_unlock", "set_player_name", "save_profile"]:
		_check(sm.has_method(StringName(m)), "SaveManager profile API: " + m)
	var p: Variant = sm.call(&"get_profile")
	_check(p is Dictionary and (p as Dictionary).has("credit_hours") and (p as Dictionary).has("unlocks"),
		"SaveManager.get_profile() has credit_hours/unlocks")


func _boot_scene(path: String, frames: int) -> bool:
	var inst: Node = await _boot_scene_keep(path)
	if inst == null:
		return false
	await _wait_frames(frames)
	var alive: bool = is_instance_valid(inst)
	if alive:
		inst.queue_free()
		await _wait_frames(3)
	return alive


func _boot_scene_keep(path: String) -> Node:
	if not ResourceLoader.exists(path):
		print("INFO: missing scene ", path)
		return null
	var ps: PackedScene = load(path) as PackedScene
	if ps == null:
		return null
	var inst: Node = ps.instantiate()
	if inst == null:
		return null
	root.add_child(inst)
	await process_frame
	return inst
