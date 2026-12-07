class_name PlayerController
extends CharacterBody3D
## BOILER DOWN — networked first-person player (PvE LAN co-op, 1–5 players).
##
## Authority model (docs/pve/ARCHITECTURE.md §2/§4, net/NET_SPEC.md):
##   * Root node authority = 1 (host). The host simulates EVERY player and owns all gameplay state
##     (hp, shield, life state, revive, bleed-out). State replicates through the `StateSync`
##     MultiplayerSynchronizer child.
##   * Child `Input` (PlayerInput.gd) authority = owning peer (node name = str(peer_id)). The owner
##     samples devices; clients stream commands to the host (unreliable_ordered, channel 1).
##   * Owning client predicts its own movement with the same simulation code and softly reconciles
##     against the host's `net_pos` at the acknowledged input sequence.
##   * Every other copy interpolates 100 ms behind the host snapshots and shows a third-person
##     avatar (gameplay/revive/PlayerAvatar.gd) with a coloured nameplate.
##   * Offline play uses OfflineMultiplayerPeer (unique id 1, is_server() == true) → same code path.
##
## Life: ALIVE → (hp ≤ 0) → DOWNED (crawl, bleed-out, revivable) → DEAD (spectate) → respawn_at().
## All life rules live in this file (GDD §7). The player never calls GameState.apply_player_damage.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const InputBootstrapScript = preload("res://core/InputBootstrap.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")
const GameStateScript = preload("res://autoload/GameState.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const AVATAR_SCRIPT_PATH: String = "res://gameplay/revive/PlayerAvatar.gd"
const SPECTATE_SCRIPT_PATH: String = "res://gameplay/revive/SpectateCamera.gd"

enum Life { ALIVE, DOWNED, DEAD }

# ---- Locomotion tuning ----
const GRAVITY: float = 22.0
const WALK_SPEED: float = 6.2
const SPRINT_SPEED: float = 10.4
const CROUCH_SPEED: float = 3.6
const CRAWL_SPEED: float = 1.5
const SLIDE_INITIAL_SPEED: float = 14.5
const SLIDE_MIN_SPEED: float = 4.2
const SLIDE_DURATION_MAX: float = 0.85
const SLIDE_COOLDOWN_SEC: float = 0.45
const SLIDE_FRICTION: float = 9.5

const GROUND_ACCEL: float = 54.0
const GROUND_DECEL: float = 46.0
const AIR_ACCEL: float = 16.0

const JUMP_VELOCITY: float = 7.8
const COYOTE_TIME_SEC: float = 0.13
const JUMP_BUFFER_SEC: float = 0.14
const SLIDE_LAND_BUFFER_SEC: float = 0.20
const KNOCKBACK_GRACE_SEC: float = 0.25
const KNOCKBACK_ACCEL_SCALE: float = 0.15
const KNOCKBACK_HOP_SPEED: float = 2.0

const HEAD_HEIGHT_STANDING: float = 1.68
const HEAD_HEIGHT_CROUCH: float = 0.95
const HEAD_HEIGHT_DOWNED: float = 0.55
const CAPSULE_RADIUS: float = 0.38
const CAPSULE_HEIGHT_STANDING: float = 1.80
const CAPSULE_HEIGHT_CROUCH: float = 1.08

const MANTLE_DURATION_SEC: float = 0.28
const MANTLE_MIN_HEIGHT: float = 0.55
const MANTLE_MAX_HEIGHT: float = 2.15
const MANTLE_COOLDOWN_SEC: float = 0.35

const VEHICLE_ENTER_RADIUS: float = 4.5
const BOILERMAKER_ENTER_RADIUS: float = 6.0
const VEHICLE_TOGGLE_COOLDOWN_SEC: float = 0.22
const MAX_SAFE_SPEED: float = 60.0

const CARRY_HOLD_DISTANCE: float = 1.65
const CARRY_WALL_MARGIN: float = 0.42
const CARRY_MIN_HOLD_DISTANCE: float = 0.78
const CARRY_WALL_NORMAL_OFFSET: float = 0.12
const CARRY_SNAG_DROP_DISTANCE: float = 3.2
const CARRY_LIN_KP: float = 22.0
const CARRY_MAX_LIN_SPEED: float = 24.0
const CARRY_YAW_KP: float = 16.0
const CARRY_ANG_DAMP_FACTOR: float = 0.35
const CARRY_MAX_ANG_SPEED: float = 18.0
const CARRY_PUNT_SPEED: float = 9.5
const CARRY_MAX_PUNT_SPEED: float = 24.0
const CARRY_PROMPT_KEY: String = "[LMB]"
const CARRY_PROMPT_LABEL: String = "Toss Cube · [E / RMB] Drop"

# ---- Life rules (GDD §7) ----
const BLEED_OUT_SEC: float = 35.0
const BLEED_OUT_PENALTY_PER_DOWN: float = 10.0
const BLEED_OUT_MIN_SEC: float = 5.0
const MAX_DOWNS_PER_SECTOR: int = 3          # the 3rd down in a sector is death
const BLEED_PER_DAMAGE: float = 0.1          # 1 s of bleed-out per 10 damage taken while downed
const REVIVE_RADIUS: float = 2.5
const REVIVE_TIME_ONE: float = 4.0
const REVIVE_TIME_TWO: float = 2.5
const REVIVE_DECAY_PER_SEC: float = 0.5
const REVIVE_HP_FRAC: float = 0.35
const REVIVE_INVULN_SEC: float = 2.0
const RESPAWN_INVULN_SEC: float = 2.0
const RESPAWN_SHIELD: float = 50.0
const SELF_REVIVE_SEC: float = 5.0
const SELF_REVIVES_PER_MATCH: int = 2
const DOWNED_DAMAGE_MULT: float = 0.5

# ---- Netcode tuning ----
const INTERP_DELAY_MSEC: int = 100
const INTERP_BUFFER_MAX: int = 32
const RECONCILE_SNAP_DIST: float = 2.5
const RECONCILE_MIN_ERR: float = 0.15
const RECONCILE_RATE: float = 10.0
const HISTORY_MAX: int = 128
const INTERP_TELEPORT_DIST: float = 6.0

# Anim codes for remote avatars (synced `anim`)
const ANIM_IDLE: int = 0
const ANIM_WALK: int = 1
const ANIM_RUN: int = 2
const ANIM_CROUCH: int = 3
const ANIM_SLIDE: int = 4
const ANIM_AIR: int = 5
const ANIM_DOWNED: int = 6
const ANIM_DEAD: int = 7

const STATUS_EMP: int = 1
const STATUS_CRYO_HEAVY: int = 2
const STATUS_DRIFT: int = 4

## Head height while seated in a vehicle (passengers look from here).
const SEATED_HEAD_HEIGHT: float = 0.9
## Enemy CC (apply_status): defaults when opts are missing.
const GRADED_DEFAULT_MULT: float = 1.2
const GRADED_DEFAULT_SEC: float = 6.0
const DRIFT_DEFAULT_SEC: float = 3.0
## Ground accel/decel scale while drifting (Groundskeeper gust: low traction).
const DRIFT_TRACTION_SCALE: float = 0.25
const PIN_MAX_SEC: float = 6.0
const SCREEN_EFFECT_MAX_SEC: float = 10.0
## Stats that are summed (everything else multiplies).
const ADDITIVE_STATS: Array[StringName] = [&"max_hp_add", &"air_dash_add"]

# PlayerInput button bits (mirrors PlayerInput.gd)
const BTN_JUMP: int = 1
const BTN_SPRINT: int = 2
const BTN_CROUCH: int = 4
const BTN_INTERACT: int = 8
const BTN_FIRE_PRIMARY: int = 16
const BTN_FIRE_SECONDARY: int = 32

## Latched so squad_wiped fires once per wipe (reset as soon as anyone is ALIVE/self-reviving).
static var _squad_wiped_latched: bool = false
static var _squad_wiped_last_msec: int = 0
## squad_wiped is RPC'd to clients once per wipe (re-announces stay host-local).
static var _squad_wiped_rpc_sent: bool = false
## Physics frame of the last squad-wipe evaluation (one per frame for the whole squad).
static var _wipe_check_frame: int = -1
## _all_players() cache (per physics+process frame; invalidated on player enter/exit).
static var _players_cache: Array[Node] = []
static var _players_cache_pf: int = -1
static var _players_cache_rf: int = -1
const SQUAD_WIPE_REEMIT_MSEC: int = 6000

# ==============================================================================
# Synced state (StateSync). Read anywhere; write only on the host.
# ==============================================================================
var peer_id: int = 0
var display_name: String = ""
var color_index: int = -1
var hp: float = 100.0
var max_hp: float = 100.0
var shield: float = 50.0
var max_shield: float = 100.0
var life_state: int = Life.ALIVE:
	set(v):
		var nv: int = clampi(v, Life.ALIVE, Life.DEAD)
		if nv == life_state:
			return
		var prev: int = life_state
		life_state = nv
		_on_life_state_changed(prev, nv)
var bleed_left: float = 0.0
## Bleed-out duration this down started with (HUD ring max). 0 when not bleeding.
var bleed_max: float = 0.0
## Seconds of enemy pin left (Boiler-Hound pounce): no move / jump. Host writes; synced to all.
var pinned_left: float = 0.0
## Movement stat modifiers replicated to the owner for prediction: x = sprint, y = jump.
## (move_speed is folded into net_speed_mult.)
var net_move_mods: Vector2 = Vector2.ONE
var downs_this_sector: int = 0
## 0..1 progress of the current revive (teammate revive OR solo self-revive).
var revive_progress: float = 0.0
var revivers: int = 0
var self_revives_left: int = SELF_REVIVES_PER_MATCH
var self_reviving: bool = false
var invuln_left: float = 0.0
var boiler_bucks: int = 0:
	set(v):
		if v == boiler_bucks:
			return
		boiler_bucks = v
		if _ready_done:
			_emit_bus(&"currency_changed", [peer_id, boiler_bucks])
var loadout: Dictionary = {}
var weapon_id: StringName = &""
## Synced cosmetics of the active weapon for third-person models (host-computed; WeaponRig also writes
## weapon_tier directly). Skin = owner meta weapon_skins[weapon_id] (or [slot]), validated by WeaponSkins.
var weapon_tier: int = 0
var weapon_skin: StringName = &""
var anim: int = ANIM_IDLE
var net_pos: Vector3 = Vector3.ZERO
var net_yaw: float = 0.0
var net_pitch: float = 0.0
var net_vel: Vector3 = Vector3.ZERO
var ack_seq: int = 0
var net_speed_mult: float = 1.0
var net_status: int = 0
## peer id of the downed teammate this player is currently reviving (0 = none).
var reviving_peer: int = 0
var last_reviver_peer: int = 0
var revive_count: int = 0:
	set(v):
		if v == revive_count:
			return
		revive_count = v
		if _ready_done:
			_emit_bus(&"player_revived", [peer_id, last_reviver_peer])
			if is_local():
				_play_sfx(&"sfx_player_revived")
			else:
				_play_sfx(&"sfx_player_revived", true)
var respawn_count: int = 0:
	set(v):
		if v == respawn_count:
			return
		respawn_count = v
		if _ready_done:
			_emit_bus(&"player_respawned", [peer_id])

# ==============================================================================
# Node refs
# ==============================================================================
var _collision_shape: CollisionShape3D = null
var _ceiling_check: ShapeCast3D = null
var _wall_ray: RayCast3D = null
var _ledge_top_ray: RayCast3D = null
var _head_pivot: Node3D = null
var _fp_camera: Camera3D = null
var _listener: AudioListener3D = null
var _interact_ray: RayCast3D = null
var _weapon_rig: Node3D = null
var _cyberdeck: Node3D = null
var _input: Node = null
var _state_sync: MultiplayerSynchronizer = null
var _avatar: Node3D = null
var _avatar_weapon_id: StringName = &""
var _avatar_weapon_tier: int = 0
var _avatar_weapon_skin: StringName = &""
var _spectate_cam: Camera3D = null

var _standing_capsule: CapsuleShape3D = null
var _crouch_capsule: CapsuleShape3D = null
var _mantle_clearance_shape: CylinderShape3D = null

var _ready_done: bool = false
var _is_exiting_tree: bool = false

# Locomotion state
var _is_crouching: bool = false
var _is_sprinting: bool = false
var _is_sliding: bool = false
var _slide_timer: float = 0.0
var _slide_cooldown: float = 0.0
var _slide_dir: Vector3 = Vector3.FORWARD
var _jolt_spawn_pending: bool = false

var _coyote_timer: float = 0.0
var _jump_buffer: float = 0.0
var _crouch_buffer: float = 0.0
var _knockback_timer: float = 0.0
var _last_ground_y: float = 0.0

var _is_mantling: bool = false
var _mantle_elapsed: float = 0.0
var _mantle_duration: float = MANTLE_DURATION_SEC
var _mantle_cooldown: float = 0.0
var _mantle_start: Vector3 = Vector3.ZERO
var _mantle_target: Vector3 = Vector3.ZERO

# Input edge tracking (per simulating copy)
var _seen_jump: int = 0
var _seen_crouch: int = 0
var _seen_interact: int = 0
var _seen_vehicle: int = 0
var _edge_inited: bool = false

# Status effects (host authoritative)
var _emp_timer: float = 0.0
var _cryo_stacks: float = 0.0
var _cryo_decay_delay: float = 0.0
var _pin_source: Node = null
var _graded_left: float = 0.0
var _graded_mult: float = 1.0
var _drift_left: float = 0.0
# stat -> { source: [value:float, time_left:float (<=0 = permanent)] } (host)
var _stat_mods: Dictionary = {}
var _applied_max_hp_add: float = 0.0
# Overshield (host): extra shield capacity granted by add_overshield.
var _overshield_left: float = 0.0
var _overshield_hold: float = 0.0
var _overshield_decay: float = 0.0

# Local-only presentation state
## Peer id the dead local player's spectate camera follows (0 = not spectating).
var spectate_peer: int = 0
var screen_effect_id: StringName = &""
var screen_effect_left: float = 0.0

# Vehicle & interaction state (seat state is set on every peer by the vehicle's seat hook)
var _in_vehicle_seat: bool = false
var _active_vehicle: Node3D = null
var _vehicle_seat_idx: int = -1           # 0 = driver, >0 passenger, -1 on foot
var _avatar_seat_key: int = -1            # last seat pushed to the avatar (-1 = on foot)
var _avatar_seat_vehicle: int = 0         # instance id of the vehicle for that seat


## Seated avatar profile: the vehicle's get_seat_profile(seat) if Life provides it, else a preset by spec.
## Drivers get hands on the wheel; passengers keep the weapon pose (they can shoot).
func _avatar_seat_profile() -> Variant:
	var veh := _active_vehicle
	if veh == null or not is_instance_valid(veh):
		return &"upright"
	if veh.has_method(&"get_seat_profile"):
		var p: Variant = veh.call(&"get_seat_profile", _vehicle_seat_idx)
		if p is Dictionary or p is StringName or p is String:
			return p
	var spec := StringName(str(veh.get(&"vehicle_spec_id"))) if &"vehicle_spec_id" in veh else &""
	var preset: StringName = &"upright"
	if spec == &"veh_pupd_interceptor":
		preset = &"low"
	elif spec == &"veh_spin_scooter":
		preset = &"straddle"
	return {"preset": preset, "arms": &"wheel" if _vehicle_seat_idx == 0 else &"weapon"}
var _vehicle_toggle_cooldown: float = 0.0
var _hovered_interactable: Node = null
var _prompt_visible: bool = false
var _prompt_key: String = ""
var _prompt_label: String = ""

# Tactile prop carry state (host-local player only)
var _is_carrying_prop: bool = false
var _carried_prop: RigidBody3D = null
var _carried_prev_gravity_scale: float = 1.0
var _carried_prev_linear_damp: float = 0.0
var _carried_prev_angular_damp: float = 0.0
var _carry_pickup_frame: int = -1
var _carry_drop_frame: int = -1

# Prediction / reconciliation (owning client) and interpolation (other clients)
var _history: Array = []                 # [[seq:int, pos:Vector3], ...]
var _pending_correction: Vector3 = Vector3.ZERO
var _last_ack_reconciled: int = -1
var _snapshots: Array = []               # [[msec:int, pos:Vector3, yaw:float, pitch:float], ...]

# Local presentation caches
var _gate_key: int = -1
var _mirror_hp: float = -1.0
var _mirror_shield: float = -1.0
var _mirror_max_hp: float = -1.0
var _mirror_max_shield: float = -1.0
## Owner: skip reconciliation until the host acks this input seq (host knockback timing).
var _knockback_reconcile_gate: int = -1
var _was_local_presented: bool = false
var _move_override_on: bool = false


# ==============================================================================
# Lifecycle
# ==============================================================================

func _enter_tree() -> void:
	_is_exiting_tree = false
	_players_cache_pf = -1
	var id: int = String(name).to_int()
	if id <= 0:
		id = peer_id if peer_id > 0 else _my_peer_id()
	peer_id = id
	# Root (and every child by default) belongs to the host; the Input child belongs to the owner.
	set_multiplayer_authority(1)
	var inp: Node = get_node_or_null(^"Input")
	if inp != null:
		inp.set_multiplayer_authority(peer_id)


func _ready() -> void:
	add_to_group(&"player")
	InputBootstrapScript.ensure_actions()
	PhysicsLayersScript.configure_player(self)

	# Prevent Jolt CharacterBody3D from inheriting velocity off dynamic/kinematic entities
	# and guard initial spawn repositioning against synthetic kinematic-sweep impulses.
	platform_floor_layers = PhysicsLayersScript.WORLD_STATIC
	platform_wall_layers = 0
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	var spawn_rid: RID = get_rid()
	if spawn_rid.is_valid():
		PhysicsServer3D.body_set_mode(spawn_rid, PhysicsServer3D.BODY_MODE_STATIC)
		_jolt_spawn_pending = true
		call_deferred(&"_finalize_jolt_spawn_transform")

	_collision_shape = get_node_or_null(^"CollisionShape3D") as CollisionShape3D
	_ceiling_check = get_node_or_null(^"CeilingCheck") as ShapeCast3D
	_wall_ray = get_node_or_null(^"MantleCheck/WallRay") as RayCast3D
	_ledge_top_ray = get_node_or_null(^"MantleCheck/LedgeTopRay") as RayCast3D
	_head_pivot = get_node_or_null(^"HeadPivot") as Node3D
	_fp_camera = get_node_or_null(^"HeadPivot/FirstPersonCamera3D") as Camera3D
	_listener = get_node_or_null(^"HeadPivot/FirstPersonCamera3D/AudioListener3D") as AudioListener3D
	_interact_ray = get_node_or_null(^"HeadPivot/FirstPersonCamera3D/InteractRay") as RayCast3D
	_weapon_rig = get_node_or_null(^"HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig") as Node3D
	_cyberdeck = get_node_or_null(^"HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/CyberDeckAbility") as Node3D
	_input = get_node_or_null(^"Input")
	_state_sync = get_node_or_null(^"StateSync") as MultiplayerSynchronizer

	_configure_capsules_and_probes()
	# Spawn-sync may have set life_state (DOWNED -> crouch) before refs existed; re-apply the collider.
	var want_crouch: bool = _is_crouching or life_state == Life.DOWNED
	_is_crouching = false
	_set_crouch_collider(want_crouch)
	_wire_siblings()
	_last_ground_y = global_position.y
	net_pos = global_position
	net_yaw = rotation.y

	_resolve_identity()
	_setup_view_for_ownership()
	_build_avatar()

	if _state_sync != null and not _state_sync.synchronized.is_connected(_on_state_synced):
		_state_sync.synchronized.connect(_on_state_synced)

	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"sector_state_changed"):
		var cb := Callable(self, &"_on_sector_state_changed")
		if not bus.is_connected(&"sector_state_changed", cb):
			bus.connect(&"sector_state_changed", cb)

	_apply_life_groups()
	_apply_life_collision()
	_ready_done = true
	_gate_key = -1
	_refresh_local_presentation(true)


func _exit_tree() -> void:
	_is_exiting_tree = true
	_players_cache_pf = -1
	if _is_carrying_prop or is_instance_valid(_carried_prop):
		drop_prop(0.0)
	if _in_vehicle_seat:
		var veh: Node3D = _active_vehicle
		_in_vehicle_seat = false
		_active_vehicle = null
		_vehicle_seat_idx = -1
		# Free our seat (host: by peer id, never the host's own seat; owner: request).
		# If neither applies the host's occupant validation frees it within a tick.
		if is_instance_valid(veh) and veh.is_inside_tree():
			if _is_server() and veh.has_method(&"host_eject_peer"):
				veh.call(&"host_eject_peer", peer_id)
			elif is_local() and veh.has_method(&"request_exit"):
				veh.call(&"request_exit")
			elif is_local() and veh.has_method(&"exit_driver"):
				veh.call(&"exit_driver", false)
	if _spectate_cam != null and is_instance_valid(_spectate_cam) and _spectate_cam.has_method(&"stop"):
		_spectate_cam.call(&"stop")
	if is_local() and _prompt_visible:
		_set_interaction_prompt(false, "", "")
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"sector_state_changed"):
		var cb := Callable(self, &"_on_sector_state_changed")
		if bus.is_connected(&"sector_state_changed", cb):
			bus.disconnect(&"sector_state_changed", cb)
	# A leaving player may complete a wipe (everyone else down) — re-check next frame on host.
	if _is_server() and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			var wipe_cb: Callable = _static_wipe_check.bind(tree)
			if not tree.process_frame.is_connected(wipe_cb):
				tree.process_frame.connect(wipe_cb, CONNECT_ONE_SHOT)


static func _static_wipe_check(tree: SceneTree) -> void:
	if tree == null:
		return
	for n: Node in tree.get_nodes_in_group(&"player"):
		if is_instance_valid(n) and n.has_method(&"_check_squad_wipe") and not n.is_queued_for_deletion():
			n.call(&"_check_squad_wipe")
			return


func _resolve_identity() -> void:
	var net: Node = get_node_or_null(^"/root/Net")
	var entry: Dictionary = {}
	if net != null and "players" in net:
		var players_var: Variant = net.get(&"players")
		if players_var is Dictionary and (players_var as Dictionary).has(peer_id):
			var e: Variant = (players_var as Dictionary)[peer_id]
			if e is Dictionary:
				entry = e as Dictionary
	if display_name.is_empty():
		display_name = str(entry.get("name", ""))
		if display_name.is_empty() and net != null and net.has_method(&"get_player_name"):
			display_name = str(net.call(&"get_player_name", peer_id))
		if display_name.is_empty():
			display_name = "Player %d" % peer_id if peer_id > 1 else "Player"
	if color_index < 0:
		color_index = int(entry.get("color", -1))
		if color_index < 0:
			color_index = 0 if peer_id <= 1 else (peer_id % 5)


func _setup_view_for_ownership() -> void:
	var local: bool = is_local()
	_was_local_presented = local
	if _fp_camera != null:
		if local:
			_fp_camera.make_current()
		else:
			_fp_camera.current = false
	if _listener != null:
		if local:
			_listener.make_current()
		else:
			_listener.clear_current()
	if not local:
		var canvas: CanvasLayer = get_node_or_null(^"ViewmodelCanvasLayer") as CanvasLayer
		if canvas != null:
			canvas.visible = false
		var svp: SubViewport = get_node_or_null(^"ViewmodelCanvasLayer/ViewmodelSubViewportContainer/ViewmodelSubViewport") as SubViewport
		if svp != null:
			svp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var vm_cam: Camera3D = get_node_or_null(^"ViewmodelCanvasLayer/ViewmodelSubViewportContainer/ViewmodelSubViewport/ViewmodelCamera3D") as Camera3D
		if vm_cam != null:
			vm_cam.current = false
		if _weapon_rig != null and _weapon_rig.has_method(&"set_viewmodel_visible"):
			_weapon_rig.call(&"set_viewmodel_visible", false)
		if _cyberdeck != null and _cyberdeck.has_method(&"set_viewmodel_visible"):
			_cyberdeck.call(&"set_viewmodel_visible", false)
		# Remote copies must never poll this peer's mouse/keyboard (WeaponRig/CyberDeck read Input directly).
		_set_combat_and_hacking_enabled(false)
	if _weapon_rig != null and _weapon_rig.has_method(&"set_local_controlled"):
		_weapon_rig.call(&"set_local_controlled", local)
	if _cyberdeck != null and _cyberdeck.has_method(&"set_local_controlled"):
		_cyberdeck.call(&"set_local_controlled", local)


func _build_avatar() -> void:
	if _avatar != null or not ResourceLoader.exists(AVATAR_SCRIPT_PATH):
		return
	var scr: Script = load(AVATAR_SCRIPT_PATH) as Script
	if scr == null:
		return
	var av := Node3D.new()
	av.name = "Avatar"
	av.set_script(scr)
	add_child(av)
	_avatar = av
	var col := Color(0.9, 0.75, 0.2)
	if scr.has_method(&"palette_color"):
		col = scr.call(&"palette_color", color_index)
	elif av.has_method(&"palette_color"):
		col = av.call(&"palette_color", color_index)
	if av.has_method(&"setup"):
		av.call(&"setup", display_name, col)
	if av.has_method(&"set_local"):
		av.call(&"set_local", is_local())


func _ensure_spectate_camera() -> Camera3D:
	if _spectate_cam != null and is_instance_valid(_spectate_cam):
		return _spectate_cam
	if not ResourceLoader.exists(SPECTATE_SCRIPT_PATH):
		return null
	var scr: Script = load(SPECTATE_SCRIPT_PATH) as Script
	if scr == null:
		return null
	var cam := Camera3D.new()
	cam.name = "SpectateCamera"
	cam.set_script(scr)
	cam.top_level = true
	add_child(cam)
	_spectate_cam = cam
	if cam.has_signal(&"target_changed"):
		cam.connect(&"target_changed", _on_spectate_target_changed)
	return cam


func _on_spectate_target_changed(target: Node3D) -> void:
	spectate_peer = _peer_of_node(target)


func _peer_of_node(n: Node) -> int:
	if n == null or not is_instance_valid(n):
		return 0
	var pid: Variant = n.get(&"peer_id")
	if pid is int and int(pid) > 0:
		return int(pid)
	var s: String = String(n.name)
	return s.to_int() if s.is_valid_int() else 0


func _finalize_jolt_spawn_transform() -> void:
	if not _jolt_spawn_pending:
		return
	_jolt_spawn_pending = false
	if not is_inside_tree() or _in_vehicle_seat:
		return
	force_update_transform()
	var body_rid: RID = get_rid()
	if body_rid.is_valid():
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_mode(body_rid, PhysicsServer3D.BODY_MODE_KINEMATIC)
	reset_physics_interpolation()
	_last_ground_y = global_position.y


func _teleport_jolt_kinematic(target_pos: Vector3, target_yaw: float) -> void:
	_jolt_spawn_pending = false
	var safe_pos: Vector3 = target_pos if target_pos.is_finite() else SchemasScript.POS_BHEE_SPAWN
	var safe_yaw: float = wrapf(target_yaw, -PI, PI) if is_finite(target_yaw) else 0.0
	if not is_inside_tree():
		position = safe_pos
		rotation.y = safe_yaw
		return
	var body_rid: RID = get_rid()
	if body_rid.is_valid():
		PhysicsServer3D.body_set_mode(body_rid, PhysicsServer3D.BODY_MODE_STATIC)
	global_position = safe_pos
	rotation.y = safe_yaw
	force_update_transform()
	if body_rid.is_valid():
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_mode(body_rid, PhysicsServer3D.BODY_MODE_KINEMATIC)
	reset_physics_interpolation()


func _configure_capsules_and_probes() -> void:
	if _collision_shape != null and _collision_shape.shape is CapsuleShape3D:
		_standing_capsule = _collision_shape.shape as CapsuleShape3D
	else:
		_standing_capsule = CapsuleShape3D.new()
		_standing_capsule.radius = CAPSULE_RADIUS
		_standing_capsule.height = CAPSULE_HEIGHT_STANDING
		if _collision_shape != null:
			_collision_shape.shape = _standing_capsule

	_crouch_capsule = CapsuleShape3D.new()
	_crouch_capsule.radius = CAPSULE_RADIUS
	_crouch_capsule.height = CAPSULE_HEIGHT_CROUCH

	_mantle_clearance_shape = CylinderShape3D.new()
	_mantle_clearance_shape.radius = 0.34
	_mantle_clearance_shape.height = 1.65

	if _interact_ray != null:
		PhysicsLayersScript.configure_raycast(
			_interact_ray,
			PhysicsLayersScript.INTERACT_HACK | PhysicsLayersScript.WORLD_STATIC,
			true,
			true
		)
		_interact_ray.add_exception(self)

	if _ceiling_check != null:
		_ceiling_check.collision_mask = (
			PhysicsLayersScript.WORLD_STATIC
			| PhysicsLayersScript.VEHICLES
			| PhysicsLayersScript.DYNAMIC_PROPS
		)
		_ceiling_check.enabled = false
		_ceiling_check.add_exception(self)

	if _wall_ray != null:
		PhysicsLayersScript.configure_raycast(_wall_ray, PhysicsLayersScript.WORLD_STATIC, false, true)
		_wall_ray.enabled = false
		_wall_ray.add_exception(self)

	if _ledge_top_ray != null:
		PhysicsLayersScript.configure_raycast(_ledge_top_ray, PhysicsLayersScript.WORLD_STATIC, false, true)
		_ledge_top_ray.enabled = false
		_ledge_top_ray.add_exception(self)


func _wire_siblings() -> void:
	if _cyberdeck != null and _cyberdeck.has_method(&"setup"):
		_cyberdeck.call(&"setup", self, _fp_camera)
	if _weapon_rig != null and _weapon_rig.has_method(&"setup"):
		_weapon_rig.call(&"setup", self, _fp_camera, _cyberdeck)
	if _fp_camera != null and _fp_camera.has_method(&"refresh_viewmodel_layers"):
		_fp_camera.call(&"refresh_viewmodel_layers")
		_fp_camera.call_deferred(&"refresh_viewmodel_layers")


# ==============================================================================
# Helpers
# ==============================================================================

func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/EventBus")


func _game_state() -> GameStateScript:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/GameState") as GameStateScript


func _emit_bus(sig: StringName, args: Array) -> void:
	var bus: Node = _event_bus()
	if bus == null or not bus.has_signal(sig):
		return
	match args.size():
		0:
			bus.emit_signal(sig)
		1:
			bus.emit_signal(sig, args[0])
		2:
			bus.emit_signal(sig, args[0], args[1])
		3:
			bus.emit_signal(sig, args[0], args[1], args[2])
		_:
			bus.callv(&"emit_signal", [sig] + args)


func _play_sfx(id: StringName, at_self: bool = false) -> void:
	if not is_inside_tree():
		return
	var ad: Node = get_node_or_null(^"/root/AudioDirector")
	if ad != null and ad.has_method(&"play_sfx"):
		if at_self:
			ad.call(&"play_sfx", id, global_position)
		else:
			ad.call(&"play_sfx", id)


func _my_peer_id() -> int:
	if not is_inside_tree():
		return 1
	var mp: MultiplayerAPI = multiplayer
	if mp == null or not mp.has_multiplayer_peer():
		return 1
	return mp.get_unique_id()


func _is_server() -> bool:
	if not is_inside_tree():
		return true
	var mp: MultiplayerAPI = multiplayer
	if mp == null or not mp.has_multiplayer_peer():
		return true
	return mp.is_server()


## True when a real network peer is attached and the given peer is connected (RPCs make sense).
func _can_rpc_to(target_peer: int) -> bool:
	if not is_inside_tree():
		return false
	var mp: MultiplayerAPI = multiplayer
	if mp == null or not mp.has_multiplayer_peer():
		return false
	if mp.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	if target_peer == mp.get_unique_id():
		return false
	if target_peer == 0:
		return mp.get_peers().size() > 0
	return mp.get_peers().has(target_peer)


## Cached per physics+process frame (invalidated on player enter/exit) so the per-tick wipe /
## revive scans don't allocate a fresh filtered array. Callers must treat the result as read-only.
func _all_players() -> Array[Node]:
	if not is_inside_tree():
		var empty: Array[Node] = []
		return empty
	var pf: int = Engine.get_physics_frames()
	var rf: int = Engine.get_process_frames()
	if pf == _players_cache_pf and rf == _players_cache_rf:
		var cache_ok: bool = true
		for c in _players_cache:
			if not is_instance_valid(c) or (c as Node).is_queued_for_deletion():
				cache_ok = false
				break
		if cache_ok:
			return _players_cache
	_players_cache_pf = pf
	_players_cache_rf = rf
	_players_cache.clear()
	for n: Node in get_tree().get_nodes_in_group(&"player"):
		if is_instance_valid(n) and not n.is_queued_for_deletion() and "life_state" in n:
			_players_cache.append(n)
	return _players_cache


func _is_solo() -> bool:
	return _all_players().size() <= 1


func _inp_move() -> Vector2:
	if _input == null:
		return Vector2.ZERO
	var v: Variant = _input.get(&"move")
	return v as Vector2 if v is Vector2 else Vector2.ZERO


func _inp_held(btn: int) -> bool:
	if _input == null:
		return false
	return (int(_input.get(&"buttons")) & btn) != 0


func _inp_lean() -> float:
	if _input == null:
		return 0.0
	return float(_input.get(&"lean"))


func _inp_seq() -> int:
	if _input == null:
		return 0
	return int(_input.get(&"seq"))


## False while a menu / modal_ui / text field owns input (delegates to PlayerInput._input_allowed()).
func _local_mouse_input_allowed() -> bool:
	if _input == null or not is_instance_valid(_input) or not _input.has_method(&"_input_allowed"):
		return true
	return bool(_input.call(&"_input_allowed"))


## Consumes press counters → edges since the last simulated tick of THIS copy.
func _consume_edges() -> Dictionary:
	var e := {"jump": false, "crouch": false, "interact": false, "vehicle": false}
	if _input == null:
		return e
	var j: int = int(_input.get(&"jump_count"))
	var c: int = int(_input.get(&"crouch_count"))
	var i: int = int(_input.get(&"interact_count"))
	var v: int = int(_input.get(&"vehicle_count"))
	if not _edge_inited:
		_edge_inited = true
		_seen_jump = j
		_seen_crouch = c
		_seen_interact = i
		_seen_vehicle = v
		return e
	e["jump"] = j > _seen_jump
	e["crouch"] = c > _seen_crouch
	e["interact"] = i > _seen_interact
	e["vehicle"] = v > _seen_vehicle
	_seen_jump = j
	_seen_crouch = c
	_seen_interact = i
	_seen_vehicle = v
	return e


# ==============================================================================
# Physics tick: host simulates, owner predicts, others interpolate
# ==============================================================================

func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if _jolt_spawn_pending:
		_finalize_jolt_spawn_transform()

	if _is_server():
		_server_tick(delta)
	elif is_local():
		_client_predict_tick(delta)
	else:
		_interpolate_remote()
		if _in_vehicle_seat:
			_follow_vehicle_seat()

	if is_local():
		_sync_game_state_transform()


# ---- Fell-through-the-world recovery ---------------------------------------------------------
const FALL_GUARD_DEPTH_M := 6.0
const FALL_GUARD_KILL_Y := -120.0
static var _fg_ground_script: Script = null
static var _fg_ground_tried := false
var _fg_safe_pos: Vector3 = Vector3.INF
var _fg_below_t: float = 0.0
var _fg_check_t: float = 0.0
var _fg_ground_y: float = NAN


func _fg_terrain_y(p: Vector3) -> float:
	if not _fg_ground_tried:
		_fg_ground_tried = true
		_fg_ground_script = load("res://procgen/OsmGroundAndRoadsBuilder.gd") as Script
	if _fg_ground_script == null:
		return NAN
	var h: Variant = _fg_ground_script.call(&"ground_height", Vector2(p.x, p.z))
	return float(h) if (h is float or h is int) else NAN


func _fall_guard(delta: float) -> void:
	if _in_vehicle_seat:
		_fg_below_t = 0.0
		return
	_fg_check_t -= delta
	if _fg_check_t <= 0.0:
		_fg_check_t = 0.1
		_fg_ground_y = _fg_terrain_y(global_position)
	var p: Vector3 = global_position
	var has_ground: bool = is_finite(_fg_ground_y) and _fg_ground_y != 0.0
	if is_on_floor() and (not has_ground or p.y >= _fg_ground_y - 1.5):
		_fg_safe_pos = p
		_fg_below_t = 0.0
		return
	var below: bool = p.y < FALL_GUARD_KILL_Y or (has_ground and p.y < _fg_ground_y - FALL_GUARD_DEPTH_M)
	if not below:
		_fg_below_t = 0.0
		return
	_fg_below_t += delta
	if _fg_below_t < 0.3 and p.y >= FALL_GUARD_KILL_Y:
		return
	_fg_below_t = 0.0
	var dest: Vector3 = _fg_safe_pos
	if not dest.is_finite():
		dest = SchemasScript.POS_BHEE_SPAWN
	if has_ground:
		dest.y = maxf(dest.y, _fg_terrain_y(dest) + 0.5)
	global_position = dest + Vector3(0.0, 1.0, 0.0)
	velocity = Vector3.ZERO
	push_warning("PlayerController: player fell through the world at %s; recovered to %s." % [str(p), str(global_position)])


func _server_tick(delta: float) -> void:
	_tick_status(delta)
	var local: bool = is_local()
	if not local and _input != null:
		# Remote player: aim comes from the owner's command.
		var y: float = float(_input.get(&"yaw"))
		var p: float = float(_input.get(&"pitch"))
		if _fp_camera != null and _fp_camera.has_method(&"set_look_angles"):
			_fp_camera.call(&"set_look_angles", y, p)
		else:
			rotation.y = y
	_server_revive_scan()
	_server_interact_hold(delta)
	_server_life_tick(delta)
	_simulate(delta, true)
	# One squad-wipe evaluation per physics frame for the whole squad (not one per player).
	var phys_frame: int = Engine.get_physics_frames()
	if _wipe_check_frame != phys_frame:
		_wipe_check_frame = phys_frame
		_check_squad_wipe()
	# Publish snapshot
	net_pos = global_position
	net_yaw = rotation.y
	net_pitch = _current_pitch()
	net_vel = velocity
	ack_seq = _inp_seq()
	net_speed_mult = _speed_mult()
	net_status = (STATUS_EMP if _emp_timer > 0.0 else 0) | (STATUS_CRYO_HEAVY if _cryo_stacks >= 1.5 else 0) | (STATUS_DRIFT if _drift_left > 0.0 else 0)
	var mm := Vector2(get_stat_mult(&"sprint"), get_stat_mult(&"jump"))
	if mm != net_move_mods:
		net_move_mods = mm
	anim = _compute_anim()
	_cosmetic_t -= delta
	if _cosmetic_t <= 0.0:
		_cosmetic_t = COSMETIC_REFRESH_SEC
		_host_refresh_weapon_cosmetics()


const COSMETIC_REFRESH_SEC := 0.2
const WEAPON_SKINS_PATH := "res://entities/weapons/viewmodels/WeaponSkins.gd"
static var _skins_script: Script = null
static var _skins_script_tried := false
var _cosmetic_t: float = 0.0


## Host: publish weapon_tier/weapon_skin (synced on change) for the active weapon so every peer's
## third-person model shows rarity + skin. Metas (weapon_tier/weapon_slot/weapon_skins) are host-only.
func _host_refresh_weapon_cosmetics() -> void:
	var slot := StringName(str(get_meta(&"weapon_slot", "")))
	var tier := 0
	var found := false
	if weapon_id != &"":
		var e: Variant = loadout.get(String(slot), null) if slot != &"" else null
		if e is Dictionary and StringName(str((e as Dictionary).get("id", ""))) == weapon_id:
			tier = int((e as Dictionary).get("tier", 0))
			found = true
		else:
			for k: Variant in loadout:
				var e2: Variant = loadout[k]
				if e2 is Dictionary and StringName(str((e2 as Dictionary).get("id", ""))) == weapon_id:
					tier = int((e2 as Dictionary).get("tier", 0))
					if slot == &"":
						slot = StringName(str(k))
					found = true
					break
		if not found and has_meta(&"weapon_tier"):
			tier = int(get_meta(&"weapon_tier"))
	var skin: StringName = &""
	if weapon_id != &"" and has_meta(&"weapon_skins"):
		if not _skins_script_tried:
			_skins_script_tried = true
			if ResourceLoader.exists(WEAPON_SKINS_PATH):
				var s := load(WEAPON_SKINS_PATH) as Script
				if s != null and s.can_instantiate():
					_skins_script = s
		if _skins_script != null:
			skin = StringName(str(_skins_script.call(&"skin_for_owner", self, weapon_id, slot)))
	if tier != weapon_tier:
		weapon_tier = tier
	if skin != weapon_skin:
		weapon_skin = skin

func _client_predict_tick(delta: float) -> void:
	_simulate(delta, false)
	_history.append([_inp_seq(), global_position])
	if _history.size() > HISTORY_MAX:
		_history.pop_front()
	# Bleed the pending server correction in smoothly (and shift history so it is not re-applied).
	if _pending_correction.length_squared() > 1e-8:
		var step: Vector3 = _pending_correction * minf(1.0, RECONCILE_RATE * delta)
		global_position += step
		_pending_correction -= step
		for h: Array in _history:
			h[1] = (h[1] as Vector3) + step
		if _pending_correction.length_squared() < 1e-6:
			_pending_correction = Vector3.ZERO


func _on_state_synced() -> void:
	if _is_server():
		return
	if is_local():
		_reconcile()
	else:
		_snapshots.append([Time.get_ticks_msec(), net_pos, net_yaw, net_pitch])
		if _snapshots.size() > INTERP_BUFFER_MAX:
			_snapshots.pop_front()


func _reconcile() -> void:
	if not net_pos.is_finite():
		return
	if _in_vehicle_seat:
		# Seated: both sides follow the vehicle seat locally; no snapping to the delayed snapshot.
		_history.clear()
		_pending_correction = Vector3.ZERO
		return
	if life_state == Life.DEAD:
		_hard_snap(net_pos)
		return
	if ack_seq == _last_ack_reconciled:
		return
	if _knockback_reconcile_gate >= 0:
		# Host knockback: until the host acks past the seq where we applied the shove, snapshots
		# compare a shoved host position against un-shoved history -> skip (no snap-back).
		if ack_seq < _knockback_reconcile_gate and _knockback_reconcile_gate - ack_seq < 600:
			return
		_knockback_reconcile_gate = -1
	_last_ack_reconciled = ack_seq
	var predicted: Vector3 = Vector3.INF
	var drop_until: int = -1
	for idx: int in range(_history.size()):
		var h: Array = _history[idx]
		if int(h[0]) == ack_seq:
			predicted = h[1]
			drop_until = idx
		elif int(h[0]) > ack_seq:
			break
	if drop_until >= 0:
		_history = _history.slice(drop_until)
	if not predicted.is_finite():
		# No matching history (start-up / long stall): compare against the present.
		if global_position.distance_to(net_pos) > RECONCILE_SNAP_DIST:
			_hard_snap(net_pos)
		return
	var err: Vector3 = net_pos - predicted
	var err_len: float = err.length()
	if err_len > RECONCILE_SNAP_DIST:
		_hard_snap(net_pos + (global_position - predicted))
	elif err_len > RECONCILE_MIN_ERR:
		_pending_correction = err


func _hard_snap(pos: Vector3) -> void:
	_pending_correction = Vector3.ZERO
	_history.clear()
	if not pos.is_finite():
		return
	global_position = pos
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func _interpolate_remote() -> void:
	if _snapshots.is_empty():
		if net_pos.is_finite() and net_pos != Vector3.ZERO:
			global_position = net_pos
			rotation.y = net_yaw
		return
	var render_t: int = Time.get_ticks_msec() - INTERP_DELAY_MSEC
	while _snapshots.size() >= 3 and int((_snapshots[1] as Array)[0]) <= render_t:
		_snapshots.pop_front()
	var a: Array = _snapshots[0]
	var pos: Vector3 = a[1]
	var yaw: float = a[2]
	var pitch: float = a[3]
	if _snapshots.size() >= 2:
		var b: Array = _snapshots[1]
		var ta: int = int(a[0])
		var tb: int = int(b[0])
		var t: float = 1.0
		if tb > ta:
			t = clampf(float(render_t - ta) / float(tb - ta), 0.0, 1.0)
		if (a[1] as Vector3).distance_to(b[1] as Vector3) > INTERP_TELEPORT_DIST:
			t = 1.0 if t > 0.5 else 0.0
		pos = (a[1] as Vector3).lerp(b[1] as Vector3, t)
		yaw = lerp_angle(float(a[2]), float(b[2]), t)
		pitch = lerpf(float(a[3]), float(b[3]), t)
	if pos.is_finite():
		global_position = pos
	if _fp_camera != null and _fp_camera.has_method(&"set_look_angles"):
		_fp_camera.call(&"set_look_angles", yaw, pitch)
	else:
		rotation.y = yaw
	velocity = net_vel


func _current_pitch() -> float:
	if _fp_camera != null and _fp_camera.has_method(&"get_pitch_rad"):
		return float(_fp_camera.call(&"get_pitch_rad"))
	return 0.0


func _tick_status(delta: float) -> void:
	if _slide_cooldown > 0.0:
		_slide_cooldown = maxf(0.0, _slide_cooldown - delta)
	if _emp_timer > 0.0:
		_emp_timer = maxf(0.0, _emp_timer - delta)
	if _cryo_decay_delay > 0.0:
		_cryo_decay_delay = maxf(0.0, _cryo_decay_delay - delta)
	elif _cryo_stacks > 0.0:
		_cryo_stacks = maxf(0.0, _cryo_stacks - 0.55 * delta)
	# Enemy CC
	if pinned_left > 0.0:
		var src_gone: bool = _pin_source != null and (not is_instance_valid(_pin_source) or _pin_source.is_queued_for_deletion() or not _pin_source.is_inside_tree())
		pinned_left = 0.0 if src_gone else maxf(0.0, pinned_left - delta)
		if pinned_left <= 0.0:
			_pin_source = null
	if _graded_left > 0.0:
		_graded_left = maxf(0.0, _graded_left - delta)
		if _graded_left <= 0.0:
			_graded_mult = 1.0
	if _drift_left > 0.0:
		_drift_left = maxf(0.0, _drift_left - delta)
	_tick_stat_mods(delta)
	_tick_overshield(delta)


func _speed_mult() -> float:
	if not _is_server():
		return net_speed_mult if is_finite(net_speed_mult) else 1.0
	var cryo_mult: float = lerpf(1.0, 0.55, clampf(_cryo_stacks * 0.5, 0.0, 1.0))
	var emp_mult: float = 0.80 if _emp_timer > 0.0 else 1.0
	return cryo_mult * emp_mult * clampf(get_stat_mult(&"move_speed"), 0.25, 3.0)


## Sprint / jump stat multipliers (host: live; owning client: replicated net_move_mods).
func _move_mod_sprint() -> float:
	var v: float = get_stat_mult(&"sprint") if _is_server() else net_move_mods.x
	return clampf(v, 0.25, 3.0) if is_finite(v) else 1.0


func _move_mod_jump() -> float:
	var v: float = get_stat_mult(&"jump") if _is_server() else net_move_mods.y
	return clampf(v, 0.25, 3.0) if is_finite(v) else 1.0


func _is_drifting() -> bool:
	if not _is_server():
		return (net_status & STATUS_DRIFT) != 0
	return _drift_left > 0.0


func _cryo_heavy() -> bool:
	if not _is_server():
		return (net_status & STATUS_CRYO_HEAVY) != 0
	return _cryo_stacks >= 1.5


func _compute_anim() -> int:
	match life_state:
		Life.DEAD:
			return ANIM_DEAD
		Life.DOWNED:
			return ANIM_DOWNED
	if _in_vehicle_seat:
		return ANIM_CROUCH
	if _is_sliding:
		return ANIM_SLIDE
	if not is_on_floor() and not _is_mantling:
		return ANIM_AIR
	var spd: float = Vector2(velocity.x, velocity.z).length()
	if _is_crouching:
		return ANIM_CROUCH
	if _is_sprinting and spd > WALK_SPEED * 0.8:
		return ANIM_RUN
	if spd > 0.5:
		return ANIM_WALK
	return ANIM_IDLE


## Movement simulation shared by host (authoritative) and owning client (prediction).
func _simulate(delta: float, authoritative: bool) -> void:
	var local: bool = is_local()
	var host_local: bool = authoritative and local
	if not authoritative:
		# Client prediction ticks its own cooldowns (host does it in _tick_status).
		if _slide_cooldown > 0.0:
			_slide_cooldown = maxf(0.0, _slide_cooldown - delta)
	if _mantle_cooldown > 0.0:
		_mantle_cooldown = maxf(0.0, _mantle_cooldown - delta)
	if _knockback_timer > 0.0:
		_knockback_timer = maxf(0.0, _knockback_timer - delta)
	if _vehicle_toggle_cooldown > 0.0:
		_vehicle_toggle_cooldown = maxf(0.0, _vehicle_toggle_cooldown - delta)

	var edges: Dictionary = _consume_edges()

	# Vehicles: the owning peer (host-local or remote owner) requests enter/exit; the host
	# grants seats and the vehicle's seat hook (on_vehicle_seat_changed) applies the state.
	if local and life_state == Life.ALIVE and _vehicle_toggle_cooldown <= 0.0 and bool(edges["vehicle"]):
		try_enter_or_exit_vehicle()

	if _in_vehicle_seat:
		if not _follow_vehicle_seat():
			var safe_exit: Vector3 = (global_position + Vector3.UP * 1.2) if global_position.is_finite() else SchemasScript.POS_BHEE_SPAWN
			_restore_on_foot_state(safe_exit)
		return

	if life_state == Life.DEAD:
		velocity = Vector3.ZERO
		_is_sliding = false
		_is_sprinting = false
		_is_mantling = false
		return

	if _is_mantling:
		_step_mantle(delta)
		return

	var downed: bool = life_state == Life.DOWNED
	var reviving: bool = reviving_peer != 0 and life_state == Life.ALIVE

	var move_input: Vector2 = _inp_move()
	var sprint_held: bool = _inp_held(BTN_SPRINT)
	var crouch_held: bool = _inp_held(BTN_CROUCH)
	var crouch_just_pressed: bool = bool(edges["crouch"])
	var jump_just_pressed: bool = bool(edges["jump"])
	var jump_held: bool = _inp_held(BTN_JUMP)
	var lean_input: float = _inp_lean()

	if downed or reviving:
		sprint_held = false
		crouch_just_pressed = false
		jump_just_pressed = false
		jump_held = false
		lean_input = 0.0
	if reviving:
		move_input = Vector2.ZERO
	# Enemy pin (synced pinned_left, so host and owner prediction agree): no move / jump.
	if pinned_left > 0.0 and not downed:
		move_input = Vector2.ZERO
		sprint_held = false
		crouch_just_pressed = false
		jump_just_pressed = false
		jump_held = false
		_jump_buffer = 0.0
		velocity.x = 0.0
		velocity.z = 0.0
		_is_sliding = false
		_slide_timer = 0.0

	if is_on_floor():
		_coyote_timer = COYOTE_TIME_SEC
		_last_ground_y = global_position.y
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		if global_position.y < _last_ground_y:
			_last_ground_y = global_position.y

	if jump_just_pressed:
		_jump_buffer = JUMP_BUFFER_SEC
	else:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)
	if crouch_just_pressed:
		_crouch_buffer = SLIDE_LAND_BUFFER_SEC
	else:
		_crouch_buffer = maxf(0.0, _crouch_buffer - delta)

	var raw_wish: Vector3 = global_transform.basis.x * move_input.x + global_transform.basis.z * move_input.y
	raw_wish.y = 0.0
	var wish_dir: Vector3 = raw_wish.normalized() if raw_wish.length_squared() > 1e-6 else Vector3.ZERO
	var wish_mag: float = clampf(move_input.length(), 0.0, 1.0)

	var speed_mult: float = _speed_mult()
	var cryo_heavy: bool = _cryo_heavy()

	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var horiz_speed: float = horiz_vel.length()

	if downed:
		_is_sliding = false
		_is_sprinting = false
		_set_crouch_collider(true)
	elif (
		is_on_floor()
		and (crouch_just_pressed or (_crouch_buffer > 0.0 and crouch_held))
		and not _is_sliding
		and _slide_cooldown <= 0.0
		and (sprint_held or horiz_speed >= WALK_SPEED * 1.1)
		and horiz_speed >= SPRINT_SPEED * 0.75
		and not cryo_heavy
	):
		_is_sliding = true
		_crouch_buffer = 0.0
		_is_sprinting = false
		_slide_timer = 0.0
		_set_crouch_collider(true)
		_slide_dir = horiz_vel.normalized()
		# Slides launch at SLIDE_INITIAL_SPEED (or keep a faster entry speed); no +3 stacking across slide-hops.
		var launch_speed: float = maxf(SLIDE_INITIAL_SPEED, horiz_speed) * speed_mult
		horiz_vel = _slide_dir * launch_speed
		if local:
			_play_sfx(&"sfx_player_slide")
	elif _is_sliding:
		_slide_timer += delta
		if wish_dir != Vector3.ZERO:
			var steer: Vector3 = (wish_dir - _slide_dir * wish_dir.dot(_slide_dir))
			_slide_dir = (_slide_dir + steer * 1.6 * delta).normalized()
		var friction: float = SLIDE_FRICTION
		if is_on_floor():
			var floor_n: Vector3 = get_floor_normal()
			if floor_n.dot(_slide_dir) > 0.05:
				friction *= 0.55  # Downslope slide boost
		var new_slide_speed: float = maxf(0.0, horiz_vel.length() - friction * delta)
		horiz_vel = _slide_dir * new_slide_speed
		horiz_speed = new_slide_speed
		var end_slide: bool = (
			(not is_on_floor() and _coyote_timer <= COYOTE_TIME_SEC - 0.10)
			or _slide_timer >= SLIDE_DURATION_MAX
			or horiz_speed <= SLIDE_MIN_SPEED
			or (not crouch_held and _slide_timer > 0.25)
		)
		if end_slide:
			_is_sliding = false
			_slide_cooldown = SLIDE_COOLDOWN_SEC
			if not crouch_held and _can_stand_up():
				_set_crouch_collider(false)
			else:
				_set_crouch_collider(true)
	else:
		if crouch_held:
			_set_crouch_collider(true)
		elif _is_crouching and _can_stand_up():
			_set_crouch_collider(false)

	if not downed:
		if _jump_buffer > 0.0 and _coyote_timer > 0.0:
			velocity.y = JUMP_VELOCITY * _move_mod_jump()
			_coyote_timer = 0.0
			_jump_buffer = 0.0
			if _is_sliding:
				_is_sliding = false
				_slide_cooldown = SLIDE_COOLDOWN_SEC
				if _can_stand_up():
					_set_crouch_collider(false)
			if local:
				_play_sfx(&"sfx_player_jump")
		elif not is_on_floor() and (jump_held or _jump_buffer > 0.0) and _mantle_cooldown <= 0.0 and velocity.y > -8.0:
			if _try_start_mantle():
				if host_local and (_is_carrying_prop or is_instance_valid(_carried_prop)):
					_handle_carry_inputs_and_step(delta, edges)
				return

	if not _is_sliding:
		var wants_sprint: bool = (
			sprint_held
			and not _is_crouching
			and move_input.y < -0.1
			and not cryo_heavy
			and not downed
		)
		_is_sprinting = wants_sprint
		var base_target_speed: float
		if downed:
			base_target_speed = CRAWL_SPEED
		elif _is_crouching:
			base_target_speed = CROUCH_SPEED
		elif wants_sprint:
			base_target_speed = SPRINT_SPEED * _move_mod_sprint()
		else:
			base_target_speed = WALK_SPEED
		var target_speed: float = base_target_speed * speed_mult * maxf(wish_mag, 0.0)
		if wish_dir != Vector3.ZERO:
			target_speed = base_target_speed * speed_mult * maxf(wish_mag, 0.35)
		var kb_scale: float = KNOCKBACK_ACCEL_SCALE if _knockback_timer > 0.0 else 1.0
		if is_on_floor():
			var accel: float = GROUND_ACCEL if wish_dir != Vector3.ZERO else GROUND_DECEL
			var traction: float = DRIFT_TRACTION_SCALE if _is_drifting() else 1.0
			horiz_vel = horiz_vel.move_toward(wish_dir * target_speed, accel * kb_scale * traction * delta)
		else:
			if wish_dir != Vector3.ZERO:
				var air_cap: float = maxf(target_speed, minf(horiz_vel.length(), maxf(SPRINT_SPEED, SLIDE_INITIAL_SPEED)))
				if downed:
					air_cap = CRAWL_SPEED
				horiz_vel = horiz_vel.move_toward(wish_dir * air_cap, AIR_ACCEL * kb_scale * delta)

	velocity.x = horiz_vel.x
	velocity.z = horiz_vel.z
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if not velocity.is_finite():
		velocity = Vector3.ZERO
	elif velocity.length() > MAX_SAFE_SPEED:
		velocity = velocity.normalized() * MAX_SAFE_SPEED

	move_and_slide()

	if is_on_floor():
		_last_ground_y = global_position.y

	if not global_position.is_finite():
		global_position = SchemasScript.POS_BHEE_SPAWN
		velocity = Vector3.ZERO
	_fall_guard(delta)

	# Camera & WeaponRig locomotion feedback (local view only)
	if local:
		var post_horiz_speed: float = Vector2(velocity.x, velocity.z).length()
		var target_head_y: float = HEAD_HEIGHT_STANDING
		if downed:
			target_head_y = HEAD_HEIGHT_DOWNED
		elif _is_crouching or _is_sliding:
			target_head_y = HEAD_HEIGHT_CROUCH
		if _fp_camera != null and _fp_camera.has_method(&"update_locomotion_feedback"):
			_fp_camera.call(
				&"update_locomotion_feedback",
				delta,
				target_head_y,
				post_horiz_speed,
				is_on_floor(),
				_is_sprinting,
				_is_crouching,
				_is_sliding,
				move_input.x,
				lean_input
			)
		if _weapon_rig != null and _weapon_rig.has_method(&"update_locomotion_state"):
			_weapon_rig.call(
				&"update_locomotion_state",
				clampf(post_horiz_speed / SPRINT_SPEED, 0.0, 1.4),
				is_on_floor(),
				_is_sliding
			)

	# Carry & world interaction (authoritative only)
	if host_local:
		_handle_carry_inputs_and_step(delta, edges)
	if authoritative and life_state == Life.ALIVE and not reviving:
		if (
			bool(edges["interact"])
			and not is_carrying_prop()
			and Engine.get_physics_frames() != _carry_drop_frame
			and _find_revive_target() == null
		):
			try_interact()


func _set_crouch_collider(crouched: bool) -> void:
	if _is_crouching == crouched:
		return
	_is_crouching = crouched
	if _collision_shape == null:
		return
	if _is_crouching:
		_collision_shape.shape = _crouch_capsule
		_collision_shape.position.y = CAPSULE_HEIGHT_CROUCH * 0.5
	else:
		_collision_shape.shape = _standing_capsule
		_collision_shape.position.y = CAPSULE_HEIGHT_STANDING * 0.5


func _can_stand_up() -> bool:
	if _ceiling_check == null or not is_inside_tree():
		return true
	_ceiling_check.force_update_transform()
	_ceiling_check.force_shapecast_update()
	return not _ceiling_check.is_colliding()


func _try_start_mantle() -> bool:
	if _wall_ray == null or not is_inside_tree():
		return false
	if _is_crouching and not _can_stand_up():
		return false

	_wall_ray.force_raycast_update()
	if not _wall_ray.is_colliding():
		return false

	var w3d: World3D = get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return false
	var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state
	var exclude_rids: Array[RID] = [get_rid()]
	if _is_carrying_prop and is_instance_valid(_carried_prop) and _carried_prop != null:
		var carried_rid: RID = _carried_prop.get_rid()
		if carried_rid.is_valid():
			exclude_rids.append(carried_rid)
	var clearance_mask: int = (
		PhysicsLayersScript.WORLD_STATIC
		| PhysicsLayersScript.VEHICLES
		| PhysicsLayersScript.DYNAMIC_PROPS
	)

	# 1. Overhead ceiling ray from capsule-interior origin; cap the ledge-top probe below any slab.
	var probe_origin_y: float = 0.54 if _is_crouching else 0.85
	var head_origin: Vector3 = global_position + Vector3.UP * probe_origin_y
	var ceil_q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		head_origin,
		global_position + Vector3.UP * (MANTLE_MAX_HEIGHT + 0.40),
		clearance_mask,
		exclude_rids,
		false,
		true
	)
	ceil_q.hit_from_inside = true
	var max_probe_y: float = minf(
		global_position.y + 2.25,
		_last_ground_y + MANTLE_MAX_HEIGHT + 0.15
	)
	var ceil_hit: Dictionary = space_state.intersect_ray(ceil_q)
	if not ceil_hit.is_empty():
		if (ceil_hit.get("normal", Vector3.ZERO) as Vector3) == Vector3.ZERO:
			return false
		var ceil_pos: Vector3 = ceil_hit.get("position", Vector3.ZERO)
		max_probe_y = minf(max_probe_y, ceil_pos.y - 0.05)
	if max_probe_y <= global_position.y + 0.55:
		return false

	# 2. Downward ledge-top probe at LedgeTopRay's forward offset.
	var probe_offset: Vector3 = _ledge_top_ray.position if _ledge_top_ray != null else Vector3(0.0, 2.25, -0.78)
	var probe_xz: Vector3 = to_global(Vector3(probe_offset.x, 0.0, probe_offset.z))
	var top_ray_from := Vector3(probe_xz.x, max_probe_y, probe_xz.z)
	var top_ray_to := Vector3(probe_xz.x, global_position.y + 0.10, probe_xz.z)
	var top_q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		top_ray_from,
		top_ray_to,
		PhysicsLayersScript.WORLD_STATIC,
		exclude_rids,
		false,
		true
	)
	top_q.hit_from_inside = true
	var top_hit: Dictionary = space_state.intersect_ray(top_q)
	if top_hit.is_empty():
		return false

	var top_normal: Vector3 = top_hit.get("normal", Vector3.ZERO)
	if top_normal.y < 0.70:
		return false

	var top_point: Vector3 = top_hit.get("position", Vector3.ZERO)
	var ground_h: float = top_point.y - _last_ground_y
	if ground_h < MANTLE_MIN_HEIGHT or ground_h > MANTLE_MAX_HEIGHT:
		return false
	var rel_h: float = top_point.y - global_position.y
	if rel_h < 0.20 or rel_h > MANTLE_MAX_HEIGHT:
		return false

	# 3. Unobstructed riser above the head and horizontal step-in above the ledge lip.
	var riser_top_y: float = maxf(global_position.y + CAPSULE_HEIGHT_STANDING, top_point.y + 0.30)
	var riser_q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		head_origin,
		Vector3(global_position.x, riser_top_y, global_position.z),
		clearance_mask,
		exclude_rids,
		false,
		true
	)
	riser_q.hit_from_inside = true
	if not space_state.intersect_ray(riser_q).is_empty():
		return false

	var step_in_q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		Vector3(global_position.x, top_point.y + 0.15, global_position.z),
		Vector3(top_point.x, top_point.y + 0.30, top_point.z),
		clearance_mask,
		exclude_rids,
		false,
		true
	)
	step_in_q.hit_from_inside = true
	if not space_state.intersect_ray(step_in_q).is_empty():
		return false

	# 4. Full standing clearance above top_point.
	if _mantle_clearance_shape != null:
		var clear_shape_q := PhysicsShapeQueryParameters3D.new()
		clear_shape_q.shape = _mantle_clearance_shape
		clear_shape_q.transform = Transform3D(Basis.IDENTITY, top_point + Vector3.UP * 0.95)
		clear_shape_q.collision_mask = clearance_mask
		clear_shape_q.exclude = exclude_rids
		clear_shape_q.collide_with_areas = false
		clear_shape_q.collide_with_bodies = true
		if not space_state.intersect_shape(clear_shape_q, 1).is_empty():
			return false

	_is_mantling = true
	_is_sliding = false
	_jump_buffer = 0.0
	_coyote_timer = 0.0
	_set_crouch_collider(false)
	_mantle_elapsed = 0.0
	_mantle_duration = lerpf(0.22, 0.40, clampf((rel_h - MANTLE_MIN_HEIGHT) / (MANTLE_MAX_HEIGHT - MANTLE_MIN_HEIGHT), 0.0, 1.0))
	_mantle_start = global_position
	_mantle_target = top_point + Vector3.UP * 0.05
	velocity = Vector3.ZERO
	if is_local():
		_play_sfx(&"sfx_player_mantle")
	return true


func _step_mantle(delta: float) -> void:
	_mantle_elapsed += delta
	var t: float = clampf(_mantle_elapsed / maxf(_mantle_duration, 0.05), 0.0, 1.0)
	var vert_t: float = smoothstep(0.0, 0.60, t)
	var horiz_t: float = smoothstep(0.35, 1.0, t)

	var next_pos := Vector3(
		lerpf(_mantle_start.x, _mantle_target.x, horiz_t),
		lerpf(_mantle_start.y, _mantle_target.y, vert_t),
		lerpf(_mantle_start.z, _mantle_target.z, horiz_t)
	)
	global_position = next_pos
	velocity = Vector3.ZERO

	if is_local() and _fp_camera != null and _fp_camera.has_method(&"update_locomotion_feedback"):
		_fp_camera.call(
			&"update_locomotion_feedback",
			delta,
			HEAD_HEIGHT_STANDING,
			0.0,
			false,
			false,
			false,
			false,
			0.0,
			0.0
		)

	if t >= 1.0:
		_is_mantling = false
		_mantle_cooldown = MANTLE_COOLDOWN_SEC
		_jump_buffer = 0.0
		_coyote_timer = 0.0
		_last_ground_y = global_position.y
		var forward_nudge: Vector3 = -global_transform.basis.z
		forward_nudge.y = 0.0
		if forward_nudge.length_squared() > 1e-6:
			velocity = forward_nudge.normalized() * (WALK_SPEED * 0.75 if _inp_move().y < -0.1 else 2.0)

	if _is_server() and is_local() and (_is_carrying_prop or is_instance_valid(_carried_prop)):
		_handle_carry_inputs_and_step(delta, {})


func _sync_game_state_transform() -> void:
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.player_position = global_position
		gs.player_rotation_y = rotation.y


# ==============================================================================
# Life state machine (host authoritative)
# ==============================================================================

func _on_life_state_changed(prev: int, now: int) -> void:
	_apply_life_groups()
	_apply_life_collision()
	if now == Life.ALIVE:
		_squad_wiped_latched = false
		_squad_wiped_rpc_sent = false
	if now != Life.ALIVE and _is_sliding:
		_is_sliding = false
	if now == Life.DOWNED:
		_set_crouch_collider(true)
		if _is_carrying_prop or is_instance_valid(_carried_prop):
			drop_prop(0.0)
	elif now == Life.ALIVE and prev == Life.DOWNED:
		if _can_stand_up():
			_set_crouch_collider(false)
	if now == Life.DEAD:
		velocity = Vector3.ZERO
		_is_mantling = false
	if not _ready_done or not is_inside_tree():
		return
	match now:
		Life.DOWNED:
			_emit_bus(&"player_downed", [peer_id])
		Life.DEAD:
			_emit_bus(&"player_died", [peer_id])
	if is_local():
		match now:
			Life.DOWNED:
				_play_sfx(&"sfx_player_downed")
				if _fp_camera != null and _fp_camera.has_method(&"add_trauma"):
					_fp_camera.call(&"add_trauma", 0.6)
			Life.DEAD:
				_play_sfx(&"sfx_player_died")
	elif now == Life.DOWNED:
		_play_sfx(&"sfx_player_downed", true)
	elif now == Life.DEAD:
		_play_sfx(&"sfx_player_died", true)
	_refresh_local_presentation(true)


func _apply_life_groups() -> void:
	if life_state == Life.ALIVE:
		if not is_in_group(&"player_alive"):
			add_to_group(&"player_alive")
	elif is_in_group(&"player_alive"):
		remove_from_group(&"player_alive")


func _apply_life_collision() -> void:
	if _collision_shape == null:
		return
	if _in_vehicle_seat:
		_collision_shape.disabled = true
	else:
		_collision_shape.disabled = life_state == Life.DEAD


func _server_life_tick(delta: float) -> void:
	if invuln_left > 0.0:
		invuln_left = maxf(0.0, invuln_left - delta)
	if life_state != Life.DOWNED:
		if revivers != 0:
			revivers = 0
		if revive_progress != 0.0 and not self_reviving:
			revive_progress = 0.0
		return
	if self_reviving:
		revive_progress = minf(1.0, revive_progress + delta / (SELF_REVIVE_SEC * _revive_time_mult_of(self)))
		if revive_progress >= 1.0:
			revive(peer_id)
		return
	# Count ALIVE teammates currently reviving me.
	var count: int = 0
	var a_reviver: int = 0
	var best_time_mult: float = 1.0
	for p: Node in _all_players():
		if p == self:
			continue
		if int(p.get(&"reviving_peer")) == peer_id and int(p.get(&"life_state")) == Life.ALIVE:
			var m: float = _revive_time_mult_of(p)
			if count == 0 or m < best_time_mult:
				best_time_mult = m
			count += 1
			if a_reviver == 0:
				a_reviver = int(p.get(&"peer_id"))
	revivers = count
	if count > 0:
		var dur: float = (REVIVE_TIME_TWO if count >= 2 else REVIVE_TIME_ONE) * best_time_mult
		revive_progress = minf(1.0, revive_progress + delta / dur)
		if revive_progress >= 1.0:
			revive(a_reviver)
		return
	revive_progress = maxf(0.0, revive_progress - REVIVE_DECAY_PER_SEC * delta)
	bleed_left = maxf(0.0, bleed_left - delta)
	if bleed_left <= 0.0:
		_go_dead()


## Host: an ALIVE player holding Interact near a downed teammate is reviving them.
func _server_revive_scan() -> void:
	var target_peer: int = 0
	if life_state == Life.ALIVE and not _in_vehicle_seat and not is_carrying_prop() and _inp_held(BTN_INTERACT):
		var t: Node3D = _find_revive_target()
		if t != null:
			target_peer = int(t.get(&"peer_id"))
	if reviving_peer != target_peer:
		reviving_peer = target_peer
		if target_peer != 0:
			velocity.x = 0.0
			velocity.z = 0.0


## Nearest DOWNED (not self-reviving) teammate within REVIVE_RADIUS, preferring the current target.
func _find_revive_target() -> Node3D:
	if life_state != Life.ALIVE or not is_inside_tree():
		return null
	var best: Node3D = null
	var best_d: float = INF
	for p: Node in _all_players():
		if p == self or not (p is Node3D):
			continue
		if int(p.get(&"life_state")) != Life.DOWNED or bool(p.get(&"self_reviving")):
			continue
		var d: float = global_position.distance_to((p as Node3D).global_position)
		if d > REVIVE_RADIUS:
			continue
		if int(p.get(&"peer_id")) == reviving_peer and reviving_peer != 0:
			return p as Node3D
		if d < best_d:
			best_d = d
			best = p as Node3D
	return best


## Host: per-frame hold-interact heartbeat (Turnstile Sentry hack, rest stops). Revive hold-E wins:
## while this player is reviving a downed teammate in range, the hovered interactable is not fed.
func _server_interact_hold(delta: float) -> void:
	if life_state != Life.ALIVE or reviving_peer != 0 or _in_vehicle_seat or is_carrying_prop():
		return
	if not _inp_held(BTN_INTERACT):
		return
	var target: Node = _resolve_hold_interact_target()
	if target != null and target.has_method(&"interact_hold"):
		target.call(&"interact_hold", self, delta)


## Same target as try_interact: the interactable under this player's crosshair ray.
func _resolve_hold_interact_target() -> Node:
	if _interact_ray == null or not is_instance_valid(_interact_ray) or not _interact_ray.is_inside_tree():
		return null
	_interact_ray.force_raycast_update()
	if not _interact_ray.is_colliding():
		return null
	var t: Node = _resolve_interactable_from_object(_interact_ray.get_collider())
	if t == null or not is_instance_valid(t) or t.is_queued_for_deletion():
		return null
	return t


func _go_down() -> void:
	if life_state != Life.ALIVE:
		return
	if _in_vehicle_seat:
		_host_leave_vehicle()
	_clear_pin()
	hp = 0.0
	downs_this_sector += 1
	reviving_peer = 0
	revive_progress = 0.0
	revivers = 0
	if downs_this_sector >= MAX_DOWNS_PER_SECTOR:
		_go_dead()
		return
	if _is_solo():
		if self_revives_left > 0:
			self_revives_left -= 1
			self_reviving = true
			bleed_left = 0.0
			bleed_max = 0.0
			life_state = Life.DOWNED
		else:
			_go_dead()
		return
	self_reviving = false
	bleed_left = maxf(BLEED_OUT_MIN_SEC, BLEED_OUT_SEC - BLEED_OUT_PENALTY_PER_DOWN * float(downs_this_sector - 1))
	bleed_max = bleed_left
	life_state = Life.DOWNED


func _go_dead() -> void:
	if life_state == Life.DEAD:
		return
	hp = 0.0
	bleed_left = 0.0
	bleed_max = 0.0
	revive_progress = 0.0
	revivers = 0
	self_reviving = false
	reviving_peer = 0
	_clear_pin()
	_clear_overshield()
	if _in_vehicle_seat:
		_host_leave_vehicle()
	life_state = Life.DEAD


## Host: true when every player is DOWNED or DEAD and nobody is self-reviving.
func is_squad_wiped() -> bool:
	var players: Array[Node] = _all_players()
	if players.is_empty():
		return false
	for p: Node in players:
		var ls: int = int(p.get(&"life_state"))
		if ls == Life.ALIVE:
			return false
		if ls == Life.DOWNED and bool(p.get(&"self_reviving")):
			return false
	return true


func _check_squad_wipe() -> void:
	if not _is_server():
		return
	if not is_squad_wiped():
		_squad_wiped_latched = false
		_squad_wiped_rpc_sent = false
		return
	var now_ms: int = Time.get_ticks_msec()
	if _squad_wiped_latched:
		# Re-announce while the squad stays wiped, so a listener that ignored the first emit
		# (e.g. Match during its post-respawn grace) can still recover the squad.
		if now_ms - _squad_wiped_last_msec < SQUAD_WIPE_REEMIT_MSEC:
			return
	_squad_wiped_latched = true
	_squad_wiped_last_msec = now_ms
	_emit_bus(&"squad_wiped", [])
	# Clients get exactly one RPC per wipe; the periodic re-announce is host-local only.
	if not _squad_wiped_rpc_sent and _can_rpc_to(0):
		_squad_wiped_rpc_sent = true
		_rpc_squad_wiped.rpc()


@rpc("authority", "call_remote", "reliable")
func _rpc_squad_wiped() -> void:
	# The reliable RPC can overtake the 30 Hz StateSync; wait (max 0.5 s) until synced state agrees.
	var t_end: int = Time.get_ticks_msec() + 500
	while is_inside_tree() and Time.get_ticks_msec() < t_end and not is_squad_wiped():
		await get_tree().process_frame
	if is_inside_tree():
		_emit_bus(&"squad_wiped", [])


func _on_sector_state_changed(_sector_id: StringName, state: StringName, _progress: float) -> void:
	if state != &"liberated" or not _is_server():
		return
	reset_sector_downs()
	if life_state == Life.DEAD:
		call_deferred(&"_respawn_near_teammate")


func _respawn_near_teammate() -> void:
	if life_state != Life.DEAD or not is_inside_tree():
		return
	for p: Node in _all_players():
		if p == self or not (p is Node3D) or int(p.get(&"life_state")) != Life.ALIVE:
			continue
		var mate: Node3D = p as Node3D
		var side: Vector3 = mate.global_transform.basis.x
		side.y = 0.0
		side = side.normalized() if side.length_squared() > 1e-6 else Vector3.RIGHT
		var xf := Transform3D(Basis(Vector3.UP, mate.rotation.y), mate.global_position + side * 1.5 + Vector3.UP * 0.2)
		respawn_at(xf)
		return


# ==============================================================================
# Public gameplay API (ARCHITECTURE §4) — host only; no-ops on clients
# ==============================================================================

## apply_damage(amount, dmg_type=&"kinetic", source=null, hit_pos=Vector3.ZERO) -> dealt
## Legacy order apply_damage(amount, hit_pos:Vector3, source, dmg_type, is_weakpoint) is still accepted.
func apply_damage(amount: float, arg2: Variant = &"kinetic", arg3: Variant = null, arg4: Variant = Vector3.ZERO, _arg5: Variant = false) -> float:
	var dmg_type: StringName = &"kinetic"
	var source: Node = null
	var hit_pos: Vector3 = Vector3.ZERO
	if arg2 is Vector3:
		hit_pos = arg2
		if arg3 is Node:
			source = arg3
		if arg4 is StringName or arg4 is String:
			dmg_type = StringName(arg4)
	else:
		if arg2 is StringName or arg2 is String:
			dmg_type = StringName(arg2)
		if arg3 is Node:
			source = arg3
		if arg4 is Vector3:
			hit_pos = arg4
	if not _is_server():
		return 0.0
	if not is_finite(amount) or amount <= 0.0:
		return 0.0
	if life_state == Life.DEAD:
		return 0.0
	var is_emp: bool = dmg_type == &"emp"
	if is_emp and is_faraday_shielded():
		return 0.0
	if invuln_left > 0.0:
		return 0.0
	var from_pos: Vector3 = hit_pos
	if (not from_pos.is_finite() or from_pos == Vector3.ZERO) and source is Node3D and is_instance_valid(source):
		from_pos = (source as Node3D).global_position
	if not from_pos.is_finite():
		from_pos = global_position

	var effective: float = amount
	var gs: GameStateScript = _game_state()
	if is_emp and gs != null and bool(gs.upgrades.get("faraday_plating", false)):
		effective *= 0.70
	effective *= _incoming_damage_mult()
	if not is_finite(effective) or effective <= 0.0:
		return 0.0

	if life_state == Life.DOWNED:
		if not self_reviving:
			bleed_left = maxf(0.0, bleed_left - effective * BLEED_PER_DAMAGE)
			if bleed_left <= 0.0:
				_go_dead()
		_notify_hurt(effective, from_pos, is_emp)
		return effective

	var remaining: float = effective
	var dealt: float = 0.0
	if shield > 0.0:
		var absorbed: float = minf(shield, remaining)
		shield = maxf(0.0, shield - absorbed)
		remaining -= absorbed
		dealt += absorbed
		if _overshield_left > 0.0:
			# Overshield soaks first: the temporary capacity shrinks with the damage taken.
			_consume_overshield(absorbed)
	if remaining > 0.0:
		var hp_hit: float = minf(hp, remaining)
		hp = maxf(0.0, hp - remaining)
		dealt += hp_hit
	_notify_hurt(dealt, from_pos, is_emp)
	if hp <= 0.0:
		_go_down()
	return dealt


func heal(amount: float, overheal: float = 0.0) -> void:
	if not _is_server() or not is_finite(amount) or amount <= 0.0:
		return
	if life_state != Life.ALIVE:
		return
	var cap: float = max_hp + (maxf(0.0, overheal) if is_finite(overheal) else 0.0)
	var amt: float = amount * clampf(get_stat_mult(&"heal_mult"), 0.0, 5.0)
	if hp < cap and amt > 0.0:
		hp = minf(cap, hp + amt)


func add_shield(amount: float) -> void:
	if not _is_server() or not is_finite(amount) or amount <= 0.0:
		return
	if life_state == Life.DEAD:
		return
	shield = minf(max_shield, shield + amount)


## DOWNED → ALIVE at 35% hp with 2 s invulnerability.
func revive(by_peer: int = 0) -> void:
	if not _is_server() or life_state != Life.DOWNED:
		return
	hp = maxf(1.0, max_hp * REVIVE_HP_FRAC)
	invuln_left = REVIVE_INVULN_SEC
	bleed_left = 0.0
	bleed_max = 0.0
	revive_progress = 0.0
	revivers = 0
	self_reviving = false
	last_reviver_peer = by_peer
	life_state = Life.ALIVE
	revive_count += 1


## Any state → ALIVE, full hp, 50 shield, 2 s invuln, teleported to xform.
func respawn_at(xform: Transform3D) -> void:
	if not _is_server():
		return
	if _is_carrying_prop or is_instance_valid(_carried_prop):
		drop_prop(0.0)
	if _in_vehicle_seat:
		_host_leave_vehicle()
	_clear_overshield()
	hp = max_hp
	shield = minf(RESPAWN_SHIELD, max_shield)
	invuln_left = RESPAWN_INVULN_SEC
	bleed_left = 0.0
	bleed_max = 0.0
	revive_progress = 0.0
	revivers = 0
	self_reviving = false
	reviving_peer = 0
	_emp_timer = 0.0
	_cryo_stacks = 0.0
	_cryo_decay_delay = 0.0
	_clear_pin()
	_graded_left = 0.0
	_graded_mult = 1.0
	_drift_left = 0.0
	life_state = Life.ALIVE
	_host_teleport(xform)
	respawn_count += 1


## Host: move this player to xform with no life-state change (CityBus fast travel, rest stop
## pads). The owner is told via _rpc_owner_teleport so its prediction doesn't fight the move.
func teleport_to(xform: Transform3D) -> void:
	if not _is_server():
		return
	if not xform.origin.is_finite():
		return
	if _is_carrying_prop or is_instance_valid(_carried_prop):
		drop_prop(0.0)
	if _in_vehicle_seat:
		_host_leave_vehicle()
	_clear_pin()
	_host_teleport(xform)


func _host_teleport(xform: Transform3D) -> void:
	_reset_locomotion()
	var pos: Vector3 = xform.origin if xform.origin.is_finite() else SchemasScript.POS_BHEE_SPAWN
	var fwd: Vector3 = -xform.basis.z
	var yaw: float = atan2(-fwd.x, -fwd.z) if Vector2(fwd.x, fwd.z).length_squared() > 1e-6 else rotation.y
	if not is_finite(yaw):
		yaw = rotation.y
	if _collision_shape != null:
		_collision_shape.disabled = true
	var head_y: float = HEAD_HEIGHT_STANDING
	if life_state == Life.DOWNED:
		_set_crouch_collider(true)
		head_y = HEAD_HEIGHT_DOWNED
	else:
		_set_crouch_collider(false)
	_teleport_jolt_kinematic(pos, yaw)
	_last_ground_y = global_position.y if is_inside_tree() else position.y
	_apply_life_collision()
	net_pos = global_position
	net_yaw = rotation.y
	if _fp_camera != null and _fp_camera.has_method(&"set_look_angles"):
		_fp_camera.call(&"set_look_angles", yaw, 0.0)
	if is_local():
		_hard_snap(global_position)
		_snap_local_view(head_y)
	elif _can_rpc_to(peer_id):
		_rpc_owner_teleport.rpc_id(peer_id, global_position, rotation.y)


## Legacy wrapper (old world code). Prefer respawn_at(Transform3D).
func respawn(spawn_pos: Vector3 = SchemasScript.POS_BHEE_SPAWN) -> void:
	respawn_at(Transform3D(Basis.IDENTITY, spawn_pos))


func kill() -> void:
	if not _is_server():
		return
	_go_dead()


func reset_sector_downs() -> void:
	if not _is_server():
		return
	downs_this_sector = 0


func add_boiler_bucks(delta_bb: int) -> void:
	if not _is_server():
		return
	boiler_bucks = maxi(0, boiler_bucks + delta_bb)


func _reset_locomotion() -> void:
	_is_sliding = false
	_is_sprinting = false
	_is_mantling = false
	_slide_timer = 0.0
	_slide_cooldown = 0.0
	_mantle_cooldown = 0.0
	_coyote_timer = 0.0
	_jump_buffer = 0.0
	_crouch_buffer = 0.0
	_knockback_timer = 0.0
	velocity = Vector3.ZERO


func _snap_local_view(head_y: float) -> void:
	if _head_pivot != null:
		_head_pivot.position.y = head_y
	if _fp_camera != null:
		if _fp_camera.has_method(&"snap_head_height"):
			_fp_camera.call(&"snap_head_height", head_y)
		if life_state != Life.DEAD and not _is_seated_driver():
			_fp_camera.make_current()


## Host: shove this player (enemy knockback / wind). Applied on the host simulation and mirrored to the
## owning client so its prediction doesn't snap back.
func apply_knockback(impulse: Vector3) -> void:
	if not _is_server() or not impulse.is_finite() or life_state == Life.DEAD or _in_vehicle_seat:
		return
	# Host decides the final impulse (incl. the anti-friction hop) and mirrors exactly that to the
	# owner, so host simulation and owner prediction stay identical.
	var imp: Vector3 = impulse * clampf(get_stat_mult(&"knockback"), 0.0, 3.0)
	if imp.length_squared() < 1e-6:
		return
	if imp.y < 1.0 and is_on_floor():
		imp.y += KNOCKBACK_HOP_SPEED
	_apply_knockback_impulse(imp)
	if not is_local() and _can_rpc_to(peer_id):
		_rpc_owner_knockback.rpc_id(peer_id, imp, _inp_seq())


@rpc("authority", "call_remote", "reliable")
func _rpc_owner_knockback(impulse: Vector3, host_seq: int = -1) -> void:
	if not is_local() or not impulse.is_finite():
		return
	_apply_knockback_impulse(impulse)
	# The host shoved us at its acked seq `host_seq`; we apply it now at our own (later) seq.
	# Ignore reconciliation until the host has acked past both, so in-between snapshots
	# (shoved host vs un-shoved history) don't yank us around.
	_knockback_reconcile_gate = maxi(host_seq, _inp_seq())


func _apply_knockback_impulse(imp: Vector3) -> void:
	velocity += imp
	_knockback_timer = KNOCKBACK_GRACE_SEC


@rpc("authority", "call_remote", "reliable")
func _rpc_owner_teleport(pos: Vector3, yaw: float) -> void:
	if not is_local() or not pos.is_finite():
		return
	_reset_locomotion()
	_set_crouch_collider(false)
	_teleport_jolt_kinematic(pos, yaw)
	_hard_snap(pos)
	if _fp_camera != null and _fp_camera.has_method(&"set_look_angles"):
		_fp_camera.call(&"set_look_angles", yaw, 0.0)
	_snap_local_view(HEAD_HEIGHT_STANDING)


func _notify_hurt(amount: float, from_pos: Vector3, is_emp: bool) -> void:
	if amount <= 0.0:
		return
	_emit_bus(&"player_hurt", [peer_id, amount, from_pos])
	if is_local():
		_on_local_hurt(amount, from_pos, is_emp)
	else:
		# Remote victim: positional hurt sound at the body on the host and every other peer
		# (the owner hears the 2D version from _on_local_hurt instead).
		_play_sfx(&"sfx_player_damaged_emp" if is_emp else &"sfx_player_damaged", true)
		if _can_rpc_to(peer_id):
			_rpc_owner_hurt.rpc_id(peer_id, amount, from_pos, is_emp)
		if _can_rpc_to(0):
			_rpc_remote_hurt_sfx.rpc(is_emp)


@rpc("authority", "call_remote", "unreliable")
func _rpc_remote_hurt_sfx(is_emp: bool) -> void:
	if is_local():
		return
	_play_sfx(&"sfx_player_damaged_emp" if is_emp else &"sfx_player_damaged", true)


@rpc("authority", "call_remote", "reliable")
func _rpc_owner_hurt(amount: float, from_pos: Vector3, is_emp: bool) -> void:
	if not is_local():
		return
	_emit_bus(&"player_hurt", [peer_id, amount, from_pos])
	_on_local_hurt(amount, from_pos, is_emp)


func _on_local_hurt(amount: float, from_pos: Vector3, is_emp: bool) -> void:
	_emit_bus(&"player_damaged", [amount, from_pos, is_emp])
	_play_sfx(&"sfx_player_damaged_emp" if is_emp else &"sfx_player_damaged")
	if _fp_camera != null and _fp_camera.has_method(&"add_trauma"):
		_fp_camera.call(&"add_trauma", clampf(amount / 45.0, 0.12, 0.85))


# ==============================================================================
# Local presentation (any peer): view, weapons gate, HUD mirror, prompts, spectate, avatar
# ==============================================================================

func _process(delta: float) -> void:
	if not _ready_done:
		return
	var local: bool = is_local()
	if local != _was_local_presented:
		_setup_view_for_ownership()
		if _avatar != null and _avatar.has_method(&"set_local"):
			_avatar.call(&"set_local", local)
		_gate_key = -1
	if _in_vehicle_seat:
		_follow_vehicle_seat()
	_update_avatar(delta)
	if not local:
		return
	_refresh_local_presentation(false)
	_tick_local_screen_effect(delta)
	# DEAD: SpectateCamera handles its own cycle input (_unhandled_input); don't double-cycle here.
	if life_state != Life.DEAD and not _in_vehicle_seat:
		_update_local_prompts()


func _update_avatar(delta: float) -> void:
	if _avatar == null or not is_instance_valid(_avatar):
		return
	_avatar.visible = life_state != Life.DEAD or not is_local()
	if _avatar.has_method(&"set_pose"):
		var spd: float = Vector2(velocity.x, velocity.z).length()
		var crouch: bool = _is_crouching or _in_vehicle_seat
		var pitch: float = net_pitch
		if _is_server() or is_local():
			pitch = _current_pitch()
		else:
			crouch = anim == ANIM_CROUCH or anim == ANIM_SLIDE
		if _avatar.has_method(&"set_footstep_context"):
			# Remote copies only: spatial steps from synced velocity + ground state (anim on clients,
			# real floor contact on the host). Local player keeps its own 2D footsteps.
			var grounded: bool = is_on_floor() if _is_server() else (anim != ANIM_AIR and anim != ANIM_SLIDE)
			if anim == ANIM_SLIDE:
				grounded = false
			_avatar.call(&"set_footstep_context", not is_local() and not _in_vehicle_seat, grounded)
		if _avatar.has_method(&"set_seated"):
			var seat_key := _vehicle_seat_idx if _in_vehicle_seat else -1
			var veh_key: int = _active_vehicle.get_instance_id() if (_in_vehicle_seat and is_instance_valid(_active_vehicle)) else 0
			if seat_key != _avatar_seat_key or veh_key != _avatar_seat_vehicle:
				_avatar_seat_key = seat_key
				_avatar_seat_vehicle = veh_key
				_avatar.call(&"set_seated", seat_key >= 0, _avatar_seat_profile() if seat_key >= 0 else &"upright")
		_avatar.call(&"set_pose", life_state, spd, crouch, pitch, delta)
	if (weapon_id != _avatar_weapon_id or weapon_tier != _avatar_weapon_tier or weapon_skin != _avatar_weapon_skin) and _avatar.has_method(&"set_weapon"):
		_avatar_weapon_id = weapon_id
		_avatar_weapon_tier = weapon_tier
		_avatar_weapon_skin = weapon_skin
		_avatar.call(&"set_weapon", weapon_id, weapon_tier, weapon_skin)
	if _avatar.has_method(&"set_vitals"):
		_avatar.call(
			&"set_vitals",
			hp / maxf(1.0, max_hp),
			shield / maxf(1.0, max_shield),
			bleed_left,
			revive_progress
		)


func _refresh_local_presentation(force: bool) -> void:
	if not is_local():
		return
	# 1. Weapons / hacking gate
	var weapons_on: bool = can_use_weapons()
	var downed: bool = life_state == Life.DOWNED
	var key: int = (1 if weapons_on else 0) | (2 if downed else 0) | (maxi(0, int(life_state)) << 2)
	if force or key != _gate_key:
		_gate_key = key
		if _weapon_rig != null and _weapon_rig.has_method(&"set_downed"):
			_weapon_rig.call(&"set_downed", downed)
		_set_combat_and_hacking_enabled(weapons_on and not _is_seated_driver())
		if life_state == Life.DEAD:
			_start_spectate()
		else:
			_stop_spectate()
	# 2. HUD mirror (legacy listeners + GameState)
	if force or hp != _mirror_hp or shield != _mirror_shield or max_hp != _mirror_max_hp or max_shield != _mirror_max_shield:
		_mirror_hp = hp
		_mirror_max_shield = max_shield
		_mirror_shield = shield
		_mirror_max_hp = max_hp
		var gs: GameStateScript = _game_state()
		if gs != null:
			gs.max_hp = max_hp
			gs.max_armor = max_shield
			gs.hp = hp
			gs.armor = shield
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"player_health_changed"):
			bus.emit_signal(&"player_health_changed", hp, max_hp, shield)


func _start_spectate() -> void:
	if _prompt_visible:
		_set_interaction_prompt(false, "", "")
	var cam: Camera3D = _ensure_spectate_camera()
	if cam == null:
		return
	if cam.has_method(&"is_active") and bool(cam.call(&"is_active")):
		return
	if cam.has_method(&"start"):
		cam.call(&"start", self)
	else:
		cam.make_current()
	if cam.has_method(&"get_target"):
		spectate_peer = _peer_of_node(cam.call(&"get_target") as Node)


func _stop_spectate() -> void:
	spectate_peer = 0
	if _spectate_cam == null or not is_instance_valid(_spectate_cam):
		return
	if _spectate_cam.has_method(&"is_active") and not bool(_spectate_cam.call(&"is_active")):
		return
	if _spectate_cam.has_method(&"stop"):
		_spectate_cam.call(&"stop")
	if _fp_camera != null and not _is_seated_driver():
		_fp_camera.make_current()


func get_spectate_target_name() -> String:
	if _spectate_cam != null and is_instance_valid(_spectate_cam) and _spectate_cam.has_method(&"get_target_name"):
		return str(_spectate_cam.call(&"get_target_name"))
	return ""


func _update_local_prompts() -> void:
	if life_state == Life.DOWNED:
		if self_reviving:
			_set_interaction_prompt(true, "", "Self-reviving (Dining Dollars) %d%%" % int(revive_progress * 100.0))
		elif revivers > 0:
			_set_interaction_prompt(true, "", "Being revived %d%%" % int(revive_progress * 100.0))
		else:
			_set_interaction_prompt(true, "", "DOWNED — bleeding out %ds" % int(ceilf(bleed_left)))
		return
	var target: Node3D = _find_revive_target()
	if target != null:
		var nm: String = str(target.get(&"display_name"))
		if reviving_peer != 0 and reviving_peer == int(target.get(&"peer_id")):
			var prog: float = float(target.get(&"revive_progress"))
			_set_interaction_prompt(true, "[E]", "Reviving %s… %d%%" % [nm, int(prog * 100.0)])
		else:
			_set_interaction_prompt(true, "[E]", "Hold to revive %s" % nm)
		return
	_update_interact_hover()


# ==============================================================================
# Interaction Ray ([E])
# ==============================================================================

func _update_interact_hover() -> void:
	if is_carrying_prop():
		_hovered_interactable = null
		_set_interaction_prompt(true, CARRY_PROMPT_KEY, CARRY_PROMPT_LABEL)
		return

	_hovered_interactable = null
	var next_vis: bool = false
	var next_key: String = ""
	var next_label: String = ""

	if _interact_ray != null and is_instance_valid(_interact_ray) and _interact_ray.is_inside_tree() and is_inside_tree():
		_interact_ray.force_raycast_update()
		if _interact_ray.is_colliding():
			var collider: Object = _interact_ray.get_collider()
			var veh: Node3D = _resolve_vehicle_from_object(collider)
			if veh != null and _is_vehicle_enterable(veh):
				next_vis = true
				next_key = "[F]"
				next_label = _get_vehicle_prompt_label(veh)
			else:
				var inter: Node = _resolve_interactable_from_object(collider)
				if inter != null:
					_hovered_interactable = inter
					next_vis = true
					next_key = "[E]"
					next_label = _get_interactable_label(inter)

	if not next_vis:
		var near_veh: Node3D = find_nearest_enterable_vehicle()
		if near_veh != null:
			next_vis = true
			next_key = "[F]"
			next_label = _get_vehicle_prompt_label(near_veh)

	_set_interaction_prompt(next_vis, next_key, next_label)


func _set_interaction_prompt(vis: bool, key_hint: String, label: String) -> void:
	if not is_local():
		return
	if _prompt_visible == vis and _prompt_key == key_hint and _prompt_label == label:
		return
	_prompt_visible = vis
	_prompt_key = key_hint
	_prompt_label = label
	_emit_bus(&"interaction_prompt_changed", [_prompt_visible, _prompt_key, _prompt_label])


func _resolve_interactable_from_object(collider: Object) -> Node:
	if collider == null or not is_instance_valid(collider) or not (collider is Node):
		return null
	var node: Node = collider as Node
	var is_hack_layer: bool = false
	if node is CollisionObject3D:
		is_hack_layer = PhysicsLayersScript.is_in_layer(
			node as CollisionObject3D, PhysicsLayersScript.INTERACT_HACK
		)
	if not is_hack_layer and not node.is_in_group(&"interactable"):
		return null

	var cur: Node = node
	for _hop: int in range(4):
		if cur == null:
			break
		if cur.has_method(&"interact"):
			return cur
		cur = cur.get_parent()
	return null


func _get_interactable_label(target: Node) -> String:
	if target.has_method(&"get_interaction_prompt"):
		var s: String = str(target.call(&"get_interaction_prompt"))
		if not s.is_empty():
			return s
	if target.has_meta(&"interaction_label"):
		var m: String = str(target.get_meta(&"interaction_label"))
		if not m.is_empty():
			return m
	return "Interact"


## Host: interact with whatever this player's crosshair is on.
func try_interact() -> bool:
	if _in_vehicle_seat:
		if not is_instance_valid(_active_vehicle):
			_restore_on_foot_state(global_position + Vector3.UP * 1.2)
		else:
			return false
	if life_state != Life.ALIVE:
		return false
	var target: Node = null
	if _interact_ray != null and is_instance_valid(_interact_ray) and _interact_ray.is_inside_tree():
		_interact_ray.force_raycast_update()
		if _interact_ray.is_colliding():
			target = _resolve_interactable_from_object(_interact_ray.get_collider())
	if target != null and is_instance_valid(target) and target.has_method(&"interact"):
		target.call(&"interact", self)
		return true
	return false


# ==============================================================================
# Tactile Prop Carry (host-local player only)
# ==============================================================================

func hold_prop(prop: RigidBody3D) -> bool:
	if (
		not is_instance_valid(prop)
		or prop == null
		or not (prop is RigidBody3D)
		or not prop.is_inside_tree()
		or prop.is_queued_for_deletion()
		or _in_vehicle_seat
		or not is_inside_tree()
		or life_state != Life.ALIVE
	):
		return false

	if _is_carrying_prop or is_instance_valid(_carried_prop):
		if is_instance_valid(_carried_prop) and _carried_prop == prop:
			return true
		drop_prop(0.0)

	_add_carry_exceptions(prop)

	_carried_prev_gravity_scale = prop.gravity_scale
	_carried_prev_linear_damp = prop.linear_damp
	_carried_prev_angular_damp = prop.angular_damp

	prop.gravity_scale = 0.0
	prop.sleeping = false
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO

	_carried_prop = prop
	_is_carrying_prop = true
	_carry_pickup_frame = Engine.get_physics_frames()
	_gate_key = -1

	if prop.has_method(&"on_picked_up"):
		prop.call(&"on_picked_up", self)

	if not _is_carrying_prop or not is_instance_valid(_carried_prop):
		return false

	_refresh_local_presentation(true)
	_play_sfx(&"pickup")
	_hovered_interactable = null
	_set_interaction_prompt(true, CARRY_PROMPT_KEY, CARRY_PROMPT_LABEL)
	return true


func drop_prop(punt_speed: float = 0.0) -> void:
	if not _is_carrying_prop and not is_instance_valid(_carried_prop):
		_carried_prop = null
		return

	var prop_valid: bool = is_instance_valid(_carried_prop)
	var prop: RigidBody3D = _carried_prop if prop_valid else null
	_is_carrying_prop = false
	_carried_prop = null
	_carry_drop_frame = Engine.get_physics_frames()
	_gate_key = -1

	var safe_punt: float = clampf(punt_speed, 0.0, CARRY_MAX_PUNT_SPEED) if is_finite(punt_speed) else 0.0
	if prop != null and is_instance_valid(prop):
		prop.gravity_scale = _carried_prev_gravity_scale
		prop.linear_damp = _carried_prev_linear_damp
		prop.angular_damp = _carried_prev_angular_damp
		prop.sleeping = false

		_remove_carry_exceptions(prop)

		var base_vel: Vector3 = velocity if velocity.is_finite() else Vector3.ZERO
		if safe_punt > 0.0:
			var aim_dir: Vector3 = _get_carry_aim_dir()
			var punt_vel: Vector3 = (base_vel * 0.35 + aim_dir * safe_punt).limit_length(CARRY_MAX_PUNT_SPEED)
			if punt_vel.is_finite():
				prop.linear_velocity = punt_vel
			if _fp_camera != null and is_instance_valid(_fp_camera) and _fp_camera.has_method(&"add_trauma"):
				_fp_camera.call(&"add_trauma", 0.14)
			_play_sfx(&"impact", true)
		else:
			var gentle_vel: Vector3 = (base_vel * 0.25).limit_length(6.0)
			prop.linear_velocity = gentle_vel if gentle_vel.is_finite() else Vector3.ZERO
			prop.angular_velocity = Vector3.ZERO

		if prop.has_method(&"on_dropped"):
			prop.call(&"on_dropped", self, safe_punt)

	if not _is_exiting_tree and is_inside_tree() and not is_queued_for_deletion():
		_refresh_local_presentation(true)
		if not _in_vehicle_seat and is_local():
			_update_interact_hover()


func _handle_carry_inputs_and_step(delta: float, edges: Dictionary) -> void:
	if not _is_carrying_prop and not is_instance_valid(_carried_prop):
		return
	if (
		not is_instance_valid(_carried_prop)
		or _carried_prop == null
		or not _carried_prop.is_inside_tree()
		or _carried_prop.is_queued_for_deletion()
	):
		drop_prop(0.0)
		return

	if Engine.get_physics_frames() > _carry_pickup_frame and _local_mouse_input_allowed():
		if Input.is_action_just_pressed(&"fire_primary"):
			drop_prop(CARRY_PUNT_SPEED)
			_suppress_weapon_fire_this_frame()
			return
		var rmb: bool = Input.is_action_just_pressed(&"fire_secondary")
		if bool(edges.get("interact", false)) or rmb:
			drop_prop(0.0)
			if rmb:
				_suppress_weapon_fire_this_frame()
			return

	_step_carried_prop(delta)


func _step_carried_prop(_delta: float) -> void:
	if not _is_carrying_prop:
		return
	if (
		not is_instance_valid(_carried_prop)
		or _carried_prop == null
		or not _carried_prop.is_inside_tree()
		or _carried_prop.is_queued_for_deletion()
	):
		drop_prop(0.0)
		return

	var prop: RigidBody3D = _carried_prop
	var cam_origin: Vector3 = _get_carry_aim_origin()
	var aim_dir: Vector3 = _get_carry_aim_dir()
	var hold_target: Vector3 = _compute_carry_hold_target(cam_origin, aim_dir)
	var prop_pos: Vector3 = prop.global_position
	if not prop_pos.is_finite() or prop_pos.distance_to(hold_target) > CARRY_SNAG_DROP_DISTANCE:
		drop_prop(0.0)
		return

	prop.sleeping = false

	var base_vel: Vector3 = velocity if velocity.is_finite() else Vector3.ZERO
	var err: Vector3 = hold_target - prop_pos
	var lin_vel: Vector3 = (err * CARRY_LIN_KP + base_vel * 0.25).limit_length(CARRY_MAX_LIN_SPEED)
	if lin_vel.is_finite():
		prop.linear_velocity = lin_vel

	var cur_basis: Basis = prop.global_transform.basis
	if not cur_basis.is_finite() or absf(cur_basis.determinant()) < 1e-5:
		cur_basis = Basis.IDENTITY
	else:
		cur_basis = cur_basis.orthonormalized()

	var safe_yaw: float = rotation.y if is_finite(rotation.y) else 0.0
	var target_basis: Basis = Basis.from_euler(Vector3(0.0, safe_yaw, 0.0))
	var err_basis: Basis = (target_basis * cur_basis.inverse()).orthonormalized()
	var q_err: Quaternion = err_basis.get_rotation_quaternion()
	if q_err.w < 0.0:
		q_err = -q_err

	var q_vec := Vector3(q_err.x, q_err.y, q_err.z)
	var sin_half: float = q_vec.length()
	var ang_drive: Vector3 = Vector3.ZERO
	if sin_half > 1e-5:
		var axis: Vector3 = q_vec / sin_half
		var angle: float = 2.0 * atan2(sin_half, clampf(q_err.w, 0.0, 1.0))
		ang_drive = axis * (angle * CARRY_YAW_KP)
	else:
		ang_drive = q_vec * (2.0 * CARRY_YAW_KP)

	var cur_ang_vel: Vector3 = prop.angular_velocity
	if not cur_ang_vel.is_finite():
		cur_ang_vel = Vector3.ZERO
	var next_ang_vel: Vector3 = (ang_drive - cur_ang_vel * CARRY_ANG_DAMP_FACTOR).limit_length(CARRY_MAX_ANG_SPEED)
	if next_ang_vel.is_finite():
		prop.angular_velocity = next_ang_vel


func _get_carry_aim_origin() -> Vector3:
	if _fp_camera != null and is_instance_valid(_fp_camera) and _fp_camera.is_inside_tree():
		var cam_pos: Vector3 = _fp_camera.global_position
		if cam_pos.is_finite():
			return cam_pos
	var base_pos: Vector3 = global_position if is_inside_tree() else position
	var fallback_origin: Vector3 = base_pos + Vector3.UP * get_head_height()
	return fallback_origin if fallback_origin.is_finite() else Vector3(0.0, HEAD_HEIGHT_STANDING, 0.0)


func _get_carry_aim_dir() -> Vector3:
	var raw_dir: Vector3
	if _fp_camera != null and is_instance_valid(_fp_camera) and _fp_camera.is_inside_tree():
		raw_dir = -_fp_camera.global_transform.basis.z
	elif is_inside_tree():
		raw_dir = -global_transform.basis.z
	else:
		raw_dir = -transform.basis.z
	if raw_dir.is_finite() and raw_dir.length_squared() > 1e-6:
		return raw_dir.normalized()
	return Vector3.FORWARD


func _compute_carry_hold_target(cam_origin: Vector3, aim_dir: Vector3) -> Vector3:
	var default_target: Vector3 = cam_origin + aim_dir * CARRY_HOLD_DISTANCE
	if not is_inside_tree():
		return default_target
	var w3d: World3D = get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return default_target

	var exclude_rids: Array[RID] = []
	var self_rid: RID = get_rid()
	if self_rid.is_valid():
		exclude_rids.append(self_rid)
	if _is_carrying_prop and is_instance_valid(_carried_prop) and _carried_prop != null:
		var prop_rid: RID = _carried_prop.get_rid()
		if prop_rid.is_valid():
			exclude_rids.append(prop_rid)

	var ray_to: Vector3 = cam_origin + aim_dir * (CARRY_HOLD_DISTANCE + CARRY_WALL_MARGIN)
	var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		cam_origin,
		ray_to,
		PhysicsLayersScript.WORLD_STATIC | PhysicsLayersScript.VEHICLES,
		exclude_rids,
		false,
		true
	)
	var hit: Dictionary = w3d.direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_pos: Vector3 = hit.get("position", default_target)
		var hit_normal: Vector3 = hit.get("normal", Vector3.ZERO)
		if hit_pos.is_finite() and hit_normal.is_finite():
			var hit_dist: float = cam_origin.distance_to(hit_pos)
			var raw_offset: Vector3 = aim_dir * (hit_dist - CARRY_WALL_MARGIN) + hit_normal * CARRY_WALL_NORMAL_OFFSET
			var fwd_dist: float = raw_offset.dot(aim_dir)
			if fwd_dist < CARRY_MIN_HOLD_DISTANCE:
				raw_offset += aim_dir * (CARRY_MIN_HOLD_DISTANCE - fwd_dist)
			return cam_origin + raw_offset
	return default_target


func _add_carry_exceptions(prop: RigidBody3D) -> void:
	if not is_instance_valid(prop):
		return
	add_collision_exception_with(prop)
	prop.add_collision_exception_with(self)
	if _interact_ray != null and is_instance_valid(_interact_ray):
		_interact_ray.add_exception(prop)
	if _ceiling_check != null and is_instance_valid(_ceiling_check):
		_ceiling_check.add_exception(prop)
	if _wall_ray != null and is_instance_valid(_wall_ray):
		_wall_ray.add_exception(prop)
	if _ledge_top_ray != null and is_instance_valid(_ledge_top_ray):
		_ledge_top_ray.add_exception(prop)


func _remove_carry_exceptions(prop: RigidBody3D) -> void:
	if not is_instance_valid(prop):
		return
	remove_collision_exception_with(prop)
	prop.remove_collision_exception_with(self)
	if _interact_ray != null and is_instance_valid(_interact_ray):
		_interact_ray.remove_exception(prop)
	if _ceiling_check != null and is_instance_valid(_ceiling_check):
		_ceiling_check.remove_exception(prop)
	if _wall_ray != null and is_instance_valid(_wall_ray):
		_wall_ray.remove_exception(prop)
	if _ledge_top_ray != null and is_instance_valid(_ledge_top_ray):
		_ledge_top_ray.remove_exception(prop)


func _suppress_weapon_fire_this_frame() -> void:
	if _weapon_rig != null and is_instance_valid(_weapon_rig):
		if _weapon_rig.has_method(&"set_combat_enabled"):
			_weapon_rig.call(&"set_combat_enabled", false)
		elif _weapon_rig.has_method(&"set_controls_enabled"):
			_weapon_rig.call(&"set_controls_enabled", false)
		call_deferred(&"_restore_weapon_combat_post_frame")


func _restore_weapon_combat_post_frame() -> void:
	if not is_inside_tree():
		return
	_gate_key = -1
	_refresh_local_presentation(true)


# ==============================================================================
# Vehicle contract ([F]) — host-local player only
# ==============================================================================

func find_nearest_enterable_vehicle() -> Node3D:
	if not is_inside_tree():
		return null
	if _interact_ray != null and is_instance_valid(_interact_ray) and _interact_ray.is_inside_tree():
		_interact_ray.force_raycast_update()
		if _interact_ray.is_colliding():
			var aimed_veh: Node3D = _resolve_vehicle_from_object(_interact_ray.get_collider())
			if aimed_veh != null and _is_vehicle_enterable(aimed_veh):
				var max_r: float = _get_vehicle_enter_radius(aimed_veh)
				if global_position.distance_to(aimed_veh.global_position) <= max_r + 1.5:
					return aimed_veh

	var best: Node3D = null
	var best_dist_sq: float = INF
	for node: Node in get_tree().get_nodes_in_group(&"vehicles"):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var v: Node3D = node as Node3D
		if not _is_vehicle_enterable(v):
			continue
		var max_radius: float = _get_vehicle_enter_radius(v)
		var d_sq: float = global_position.distance_squared_to(v.global_position)
		if d_sq <= max_radius * max_radius and d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best = v
	return best


func _resolve_vehicle_from_object(collider: Object) -> Node3D:
	if collider == null or not is_instance_valid(collider) or not (collider is Node):
		return null
	var node: Node = collider as Node
	if node.has_meta(&"vehicle_owner"):
		var raw: Variant = node.get_meta(&"vehicle_owner")
		if is_instance_valid(raw) and raw is Node3D:
			return raw as Node3D
		if raw is NodePath:
			var resolved: Node = node.get_node_or_null(raw as NodePath)
			if is_instance_valid(resolved) and resolved is Node3D:
				return resolved as Node3D
	var cur: Node = node
	for _hop: int in range(4):
		if cur == null or not is_instance_valid(cur):
			break
		if cur is Node3D and cur.is_in_group(&"vehicles"):
			return cur as Node3D
		cur = cur.get_parent()
	return null


func _is_vehicle_enterable(vehicle: Node3D) -> bool:
	if vehicle == null or not is_instance_valid(vehicle) or not vehicle.is_inside_tree() or vehicle.is_queued_for_deletion():
		return false
	if not vehicle.has_method(&"can_enter") or not (vehicle.has_method(&"request_enter") or vehicle.has_method(&"enter_driver")):
		return false
	return bool(vehicle.call(&"can_enter", self))


func _get_vehicle_enter_radius(vehicle: Node3D) -> float:
	if vehicle != null:
		var spec_id: Variant = vehicle.get(&"vehicle_spec_id")
		if spec_id is StringName and (spec_id as StringName) == SchemasScript.VEH_BOILERMAKER_SPECIAL:
			return BOILERMAKER_ENTER_RADIUS
	return VEHICLE_ENTER_RADIUS


func _get_vehicle_prompt_label(vehicle: Node3D) -> String:
	if vehicle != null:
		var spec_id: Variant = vehicle.get(&"vehicle_spec_id")
		if spec_id is StringName:
			match spec_id as StringName:
				SchemasScript.VEH_SPIN_SCOOTER:
					return "Ride Spin-X Scooter"
				SchemasScript.VEH_TURBO_GATOR:
					return "Drive Turbo-Gator"
				SchemasScript.VEH_PUPD_INTERCEPTOR:
					return "Drive PUPD Interceptor"
				SchemasScript.VEH_BOILERMAKER_SPECIAL:
					return "Commandeer Boilermaker Special"
	return "Enter Vehicle"


func _compute_vehicle_forward_yaw(veh: Node3D) -> float:
	if veh == null or not is_instance_valid(veh) or not veh.is_inside_tree() or not veh.global_basis.is_finite():
		return rotation.y
	var veh_fwd := Vector3(veh.global_basis.z.x, 0.0, veh.global_basis.z.z)
	if veh_fwd.length_squared() > 1e-4:
		return wrapf(atan2(-veh_fwd.x, -veh_fwd.z), -PI, PI)
	var raw_yaw: float = veh.global_rotation.y
	return wrapf(raw_yaw + PI, -PI, PI) if is_finite(raw_yaw) else rotation.y


func enter_vehicle(vehicle: Node3D) -> bool:
	if not is_inside_tree() or is_queued_for_deletion() or life_state != Life.ALIVE:
		return false
	if _in_vehicle_seat:
		if not is_instance_valid(_active_vehicle) or not _active_vehicle.is_inside_tree():
			_restore_on_foot_state(global_position + Vector3.UP * 1.2)
		else:
			return false
	if not _is_vehicle_enterable(vehicle) or not vehicle.has_method(&"enter_driver"):
		return false
	var entered: bool = bool(vehicle.call(&"enter_driver", self))
	if not entered:
		return false
	if _in_vehicle_seat:
		# The vehicle's seat hook already applied the seated state (on_vehicle_seat_changed).
		return true

	_in_vehicle_seat = true
	_active_vehicle = vehicle
	_vehicle_seat_idx = 0
	if _is_carrying_prop or is_instance_valid(_carried_prop):
		drop_prop(0.0)
	_vehicle_toggle_cooldown = VEHICLE_TOGGLE_COOLDOWN_SEC
	_is_sliding = false
	_is_mantling = false
	_is_sprinting = false
	velocity = Vector3.ZERO

	if _collision_shape != null:
		_collision_shape.disabled = true

	_set_combat_and_hacking_enabled(false)
	_gate_key = -1

	if _fp_camera != null:
		_fp_camera.current = false
		if _fp_camera.has_method(&"set_viewmodels_visible"):
			_fp_camera.call(&"set_viewmodels_visible", false)

	_set_interaction_prompt(false, "", "")
	_teleport_jolt_kinematic(vehicle.global_position, _compute_vehicle_forward_yaw(vehicle))
	_sync_game_state_transform()
	return true


func exit_vehicle() -> bool:
	if not _in_vehicle_seat:
		return false
	var exit_pos: Vector3 = global_position + Vector3.UP * 1.2
	if is_instance_valid(_active_vehicle) and _active_vehicle.is_inside_tree() and _active_vehicle.has_method(&"exit_driver"):
		var raw_pos: Variant = _active_vehicle.call(&"exit_driver", false)
		if raw_pos is Vector3 and (raw_pos as Vector3).is_finite():
			exit_pos = raw_pos as Vector3
	_restore_on_foot_state(exit_pos)
	return true


## Owning peer only ([F]). Networked vehicles: request a seat / exit from the host; the seat
## state is applied on every peer by the vehicle calling on_vehicle_seat_changed().
func try_enter_or_exit_vehicle() -> bool:
	if _in_vehicle_seat:
		_vehicle_toggle_cooldown = VEHICLE_TOGGLE_COOLDOWN_SEC
		if is_instance_valid(_active_vehicle) and _active_vehicle.is_inside_tree() and _active_vehicle.has_method(&"request_exit"):
			_active_vehicle.call(&"request_exit")
			return true
		return exit_vehicle()
	var vehicle: Node3D = find_nearest_enterable_vehicle()
	if vehicle == null:
		return false
	_vehicle_toggle_cooldown = VEHICLE_TOGGLE_COOLDOWN_SEC
	if vehicle.has_method(&"request_enter"):
		vehicle.call(&"request_enter", -1)
		return true
	return enter_vehicle(vehicle)


## Vehicle seat hook — called by VehicleController on EVERY peer when this player's seat
## changes (seat_idx >= 0 seated: 0 = driver, >0 passenger; -1 = left the vehicle). On the
## owning peer an exit has already been teleported to the safe exit position by the vehicle.
func on_vehicle_seat_changed(vehicle: Node3D, seat_idx: int) -> void:
	if seat_idx >= 0:
		if vehicle == null or not is_instance_valid(vehicle):
			return
		_in_vehicle_seat = true
		_active_vehicle = vehicle
		_vehicle_seat_idx = seat_idx
		if _is_carrying_prop or is_instance_valid(_carried_prop):
			drop_prop(0.0)
		_vehicle_toggle_cooldown = VEHICLE_TOGGLE_COOLDOWN_SEC
		_reset_locomotion()
		_history.clear()
		_pending_correction = Vector3.ZERO
		if _collision_shape != null:
			_collision_shape.disabled = true
		_gate_key = -1
		if is_local() and _prompt_visible:
			_set_interaction_prompt(false, "", "")
		if _head_pivot != null:
			_head_pivot.position.y = SEATED_HEAD_HEIGHT
		if _fp_camera != null:
			if _fp_camera.has_method(&"snap_head_height"):
				_fp_camera.call(&"snap_head_height", SEATED_HEAD_HEIGHT)
			if is_local():
				if _is_seated_driver():
					# The vehicle makes its cockpit/chase camera current for the local driver.
					_fp_camera.current = false
					if _fp_camera.has_method(&"set_viewmodels_visible"):
						_fp_camera.call(&"set_viewmodels_visible", false)
				elif life_state != Life.DEAD:
					_fp_camera.make_current()
					if _fp_camera.has_method(&"set_viewmodels_visible"):
						_fp_camera.call(&"set_viewmodels_visible", true)
		_follow_vehicle_seat()
		_refresh_local_presentation(true)
		_sync_game_state_transform()
		return
	# Left the vehicle.
	if not _in_vehicle_seat:
		return
	if vehicle != null and is_instance_valid(_active_vehicle) and _active_vehicle != vehicle:
		return
	if _is_exiting_tree or not is_inside_tree():
		_in_vehicle_seat = false
		_active_vehicle = null
		_vehicle_seat_idx = -1
		return
	_restore_on_foot_state(global_position)


## Seat index while seated (0 = driver, >0 passenger), -1 on foot.
func get_vehicle_seat() -> int:
	return _vehicle_seat_idx if _in_vehicle_seat else -1


func _is_seated_driver() -> bool:
	return _in_vehicle_seat and _vehicle_seat_idx <= 0


## Keep the body glued to its seat (all peers). False when the vehicle is gone.
func _follow_vehicle_seat() -> bool:
	if not _in_vehicle_seat:
		return false
	var veh: Node3D = _active_vehicle
	if veh == null or not is_instance_valid(veh) or not veh.is_inside_tree() or veh.is_queued_for_deletion():
		return false
	var pos: Vector3 = veh.global_position
	if _vehicle_seat_idx >= 0 and veh.has_method(&"get_seat_transform"):
		var xf: Variant = veh.call(&"get_seat_transform", _vehicle_seat_idx)
		if xf is Transform3D and (xf as Transform3D).origin.is_finite():
			pos = (xf as Transform3D).origin
	if pos.is_finite():
		global_position = pos
	if _is_seated_driver():
		var veh_yaw: float = _compute_vehicle_forward_yaw(veh)
		if is_finite(veh_yaw):
			rotation.y = veh_yaw
	velocity = Vector3.ZERO
	return true


## Host: take this player out of its vehicle (down / death / respawn / teleport).
func _host_leave_vehicle() -> void:
	if not _in_vehicle_seat:
		return
	var veh: Node3D = _active_vehicle
	if is_instance_valid(veh) and veh.is_inside_tree():
		if _is_server() and veh.has_method(&"host_eject_peer"):
			veh.call(&"host_eject_peer", peer_id)
		elif is_local() and veh.has_method(&"request_exit"):
			veh.call(&"request_exit")
		elif is_local() and veh.has_method(&"exit_driver"):
			exit_vehicle()
			return
	if _in_vehicle_seat:
		var exit_pos: Vector3 = global_position + Vector3.UP * 1.2
		if is_instance_valid(veh) and veh.is_inside_tree() and veh.has_method(&"compute_safe_exit_position"):
			var raw: Variant = veh.call(&"compute_safe_exit_position")
			if raw is Vector3 and (raw as Vector3).is_finite():
				exit_pos = raw as Vector3
		_restore_on_foot_state(exit_pos)


func on_vehicle_force_ejected(vehicle: Node3D, exit_pos: Vector3) -> void:
	if not _in_vehicle_seat:
		return
	if is_instance_valid(_active_vehicle) and vehicle != null and _active_vehicle != vehicle:
		return
	var safe_pos: Vector3 = exit_pos if exit_pos.is_finite() else (global_position + Vector3.UP * 1.2)
	_restore_on_foot_state(safe_pos)
	if _fp_camera != null and _fp_camera.has_method(&"add_trauma"):
		_fp_camera.call(&"add_trauma", 0.35)


func _restore_on_foot_state(exit_pos: Vector3) -> void:
	var exit_yaw: float = rotation.y
	if is_instance_valid(_active_vehicle):
		exit_yaw = _compute_vehicle_forward_yaw(_active_vehicle)

	_in_vehicle_seat = false
	_active_vehicle = null
	_vehicle_seat_idx = -1
	_history.clear()
	_pending_correction = Vector3.ZERO
	_vehicle_toggle_cooldown = VEHICLE_TOGGLE_COOLDOWN_SEC
	velocity = Vector3.ZERO
	_is_sliding = false
	_is_mantling = false

	var target_pos: Vector3 = exit_pos if exit_pos.is_finite() else SchemasScript.POS_BHEE_SPAWN

	# Keep collision disabled while teleporting Jolt's kinematic body (STATIC → TRANSFORM → KINEMATIC).
	if _collision_shape != null:
		_collision_shape.disabled = true

	_teleport_jolt_kinematic(target_pos, exit_yaw)
	_last_ground_y = global_position.y

	# DOWNED riders (host ejects them) keep the crawl collider + downed head height.
	var downed_now: bool = life_state == Life.DOWNED
	if downed_now:
		_set_crouch_collider(true)
	else:
		var can_stand: bool = _can_stand_up()
		if not can_stand:
			_set_crouch_collider(true)
		elif _is_crouching:
			_set_crouch_collider(false)

	_apply_life_collision()

	var target_head_y: float = HEAD_HEIGHT_DOWNED if downed_now else (HEAD_HEIGHT_CROUCH if _is_crouching else HEAD_HEIGHT_STANDING)
	if _head_pivot != null:
		_head_pivot.position.y = target_head_y

	if _fp_camera != null:
		if _fp_camera.has_method(&"set_look_angles"):
			_fp_camera.call(&"set_look_angles", exit_yaw, 0.0)
		if _fp_camera.has_method(&"snap_head_height"):
			_fp_camera.call(&"snap_head_height", target_head_y)
		if is_local() and life_state != Life.DEAD:
			_fp_camera.make_current()
		if _fp_camera.has_method(&"set_viewmodels_visible"):
			_fp_camera.call(&"set_viewmodels_visible", is_local())

	_gate_key = -1
	_refresh_local_presentation(true)
	_sync_game_state_transform()


func _set_combat_and_hacking_enabled(enabled: bool) -> void:
	var local: bool = is_local()
	var weapon_enabled: bool = enabled and local and not is_carrying_prop()
	var vm_visible: bool = weapon_enabled or (local and life_state == Life.DOWNED and not is_carrying_prop())
	if _weapon_rig != null:
		if _weapon_rig.has_method(&"set_combat_enabled"):
			_weapon_rig.call(&"set_combat_enabled", weapon_enabled)
		elif _weapon_rig.has_method(&"set_controls_enabled"):
			_weapon_rig.call(&"set_controls_enabled", weapon_enabled)
		if _weapon_rig.has_method(&"set_viewmodel_visible"):
			_weapon_rig.call(&"set_viewmodel_visible", vm_visible and not _is_seated_driver())

	var hack_enabled: bool = enabled and local and life_state == Life.ALIVE
	if _cyberdeck != null:
		if _cyberdeck.has_method(&"set_hacking_enabled"):
			_cyberdeck.call(&"set_hacking_enabled", hack_enabled)
		elif _cyberdeck.has_method(&"set_controls_enabled"):
			_cyberdeck.call(&"set_controls_enabled", hack_enabled)
		if _cyberdeck.has_method(&"set_viewmodel_visible"):
			_cyberdeck.call(&"set_viewmodel_visible", hack_enabled)


# ==============================================================================
# Status effects & weakpoint hook
# ==============================================================================

func on_weakpoint_kill() -> void:
	if _cyberdeck == null:
		return
	if _cyberdeck.has_method(&"notify_weakpoint_kill_from_source"):
		_cyberdeck.call(&"notify_weakpoint_kill_from_source")
	elif _cyberdeck.has_method(&"add_weakpoint_kill_ram"):
		_cyberdeck.call(&"add_weakpoint_kill_ram")


func apply_emp(duration_sec: float, damage: float = 0.0, source: Node = null) -> void:
	if not _is_server():
		return
	var valid_dur: bool = is_finite(duration_sec) and duration_sec > 0.0
	var valid_dmg: bool = is_finite(damage) and damage > 0.0
	if not valid_dur and not valid_dmg:
		return
	if is_faraday_shielded() or life_state == Life.DEAD:
		return
	if valid_dur:
		_emp_timer = maxf(_emp_timer, duration_sec)
	if valid_dmg:
		apply_damage(damage, &"emp", source, global_position if is_inside_tree() else position)
	if is_local():
		if _fp_camera != null and _fp_camera.has_method(&"add_trauma"):
			_fp_camera.call(&"add_trauma", 0.35)
		if _cyberdeck != null and _cyberdeck.has_method(&"is_visor_active") and bool(_cyberdeck.call(&"is_visor_active")):
			if _cyberdeck.has_method(&"toggle_visor"):
				_cyberdeck.call(&"toggle_visor", false)


func apply_cryo(stacks: float = 1.0, _source: Node = null) -> void:
	if not _is_server():
		return
	if not is_finite(stacks) or stacks <= 0.0 or life_state == Life.DEAD:
		return
	_cryo_stacks = clampf(_cryo_stacks + stacks, 0.0, 3.0)
	_cryo_decay_delay = 2.0
	if is_local() and _fp_camera != null and _fp_camera.has_method(&"add_trauma"):
		_fp_camera.call(&"add_trauma", 0.12)


# ------------------------------------------------------------------------------
# Enemy CC hooks (enemies_to_combat_player_cc_hooks.md) — host authority
# ------------------------------------------------------------------------------

## Host: pin this player (Boiler-Hound pounce). Can't move / jump; can still shoot.
## Ends after `sec`, on clear_pin(), when `source` dies / leaves, or on down / death / respawn.
func apply_pin(sec: float, source: Node = null) -> void:
	if not _is_server() or not is_finite(sec) or sec <= 0.0:
		return
	if life_state != Life.ALIVE or _in_vehicle_seat:
		return
	pinned_left = maxf(pinned_left, minf(sec, PIN_MAX_SEC))
	_pin_source = source if (source != null and is_instance_valid(source)) else null
	_is_sliding = false
	_is_sprinting = false
	velocity.x = 0.0
	velocity.z = 0.0


func clear_pin() -> void:
	if not _is_server():
		return
	_clear_pin()


func _clear_pin() -> void:
	if pinned_left != 0.0:
		pinned_left = 0.0
	_pin_source = null


func is_pinned() -> bool:
	return pinned_left > 0.0


## Host: local-player screen overlay (PowerPoint blur, blue screen, static). Forwarded to the
## owning peer; there it calls the HUD's show_screen_effect(id, sec) if present and emits
## EventBus.screen_effect (only if that signal exists). screen_effect_id/_left are polled vars.
func apply_screen_effect(id: StringName, sec: float) -> void:
	if not _is_server() or id == &"" or not is_finite(sec) or sec <= 0.0 or life_state == Life.DEAD:
		return
	var s: float = minf(sec, SCREEN_EFFECT_MAX_SEC)
	if is_local():
		_on_local_screen_effect(id, s)
	elif _can_rpc_to(peer_id):
		_rpc_owner_screen_effect.rpc_id(peer_id, id, s)


@rpc("authority", "call_remote", "reliable")
func _rpc_owner_screen_effect(id: StringName, sec: float) -> void:
	if not is_local() or not is_finite(sec):
		return
	_on_local_screen_effect(id, clampf(sec, 0.0, SCREEN_EFFECT_MAX_SEC))


func _on_local_screen_effect(id: StringName, sec: float) -> void:
	screen_effect_id = id
	screen_effect_left = sec
	if is_inside_tree():
		var hud: Node = get_tree().get_first_node_in_group(&"hud")
		if hud != null and hud.has_method(&"show_screen_effect"):
			hud.call(&"show_screen_effect", id, sec)
	_emit_bus(&"screen_effect", [id, sec])


func _tick_local_screen_effect(delta: float) -> void:
	if screen_effect_left <= 0.0:
		return
	screen_effect_left = maxf(0.0, screen_effect_left - delta)
	if screen_effect_left <= 0.0:
		screen_effect_id = &""


## Host: generic status hook. &"graded": incoming damage x opts.mult (1.2) for opts.sec (6 s);
## &"drift": low ground traction for opts.sec (3 s). Unknown ids are ignored.
func apply_status(id: StringName, opts: Dictionary = {}) -> void:
	if not _is_server() or life_state == Life.DEAD:
		return
	match id:
		&"graded":
			var m: float = float(opts.get("mult", GRADED_DEFAULT_MULT))
			var sec_g: float = float(opts.get("sec", GRADED_DEFAULT_SEC))
			if not is_finite(m) or not is_finite(sec_g) or sec_g <= 0.0:
				return
			_graded_mult = clampf(maxf(_graded_mult if _graded_left > 0.0 else 1.0, m), 1.0, 3.0)
			_graded_left = maxf(_graded_left, minf(sec_g, 30.0))
		&"drift":
			var sec_d: float = float(opts.get("sec", DRIFT_DEFAULT_SEC))
			if not is_finite(sec_d) or sec_d <= 0.0:
				return
			_drift_left = maxf(_drift_left, minf(sec_d, 30.0))
		_:
			return


func has_status(id: StringName) -> bool:
	match id:
		&"graded":
			return _graded_left > 0.0
		&"drift":
			return _is_drifting()
		&"pinned":
			return pinned_left > 0.0
		&"emp":
			return _emp_timer > 0.0 or (net_status & STATUS_EMP) != 0
	return false


## Host: clear harmful status effects (OneBowl / Scoops cleanse, heal kiosk).
func cleanse_status() -> void:
	if not _is_server():
		return
	_emp_timer = 0.0
	_cryo_stacks = 0.0
	_cryo_decay_delay = 0.0
	_graded_left = 0.0
	_graded_mult = 1.0
	_drift_left = 0.0
	_clear_pin()
	for m: StringName in [&"pve_slow_until", &"pve_burn_until", &"pve_stun_until", &"pve_overwhelmed_until"]:
		if has_meta(m):
			remove_meta(m)


func clear_status_effects() -> void:
	cleanse_status()


# ------------------------------------------------------------------------------
# Stat modifiers / overshield (reststops_to_combat_perk_hooks.md) — host authority
# ------------------------------------------------------------------------------

## Host: set (or replace) `source`'s modifier for `stat`. duration <= 0 = until changed.
## Multiplicative stats combine as a product, *_add stats as a sum; a neutral value removes it.
## move_speed -> net_speed_mult, sprint/jump -> net_move_mods (replicated for owner prediction).
func set_stat_modifier(source: Variant, stat: Variant, value: float, duration: float = 0.0) -> void:
	if not _is_server() or not is_finite(value):
		return
	var st: StringName = StringName(str(stat))
	var src: String = str(source)
	if st == &"" or src == "":
		return
	var additive: bool = ADDITIVE_STATS.has(st)
	var per_src: Dictionary = _stat_mods.get(st, {})
	var neutral: bool = (additive and absf(value) < 1e-6) or (not additive and absf(value - 1.0) < 1e-6)
	if neutral:
		per_src.erase(src)
	else:
		per_src[src] = [value, duration if is_finite(duration) else 0.0]
	if per_src.is_empty():
		_stat_mods.erase(st)
	else:
		_stat_mods[st] = per_src
	if st == &"max_hp_add":
		_apply_max_hp_add()


func clear_stat_modifiers(source: Variant) -> void:
	if not _is_server():
		return
	var src: String = str(source)
	for st: Variant in _stat_mods.keys():
		var per_src: Dictionary = _stat_mods[st]
		per_src.erase(src)
		if per_src.is_empty():
			_stat_mods.erase(st)
	_apply_max_hp_add()


## Combined modifier for a stat (1.0 neutral; *_add stats: sum, 0.0 neutral). Host-side truth;
## falls back to the PerkService meta "perk_mods" only when no modifier was pushed for the stat.
func get_stat_mult(stat: Variant) -> float:
	var st: StringName = StringName(str(stat))
	var additive: bool = ADDITIVE_STATS.has(st)
	if _stat_mods.has(st):
		var per_src: Dictionary = _stat_mods[st]
		var acc: float = 0.0 if additive else 1.0
		for src: Variant in per_src:
			var v: float = float((per_src[src] as Array)[0])
			acc = acc + v if additive else acc * v
		return acc if is_finite(acc) else (0.0 if additive else 1.0)
	if has_meta(&"perk_mods"):
		var mods: Variant = get_meta(&"perk_mods")
		if mods is Dictionary and (mods as Dictionary).has(String(st)):
			var fv: float = float((mods as Dictionary)[String(st)])
			if is_finite(fv):
				return fv
	return 0.0 if additive else 1.0


func _tick_stat_mods(delta: float) -> void:
	if _stat_mods.is_empty():
		return
	var hp_changed: bool = false
	for st: Variant in _stat_mods.keys():
		var per_src: Dictionary = _stat_mods[st]
		for src: Variant in per_src.keys():
			var e: Array = per_src[src]
			if float(e[1]) <= 0.0:
				continue
			e[1] = float(e[1]) - delta
			if float(e[1]) <= 0.0:
				per_src.erase(src)
				if st == &"max_hp_add":
					hp_changed = true
		if per_src.is_empty():
			_stat_mods.erase(st)
	if hp_changed:
		_apply_max_hp_add()


func _apply_max_hp_add() -> void:
	var want: float = 0.0
	if _stat_mods.has(&"max_hp_add"):
		want = get_stat_mult(&"max_hp_add")
	if not is_finite(want) or absf(want - _applied_max_hp_add) < 1e-4:
		return
	var diff: float = want - _applied_max_hp_add
	_applied_max_hp_add = want
	max_hp = maxf(1.0, max_hp + diff)
	if diff > 0.0 and life_state == Life.ALIVE:
		hp = minf(max_hp, hp + diff)
	else:
		hp = minf(hp, max_hp)


func _revive_time_mult_of(p: Node) -> float:
	if p == null or not is_instance_valid(p) or not p.has_method(&"get_stat_mult"):
		return 1.0
	var m: float = float(p.call(&"get_stat_mult", &"revive_time"))
	return clampf(m, 0.2, 3.0) if is_finite(m) else 1.0


## Incoming damage multiplier: graded (enemy debuff) x 1/armor (perk armor >1 is better).
func _incoming_damage_mult() -> float:
	var m: float = _graded_mult if _graded_left > 0.0 else 1.0
	var armor: float = get_stat_mult(&"armor")
	if is_finite(armor) and armor > 0.01:
		m /= clampf(armor, 0.25, 4.0)
	return m


## Host: temporary extra shield (Chicken Armor: +75, hold 30 s, then decays 1/s).
func add_overshield(amount: float, hold_sec: float = 0.0, decay_per_sec: float = 0.0) -> void:
	if not _is_server() or not is_finite(amount) or amount <= 0.0 or life_state == Life.DEAD:
		return
	_overshield_left += amount
	max_shield += amount
	shield = minf(max_shield, shield + amount)
	_overshield_hold = maxf(_overshield_hold, hold_sec if is_finite(hold_sec) else 0.0)
	_overshield_decay = maxf(_overshield_decay, decay_per_sec if is_finite(decay_per_sec) else 0.0)


func _tick_overshield(delta: float) -> void:
	if _overshield_left <= 0.0:
		return
	if _overshield_hold > 0.0:
		_overshield_hold = maxf(0.0, _overshield_hold - delta)
		return
	if _overshield_decay <= 0.0:
		return
	_consume_overshield(minf(_overshield_left, _overshield_decay * delta))


func get_overshield() -> float:
	return _overshield_left


## Host: `amount` of the overshield was used up (damage soak / decay) -> shrink the capacity too.
func _consume_overshield(amount: float) -> void:
	if not is_finite(amount) or amount <= 0.0 or _overshield_left <= 0.0:
		return
	var used: float = minf(_overshield_left, amount)
	_overshield_left -= used
	max_shield = maxf(0.0, max_shield - used)
	shield = minf(shield, max_shield)
	if _overshield_left <= 1e-4:
		_overshield_left = 0.0
		_overshield_hold = 0.0
		_overshield_decay = 0.0


## Host: drop whatever overshield is left (death / respawn).
func _clear_overshield() -> void:
	if _overshield_left > 0.0:
		max_shield = maxf(0.0, max_shield - _overshield_left)
		shield = minf(shield, max_shield)
	_overshield_left = 0.0
	_overshield_hold = 0.0
	_overshield_decay = 0.0


# ==============================================================================
# Queries
# ==============================================================================

## True when THIS peer controls this player (offline: always the single player).
func is_local() -> bool:
	return peer_id == _my_peer_id()


func is_alive() -> bool:
	return life_state == Life.ALIVE


func is_downed() -> bool:
	return life_state == Life.DOWNED


func is_dead() -> bool:
	return life_state == Life.DEAD


func get_life_state() -> int:
	return life_state


func get_peer_id() -> int:
	return peer_id


func is_reviving() -> bool:
	return reviving_peer != 0 and life_state == Life.ALIVE


func is_invulnerable() -> bool:
	return invuln_left > 0.0


func get_outgoing_damage_mult() -> float:
	var m: float = clampf(get_stat_mult(&"dmg"), 0.1, 5.0)
	return (DOWNED_DAMAGE_MULT if life_state == Life.DOWNED else 1.0) * m


## Weapons usable at all (secondary while DOWNED; nothing while DEAD / reviving / carrying / driving).
func can_use_weapons() -> bool:
	if life_state == Life.DEAD or _is_seated_driver() or is_carrying_prop():
		return false
	if is_reviving():
		return false
	return true


## Primary/heavy usable (false while DOWNED — secondary only).
func can_use_primary() -> bool:
	return can_use_weapons() and life_state == Life.ALIVE


func get_aim_origin() -> Vector3:
	if _fp_camera != null and _fp_camera.has_method(&"get_aim_origin"):
		return _fp_camera.call(&"get_aim_origin")
	return global_position + Vector3.UP * get_head_height()


func get_aim_direction() -> Vector3:
	if _fp_camera != null and _fp_camera.has_method(&"get_aim_direction"):
		return _fp_camera.call(&"get_aim_direction")
	return -global_transform.basis.z


func get_input_node() -> Node:
	return _input


func get_avatar() -> Node3D:
	return _avatar


func set_input_enabled(enabled: bool) -> void:
	if _input != null:
		_input.set(&"input_enabled", enabled)


func get_weapon_rig() -> Node3D:
	return _weapon_rig


func get_cyberdeck() -> Node3D:
	return _cyberdeck


func get_fp_camera() -> Camera3D:
	return _fp_camera


func is_in_vehicle() -> bool:
	return _in_vehicle_seat and is_instance_valid(_active_vehicle)


func get_active_vehicle() -> Node3D:
	if not _in_vehicle_seat or not is_instance_valid(_active_vehicle):
		return null
	return _active_vehicle


func is_sliding() -> bool:
	return _is_sliding


func is_crouching() -> bool:
	return _is_crouching


func is_sprinting() -> bool:
	return _is_sprinting


func is_mantling() -> bool:
	return _is_mantling


func get_head_height() -> float:
	if _head_pivot != null:
		return _head_pivot.position.y
	if life_state == Life.DOWNED:
		return HEAD_HEIGHT_DOWNED
	return HEAD_HEIGHT_CROUCH if (_is_crouching or _is_sliding) else HEAD_HEIGHT_STANDING


func get_emp_remaining() -> float:
	return _emp_timer


func get_cryo_stacks() -> float:
	return _cryo_stacks


func get_carried_prop() -> RigidBody3D:
	if (
		_is_carrying_prop
		and is_instance_valid(_carried_prop)
		and _carried_prop != null
		and _carried_prop.is_inside_tree()
	):
		return _carried_prop
	return null


func is_carrying_prop() -> bool:
	return get_carried_prop() != null


func is_faraday_shielded() -> bool:
	if not has_meta(&"faraday_shielded"):
		return false
	return bool(get_meta(&"faraday_shielded"))


# ==============================================================================
# Test / bot helpers
# ==============================================================================

## Drive movement from code (routes through the Input node so host + prediction see it).
func set_move_input_override(
	move_vec: Vector2,
	sprint_on: bool = false,
	crouch_on: bool = false,
	jump_once: bool = false,
	lean_val: float = 0.0
) -> void:
	if _input == null:
		return
	var held: int = int(_input.get(&"buttons")) & BTN_INTERACT
	if sprint_on:
		held |= BTN_SPRINT
	if crouch_on:
		held |= BTN_CROUCH
		if not _move_override_on or (int(_input.get(&"buttons")) & BTN_CROUCH) == 0:
			_input.call(&"debug_press", BTN_CROUCH)
	if jump_once:
		held |= BTN_JUMP
		_input.call(&"debug_press", BTN_JUMP)
	_input.call(&"debug_set", move_vec, held, lean_val)
	_move_override_on = true


func clear_move_input_override() -> void:
	_move_override_on = false
	if _input != null and _input.has_method(&"debug_clear"):
		_input.call(&"debug_clear")


## Advances life rules for ALL players by `seconds` in 0.05 s steps without moving anyone
## (host only). Used by headless tests to skip bleed-out / revive timers.
func debug_advance_life(seconds: float) -> void:
	if not _is_server() or not is_finite(seconds) or seconds <= 0.0:
		return
	var remaining: float = seconds
	while remaining > 1e-6:
		var dt: float = minf(0.05, remaining)
		remaining -= dt
		var players: Array[Node] = _all_players()
		for p: Node in players:
			if p.has_method(&"_server_revive_scan"):
				p.call(&"_server_revive_scan")
		for p: Node in players:
			if p.has_method(&"_server_life_tick"):
				p.call(&"_server_life_tick", dt)
		_check_squad_wipe()
