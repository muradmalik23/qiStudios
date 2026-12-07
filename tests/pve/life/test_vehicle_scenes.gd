extends SceneTree
## Headless: every vehicle scene instantiates with the net layer (NetSync, seats, groups).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/test_vehicle_scenes.gd

const VehicleSpawnerSetup = preload("res://entities/vehicles/net/VehicleSpawnerSetup.gd")
const SCENES: Array[String] = [
	"res://entities/vehicles/BaseVehicle.tscn",
	"res://entities/vehicles/BoilermakerSpecial.tscn",
	"res://entities/vehicles/HoverMicro.tscn",
	"res://entities/vehicles/InterceptorEV.tscn",
	"res://entities/vehicles/StarshipCarrier.tscn",
]
const EXPECTED_SEATS: Dictionary = {
	"veh_spin_scooter": 1, "veh_turbo_gator": 4, "veh_pupd_interceptor": 4, "veh_boilermaker_special": 6,
}

var _fails: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		_fails += 1


func _run() -> void:
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	for path: String in SCENES:
		var ps: PackedScene = load(path) as PackedScene
		_check(ps != null, "load %s" % path)
		if ps == null:
			continue
		var v: Node = ps.instantiate()
		world.add_child(v)
		await physics_frame
		var ns: MultiplayerSynchronizer = v.get_node_or_null("NetSync") as MultiplayerSynchronizer
		var props: int = ns.replication_config.get_properties().size() if ns != null and ns.replication_config != null else 0
		var spec: String = str(v.get(&"vehicle_spec_id"))
		var seats: int = int(v.call(&"get_seat_count"))
		print("  %s spec=%s seats=%d netsync_props=%d" % [path.get_file(), spec, seats, props])
		_check(ns != null and props >= 6, "%s has NetSync with >= 6 props" % path.get_file())
		_check(v.is_in_group(&"robot_target") and v.is_in_group(&"vehicles"), "%s groups" % path.get_file())
		if EXPECTED_SEATS.has(spec):
			_check(seats == int(EXPECTED_SEATS[spec]), "%s seat count %d" % [path.get_file(), seats])
		v.queue_free()
		await physics_frame
	for spec_id: StringName in VehicleSpawnerSetup.spec_ids():
		print("  spec %s -> %s" % [spec_id, VehicleSpawnerSetup.scene_path_for(spec_id)])
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
