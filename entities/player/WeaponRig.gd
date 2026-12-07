class_name WeaponRig
extends Node3D
## BOILER DOWN weapon rig (owner: Weapons worker B). Data-driven, host-authoritative.
## Contract: entities/weapons/WEAPONS_CONTRACT.md §3. API doc: docs/pve/requests/weapons_to_all_weaponrig_api.md
##
## Flow: local owner reads input -> behavior.predict (cosmetic) + generic recoil/flash -> request_fire (rpc to host,
## or direct on host). Host validates (sender, usable, rate bucket, origin/dir, reload, can_fire, ammo), calls
## behavior.server_fire(ctx, ...), spends authoritative ammo, broadcasts fire_fx to every peer (behavior.play_fx) and
## syncs the entry back to the owner with an ack so client predictions reconcile.

signal fire_rejected(slot: StringName, reason: String)
signal host_fired(slot: StringName, weapon_id: StringName, fx: Dictionary)

const WeaponDB := preload("res://data/weapons/weapon_db.gd")
const LoadoutScript := preload("res://entities/weapons/Loadout.gd")
const Reg := preload("res://entities/weapons/behaviors/BehaviorRegistry.gd")
const Ctx := preload("res://entities/weapons/WeaponContext.gd")
const VMF_PATH := "res://entities/weapons/viewmodels/ViewmodelFactory.gd"
const KIT_PATH := "res://entities/weapons/viewmodels/ViewmodelKit.gd"
const FX_PATH := "res://entities/weapons/fx/WeaponFX.gd"

const SLOTS: Array[StringName] = [&"primary", &"secondary", &"heavy", &"melee", &"gadget1", &"gadget2"]
const GUN_SLOTS: Array[StringName] = [&"primary", &"secondary", &"heavy"]
const QUICK_SLOTS: Array[StringName] = [&"melee", &"gadget1", &"gadget2"]
const CYCLE_SLOTS: Array[StringName] = [&"primary", &"secondary", &"heavy", &"melee"]
const FLASH_KINDS: Array[StringName] = [&"hitscan", &"projectile", &"pellets", &"rail", &"cone", &"lob"]
const RECOIL_KINDS: Array[StringName] = [&"hitscan", &"projectile", &"pellets", &"rail", &"cone", &"lob", &"beam", &"stream"]
const INPUT_BUFFER_SEC := 0.14
const ADS_SPEED := 14.0
const RAISE_SEC := 0.28
const ORIGIN_TOLERANCE_M := 3.0
const EARLY_RELOAD_FINISH_SEC := 0.3
const VIEWMODEL_LAYER := 1 << 19
const SOLO_DRONE_CHECK_SEC := 1.0
const PERIODIC_SYNC_SEC := 1.5

@export var viewmodel_scale: float = 1.0
@export var combat_enabled: bool = true

var owner_player: Node3D = null
var camera: Node3D = null
var cyberdeck: Node3D = null
var loadout = null                       # Loadout.gd instance (host: authoritative, owner client: predicted mirror)
var active_slot: StringName = &"primary"
var last_reject_reason: String = ""
var solo_drone_enabled: bool = true
var controls_enabled: bool = true

# --- identity / net
var _local_override: int = -1            # -1 auto, 0 forced remote, 1 forced local
var _downed: bool = false
var _seq: int = 0
var _sw_seq: int = 0
var _pending: Array = []                 # client predictions [{seq, slot, ammo}]
var _last_ack: int = 0                   # host: last seq processed for this owner
var _synced: bool = false                # owner client got a full loadout from host
var _sync_req_t: float = -100.0
var _sync_req_count: int = 0
var _remote_id: StringName = &""
var _remote_tier: int = 0
var _fx_stats_cache: Dictionary = {}

# --- local trigger / fire state
var _trigger_code: bool = false          # programmatic trigger (tests / AI)
var _alt_code: bool = false
var _prev_trigger: bool = false
var _prev_alt: bool = false
var _next_fire: Dictionary = {}          # slot -> time
var _buffer_until: float = -1.0
var _buffer_params: Dictionary = {}
var _auto_next: float = 0.0
var _hold_active: bool = false
var _hold_accum: float = 0.0
var _hold_sec: float = 0.0
var _charging: bool = false
var _charge_t: float = 0.0
var _charge_slot: StringName = &""
var _last_fire_t: float = -100.0
var _shot_count: int = 0   # one increment per shot (viewmodel counts shots / fire_t pulses)
var _last_alt_t: float = -100.0
var _last_flash_t: float = -100.0

# --- reload
var _rl: Dictionary = {}                 # local view {slot, total, remaining, single, per, round_t, loaded, need}
var _hrl: Dictionary = {}                # host authoritative reload

# --- host
var _buckets: Dictionary = {}
var _solo_t: float = 0.0
var _solo_entry: Dictionary = {}
var _periodic_t: float = 0.0
var _sent_state_hash: Dictionary = {}   # slot -> hash of the last state pushed to the remote owner
var _cd_max: Dictionary = {}
var _last_written_id: StringName = &"__none__"

# --- presentation
var _viewmodel_visible: bool = true
var _aiming: bool = false
var _aim_code: bool = false
var _ads_blend: float = 0.0
var _sprint_blend: float = 0.0
var _loco_speed: float = 0.0
var _loco_grounded: bool = true
var _loco_sliding: bool = false
var _bob_phase: float = 0.0
var _sway: Vector2 = Vector2.ZERO
var _recoil_z: float = 0.0
var _recoil_pitch: float = 0.0
var _raise_t: float = 0.0
var _equip_time: float = 0.0
var _scale_pivot: Node3D = null
var _pose_pivot: Node3D = null
var _models: Dictionary = {}             # "id|tier" -> Node3D
var _model: Node3D = null
var _model_key: String = ""
var _model_id: StringName = &""
var _poses: Dictionary = {}
var _flash_light: OmniLight3D = null
var _flash_mesh: MeshInstance3D = null
var _flash_mat: StandardMaterial3D = null
var _flash_until: float = -1.0
var _crosshair_frame: int = -1
var _crosshair_info: Dictionary = {}
var _last_ammo_emit: Array = []

static var _vmf_script: Script = null
static var _vmf_checked: bool = false
static var _fx_script: Script = null
static var _fx_checked: bool = false


# ============================================================================ lifecycle
func _ready() -> void:
	_maybe_spawn_lan_probe()
	if owner_player == null:
		var p: Node = get_parent()
		while p != null:
			if p.is_in_group(&"player") or p is CharacterBody3D:
				owner_player = p as Node3D
				break
			p = p.get_parent()
	if owner_player != null and camera != null:
		_post_setup()


func setup(p_owner: Node3D, cam: Node3D = null, p_cyberdeck: Node3D = null) -> void:
	owner_player = p_owner
	camera = cam
	cyberdeck = p_cyberdeck
	_post_setup()


func _post_setup() -> void:
	if loadout == null:
		_init_loadout()
	_on_active_changed(false)
	if _is_local_owner():
		_ensure_viewmodel()


# ---- weapons LAN probe hook (inert unless the user arg --weapons_lan_probe is passed; Weapons-team verification)
const LAN_PROBE_PATH := "res://tests/pve/weapons/lan_probe.gd"
static var _lan_probe_spawned: bool = false


func _maybe_spawn_lan_probe() -> void:
	if _lan_probe_spawned or not OS.get_cmdline_user_args().has("--weapons_lan_probe"):
		return
	if not is_inside_tree() or not ResourceLoader.exists(LAN_PROBE_PATH):
		return
	_lan_probe_spawned = true
	var root := get_tree().root
	if root.get_node_or_null(^"WeaponsLanProbe") != null:
		return
	var scr: Variant = load(LAN_PROBE_PATH)
	if scr is GDScript:
		var n: Node = (scr as GDScript).new()
		n.name = "WeaponsLanProbe"
		root.add_child.call_deferred(n)


## Optional aim-direction override (bots / LAN probe): when non-zero, _aim() fires along it from the normal origin.
var aim_dir_override: Vector3 = Vector3.ZERO


func _init_loadout() -> void:
	var lo = null
	var net: Node = _get_autoload("Net")
	var peer := get_owner_peer_id()
	if net != null and "players" in net:
		var players: Variant = net.get("players")
		if players is Dictionary and (players as Dictionary).has(peer):
			var pd: Variant = (players as Dictionary)[peer]
			if pd is Dictionary and (pd as Dictionary).get("loadout", null) is Dictionary:
				var ld: Dictionary = (pd as Dictionary)["loadout"]
				if not ld.is_empty():
					# Host never trusts a client-chosen lobby loadout (P0-3, A's allowlist sanitizer).
					if _is_server():
						lo = LoadoutScript.sanitize_lobby(ld)
					else:
						lo = LoadoutScript.from_dict(ld)
	if lo == null:
		lo = LoadoutScript.starter()
	loadout = lo
	_wire_loadout(loadout)
	if not loadout.has_slot(active_slot):
		active_slot = _first_slot()


## Hook the Loadout's effective-mag multiplier to this rig's mag_size perk (A's Loadout API, guarded), so
## fill/clamp/refill/from_net use the same perked mag as _stats(). refresh=true tops full mags up now.
func _wire_loadout(lo, refresh: bool = true) -> void:
	if lo == null or not (lo is Object):
		return
	if "mag_mult_source" in lo:
		lo.set(&"mag_mult_source", perk_mult.bind(&"mag_size"))
	if refresh and (lo as Object).has_method(&"refresh_mag_mult"):
		lo.call(&"refresh_mag_mult")


func _refresh_mag_mult() -> void:
	if loadout != null and (loadout as Object).has_method(&"refresh_mag_mult"):
		loadout.call(&"refresh_mag_mult")


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	var now := _now()
	var server := _is_server()
	var local := _is_local_owner()
	if loadout != null and (server or local):
		_refresh_mag_mult()   # no-op unless the mag_size perk changed
		_tick_entries(delta, now)
	if server:
		_host_reload_tick(delta)
		_solo_drone_tick(delta)
		_periodic_sync_tick(delta)
		_state_sync_tick()
		_write_owner_props()
	if local:
		if not server:
			_client_reload_tick(delta)
			_client_request_sync(now)
		_process_input(delta, now)
		_emit_ammo_if_changed()


func _process(delta: float) -> void:
	if not _is_local_owner():
		return
	_update_presentation(delta)


# ============================================================================ identity helpers
func get_owner_peer_id() -> int:
	if owner_player != null and is_instance_valid(owner_player):
		if "peer_id" in owner_player:
			var pid := int(owner_player.get("peer_id"))
			if pid > 0:
				return pid
		var n := String(owner_player.name)
		if n.is_valid_int() and n.to_int() > 0:
			return n.to_int()
	return 1


func _mp_ok() -> bool:
	return is_inside_tree() and multiplayer != null and multiplayer.has_multiplayer_peer()


func _my_id() -> int:
	if _mp_ok():
		return multiplayer.get_unique_id()
	return 1


func _is_server() -> bool:
	if _mp_ok():
		return multiplayer.is_server()
	return true


func _net_ok() -> bool:
	if not _mp_ok():
		return false
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _has_remote_peers() -> bool:
	return _net_ok() and multiplayer.get_peers().size() > 0


func _peer_connected(pid: int) -> bool:
	return _net_ok() and multiplayer.get_peers().has(pid)


func _is_local_owner() -> bool:
	if _local_override >= 0:
		return _local_override == 1
	if owner_player == null or not is_instance_valid(owner_player):
		return false
	var n := String(owner_player.name)
	if not ("peer_id" in owner_player) and not n.is_valid_int():
		return true
	if owner_player.has_method(&"is_local"):
		return bool(owner_player.call(&"is_local"))
	return get_owner_peer_id() == _my_id()


func set_local_controlled(local: bool) -> void:
	_local_override = 1 if local else 0
	if local:
		_ensure_viewmodel()
		_on_active_changed(false)
	elif _scale_pivot != null:
		_scale_pivot.visible = false


func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _get_autoload(n: String) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(NodePath("/root/" + n))


static func _vmf() -> Script:
	if not _vmf_checked:
		_vmf_checked = true
		if ResourceLoader.exists(VMF_PATH):
			var s: Resource = load(VMF_PATH)
			if s is Script:
				_vmf_script = s as Script
	return _vmf_script


static func _wfx() -> Script:
	if not _fx_checked:
		_fx_checked = true
		if ResourceLoader.exists(FX_PATH):
			var s: Resource = load(FX_PATH)
			if s is Script:
				_fx_script = s as Script
	return _fx_script


# ============================================================================ loadout helpers
func _first_slot() -> StringName:
	if loadout == null:
		return &"primary"
	for s in CYCLE_SLOTS:
		if loadout.has_slot(s):
			return s
	for s2 in SLOTS:
		if loadout.has_slot(s2):
			return s2
	return &"primary"


func _stats(slot: StringName) -> Dictionary:
	if loadout == null or not loadout.has_slot(slot):
		return {}
	var base: Dictionary = loadout.stats(slot)
	var mm := perk_mult(&"mag_size")
	var sm := perk_mult(&"spread")
	if mm == 1.0 and sm == 1.0:
		return base
	var c: Variant = _perk_stats_cache.get(slot, null)
	if c is Array and is_same((c as Array)[0], base) and (c as Array)[1] == mm and (c as Array)[2] == sm:
		return (c as Array)[3]
	var d := base.duplicate()   # shallow: only top-level mag / spread_deg change
	if slot != &"gadget1" and slot != &"gadget2" and int(base.get("mag", 0)) > 0:
		d["mag"] = maxi(1, roundi(float(base.get("mag", 0)) * mm))
	d["spread_deg"] = float(base.get("spread_deg", 0.0)) * sm
	d["perk_mag_mult"] = mm
	d["perk_spread_mult"] = sm
	_perk_stats_cache[slot] = [base, mm, sm, d]
	return d


# ============================================================================ perk stat multipliers
# reststops_to_weapons_shop_api #5. Source order: owner.get_stat_mult(stat) (PlayerController: host truth, falls
# back to meta perk_mods itself) -> PerkService.get_stat_mult(peer, stat) -> owner meta "perk_mods". Default 1.0;
# non-finite / <= 0 -> 1.0; clamped 0.1..5. Semantics: dmg, fire_rate, reload (SPEED), gadget_recharge (speed),
# mag_size: higher = better. spread: a multiplier ON spread_deg (< 1 = tighter), same convention as mod spread_mult.
const PERK_STATS: Array[StringName] = [&"dmg", &"reload", &"fire_rate", &"gadget_recharge", &"mag_size", &"spread"]
var _perk_cache: Dictionary = {}
var _perk_cache_frame: int = -1
var _perk_stats_cache: Dictionary = {}


## Drop the per-frame perk cache (tests / PerkService pushes); values are otherwise re-read once per frame.
func refresh_perks() -> void:
	_perk_cache.clear()
	_perk_cache_frame = -1
	_refresh_mag_mult()


func perk_mult(stat) -> float:
	var st := StringName(str(stat))
	var f := Engine.get_process_frames()
	if f != _perk_cache_frame:
		_perk_cache.clear()
		_perk_cache_frame = f
	if _perk_cache.has(st):
		return float(_perk_cache[st])
	var v := _perk_mult_raw(st)
	_perk_cache[st] = v
	return v


func get_perk_mults() -> Dictionary:
	var out := {}
	for s in PERK_STATS:
		out[String(s)] = perk_mult(s)
	return out


func _perk_mult_raw(st: StringName) -> float:
	var v := 1.0
	var p: Node = owner_player
	var has_p := p != null and is_instance_valid(p)
	if has_p and p.has_method(&"get_stat_mult"):
		v = _num(p.call(&"get_stat_mult", st), 1.0)
	else:
		var ps := _perk_service()
		if ps != null and ps.has_method(&"get_stat_mult"):
			v = _num(ps.call(&"get_stat_mult", get_owner_peer_id(), st), 1.0)
		elif has_p and p.has_meta(&"perk_mods"):
			var m: Variant = p.get_meta(&"perk_mods")
			if m is Dictionary:
				v = _num((m as Dictionary).get(String(st), (m as Dictionary).get(st, 1.0)), 1.0)
	if not is_finite(v) or v <= 0.0:
		return 1.0
	return clampf(v, 0.1, 5.0)


static func _num(x: Variant, dflt: float) -> float:
	if x is float or x is int:
		return float(x)
	return dflt


func _perk_service() -> Node:
	if not is_inside_tree():
		return null
	var cs := get_tree().current_scene
	if cs != null:
		var n := cs.get_node_or_null(^"Systems/RestStops/PerkService")
		if n != null:
			return n
	return get_node_or_null(^"/root/World/Systems/RestStops/PerkService")


## Display label for a weapon's fire mode (HUD): AUTO / SEMI / BURST / PUMP / CHARGE / BEAM / STREAM / HOLD /
## MELEE / THROW / DEPLOY. Raw def value stays in stats.fire_mode and get_ammo_state().fire_mode_raw.
static func fire_mode_label(stats: Dictionary) -> String:
	var fm := str(stats.get("fire_mode", ""))
	var k := str(stats.get("kind", ""))
	match fm:
		"auto", "full_auto":
			return "AUTO"
		"semi":
			return "SEMI"
		"burst":
			return "BURST"
		"pump":
			return "PUMP"
		"charge":
			return "CHARGE"
		"hold":
			return "BEAM" if k == "beam" else ("STREAM" if k == "stream" else "HOLD")
		"melee", "melee_charge":
			return "MELEE"
		"throw":
			return "THROW"
		"deploy":
			return "DEPLOY"
	return fm.to_upper()


## Shop helper: int -> SLOTS[i] (0 primary, 1 secondary, 2 heavy, 3 melee, 4 gadget1, 5 gadget2); slot names
## (also "gadget_1"/"gadget_2"); otherwise a weapon id held in the loadout. &"" if unresolvable.
func _resolve_slot(slot_or_id) -> StringName:
	if slot_or_id is int:
		var i := int(slot_or_id)
		return SLOTS[i] if i >= 0 and i < SLOTS.size() else &""
	var s := StringName(str(slot_or_id))
	if SLOTS.has(s):
		return s
	if s == &"gadget_1":
		return &"gadget1"
	if s == &"gadget_2":
		return &"gadget2"
	if loadout != null and loadout.has_method(&"slot_for_id"):
		return loadout.slot_for_id(s)
	return &""


func _entry(slot: StringName) -> Dictionary:
	if loadout == null:
		return {}
	return loadout.get_entry(slot)


func _params(stats: Dictionary) -> Dictionary:
	var p: Variant = stats.get("params", {})
	return p if p is Dictionary else {}


func _has_alt(stats: Dictionary) -> bool:
	for k in _params(stats).keys():
		if String(k).begins_with("alt_"):
			return true
	return false


func _fire_mode(stats: Dictionary) -> StringName:
	return StringName(str(stats.get("fire_mode", "semi")))


func _kind(stats: Dictionary) -> StringName:
	return StringName(str(stats.get("kind", "")))


func _interval(stats: Dictionary, alt: bool) -> float:
	return _interval_base(stats, alt) / perk_mult(&"fire_rate")


func _interval_base(stats: Dictionary, alt: bool) -> float:
	var p := _params(stats)
	if alt:
		return maxf(0.05, float(p.get("alt_cooldown", stats.get("fire_interval", 0.3))))
	if _fire_mode(stats) == &"hold":
		return 1.0 / maxf(1.0, float(p.get("tick_hz", 10.0)))
	var fi := float(stats.get("fire_interval", 0.0))
	if fi <= 0.0:
		var rpm := float(stats.get("rpm", 0.0))
		fi = 60.0 / rpm if rpm > 0.0 else 0.3
	return maxf(0.01, fi)


func _ammo_need(stats: Dictionary, alt: bool) -> float:
	if alt:
		return float(_params(stats).get("alt_cost", 1.0))
	return float(stats.get("ammo_per_shot", 1.0))


func _ammo_save_chance(stats: Dictionary) -> float:
	var c := float(stats.get("ammo_save_chance", 0.0))
	var me: Variant = stats.get("mod_effects", {})
	if me is Dictionary:
		c = maxf(c, float((me as Dictionary).get("ammo_save_chance", 0.0)))
	return clampf(c, 0.0, 0.95)


func _infinite_reserve(stats: Dictionary) -> bool:
	return bool(stats.get("infinite_reserve", false))


func _entry_net(slot: StringName) -> Dictionary:
	var e := _entry(slot)
	if e.is_empty():
		return {}
	return {
		"mag": float(e.get("mag", 0.0)), "reserve": float(e.get("reserve", 0.0)),
		"energy": float(e.get("energy", 0.0)), "charges": float(e.get("charges", 0.0)),
		"cooldown": float(e.get("cooldown", 0.0)), "state": _plain(e.get("state", {})),
	}


## Deep-copy into RPC-safe plain data (Nodes -> path strings, other Objects dropped).
func _plain(v: Variant) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var out := {}
			for k in (v as Dictionary).keys():
				var pv: Variant = _plain((v as Dictionary)[k])
				if pv != null or (v as Dictionary)[k] == null:
					out[k] = pv
			return out
		TYPE_ARRAY:
			var arr: Array = []
			for x in (v as Array):
				arr.append(_plain(x))
			return arr
		TYPE_OBJECT:
			if v is Node and is_instance_valid(v) and (v as Node).is_inside_tree():
				return str((v as Node).get_path())
			return null
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return null
	return v


# ============================================================================ usability
## local=true: the LOCAL input/UI gate (combat_enabled) applies too. The host's authoritative checks pass
## local=false: combat_enabled is the HOST player's UI state (PlayerController forces it false on remote
## copies), never the shooter's, so host-side request_fire must not gate on it (combat_to_weapons_rig_hooks).
func _slot_block_reason(slot: StringName, local: bool = true) -> String:
	if local and not combat_enabled:
		return "combat_disabled"
	if owner_player == null or not is_instance_valid(owner_player):
		return "no_owner"
	if loadout == null or not loadout.has_slot(slot):
		return "no_slot"
	if owner_player.has_method(&"is_in_vehicle") and bool(owner_player.call(&"is_in_vehicle")):
		return "vehicle"
	if owner_player.has_method(&"can_use_weapons") and not bool(owner_player.call(&"can_use_weapons")):
		return "cannot_use"
	var downed := _downed
	if owner_player.has_method(&"is_downed"):
		downed = downed or bool(owner_player.call(&"is_downed"))
	if owner_player.has_method(&"can_use_primary") and not bool(owner_player.call(&"can_use_primary")):
		downed = true
	if downed and slot != &"secondary":
		return "downed"
	return ""


# ============================================================================ local input
func _action(name_s: StringName) -> bool:
	return InputMap.has_action(name_s) and Input.is_action_pressed(name_s)


func _action_just(name_s: StringName) -> bool:
	return InputMap.has_action(name_s) and Input.is_action_just_pressed(name_s)


func _input_allowed() -> bool:
	if not controls_enabled or not combat_enabled:
		return false
	if camera != null and camera.has_method(&"is_mouse_captured") and not bool(camera.call(&"is_mouse_captured")):
		return false
	if camera != null and camera.has_method(&"is_recapture_click_guarded") and bool(camera.call(&"is_recapture_click_guarded")):
		return false
	if _modal_open():
		return false
	return true


## True while a modal UI (group "modal_ui") or the Settings menu owns input. The menu opens without pausing the tree
## (LAN co-op), so every polled-input path in the rig is gated on this (settings_to_all_modal_input_gating.md).
func _modal_open() -> bool:
	if not is_inside_tree():
		return false
	if not get_tree().get_nodes_in_group(&"modal_ui").is_empty():
		return true
	var s: Node = _get_autoload("Settings")
	if s != null and s.has_method(&"is_menu_open") and bool(s.call(&"is_menu_open")):
		return true
	return false


## ADS held state: the owning Player's Input child (honours controls/toggle_ads and the menu block); falls back to the
## raw fire_secondary action when there is no PlayerInput (combat_to_weapons_toggle_ads.md).
func _ads_input_held() -> bool:
	if owner_player != null and is_instance_valid(owner_player):
		var inp: Node = owner_player.get_node_or_null(^"Input")
		if inp != null and inp.has_method(&"is_ads_requested"):
			return bool(inp.call(&"is_ads_requested"))
	return _action(&"fire_secondary")


func _process_input(delta: float, now: float) -> void:
	var allowed := _input_allowed()
	var trig := _trigger_code or (allowed and _action(&"fire_primary"))
	var sec := _alt_code or (allowed and _action(&"fire_secondary"))
	if allowed:
		_read_slot_keys()
	if not combat_enabled or loadout == null:
		_prev_trigger = trig
		_prev_alt = sec
		_aiming = false
		_cancel_charge()
		return
	var stats := _stats(active_slot)
	var has_alt := _has_alt(stats)
	# secondary: alt-fire or ADS
	if has_alt:
		_aiming = _aim_code
		if sec and not _prev_alt:
			_try_fire(active_slot, {}, true)
	else:
		_aiming = ((allowed and _ads_input_held()) or _aim_code) and GUN_SLOTS.has(active_slot) and _rl.is_empty() and _slot_block_reason(active_slot) == ""
	_update_trigger(stats, trig, delta, now)
	_prev_trigger = trig
	_prev_alt = sec


func _read_slot_keys() -> void:
	for i in 6:
		var a := StringName("weapon_%d" % (i + 1))
		if _action_just(a) and loadout != null and loadout.has_slot(SLOTS[i]):
			switch_slot(SLOTS[i])
	if _action_just(&"weapon_next"):
		cycle_weapon(1)
	if _action_just(&"weapon_prev"):
		cycle_weapon(-1)
	if _action_just(&"reload"):
		reload()
	if _action_just(gadget_action_name(1)):
		throw_grenade()
	if _action_just(gadget_action_name(2)):
		toggle_grenade_type()
	if _action_just(&"melee"):
		_try_fire(&"melee", {"slam": false, "hold_sec": 0.0, "charge": 0.0, "quick": true}, false)


## Input action used for gadget N (1/2). Settings' gadget_1/gadget_2 REPLACE the legacy throw_grenade/toggle_grenade
## actions when present (they share keys G/X; reading both would fire twice per press).
func gadget_action_name(n: int) -> StringName:
	var a := StringName("gadget_%d" % n)
	if InputMap.has_action(a):
		return a
	return &"throw_grenade" if n == 1 else &"toggle_grenade"


func _update_trigger(stats: Dictionary, trig: bool, delta: float, now: float) -> void:
	if stats.is_empty():
		return
	var mode := _fire_mode(stats)
	var pressed := trig and not _prev_trigger
	var released := _prev_trigger and not trig
	match mode:
		&"auto":
			if trig:
				var iv := _interval(stats, false)
				if _auto_next < now - iv:
					_auto_next = now
				if now >= _auto_next:
					if _try_fire(active_slot, {}, false, true):
						_auto_next += iv
		&"hold":
			if trig:
				var tick := _interval(stats, false)
				_hold_sec += delta
				if not _hold_active:
					_hold_active = true
					_hold_accum = 0.0
					_note_trigger_down(active_slot)
					_try_fire(active_slot, {"hold_sec": _hold_sec}, false)
				else:
					_hold_accum += delta
					var n := 0
					while _hold_accum >= tick and n < 3:
						_hold_accum -= tick
						n += 1
						if not _try_fire(active_slot, {"hold_sec": _hold_sec}, false, true):
							break
					if n >= 3:
						_hold_accum = minf(_hold_accum, tick)
			else:
				_hold_active = false
				_hold_sec = 0.0
				_hold_accum = 0.0
		&"charge", &"melee_charge":
			if pressed:
				_begin_charge(stats)
			if _charging:
				_charge_t += delta
				if _charge_slot != active_slot:
					_cancel_charge()
			if released and _charging:
				var p := _charge_release_params(stats)
				_cancel_charge()
				if not _try_fire(active_slot, p, false):
					_buffer_until = now + INPUT_BUFFER_SEC
					_buffer_params = p
		_:
			if pressed:
				_buffer_until = now + INPUT_BUFFER_SEC
				_buffer_params = {}
	if _buffer_until >= now and now >= float(_next_fire.get(active_slot, 0.0)):
		var bp := _buffer_params
		_buffer_until = -1.0
		_buffer_params = {}
		_try_fire(active_slot, bp, false)


func _begin_charge(stats: Dictionary) -> void:
	if _slot_block_reason(active_slot) != "":
		return
	if not _rl.is_empty() and not bool(_rl.get("single", false)):
		return
	var e := _entry(active_slot)
	if float(stats.get("mag", 0)) > 0.0 and float(e.get("mag", 0.0)) + 1e-4 < _ammo_need(stats, false):
		_dry_fire(active_slot, stats)
		return
	_charging = true
	_charge_t = 0.0
	_charge_slot = active_slot
	_note_trigger_down(active_slot)
	if _fire_mode(stats) == &"charge":
		sfx_weapon(StringName(str(stats.get("id", ""))), &"charge")


func _charge_release_params(stats: Dictionary) -> Dictionary:
	var p := _params(stats)
	if _fire_mode(stats) == &"melee_charge":
		var slam_sec := maxf(0.05, float(p.get("slam_hold_sec", 0.7)))
		return {"slam": _charge_t >= slam_sec, "hold_sec": _charge_t, "charge": clampf(_charge_t / slam_sec, 0.0, 1.0)}
	var cs := maxf(0.01, float(stats.get("charge_sec", p.get("charge_sec", 0.5))))
	return {"charge": clampf(_charge_t / cs, 0.0, 1.0), "hold_sec": _charge_t}


func _cancel_charge() -> void:
	_charging = false
	_charge_t = 0.0
	_charge_slot = &""


# ============================================================================ local fire
func _try_fire(slot: StringName, params: Dictionary, alt: bool, ignore_cadence: bool = false) -> bool:
	if loadout == null or not loadout.has_slot(slot):
		return false
	if _slot_block_reason(slot) != "":
		return false
	var now := _now()
	var key := String(slot) + ("_alt" if alt else "")
	if not ignore_cadence and not bool(params.get("catch", false)) and now < float(_next_fire.get(key, 0.0)):
		return false
	return _local_fire(slot, params, alt)


func _dry_fire(slot: StringName, stats: Dictionary) -> void:
	sfx_weapon(StringName(str(stats.get("id", ""))), &"empty")
	_next_fire[String(slot)] = _now() + 0.25
	if slot == active_slot:
		reload()


func _local_fire(slot: StringName, params: Dictionary, alt: bool) -> bool:
	var stats := _stats(slot)
	var entry := _entry(slot)
	if stats.is_empty() or entry.is_empty():
		return false
	var beh: Script = Reg.for_stats(stats)
	if beh == null:
		return false
	if alt and not Reg.has_fn(beh, &"alt_fire"):
		return false
	var wid := StringName(str(entry.get("id", "")))
	if not _rl.is_empty() and StringName(str(_rl.get("slot", ""))) == slot:
		if bool(_rl.get("single", false)):
			_cancel_local_reload()
		else:
			return false
	var need := _ammo_need(stats, alt)
	if float(stats.get("mag", 0)) > 0.0 and float(entry.get("mag", 0.0)) + 1e-4 < need:
		_dry_fire(slot, stats)
		return false
	if not alt and Reg.has_fn(beh, &"can_fire") and not bool(Reg.call_static(beh, &"can_fire", [entry, stats], true)):
		return false
	var aim := _aim()
	var origin: Vector3 = aim[0]
	var dir: Vector3 = aim[1]
	var p := params.duplicate(true)
	p["mag_before"] = float(entry.get("mag", 0.0))
	if alt:
		p["alt"] = true
	_seq += 1
	var seq := _seq
	var server := _is_server()
	# P0-5: on host/solo predict() must not mutate the entry server_fire() is about to spend (double-spend / rejects).
	var pentry: Dictionary = entry.duplicate(true) if server else entry
	Reg.call_static(beh, &"predict_alt" if alt else &"predict", [self, stats, pentry, origin, dir, p])
	_generic_kick(stats, alt)
	if not server:
		if float(stats.get("mag", 0)) > 0.0:
			entry["mag"] = clampf(float(entry.get("mag", 0.0)) - need, 0.0, float(stats.get("mag", 0)))
		_pending.append({"seq": seq, "slot": slot, "ammo": need if float(stats.get("mag", 0)) > 0.0 else 0.0})
		if _pending.size() > 64:
			_pending.pop_front()
	var now := _now()
	_next_fire[String(slot) + ("_alt" if alt else "")] = now + _interval(stats, alt)
	_last_fire_t = now
	_shot_count += 1
	if alt:
		_last_alt_t = now
	if server:
		_host_fire(_my_id(), slot, origin, dir, seq, p, false)
	elif _net_ok():
		request_fire.rpc_id(1, String(slot), origin, dir, seq, p)
	var bus: Node = _get_autoload("EventBus")
	if bus != null and bus.has_signal(&"weapon_fired"):
		bus.emit_signal(&"weapon_fired", wid, get_muzzle_world_position(), int(entry.get("mag", 0.0)), int(entry.get("reserve", 0.0)))
	return true


func _generic_kick(stats: Dictionary, alt: bool) -> void:
	var kind := _kind(stats)
	var c: Color = Color(1.0, 0.75, 0.35)
	var cv: Variant = stats.get("color", null)
	if cv is Color:
		c = cv
	elif cv is String and String(cv) != "":
		c = Color.from_string(String(cv), c)
	var now := _now()
	if FLASH_KINDS.has(kind):
		flash_muzzle(c, 1.3 if alt else 1.0)
	elif kind == &"beam" and now - _last_flash_t > 0.1:
		flash_muzzle(c, 0.35)
	if RECOIL_KINDS.has(kind):
		var m := 1.4 if alt else 1.0
		if _fire_mode(stats) == &"hold":
			m = 0.25
		apply_recoil(stats, m)


func _aim() -> Array:
	var origin := global_position
	var dir := -global_basis.z
	if owner_player != null and is_instance_valid(owner_player) and owner_player.has_method(&"get_aim_origin"):
		origin = owner_player.call(&"get_aim_origin")
		if owner_player.has_method(&"get_aim_direction"):
			dir = owner_player.call(&"get_aim_direction")
	elif camera != null and is_instance_valid(camera):
		if camera.has_method(&"get_aim_origin"):
			origin = camera.call(&"get_aim_origin")
			dir = camera.call(&"get_aim_direction") if camera.has_method(&"get_aim_direction") else -camera.global_basis.z
		elif camera.is_inside_tree():
			origin = camera.global_position
			dir = -camera.global_basis.z
	if aim_dir_override.length_squared() > 1e-6 and aim_dir_override.is_finite():
		dir = aim_dir_override
	if not dir.is_finite() or dir.length_squared() < 1e-6:
		dir = Vector3.FORWARD
	return [origin, dir.normalized()]


# ============================================================================ host fire
@rpc("any_peer", "call_remote", "reliable")
func request_fire(slot, origin, dir, seq, params) -> void:
	if not _is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = _my_id()
	var p: Dictionary = params if params is Dictionary else {}
	if not (origin is Vector3) or not (dir is Vector3):
		_reject(StringName(str(slot)), "bad_args", sender, int(seq))
		return
	_host_fire(sender, StringName(str(slot)), origin, dir, int(seq), p, false)


## Test/AI entry point: run the host pipeline for this rig's owner. Returns fx (or {ok:false, reason}).
func server_fire_direct(slot, origin: Vector3, dir: Vector3, params: Dictionary = {}, ignore_rate: bool = true, alt: bool = false) -> Dictionary:
	var p := params.duplicate(true)
	if alt:
		p["alt"] = true
	return _host_fire(get_owner_peer_id(), StringName(str(slot)), origin, dir, 0, p, ignore_rate)


func _reject(slot: StringName, reason: String, sender: int, seq: int) -> Dictionary:
	last_reject_reason = reason
	fire_rejected.emit(slot, reason)
	if seq > _last_ack:
		_last_ack = seq
	_send_entry(slot)
	return {"ok": false, "reason": reason}


func _host_fire(sender: int, slot: StringName, origin: Vector3, dir: Vector3, seq: int, params: Dictionary, ignore_rate: bool) -> Dictionary:
	if not _is_server():
		return {"ok": false, "reason": "not_server"}
	var alt := bool(params.get("alt", false))
	# 1. sender
	if sender != get_owner_peer_id():
		last_reject_reason = "bad_sender"
		fire_rejected.emit(slot, "bad_sender")
		return {"ok": false, "reason": "bad_sender"}
	# 2. usable: shooter.can_use_weapons() / can_use_primary() (downed = secondary only). Never the host's own
	# combat_enabled (local=false).
	var block := _slot_block_reason(slot, false)
	if block != "":
		return _reject(slot, block, sender, seq)
	# 3. active or quick-use
	if slot != active_slot and not QUICK_SLOTS.has(slot):
		return _reject(slot, "not_active", sender, seq)
	# 4. origin / dir
	if not origin.is_finite() or not dir.is_finite():
		return _reject(slot, "non_finite", sender, seq)
	var dl := dir.length()
	if dl < 0.9 or dl > 1.1:
		return _reject(slot, "bad_dir", sender, seq)
	dir = dir / dl
	if origin.distance_to(_head_pos()) > ORIGIN_TOLERANCE_M:
		return _reject(slot, "bad_origin", sender, seq)
	var stats := _stats(slot)
	var entry := _entry(slot)
	var wid := StringName(str(entry.get("id", "")))
	# 5. rate bucket. The ONLY bypass is a boomerang catch while that boomerang is in flight (adversarial P0-1).
	var catch_ok := bool(params.get("catch", false)) and _kind(stats) == &"boomerang" and _boomerang_in_flight(entry)
	if not ignore_rate and not catch_ok:
		if not _bucket_take(slot, stats, alt):
			return _reject(slot, "rate", sender, seq)
	# 6. reload interplay
	if not _hrl.is_empty() and StringName(str(_hrl.get("slot", ""))) == slot:
		if bool(_hrl.get("single", false)):
			_hrl = {}
			if _is_local_owner():
				_rl = {}
		elif float(_hrl.get("remaining", 0.0)) <= EARLY_RELOAD_FINISH_SEC:
			_finish_reload_now(_hrl)
			_hrl = {}
			if _is_local_owner():
				_rl = {}
		else:
			return _reject(slot, "reloading", sender, seq)
	# 7. behavior / can_fire / ammo
	var beh: Script = Reg.for_stats(stats)
	if beh == null:
		return _reject(slot, "no_behavior", sender, seq)
	var fn := &"alt_fire" if alt else &"server_fire"
	if not Reg.has_fn(beh, fn):
		return _reject(slot, "no_" + String(fn), sender, seq)
	if not alt and Reg.has_fn(beh, &"can_fire") and not bool(Reg.call_static(beh, &"can_fire", [entry, stats], true)):
		return _reject(slot, "cannot_fire", sender, seq)
	var need := _ammo_need(stats, alt)
	var max_mag := float(stats.get("mag", 0))
	if max_mag > 0.0 and float(entry.get("mag", 0.0)) + 1e-4 < need:
		return _reject(slot, "no_ammo", sender, seq)
	# 8. sanitize params
	var p := _sanitize_params(params, slot, stats, sender)
	p["mag_before"] = float(entry.get("mag", 0.0))
	if alt:
		p["alt"] = true
	# 9. behavior
	var ctx = Ctx.make(self, owner_player, wid, stats, entry)
	var r: Variant = Reg.call_static(beh, fn, [ctx, stats, entry, origin, dir, p], {})
	var fx: Dictionary = r if r is Dictionary else {}
	if fx.is_empty() or not bool(fx.get("ok", true)):
		var why := str(fx.get("reason", fx.get("why", "behavior_rejected")))
		return _reject(slot, why, sender, seq)
	# 10. spend
	var amt := need
	if fx.has("ammo"):
		amt = float(fx["ammo"])
	if amt > 0.0 and randf() < _ammo_save_chance(stats):
		amt = 0.0
		fx["ammo_saved"] = true
	if max_mag > 0.0:
		entry["mag"] = clampf(float(entry.get("mag", 0.0)) - amt, 0.0, max_mag)
	# 11. broadcast
	if not fx.has("origin"):
		fx["origin"] = origin
	fx["slot"] = String(slot)
	fx["tier"] = int(entry.get("tier", 0))
	var mods: Array = []
	for m in entry.get("mods", []):
		mods.append(String(m))
	fx["mods"] = mods
	fx["alt"] = alt
	fx["ok"] = true
	var net_fx: Dictionary = _plain(fx)
	if seq > _last_ack:
		_last_ack = seq
	_apply_fire_fx(seq, get_owner_peer_id(), wid, net_fx)
	if _has_remote_peers():
		fire_fx.rpc(seq, get_owner_peer_id(), String(wid), net_fx)
	_send_entry(slot)
	host_fired.emit(slot, wid, fx)
	return fx


func _sanitize_params(params: Dictionary, slot: StringName = &"", stats: Dictionary = {}, sender: int = -1) -> Dictionary:
	var out := {}
	for k in params.keys():
		var v: Variant = params[k]
		match typeof(v):
			TYPE_BOOL, TYPE_INT, TYPE_STRING, TYPE_STRING_NAME:
				out[String(k)] = v
			TYPE_VECTOR3:
				if (v as Vector3).is_finite():
					out[String(k)] = v
			TYPE_FLOAT:
				if is_finite(float(v)):
					out[String(k)] = v
	# Never trust the client's host_* keys; they are written below.
	out.erase("host_hold_sec")
	out.erase("host_charge")
	if out.has("charge"):
		out["charge"] = clampf(float(out["charge"]), 0.0, 1.0)
	if out.has("hold_sec"):
		out["hold_sec"] = clampf(float(out["hold_sec"]), 0.0, 30.0)
	# P0-1: "catch" is only meaningful for the boomerang (rate bypass is decided in _host_fire).
	if out.has("catch") and _kind(stats) != &"boomerang":
		out.erase("catch")
	var mode := _fire_mode(stats)
	var pp := _params(stats)
	var slam_sec := maxf(0.05, float(pp.get("slam_hold_sec", 0.7)))
	var cs := maxf(0.01, float(stats.get("charge_sec", pp.get("charge_sec", 0.5))))
	if mode == &"melee_charge":
		cs = slam_sec
	var remote := sender != -1 and sender != _my_id()
	if remote:
		# P0-2: clamp hold/charge to what the HOST measured since the trigger-down notice (+ tolerance);
		# never trust client slam/charged flags.
		var lim := _host_hold_sec(slot) + HOLD_TOLERANCE_SEC
		if mode == &"charge" or mode == &"melee_charge" or mode == &"hold" or out.has("hold_sec"):
			out["hold_sec"] = minf(float(out.get("hold_sec", 0.0)), lim)
		if out.has("charge"):
			out["charge"] = minf(float(out["charge"]), clampf(lim / cs, 0.0, 1.0))
		out.erase("charged")
		out.erase("slam")
		if mode == &"melee_charge":
			out["slam"] = not bool(out.get("quick", false)) and float(out.get("hold_sec", 0.0)) >= slam_sec
		if mode == &"charge" or mode == &"melee_charge":
			_host_trig_down.erase(slot)   # one release per trigger-down notice
	if out.has("hold_sec"):
		out["host_hold_sec"] = float(out["hold_sec"])
	if out.has("charge"):
		out["host_charge"] = float(out["charge"])
	return out


const HOLD_TOLERANCE_SEC := 0.15
var _host_trig_down: Dictionary = {}   # host: slot -> _now() when the owner's trigger went down


func _host_hold_sec(slot: StringName) -> float:
	if not _host_trig_down.has(slot):
		return 0.0
	return maxf(0.0, _now() - float(_host_trig_down[slot]))


## Owner: tell the host the trigger went down (charge / melee_charge / hold) so it can time the hold itself.
func _note_trigger_down(slot: StringName) -> void:
	if _is_server():
		_host_trig_down[slot] = _now()
	elif _net_ok():
		_rpc_trigger_down.rpc_id(1, String(slot))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_trigger_down(slot) -> void:
	_host_trigger_down(multiplayer.get_remote_sender_id(), slot)


## Host side of the trigger-down notice (tests call this directly to simulate a remote client).
func _host_trigger_down(sender: int, slot) -> void:
	if not _is_server() or sender != get_owner_peer_id():
		return
	var sn := StringName(str(slot))
	if loadout == null or not loadout.has_slot(sn):
		return
	_host_trig_down[sn] = _now()


## True while this entry's boomerang is flying (host-authoritative state flags written by the behavior).
func _boomerang_in_flight(entry: Dictionary) -> bool:
	var st: Variant = entry.get("state", {})
	return st is Dictionary and bool((st as Dictionary).get("in_flight", false))


func _head_pos() -> Vector3:
	if owner_player != null and is_instance_valid(owner_player):
		if owner_player.has_method(&"get_aim_origin"):
			var v: Variant = owner_player.call(&"get_aim_origin")
			if v is Vector3:
				return v
		if camera != null and is_instance_valid(camera) and camera.is_inside_tree():
			return camera.global_position
		if owner_player.is_inside_tree():
			return owner_player.global_position + Vector3(0, 1.6, 0)
	return global_position


func _bucket_take(slot: StringName, stats: Dictionary, alt: bool) -> bool:
	var key := String(slot) + ("_alt" if alt else "")
	var mode := _fire_mode(stats)
	# Burst caps tolerate network jitter (packets arriving bunched); sustained rate is still capped at 1.25x by the refill.
	var cap := 2.0
	if mode == &"auto":
		cap = 3.0
	elif mode == &"hold":
		cap = 4.0
	var refill := 0.8 * _interval(stats, alt)
	var now := _now()
	var b: Dictionary = _buckets.get(key, {"tokens": cap, "t": now})
	var tokens := minf(cap, float(b["tokens"]) + (now - float(b["t"])) / maxf(0.001, refill))
	if tokens < 1.0 - 1e-4:
		_buckets[key] = {"tokens": tokens, "t": now}
		return false
	_buckets[key] = {"tokens": tokens - 1.0, "t": now}
	return true


# ============================================================================ fx on every peer
@rpc("any_peer", "call_remote", "unreliable")
func fire_fx(seq, peer, weapon_id, fx) -> void:
	var s := multiplayer.get_remote_sender_id()
	if s != 1 and s != 0:
		return
	if not (fx is Dictionary):
		return
	_apply_fire_fx(int(seq), int(peer), StringName(str(weapon_id)), fx)


func _apply_fire_fx(_seq_i: int, _peer: int, wid: StringName, fx: Dictionary) -> void:
	var is_shooter := _is_local_owner()
	var stats: Dictionary = {}
	var slot := StringName(str(fx.get("slot", "")))
	if is_shooter and loadout != null and loadout.has_slot(slot) and StringName(str(_entry(slot).get("id", ""))) == wid:
		stats = _stats(slot)
	else:
		var mods: Array = fx.get("mods", [])
		var key := "%s|%d|%s" % [wid, int(fx.get("tier", 0)), ",".join(PackedStringArray(mods))]
		if not _fx_stats_cache.has(key):
			var sm: Array = []
			for m in mods:
				sm.append(StringName(str(m)))
			_fx_stats_cache[key] = WeaponDB.compute_stats(wid, int(fx.get("tier", 0)), sm)
		stats = _fx_stats_cache[key]
	if not is_shooter:
		_last_fire_t = _now()
		_shot_count += 1
	var beh: Script = Reg.for_stats(stats)
	if beh != null:
		Reg.call_static(beh, &"play_fx", [self, stats, fx, is_shooter])


# ============================================================================ entry / loadout sync
func _send_entry(slot: StringName) -> void:
	if not _is_server():
		return
	var peer := get_owner_peer_id()
	if peer == _my_id() or not _peer_connected(peer):
		return
	var net := _entry_net(slot)
	_sent_state_hash[slot] = hash(net.get("state", {}))
	_sync_entry.rpc_id(peer, String(slot), net, _last_ack)


## Host: push an entry as soon as its behavior state flags change (e.g. boomerang in_flight -> returning, which
## flips mid-flight with no fire/ack/cooldown to piggyback on). Without this a remote client keeps the stale
## {in_flight:true, returning:false} from the throw ack and its can_fire() blocks the catch (LAN probe finding).
func _state_sync_tick() -> void:
	if loadout == null or _is_local_owner():
		return
	var peer := get_owner_peer_id()
	if peer == _my_id() or not _peer_connected(peer):
		return
	for s in SLOTS:
		var e := _entry(s)
		if e.is_empty():
			continue
		var h := hash(_plain(e.get("state", {})))
		if int(_sent_state_hash.get(s, 0)) != h:
			_send_entry(s)


@rpc("any_peer", "call_remote", "reliable")
func _sync_entry(slot, data, ack_seq) -> void:
	var s := multiplayer.get_remote_sender_id()
	if s != 1 and s != 0:
		return
	if loadout == null or not (data is Dictionary):
		return
	var sl := StringName(str(slot))
	var e := _entry(sl)
	if e.is_empty():
		return
	var ack := int(ack_seq)
	var kept: Array = []
	for pd in _pending:
		if int(pd["seq"]) > ack:
			kept.append(pd)
	_pending = kept
	var pend := 0.0
	for pd2 in _pending:
		if StringName(str(pd2["slot"])) == sl:
			pend += float(pd2["ammo"])
	var d: Dictionary = data
	var st := _stats(sl)
	var mx := float(st.get("mag", 0))
	var host_mag := float(d.get("mag", e.get("mag", 0.0)))
	e["mag"] = clampf(host_mag - pend, 0.0, mx) if mx > 0.0 else host_mag
	if not (_rl.get("slot", &"") == sl):
		e["reserve"] = float(d.get("reserve", e.get("reserve", 0.0)))
	for k in ["energy", "charges", "cooldown"]:
		if d.has(k):
			e[k] = float(d[k])
	if d.get("state", null) is Dictionary:
		e["state"] = (d["state"] as Dictionary).duplicate(true)


func _send_loadout() -> void:
	if not _is_server() or loadout == null:
		return
	var peer := get_owner_peer_id()
	if peer == _my_id() or not _peer_connected(peer):
		return
	_sync_loadout.rpc_id(peer, loadout.to_net(), String(active_slot), _sw_seq)


@rpc("any_peer", "call_remote", "reliable")
func _sync_loadout(net, active, sw_seq) -> void:
	var s := multiplayer.get_remote_sender_id()
	if s != 1 and s != 0:
		return
	if not (net is Dictionary):
		return
	if loadout == null:
		loadout = LoadoutScript.new()
	_wire_loadout(loadout, true)   # source set (and Loadout's last-mult baseline synced) BEFORE from_net so a perked mag isn't clamped to base
	loadout.from_net(net)
	_pending.clear()
	_synced = true
	if int(sw_seq) >= _sw_seq or not loadout.has_slot(active_slot):
		_set_active_internal(StringName(str(active)))
	_on_active_changed(false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_sync() -> void:
	if not _is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != get_owner_peer_id():
		return
	_send_loadout()
	_broadcast_active()


func _client_request_sync(now: float) -> void:
	if _synced or not _net_ok() or _sync_req_count >= 20:
		return
	if now - _sync_req_t < 1.0:
		return
	_sync_req_t = now
	_sync_req_count += 1
	_rpc_request_sync.rpc_id(1)


func _broadcast_active() -> void:
	if not _is_server():
		return
	var e := _entry(active_slot)
	var wid := String(e.get("id", ""))
	var tier := int(e.get("tier", 0))
	if _has_remote_peers():
		_sync_active.rpc(String(active_slot), wid, tier, _sw_seq)


@rpc("any_peer", "call_remote", "reliable")
func _sync_active(slot, id, tier, sw_seq) -> void:
	var s := multiplayer.get_remote_sender_id()
	if s != 1 and s != 0:
		return
	_remote_id = StringName(str(id))
	_remote_tier = int(tier)
	var sl := StringName(str(slot))
	if _is_local_owner():
		if int(sw_seq) < _sw_seq:
			return
		if loadout != null and loadout.has_slot(sl) and sl != active_slot:
			_set_active_internal(sl)
			_on_active_changed(true)
	else:
		active_slot = sl
		_emit_weapon_changed()


func _after_loadout_change() -> void:
	if loadout == null:
		return
	if not loadout.has_slot(active_slot):
		_set_active_internal(_first_slot())
	_send_loadout()
	_broadcast_active()
	_on_active_changed(false)
	_write_owner_props(true)


func _write_owner_props(force: bool = false) -> void:
	if owner_player == null or not is_instance_valid(owner_player) or loadout == null:
		return
	var wid := get_active_weapon_id()
	if not force and wid == _last_written_id:
		return
	_last_written_id = wid
	if "weapon_id" in owner_player:
		var cur: Variant = owner_player.get("weapon_id")
		if cur is StringName:
			owner_player.set("weapon_id", wid)
		elif cur is String:
			owner_player.set("weapon_id", String(wid))
	if "loadout" in owner_player and owner_player.get("loadout") is Dictionary:
		owner_player.set("loadout", loadout.to_summary())
	# Tier for third-person models (ViewmodelFactory.build_world_model(weapon_id, tier)): a synced property if the
	# Player declares one, plus meta "weapon_tier" (owner.loadout[slot].tier carries it through StateSync too).
	var tier := int(_entry(active_slot).get("tier", 0))
	if "weapon_tier" in owner_player and typeof(owner_player.get("weapon_tier")) == TYPE_INT:
		owner_player.set("weapon_tier", tier)
	owner_player.set_meta(&"weapon_tier", tier)
	owner_player.set_meta(&"weapon_slot", active_slot)


func _periodic_sync_tick(delta: float) -> void:
	_periodic_t += delta
	if _periodic_t < PERIODIC_SYNC_SEC:
		return
	_periodic_t = 0.0
	if loadout == null:
		return
	for s in SLOTS:
		var e := _entry(s)
		if e.is_empty():
			continue
		if s == active_slot or float(e.get("cooldown", 0.0)) > 0.0:
			_send_entry(s)


# ============================================================================ world replication / relays
func replicate_world(kind, data: Dictionary, _behavior = null) -> void:
	if not _is_server() or not _has_remote_peers():
		return
	_world_fx.rpc(String(kind), _plain(data))


func replicate_world_state(kind, uid, data: Dictionary, _behavior = null) -> void:
	if not _is_server() or not _has_remote_peers():
		return
	_world_state.rpc(String(kind), int(uid), _plain(data))


@rpc("any_peer", "call_remote", "reliable")
func _world_fx(kind, data) -> void:
	var s := multiplayer.get_remote_sender_id()
	if (s != 1 and s != 0) or not (data is Dictionary):
		return
	var k := StringName(str(kind))
	var beh: Script = Reg.for_world_kind(k, data)
	if beh != null:
		Reg.call_static(beh, &"replicate", [self, k, data])


@rpc("any_peer", "call_remote", "unreliable")
func _world_state(kind, uid, data) -> void:
	var s := multiplayer.get_remote_sender_id()
	if (s != 1 and s != 0) or not (data is Dictionary):
		return
	var d: Dictionary = (data as Dictionary).duplicate()
	d["uid"] = int(uid)
	d["op"] = "state"
	d["state"] = true
	var k := StringName(str(kind))
	var beh: Script = Reg.for_world_kind(k, d)
	if beh != null:
		Reg.call_static(beh, &"replicate", [self, k, d])


func _mp_root() -> Node:
	if not is_inside_tree():
		return null
	var rp := NodePath("/root")
	if multiplayer is SceneMultiplayer:
		var r: NodePath = (multiplayer as SceneMultiplayer).root_path
		if not r.is_empty():
			rp = r
	return get_node_or_null(rp)


func relay_damage_dealt(target, dealt: float, crit: bool, pos: Vector3) -> void:
	var peer := get_owner_peer_id()
	if peer == _my_id():
		return  # WeaponContext already emitted on this (host) bus; never re-emit.
	if not _peer_connected(peer):
		return
	var root := _mp_root()
	var path := ""
	if root != null and target is Node and is_instance_valid(target) and (target as Node).is_inside_tree():
		path = str(root.get_path_to(target as Node))
	_rpc_damage_dealt.rpc_id(peer, path, dealt, crit, pos)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_damage_dealt(path, dealt, crit, pos) -> void:
	var s := multiplayer.get_remote_sender_id()
	if s != 1 and s != 0:
		return
	var t: Node = null
	var root := _mp_root()
	if root != null and str(path) != "":
		t = root.get_node_or_null(NodePath(str(path)))
	_emit_damage_dealt(t, float(dealt), bool(crit), pos if pos is Vector3 else Vector3.ZERO)


func _emit_damage_dealt(t: Node, dealt: float, crit: bool, pos: Vector3) -> void:
	var bus: Node = _get_autoload("EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.emit_signal(&"damage_dealt", get_owner_peer_id(), t, dealt, crit, pos)


func broadcast_kill_feed(entry: Dictionary) -> void:
	if not _is_server():
		return
	var e: Dictionary = {}
	for k in entry.keys():
		var v: Variant = entry[k]
		if v is Node:
			e[k] = String((v as Node).name) if is_instance_valid(v) else ""
		elif typeof(v) == TYPE_OBJECT:
			continue
		else:
			e[k] = v
	_emit_kill_feed(e)
	if _has_remote_peers():
		_rpc_kill_feed.rpc(e)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_kill_feed(entry) -> void:
	var s := multiplayer.get_remote_sender_id()
	if (s != 1 and s != 0) or not (entry is Dictionary):
		return
	_emit_kill_feed(entry)


func _emit_kill_feed(e: Dictionary) -> void:
	var bus: Node = _get_autoload("EventBus")
	if bus != null and bus.has_signal(&"kill_feed"):
		bus.emit_signal(&"kill_feed", e)


func _on_ctx_kill(_weapon_id, _target, _headshot) -> void:
	pass


# ============================================================================ entry ticking / solo drone
func _tick_entries(delta: float, now: float) -> void:
	for s in SLOTS:
		if not loadout.has_slot(s):
			continue
		var st: Dictionary = _stats(s)
		var beh: Script = Reg.for_stats(st)
		if beh == null or not Reg.has_fn(beh, &"tick_entry"):
			continue
		var firing: bool = (s == active_slot) and (now - _last_fire_t) < 0.25
		var e: Dictionary = loadout.get_entry(s)
		var dt := delta
		if s == &"gadget1" or s == &"gadget2":
			dt = delta * perk_mult(&"gadget_recharge")   # gadget recharge SPEED perk
		Reg.call_static(beh, &"tick_entry", [e, st, dt, firing])
		var cd := float(e.get("cooldown", 0.0))
		if cd > 0.0:
			_cd_max[s] = maxf(float(_cd_max.get(s, 0.0)), cd)
		else:
			_cd_max.erase(s)


func _solo_drone_tick(delta: float) -> void:
	_solo_t += delta
	if _solo_t < SOLO_DRONE_CHECK_SEC:
		return
	_solo_t = 0.0
	if not solo_drone_enabled or not combat_enabled or owner_player == null or not is_instance_valid(owner_player):
		return
	var players := get_tree().get_nodes_in_group(&"player")
	if players.size() != 1 or players[0] != owner_player:
		return
	var beh: Script = Reg.behavior(&"deploy_drone")
	if beh == null or not Reg.has_fn(beh, &"ensure_solo_drone"):
		return
	var wid: StringName = &""
	var st: Dictionary = {}
	var e: Dictionary = {}
	if loadout != null:
		for s in SLOTS:
			if loadout.has_slot(s) and _kind(loadout.stats(s)) == &"deploy_drone":
				wid = StringName(str(loadout.get_entry(s).get("id", "")))
				st = loadout.stats(s)
				e = loadout.get_entry(s)
				break
	if wid == &"":
		for id in WeaponDB.all_ids():
			var d: Dictionary = WeaponDB.get_def(id)
			if str(d.get("kind", "")) == "deploy_drone":
				wid = StringName(str(id))
				break
		if wid == &"":
			return
		st = WeaponDB.compute_stats(wid, 0, [])
		if _solo_entry.is_empty():
			_solo_entry = {"id": wid, "tier": 0, "mods": [], "mag": 0.0, "reserve": 0.0, "energy": 0.0, "charges": 0.0, "cooldown": 0.0, "state": {}}
		e = _solo_entry
	var ctx = Ctx.make(self, owner_player, wid, st, e)
	Reg.call_static(beh, &"ensure_solo_drone", [ctx])


# ============================================================================ reload
func reload() -> bool:
	if loadout == null or not _is_local_owner() and not _is_server():
		return false
	var slot := active_slot
	if not _can_reload(slot):
		return false
	if not _rl.is_empty():
		return false
	_aiming = false
	_cancel_charge()
	if _is_server():
		if not _host_begin_reload(slot):
			return false
		_rl = _hrl
	else:
		_rl = _make_reload(slot)
		if _rl.is_empty():
			return false
		if _net_ok():
			request_reload.rpc_id(1, String(slot))
	if _is_local_owner():
		sfx_weapon(StringName(str(_entry(slot).get("id", ""))), &"reload")
	return true


func _can_reload(slot: StringName) -> bool:
	var st := _stats(slot)
	var e := _entry(slot)
	if st.is_empty() or e.is_empty():
		return false
	var mx := float(st.get("mag", 0))
	if mx <= 0.0 or float(st.get("reload_sec", 0.0)) <= 0.0:
		return false
	if float(e.get("mag", 0.0)) >= mx - 1e-4:
		return false
	return float(e.get("reserve", 0.0)) > 0.0 or _infinite_reserve(st)


func _make_reload(slot: StringName) -> Dictionary:
	if not _can_reload(slot):
		return {}
	var st := _stats(slot)
	var e := _entry(slot)
	var single := str(st.get("reload_mode", _params(st).get("reload_mode", ""))) == "single"
	var need := float(st.get("mag", 0)) - float(e.get("mag", 0.0))
	if not _infinite_reserve(st):
		need = minf(need, float(e.get("reserve", 0.0)))
	var per := float(st.get("reload_per_round", _params(st).get("reload_per_round", _params(st).get("single_load_sec", 0.45))))
	var total := float(st.get("reload_sec", 1.5))
	var rs := perk_mult(&"reload")   # reload SPEED perk: higher = faster
	per /= rs
	total /= rs
	if single:
		total = per * ceilf(need)
	return {"slot": slot, "total": maxf(0.01, total), "remaining": maxf(0.01, total), "single": single, "per": maxf(0.05, per),
		"round_t": maxf(0.05, per), "loaded": 0.0, "need": ceilf(need)}


func _host_begin_reload(slot: StringName) -> bool:
	if _slot_block_reason(slot, false) == "downed" and slot != &"secondary":
		return false
	if not _hrl.is_empty():
		return false
	_hrl = _make_reload(slot)
	return not _hrl.is_empty()


@rpc("any_peer", "call_remote", "reliable")
func request_reload(slot) -> void:
	if not _is_server():
		return
	if multiplayer.get_remote_sender_id() != get_owner_peer_id():
		return
	var sl := StringName(str(slot))
	if sl != active_slot or not _host_begin_reload(sl):
		_send_entry(sl)


func _move_rounds(slot: StringName, n: float) -> void:
	var st := _stats(slot)
	var e := _entry(slot)
	if e.is_empty():
		return
	var mx := float(st.get("mag", 0))
	var room := mx - float(e.get("mag", 0.0))
	var take := minf(n, room)
	if not _infinite_reserve(st):
		take = minf(take, float(e.get("reserve", 0.0)))
		e["reserve"] = float(e.get("reserve", 0.0)) - maxf(0.0, take)
	e["mag"] = float(e.get("mag", 0.0)) + maxf(0.0, take)


## Advances a reload; returns true when finished.
func _reload_step(rl: Dictionary, delta: float) -> bool:
	var slot := StringName(str(rl.get("slot", "")))
	if not _can_reload(slot) and not bool(rl.get("single", false)):
		return true
	rl["remaining"] = float(rl["remaining"]) - delta
	if bool(rl.get("single", false)):
		rl["round_t"] = float(rl["round_t"]) - delta
		while float(rl["round_t"]) <= 0.0:
			if not _can_reload(slot):
				return true
			_move_rounds(slot, 1.0)
			rl["loaded"] = float(rl["loaded"]) + 1.0
			rl["round_t"] = float(rl["round_t"]) + float(rl["per"])
			if not _can_reload(slot):
				return true
		return false
	if float(rl["remaining"]) <= 0.0:
		_move_rounds(slot, float(_stats(slot).get("mag", 0)))
		return true
	return false


func _finish_reload_now(rl: Dictionary) -> void:
	var slot := StringName(str(rl.get("slot", "")))
	if bool(rl.get("single", false)):
		return
	_move_rounds(slot, float(_stats(slot).get("mag", 0)))


func _host_reload_tick(delta: float) -> void:
	if _hrl.is_empty():
		return
	var slot := StringName(str(_hrl.get("slot", "")))
	var before := float(_entry(slot).get("mag", 0.0))
	var done := _reload_step(_hrl, delta)
	if float(_entry(slot).get("mag", 0.0)) != before or done:
		_send_entry(slot)
	if done:
		if _rl == _hrl:
			_rl = {}
		_hrl = {}


func _client_reload_tick(delta: float) -> void:
	if _rl.is_empty():
		return
	if _reload_step(_rl, delta):
		_rl = {}


func _cancel_local_reload() -> void:
	if _is_server():
		_hrl = {}
	_rl = {}


func is_reloading() -> bool:
	return not _rl.is_empty()


# ============================================================================ switching
func switch_slot(slot) -> bool:
	var sl := StringName(str(slot))
	if loadout == null or not loadout.has_slot(sl):
		return false
	if sl == active_slot:
		return true
	if _downed and sl != &"secondary":
		return false
	if _is_server():
		_set_active_internal(sl)
		_hrl = {}
		_rl = {}
		_sw_seq += 1
		_broadcast_active()
		_on_active_changed(true)
		_write_owner_props(true)
		return true
	if not _is_local_owner():
		return false
	_sw_seq += 1
	_set_active_internal(sl)
	_rl = {}
	_on_active_changed(true)
	if _net_ok():
		request_switch.rpc_id(1, String(sl), _sw_seq)
	return true


@rpc("any_peer", "call_remote", "reliable")
func request_switch(slot, sw_seq) -> void:
	if not _is_server():
		return
	if multiplayer.get_remote_sender_id() != get_owner_peer_id():
		return
	var sl := StringName(str(slot))
	_sw_seq = maxi(_sw_seq, int(sw_seq))
	if loadout != null and loadout.has_slot(sl) and not (_downed and sl != &"secondary"):
		_set_active_internal(sl)
		_hrl = {}
		_emit_weapon_changed()
		_write_owner_props(true)
	_broadcast_active()


func _set_active_internal(sl: StringName) -> void:
	active_slot = sl
	_cancel_charge()
	_hold_active = false
	_buffer_until = -1.0
	_aiming = false


func _on_active_changed(animate_raise: bool) -> void:
	if animate_raise:
		_raise_t = 1.0
		_equip_time = _now()
		if _is_local_owner():   # 2D UI-ish cue: only the owning player hears their own equip (never the host for a peer)
			sfx_weapon(get_active_weapon_id(), &"equip")
	_emit_weapon_changed()
	if _is_local_owner():
		_swap_model()
		var bus: Node = _get_autoload("EventBus")
		var e := _entry(active_slot)
		if bus != null and bus.has_signal(&"weapon_switched"):
			bus.emit_signal(&"weapon_switched", get_active_weapon_id(), int(e.get("mag", 0.0)), int(e.get("reserve", 0.0)))
	_refresh_mod_side_effects()


## Owner-level side effects of mods (library_mode aggro meta on host; WeaponFX.sync_mod_effects locally).
func _slot_mod_effects(slot: StringName) -> Dictionary:
	var me: Variant = _stats(slot).get("mod_effects", {})
	return me if me is Dictionary else {}


func _refresh_mod_side_effects() -> void:
	if owner_player == null or not is_instance_valid(owner_player):
		return
	# Library Mode: aggro radius multiplier from the ACTIVE weapon (host-authoritative; read by EnemyBase).
	if _is_server():
		var m := float(_slot_mod_effects(active_slot).get("aggro_radius_mult", 1.0))
		if is_finite(m) and absf(m - 1.0) > 0.0001:
			owner_player.set_meta(&"pve_aggro_radius_mult", m)
		elif owner_player.has_meta(&"pve_aggro_radius_mult"):
			owner_player.remove_meta(&"pve_aggro_radius_mult")
	# Local cosmetic followers etc. (merged across all held slots; idempotent in WeaponFX).
	if _is_local_owner() and loadout != null:
		var merged := {}
		for s in SLOTS:
			if not loadout.has_slot(s):
				continue
			var eff := _slot_mod_effects(s)
			for k in eff:
				var v: Variant = eff[k]
				if (v is float or v is int) and merged.has(k) and (merged[k] is float or merged[k] is int):
					merged[k] = maxf(float(merged[k]), float(v))
				else:
					merged[k] = v
		var fx := _wfx()
		if fx != null and Reg.has_fn(fx, &"sync_mod_effects"):
			fx.call(&"sync_mod_effects", owner_player, merged)


func _emit_weapon_changed() -> void:
	var bus: Node = _get_autoload("EventBus")
	if bus != null and bus.has_signal(&"weapon_changed"):
		bus.emit_signal(&"weapon_changed", get_owner_peer_id(), active_slot, get_active_weapon_id())


func equip_weapon(weapon_id, _bypass_unlock: bool = false) -> bool:
	if loadout == null:
		return false
	var sl: StringName = loadout.slot_for_id(weapon_id)
	if sl == &"":
		return false
	return switch_slot(sl)


func cycle_weapon(step: int = 1) -> bool:
	if loadout == null:
		return false
	var avail: Array[StringName] = []
	for s in CYCLE_SLOTS:
		if loadout.has_slot(s):
			avail.append(s)
	if avail.is_empty():
		return false
	var i := avail.find(active_slot)
	var ni := (i + (1 if step >= 0 else -1) + avail.size()) % avail.size() if i >= 0 else 0
	return switch_slot(avail[ni])


func get_active_slot() -> StringName:
	return active_slot


func set_downed(downed: bool) -> void:
	_downed = downed
	if downed:
		_cancel_charge()
		_aiming = false
		if active_slot != &"secondary" and loadout != null and loadout.has_slot(&"secondary"):
			switch_slot(&"secondary")


# ============================================================================ public API (contract)
func set_combat_enabled(enabled: bool) -> void:
	combat_enabled = enabled
	if not enabled:
		_cancel_charge()
		_aiming = false
		_trigger_code = false


func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	if not enabled:
		_cancel_charge()
		_aiming = false


func set_viewmodel_visible(v: bool) -> void:
	_viewmodel_visible = v
	if _scale_pivot != null:
		_scale_pivot.visible = v and _is_local_owner()


## Programmatic trigger (tests / bots): held state, processed like the fire button.
func set_trigger(pressed: bool) -> void:
	_trigger_code = pressed


func set_alt_trigger(pressed: bool) -> void:
	_alt_code = pressed


func set_aiming(aim: bool) -> void:
	_aim_code = aim


func get_active_weapon_id() -> StringName:
	if loadout != null and loadout.has_slot(active_slot):
		return StringName(str(loadout.get_entry(active_slot).get("id", "")))
	return _remote_id


func get_ammo_state() -> Dictionary:
	var st := _stats(active_slot)
	var e := _entry(active_slot)
	var p := _params(st)
	var g1 := _entry(&"gadget1")
	var energy_max := float(p.get("battery", p.get("fuel", 0.0)))
	var charges_max := float(p.get("charges", 0.0))
	return {
		"weapon_id": get_active_weapon_id(),
		"slot": active_slot,
		"name": str(st.get("name", "")),
		"kind": _kind(st),
		"fire_mode": fire_mode_label(st),
		"fire_mode_raw": _fire_mode(st),
		"tier": int(e.get("tier", _remote_tier)),
		"tier_name": str(st.get("tier_name", "")),
		"tier_color": st.get("tier_color", Color.WHITE),
		"mag": int(floorf(float(e.get("mag", 0.0)) + 1e-4)),
		"mag_f": float(e.get("mag", 0.0)),
		"reserve": int(float(e.get("reserve", 0.0))),
		"mag_size": int(st.get("mag", 0)),
		"max_mag": int(st.get("mag", 0)),
		"max_reserve": int(st.get("reserve", 0)),
		"infinite_reserve": _infinite_reserve(st),
		"energy": float(e.get("energy", 0.0)),
		"energy_max": energy_max,
		"max_energy": energy_max,
		"charges": float(e.get("charges", 0.0)),
		"charges_max": charges_max,
		"max_charges": charges_max,
		"cooldown": float(e.get("cooldown", 0.0)),
		"cooldown_max": float(_cd_max.get(active_slot, float(e.get("cooldown", 0.0)))),
		"reload_sec": float(st.get("reload_sec", 0.0)) / perk_mult(&"reload"),
		"is_reloading": is_reloading(),
		"reload_remaining": float(_rl.get("remaining", 0.0)),
		"reload_total": float(_rl.get("total", 0.0)),
		"charge": get_charge_progress(),
		"grenade_type": StringName(str(g1.get("id", ""))),
		"grenade_count": int(float(g1.get("mag", 0.0))),
	}


func is_aiming() -> bool:
	return _aiming


func get_ads_blend() -> float:
	return _ads_blend


func get_charge_progress() -> float:
	if not _charging:
		return 0.0
	var st := _stats(_charge_slot)
	var p := _params(st)
	if _fire_mode(st) == &"melee_charge":
		return clampf(_charge_t / maxf(0.05, float(p.get("slam_hold_sec", 0.7))), 0.0, 1.0)
	return clampf(_charge_t / maxf(0.01, float(st.get("charge_sec", p.get("charge_sec", 0.5)))), 0.0, 1.0)


func start_railgun_charge() -> bool:
	var st := _stats(active_slot)
	if _fire_mode(st) != &"charge":
		return false
	_begin_charge(st)
	return _charging


func update_railgun_charge(_a = null, _b = null) -> void:
	pass


func fire_primary() -> bool:
	var st := _stats(active_slot)
	var p: Dictionary = {}
	var mode := _fire_mode(st)
	if mode == &"charge":
		p = _charge_release_params(st) if _charging else {"charge": 1.0, "hold_sec": float(st.get("charge_sec", 0.5))}
		_cancel_charge()
	elif mode == &"melee_charge":
		p = _charge_release_params(st) if _charging else {"slam": false, "hold_sec": 0.0, "charge": 0.0}
		_cancel_charge()
	return _try_fire(active_slot, p, false)


func fire_secondary() -> bool:
	var st := _stats(active_slot)
	if _has_alt(st):
		return _try_fire(active_slot, {}, true)
	return false


func fire_secondary_at(_target = null) -> bool:
	return fire_secondary()


func throw_grenade() -> bool:
	return _try_fire(&"gadget1", {}, false)


func toggle_grenade_type() -> bool:
	return _try_fire(&"gadget2", {}, false)


func get_grenade_count() -> int:
	return int(float(_entry(&"gadget1").get("mag", 0.0)))


func get_active_grenade_type() -> StringName:
	return StringName(str(_entry(&"gadget1").get("id", "")))


func get_active_vfx_count() -> int:
	return 0


func get_active_rail_trail_count() -> int:
	return 0


func get_weapon_mesh_node(weapon_id = null) -> Node3D:
	if weapon_id == null or StringName(str(weapon_id)) == _model_id:
		return _model
	for k in _models.keys():
		if String(k).begins_with(String(weapon_id) + "|"):
			return _models[k] as Node3D
	return null


static func compute_expected_damage(weapon_id, weakpoint: bool = false, frozen: bool = false, shielded: bool = false) -> float:
	var st: Dictionary = WeaponDB.compute_stats(StringName(str(weapon_id)), 0, [])
	var base := float(WeaponDB.expected_damage(StringName(str(weapon_id)), 0, []))
	if weakpoint:
		base *= float(st.get("weakpoint_mult", 1.0))
	if frozen:
		base *= float(st.get("frozen_mult", 1.0))
	if shielded:
		base *= float(st.get("shield_mult", 1.0))
	return base


func apply_look_sway(delta_yaw: float, delta_pitch: float) -> void:
	if not is_finite(delta_yaw) or not is_finite(delta_pitch):
		return
	_sway.x = clampf(_sway.x - delta_yaw * 0.22, -0.045, 0.045)
	_sway.y = clampf(_sway.y - delta_pitch * 0.18, -0.035, 0.035)


func update_locomotion_state(speed_norm: float, grounded: bool, sliding: bool) -> void:
	_loco_speed = clampf(speed_norm, 0.0, 1.5) if is_finite(speed_norm) else 0.0
	_loco_grounded = grounded
	_loco_sliding = sliding


func get_crosshair_target_info() -> Dictionary:
	var frame := Engine.get_physics_frames()
	if frame == _crosshair_frame and not _crosshair_info.is_empty():
		return _crosshair_info.duplicate()
	var info := {"kind": &"none", "name": "", "hp": 0.0, "max_hp": 0.0, "shield": 0.0, "max_shield": 0.0, "is_boss": false}
	if is_inside_tree():
		var aim := _aim()
		var origin: Vector3 = aim[0]
		var dir: Vector3 = aim[1]
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 200.0, 0x9D | 2)
		q.collide_with_areas = true
		if owner_player is CollisionObject3D:
			q.exclude = [(owner_player as CollisionObject3D).get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var col: Object = hit.get("collider", null)
			var enemy := _find_enemy(col)
			if enemy != null:
				info["kind"] = &"enemy"
				info["name"] = _display_name(enemy)
				for k in ["hp", "max_hp", "shield", "max_shield"]:
					if k in enemy:
						info[k] = maxf(0.0, float(enemy.get(k)))
				info["is_boss"] = enemy.is_in_group(&"boss") or ("is_boss" in enemy and bool(enemy.get("is_boss")))
			else:
				var ally := _find_ally(col)
				if ally != null:
					info["kind"] = &"ally"
					info["name"] = _display_name(ally)
	_crosshair_frame = frame
	_crosshair_info = info
	return info.duplicate()


func _find_enemy(col: Object) -> Node:
	var n: Node = col as Node
	var depth := 0
	while n != null and depth < 8:
		if "damage_owner" in n:
			var d: Variant = n.get("damage_owner")
			if d is Node and is_instance_valid(d):
				n = d
		if n.is_in_group(&"enemies"):
			var alive := true
			if n.has_method(&"is_alive"):
				alive = bool(n.call(&"is_alive"))
			elif "is_dead" in n:
				alive = not bool(n.get("is_dead"))
			return n if alive else null
		n = n.get_parent()
		depth += 1
	return null


func _find_ally(col: Object) -> Node:
	var n: Node = col as Node
	var depth := 0
	while n != null and depth < 6:
		if n.is_in_group(&"player") and n != owner_player:
			return n
		n = n.get_parent()
		depth += 1
	return null


func _display_name(n: Node) -> String:
	for k in ["display_name", "enemy_name", "nickname"]:
		if k in n:
			var v := str(n.get(k))
			if v != "":
				return v
	return String(n.name)


# ============================================================================ shop / host API
func _host_only(fn: String) -> bool:
	if _is_server():
		return true
	push_warning("WeaponRig.%s is host-only; ignored on client" % fn)
	return false


func give_weapon(slot, id = null, tier: int = 0) -> bool:
	if not _host_only("give_weapon") or loadout == null:
		return false
	if id == null:
		return false
	var ok: bool = loadout.give(slot, id, tier)
	if ok:
		_after_loadout_change()
	return ok


func refill_ammo(fraction: float = 1.0) -> void:
	if not _host_only("refill_ammo") or loadout == null:
		return
	var f := maxf(0.0, fraction)
	while f > 0.0:
		loadout.refill(minf(1.0, f))
		f -= 1.0
	for s in SLOTS:
		_send_entry(s)


## slot: StringName slot, int index into SLOTS (0 primary .. 5 gadget2) or a held weapon id. Refills ONLY that slot.
func refill_slot(slot, fraction: float = 1.0) -> bool:
	if not _host_only("refill_slot") or loadout == null:
		return false
	var sl := _resolve_slot(slot)
	var e := _entry(sl)
	if e.is_empty():
		return false
	var st := _stats(sl)
	var p := _params(st)
	var mx := float(st.get("mag", 0))
	var mr := float(st.get("reserve", 0))
	var f := maxf(0.0, fraction)
	if _infinite_reserve(st):
		e["mag"] = mx
	elif mr > 0.0:
		e["reserve"] = minf(mr, float(e.get("reserve", 0.0)) + ceilf(mr * f))
		if f >= 1.0:
			e["mag"] = mx
	elif mx > 0.0:
		e["mag"] = minf(mx, float(e.get("mag", 0.0)) + ceilf(mx * f))
	if f >= 1.0:
		e["energy"] = float(p.get("battery", p.get("fuel", e.get("energy", 0.0))))
		e["charges"] = float(p.get("charges", e.get("charges", 0.0)))
	_send_entry(sl)
	return true


## slot_or_id: slot name, SLOTS index or a held weapon id (e.g. &"textbook_grenade"). Capped at the carry max.
func add_charges(slot_or_id, n: int = 1) -> bool:
	if not _host_only("add_charges") or loadout == null:
		return false
	var sl := _resolve_slot(slot_or_id)
	var e := _entry(sl)
	if e.is_empty() or n <= 0:
		return false
	var st := _stats(sl)
	var p := _params(st)
	if p.has("charges") and float(st.get("mag", 0)) <= 0.0:
		e["charges"] = minf(float(p["charges"]), float(e.get("charges", 0.0)) + n)
	else:
		e["mag"] = minf(float(st.get("mag", 0)), float(e.get("mag", 0.0)) + n)
	_send_entry(sl)
	return true


func apply_mod(slot, mod_id, roll: float = -1.0) -> bool:
	if not _host_only("apply_mod") or loadout == null:
		return false
	var sl := _resolve_slot(slot)
	if sl == &"":
		return false
	var ok: bool = loadout.apply_mod(sl, mod_id)
	if ok:
		if roll >= 0.0:
			_store_roll(sl, StringName(str(mod_id)), roll)
		_after_loadout_change()
	return ok


func set_mod_roll(slot, mod_id, roll: float) -> bool:
	if not _host_only("set_mod_roll") or loadout == null:
		return false
	var sl := _resolve_slot(slot)
	if _entry(sl).is_empty():
		return false
	_store_roll(sl, StringName(str(mod_id)), roll)
	_send_entry(sl)
	return true


func _store_roll(sl: StringName, mid: StringName, roll: float) -> void:
	var e := _entry(sl)
	if e.is_empty():
		return
	var state: Dictionary = e.get("state", {})
	var rolls: Dictionary = state.get("mod_rolls", {})
	rolls[String(mid)] = roll
	state["mod_rolls"] = rolls
	e["state"] = state
	loadout.invalidate(sl)


func upgrade_weapon(slot) -> bool:
	if not _host_only("upgrade_weapon") or loadout == null:
		return false
	var ok: bool = loadout.upgrade(slot)
	if ok:
		_after_loadout_change()
	return ok


func get_loadout() -> Dictionary:
	return loadout.to_net() if loadout != null else {}


func set_loadout(d = null) -> bool:
	if not _host_only("set_loadout"):
		return false
	if d == null:
		loadout = null
		_init_loadout()
	elif d is Dictionary:
		loadout = LoadoutScript.from_dict(d)
	elif d is RefCounted and (d as RefCounted).has_method(&"to_net"):
		loadout = d
	else:
		return false
	_wire_loadout(loadout)
	_hrl = {}
	_rl = {}
	_buckets.clear()
	_pending.clear()
	_after_loadout_change()
	return true


func get_loadout_view() -> Array:
	var out: Array = []
	for s in SLOTS:
		var e := _entry(s)
		if e.is_empty():
			out.append({"slot": s, "id": &"", "name": "", "tier": 0, "empty": true, "active": s == active_slot,
				"charges": 0, "charges_max": 0, "cooldown": 0.0, "cooldown_max": 0.0, "cooldown_frac": 0.0, "fire_mode": ""})
			continue
		var st := _stats(s)
		var p := _params(st)
		var is_gadget := s == &"gadget1" or s == &"gadget2"
		var charges := float(e.get("charges", 0.0)) if p.has("charges") else float(e.get("mag", 0.0))
		var charges_max := float(p.get("charges", st.get("mag", 0)))
		var cd := float(e.get("cooldown", 0.0))
		var cdm := float(_cd_max.get(s, cd))
		var v := {
			"slot": s, "id": StringName(str(e.get("id", ""))), "name": str(st.get("name", "")),
			"nickname": str(st.get("nickname", "")), "tier": int(e.get("tier", 0)),
			"tier_name": str(st.get("tier_name", "")), "tier_color": st.get("tier_color", Color.WHITE),
			"mag": int(float(e.get("mag", 0.0))), "reserve": int(float(e.get("reserve", 0.0))),
			"mag_size": int(st.get("mag", 0)), "energy": float(e.get("energy", 0.0)),
			"charges": int(charges) if is_gadget or p.has("charges") else 0,
			"charges_max": int(charges_max) if is_gadget or p.has("charges") else 0,
			"cooldown": cd, "cooldown_max": cdm, "cooldown_frac": clampf(cd / cdm, 0.0, 1.0) if cdm > 0.0 else 0.0,
			"fire_mode": fire_mode_label(st), "kind": _kind(st),
			"active": s == active_slot, "empty": false, "mods": (e.get("mods", []) as Array).duplicate(),
		}
		out.append(v)
	return out


func get_slot_entry(slot) -> Dictionary:
	return _entry(StringName(str(slot))).duplicate(true)


func get_stats(slot = null) -> Dictionary:
	var sl := active_slot if slot == null else StringName(str(slot))
	return _stats(sl).duplicate(true)


func _emit_ammo_if_changed() -> void:
	var e := _entry(active_slot)
	var cur := [active_slot, int(float(e.get("mag", 0.0))), int(float(e.get("reserve", 0.0)))]
	if cur == _last_ammo_emit:
		return
	_last_ammo_emit = cur
	var bus: Node = _get_autoload("EventBus")
	if bus != null and bus.has_signal(&"ammo_changed"):
		bus.emit_signal(&"ammo_changed", get_owner_peer_id(), int(cur[1]), int(cur[2]))


# ============================================================================ rig services for behaviors
func sfx_weapon(weapon_id, event, pos = null) -> void:
	var ad: Node = _get_autoload("AudioDirector")
	if ad != null and ad.has_method(&"play_weapon"):
		ad.call(&"play_weapon", StringName(str(weapon_id)), StringName(str(event)), pos, {})


func sfx(id, pos = null, opts: Dictionary = {}) -> void:
	var ad: Node = _get_autoload("AudioDirector")
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", StringName(str(id)), pos, opts)


func add_trauma(amount: float) -> void:
	if _is_local_owner() and camera != null and is_instance_valid(camera) and camera.has_method(&"add_trauma"):
		camera.call(&"add_trauma", amount)


func apply_recoil(stats: Dictionary, mult: float = 1.0) -> void:
	if not _is_local_owner():
		return
	var r: Variant = stats.get("recoil", {})
	var rc: Dictionary = r if r is Dictionary else {}
	var m := mult * (0.6 if _ads_blend > 0.5 else 1.0)
	var pitch := float(rc.get("pitch", 0.8)) * m
	var yaw := float(rc.get("yaw", 0.3)) * m
	if camera != null and is_instance_valid(camera):
		if camera.has_method(&"add_recoil_kick"):
			camera.call(&"add_recoil_kick", deg_to_rad(pitch), deg_to_rad(randf_range(-yaw, yaw)))
		if camera.has_method(&"add_trauma"):
			camera.call(&"add_trauma", float(rc.get("trauma", 0.05)) * m)
	_recoil_z = minf(_recoil_z + float(rc.get("kick", 0.03)) * m, 0.12)
	_recoil_pitch = minf(_recoil_pitch + deg_to_rad(pitch) * 0.6, 0.35)


func flash_muzzle(color: Color = Color(1.0, 0.75, 0.35), scale_f: float = 1.0) -> void:
	_last_flash_t = _now()
	if not _is_local_owner() or _flash_mesh == null:
		return
	_flash_until = _now() + 0.05
	# Preferred: G's WeaponFX viewmodel flash at the model's Muzzle marker (preset colour/scale per weapon).
	var fx_ok := false
	var wfx: Script = _wfx()
	if wfx != null and _model != null and is_instance_valid(_model):
		var mz := _model.find_child("Muzzle", true, false) as Node3D
		if mz != null:
			var pre: Variant = wfx.call(&"muzzle_preset", StringName(str(_model_id).get_slice("|", 0))) if Reg.has_fn(wfx, &"muzzle_preset") else null
			if pre is Dictionary and (pre as Dictionary).has("color"):
				color = Color((pre as Dictionary)["color"]) if not ((pre as Dictionary)["color"] is Color) else (pre as Dictionary)["color"]
				scale_f *= float((pre as Dictionary).get("scale", 1.0))
			if Reg.has_fn(wfx, &"viewmodel_muzzle_flash"):
				fx_ok = wfx.call(&"viewmodel_muzzle_flash", mz, color, scale_f) != null
	_flash_mat.albedo_color = Color(color.r, color.g, color.b, 0.95)
	_flash_mat.emission = color
	_flash_light.light_color = color
	_flash_light.light_energy = 2.5 * scale_f
	_flash_mesh.scale = Vector3.ONE * scale_f * randf_range(0.85, 1.15)
	_flash_mesh.rotation.z = randf() * TAU
	_flash_mesh.visible = not fx_ok
	_flash_light.visible = true
	_place_flash()


func get_muzzle_world_position() -> Vector3:
	if _is_local_owner() and _model != null and is_instance_valid(_model) and _model.is_inside_tree():
		var mz := _model.find_child("Muzzle", true, false) as Node3D
		if mz != null:
			return _vm_to_world(mz.global_position)
	if not _is_local_owner():
		return get_remote_muzzle_position()
	var aim := _aim()
	var o: Vector3 = aim[0]
	var d: Vector3 = aim[1]
	var right := d.cross(Vector3.UP).normalized() if absf(d.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	return o + d * 0.45 + right * 0.12 - Vector3.UP * 0.1


func _vm_to_world(p: Vector3) -> Vector3:
	var cam3 := camera as Camera3D
	if cam3 == null or not cam3.is_inside_tree() or not cam3.has_method(&"get_viewmodel_camera"):
		return p
	var vmc: Variant = cam3.call(&"get_viewmodel_camera")
	if not (vmc is Camera3D) or not is_instance_valid(vmc):
		return p
	var vf := (vmc as Camera3D).fov
	if absf(vf - cam3.fov) < 0.01 or vf <= 1.0:
		return p
	var xf := cam3.global_transform
	var lp := xf.affine_inverse() * p
	var k := tan(deg_to_rad(cam3.fov) * 0.5) / tan(deg_to_rad(vf) * 0.5)
	lp.x *= k
	lp.y *= k
	return xf * lp


func get_remote_muzzle_position(origin = null) -> Vector3:
	var head := _head_pos()
	if origin is Vector3:
		head = origin
	var fwd := Vector3.FORWARD
	if owner_player != null and is_instance_valid(owner_player):
		if owner_player.has_method(&"get_aim_direction"):
			var d: Variant = owner_player.call(&"get_aim_direction")
			if d is Vector3 and (d as Vector3).length_squared() > 1e-6:
				fwd = (d as Vector3).normalized()
		elif owner_player.is_inside_tree():
			fwd = -owner_player.global_basis.z
	var right := fwd.cross(Vector3.UP).normalized() if absf(fwd.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var up := right.cross(fwd).normalized()
	return head + fwd * 0.55 + right * 0.18 - up * 0.22


# ============================================================================ viewmodel / presentation
func _ensure_viewmodel() -> void:
	if _scale_pivot != null or not is_inside_tree():
		return
	_scale_pivot = Node3D.new()
	_scale_pivot.name = "ViewmodelScalePivot"
	_scale_pivot.scale = Vector3.ONE * viewmodel_scale
	_scale_pivot.visible = _viewmodel_visible
	add_child(_scale_pivot)
	_pose_pivot = Node3D.new()
	_pose_pivot.name = "WeaponPosePivot"
	_scale_pivot.add_child(_pose_pivot)
	_flash_light = OmniLight3D.new()
	_flash_light.name = "MuzzleFlashLight"
	_flash_light.visible = false
	_flash_light.omni_range = 3.5
	_flash_light.shadow_enabled = false
	_flash_light.light_volumetric_fog_energy = 0.0
	_pose_pivot.add_child(_flash_light)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flash_mat.no_depth_test = true
	_flash_mat.emission_enabled = true
	_flash_mat.emission_energy_multiplier = 4.5
	_flash_mesh = MeshInstance3D.new()
	_flash_mesh.name = "MuzzleFlashStar"
	_flash_mesh.mesh = _build_flash_mesh()
	_flash_mesh.material_override = _flash_mat
	_flash_mesh.layers = VIEWMODEL_LAYER
	_flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash_mesh.visible = false
	_pose_pivot.add_child(_flash_mesh)
	if camera != null and is_instance_valid(camera) and camera.has_method(&"register_viewmodel_subtree"):
		camera.call(&"register_viewmodel_subtree", _scale_pivot)
	_swap_model()


func _build_flash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := 8
	for i in pts:
		var a0 := TAU * float(i) / pts
		var a1 := TAU * float(i + 1) / pts
		var r_out := 0.09 if i % 2 == 0 else 0.05
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(cos(a0), sin(a0), 0.0) * r_out)
		st.add_vertex(Vector3(cos(a1), sin(a1), 0.0) * 0.035)
	# forward spike
	st.add_vertex(Vector3(-0.025, 0, 0))
	st.add_vertex(Vector3(0.025, 0, 0))
	st.add_vertex(Vector3(0, 0, -0.16))
	st.add_vertex(Vector3(0, -0.025, 0))
	st.add_vertex(Vector3(0, 0.025, 0))
	st.add_vertex(Vector3(0, 0, -0.16))
	return st.commit()


## Owner's equipped skin for `wid` (shop item 4 / H1's WeaponSkins): owner meta "weapon_skins" keyed by weapon id
## (contract) or, as ShopService._write_skin currently writes it, by slot name. Unknown skins -> &"".
const SKINS_PATH := "res://entities/weapons/viewmodels/WeaponSkins.gd"
static var _skins_script: Script = null


func _skin_for(wid: StringName) -> StringName:
	if wid == &"" or owner_player == null or not is_instance_valid(owner_player) or not owner_player.has_meta(&"weapon_skins"):
		return &""
	var d: Variant = owner_player.get_meta(&"weapon_skins")
	if not (d is Dictionary):
		return &""
	var raw: Variant = (d as Dictionary).get(String(wid), (d as Dictionary).get(wid, null))
	if raw == null:
		var sl: StringName = StringName(str(loadout.slot_for_id(wid))) if loadout != null else &""
		if sl != &"":
			raw = (d as Dictionary).get(String(sl), (d as Dictionary).get(sl, null))
	if not (raw is String or raw is StringName):
		return &""
	var sid := StringName(str(raw))
	if _skins_script == null and ResourceLoader.exists(SKINS_PATH):
		_skins_script = load(SKINS_PATH) as Script
	if _skins_script != null and Reg.has_fn(_skins_script, &"has_skin"):
		return sid if bool(Reg.call_static(_skins_script, &"has_skin", [wid, sid])) else &""
	return &""


## Rebuild the viewmodel if the owner's skin meta changed (ShopService can call this after a cosmetic purchase).
func refresh_skin() -> void:
	if _is_local_owner():
		_swap_model()


func _swap_model() -> void:
	if _pose_pivot == null:
		return
	var wid := get_active_weapon_id()
	var tier := int(_entry(active_slot).get("tier", 0))
	var skin := _skin_for(wid)
	var key := "%s|%d|%s" % [wid, tier, skin]
	if key == _model_key and _model != null and is_instance_valid(_model):
		return
	if _model != null and is_instance_valid(_model):
		_model.visible = false
	_model = null
	_model_key = key
	_model_id = wid
	if wid == &"":
		return
	if _models.has(key) and is_instance_valid(_models[key]):
		_model = _models[key]
	else:
		var vmf: Script = _vmf()
		var m: Node3D = null
		if vmf != null:
			var r: Variant = vmf.call(&"build_viewmodel", wid, tier, skin) if skin != &"" else vmf.call(&"build_viewmodel", wid, tier)
			if r is Node3D:
				m = r
		if m == null:
			m = _placeholder_model()
		m.name = "VM_" + String(wid)
		_pose_pivot.add_child(m)
		_models[key] = m
		_model = m
		if camera != null and is_instance_valid(camera) and camera.has_method(&"register_viewmodel_subtree"):
			camera.call(&"register_viewmodel_subtree", m)
	_model.visible = true
	if not _poses.has(wid):
		var vmf2: Script = _vmf()
		var pz: Variant = vmf2.call(&"pose", wid) if vmf2 != null else null
		_poses[wid] = pz if pz is Dictionary else {}
	if _pose_pivot != null:
		_pose_pivot.position = _pose_vec(wid, "rest", Vector3(0.22, -0.20, -0.44))


func _placeholder_model() -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 0.09, 0.42)
	mi.mesh = bm
	mi.layers = VIEWMODEL_LAYER
	root.add_child(mi)
	var mz := Marker3D.new()
	mz.name = "Muzzle"
	mz.position = Vector3(0, 0.02, -0.23)
	root.add_child(mz)
	return root


func _pose_vec(wid: StringName, key: String, def: Vector3) -> Vector3:
	var p: Dictionary = _poses.get(wid, {})
	var v: Variant = p.get(key, def)
	return v if v is Vector3 else def


func _place_flash() -> void:
	if _model == null or _flash_mesh == null:
		return
	var mz := _model.find_child("Muzzle", true, false) as Node3D
	if mz == null:
		return
	_flash_mesh.global_transform = Transform3D(mz.global_basis.orthonormalized(), mz.global_position)
	_flash_light.global_position = mz.global_position


func _update_presentation(delta: float) -> void:
	var now := _now()
	# flash
	if _flash_mesh != null and _flash_mesh.visible:
		if now >= _flash_until:
			_flash_mesh.visible = false
			_flash_light.visible = false
		else:
			_place_flash()
	# ads blend + fov
	var target_ads := 1.0 if _aiming else 0.0
	_ads_blend = lerpf(_ads_blend, target_ads, 1.0 - exp(-ADS_SPEED * delta))
	if absf(_ads_blend - target_ads) < 0.002:
		_ads_blend = target_ads
	var wid := get_active_weapon_id()
	if camera != null and is_instance_valid(camera) and camera.has_method(&"set_fov_modifier"):
		var ads_fov := 0.0
		var pd: Dictionary = _poses.get(wid, {})
		ads_fov = float(pd.get("ads_fov", -12.0))
		camera.call(&"set_fov_modifier", ads_fov * _ads_blend)
	# sprint
	var firing := (now - _last_fire_t) < 0.35
	var sprint_target := 1.0 if (_loco_speed >= 0.9 and _loco_grounded and not _loco_sliding and not _aiming and not firing and _rl.is_empty() and not _charging) else 0.0
	_sprint_blend = lerpf(_sprint_blend, sprint_target, 1.0 - exp(-9.0 * delta))
	# recoil decay
	_recoil_z = lerpf(_recoil_z, 0.0, 1.0 - exp(-14.0 * delta))
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, 1.0 - exp(-12.0 * delta))
	_raise_t = maxf(0.0, _raise_t - delta / RAISE_SEC)
	_sway = _sway.lerp(Vector2.ZERO, 1.0 - exp(-6.0 * delta))
	if _pose_pivot == null:
		return
	var rest := _pose_vec(wid, "rest", Vector3(0.22, -0.20, -0.44))
	var ads := _pose_vec(wid, "ads", rest)
	var base := rest.lerp(ads, _ads_blend)
	var damp := lerpf(1.0, 0.3, _ads_blend)
	var bob := Vector3.ZERO
	if _loco_grounded and not _loco_sliding and _loco_speed > 0.05:
		_bob_phase = fmod(_bob_phase + delta * lerpf(8.5, 13.5, clampf(_loco_speed, 0.0, 1.0)), TAU * 64.0)
		var amp := clampf(_loco_speed, 0.0, 1.2) * damp * (1.0 + _sprint_blend * 0.6)
		bob.x = cos(_bob_phase * 0.5) * 0.012 * amp
		bob.y = absf(sin(_bob_phase * 0.5)) * -0.014 * amp
	var raise_e := _raise_t * _raise_t
	var dip := 0.0
	if not _rl.is_empty():
		var tot := maxf(0.01, float(_rl.get("total", 1.0)))
		dip = sin(clampf(1.0 - float(_rl.get("remaining", 0.0)) / tot, 0.0, 1.0) * PI)
		if bool(_rl.get("single", false)):
			dip = maxf(dip, 0.6)
	var slide_roll := (deg_to_rad(-9.0) if _loco_sliding else 0.0) * damp
	var sp := _pose_vec(wid, "sprint_pos", Vector3(-0.04, -0.05, 0.03))
	var sr := _pose_vec(wid, "sprint_rot", Vector3(-12.0, 38.0, 10.0))
	var target_pos := base + bob + sp * _sprint_blend + Vector3(
		_sway.x * damp,
		_sway.y * damp - raise_e * 0.18 - dip * 0.12,
		_recoil_z + raise_e * 0.08)
	var target_rot := Vector3(
		_recoil_pitch - raise_e * 0.55 - dip * 0.35 + deg_to_rad(sr.x) * _sprint_blend,
		_sway.x * 1.4 * damp + deg_to_rad(sr.y) * _sprint_blend,
		-_sway.x * 2.2 * damp + slide_roll + dip * 0.22 + deg_to_rad(sr.z) * _sprint_blend)
	var a := 1.0 - exp(-20.0 * delta)
	_pose_pivot.position = _pose_pivot.position.lerp(target_pos, a)
	_pose_pivot.rotation = _pose_pivot.rotation.lerp(target_rot, a)
	if _scale_pivot != null:
		_scale_pivot.visible = _viewmodel_visible
	_animate_model(delta, now)


func _anim_state(now: float) -> Dictionary:
	var st := _stats(active_slot)
	var e := _entry(active_slot)
	var p := _params(st)
	var iv := _interval(st, false) if not st.is_empty() else 0.3
	var reload_t := -1.0
	if not _rl.is_empty():
		if bool(_rl.get("single", false)):
			reload_t = clampf(float(_rl.get("loaded", 0.0)) / maxf(1.0, float(_rl.get("need", 1.0))), 0.0, 1.0)
		else:
			reload_t = clampf(1.0 - float(_rl.get("remaining", 0.0)) / maxf(0.01, float(_rl.get("total", 1.0))), 0.0, 1.0)
	var bat := float(p.get("battery", p.get("fuel", 0.0)))
	var mx := float(st.get("mag", 0))
	# energy 0..1 always present: battery weapons (mag 0, e.g. tesla) use entry.energy; mag weapons (grill fuel,
	# nailer, slide rule...) use mag fraction; otherwise full.
	var energy := 1.0
	if bat > 0.0 and (mx <= 0.0 or float(e.get("energy", 0.0)) > 0.0):
		energy = float(e.get("energy", 0.0)) / bat
	elif mx > 0.0:
		energy = float(e.get("mag", 0.0)) / mx
	var heat := 0.0
	var stv: Variant = e.get("state", {})
	if stv is Dictionary:
		heat = float((stv as Dictionary).get("heat", 0.0))
	var over := 0.0
	if _charging and _fire_mode(st) == &"charge":
		var cs := maxf(0.01, float(st.get("charge_sec", p.get("charge_sec", 0.5))))
		var osec := float(p.get("overcharge_sec", 0.0))
		if osec > cs:
			over = clampf((_charge_t - cs) / (osec - cs), 0.0, 1.0)
	return {
		"fire_t": clampf((now - _last_fire_t) / maxf(0.05, iv), 0.0, 1.0),
		"reload_t": reload_t,
		"charge": get_charge_progress(),
		"heat": heat,
		"energy": clampf(energy, 0.0, 1.0),
		"equip_t": clampf((now - _equip_time) / RAISE_SEC, 0.0, 1.0),
		"firing": (now - _last_fire_t) < maxf(0.12, iv * 1.5),
		"ads": _ads_blend,
		"charges": float(e.get("charges", e.get("mag", 0.0))) if p.has("charges") else float(e.get("mag", 0.0)),
		"charges_max": float(p.get("charges", mx)),
		"mag": float(e.get("mag", 0.0)),
		"mag_size": mx,
		"overcharge": over,
		"tier": int(e.get("tier", 0)),
		"sprint": _sprint_blend,
		"alt_t": clampf((now - _last_alt_t) / 0.45, 0.0, 1.0),
		"in_flight": bool((stv as Dictionary).get("in_flight", false)) if stv is Dictionary else false,
		"cooldown_frac": _cooldown_frac(active_slot),
		"shots": _shot_count,
	}


func _cooldown_frac(s: StringName) -> float:
	var e := _entry(s)
	var cd := float(e.get("cooldown", 0.0))
	if cd <= 0.0:
		return 0.0
	var cdm := float(_cd_max.get(s, cd))
	return clampf(cd / cdm, 0.0, 1.0) if cdm > 0.0 else 0.0


func _animate_model(delta: float, now: float) -> void:
	if _model == null or not is_instance_valid(_model):
		return
	var vmf: Script = _vmf()
	if vmf == null:
		return
	vmf.call(&"animate", _model_id, _model, _anim_state(now), delta)
