extends SceneTree
## Headless flow test for the rest-stop ShopMenu (REST STOPS team, ui worker).
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/reststops/test_shop_ui_flow.gd
## Covers: open/close (button, Esc, E), single instance, CanvasLayer 60, no pause, tab switching, workbench-only MODS tab,
## buy -> ShopService.request_purchase(stop_id, item_id, opts) on a fake service, pending state, purchase_result
## success/failure UI updates, unaffordable disabled state, closed-stop shutter, open_for(stop_node).

const MENU_PATH := "res://ui/shop/ShopMenu.gd"
const DATA_PATH := "res://ui/shop/ShopData.gd"

var _fails := 0
var _passes := 0


class FakeShopService extends Node:
	signal purchase_result(peer_id: int, item_id: StringName, ok: bool, reason: String, new_balance: int)
	var calls: Array = []
	var balance := 1000
	var chef: Dictionary = {}

	func get_chef_choice(_peer_id: int, _stop_id) -> Dictionary:
		return chef.duplicate()

	func request_purchase(stop_id: StringName, item_id: StringName, opts: Dictionary = {}) -> void:
		calls.append([stop_id, item_id, opts])

	func get_balance(_peer_id: int) -> int:
		return balance


class FakePerkService extends Node:
	signal perks_changed(peer_id: int, summary: Dictionary)
	var held: Array = [{"perk_id": "perk_starbucks_pmu", "name": "Starbucks Cold Brew", "charges": 1},
		{"perk_id": "perk_jimmy_johns", "name": "Freaky Fast Sub", "charges": 2}]
	var used: Array = []

	func get_to_go(_peer: int) -> Array:
		return held.duplicate(true)

	func get_active_meal(_peer: int) -> Dictionary:
		return {"perk_id": "perk_ford", "name": "Ford Comfort Plate", "time_left": 95.0}

	func request_use_to_go(idx: int) -> void:
		used.append(idx)


class FakeCityBus extends Node:
	signal travel_result(ok: bool, text: String)
	var calls: Array = []

	func request_travel(from_stop: StringName, to_stop: StringName) -> void:
		calls.append([from_stop, to_stop])


func _check(cond: bool, what: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", what)
	else:
		_fails += 1
		print("FAIL: ", what)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var Menu: GDScript = load(MENU_PATH)
	var Data: GDScript = load(DATA_PATH)
	_check(Menu != null and Data != null, "ShopMenu.gd and ShopData.gd load")
	if Menu == null or Data == null:
		_finish()
		return
	# Scene: World/Systems/RestStops/ShopService (fake)
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	var systems := Node.new()
	systems.name = "Systems"
	world.add_child(systems)
	var rs := Node3D.new()
	rs.name = "RestStops"
	systems.add_child(rs)
	var svc := FakeShopService.new()
	svc.name = "ShopService"
	rs.add_child(svc)

	var stop: Dictionary = Data.SAMPLE_STOPS[1].duplicate(true) # Ford sample (self-contained data)
	var loadout := {"primary": {"id": "zucrow_carbine", "tier": 0, "mods": []}, "secondary": {"id": "slide_rule_sidearm", "tier": 0, "mods": []},
		"melee": {"id": "boilermaker_sledge", "tier": 0, "mods": []}}

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var mouse_tracks := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var menu: Control = Menu.open_for_data(stop, &"weapons", {"peer_id": 1, "loadout": loadout})
	await _frames(3)
	_check(menu != null and is_instance_valid(menu) and menu.is_inside_tree(), "open_for_data returns an in-tree menu")
	var layer := menu.get_parent() as CanvasLayer
	_check(layer != null and layer.layer == 60, "menu lives under CanvasLayer layer 60")
	_check(layer != null and layer.get_parent() == world, "layer added to current scene")
	_check(not paused, "tree is not paused")
	_check(menu.is_in_group(&"ui_blocking_input"), "menu joins ui_blocking_input group")
	if mouse_tracks:
		_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "mouse freed while open")
	else:
		print("SKIP: headless display does not track mouse mode")
	_check(menu.get_balance() == 1000, "balance read from ShopService.get_balance (got %d)" % menu.get_balance())

	# Tabs
	var tabs: Array = menu.get_tabs()
	_check(tabs == [&"weapons", &"perks", &"supplies", &"bus"], "tabs without workbench: %s" % [tabs])
	_check(menu.current_tab == &"weapons", "initial tab weapons")
	var weapon_cards: Array = menu.get_cards()
	_check(weapon_cards.size() >= 3, "weapons tab shows cards (%d)" % weapon_cards.size())
	menu.switch_tab(&"perks")
	await _frames(1)
	_check(menu.current_tab == &"perks" and menu.get_cards().size() >= 1, "perks tab shows the stop perk")
	menu.switch_tab(&"ammo")
	await _frames(1)
	_check(menu.current_tab == &"supplies" and menu.get_cards().size() >= 2, "ammo alias -> supplies tab with refills")
	menu.switch_tab(&"citybus")
	await _frames(1)
	_check(menu.current_tab == &"bus", "citybus alias -> bus tab")
	menu.switch_tab(&"mods")
	await _frames(1)
	_check(menu.current_tab == &"bus", "mods tab unavailable outside the workbench")
	# keyboard tab cycling
	var pgdn := InputEventKey.new()
	pgdn.physical_keycode = KEY_PAGEDOWN
	pgdn.keycode = KEY_PAGEDOWN
	pgdn.pressed = true
	root.push_input(pgdn)
	await _frames(1)
	_check(menu.current_tab == &"weapons", "PageDown cycles bus -> weapons (got %s)" % menu.current_tab)

	# Buy an affordable weapon
	var cheap: Dictionary = {}
	var pricey: Dictionary = {}
	for c in menu.get_cards():
		var e: Dictionary = c.entry
		var p := int(e.get("price", 0))
		if p > 0 and p <= 1000 and str(e.get("weapon_id", "")) != "zucrow_carbine" and (cheap.is_empty() or p < int(cheap.price)):
			cheap = e
		if p > 1000 and (pricey.is_empty() or p > int(pricey.price)):
			pricey = e
	_check(not cheap.is_empty() and not pricey.is_empty(), "found affordable + unaffordable weapons")
	if cheap.is_empty() or pricey.is_empty():
		_finish()
		return
	menu.select_item(str(cheap.item_id))
	await _frames(1)
	var buy: Button = menu.get_buy_button()
	_check(buy != null and not buy.disabled, "BUY enabled for affordable %s (%d BB)" % [cheap.item_id, cheap.price])
	buy.emit_signal("pressed")
	await _frames(1)
	_check(svc.calls.size() == 1, "request_purchase called once")
	if svc.calls.size() >= 1:
		var call: Array = svc.calls[0]
		_check(call[0] == &"ford" and call[1] == StringName(str(cheap.item_id)), "request_purchase(stop_id=&\"ford\", item_id=%s) args=%s" % [cheap.item_id, call])
		_check(call[2] is Dictionary and int(call[2].get("tier", -1)) == int(cheap.get("tier", 0)) and str(call[2].get("weapon_id", "")) == str(cheap.weapon_id), "opts carry tier + weapon_id: %s" % [call[2]])
	_check(not menu.pending.is_empty() and menu.get_buy_button().disabled, "pending state disables BUY")
	buy.emit_signal("pressed")
	await _frames(1)
	_check(svc.calls.size() == 1, "double-click while pending does not double-buy")
	svc.balance = 1000 - int(cheap.price)
	svc.emit_signal("purchase_result", 1, StringName(str(cheap.item_id)), true, "", svc.balance)
	await _frames(2)
	_check(menu.pending.is_empty(), "pending cleared on purchase_result")
	_check(menu.get_balance() == svc.balance, "balance updated to new_balance (%d)" % menu.get_balance())
	_check(menu.get_toast_text().contains("KA-CHING"), "success toast: %s" % menu.get_toast_text().replace("\n", " | "))
	_check(menu.last_feedback in Data.SUCCESS_COPY, "witty success line shown")
	# another peer's result must be ignored
	var before: int = menu.get_balance()
	svc.emit_signal("purchase_result", 7, StringName(str(cheap.item_id)), true, "", 12345)
	await _frames(1)
	_check(menu.get_balance() == before, "purchase_result for another peer ignored")

	# Unaffordable
	menu.select_item(str(pricey.item_id))
	await _frames(1)
	buy = menu.get_buy_button()
	_check(buy != null and buy.disabled, "BUY disabled for unaffordable %s (%d BB > %d)" % [pricey.item_id, pricey.price, menu.get_balance()])
	_check(menu.get_reason_text().contains("BB"), "witty broke reason: %s" % menu.get_reason_text())
	_check(menu.buy(pricey) == false and svc.calls.size() == 1, "buy() refuses unaffordable without calling the service")

	# Rarity tier picker: higher tier -> higher price, tier carried in opts
	if bool(cheap.get("tierable", false)) and menu.has_method("set_weapon_tier"):
		var p0 := int(cheap.get("price", 0))
		menu.set_weapon_tier(str(cheap.item_id), 2)
		await _frames(1)
		var e2: Dictionary = {}
		for c in menu.get_cards():
			if str(c.entry.get("item_id", "")) == str(cheap.item_id):
				e2 = c.entry
		_check(int(e2.get("tier", -1)) == 2 and int(e2.get("opts", {}).get("tier", -1)) == 2, "tier picker sets Junior on card + opts")
		_check(int(e2.get("price", 0)) > p0, "Junior costs more than Freshman (%d > %d)" % [int(e2.get("price", 0)), p0])
		_check(menu.selected.get("item_id", "") == e2.get("item_id", "?"), "selection kept after tier change")
		menu.set_weapon_tier(str(cheap.item_id), 0)
		await _frames(1)
	else:
		print("SKIP: weapon not tierable in this data set")

	# Failure result (cooldown) on a supply
	menu.switch_tab(&"supplies")
	await _frames(1)
	var supply: Dictionary = {}
	for c in menu.get_cards():
		if int(c.entry.get("price", 0)) <= menu.get_balance():
			supply = c.entry
			break
	_check(not supply.is_empty(), "affordable supply exists")
	if not supply.is_empty():
		menu.select_item(str(supply.item_id))
		menu.get_buy_button().emit_signal("pressed")
		await _frames(1)
		_check(svc.calls.size() == 2 and svc.calls[1][1] == StringName(str(supply.item_id)), "supply purchase requested")
		svc.emit_signal("purchase_result", 1, StringName(str(supply.item_id)), false, "cooldown", menu.get_balance())
		await _frames(2)
		_check(menu.get_reason_text() == Data.FAIL_COPY["cooldown"], "cooldown failure copy: %s" % menu.get_reason_text())
		_check(menu.get_toast_text().contains("DECLINED"), "failure toast shown")
		_check(not menu.get_buy_button().disabled, "BUY re-enabled after failure")
		menu.get_buy_button().emit_signal("pressed")
		await _frames(1)
		svc.emit_signal("purchase_result", 1, StringName(str(supply.item_id)), false, "insufficient_funds", menu.get_balance())
		await _frames(1)
		_check(menu.get_reason_text() == "Your Dining Dollars said no.", "insufficient_funds copy: %s" % menu.get_reason_text())
	for r in ["closed", "not_stocked", "dead", "cooldown", "slot_full", "insufficient_funds"]:
		_check(Data.FAIL_COPY.has(r) and str(Data.FAIL_COPY[r]).length() > 8, "copy exists for reason %s" % r)

	# Single instance
	var menu2: Control = Menu.open_for_data(stop, &"perks", {"peer_id": 1, "loadout": loadout})
	await _frames(3)
	var open_count := 0
	for n in get_nodes_in_group(&"shop_menu"):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			open_count += 1
	_check(open_count == 1 and menu2.current_tab == &"perks", "only one shop open at a time (%d)" % open_count)
	_check(not is_instance_valid(menu) or menu.is_queued_for_deletion() or not menu.is_inside_tree(), "previous menu closed")

	# Close via Esc (after grace)
	await create_timer(0.35).timeout
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await _frames(3)
	_check(not is_instance_valid(menu2) or not menu2.is_inside_tree(), "Esc closes the shop")
	_check(get_nodes_in_group(&"ui_blocking_input").is_empty(), "ui_blocking_input cleared")
	if mouse_tracks:
		_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "previous mouse mode restored")

	# E closes too, but not on the same frame it opened (interact key bounce)
	var menu3: Control = Menu.open_for_data(stop, &"weapons", {"peer_id": 1})
	await _frames(1)
	var ek := InputEventKey.new()
	ek.physical_keycode = KEY_E
	ek.keycode = KEY_E
	ek.pressed = true
	root.push_input(ek)
	await _frames(1)
	_check(is_instance_valid(menu3) and menu3.is_inside_tree(), "E within grace window does not insta-close")
	await create_timer(0.35).timeout
	var ek2 := ek.duplicate()
	root.push_input(ek2)
	await _frames(3)
	_check(not is_instance_valid(menu3) or not menu3.is_inside_tree(), "E closes the shop")

	# Workbench -> MODS tab
	var menu4: Control = Menu.open_for_data(stop, &"mods", {"peer_id": 1, "loadout": loadout})
	await _frames(2)
	_check(menu4.get_tabs().has(&"mods") and menu4.current_tab == &"mods", "workbench opens MODS tab")
	var mod_entry: Dictionary = {}
	for c in menu4.get_cards():
		if c.entry.kind == "mod" and int(c.entry.price) <= menu4.get_balance():
			mod_entry = c.entry
			break
	_check(not mod_entry.is_empty(), "affordable mod card present")
	if not mod_entry.is_empty():
		var n_before := svc.calls.size()
		menu4.select_item(str(mod_entry.item_id))
		menu4.get_buy_button().emit_signal("pressed")
		await _frames(1)
		_check(svc.calls.size() == n_before + 1 and str(svc.calls[-1][2].get("slot", "")) == "primary", "mod install sends slot opt: %s" % [svc.calls[-1] if svc.calls.size() > 0 else []])
		svc.emit_signal("purchase_result", 1, StringName(str(mod_entry.item_id)), true, "", menu4.get_balance())
		await _frames(1)
	menu4.close()
	await _frames(2)

	# Closed stop (Chick-fil-A Sunday)
	var cfa: Dictionary = Data.SAMPLE_STOPS[0].duplicate(true)
	var menu5: Control = Menu.open_for_data(cfa, &"weapons", {"peer_id": 1, "closed": true})
	await _frames(2)
	_check(menu5.find_child("Shutter", true, false) != null, "closed stop shows shutter overlay")
	_check(menu5.get_buy_button() == null or menu5.get_buy_button().disabled, "closed stop: BUY disabled")
	menu5.close()
	await _frames(2)

	# open_for(stop_node) with a RestStop-like node; Workbench child enables MODS
	var gs := GDScript.new()
	gs.source_code = "extends Node3D\nvar stop_id: StringName = &\"ford\"\nvar data: Dictionary = {}\nvar state: StringName = &\"open\"\n"
	gs.reload()
	var stops_node := Node3D.new()
	stops_node.name = "Stops"
	rs.add_child(stops_node)
	var sn := Node3D.new()
	sn.set_script(gs)
	sn.name = "ford"
	sn.set("data", stop)
	stops_node.add_child(sn)
	var wb := Node3D.new()
	wb.name = "Workbench"
	sn.add_child(wb)
	var menu6: Control = Menu.open_for(wb, &"mods")
	await _frames(2)
	_check(menu6 != null and menu6.stop_id == &"ford" and menu6.get_tabs().has(&"mods"), "open_for(Workbench node) resolves stop + MODS tab")
	var cb := menu6.find_child("CloseButton", true, false) as Button
	_check(cb != null, "close button exists")
	if cb != null:
		cb.emit_signal("pressed")
	await _frames(3)
	_check(not is_instance_valid(menu6) or not menu6.is_inside_tree(), "close button closes")
	var menu7: Control = Menu.open_for(null, &"weapons")
	await _frames(2)
	_check(menu7 != null and menu7.get_cards().size() > 0, "open_for(null) still renders with fallback data")
	if menu7 != null:
		menu7.close()
	await _frames(2)

	# House specials sort first + badge; Wiley-style Chef's Choice card from ShopService.get_chef_choice
	var hstop: Dictionary = stop.duplicate(true)
	var rack: Array = Data.weapons_for_stop(hstop)
	if rack.size() >= 2:
		var house_id := str(rack[-1].item_id)
		var chef_src: Dictionary = rack[0]
		var hshop: Dictionary = hstop.get("shop", {})
		hshop["house_weapons"] = [house_id]
		hshop["chefs_choice"] = {"discount_pct": 0.25}
		hstop["shop"] = hshop
		svc.chef = {"item_id": str(chef_src.item_id), "weapon_id": str(chef_src.weapon_id), "tier": 3}
		svc.balance = 99999
		var menu8: Control = Menu.open_for_data(hstop, &"weapons", {"peer_id": 1, "loadout": loadout})
		await _frames(2)
		var cards8: Array = menu8.get_cards()
		_check(cards8.size() >= 2 and str(cards8[0].entry.item_id) == "chef_choice" and bool(cards8[0].entry.get("chef", false)), "Chef's Choice card listed first")
		if cards8.size() >= 2:
			var ce: Dictionary = cards8[0].entry
			_check(int(ce.tier) == 3 and int(ce.price) < int(ce.base), "chef card: tier 3 and discounted (%d < %d)" % [int(ce.price), int(ce.base)])
			_check((cards8[0].btn as Node).find_child("ChefBadge", true, false) != null, "chef card has CHEF'S CHOICE badge")
			_check(str(cards8[1].entry.item_id) == house_id and bool(cards8[1].entry.get("house", false)), "house special sorted right after chef card (%s)" % cards8[1].entry.item_id)
			_check((cards8[1].btn as Node).find_child("HouseBadge", true, false) != null, "house card has HOUSE SPECIAL badge")
			var n0 := svc.calls.size()
			menu8.select_item("chef_choice")
			menu8.get_buy_button().emit_signal("pressed")
			await _frames(1)
			_check(svc.calls.size() == n0 + 1 and svc.calls[-1][1] == &"chef_choice" and int(svc.calls[-1][2].get("tier", -1)) == 3, "buying chef card sends chef_choice tier 3: %s" % [svc.calls[-1] if svc.calls.size() > 0 else []])
			svc.emit_signal("purchase_result", 1, &"chef_choice", true, "", svc.balance)
			await _frames(1)
		menu8.close()
		await _frames(2)
		svc.chef = {}
	else:
		_check(false, "sample rack has >= 2 weapons for house/chef test")

	# Real HealStation discovery on the stop node (offline = server -> values trusted)
	var hs_gd := GDScript.new()
	hs_gd.source_code = "extends Node\nfunc heal_cooldown_left(_p: int) -> float:\n\treturn 0.0\nfunc ammo_cooldown_left(_p: int) -> float:\n\treturn 42.0\n"
	hs_gd.reload()
	var hs := Node.new()
	hs.set_script(hs_gd)
	hs.name = "HealStation"
	sn.add_child(hs)
	var menu9: Control = Menu.open_for(sn, &"supplies")
	await _frames(2)
	var texts := ""
	for n in menu9.find_children("*", "Label", true, false):
		texts += (n as Label).text + "\n"
	for n in menu9.find_children("*", "RichTextLabel", true, false):
		texts += (n as RichTextLabel).text + "\n"
	_check(texts.contains("COOLDOWN 0:42"), "HealStation ammo_cooldown_left drives the refill tile")
	_check(texts.contains("Free heal: ready"), "HealStation heal_cooldown_left shown")
	menu9.close()
	await _frames(2)

	# FAIL_COPY: new host reasons
	var fc: Dictionary = Data.get_script_constant_map().get("FAIL_COPY", {})
	_check(fc.has("too_far") and fc.has("use_citybus"), "FAIL_COPY has too_far + use_citybus")

	# To-go pockets: USE buttons -> PerkService.request_use_to_go(idx); perks_changed refreshes
	var fps := FakePerkService.new()
	fps.name = "FakePerkService"
	rs.add_child(fps)
	var menu10: Control = Menu.open_for_data(stop, &"perks", {"peer_id": 1, "perk_service": fps})
	await _frames(2)
	var u0 := menu10.find_child("UseToGo_0", true, false) as Button
	var u1 := menu10.find_child("UseToGo_1", true, false) as Button
	_check(u0 != null and u1 != null, "perks tab shows USE buttons for both held to-go items")
	if u1 != null:
		u1.emit_signal("pressed")
		await _frames(1)
		_check(fps.used == [1], "USE calls PerkService.request_use_to_go(1) (got %s)" % [fps.used])
		_check(menu10.get_toast_text().contains("Freaky Fast Sub"), "USE toast names the snack: %s" % menu10.get_toast_text())
	fps.held = [fps.held[0]]
	fps.emit_signal("perks_changed", 1, {})
	await _frames(2)
	_check(menu10.find_child("UseToGo_1", true, false) == null and menu10.find_child("UseToGo_0", true, false) != null, "perks_changed rebuilds pockets (1 left)")
	menu10.close()
	await _frames(2)

	# CityBus: wait for travel_result; failure keeps menu open, success closes
	var fbus := FakeCityBus.new()
	fbus.name = "FakeCityBus"
	rs.add_child(fbus)
	var dest := {"id": "wiley", "display_name": "Wiley Dining Court", "x": 120.0, "z": -40.0}
	var menu11: Control = Menu.open_for_data(stop, &"bus", {"peer_id": 1, "city_bus": fbus, "open_stops": [dest], "balance": 5000})
	await _frames(2)
	_check(menu11.select_item("wiley"), "bus tab lists the open stop")
	var bb: Button = menu11.get_buy_button()
	_check(bb != null and not bb.disabled, "bus TRAVEL enabled")
	if bb != null:
		bb.emit_signal("pressed")
		await _frames(2)
		_check(fbus.calls.size() == 1 and fbus.calls[0][1] == &"wiley", "request_travel(from, wiley) called: %s" % [fbus.calls])
		_check(is_instance_valid(menu11) and menu11.is_inside_tree() and not menu11.pending.is_empty(), "menu stays open + pending while the host decides")
		fbus.emit_signal("travel_result", false, "Walk to the bus stop first.")
		await _frames(2)
		_check(is_instance_valid(menu11) and menu11.is_inside_tree() and menu11.pending.is_empty(), "travel failure: menu open, pending cleared")
		_check(menu11.get_reason_text().contains("Walk to the bus stop") or menu11.get_toast_text().contains("Walk to the bus stop"), "travel failure shows the host reason")
		bb = menu11.get_buy_button()
		if bb != null:
			bb.emit_signal("pressed")
			await _frames(1)
		fbus.emit_signal("travel_result", true, "")
		await create_timer(1.0).timeout
		_check(not is_instance_valid(menu11) or not menu11.is_inside_tree(), "travel success closes the menu")
	if is_instance_valid(menu11) and menu11.is_inside_tree():
		menu11.close()
	await _frames(2)
	_finish()


func _finish() -> void:
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
