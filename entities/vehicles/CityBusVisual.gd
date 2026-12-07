extends Node3D
## CityBus near-LOD visual: an original-livery 40-ft low-floor transit bus.
## Root of res://entities/vehicles/CityBus.tscn. Used by Rest Stops (fast travel) and by TrafficManager (near LOD).
##
## API (life CONTRACT §3):
##   set_doors_open(open: bool)          animated plug doors (front + rear, curb side = +X)
##   set_destination_sign(text: String)  lit amber sign (front, curb side, rear)
##   set_wheel_speed(mps: float)         wheel spin (m/s, + = forward)
##   set_hazards(on: bool)               blinking amber corner lamps
## Extras: set_brake(on), set_interior_lights(on), get_seat_count(), get_seat(i) -> Marker3D,
##   is_doors_open(), get_doors_open_amount(), signal doors_finished(open)
## Sockets (Marker3D children, authored in the .tscn and kept in sync here): DoorFront, DoorRear,
##   Seat_0..Seat_36 (sitting point, facing -Z), CameraRide.
## Orientation: faces -Z, ground at y = 0, length 12.2 m, width 2.59 m.

signal doors_finished(open: bool)

const Kit := preload("res://entities/vehicles/traffic/TrafficMeshKit.gd")

const LEN := 12.2
const HL := 6.1
const HW := 1.295
const FLOOR_Y := 0.38
const SILL_Y := 1.18
const WIN_TOP := 2.46
const ROOF_Y := 2.98
const WHEEL_R := 0.5
const WHEEL_W := 0.30
const AXLE_F := -3.8
const AXLE_R := 3.4
const DOOR_F := Vector2(-5.75, -4.55)   # z range, front door
const DOOR_R := Vector2(0.10, 1.35)     # z range, rear door
const DOOR_TOP := 2.56
const DOOR_ANIM_SEC := 1.1

const BODY := Color(0.93, 0.93, 0.91)
const SKIRT := Color(0.07, 0.075, 0.085)
const GOLD := Color(0.81, 0.73, 0.57)
const OLD_GOLD := Color(0.76, 0.56, 0.05)
const TRIM := Color(0.05, 0.05, 0.055)
const SIGN_AMBER := Color(1.0, 0.64, 0.12)

@export var destination_text: String = "12 CAMPUS LOOP"
@export var start_doors_open: bool = false

var _built: bool = false
var _body_mi: MeshInstance3D
var _glass_mi: MeshInstance3D
var _wheels: Array[Node3D] = []
var _door_leaves: Array[Dictionary] = []   # {node, base:Vector3, dir:float}
var _sign_labels: Array[Label3D] = []
var _interior_light: OmniLight3D
var _door_t: float = 0.0
var _door_target: float = 0.0
var _wheel_speed: float = 0.0
var _wheel_angle: float = 0.0
var _hazards: bool = false
var _brake: bool = false


static func seat_layout() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i: int in range(10):
		var z: float = -3.0 + float(i) * 0.8
		out.append(Vector3(-0.92, 0.0, z))
		out.append(Vector3(-0.47, 0.0, z))
	for z: float in [-2.7, -1.9, -1.1, 2.2, 3.0, 3.8]:
		out.append(Vector3(0.47, 0.0, z))
		out.append(Vector3(0.92, 0.0, z))
	for x: float in [-0.96, -0.48, 0.0, 0.48, 0.96]:
		out.append(Vector3(x, 0.0, 5.05))
	return out


func _ready() -> void:
	ensure_built()
	set_doors_open(start_doors_open)
	_door_t = _door_target
	_apply_doors()


func ensure_built() -> void:
	if _built:
		return
	_built = true
	_build_body()
	_build_glass()
	_build_wheels()
	_build_doors()
	_build_signs()
	_build_light()
	_sync_sockets()
	set_destination_sign(destination_text)
	_apply_state_flags()


# ------------------------------------------------------------------------------------------------
# Public API
# ------------------------------------------------------------------------------------------------

func set_doors_open(open: bool) -> void:
	_door_target = 1.0 if open else 0.0
	set_process(true)


func is_doors_open() -> bool:
	return _door_target > 0.5


func get_doors_open_amount() -> float:
	return _door_t


func set_destination_sign(text: String) -> void:
	destination_text = text
	for i: int in range(_sign_labels.size()):
		var lbl: Label3D = _sign_labels[i]
		if lbl.name == &"SignRear":
			var parts: PackedStringArray = text.split(" ", false, 1)
			lbl.text = parts[0] if parts.size() > 0 else text
		else:
			lbl.text = text.to_upper()


func set_wheel_speed(mps: float) -> void:
	_wheel_speed = mps
	if absf(mps) > 0.001:
		set_process(true)


func set_hazards(on: bool) -> void:
	if _hazards == on:
		return
	_hazards = on
	_apply_state_flags()


func set_brake(on: bool) -> void:
	if _brake == on:
		return
	_brake = on
	_apply_state_flags()


func set_interior_lights(on: bool) -> void:
	if _interior_light != null:
		_interior_light.visible = on


func get_seat_count() -> int:
	return seat_layout().size()


func get_seat(i: int) -> Marker3D:
	return get_node_or_null("Seat_%d" % i) as Marker3D


func _process(delta: float) -> void:
	var animating: bool = false
	if not is_equal_approx(_door_t, _door_target):
		var was_open: bool = _door_t >= 1.0
		_door_t = move_toward(_door_t, _door_target, delta / DOOR_ANIM_SEC)
		_apply_doors()
		animating = true
		if is_equal_approx(_door_t, _door_target) and (_door_t >= 1.0) != was_open:
			doors_finished.emit(_door_t >= 1.0)
	if absf(_wheel_speed) > 0.001:
		_wheel_angle = wrapf(_wheel_angle + _wheel_speed / WHEEL_R * delta, -TAU, TAU)
		for w: Node3D in _wheels:
			var left: bool = w.position.x < 0.0
			w.rotation = Vector3(0.0 if left else 0.0, PI if left else 0.0, 0.0)
			w.rotate_object_local(Vector3.RIGHT, (_wheel_angle if left else -_wheel_angle))
		animating = true
	if not animating:
		set_process(false)


func _apply_state_flags() -> void:
	if _body_mi != null:
		_body_mi.set_instance_shader_parameter(&"state_flags", Kit.flags_value(_brake, _hazards))


func _apply_doors() -> void:
	var t: float = _door_t
	var out_t: float = smoothstep(0.0, 0.3, t)
	var slide_t: float = smoothstep(0.2, 1.0, t)
	for leaf: Dictionary in _door_leaves:
		var n: Node3D = leaf.node
		var base: Vector3 = leaf.base
		n.position = base + Vector3(0.11 * out_t, 0.0, float(leaf.dir) * 0.54 * slide_t)


# ------------------------------------------------------------------------------------------------
# Construction
# ------------------------------------------------------------------------------------------------

func _panel(st: SurfaceTool, x: float, z0: float, z1: float, y0: float, y1: float, col: Color, ch: float = Kit.CH_PLAIN, t: float = 0.05) -> void:
	# thin wall panel on a side plane (both faces render)
	var xi: float = x - signf(x) * t
	Kit.box(st, Vector3(minf(x, xi), y0, z0), Vector3(maxf(x, xi), y1, z1), col, ch, false)


func _build_body() -> void:
	var st := Kit.new_st()
	# --- floor, chassis, roof ---
	Kit.box(st, Vector3(-HW + 0.02, 0.30, -HL + 0.05), Vector3(HW - 0.02, FLOOR_Y, HL - 0.05), Color(0.32, 0.33, 0.34), Kit.CH_PLAIN, false)
	Kit.box(st, Vector3(-HW + 0.05, FLOOR_Y, -HL + 0.4), Vector3(HW - 0.05, FLOOR_Y + 0.004, HL - 0.3), Color(0.24, 0.25, 0.26), Kit.CH_PLAIN)
	Kit.box(st, Vector3(-HW, ROOF_Y - 0.06, -HL), Vector3(HW, ROOF_Y, HL), BODY, Kit.CH_PLAIN, false)
	Kit.box(st, Vector3(-HW + 0.06, ROOF_Y - 0.10, -HL + 0.1), Vector3(HW - 0.06, ROOF_Y - 0.06, HL - 0.1), Color(0.86, 0.86, 0.84), Kit.CH_PLAIN, false)
	# roof HVAC / battery pods, rounded roof edge
	Kit.loft(st, [[-2.6, ROOF_Y, ROOF_Y + 0.05, 0.95, 0.92], [-2.4, ROOF_Y, ROOF_Y + 0.26, 0.95, 0.85], [3.6, ROOF_Y, ROOF_Y + 0.26, 0.95, 0.85], [3.8, ROOF_Y, ROOF_Y + 0.05, 0.95, 0.92]],
		[[Kit.CH_PLAIN, Color(0.84, 0.84, 0.83), Kit.CH_PLAIN, Color(0.80, 0.80, 0.79)]], Color(0.8, 0.8, 0.79), Kit.CH_PLAIN)
	Kit.box(st, Vector3(-0.5, ROOF_Y + 0.26, 0.3), Vector3(0.5, ROOF_Y + 0.30, 1.6), Color(0.2, 0.2, 0.22), Kit.CH_PLAIN)
	# --- left side (street side, no doors) ---
	_panel(st, -HW, -HL + 0.1, HL - 0.05, 0.32, SILL_Y, BODY)
	_panel(st, -HW, -HL + 0.1, HL - 0.05, WIN_TOP, ROOF_Y - 0.04, BODY)
	# --- right side (curb side) with door openings ---
	var right_spans: Array[Vector2] = [Vector2(-HL + 0.1, DOOR_F.x), Vector2(DOOR_F.y, DOOR_R.x), Vector2(DOOR_R.y, HL - 0.05)]
	for sp: Vector2 in right_spans:
		_panel(st, HW, sp.x, sp.y, 0.32, SILL_Y, BODY)
		_panel(st, HW, sp.x, sp.y, WIN_TOP, ROOF_Y - 0.04, BODY)
	for dz: Vector2 in [DOOR_F, DOOR_R]:
		_panel(st, HW, dz.x, dz.y, DOOR_TOP, ROOF_Y - 0.04, BODY)
		# door frame jambs (dark rubber)
		Kit.box(st, Vector3(HW - 0.06, 0.32, dz.x - 0.05), Vector3(HW + 0.01, DOOR_TOP, dz.x), TRIM, Kit.CH_PLAIN)
		Kit.box(st, Vector3(HW - 0.06, 0.32, dz.y), Vector3(HW + 0.01, DOOR_TOP, dz.y + 0.05), TRIM, Kit.CH_PLAIN)
		Kit.box(st, Vector3(HW - 0.06, DOOR_TOP - 0.04, dz.x), Vector3(HW + 0.01, DOOR_TOP + 0.02, dz.y), TRIM, Kit.CH_PLAIN)
		# yellow step-edge strip on the floor
		Kit.box(st, Vector3(HW - 0.30, FLOOR_Y, dz.x), Vector3(HW - 0.05, FLOOR_Y + 0.008, dz.y), Color(0.95, 0.75, 0.05), Kit.CH_PLAIN)
	# window pillars (black) on both sides, skipping the door openings on the right
	var pz: float = -HL + 0.55
	while pz < HL - 0.3:
		Kit.box(st, Vector3(-HW - 0.012, SILL_Y, pz - 0.06), Vector3(-HW + 0.05, WIN_TOP, pz + 0.06), TRIM, Kit.CH_PLAIN)
		var in_door: bool = (pz > DOOR_F.x - 0.1 and pz < DOOR_F.y + 0.1) or (pz > DOOR_R.x - 0.1 and pz < DOOR_R.y + 0.1)
		if not in_door:
			Kit.box(st, Vector3(HW - 0.05, SILL_Y, pz - 0.06), Vector3(HW + 0.012, WIN_TOP, pz + 0.06), TRIM, Kit.CH_PLAIN)
		pz += 1.45
	# black window surround bands
	Kit.box(st, Vector3(-HW - 0.014, SILL_Y - 0.06, -HL + 0.1), Vector3(-HW + 0.02, SILL_Y, HL - 0.05), TRIM, Kit.CH_PLAIN)
	Kit.box(st, Vector3(-HW - 0.014, WIN_TOP, -HL + 0.1), Vector3(-HW + 0.02, WIN_TOP + 0.06, HL - 0.05), TRIM, Kit.CH_PLAIN)
	for sp: Vector2 in right_spans:
		Kit.box(st, Vector3(HW - 0.02, SILL_Y - 0.06, sp.x), Vector3(HW + 0.014, SILL_Y, sp.y), TRIM, Kit.CH_PLAIN)
		Kit.box(st, Vector3(HW - 0.02, WIN_TOP, sp.x), Vector3(HW + 0.014, WIN_TOP + 0.06, sp.y), TRIM, Kit.CH_PLAIN)
	# --- livery: black skirt, gold beltline, old-gold rear sweep ---
	Kit.box(st, Vector3(-HW - 0.012, 0.30, -HL + 0.1), Vector3(-HW + 0.01, 0.56, HL - 0.05), SKIRT, Kit.CH_PLAIN)
	for sp: Vector2 in right_spans:
		Kit.box(st, Vector3(HW - 0.01, 0.30, sp.x), Vector3(HW + 0.012, 0.56, sp.y), SKIRT, Kit.CH_PLAIN)
		Kit.box(st, Vector3(HW - 0.01, 0.86, sp.x), Vector3(HW + 0.016, 0.98, sp.y), GOLD, Kit.CH_PLAIN)
	Kit.box(st, Vector3(-HW - 0.016, 0.86, -HL + 0.1), Vector3(-HW + 0.01, 0.98, HL - 0.05), GOLD, Kit.CH_PLAIN)
	for side: float in [-1.0, 1.0]:
		var x: float = side * (HW + 0.02)
		var n := Vector3(side, 0, 0)
		# diagonal sweep rising toward the rear
		Kit.quad_n(st, Vector3(x, 0.56, 1.6), Vector3(x, 0.56, HL - 0.05), Vector3(x, SILL_Y - 0.06, HL - 0.05), Vector3(x, SILL_Y - 0.06, 3.4), n, OLD_GOLD, Kit.CH_PLAIN)
		Kit.quad_n(st, Vector3(x + side * 0.002, 0.56, 3.0), Vector3(x + side * 0.002, 0.56, HL - 0.05), Vector3(x + side * 0.002, 0.80, HL - 0.05), Vector3(x + side * 0.002, 0.80, 4.0), n, GOLD, Kit.CH_PLAIN)
		# wheel wells
		for az: float in [AXLE_F, AXLE_R]:
			Kit.side_arch(st, side * (HW + 0.025), az, WHEEL_R, WHEEL_R + 0.1, side > 0.0, Color(0.015, 0.015, 0.017))
	# --- front ---
	var fz: float = -HL
	Kit.box(st, Vector3(-HW, 0.30, fz), Vector3(HW, 1.02, fz + 0.06), BODY, Kit.CH_PLAIN, false)
	Kit.box(st, Vector3(-HW - 0.01, 0.30, fz - 0.03), Vector3(HW + 0.01, 0.56, fz + 0.06), SKIRT, Kit.CH_PLAIN)
	Kit.box(st, Vector3(-HW, 0.86, fz - 0.012), Vector3(HW, 0.98, fz + 0.01), GOLD, Kit.CH_PLAIN)
	Kit.box(st, Vector3(-HW, 2.46, fz - 0.01), Vector3(HW, ROOF_Y, fz + 0.06), BODY, Kit.CH_PLAIN, false)
	Kit.box(st, Vector3(-HW * 0.86, 2.50, fz - 0.03), Vector3(HW * 0.86, 2.90, fz + 0.02), Color(0.02, 0.02, 0.025), Kit.CH_PLAIN)
	Kit.box(st, Vector3(-HW, 1.0, fz - 0.02), Vector3(-HW + 0.08, 2.46, fz + 0.06), TRIM, Kit.CH_PLAIN)
	Kit.box(st, Vector3(HW - 0.08, 1.0, fz - 0.02), Vector3(HW, 2.46, fz + 0.06), TRIM, Kit.CH_PLAIN)
	Kit.box(st, Vector3(-0.03, 1.0, fz - 0.02), Vector3(0.03, 2.46, fz + 0.04), TRIM, Kit.CH_PLAIN)
	# headlamp clusters + indicators + bike rack
	for side: float in [-1.0, 1.0]:
		var xa: float = side * 0.72
		var xb: float = side * 1.12
		Kit.box(st, Vector3(minf(xa, xb), 0.62, fz - 0.05), Vector3(maxf(xa, xb), 0.80, fz), Color(0.03, 0.03, 0.035), Kit.CH_PLAIN)
		Kit.box(st, Vector3(minf(xa, xb) + 0.03, 0.645, fz - 0.06), Vector3(maxf(xa, xb) - 0.15, 0.775, fz - 0.04), Color(1.0, 0.95, 0.86), Kit.CH_HEAD)
		Kit.box(st, Vector3(maxf(xa, xb) - 0.13 if side > 0.0 else minf(xa, xb) + 0.27, 0.645, fz - 0.06), Vector3(maxf(xa, xb) - 0.03 if side > 0.0 else minf(xa, xb) + 0.37, 0.775, fz - 0.04), Color(1.0, 0.55, 0.05), Kit.CH_INDICATOR)
		# mirrors on arms
		Kit.box(st, Vector3(side * HW - 0.02, 2.2, fz + 0.15), Vector3(side * (HW + 0.32), 2.24, fz + 0.2), TRIM, Kit.CH_PLAIN)
		Kit.box(st, Vector3(side * (HW + 0.28) - 0.06, 1.75, fz + 0.1), Vector3(side * (HW + 0.28) + 0.06, 2.22, fz + 0.24), TRIM, Kit.CH_PLAIN)
	Kit.box(st, Vector3(-0.9, 0.42, fz - 0.42), Vector3(0.9, 0.46, fz - 0.06), Color(0.15, 0.15, 0.16), Kit.CH_METAL)
	Kit.box(st, Vector3(-0.9, 0.46, fz - 0.42), Vector3(-0.86, 0.9, fz - 0.06), Color(0.15, 0.15, 0.16), Kit.CH_METAL)
	Kit.box(st, Vector3(0.86, 0.46, fz - 0.42), Vector3(0.9, 0.9, fz - 0.06), Color(0.15, 0.15, 0.16), Kit.CH_METAL)
	# --- rear ---
	var rz: float = HL
	Kit.box(st, Vector3(-HW, 0.30, rz - 0.06), Vector3(HW, ROOF_Y, rz), BODY, Kit.CH_PLAIN, false)
	Kit.box(st, Vector3(-HW - 0.01, 0.30, rz - 0.06), Vector3(HW + 0.01, 0.56, rz + 0.03), SKIRT, Kit.CH_PLAIN)
	Kit.box(st, Vector3(-0.85, 0.75, rz), Vector3(0.85, 1.55, rz + 0.02), Color(0.12, 0.12, 0.13), Kit.CH_PLAIN)
	for k: int in range(6):
		Kit.box(st, Vector3(-0.8, 0.8 + float(k) * 0.12, rz + 0.02), Vector3(0.8, 0.84 + float(k) * 0.12, rz + 0.035), Color(0.05, 0.05, 0.05), Kit.CH_PLAIN)
	Kit.box(st, Vector3(-0.95, 2.0, rz), Vector3(0.95, 2.62, rz + 0.012), Color(0.04, 0.05, 0.06), Kit.CH_GLASS)
	Kit.box(st, Vector3(-0.35, 2.66, rz), Vector3(0.35, 2.88, rz + 0.03), Color(0.02, 0.02, 0.025), Kit.CH_PLAIN)
	for side: float in [-1.0, 1.0]:
		var x0: float = side * 1.08
		var x1: float = side * 1.24
		Kit.box(st, Vector3(minf(x0, x1), 1.05, rz), Vector3(maxf(x0, x1), 1.45, rz + 0.03), Color(0.85, 0.05, 0.04), Kit.CH_TAIL)
		Kit.box(st, Vector3(minf(x0, x1), 0.85, rz), Vector3(maxf(x0, x1), 1.02, rz + 0.03), Color(1.0, 0.55, 0.05), Kit.CH_INDICATOR)
		Kit.box(st, Vector3(minf(x0, x1), 2.75, rz), Vector3(maxf(x0, x1), 2.85, rz + 0.03), Color(0.85, 0.05, 0.04), Kit.CH_TAIL)
	# --- interior ---
	_build_interior(st)
	_body_mi = MeshInstance3D.new()
	_body_mi.name = "Body"
	_body_mi.mesh = Kit.commit(st, null, Kit.near_material())
	add_child(_body_mi)


func _build_interior(st: SurfaceTool) -> void:
	var fabric := Color(0.10, 0.20, 0.40)
	var fabric_gold := Color(0.55, 0.47, 0.25)
	var frame := Color(0.55, 0.56, 0.58)
	var pole := Color(0.95, 0.72, 0.05)
	var wall := Color(0.82, 0.82, 0.80)
	# inner wall lining below windows (slightly lighter so it reads through glass)
	Kit.box(st, Vector3(-HW + 0.05, FLOOR_Y, -HL + 0.3), Vector3(-HW + 0.08, SILL_Y, HL - 0.1), wall, Kit.CH_PLAIN)
	# ceiling light strips (always lit)
	for side: float in [-1.0, 1.0]:
		Kit.box(st, Vector3(side * 0.78 - 0.07, ROOF_Y - 0.13, -HL + 0.8), Vector3(side * 0.78 + 0.07, ROOF_Y - 0.10, HL - 0.5), Color(1.0, 0.96, 0.88), Kit.CH_LIT)
		# ad-card strip above windows
		Kit.box(st, Vector3(side * (HW - 0.06) - 0.03, WIN_TOP - 0.02, -HL + 0.8), Vector3(side * (HW - 0.06) + 0.03, WIN_TOP + 0.3, HL - 0.4), Color(0.75, 0.66, 0.40), Kit.CH_PLAIN)
	# seats
	for sp: Vector3 in seat_layout():
		var x: float = sp.x
		var z: float = sp.z
		var bench: bool = z > 4.9
		var cy: float = FLOOR_Y + 0.42
		Kit.box(st, Vector3(x - 0.06, FLOOR_Y, z - 0.05), Vector3(x + 0.06, cy - 0.06, z + 0.08), frame, Kit.CH_METAL)
		Kit.box(st, Vector3(x - 0.21, cy - 0.07, z - 0.22), Vector3(x + 0.21, cy, z + 0.2), fabric, Kit.CH_PLAIN)
		Kit.box(st, Vector3(x - 0.21, cy, z + 0.14), Vector3(x + 0.21, cy + 0.58, z + 0.22), fabric, Kit.CH_PLAIN)
		Kit.box(st, Vector3(x - 0.15, cy + 0.42, z + 0.135), Vector3(x + 0.15, cy + 0.50, z + 0.14), fabric_gold, Kit.CH_PLAIN)
		if not bench:
			Kit.box(st, Vector3(x - 0.22, cy + 0.54, z + 0.12), Vector3(x + 0.22, cy + 0.6, z + 0.24), frame, Kit.CH_METAL)
	# stanchions + grab rails
	for z: float in [-4.3, -3.0, -1.4, 0.0, 1.5, 3.0, 4.4]:
		Kit.cyl_y(st, Vector3(-0.22, FLOOR_Y, z), 0.022, ROOF_Y - 0.1 - FLOOR_Y, 6, pole, Kit.CH_PLAIN)
	Kit.box(st, Vector3(-0.24, ROOF_Y - 0.36, -4.6), Vector3(-0.2, ROOF_Y - 0.32, 4.6), pole, Kit.CH_PLAIN)
	Kit.box(st, Vector3(0.2, ROOF_Y - 0.36, -4.0), Vector3(0.24, ROOF_Y - 0.32, 4.6), frame, Kit.CH_METAL)
	# driver area: seat, dash, steering wheel, farebox, partition
	Kit.box(st, Vector3(-1.05, FLOOR_Y + 0.25, -5.25), Vector3(-0.55, FLOOR_Y + 0.55, -4.75), Color(0.08, 0.08, 0.09), Kit.CH_PLAIN)
	Kit.box(st, Vector3(-1.05, FLOOR_Y + 0.55, -4.82), Vector3(-0.55, FLOOR_Y + 1.25, -4.72), Color(0.08, 0.08, 0.09), Kit.CH_PLAIN)
	Kit.box(st, Vector3(-HW + 0.06, 0.9, -HL + 0.08), Vector3(HW - 0.06, 1.12, -HL + 0.75), Color(0.1, 0.1, 0.11), Kit.CH_PLAIN)
	Kit.box(st, Vector3(-0.98, 1.12, -5.62), Vector3(-0.62, 1.15, -5.5), Color(0.12, 0.12, 0.13), Kit.CH_PLAIN)
	Kit.box(st, Vector3(-0.9, 1.02, -5.62), Vector3(-0.7, 1.14, -5.55), Color(0.2, 0.6, 0.9), Kit.CH_LIT)
	Kit.box(st, Vector3(-0.35, FLOOR_Y, -5.1), Vector3(-0.12, FLOOR_Y + 1.1, -4.85), Color(0.25, 0.26, 0.28), Kit.CH_METAL)
	Kit.box(st, Vector3(-0.32, FLOOR_Y + 0.9, -5.06), Vector3(-0.15, FLOOR_Y + 1.0, -5.04), Color(0.2, 0.9, 0.4), Kit.CH_LIT)
	Kit.box(st, Vector3(-1.2, FLOOR_Y, -4.6), Vector3(-0.42, FLOOR_Y + 1.6, -4.56), Color(0.3, 0.32, 0.34), Kit.CH_METAL)
	# wheel-well humps
	for az: float in [AXLE_F, AXLE_R]:
		for side: float in [-1.0, 1.0]:
			var xa: float = side * (HW - 0.06)
			var xb: float = side * (HW - 0.5)
			if side > 0.0 and az < 0.0:
				continue
			Kit.box(st, Vector3(minf(xa, xb), FLOOR_Y, az - 0.6), Vector3(maxf(xa, xb), FLOOR_Y + 0.5, az + 0.6), Color(0.3, 0.31, 0.32), Kit.CH_PLAIN)
	# wheelchair bay + stop-request strip
	Kit.box(st, Vector3(0.6, FLOOR_Y + 0.6, -0.9), Vector3(HW - 0.06, FLOOR_Y + 0.66, -0.2), frame, Kit.CH_METAL)
	Kit.box(st, Vector3(-HW + 0.07, SILL_Y - 0.08, -3.5), Vector3(-HW + 0.09, SILL_Y - 0.05, 4.8), Color(0.85, 0.1, 0.1), Kit.CH_PLAIN)


func _build_glass() -> void:
	var st := Kit.new_st()
	var col := Color(1, 1, 1)
	# side windows
	Kit.box(st, Vector3(-HW - 0.004, SILL_Y, -HL + 0.1), Vector3(-HW + 0.006, WIN_TOP, HL - 0.05), col, 0.0, false)
	var spans: Array[Vector2] = [Vector2(-HL + 0.1, DOOR_F.x), Vector2(DOOR_F.y, DOOR_R.x), Vector2(DOOR_R.y, HL - 0.05)]
	for sp: Vector2 in spans:
		Kit.box(st, Vector3(HW - 0.006, SILL_Y, sp.x), Vector3(HW + 0.004, WIN_TOP, sp.y), col, 0.0, false)
	# windshield (slight rake)
	Kit.quad_n(st, Vector3(-HW + 0.05, 1.02, -HL - 0.02), Vector3(HW - 0.05, 1.02, -HL - 0.02), Vector3(HW - 0.05, 2.46, -HL + 0.04), Vector3(-HW + 0.05, 2.46, -HL + 0.04), Vector3(0, 0.05, -1).normalized(), col, 0.0)
	_glass_mi = MeshInstance3D.new()
	_glass_mi.name = "Glass"
	_glass_mi.mesh = Kit.commit(st, null, Kit.clear_glass_material())
	_glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glass_mi)


func _build_wheels() -> void:
	var wm: ArrayMesh = Kit.wheel_mesh(WHEEL_R, WHEEL_W)
	for az: float in [AXLE_F, AXLE_R]:
		for side: float in [-1.0, 1.0]:
			var w := MeshInstance3D.new()
			w.name = "Wheel_%s_%s" % ["F" if az < 0.0 else "R", "R" if side > 0.0 else "L"]
			w.mesh = wm
			w.position = Vector3(side * 1.165, WHEEL_R, az)
			if side < 0.0:
				w.rotation.y = PI
			add_child(w)
			_wheels.append(w)


func _build_doors() -> void:
	for dz: Vector2 in [DOOR_F, DOOR_R]:
		var mid: float = (dz.x + dz.y) * 0.5
		var half: float = (dz.y - dz.x) * 0.5
		for k: int in range(2):
			var dir: float = -1.0 if k == 0 else 1.0
			var leaf := Node3D.new()
			leaf.name = "DoorLeaf_%s_%d" % ["F" if dz.x < -3.0 else "R", k]
			var base := Vector3(HW - 0.02, 0.0, mid + dir * half * 0.5)
			leaf.position = base
			add_child(leaf)
			var st := Kit.new_st()
			var hz: float = half * 0.5
			var fr := Color(0.12, 0.12, 0.13)
			Kit.box(st, Vector3(-0.02, 0.34, -hz), Vector3(0.025, 0.52, hz), fr, Kit.CH_PLAIN, false)
			Kit.box(st, Vector3(-0.02, DOOR_TOP - 0.12, -hz), Vector3(0.025, DOOR_TOP - 0.02, hz), fr, Kit.CH_PLAIN, false)
			Kit.box(st, Vector3(-0.02, 0.52, -hz), Vector3(0.025, DOOR_TOP - 0.12, -hz + 0.06), fr, Kit.CH_PLAIN, false)
			Kit.box(st, Vector3(-0.02, 0.52, hz - 0.06), Vector3(0.025, DOOR_TOP - 0.12, hz), fr, Kit.CH_PLAIN, false)
			Kit.box(st, Vector3(-0.03, 1.15, -hz + 0.06), Vector3(0.035, 1.19, hz - 0.06), Color(0.6, 0.6, 0.62), Kit.CH_METAL, false)
			var mi := MeshInstance3D.new()
			mi.mesh = Kit.commit(st, null, Kit.near_material())
			leaf.add_child(mi)
			var gst := Kit.new_st()
			Kit.box(gst, Vector3(-0.004, 0.52, -hz + 0.06), Vector3(0.004, DOOR_TOP - 0.12, hz - 0.06), Color(1, 1, 1), 0.0, false)
			var gmi := MeshInstance3D.new()
			gmi.mesh = Kit.commit(gst, null, Kit.clear_glass_material())
			gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			leaf.add_child(gmi)
			_door_leaves.append({"node": leaf, "base": base, "dir": dir})


func _make_label(nm: String, pos: Vector3, rot_y: float, px: float, font_size: int, col: Color, unshaded: bool) -> Label3D:
	var l := Label3D.new()
	l.name = nm
	l.position = pos
	l.rotation.y = rot_y
	l.pixel_size = px
	l.font_size = font_size
	l.modulate = col
	l.outline_size = 0
	l.shaded = not unshaded
	l.double_sided = false
	l.no_depth_test = false
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(l)
	return l


func _build_signs() -> void:
	# lit destination signs (front, curb side above front door, rear route number)
	var front := _make_label("SignFront", Vector3(0.0, 2.70, -HL - 0.035), PI, 0.0032, 96, SIGN_AMBER, true)
	front.width = 700.0
	front.autowrap_mode = TextServer.AUTOWRAP_OFF
	_sign_labels.append(front)
	var side := _make_label("SignSide", Vector3(HW + 0.02, WIN_TOP - 0.16, -3.6), PI * 0.5, 0.0022, 72, SIGN_AMBER, true)
	_sign_labels.append(side)
	var rear := _make_label("SignRear", Vector3(0.0, 2.77, HL + 0.035), 0.0, 0.004, 64, SIGN_AMBER, true)
	_sign_labels.append(rear)
	# side-sign backing panel lives in the body mesh? keep a small dark plate here
	var plate := MeshInstance3D.new()
	var st := Kit.new_st()
	Kit.box(st, Vector3(HW + 0.005, WIN_TOP - 0.28, -4.4), Vector3(HW + 0.015, WIN_TOP - 0.04, -2.8), Color(0.02, 0.02, 0.025), Kit.CH_PLAIN, false)
	plate.mesh = Kit.commit(st, null, Kit.near_material())
	add_child(plate)
	# fleet branding (shaded, painted look)
	_make_label("BrandR", Vector3(HW + 0.03, 1.55, 2.6), PI * 0.5, 0.0045, 96, Color(0.08, 0.08, 0.09), false).text = "CITYBUS"
	_make_label("BrandL", Vector3(-HW - 0.03, 1.55, -0.5), -PI * 0.5, 0.0045, 96, Color(0.08, 0.08, 0.09), false).text = "CITYBUS"
	_make_label("TagR", Vector3(HW + 0.03, 0.72, -1.6), PI * 0.5, 0.0028, 64, Color(0.9, 0.9, 0.9), false).text = "Campus Connector  ·  Fleet 4207"
	_make_label("TagL", Vector3(-HW - 0.03, 0.72, 0.6), -PI * 0.5, 0.0028, 64, Color(0.9, 0.9, 0.9), false).text = "Campus Connector  ·  Fleet 4207"
	_make_label("FleetFront", Vector3(0.0, 1.08, -HL - 0.04), PI, 0.003, 64, Color(0.08, 0.08, 0.09), false).text = "4207"


func _build_light() -> void:
	_interior_light = OmniLight3D.new()
	_interior_light.name = "InteriorLight"
	_interior_light.position = Vector3(0.0, ROOF_Y - 0.3, 0.0)
	_interior_light.omni_range = 7.5
	_interior_light.light_energy = 0.9
	_interior_light.light_color = Color(1.0, 0.95, 0.86)
	_interior_light.shadow_enabled = false
	add_child(_interior_light)


func _sync_sockets() -> void:
	var df := _ensure_marker("DoorFront")
	df.position = Vector3(HW + 0.7, 0.0, (DOOR_F.x + DOOR_F.y) * 0.5)
	df.rotation = Vector3(0.0, PI * 0.5, 0.0)
	var dr := _ensure_marker("DoorRear")
	dr.position = Vector3(HW + 0.7, 0.0, (DOOR_R.x + DOOR_R.y) * 0.5)
	dr.rotation = Vector3(0.0, PI * 0.5, 0.0)
	var seats: Array[Vector3] = seat_layout()
	for i: int in range(seats.size()):
		var m := _ensure_marker("Seat_%d" % i)
		m.position = Vector3(seats[i].x, FLOOR_Y + 0.44, seats[i].z - 0.02)
		m.rotation = Vector3.ZERO
	var cam := _ensure_marker("CameraRide")
	cam.position = Vector3(-0.15, 1.85, 4.7)
	cam.rotation = Vector3(deg_to_rad(-6.0), 0.0, 0.0)


func _ensure_marker(nm: String) -> Marker3D:
	var m := get_node_or_null(nm) as Marker3D
	if m == null:
		m = Marker3D.new()
		m.name = nm
		add_child(m)
	return m
