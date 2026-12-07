extends Node
## ShopService — the ONLY place Boiler Bucks are spent (CONTRACT §4). Host-authoritative purchases.
## Node name "ShopService", child of World/Systems/RestStops (RestStopSystem). Created via load(path).new().
##
## Client:  request_purchase(stop_id, item_id, opts)  ->  rpc_id(1, "_rpc_purchase", ...)  (any_peer, call_local, reliable)
##          purchase_result(peer_id, item_id, ok, reason, new_balance) is emitted on the buying peer.
##          request_shop_state(stop_id) -> shop_state_received(stop_id, state)  (Chef's Choice roll, prices, balance)
## Host:    host_try_purchase(peer_id, stop_id, item_id, opts) -> {ok, reason, price, balance, item_id, message}
##          get_price / get_balance / host_spend / host_grant
## opts keys: tier:int (weapons), slot:StringName / weapon_id (mods, upgrades, gadget slot), target_peer:int (respawn),
##            mod_id / mod_index (reroll)
## Never trusts client price/balance: everything is recomputed here from ShopCatalog + live player state.

const Catalog := preload("res://gameplay/reststops/ShopCatalog.gd")

signal purchase_result(peer_id: int, item_id: StringName, ok: bool, reason: String, new_balance: int)
signal shop_state_received(stop_id: StringName, state: Dictionary)
signal purchase_applied(peer_id: int, stop_id: StringName, item_id: StringName, price: int)   # host only

const VISIT_TIMEOUT_SEC := 45.0        # Chef's Choice rerolls on a new visit (shop reopened after this long)
const PURCHASE_COOLDOWN_SEC := 0.15    # per-peer spam guard (default for purchase_cooldown_sec)
const MAX_SHOP_DISTANCE := 25.0        # metres from RestStop.get_safe_center()
const WEAPON_SLOTS := ["primary", "secondary", "heavy", "melee", "gadget1", "gadget2"]

var _ledger: Dictionary = {}               # fallback BB per peer when no Match API and no player node
var _purchases: Dictionary = {}            # peer -> {item_id: count} (per match)
var _chef: Dictionary = {}                 # "peer|stop" -> {item_id, weapon_id, tier, t}
var _last_purchase_t: Dictionary = {}      # peer -> sec
var _client_balance: int = -1
var _rng := RandomNumberGenerator.new()
## Tests may inject a resolver: Callable(peer_id:int) -> Node
var player_resolver: Callable = Callable()
## Set by tests / tools only: allow purchases when no RestStopSystem parent exists (stop treated as open).
var allow_without_system: bool = false
var purchase_cooldown_sec: float = PURCHASE_COOLDOWN_SEC
## Buyer must be within this many metres of the stop's safe center (reason "too_far").
var max_shop_distance: float = MAX_SHOP_DISTANCE


func _ready() -> void:
	_rng.randomize()
	if is_inside_tree() and multiplayer != null and not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func _exit_tree() -> void:
	if is_inside_tree() and multiplayer != null and multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)
	Catalog.clear_cache()


# ================================================================== client side
func request_purchase(stop_id, item_id, opts: Dictionary = {}) -> void:
	var mp := multiplayer if is_inside_tree() else null
	if mp == null or mp.multiplayer_peer == null:
		_rpc_purchase(String(stop_id), String(item_id), opts)
		return
	rpc_id(1, "_rpc_purchase", String(stop_id), String(item_id), _sanitize_opts(opts))


func request_shop_state(stop_id) -> void:
	var mp := multiplayer if is_inside_tree() else null
	if mp == null or mp.multiplayer_peer == null:
		_rpc_shop_state_request(String(stop_id))
		return
	rpc_id(1, "_rpc_shop_state_request", String(stop_id))


func get_cached_balance() -> int:
	return _client_balance


@rpc("any_peer", "call_local", "reliable")
func _rpc_purchase(stop_id: String, item_id: String, opts: Dictionary) -> void:
	if not _is_host():
		return
	var sender := _sender_id()
	var res := host_try_purchase(sender, StringName(stop_id), StringName(item_id), _sanitize_opts(opts))
	_send_result(sender, String(res.get("item_id", item_id)), bool(res.get("ok", false)), String(res.get("reason", "failed")),
		int(res.get("balance", 0)))


@rpc("authority", "call_remote", "reliable")
func _rpc_purchase_result(item_id: String, ok: bool, reason: String, new_balance: int) -> void:
	_client_balance = new_balance
	var me := multiplayer.get_unique_id() if is_inside_tree() and multiplayer != null else 1
	_play_ui(ok)
	purchase_result.emit(me, StringName(item_id), ok, reason, new_balance)


@rpc("any_peer", "call_local", "reliable")
func _rpc_shop_state_request(stop_id: String) -> void:
	if not _is_host():
		return
	var sender := _sender_id()
	var st := host_get_shop_state(sender, StringName(stop_id), true)
	if _is_local_peer(sender):
		shop_state_received.emit(StringName(stop_id), st)
	else:
		rpc_id(sender, "_rpc_shop_state", stop_id, st)


@rpc("authority", "call_remote", "reliable")
func _rpc_shop_state(stop_id: String, state: Dictionary) -> void:
	_client_balance = int(state.get("balance", _client_balance))
	shop_state_received.emit(StringName(stop_id), state)


func _send_result(peer_id: int, item_id: String, ok: bool, reason: String, balance: int) -> void:
	if _is_local_peer(peer_id):
		_client_balance = balance
		_play_ui(ok)
		purchase_result.emit(peer_id, StringName(item_id), ok, reason, balance)
	elif is_inside_tree() and multiplayer != null and peer_id in multiplayer.get_peers():
		rpc_id(peer_id, "_rpc_purchase_result", item_id, ok, reason, balance)


# ================================================================== host side
func host_get_shop_state(peer_id: int, stop_id: StringName, begin_visit: bool = false) -> Dictionary:
	var sid := String(stop_id)
	if begin_visit:
		host_begin_visit(peer_id, sid)
	var prices := {}
	for id in Catalog.stock_for_stop(sid, true):
		var p := get_price(sid, id, peer_id)
		if p >= 0:
			prices[id] = p
	var chef: Dictionary = _get_chef(peer_id, sid)
	var chef_view := {}
	if not chef.is_empty():
		chef_view = {"item_id": chef["item_id"], "weapon_id": chef["weapon_id"], "tier": chef["tier"],
			"tier_name": Catalog.rarity_name(int(chef["tier"])), "price": get_price(sid, Catalog.CHEF_CHOICE_ID, peer_id)}
	return {"stop_id": sid, "open": _stop_open(_stop_node(sid), sid), "balance": get_balance(peer_id), "prices": prices,
		"chef_choice": chef_view, "max_tier": Catalog.max_tier_for_stop(sid, _stop_data(sid))}


func host_begin_visit(peer_id: int, stop_id) -> void:
	## Rerolls Wiley's Chef's Choice for this peer when the last visit is older than VISIT_TIMEOUT_SEC.
	var sid := String(stop_id)
	if not Catalog.is_chef_stop(sid):
		return
	var key := "%d|%s" % [peer_id, sid]
	var now := _now()
	var cur: Dictionary = _chef.get(key, {})
	if cur.is_empty() or now - float(cur.get("t", -1e9)) > VISIT_TIMEOUT_SEC or bool(cur.get("bought", false)):
		var roll := Catalog.roll_chef_choice(_rng, sid)
		if not roll.is_empty():
			roll["t"] = now
			_chef[key] = roll
	else:
		cur["t"] = now


func host_set_chef_choice(peer_id: int, stop_id, item_id, tier: int) -> void:
	## Test/dev hook: force a Chef's Choice roll.
	var it := Catalog.get_item(item_id)
	_chef["%d|%s" % [peer_id, String(stop_id)]] = {"item_id": Catalog.resolve_id(item_id),
		"weapon_id": String(it.get("weapon_id", item_id)), "tier": tier, "t": _now()}


func get_chef_choice(peer_id: int, stop_id) -> Dictionary:
	return _get_chef(peer_id, String(stop_id)).duplicate()


func _get_chef(peer_id: int, sid: String) -> Dictionary:
	if not Catalog.is_chef_stop(sid):
		return {}
	return _chef.get("%d|%s" % [peer_id, sid], {})


func get_price(stop_id, item_id, peer_id: int = 0, opts: Dictionary = {}) -> int:
	## Server-side price incl. rarity multiplier, stop discount and the peer's Chef's Choice. -1 = unknown item.
	var sid := String(stop_id)
	var o := opts.duplicate()
	var id := Catalog.resolve_id(item_id)
	if id == "upgrade_tier" and not o.has("from_tier") and peer_id > 0:
		var p := _player(peer_id)
		if p != null:
			var slot := _resolve_weapon_slot(p, o)
			if slot != "":
				o["from_tier"] = int(_slot_entry(p, slot).get("tier", 0))
	var ctx := {"stop_data": _stop_data(sid)}
	var chef := _get_chef(peer_id if peer_id > 0 else _local_peer(), sid)
	if not chef.is_empty():
		ctx["chef_choice"] = chef
	return Catalog.compute_price(sid, id, o, ctx)


func get_balance(peer_id) -> int:
	var pid := int(peer_id)
	var m := _bb_authority()
	if m != null and (_is_host() or _player(pid) == null):
		for fn in ["get_bb", "get_balance", "get_boiler_bucks"]:
			if m.has_method(fn):
				return int(m.call(fn, pid))
	var p := _player(pid)
	if p != null and "boiler_bucks" in p:
		return int(p.get("boiler_bucks"))
	if not _is_host() and _client_balance >= 0:
		return _client_balance
	return int(_ledger.get(pid, 0))


func host_spend(peer_id, amount, reason = "") -> bool:
	var pid := int(peer_id)
	var amt := int(amount)
	if amt <= 0:
		return true
	if not _is_host():
		return false
	var m := _bb_authority()
	if m != null:
		for fn in ["try_spend_bb", "try_spend", "spend_bb"]:
			if m.has_method(fn):
				return bool(_call_flex(m, fn, [pid, amt, String(reason)]))
	var p := _player(pid)
	if p != null and "boiler_bucks" in p:
		var bal := int(p.get("boiler_bucks"))
		if bal < amt:
			return false
		if p.has_method("add_boiler_bucks"):
			p.call("add_boiler_bucks", -amt)
			if int(p.get("boiler_bucks")) == bal:   # client-side no-op or failed; enforce on host
				p.set("boiler_bucks", bal - amt)
				_emit_currency(pid, bal - amt)
		else:
			p.set("boiler_bucks", bal - amt)
			_emit_currency(pid, bal - amt)
		return true
	var lb := int(_ledger.get(pid, 0))
	if lb < amt:
		return false
	_ledger[pid] = lb - amt
	_emit_currency(pid, lb - amt)
	return true


func host_grant(peer_id, amount, reason = "") -> void:
	var pid := int(peer_id)
	var amt := int(amount)
	if amt == 0 or not _is_host():
		return
	var m := _bb_authority()
	if m != null:
		for fn in ["add_bb", "grant_bb", "add_boiler_bucks"]:
			if m.has_method(fn):
				_call_flex(m, fn, [pid, amt, String(reason)])
				return
	var p := _player(pid)
	if p != null and "boiler_bucks" in p:
		var bal := int(p.get("boiler_bucks"))
		if p.has_method("add_boiler_bucks"):
			p.call("add_boiler_bucks", amt)
			if int(p.get("boiler_bucks")) == bal:
				p.set("boiler_bucks", bal + amt)
				_emit_currency(pid, bal + amt)
		else:
			p.set("boiler_bucks", bal + amt)
			_emit_currency(pid, bal + amt)
		return
	_ledger[pid] = int(_ledger.get(pid, 0)) + amt
	_emit_currency(pid, int(_ledger[pid]))


func host_reset_match() -> void:
	_purchases.clear()
	_chef.clear()


## Drop all per-peer state when a peer leaves (ids are not reused by ENet within a session).
func _on_peer_disconnected(peer_id: int) -> void:
	var pid := int(peer_id)
	_purchases.erase(pid)
	_last_purchase_t.erase(pid)
	_ledger.erase(pid)
	var prefix := "%d|" % pid
	for k in _chef.keys():
		if String(k).begins_with(prefix):
			_chef.erase(k)


func _too_far(player: Node, stop: Node) -> bool:
	## Proximity gate: the buyer must stand within max_shop_distance of the stop's safe center.
	if stop == null or not (player is Node3D) or not (player as Node3D).is_inside_tree():
		return false
	var c: Variant = null
	if stop.has_method("get_safe_center"):
		c = stop.call("get_safe_center")
	elif stop is Node3D and (stop as Node3D).is_inside_tree():
		c = (stop as Node3D).global_position
	if not (c is Vector3):
		return false
	return (player as Node3D).global_position.distance_to(c) > max_shop_distance


func purchase_count(peer_id: int, item_id) -> int:
	var d: Dictionary = _purchases.get(peer_id, {})
	return int(d.get(Catalog.resolve_id(item_id), 0))


func host_try_purchase(peer_id: int, stop_id: StringName, item_id: StringName, opts: Dictionary = {}) -> Dictionary:
	var sid := String(stop_id)
	var id := Catalog.resolve_id(item_id)
	var res := {"ok": false, "reason": "failed", "price": 0, "balance": 0, "item_id": id}
	if not _is_host():
		return _fail(res, "not_host", peer_id)
	# 1. stop exists & shop available
	var stop := _stop_node(sid)
	var sys := _system()
	if sys == null and not allow_without_system:
		return _fail(res, "closed", peer_id)
	if sys != null and stop == null:
		return _fail(res, "closed", peer_id)
	if not _stop_open(stop, sid):
		return _fail(res, "closed", peer_id)
	var stop_data := _stop_data(sid)
	# 2. player exists & alive
	var player := _player(peer_id)
	if player == null or not _alive(player):
		return _fail(res, "dead", peer_id)
	if _too_far(player, stop):
		return _fail(res, "too_far", peer_id)
	# 3. stocked
	var chef := _get_chef(peer_id, sid)
	var buy_tier := int(opts.get("tier", 0))
	if id == Catalog.CHEF_CHOICE_ID:
		if chef.is_empty():
			host_begin_visit(peer_id, sid)
			chef = _get_chef(peer_id, sid)
		if chef.is_empty():
			return _fail(res, "not_stocked", peer_id)
	elif not Catalog.is_stocked(sid, id, stop_data):
		# The chef's weapon itself is buyable at its rolled tier even if not in the weapons list.
		if chef.is_empty() or String(chef.get("item_id", "")) != id or int(chef.get("tier", -1)) != buy_tier:
			return _fail(res, "not_stocked", peer_id)
	var item := Catalog.get_item(id if id != Catalog.CHEF_CHOICE_ID else String(chef["item_id"]))
	if item.is_empty():
		return _fail(res, "not_stocked", peer_id)
	if _now() - float(_last_purchase_t.get(peer_id, -1e9)) < purchase_cooldown_sec:
		return _fail(res, "cooldown", peer_id)
	var limit := int(item.get("limit_per_match", 0))
	if limit > 0 and purchase_count(peer_id, item.get("id", id)) >= limit:
		return _fail(res, "limit", peer_id)
	# 4. build the order (pre-validate effect so a failed effect never costs money)
	var order := opts.duplicate()
	if id == Catalog.CHEF_CHOICE_ID:
		order["tier"] = int(chef.get("tier", 2))
	var pre := _prevalidate(peer_id, player, item, order, stop)
	if pre != "":
		return _fail(res, pre, peer_id)
	# Tier cap: clients can't order above the stop's max tier (Chef's Choice keeps its rolled tier).
	if String((item.get("effect", {}) as Dictionary).get("type", "")) == "weapon" and bool(item.get("tierable", false)):
		var is_chef_buy := id == Catalog.CHEF_CHOICE_ID or (not chef.is_empty()
			and String(chef.get("item_id", "")) == String(item.get("id", "")) and int(chef.get("tier", -1)) == buy_tier)
		if not is_chef_buy:
			order["tier"] = mini(int(order.get("tier", 0)), Catalog.max_tier_for_stop(sid, stop_data))
	# 5. price (server-side only)
	var price := get_price(sid, id, peer_id, order)
	if price < 0:
		return _fail(res, "not_stocked", peer_id)
	res["price"] = price
	var bal := get_balance(peer_id)
	if bal < price:
		res["balance"] = bal
		return _fail(res, "insufficient_funds", peer_id)
	# 6. charge FIRST, then apply; an effect that fails afterwards is refunded (internal refund, not a payout)
	var item_key := String(item.get("id", id))
	var eff_type := String((item.get("effect", {}) as Dictionary).get("type", ""))
	if eff_type == "respawn_teammate" and sys != null and sys.has_method("host_respawn_teammate"):
		# Single respawn path (core): it enforces RESPAWN_PAYER_RADIUS, captured stop, dead target and charges itself.
		var rr: Variant = sys.call("host_respawn_teammate", peer_id, int(order.get("target_peer", 0)), StringName(sid), true)
		if not (rr is Dictionary and bool(rr.get("ok", false))):
			return _fail(res, String(rr.get("reason", "failed")) if rr is Dictionary else "failed", peer_id)
		var consts: Dictionary = sys.get_script().get_script_constant_map() if sys.get_script() != null else {}
		price = int(consts.get("RESPAWN_COST", price))
		res["price"] = price
	else:
		if not host_spend(peer_id, price, "shop:%s:%s" % [sid, item_key]):
			return _fail(res, "insufficient_funds", peer_id)
		var applied := _apply(peer_id, player, item, order, stop, sid)
		if applied != "":
			host_grant(peer_id, price, "refund:shop:%s:%s" % [sid, item_key])
			return _fail(res, applied, peer_id)
	_last_purchase_t[peer_id] = _now()
	var counts: Dictionary = _purchases.get(peer_id, {})
	counts[String(item.get("id", id))] = int(counts.get(String(item.get("id", id)), 0)) + 1
	_purchases[peer_id] = counts
	if id == Catalog.CHEF_CHOICE_ID or (not chef.is_empty() and String(chef.get("item_id", "")) == String(item.get("id", ""))
			and int(chef.get("tier", -1)) == int(order.get("tier", 0))):
		chef["bought"] = true
	res["ok"] = true
	res["reason"] = "ok"
	res["balance"] = get_balance(peer_id)
	res["message"] = Catalog.reason_text("ok")
	purchase_applied.emit(peer_id, StringName(sid), StringName(String(item.get("id", id))), price)
	return res


func _fail(res: Dictionary, reason: String, peer_id: int) -> Dictionary:
	res["ok"] = false
	res["reason"] = reason
	res["message"] = Catalog.reason_text(reason)
	if not res.has("balance") or int(res["balance"]) == 0:
		res["balance"] = get_balance(peer_id)
	return res


# ================================================================== effects
func _prevalidate(peer_id: int, player: Node, item: Dictionary, order: Dictionary, stop: Node) -> String:
	var eff: Dictionary = item.get("effect", {})
	var t := String(eff.get("type", ""))
	match t:
		"weapon":
			var slot := _weapon_target_slot(player, item, order)
			if slot == "":
				return "slot_full"
			order["slot"] = slot
			if bool(item.get("tierable", false)):
				order["tier"] = clampi(int(order.get("tier", 0)), 0, Catalog.tier_count() - 1)
			else:
				order["tier"] = 0
		"perk":
			var ps := _perk_service()
			if ps == null:
				return "failed"
			var r := String(ps.call("can_apply_perk", peer_id, String(eff.get("perk_id", item.get("id", "")))))
			if r != "":
				return r
		"consumable":
			var cid := String(eff.get("consumable", item.get("id", "")))
			var mx := int(eff.get("max_carry", 99))
			if _consumable_count(player, cid) >= mx:
				return "slot_full"
		"shield":
			if "shield" in player and "max_shield" in player and float(player.get("shield")) >= float(player.get("max_shield")) - 0.5:
				return "full"
		"mod":
			var slot := _resolve_weapon_slot(player, order)
			if slot == "" or String(_slot_entry(player, slot).get("id", "")) == "":
				return "no_weapon"
			order["slot"] = slot
			var entry := _slot_entry(player, slot)
			var mod := Catalog.get_mod(eff.get("mod_id", ""))
			var cat := String(mod.get("category", ""))
			var mods: Array = entry.get("mods", [])
			var same_cat := false
			for m in mods:
				if String(Catalog.get_mod(_mod_entry_id(m)).get("category", "")) == cat:
					same_cat = true
			if not same_cat and mods.size() >= Catalog.mod_slots_for_tier(int(entry.get("tier", 0))):
				return "slot_full"
		"mod_reroll":
			var slot := _resolve_weapon_slot(player, order)
			if slot == "" or (_slot_entry(player, slot).get("mods", []) as Array).is_empty():
				return "no_weapon"
			order["slot"] = slot
		"upgrade_tier":
			var slot := _resolve_weapon_slot(player, order)
			if slot == "" or String(_slot_entry(player, slot).get("id", "")) == "":
				return "no_weapon"
			var ft := int(_slot_entry(player, slot).get("tier", 0))
			if Catalog.upgrade_rule(ft).is_empty():
				return "max_tier"
			order["slot"] = slot
			order["from_tier"] = ft
		"respawn_teammate":
			var target := _respawn_target(peer_id, order)
			if target == null:
				return "no_target"
			order["target_peer"] = _peer_id_of(target)
		"citybus":
			return "use_citybus"   # fare is charged by CityBus.host_travel; never sell it here
		"self_revive", "ammo", "equipment":
			pass
		_:
			return "invalid"
	return ""


func _apply(peer_id: int, player: Node, item: Dictionary, order: Dictionary, stop: Node, sid: String) -> String:
	var eff: Dictionary = item.get("effect", {})
	match String(eff.get("type", "")):
		"weapon":
			return "" if _give_weapon(player, item, order) else "failed"
		"perk":
			var ps := _perk_service()
			var r: Variant = ps.call("host_apply_perk", peer_id, String(eff.get("perk_id", item.get("id", ""))))
			if r is Dictionary and bool(r.get("ok", false)):
				return ""
			return String(r.get("reason", "failed")) if r is Dictionary else "failed"
		"consumable":
			var cid := String(eff.get("consumable", item.get("id", "")))
			var n := int(eff.get("count", 1))
			var mx := int(eff.get("max_carry", 99))
			if player.has_method("add_consumable"):
				player.call("add_consumable", StringName(cid), n)
			else:
				var c: Dictionary = player.get_meta("consumables", {})
				c[cid] = mini(mx, int(c.get(cid, 0)) + n)
				player.set_meta("consumables", c)
			return ""
		"self_revive":
			var n := int(eff.get("count", 1))
			if "self_revives_left" in player:
				player.set("self_revives_left", int(player.get("self_revives_left")) + n)
			elif player.has_method("add_self_revive"):
				player.call("add_self_revive", n)
			else:
				player.set_meta("self_revives_bonus", int(player.get_meta("self_revives_bonus", 0)) + n)
			return ""
		"ammo":
			_refill_ammo(player, eff)
			return ""
		"shield":
			var amt := float(eff.get("amount", -1))
			if "max_shield" in player and "shield" in player:
				var need := float(player.get("max_shield")) - float(player.get("shield"))
				if amt < 0.0 or amt > need:
					amt = need
			elif amt < 0.0:
				amt = 100.0
			if player.has_method("add_shield"):
				player.call("add_shield", amt)
			elif "shield" in player:
				player.set("shield", float(player.get("shield")) + amt)
			return ""
		"equipment":
			var eid := String(eff.get("equip_id", item.get("id", "")))
			if player.has_method("give_equipment"):
				player.call("give_equipment", StringName(eid), eff.duplicate())
			else:
				var e: Dictionary = player.get_meta("equipment", {})
				e[eid] = eff.duplicate()
				player.set_meta("equipment", e)
			return ""
		"mod":
			return "" if _apply_mod(player, String(eff.get("mod_id", "")), String(order["slot"])) else "slot_full"
		"mod_reroll":
			return "" if _reroll_mod(player, String(order["slot"]), order) else "no_weapon"
		"upgrade_tier":
			return "" if _upgrade(player, String(order["slot"])) else "max_tier"
		"respawn_teammate":
			# Fallback only (no RestStopSystem.host_respawn_teammate): respawn via the Player API, never raw writes.
			var target := _player(int(order.get("target_peer", 0)))
			if target == null or not target.has_method("respawn_at"):
				return "no_target"
			target.call("respawn_at", _respawn_xform(stop, player))
			return ""
	return "invalid"


func _give_weapon(player: Node, item: Dictionary, order: Dictionary) -> bool:
	var wid := StringName(String(item.get("weapon_id", item.get("id", ""))))
	var slot := StringName(String(order.get("slot", item.get("slot", "primary"))))
	var tier := int(order.get("tier", 0))
	var eff: Dictionary = item.get("effect", {})
	var rig := _rig(player)
	var same_gadget := String(slot).begins_with("gadget") and String(_slot_entry(player, String(slot)).get("id", "")) == String(wid)
	if rig != null:
		if same_gadget:
			var n := int(eff.get("add_charges", item.get("qty", 1)))
			if rig.has_method("add_charges"):
				rig.call("add_charges", slot, n)
				return true
			if rig.has_method("refill_slot"):
				rig.call("refill_slot", slot, 1.0)
				return true
		if rig.has_method("give_weapon"):
			var argc := _argc(rig, "give_weapon")
			var r: Variant
			if argc == 2:
				r = rig.call("give_weapon", wid, tier)
			else:
				r = rig.call("give_weapon", slot, wid, tier)
			if r == null or bool(r):
				_write_skin(player, wid, item)
				return true
			return false
	if player.has_method("give_weapon"):
		var argc2 := _argc(player, "give_weapon")
		var r2: Variant = player.call("give_weapon", wid, tier) if argc2 == 2 else player.call("give_weapon", slot, wid, tier)
		return r2 == null or bool(r2)
	# Fallback: write the loadout dictionary directly.
	var lo: Dictionary = {}
	if "loadout" in player and player.get("loadout") is Dictionary:
		lo = player.get("loadout")
	else:
		lo = player.get_meta("loadout", {})
	var prev: Dictionary = lo.get(String(slot), {})
	if same_gadget:
		prev["charges"] = int(prev.get("charges", 0)) + int(eff.get("add_charges", 1))
		lo[String(slot)] = prev
	elif String(prev.get("id", "")) == String(wid):
		# duplicate: take the higher tier, or level up by one (cap Junior) like a duplicate pickup (GDD §1)
		var cur := int(prev.get("tier", 0))
		if tier > cur:
			prev["tier"] = tier
		elif cur < 2:
			prev["tier"] = cur + 1
		lo[String(slot)] = prev
	else:
		lo[String(slot)] = {"id": String(wid), "tier": tier, "mods": []}
	if "loadout" in player:
		player.set("loadout", lo)
	else:
		player.set_meta("loadout", lo)
	_write_skin(player, wid, item)
	return true


func _write_skin(player: Node, wid: Variant, item: Dictionary) -> void:
	# Contract (Weapons): weapon_skins is keyed by weapon id, not slot.
	if item.has("skin"):
		var skins: Dictionary = player.get_meta("weapon_skins", {})
		skins[String(wid)] = String(item["skin"])
		player.set_meta("weapon_skins", skins)


func _refill_ammo(player: Node, eff: Dictionary) -> void:
	var slots: Array = eff.get("slots", ["primary", "secondary", "heavy"])
	var frac := 1.0 + float(eff.get("bonus_reserve_pct", 0.0))
	var rig := _rig(player)
	if rig != null:
		if rig.has_method("refill_slot"):
			for s in slots:
				rig.call("refill_slot", StringName(s), frac)
			return
		if rig.has_method("refill_ammo"):
			rig.call("refill_ammo", frac)
			return
	if player.has_method("refill_ammo"):
		player.call("refill_ammo", frac)
		return
	var lo: Dictionary = player.get("loadout") if ("loadout" in player and player.get("loadout") is Dictionary) else player.get_meta("loadout", {})
	for s in slots:
		if lo.has(String(s)) and lo[String(s)] is Dictionary:
			lo[String(s)]["refilled"] = true
	player.set_meta("ammo_refilled", slots.duplicate())


func _apply_mod(player: Node, mod_id: String, slot: String) -> bool:
	var roll := _rng.randf()
	var rig := _rig(player)
	if rig != null and rig.has_method("apply_mod"):
		var wmid := StringName(Catalog.weapons_mod_id(mod_id))
		var ok: Variant = rig.call("apply_mod", StringName(slot), wmid, roll) if _argc(rig, "apply_mod") >= 3 else rig.call("apply_mod", StringName(slot), wmid)
		if ok != null and not bool(ok):
			return false
		_store_mod_roll(player, slot, mod_id, roll)
		return true
	var lo: Dictionary = player.get("loadout") if ("loadout" in player and player.get("loadout") is Dictionary) else player.get_meta("loadout", {})
	var entry: Dictionary = lo.get(slot, {})
	if entry.is_empty():
		return false
	var mods: Array = entry.get("mods", [])
	var cat := String(Catalog.get_mod(mod_id).get("category", ""))
	for i in range(mods.size() - 1, -1, -1):
		if String(Catalog.get_mod(_mod_entry_id(mods[i])).get("category", "")) == cat:
			mods.remove_at(i)
	if mods.size() >= Catalog.mod_slots_for_tier(int(entry.get("tier", 0))):
		return false
	mods.append({"id": mod_id, "roll": roll, "effects": Catalog.mod_effects(mod_id, roll)})
	entry["mods"] = mods
	lo[slot] = entry
	if "loadout" in player:
		player.set("loadout", lo)
	else:
		player.set_meta("loadout", lo)
	_store_mod_roll(player, slot, mod_id, roll)
	return true


func _store_mod_roll(player: Node, slot: String, mod_id: String, roll: float) -> void:
	var rolls: Dictionary = player.get_meta("mod_rolls", {})
	var per: Dictionary = rolls.get(slot, {})
	per[mod_id] = roll
	rolls[slot] = per
	player.set_meta("mod_rolls", rolls)


func _reroll_mod(player: Node, slot: String, order: Dictionary) -> bool:
	var entry := _slot_entry(player, slot)
	var mods: Array = entry.get("mods", [])
	if mods.is_empty():
		return false
	var idx := int(order.get("mod_index", 0))
	if order.has("mod_id"):
		for i in mods.size():
			if _mod_entry_id(mods[i]) == String(order["mod_id"]) or Catalog.weapons_mod_id(_mod_entry_id(mods[i])) == String(order["mod_id"]):
				idx = i
	idx = clampi(idx, 0, mods.size() - 1)
	var mid := _mod_entry_id(mods[idx])
	var roll := _rng.randf()
	var rig := _rig(player)
	if rig != null and rig.has_method("set_mod_roll"):
		rig.call("set_mod_roll", StringName(slot), StringName(mid), roll)
	elif mods[idx] is Dictionary:
		mods[idx]["roll"] = roll
		mods[idx]["effects"] = Catalog.mod_effects(mid, roll)
	_store_mod_roll(player, slot, mid, roll)
	return true


func _upgrade(player: Node, slot: String) -> bool:
	var rig := _rig(player)
	if rig != null and rig.has_method("upgrade_weapon"):
		var r: Variant = rig.call("upgrade_weapon", StringName(slot))
		return r == null or bool(r)
	var lo: Dictionary = player.get("loadout") if ("loadout" in player and player.get("loadout") is Dictionary) else player.get_meta("loadout", {})
	var entry: Dictionary = lo.get(slot, {})
	if entry.is_empty() or int(entry.get("tier", 0)) >= Catalog.tier_count() - 1:
		return false
	entry["tier"] = int(entry.get("tier", 0)) + 1
	lo[slot] = entry
	if "loadout" in player:
		player.set("loadout", lo)
	else:
		player.set_meta("loadout", lo)
	return true


# ================================================================== helpers: player / loadout
func _mod_entry_id(m) -> String:
	if m is Dictionary:
		return String(m.get("id", ""))
	return String(m)


func _slot_entry(player: Node, slot: String) -> Dictionary:
	var rig := _rig(player)
	if rig != null and rig.has_method("get_slot_entry"):
		var e: Variant = rig.call("get_slot_entry", StringName(slot))
		if e is Dictionary:
			return e
	if rig != null and rig.has_method("get_loadout"):
		var lo0: Variant = rig.call("get_loadout")
		if lo0 is Dictionary:
			var src: Variant = lo0.get("entries", lo0)
			if src is Dictionary and src.get(slot, null) is Dictionary:
				return src[slot]
	var lo: Variant = player.get("loadout") if "loadout" in player else player.get_meta("loadout", {})
	if lo is Dictionary and lo.get(slot, null) is Dictionary:
		return lo[slot]
	return {}


func _resolve_weapon_slot(player: Node, order: Dictionary) -> String:
	if order.has("slot") and String(order["slot"]) in WEAPON_SLOTS:
		return String(order["slot"])
	if order.has("weapon_id"):
		var want := String(order["weapon_id"])
		var want_item := Catalog.get_item(want)
		var want_wid := String(want_item.get("weapon_id", want))
		for s in WEAPON_SLOTS:
			var id := String(_slot_entry(player, s).get("id", ""))
			if id != "" and (id == want or id == want_wid):
				return s
		return ""
	# default: the active slot if the rig knows it, else primary
	var rig := _rig(player)
	if rig != null and rig.has_method("get_active_slot"):
		var a := String(rig.call("get_active_slot"))
		if a in WEAPON_SLOTS:
			return a
	return "primary"


func _weapon_target_slot(player: Node, item: Dictionary, order: Dictionary) -> String:
	var slot := String(item.get("slot", "primary"))
	if slot != "gadget":
		return slot
	var wid := String(item.get("weapon_id", item.get("id", "")))
	if order.has("slot") and String(order["slot"]) in ["gadget1", "gadget2"]:
		return String(order["slot"])
	for s in ["gadget1", "gadget2"]:
		if String(_slot_entry(player, s).get("id", "")) == wid:
			return s
	for s in ["gadget1", "gadget2"]:
		if String(_slot_entry(player, s).get("id", "")) == "":
			return s
	return "gadget2"   # replace the second gadget by default (UI may pass opts.slot)


func _consumable_count(player: Node, cid: String) -> int:
	if player.has_method("get_consumable_count"):
		return int(player.call("get_consumable_count", StringName(cid)))
	var c: Dictionary = player.get_meta("consumables", {})
	return int(c.get(cid, 0))


func _respawn_target(buyer: int, order: Dictionary) -> Node:
	if order.has("target_peer"):
		var t := _player(int(order["target_peer"]))
		if t != null and _is_dead(t) and _peer_id_of(t) != buyer:
			return t
		return null
	if is_inside_tree():
		for p in get_tree().get_nodes_in_group("player"):
			if _peer_id_of(p) != buyer and _is_dead(p):
				return p
	return null


func _respawn_xform(stop: Node, buyer: Node) -> Transform3D:
	if stop != null and stop.has_method("get_respawn_transform"):
		var x: Variant = stop.call("get_respawn_transform")
		if x is Transform3D:
			return x
	if stop is Node3D:
		return (stop as Node3D).global_transform.translated(Vector3(0, 0.5, 3))
	if buyer is Node3D:
		return (buyer as Node3D).global_transform.translated(Vector3(1.5, 0, 0))
	return Transform3D.IDENTITY


func _alive(p: Node) -> bool:
	if p.has_method("is_alive"):
		return bool(p.call("is_alive"))
	if "life_state" in p:
		return int(p.get("life_state")) == 0
	return true


func _is_dead(p: Node) -> bool:
	if p.has_method("is_dead"):
		return bool(p.call("is_dead"))
	if "life_state" in p:
		return int(p.get("life_state")) == 2
	return false


func _peer_id_of(p: Node) -> int:
	if "peer_id" in p and int(p.get("peer_id")) > 0:
		return int(p.get("peer_id"))
	if String(p.name).is_valid_int():
		return String(p.name).to_int()
	return 1


func _rig(player: Node) -> Node:
	if player == null:
		return null
	if player.has_method("get_weapon_rig"):
		var r: Variant = player.call("get_weapon_rig")
		if r is Node:
			return r
	var n := player.get_node_or_null("WeaponRig")
	if n != null:
		return n
	return player.get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig")


func _player(peer_id: int) -> Node:
	if player_resolver.is_valid():
		return player_resolver.call(peer_id)
	var sys := _system()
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


# ================================================================== helpers: system / stops / net
func _system() -> Node:
	var p := get_parent()
	if p != null and (p.has_method("get_stop") or p.has_method("get_stops")):
		return p
	return null


func _perk_service() -> Node:
	var p := get_parent()
	if p != null:
		var n := p.get_node_or_null("PerkService")
		if n != null:
			return n
	return null


func _stop_node(sid: String) -> Node:
	var sys := _system()
	if sys == null:
		return null
	if sys.has_method("get_stop"):
		var s: Variant = sys.call("get_stop", StringName(sid))
		if s is Node:
			return s
	return sys.get_node_or_null("Stops/" + sid)


func _stop_data(sid: String) -> Dictionary:
	var sys := _system()
	if sys != null and sys.has_method("get_stop_data"):
		var d: Variant = sys.call("get_stop_data", StringName(sid))
		if d is Dictionary and not d.is_empty():
			return d
	var stop := _stop_node(sid)
	if stop != null and "data" in stop and stop.get("data") is Dictionary and not (stop.get("data") as Dictionary).is_empty():
		return stop.get("data")
	return Catalog.get_stop_data(sid)


func _stop_open(stop: Node, sid: String) -> bool:
	if stop == null:
		return _system() == null and allow_without_system
	if stop.has_method("is_shop_available"):
		return bool(stop.call("is_shop_available"))
	if stop.has_method("is_open"):
		return bool(stop.call("is_open"))
	if "state" in stop:
		return StringName(stop.get("state")) in [&"open", &"raided"]
	return false


func _match() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("Match")


## Match is the BB authority (match_to_reststops_sectors_raids.md §6) once its economy exists. Before a match starts
## (Match.economy == null, e.g. lobby/dev/tests) Match.try_spend_bb returns false, so fall back to player.boiler_bucks.
func _bb_authority() -> Node:
	var m := _match()
	if m == null:
		return null
	if not (m.has_method("get_bb") or m.has_method("try_spend_bb") or m.has_method("try_spend")):
		return null
	if "economy" in m and m.get("economy") == null:
		return null
	return m


func _emit_currency(peer_id: int, amount: int) -> void:
	if not is_inside_tree():
		return
	var eb := get_tree().root.get_node_or_null("EventBus")
	if eb != null and eb.has_signal("currency_changed"):
		eb.emit_signal("currency_changed", peer_id, amount)


func _play_ui(ok: bool) -> void:
	if not is_inside_tree():
		return
	var ad := get_tree().root.get_node_or_null("AudioDirector")
	if ad != null and ad.has_method("play_ui"):
		ad.call("play_ui", &"ui_buy" if ok else &"ui_deny")


func _is_host() -> bool:
	if not is_inside_tree():
		return true
	var mp := multiplayer
	if mp == null or mp.multiplayer_peer == null:
		return true
	return mp.is_server()


func _sender_id() -> int:
	var s := 0
	if is_inside_tree() and multiplayer != null and multiplayer.multiplayer_peer != null:
		s = multiplayer.get_remote_sender_id()
	if s == 0:
		s = _local_peer()
	return s


func _local_peer() -> int:
	if is_inside_tree() and multiplayer != null and multiplayer.multiplayer_peer != null:
		return multiplayer.get_unique_id()
	return 1


func _is_local_peer(peer_id: int) -> bool:
	return peer_id == _local_peer()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _sanitize_opts(opts: Dictionary) -> Dictionary:
	## Only plain, whitelisted keys travel over the wire; price/balance from clients are dropped.
	var out := {}
	for k in ["tier", "slot", "weapon_id", "target_peer", "mod_id", "mod_index"]:
		if opts.has(k):
			var v: Variant = opts[k]
			if v is int or v is float:
				out[k] = int(v)
			elif v is String or v is StringName:
				out[k] = String(v)
	return out


func _argc(obj: Object, method: String) -> int:
	var n := -1
	for m in obj.get_method_list():
		if String(m.get("name", "")) == method:
			n = (m.get("args", []) as Array).size()
			break
	return n


func _call_flex(obj: Object, method: String, args: Array) -> Variant:
	var n := _argc(obj, method)
	if n >= 0 and n < args.size():
		return obj.callv(method, args.slice(0, n))
	return obj.callv(method, args)
