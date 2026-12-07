extends Node
## PerkService — rest-stop meal / to-go perk state per peer (host-authoritative), CONTRACT §4.
## Node name "PerkService", child of World/Systems/RestStops. Created via load(path).new() by the mount.
##
## Rules (GDD §2): one active meal per player (eating again replaces/refreshes it); max 2 carried to-go items;
## to-go items are activated with host_use_to_go (clients: request_use_to_go). Timed effects, Venti crash phase,
## Chicken Armor decaying overshield, Wiley Variety random roll, Balanced Bowl immunity, Windsor aura.
##
## Stat semantics for get_stat_mult(peer, stat) (default 1.0; additive *_add stats default 0.0):
##   dmg, reload (speed), fire_rate, move_speed, sprint, jump, armor, gadget_recharge  -> >1 is better
##   revive_time, knockback, fall_dmg                                                  -> multiplier on time/damage taken (<1 better)
##   max_hp_add, air_dash_add                                                          -> additive
## Push to player: player.set_stat_modifier(&"perk", stat, value, 0.0) if present (0.0 = until PerkService changes it),
## and ALWAYS meta "perk_mods" (Dictionary stat->value) + meta "perk_immunity" (Array of StringName).

const Catalog := preload("res://gameplay/reststops/ShopCatalog.gd")

signal perks_changed(peer_id: int, summary: Dictionary)
signal perk_applied(peer_id: int, perk_id: StringName, info: Dictionary)
signal to_go_used(peer_id: int, perk_id: StringName)

const MAX_TO_GO := 2
const MOD_SOURCE := &"perk"
const MULT_DEFAULT_STATS := ["dmg", "reload", "fire_rate", "move_speed", "sprint", "jump", "revive_time", "armor",
	"knockback", "gadget_recharge", "fall_dmg"]

## peer_id -> {meal:{}, to_go:[{perk_id, charges}], active:[...], hots:[...], parties:[...], applied_mods:{}, max_hp_applied:float}
var _state: Dictionary = {}
var _clock: float = 0.0
var _rng := RandomNumberGenerator.new()
var _aura_cache: Dictionary = {}       # peer -> {stat: mult} from Windsor-style auras of nearby peers
var _aura_timer: float = 0.0
var _client_summary: Dictionary = {}   # on clients: last summary from host for the local peer
var _client_summary_time: float = 0.0
## Tests may inject a resolver: Callable(peer_id:int) -> Node
var player_resolver: Callable = Callable()

const TICK_SEC := 0.2                  # host simulation runs at 5 Hz (accumulated)
var _tick_acc: float = 0.0
var _player_cache: Dictionary = {}     # peer -> Node (validated on every use)
var _owner_applied: Dictionary = {}    # owner side: mods last pushed into the local player
var _owner_os_seen: Dictionary = {}    # owner side: overshield grant ids already forwarded
var _os_seq: int = 0


func _ready() -> void:
	_rng.randomize()
	set_physics_process(true)
	if is_inside_tree() and multiplayer != null and not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func _exit_tree() -> void:
	if is_inside_tree() and multiplayer != null and multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)
	_player_cache.clear()


func _physics_process(delta: float) -> void:
	if _is_host():
		_tick_acc += delta
		if _tick_acc >= TICK_SEC:
			var d := _tick_acc
			_tick_acc = 0.0
			host_tick(d)
	else:
		_client_summary_time += delta


func _on_peer_disconnected(peer_id: int) -> void:
	var pid := int(peer_id)
	if _state.has(pid):
		host_clear(pid)
	_state.erase(pid)
	_aura_cache.erase(pid)
	_player_cache.erase(pid)


# ================================================================== public API (host)
func can_apply_perk(peer_id: int, perk_id) -> String:
	## "" if the perk can be applied right now, else a reason ("not_stocked" unknown, "slot_full" to-go cap).
	var perk := Catalog.get_perk(perk_id)
	if perk.is_empty():
		return "not_stocked"
	if String(perk.get("kind", "meal")) == "to_go":
		var st := _peer(peer_id)
		if (st["to_go"] as Array).size() >= MAX_TO_GO:
			return "slot_full"
	return ""


func host_apply_perk(peer_id: int, perk_id) -> Dictionary:
	## Meal: replaces the active meal (refresh). To-go: adds to the carried list (max 2). -> {ok, reason, roll}
	if not _is_host():
		return {"ok": false, "reason": "not_host"}
	var pid := String(perk_id)
	var reason := can_apply_perk(peer_id, pid)
	if reason != "":
		return {"ok": false, "reason": reason}
	var perk := Catalog.get_perk(pid)
	var st := _peer(peer_id)
	var info := {"ok": true, "reason": "ok", "perk_id": pid, "kind": String(perk.get("kind", "meal")), "roll": []}
	if String(perk.get("kind", "meal")) == "meal":
		var effects: Dictionary = (perk.get("effects", {}) as Dictionary).duplicate()
		var special: Dictionary = perk.get("special", {})
		var labels: Array = []
		var n := int(special.get("variety_roll", 0))
		var options: Variant = special.get("variety_options", [])
		if n > 0 and options is Array and not options.is_empty():
			var idxs: Array = range(options.size())
			_shuffle(idxs)
			for i in range(mini(n, idxs.size())):
				var opt: Dictionary = options[idxs[i]]
				labels.append(String(opt.get("label", "")))
				var oe: Dictionary = opt.get("effects", {})
				for k in oe.keys():
					effects[k] = _combine(String(k), float(effects.get(k, _neutral(String(k)))), float(oe[k]))
		st["meal"] = {"perk_id": pid, "name": String(perk.get("name", pid)), "ends": _clock + float(perk.get("duration_sec", 300)),
			"effects": effects, "special": special.duplicate(true), "labels": labels}
		info["roll"] = labels
	else:
		var charges := int((perk.get("special", {}) as Dictionary).get("heal_charges", 1))
		(st["to_go"] as Array).append({"perk_id": pid, "charges": maxi(1, charges)})
	_refresh_auras()
	_push(peer_id)
	perk_applied.emit(peer_id, StringName(pid), info)
	return info


func host_use_to_go(peer_id: int, idx: int) -> bool:
	if not _is_host():
		return false
	var st := _peer(peer_id)
	var tg: Array = st["to_go"]
	if idx < 0 or idx >= tg.size():
		return false
	var entry: Dictionary = tg[idx]
	var pid := String(entry.get("perk_id", ""))
	var perk := Catalog.get_perk(pid)
	if perk.is_empty():
		tg.remove_at(idx)
		_push(peer_id)
		return false
	var player := _player(peer_id)
	if player != null and not _player_alive(player):
		return false
	var special: Dictionary = perk.get("special", {})
	if special.has("heal_charges"):
		var amt := float(special.get("heal_amount", 60))
		var sec := maxf(0.05, float(special.get("heal_sec", 2.0)))
		(st["hots"] as Array).append({"per_sec": amt / sec, "left": sec})
		entry["charges"] = int(entry.get("charges", 1)) - 1
		if int(entry["charges"]) <= 0:
			tg.remove_at(idx)
	else:
		tg.remove_at(idx)
		var act := {"perk_id": pid, "name": String(perk.get("name", pid)), "phase": "main",
			"ends": _clock + float(perk.get("duration_sec", 0)), "effects": (perk.get("effects", {}) as Dictionary).duplicate(),
			"crash_sec": float(special.get("crash_sec", 0.0)), "crash_effects": (special.get("crash_effects", {}) as Dictionary).duplicate(),
			"immunity": (special.get("immunity", []) as Array).duplicate()}
		if special.has("overshield"):
			act["overshield"] = _grant_overshield(player, float(special["overshield"]), float(special.get("overshield_hold_sec", 30)),
				float(special.get("overshield_decay_per_sec", 1.0)))
		if special.has("party_heal"):
			var pos := Vector3.ZERO
			if player is Node3D:
				pos = (player as Node3D).global_position
			(st["parties"] as Array).append({"pos": pos, "amount": float(special["party_heal"]), "ticks": int(special.get("party_ticks", 4)),
				"radius": float(special.get("party_radius", 8.0)), "interval": float(special.get("party_interval_sec", 1.0)), "next": _clock})
			if get_parent() != null and get_parent().has_method("spawn_pizza_slices"):
				get_parent().call("spawn_pizza_slices", pos, int(special.get("party_ticks", 4)), float(special["party_heal"]))
		if bool(special.get("cleanse_on_use", false)) and player != null:
			_cleanse(player)
		(st["active"] as Array).append(act)
	_push(peer_id)
	to_go_used.emit(peer_id, StringName(pid))
	return true


func host_clear(peer_id: int) -> void:
	## Remove every perk from a peer (e.g. player left / match reset).
	if not _state.has(peer_id):
		return
	var st: Dictionary = _state[peer_id]
	st["meal"] = {}
	(st["to_go"] as Array).clear()
	for a in st["active"]:
		_remove_overshield(_player(peer_id), a)
	(st["active"] as Array).clear()
	(st["hots"] as Array).clear()
	(st["parties"] as Array).clear()
	_push(peer_id)


func host_reset_all() -> void:
	for pid in _state.keys():
		host_clear(int(pid))


func host_tick(delta: float) -> void:
	if delta <= 0.0:
		return
	_clock += delta
	for peer_key in _state.keys():
		var peer_id := int(peer_key)
		var st: Dictionary = _state[peer_key]
		var changed := false
		var player := _player(peer_id)
		# meal expiry
		var meal: Dictionary = st["meal"]
		if not meal.is_empty() and _clock >= float(meal.get("ends", 0.0)):
			st["meal"] = {}
			changed = true
		# active to-go effects (main -> crash -> gone), overshield decay
		var act: Array = st["active"]
		var i := act.size() - 1
		while i >= 0:
			var a: Dictionary = act[i]
			if a.has("overshield"):
				_tick_overshield(player, a, delta)
			if _clock >= float(a.get("ends", 0.0)):
				if String(a.get("phase", "main")) == "main" and float(a.get("crash_sec", 0.0)) > 0.0:
					a["phase"] = "crash"
					a["effects"] = a.get("crash_effects", {})
					a["immunity"] = []
					a["ends"] = _clock + float(a["crash_sec"])
					changed = true
				elif a.has("overshield") and float((a["overshield"] as Dictionary).get("left", 0.0)) > 0.0:
					pass # keep until the overshield has decayed away
				else:
					_remove_overshield(player, a)
					act.remove_at(i)
					changed = true
			i -= 1
		# heal-over-time (Snack Stack)
		var hots: Array = st["hots"]
		i = hots.size() - 1
		while i >= 0:
			var h: Dictionary = hots[i]
			var dt := minf(delta, float(h["left"]))
			h["left"] = float(h["left"]) - dt
			_heal(player, float(h["per_sec"]) * dt)
			if float(h["left"]) <= 0.0001:
				hots.remove_at(i)
			i -= 1
		# Za Party ticks
		var parties: Array = st["parties"]
		i = parties.size() - 1
		while i >= 0:
			var pz: Dictionary = parties[i]
			while int(pz["ticks"]) > 0 and _clock >= float(pz["next"]):
				for other in _all_players():
					if other is Node3D and _player_alive(other) and (other as Node3D).global_position.distance_to(pz["pos"]) <= float(pz["radius"]):
						_heal(other, float(pz["amount"]))
				pz["ticks"] = int(pz["ticks"]) - 1
				pz["next"] = float(pz["next"]) + float(pz["interval"])
			if int(pz["ticks"]) <= 0:
				parties.remove_at(i)
			i -= 1
		if changed:
			_push(peer_id)
	# auras (Windsor) re-evaluated 4x/s
	_aura_timer -= delta
	if _aura_timer <= 0.0:
		_aura_timer = 0.25
		var before := _aura_cache.duplicate(true)
		_refresh_auras()
		if before != _aura_cache:
			for pk in _state.keys():
				_push(int(pk))
			for pk in _aura_cache.keys():
				if not _state.has(pk):
					_push(int(pk))


# ================================================================== queries (host; clients read the synced summary)
func get_active_meal(peer_id: int) -> Dictionary:
	if not _is_host() and _client_summary.has("meal"):
		return _client_summary.get("meal", {})
	if not _state.has(peer_id):
		return {}
	var m: Dictionary = _state[peer_id]["meal"]
	if m.is_empty():
		return {}
	return {"perk_id": m["perk_id"], "name": m["name"], "time_left": maxf(0.0, float(m["ends"]) - _clock),
		"effects": (m["effects"] as Dictionary).duplicate(), "labels": (m.get("labels", []) as Array).duplicate()}


func get_to_go(peer_id: int) -> Array:
	if not _is_host() and _client_summary.has("to_go"):
		return _client_summary.get("to_go", [])
	if not _state.has(peer_id):
		return []
	var out: Array = []
	for e in _state[peer_id]["to_go"]:
		var p := Catalog.get_perk(e["perk_id"])
		out.append({"perk_id": e["perk_id"], "name": String(p.get("name", e["perk_id"])), "charges": int(e.get("charges", 1))})
	return out


func get_active_effects(peer_id: int) -> Array:
	if not _is_host() and _client_summary.has("active"):
		return _client_summary.get("active", [])
	if not _state.has(peer_id):
		return []
	var out: Array = []
	for a in _state[peer_id]["active"]:
		out.append({"perk_id": a["perk_id"], "name": a["name"], "phase": a["phase"], "time_left": maxf(0.0, float(a["ends"]) - _clock)})
	return out


func get_stat_mult(peer_id: int, stat) -> float:
	var s := String(stat)
	var mods: Dictionary
	if not _is_host() and _client_summary.has("mods"):
		mods = _client_summary.get("mods", {})
	else:
		mods = _compute_mods(peer_id)
	return float(mods.get(s, _neutral(s)))


func get_all_mods(peer_id: int) -> Dictionary:
	return _compute_mods(peer_id)


func is_immune(peer_id: int, status) -> bool:
	return get_immunities(peer_id).has(StringName(status))


func get_immunities(peer_id: int) -> Array:
	if not _is_host() and _client_summary.has("immunity"):
		var arr: Array = []
		for x in _client_summary.get("immunity", []):
			arr.append(StringName(x))
		return arr
	var out: Array = []
	if _state.has(peer_id):
		for a in _state[peer_id]["active"]:
			for imm in a.get("immunity", []):
				var sn := StringName(imm)
				if not out.has(sn):
					out.append(sn)
	return out


func get_summary(peer_id: int) -> Dictionary:
	if not _is_host() and not _client_summary.is_empty():
		return _client_summary.duplicate(true)
	return {"peer_id": peer_id, "meal": get_active_meal(peer_id), "to_go": get_to_go(peer_id), "active": get_active_effects(peer_id),
		"mods": _compute_mods(peer_id), "immunity": get_immunities(peer_id).map(func(x): return String(x)), "max_to_go": MAX_TO_GO,
		"overshields": _overshield_list(peer_id)}


func _overshield_list(peer_id: int) -> Array:
	var out: Array = []
	if not _state.has(peer_id):
		return out
	for a in _state[peer_id]["active"]:
		if a.has("overshield"):
			var os: Dictionary = a["overshield"]
			out.append({"id": int(os.get("id", 0)), "amount": float(os.get("amount", 0.0)), "hold_sec": float(os.get("hold_sec", 0.0)),
				"decay_per_sec": float(os.get("decay", 1.0)), "left": float(os.get("left", 0.0)),
				"hold_left": maxf(0.0, float(os.get("hold_until", 0.0)) - _clock)})
	return out


func now() -> float:
	return _clock


# ================================================================== client requests
func request_use_to_go(idx: int) -> void:
	if multiplayer == null or multiplayer.multiplayer_peer == null:
		return
	if multiplayer.is_server():
		_rpc_use_to_go(idx)
	else:
		rpc_id(1, "_rpc_use_to_go", idx)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_use_to_go(idx: int) -> void:
	if not _is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	host_use_to_go(sender, int(idx))


@rpc("authority", "call_remote", "reliable")
func _rpc_perk_summary(summary: Dictionary) -> void:
	_client_summary = summary
	_client_summary_time = 0.0
	var pid := multiplayer.get_unique_id() if is_inside_tree() and multiplayer != null else 1
	_apply_owner_summary(pid, summary)
	perks_changed.emit(pid, summary)


## Owner side: mirror the host's modifier summary onto the LOCAL player node so owner-simulated stats
## (move_speed, sprint, jump, reload/fire_rate prediction) actually take effect on the owning client.
func _apply_owner_summary(peer_id: int, summary: Dictionary) -> void:
	var p := _player(peer_id)
	if p == null:
		return
	var mods: Dictionary = summary.get("mods", {})
	if p.has_method("set_stat_modifier"):
		var keys: Array = _owner_applied.keys()
		for k in mods.keys():
			if not keys.has(k):
				keys.append(k)
		for k in keys:
			p.call("set_stat_modifier", MOD_SOURCE, StringName(k), float(mods.get(k, _neutral(String(k)))), 0.0)
	p.set_meta("perk_mods", mods.duplicate())
	var imm: Array = []
	for x in summary.get("immunity", []):
		imm.append(StringName(String(x)))
	p.set_meta("perk_immunity", imm)
	_owner_applied = mods.duplicate()
	for os in summary.get("overshields", []):
		if not (os is Dictionary):
			continue
		var gid := int(os.get("id", 0))
		if gid <= 0 or _owner_os_seen.has(gid):
			continue
		_owner_os_seen[gid] = true
		if p.has_method("add_overshield"):
			p.call("add_overshield", float(os.get("amount", 0.0)), float(os.get("hold_sec", 0.0)), float(os.get("decay_per_sec", 1.0)))


# ================================================================== internals
func _is_host() -> bool:
	if not is_inside_tree():
		return true
	var mp := multiplayer
	if mp == null or mp.multiplayer_peer == null:
		return true
	return mp.is_server()


func _peer(peer_id: int) -> Dictionary:
	if not _state.has(peer_id):
		_state[peer_id] = {"meal": {}, "to_go": [], "active": [], "hots": [], "parties": [], "applied_mods": {}, "max_hp_applied": 0.0}
	return _state[peer_id]


func _neutral(stat: String) -> float:
	return 0.0 if stat.ends_with("_add") else 1.0


func _combine(stat: String, a: float, b: float) -> float:
	return a + b if stat.ends_with("_add") else a * b


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = t


func _compute_mods(peer_id: int) -> Dictionary:
	var out := {}
	if _state.has(peer_id):
		var st: Dictionary = _state[peer_id]
		var meal: Dictionary = st["meal"]
		if not meal.is_empty() and _clock < float(meal.get("ends", 0.0)):
			for k in (meal["effects"] as Dictionary).keys():
				out[k] = _combine(String(k), float(out.get(k, _neutral(String(k)))), float(meal["effects"][k]))
		for a in st["active"]:
			var eff: Dictionary = a.get("effects", {})
			for k in eff.keys():
				out[k] = _combine(String(k), float(out.get(k, _neutral(String(k)))), float(eff[k]))
	var aura: Dictionary = _aura_cache.get(peer_id, {})
	for k in aura.keys():
		out[k] = _combine(String(k), float(out.get(k, _neutral(String(k)))), float(aura[k]))
	return out


func _refresh_auras() -> void:
	## Windsor Cozy style: holders with special.aura_radius grant aura_effects to every player within radius.
	_aura_cache = {}
	var holders: Array = []
	for pk in _state.keys():
		var meal: Dictionary = _state[pk]["meal"]
		if meal.is_empty() or _clock >= float(meal.get("ends", 0.0)):
			continue
		var sp: Dictionary = meal.get("special", {})
		if float(sp.get("aura_radius", 0.0)) > 0.0:
			holders.append({"peer": int(pk), "radius": float(sp["aura_radius"]), "effects": sp.get("aura_effects", {}),
				"self": bool(sp.get("aura_includes_self", true))})
	if holders.is_empty():
		return
	var players := _all_players()
	for h in holders:
		var src := _player(int(h["peer"]))
		var src_pos: Variant = (src as Node3D).global_position if src is Node3D else null
		for p in players:
			var pid := _peer_id_of(p)
			if pid == int(h["peer"]):
				if not bool(h["self"]):
					continue
			elif src_pos == null or not (p is Node3D) or (p as Node3D).global_position.distance_to(src_pos) > float(h["radius"]):
				continue
			var cur: Dictionary = _aura_cache.get(pid, {})
			for k in (h["effects"] as Dictionary).keys():
				# auras from several holders don't stack: keep the strongest
				cur[k] = maxf(float(cur.get(k, _neutral(String(k)))), float(h["effects"][k]))
			_aura_cache[pid] = cur
		if not _aura_cache.has(int(h["peer"])) and bool(h["self"]):
			_aura_cache[int(h["peer"])] = (h["effects"] as Dictionary).duplicate()


func _push(peer_id: int) -> void:
	var player := _player(peer_id)
	var mods := _compute_mods(peer_id)
	var st := _peer(peer_id)
	if player != null:
		var prev: Dictionary = st.get("applied_mods", {})
		if player.has_method("set_stat_modifier"):
			var keys: Array = prev.keys()
			for k in mods.keys():
				if not keys.has(k):
					keys.append(k)
			for k in keys:
				player.call("set_stat_modifier", MOD_SOURCE, StringName(k), float(mods.get(k, _neutral(String(k)))), 0.0)
		else:
			# Fallback: apply max_hp_add directly (tracked so it is reverted exactly).
			var want := float(mods.get("max_hp_add", 0.0))
			var had := float(st.get("max_hp_applied", 0.0))
			if want != had and "max_hp" in player:
				player.set("max_hp", float(player.get("max_hp")) + (want - had))
				if "hp" in player:
					if want > had:
						player.set("hp", float(player.get("hp")) + (want - had))
					else:
						player.set("hp", minf(float(player.get("hp")), float(player.get("max_hp"))))
				st["max_hp_applied"] = want
		player.set_meta("perk_mods", mods.duplicate())
		var imm: Array = get_immunities(peer_id)
		player.set_meta("perk_immunity", imm)
		st["applied_mods"] = mods.duplicate()
	var summary := get_summary(peer_id)
	perks_changed.emit(peer_id, summary)
	_send_summary(peer_id, summary)


func _send_summary(peer_id: int, summary: Dictionary) -> void:
	if not is_inside_tree():
		return
	var mp := multiplayer
	if mp == null or mp.multiplayer_peer == null or not mp.is_server():
		return
	if peer_id == mp.get_unique_id():
		_client_summary = summary
		return
	if peer_id in mp.get_peers():
		rpc_id(peer_id, "_rpc_perk_summary", summary)


func _grant_overshield(player: Node, amount: float, hold: float, decay: float) -> Dictionary:
	_os_seq += 1
	var os := {"id": _os_seq, "amount": amount, "left": amount, "hold_until": _clock + hold, "hold_sec": hold, "decay": decay,
		"native": false}
	if player == null:
		return os
	if player.has_method("add_overshield"):
		player.call("add_overshield", amount, hold, decay)
		os["native"] = true
		os["left"] = 0.0
		return os
	if "max_shield" in player and "shield" in player:
		player.set("max_shield", float(player.get("max_shield")) + amount)
		player.set("shield", float(player.get("shield")) + amount)
	elif player.has_method("add_shield"):
		player.call("add_shield", amount)
	return os


func _tick_overshield(player: Node, a: Dictionary, delta: float) -> void:
	var os: Dictionary = a["overshield"]
	if bool(os.get("native", false)) or float(os.get("left", 0.0)) <= 0.0:
		return
	if _clock < float(os["hold_until"]):
		return
	# only decay for the part of this tick that lies past the hold window
	var dt := minf(delta, _clock - float(os["hold_until"]))
	var dec := minf(float(os["left"]), float(os["decay"]) * dt)
	os["left"] = float(os["left"]) - dec
	if player != null and "max_shield" in player and "shield" in player:
		player.set("max_shield", float(player.get("max_shield")) - dec)
		player.set("shield", minf(float(player.get("shield")), float(player.get("max_shield"))))


func _remove_overshield(player: Node, a: Dictionary) -> void:
	if not a.has("overshield"):
		return
	var os: Dictionary = a["overshield"]
	var left := float(os.get("left", 0.0))
	if left > 0.0 and not bool(os.get("native", false)) and player != null and "max_shield" in player and "shield" in player:
		player.set("max_shield", float(player.get("max_shield")) - left)
		player.set("shield", minf(float(player.get("shield")), float(player.get("max_shield"))))
	os["left"] = 0.0


func _heal(player: Node, amount: float) -> void:
	if player == null or amount <= 0.0:
		return
	if player.has_method("heal"):
		player.call("heal", amount)
	elif "hp" in player:
		var mx := float(player.get("max_hp")) if "max_hp" in player else 100.0
		player.set("hp", minf(mx, float(player.get("hp")) + amount))


func _cleanse(player: Node) -> void:
	if player.has_method("cleanse_status"):
		player.call("cleanse_status")
	elif player.has_method("clear_status_effects"):
		player.call("clear_status_effects")
	for m in ["pve_slow_until", "pve_burn_until", "pve_stun_until", "pve_overwhelmed_until"]:
		if player.has_meta(m):
			player.remove_meta(m)


func _player_alive(p: Node) -> bool:
	if p.has_method("is_alive"):
		return bool(p.call("is_alive"))
	if "life_state" in p:
		return int(p.get("life_state")) == 0
	return true


func _peer_id_of(p: Node) -> int:
	if "peer_id" in p and int(p.get("peer_id")) > 0:
		return int(p.get("peer_id"))
	if String(p.name).is_valid_int():
		return String(p.name).to_int()
	return 1


func _all_players() -> Array:
	var out: Array = []
	if is_inside_tree():
		for p in get_tree().get_nodes_in_group("player"):
			out.append(p)
	return out


func _player(peer_id: int) -> Node:
	if player_resolver.is_valid():
		return player_resolver.call(peer_id)
	var c: Variant = _player_cache.get(peer_id, null)
	if c != null and is_instance_valid(c) and (c as Node).is_inside_tree():
		return c
	_player_cache.erase(peer_id)
	var n := _lookup_player(peer_id)
	if n != null:
		_player_cache[peer_id] = n
	return n


func _lookup_player(peer_id: int) -> Node:
	var sys := get_parent()
	if sys != null and sys.has_method("get_player_node"):
		var n: Variant = sys.call("get_player_node", peer_id)
		if n is Node:
			return n
	if not is_inside_tree():
		return null
	var root := get_tree().current_scene
	if root != null:
		var n2 := root.get_node_or_null("Players/%d" % peer_id)
		if n2 != null:
			return n2
	for p in get_tree().get_nodes_in_group("player"):
		if _peer_id_of(p) == peer_id:
			return p
	return null
