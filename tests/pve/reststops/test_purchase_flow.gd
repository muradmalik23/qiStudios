extends SceneTree
## Rest Stops economy: host-authoritative purchase flow in a fake offline world.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/reststops/test_purchase_flow.gd
## Prints PASS:/FAIL: lines, quits 0 when everything passes, 1 otherwise.

const SHOP_PATH := "res://gameplay/reststops/ShopService.gd"
const PERK_PATH := "res://gameplay/reststops/PerkService.gd"
const CATALOG_PATH := "res://gameplay/reststops/ShopCatalog.gd"

const SYS_SRC := """
extends Node
const RESPAWN_COST := 750
var players_root: Node = null
var respawn_calls: Array = []
func get_stop(id):
	return get_node_or_null(NodePath("Stops/" + String(id)))
func get_stops() -> Array:
	return get_node("Stops").get_children()
func get_stop_data(id) -> Dictionary:
	return {}
func get_player_node(pid):
	if players_root == null:
		return null
	return players_root.get_node_or_null(NodePath(str(pid)))
func host_respawn_teammate(payer: int, target: int, stop_id, charge: bool = true) -> Dictionary:
	respawn_calls.append([payer, target, String(stop_id), charge])
	var t = get_player_node(target)
	if t == null or not t.is_dead():
		return {"ok": false, "reason": "invalid"}
	if charge and not get_node("ShopService").host_spend(payer, RESPAWN_COST, "respawn_teammate"):
		return {"ok": false, "reason": "insufficient_funds"}
	t.respawn_at(get_stop(stop_id).get_respawn_transform())
	return {"ok": true}
"""

const STOP_SRC := """
extends Node3D
var state: StringName = &"open"
var safe_offset := Vector3.ZERO
func is_shop_available() -> bool:
	return state == &"open" or state == &"raided"
func get_respawn_transform() -> Transform3D:
	return Transform3D(Basis(), Vector3(10, 0, 20))
func get_safe_center() -> Vector3:
	return global_position + safe_offset
"""

const PLAYER_SRC := """
extends Node3D
var peer_id: int = 0
var boiler_bucks: int = 0
var hp: float = 100.0
var max_hp: float = 100.0
var shield: float = 0.0
var max_shield: float = 100.0
var life_state: int = 0
var self_revives_left: int = 0
var rig: Node = null
var respawned_at: Variant = null
var stat_mods: Dictionary = {}
func is_alive() -> bool:
	return life_state == 0
func is_dead() -> bool:
	return life_state == 2
func add_boiler_bucks(d: int) -> void:
	boiler_bucks += d
func heal(a: float, overheal: bool = false) -> void:
	hp = minf(max_hp, hp + a)
func add_shield(a: float) -> void:
	shield = minf(max_shield, shield + a)
func respawn_at(x: Transform3D) -> void:
	respawned_at = x
	life_state = 0
	hp = max_hp
func get_weapon_rig() -> Node:
	return rig
func set_stat_modifier(source: StringName, stat: StringName, value: float, duration: float = 0.0) -> void:
	stat_mods[String(stat)] = value
"""

const RIG_SRC := """
extends Node
var slots: Dictionary = {
	"primary": {"id": "zucrow_carbine", "tier": 0, "mods": []},
	"secondary": {"id": "slide_rule_sidearm", "tier": 0, "mods": []},
	"heavy": {}, "melee": {"id": "boilermaker_sledge", "tier": 0, "mods": []}, "gadget1": {}, "gadget2": {}}
var calls: Array = []
var active: String = "primary"
var fail_give: bool = false
var bb_at_give: int = -1
func give_weapon(slot: StringName, id: StringName, tier: int = 0) -> bool:
	if get_parent() != null and "boiler_bucks" in get_parent():
		bb_at_give = int(get_parent().get("boiler_bucks"))
	if fail_give:
		return false
	calls.append(["give", String(slot), String(id), tier])
	var cur: Dictionary = slots.get(String(slot), {})
	if String(cur.get("id", "")) == String(id):
		cur["tier"] = maxi(int(cur.get("tier", 0)), tier)
	else:
		slots[String(slot)] = {"id": String(id), "tier": tier, "mods": []}
	return true
func refill_ammo(fraction: float = 1.0) -> void:
	calls.append(["refill", fraction])
func apply_mod(slot: StringName, mod_id: StringName) -> bool:
	calls.append(["mod", String(slot), String(mod_id)])
	(slots[String(slot)]["mods"] as Array).append(String(mod_id))
	return true
func upgrade_weapon(slot: StringName) -> bool:
	var e: Dictionary = slots.get(String(slot), {})
	if e.is_empty() or int(e.get("tier", 0)) >= 4:
		return false
	e["tier"] = int(e["tier"]) + 1
	calls.append(["upgrade", String(slot), int(e["tier"])])
	return true
func get_slot_entry(slot: StringName) -> Dictionary:
	return slots.get(String(slot), {})
func get_active_slot() -> StringName:
	return StringName(active)
"""

var chef_expect := -1
var _fails := 0
var _passes := 0
var shop: Node
var perks: Node
var sys: Node
var p1: Node3D
var p2: Node3D
var rig1: Node
var Catalog: Script
var results: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _mk(src: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = src
	var err := s.reload()
	if err != OK:
		push_error("fake script compile failed: %d" % err)
	return s


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: " + label)
	else:
		_fails += 1
		print("FAIL: " + label)


func eq(a, b, label: String) -> void:
	check(a == b, "%s (got %s, want %s)" % [label, str(a), str(b)])


func _build_world() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	var systems := Node.new()
	systems.name = "Systems"
	world.add_child(systems)
	sys = Node.new()
	sys.set_script(_mk(SYS_SRC))
	sys.name = "RestStops"
	systems.add_child(sys)
	var stops := Node3D.new()
	stops.name = "Stops"
	sys.add_child(stops)
	var stop_script := _mk(STOP_SRC)
	for sid in ["ford", "wiley", "hillenbrand", "lawson_on_the_go", "starbucks_pmu", "windsor"]:
		var st := Node3D.new()
		st.set_script(stop_script)
		st.name = sid
		stops.add_child(st)
	var players := Node3D.new()
	players.name = "Players"
	world.add_child(players)
	sys.set("players_root", players)
	var ps := _mk(PLAYER_SRC)
	var rs := _mk(RIG_SRC)
	p1 = Node3D.new()
	p1.set_script(ps)
	p1.name = "1"
	p1.set("peer_id", 1)
	rig1 = Node.new()
	rig1.set_script(rs)
	rig1.name = "WeaponRig"
	p1.add_child(rig1)
	p1.set("rig", rig1)
	players.add_child(p1)
	p1.add_to_group("player")
	p2 = Node3D.new()
	p2.set_script(ps)
	p2.name = "2"
	p2.set("peer_id", 2)
	var rig2 := Node.new()
	rig2.set_script(rs)
	rig2.name = "WeaponRig"
	p2.add_child(rig2)
	p2.set("rig", rig2)
	players.add_child(p2)
	p2.add_to_group("player")
	p2.position = Vector3(3, 0, 0)
	# services mounted exactly like the core worker does: load(path).new(), fixed node names
	shop = load(SHOP_PATH).new()
	shop.name = "ShopService"
	sys.add_child(shop)
	perks = load(PERK_PATH).new()
	perks.name = "PerkService"
	sys.add_child(perks)
	shop.set("purchase_cooldown_sec", 0.0)
	shop.purchase_result.connect(func(pid, item, ok, reason, bal): results.append([pid, String(item), ok, reason, bal]))


func buy(peer: int, stop: String, item: String, opts: Dictionary = {}) -> Dictionary:
	return shop.host_try_purchase(peer, StringName(stop), StringName(item), opts)


func set_bb(peer: int, amount: int) -> void:
	var cur: int = shop.get_balance(peer)
	if cur != amount:
		shop.host_grant(peer, amount - cur, "test")


func _run() -> void:
	Catalog = load(CATALOG_PATH)
	Catalog.reload()
	_build_world()
	await process_frame

	# ---------------------------------------------------------------- catalog
	var weapons := 0
	for id in Catalog.item_ids():
		var it: Dictionary = Catalog.get_item(id)
		if String(it.get("category", "")) in ["weapon", "gadget"] and not it.has("skin") and String(it.get("id")) != "jetpack_tray":
			weapons += 1
	eq(weapons, 16, "items.json has all 16 GDD weapons/gadgets")
	eq(Catalog.perk_ids().size(), 22, "perks.json has 22 perks (_ids)")
	eq(Catalog.mod_ids().size(), 12, "mods.json has 12 mods")
	for sid in Catalog.stop_ids():
		check(not Catalog.get_perk(Catalog.stop_perk_id(sid)).is_empty(), "stop %s has a perk definition" % sid)
		var shop_block: Dictionary = Catalog.get_stop_data(sid).get("shop", {})
		for x in (shop_block.get("stock", []) as Array) + (shop_block.get("weapons", []) as Array):
			check(Catalog.has_item(x), "stop %s stock id %s resolves" % [sid, x])
	for req in ["med_kit", "dining_dollar", "ammo_primary", "ammo_secondary", "ammo_heavy", "ammo_all", "armor_refill",
			"jetpack_tray", "sauce_cooler", "waffle_fry_grenade", "pizza_box", "textbook_grenade", "bluelight_emp_charge",
			"detour_wall", "pete_bot_drone", "mod_reroll", "respawn_teammate", "citybus_fare", "upgrade_tier"]:
		check(Catalog.has_item(req), "item id %s exists" % req)
	check(not Catalog.has_item("mobile_order"), "#6 mobile_order is no longer a shop item (RestStop.host_mobile_order owns it)")
	check(not Catalog.stock_for_stop("ford").has("citybus_fare"), "#5 citybus_fare not listed in shop stock")
	check(Catalog.weapons_catalog() != null, "Weapons catalog.gd price bridge loaded")

	# ---------------------------------------------------------------- prices (server-side)
	eq(shop.get_price("ford", "coil_nailer_2k1", 1, {"tier": 2}), 1200, "ford Coil-Nailer Junior = 600 x2.0")
	eq(shop.get_price("ford", "med_kit", 1), 180, "ford med-kit -10% medical")
	eq(shop.get_price("lawson_on_the_go", "ammo_primary", 1), 45, "On-the-GO! -15% ammo (50 -> 42.5 -> 45)")
	eq(shop.get_price("hillenbrand", "ammo_heavy", 1), 60, "Hillenbrand -20% heavy ammo (75 -> 60)")
	eq(shop.get_price("starbucks_pmu", "mod_extended_mag", 1), 450, "Starbucks -10% mods (500 -> 450)")
	eq(shop.get_price("ford", "mod_extended_mag", 1), 500, "mods full price elsewhere")
	eq(shop.get_price("windsor", "zucrow_carbine", 1, {"tier": 0}), 0, "starter Freshman free (Weapons catalog)")
	eq(shop.get_price("ford", "upgrade_tier", 1, {"from_tier": 2}), 1500, "upgrade Junior->Senior 1500")
	eq(shop.get_price("ford", "upgrade_tier", 1, {"from_tier": 3}), 3000, "upgrade Senior->Grad 3000")
	shop.host_set_chef_choice(1, "wiley", "cryo_scatter_12", 3)
	var senior_cryo: int = Catalog.base_price("cryo_scatter_12", 3)
	chef_expect = Catalog.round_price(float(senior_cryo) * 0.75)
	eq(senior_cryo, 2340, "Senior Cryo base = 900 x2.6 (Weapons catalog TIERS)")
	eq(shop.get_price("wiley", "chef_choice", 1), chef_expect, "Wiley Chef's Choice Senior Cryo -25%")
	eq(shop.get_price("wiley", "cryo_scatter_12", 1, {"tier": 3}), chef_expect, "Chef's weapon at its tier also discounted")
	eq(shop.get_price("wiley", "cryo_scatter_12", 1, {"tier": 2}), 1800, "other tiers full price")
	eq(shop.get_price("ford", "no_such_item", 1), -1, "unknown item price -1")
	var st: Dictionary = shop.host_get_shop_state(1, &"wiley", false)
	check(bool(st.get("open", false)) and (st.get("prices", {}) as Dictionary).has("chef_choice"), "shop state lists Chef's Choice + open")
	eq(int((st.get("chef_choice", {}) as Dictionary).get("tier", -1)), 3, "shop state chef tier")
	for i in 20:
		var roll: Dictionary = Catalog.roll_chef_choice(RandomNumberGenerator.new(), "wiley")
		if int(roll.get("tier", 0)) < 2:
			check(false, "chef roll is Rare+ (got %s)" % str(roll))
	check(Catalog.chef_config("wiley").get("discount_pct") == 0.25, "stops.json chefs_choice discount 25%")

	# ---------------------------------------------------------------- insufficient funds
	set_bb(1, 100)
	var r := buy(1, "ford", "med_kit")
	eq(r.get("reason"), "insufficient_funds", "med-kit with 100 BB rejected")
	eq(shop.get_balance(1), 100, "balance unchanged after rejection")
	check(not (p1.get_meta("consumables", {}) as Dictionary).has("med_kit"), "no med-kit granted on rejection")

	# ---------------------------------------------------------------- success deducts & grants
	set_bb(1, 10000)
	r = buy(1, "ford", "med_kit")
	check(bool(r.get("ok")), "med-kit purchase ok")
	eq(shop.get_balance(1), 10000 - 180, "med-kit deducted 180")
	eq(int((p1.get_meta("consumables", {}) as Dictionary).get("med_kit", 0)), 1, "med-kit granted")
	eq(int(r.get("balance", -1)), 10000 - 180, "result carries new balance")

	set_bb(1, 10000)
	r = buy(1, "ford", "coil_nailer_2k1", {"tier": 2})
	check(bool(r.get("ok")), "weapon purchase ok")
	eq(shop.get_balance(1), 10000 - 1200, "weapon deducted 1200")
	check(rig1.calls.has(["give", "primary", "coil_nailer_2k1", 2]), "WeaponRig.give_weapon(primary, coil_nailer_2k1, 2) called")

	# ---------------------------------------------------------------- validation
	set_bb(1, 10000)
	r = buy(1, "ford", "lorentz_railgun", {"tier": 0})
	eq(r.get("reason"), "not_stocked", "railgun not stocked at Ford")
	r = buy(1, "ford", "gold_bar")
	eq(r.get("reason"), "not_stocked", "forged/unknown item rejected")
	r = buy(1, "ford", "perk_wiley")
	eq(r.get("reason"), "not_stocked", "another stop's perk rejected")
	r = buy(1, "tark", "med_kit")
	eq(r.get("reason"), "closed", "nonexistent stop rejected")
	var ford: Node = sys.get_stop("ford")
	ford.set("state", &"locked")
	r = buy(1, "ford", "med_kit")
	eq(r.get("reason"), "closed", "closed stop rejected")
	ford.set("state", &"raided")
	r = buy(1, "ford", "ammo_primary")
	check(bool(r.get("ok")), "stop whose is_shop_available() is true (raided) still sells")
	ford.set("state", &"open")
	eq(shop.get_balance(1), 10000 - 45, "only the successful ammo buy was charged (50 -10%)")
	p2.set("life_state", 2)
	set_bb(2, 5000)
	r = buy(2, "ford", "med_kit")
	eq(r.get("reason"), "dead", "dead player rejected")
	p2.set("life_state", 1)
	r = buy(2, "ford", "med_kit")
	eq(r.get("reason"), "dead", "downed player rejected")
	eq(shop.get_balance(2), 5000, "dead/downed balance unchanged")
	p2.set("life_state", 0)

	# ---------------------------------------------------------------- client path via rpc_id(1)
	check(root.multiplayer.multiplayer_peer != null and root.multiplayer.is_server(), "offline peer is server id 1")
	set_bb(1, 10000)
	results.clear()
	shop.request_purchase("ford", "ammo_secondary", {"price": 1, "balance": 999999, "tier": 0})
	await process_frame
	await process_frame
	check(results.size() == 1 and results[0][0] == 1 and results[0][2] == true, "request_purchase -> rpc_id(1) -> purchase_result ok (%s)" % str(results))
	eq(shop.get_balance(1), 10000 - 25, "client-forged price/balance ignored (charged server price 25)")
	results.clear()
	set_bb(1, 10)
	shop.request_purchase("ford", "med_kit")
	await process_frame
	await process_frame
	check(results.size() == 1 and results[0][2] == false and results[0][3] == "insufficient_funds" and results[0][4] == 10,
		"client path rejection reports insufficient_funds + balance (%s)" % str(results))
	results.clear()
	shop.request_purchase("ford", "lorentz_railgun")
	await process_frame
	await process_frame
	check(results.size() == 1 and results[0][3] == "not_stocked", "client path unstocked rejected")

	# ---------------------------------------------------------------- perks
	set_bb(1, 10000)
	r = buy(1, "ford", "perk_ford")
	check(bool(r.get("ok")), "meal perk purchase ok")
	eq(String(perks.get_active_meal(1).get("perk_id", "")), "perk_ford", "Ford Fast-Lane active")
	eq(shop.get_balance(1), 10000 - 150, "perk deducted 150")
	set_bb(1, 10000)
	check(bool(buy(1, "lawson_on_the_go", "perk_lawson_on_the_go").get("ok")), "to-go #1 ok")
	check(bool(buy(1, "lawson_on_the_go", "perk_lawson_on_the_go").get("ok")), "to-go #2 ok")
	var before: int = shop.get_balance(1)
	r = buy(1, "lawson_on_the_go", "perk_lawson_on_the_go")
	eq(r.get("reason"), "slot_full", "to-go #3 rejected (cap 2)")
	eq(shop.get_balance(1), before, "to-go cap rejection not charged")

	# ---------------------------------------------------------------- limits / services
	set_bb(1, 10000)
	var rev0 := int(p1.get("self_revives_left"))
	check(bool(buy(1, "ford", "dining_dollar").get("ok")), "Dining Dollar ok")
	eq(int(p1.get("self_revives_left")), rev0 + 1, "Dining Dollar adds a self-revive")
	eq(buy(1, "ford", "dining_dollar").get("reason"), "limit", "Dining Dollar 1 per match")
	set_bb(1, 10000)
	p2.set("life_state", 2)
	r = buy(1, "ford", "respawn_teammate")
	check(bool(r.get("ok")), "respawn teammate ok")
	check(p2.get("respawned_at") is Transform3D and (p2.get("respawned_at") as Transform3D).origin == Vector3(10, 0, 20),
		"teammate respawned at the stop's respawn transform")
	eq(shop.get_balance(1), 10000 - 750, "respawn deducted 750 exactly once")
	eq(sys.get("respawn_calls"), [[1, 2, "ford", true]], "#4 routed through RestStopSystem.host_respawn_teammate(payer, target, stop, true)")
	eq(int(r.get("price", -1)), 750, "#4 reported price = RESPAWN_COST")
	eq(buy(1, "ford", "respawn_teammate").get("reason"), "no_target", "respawn with no dead teammate rejected")
	set_bb(1, 1000)
	p1.set("shield", 100.0)
	eq(buy(1, "ford", "armor_refill").get("reason"), "full", "armor refill at full shield rejected")
	p1.set("shield", 40.0)
	check(bool(buy(1, "ford", "armor_refill").get("ok")), "armor refill ok")
	eq(float(p1.get("shield")), 100.0, "shield refilled to max")
	eq(shop.get_balance(1), 1000 - 125, "armor refill 125")

	# ---------------------------------------------------------------- upgrades / mods / ammo / gadgets
	set_bb(1, 10000)
	rig1.slots["primary"] = {"id": "coil_nailer_2k1", "tier": 2, "mods": []}
	r = buy(1, "ford", "upgrade_tier", {"slot": "primary"})
	check(bool(r.get("ok")), "upgrade Junior->Senior ok")
	eq(int(rig1.slots["primary"]["tier"]), 3, "rig upgraded to Senior")
	eq(shop.get_balance(1), 10000 - 1500, "upgrade charged 1500")
	rig1.slots["primary"]["tier"] = 4
	eq(buy(1, "ford", "upgrade_tier", {"slot": "primary"}).get("reason"), "max_tier", "Grad cannot upgrade")
	rig1.slots["primary"]["tier"] = 0
	eq(buy(1, "ford", "upgrade_tier", {"slot": "primary"}).get("reason"), "max_tier", "Freshman not bench-upgradable")
	rig1.slots["primary"]["tier"] = 2
	set_bb(1, 10000)
	r = buy(1, "starbucks_pmu", "mod_extended_mag", {"slot": "primary"})
	check(bool(r.get("ok")), "mod purchase ok")
	check(rig1.calls.has(["mod", "primary", "extended_mag"]), "WeaponRig.apply_mod(primary, extended_mag)")
	eq(shop.get_balance(1), 10000 - 450, "mod charged 450 at Starbucks")
	rig1.slots["heavy"] = {}
	eq(buy(1, "ford", "mod_long_bore", {"slot": "heavy"}).get("reason"), "no_weapon", "mod on empty slot rejected")
	set_bb(1, 10000)
	var n_refill := 0
	for c in rig1.calls:
		if c[0] == "refill":
			n_refill += 1
	check(bool(buy(1, "hillenbrand", "ammo_heavy").get("ok")), "heavy ammo ok")
	var n_refill2 := 0
	for c in rig1.calls:
		if c[0] == "refill":
			n_refill2 += 1
	eq(n_refill2, n_refill + 1, "WeaponRig.refill_ammo called")
	eq(shop.get_balance(1), 10000 - 60, "heavy ammo 60 at Hillenbrand")
	set_bb(1, 10000)
	check(bool(buy(1, "wiley", "textbook_grenade").get("ok")), "textbook grenade pack ok")
	check(rig1.calls.has(["give", "gadget1", "textbook_grenade", 0]), "grenades go to empty gadget1")
	check(bool(buy(1, "windsor", "pete_bot_drone").get("ok")), "Pete-Bot ok")
	check(rig1.calls.has(["give", "gadget2", "pete_bot_drone", 0]), "Pete-Bot goes to gadget2")

	# ---------------------------------------------------------------- Chef's Choice purchase
	set_bb(1, 10000)
	shop.host_set_chef_choice(1, "wiley", "cryo_scatter_12", 3)
	r = buy(1, "wiley", "chef_choice")
	check(bool(r.get("ok")), "Chef's Choice purchase ok")
	check(rig1.calls.has(["give", "primary", "cryo_scatter_12", 3]), "Chef's Choice gives Senior Cryo")
	eq(shop.get_balance(1), 10000 - chef_expect, "Chef's Choice charged discounted Senior price")
	eq(buy(1, "ford", "chef_choice").get("reason"), "not_stocked", "Chef's Choice only at Wiley")

	# ---------------------------------------------------------------- citybus (#5) + cooldown
	set_bb(1, 1000)
	r = buy(1, "ford", "citybus_fare")
	eq(r.get("reason"), "use_citybus", "#5 citybus_fare purchase rejected with use_citybus")
	eq(shop.get_balance(1), 1000, "#5 citybus rejection not charged")
	eq(buy(1, "ford", "mobile_order").get("reason"), "not_stocked", "#6 mobile_order purchase rejected (not an item)")
	shop.set("purchase_cooldown_sec", 5.0)
	buy(1, "ford", "ammo_primary")
	eq(buy(1, "ford", "ammo_primary").get("reason"), "cooldown", "purchase spam cooldown")
	shop.set("purchase_cooldown_sec", 0.0)

	# ---------------------------------------------------------------- #1 proximity
	set_bb(1, 10000)
	p1.position = Vector3(40, 0, 0)
	r = buy(1, "ford", "med_kit")
	eq(r.get("reason"), "too_far", "#1 buyer 40 m from the stop rejected (too_far)")
	eq(shop.get_balance(1), 10000, "#1 too_far not charged")
	p1.position = Vector3(24, 0, 0)
	check(bool(buy(1, "ford", "ammo_primary").get("ok")), "#1 buyer 24 m away can buy")
	p1.position = Vector3.ZERO
	ford.set("safe_offset", Vector3(0, 0, 30))
	eq(buy(1, "ford", "ammo_primary").get("reason"), "too_far", "#1 distance measured from get_safe_center()")
	ford.set("safe_offset", Vector3.ZERO)
	p1.position = Vector3(100, 0, 0)
	results.clear()
	shop.request_purchase("ford", "ammo_primary")
	await process_frame
	await process_frame
	check(results.size() == 1 and results[0][3] == "too_far", "#1 client path (modded client far away) rejected (%s)" % str(results))
	p1.position = Vector3.ZERO
	p2.set("life_state", 2)
	p2.position = Vector3(500, 0, 0)
	eq(buy(2, "ford", "med_kit").get("reason"), "dead", "#1 dead checked before distance")
	p2.set("life_state", 0)
	p2.position = Vector3(3, 0, 0)

	# ---------------------------------------------------------------- #2 charge first, refund on failed effect
	set_bb(1, 10000)
	rig1.slots["primary"] = {"id": "zucrow_carbine", "tier": 0, "mods": []}
	var coil_price: int = shop.get_price("ford", "coil_nailer_2k1", 1, {"tier": 2})
	rig1.set("bb_at_give", -1)
	check(bool(buy(1, "ford", "coil_nailer_2k1", {"tier": 2}).get("ok")), "#2 weapon buy ok")
	eq(int(rig1.get("bb_at_give")), 10000 - coil_price, "#2 BB already deducted when give_weapon runs (spend first)")
	set_bb(1, 10000)
	rig1.slots["primary"] = {"id": "zucrow_carbine", "tier": 0, "mods": []}
	rig1.set("fail_give", true)
	var n_give: int = rig1.calls.size()
	r = buy(1, "ford", "coil_nailer_2k1", {"tier": 2})
	rig1.set("fail_give", false)
	eq(r.get("reason"), "failed", "#2 failed effect reports failed")
	eq(shop.get_balance(1), 10000, "#2 failed effect fully refunded")
	eq(rig1.calls.size(), n_give, "#2 nothing granted")
	set_bb(1, 50)
	n_give = rig1.calls.size()
	eq(buy(1, "ford", "coil_nailer_2k1", {"tier": 2}).get("reason"), "insufficient_funds", "#2 broke buyer rejected")
	eq(rig1.calls.size(), n_give, "#2 broke buyer gets nothing")

	# ---------------------------------------------------------------- #23 tier cap per stop
	eq(Catalog.max_tier_for_stop("ford"), 3, "#23 dining court max tier Senior")
	eq(Catalog.max_tier_for_stop("pmu_food_hall"), 3, "#23 food hall max tier Senior")
	eq(Catalog.max_tier_for_stop("lawson_on_the_go"), 2, "#23 retail max tier Junior")
	eq(Catalog.max_tier_for_stop("starbucks_pmu"), 2, "#23 brand max tier Junior")
	set_bb(1, 20000)
	rig1.slots["primary"] = {"id": "zucrow_carbine", "tier": 0, "mods": []}
	var senior_price: int = shop.get_price("ford", "coil_nailer_2k1", 1, {"tier": 3})
	check(bool(buy(1, "ford", "coil_nailer_2k1", {"tier": 4}).get("ok")), "#23 Grad order at Ford accepted")
	check(rig1.calls.back() == ["give", "primary", "coil_nailer_2k1", 3], "#23 ...but capped to Senior (%s)" % str(rig1.calls.back()))
	eq(shop.get_balance(1), 20000 - senior_price, "#23 charged the Senior price")
	set_bb(1, 20000)
	rig1.slots["primary"] = {"id": "zucrow_carbine", "tier": 0, "mods": []}
	shop.host_set_chef_choice(1, "wiley", "cryo_scatter_12", 4)
	check(bool(buy(1, "wiley", "chef_choice").get("ok")), "#23 Grad Chef's Choice purchase ok")
	check(rig1.calls.back() == ["give", "primary", "cryo_scatter_12", 4], "#23 Chef's Choice keeps rolled Grad tier")
	eq(int((shop.host_get_shop_state(1, &"ford") as Dictionary).get("max_tier", -1)), 3, "shop state exposes max_tier")

	# ---------------------------------------------------------------- #26 disconnect cleanup, #24 cache clear
	set_bb(2, 5000)
	check(bool(buy(2, "ford", "dining_dollar").get("ok")), "peer 2 Dining Dollar")
	eq(shop.purchase_count(2, "dining_dollar"), 1, "peer 2 purchase counted")
	shop._on_peer_disconnected(2)
	eq(shop.purchase_count(2, "dining_dollar"), 0, "#26 peer_disconnected erases per-peer shop state")
	check(root.multiplayer.peer_disconnected.is_connected(shop._on_peer_disconnected), "#26 ShopService connected to peer_disconnected")
	Catalog.clear_cache()
	eq(shop.get_price("ford", "coil_nailer_2k1", 1, {"tier": 2}), 1200, "#24 prices identical after clear_cache (lazy reload)")

	print("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
