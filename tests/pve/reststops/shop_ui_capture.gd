extends SceneTree
## Shop UI screenshot capture (REST STOPS team, ui worker). Needs a real renderer: run WITHOUT --headless and while
## holding .tools\capture.lock, e.g.
##   Godot_v4.6.3-stable_win64_console.exe --audio-driver Dummy --path . --resolution 1920x1080 -s res://tests/pve/reststops/shop_ui_capture.gd
## Writes build/logs/reststops/shots/ui_<name>[_<h>p].png. Exits 0 when every shot was written.

const Menu := preload("res://ui/shop/ShopMenu.gd")
const Data := preload("res://ui/shop/ShopData.gd")
const OUT_DIR := "res://build/logs/reststops/shots/"


class FakeShopService extends Node:
	signal purchase_result(peer_id: int, item_id: StringName, ok: bool, reason: String, new_balance: int)
	var balance := 1850
	var calls: Array = []

	func request_purchase(stop_id, item_id, opts: Dictionary = {}) -> void:
		calls.append([stop_id, item_id, opts])

	func get_balance(_peer_id) -> int:
		return balance


var _svc: FakeShopService
var _world: Node
var _written := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _setup_world() -> void:
	# Force a true 1920x1080 framebuffer (display scaling otherwise yields 2560x1440).
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1920, 1080))
	_world = Node.new()
	_world.name = "World"
	root.add_child(_world)
	current_scene = _world
	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -5
	_world.add_child(bg_layer)
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	# Fake "game world behind the menu": dusk sky, campus silhouettes, warm street glow (shows off the glass panels).
	sh.code = """
shader_type canvas_item;
float hash(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment(){
	vec2 uv = UV;
	vec3 sky = mix(vec3(0.95, 0.55, 0.28), vec3(0.10, 0.12, 0.22), smoothstep(0.15, 0.75, 1.0 - uv.y));
	float col = floor(uv.x * 26.0);
	float h = 0.42 + 0.22 * hash(vec2(col, 3.0)) + 0.08 * step(0.8, hash(vec2(col, 9.0)));
	float bld = step(1.0 - uv.y, 1.0 - h);
	vec3 c = mix(sky, vec3(0.05, 0.05, 0.07), bld);
	vec2 win = fract(vec2(uv.x * 140.0, uv.y * 70.0));
	float lit = step(0.55, hash(floor(vec2(uv.x * 140.0, uv.y * 70.0)))) * step(0.3, win.x) * step(0.35, win.y) * bld;
	c += lit * vec3(1.0, 0.78, 0.42) * 0.55;
	float street = smoothstep(0.82, 1.0, uv.y);
	c = mix(c, vec3(0.22, 0.16, 0.10), street * 0.8);
	c += vec3(1.0, 0.6, 0.25) * 0.25 * exp(-pow((uv.x - 0.3) * 6.0, 2.0)) * street;
	COLOR = vec4(c, 1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	bg.material = mat
	bg_layer.add_child(bg)
	var systems := Node.new()
	systems.name = "Systems"
	_world.add_child(systems)
	var rs := Node.new()
	rs.name = "RestStops"
	systems.add_child(rs)
	_svc = FakeShopService.new()
	_svc.name = "ShopService"
	rs.add_child(_svc)


func _stop(id: String, fallback_idx: int) -> Dictionary:
	var d := Data.stop_by_id(id)
	if d.is_empty():
		d = Data.SAMPLE_STOPS[fallback_idx]
	return d


func _shot(name: String) -> void:
	await _frames(2)
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		print("FAIL: empty frame for %s" % name)
		_failed += 1
		return
	var h := img.get_height()
	var suffix := "" if h == 1080 else "_%dp" % h
	var path := ProjectSettings.globalize_path(OUT_DIR + "ui_%s%s.png" % [name, suffix])
	var err := img.save_png(path)
	if err == OK:
		_written += 1
		print("SHOT: %s (%dx%d)" % [path, img.get_width(), h])
	else:
		_failed += 1
		print("FAIL: save_png %s -> %d" % [path, err])


func _open(stop: Dictionary, tab: StringName, o: Dictionary, balance: int) -> Control:
	Menu.close_all()
	await _frames(3)
	_svc.balance = balance
	var oo := o.duplicate()
	oo["peer_id"] = 1
	oo["greeting"] = oo.get("greeting", "")
	if str(oo["greeting"]) == "":
		oo.erase("greeting")
	var m: Control = Menu.open_for_data(stop, tab, oo)
	await _wait(1.3)   # intro + balance count-up
	return m


func _select(m: Control, item_id: String) -> void:
	if m != null and m.has_method("select_item"):
		m.call("select_item", item_id)
	await _wait(0.6)   # stat bars animate in


func _first_card_id(m: Control, pred: Callable = Callable()) -> String:
	if m == null or not m.has_method("get_cards"):
		return ""
	for c in m.call("get_cards"):
		if not pred.is_valid() or pred.call(c.entry):
			return str(c.entry.get("item_id", ""))
	return ""


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_setup_world()
	await _frames(5)
	var loadout := {
		"primary": {"id": "zucrow_carbine", "tier": 1, "mods": []},
		"secondary": {"id": "slide_rule_sidearm", "tier": 0, "mods": []},
		"melee": {"id": "boilermaker_sledge", "tier": 0, "mods": []},
	}
	var cfa := _stop("chickfila_frieda_parker", 0)
	var ford := _stop("ford", 1)
	var wiley := _stop("wiley", 2)

	# 1) Ford, weapons tab, coil nailer at Sophomore vs equipped carbine
	var m: Control = await _open(ford, &"weapons", {"loadout": loadout}, 1850)
	var wid := _first_card_id(m, func(e): return str(e.get("slot", "")) == "primary" and not bool(e.get("starter", false)))
	if wid == "":
		wid = _first_card_id(m)
	if m != null and m.has_method("set_weapon_tier") and wid != "":
		m.call("set_weapon_tier", wid, 1)
		await _wait(0.6)
	else:
		await _select(m, wid)
	await _shot("ford_weapons")

	# 2) Ford, unaffordable: Senior tier with 450 BB, then a declined attempt (shake + toast)
	m = await _open(ford, &"weapons", {"loadout": loadout}, 450)
	if m != null and m.has_method("set_weapon_tier") and wid != "":
		m.call("set_weapon_tier", wid, 3)
		await _wait(0.5)
	if m != null and not (m.get("selected") as Dictionary).is_empty():
		m.call("buy", m.get("selected"))
	await _wait(0.35)
	await _shot("ford_unaffordable")

	# 3) Ford, server-side failure after a request (cooldown) on a supply
	m = await _open(ford, &"supplies", {"loadout": loadout, "refill_cooldown": 42.0}, 1850)
	var sid := _first_card_id(m, func(e): return int(e.get("price", 0)) <= 1850)
	await _select(m, sid)
	if m != null:
		m.call("buy", m.get("selected"))
		await _frames(2)
		_svc.purchase_result.emit(1, StringName(sid), false, "insufficient_funds", 1850)
	await _wait(0.3)
	await _shot("ford_supplies_declined")

	# 4) Chick-fil-A weapons (rack + grenades), open day
	m = await _open(cfa, &"weapons", {"loadout": loadout, "closed": false}, 1850)
	await _select(m, _first_card_id(m))
	await _shot("chickfila_weapons")

	# 5) Chick-fil-A perks & to-go with an active meal + one to-go in pocket, after a successful purchase
	var ps := {"meal": {"id": "perk_ford", "remaining": 212.0}, "to_go": [{"id": "perk_starbucks_pmu"}]}
	m = await _open(cfa, &"perks", {"loadout": loadout, "perk_state": ps, "closed": false}, 1850)
	var pid := _first_card_id(m)
	await _select(m, pid)
	if m != null:
		m.call("buy", m.get("selected"))
		await _frames(2)
		_svc.balance = 1600
		_svc.purchase_result.emit(1, StringName(pid), true, "", 1600)
	await _wait(0.45)
	await _shot("chickfila_perks")

	# 6) Chick-fil-A on a Sunday (shutter)
	m = await _open(cfa, &"weapons", {"loadout": loadout, "closed": true, "closed_reason": "sunday"}, 1850)
	await _shot("chickfila_sunday")

	# 7) Wiley (bigger rack + house specials + Chef's Choice roll at Senior)
	var wshop: Dictionary = wiley.get("shop", {}) if wiley.get("shop", {}) is Dictionary else {}
	var wlist: Array = wshop.get("weapons", []) if wshop.get("weapons", []) is Array else []
	var wo := {"loadout": loadout}
	if not wlist.is_empty():
		var cid := str(wlist[wlist.size() - 1])
		wo["chef_choice"] = {"item_id": cid, "weapon_id": cid, "tier": 3}
	m = await _open(wiley, &"weapons", wo, 3200)
	await _select(m, "chef_choice" if wo.has("chef_choice") else _first_card_id(m))
	await _shot("wiley_weapons")

	# 8) Workbench MODS on the carbine
	var lo2 := loadout.duplicate(true)
	lo2["primary"] = {"id": "zucrow_carbine", "tier": 2, "mods": ["overclocked_coil"]}
	m = await _open(ford, &"mods", {"loadout": lo2, "workbench": true}, 2400)
	await _select(m, _first_card_id(m, func(e): return str(e.get("kind", "")) == "mod" and not e.has("block")))
	await _shot("ford_workbench_mods")

	# 9) CityBus
	var open_stops: Array = []
	for s_id in ["wiley", "earhart", "hillenbrand", "windsor", "pmu_food_hall", "chickfila_frieda_parker"]:
		var sd := Data.stop_by_id(s_id)
		if not sd.is_empty():
			open_stops.append(sd)
	m = await _open(ford, &"bus", {"loadout": loadout, "open_stops": open_stops}, 1850)
	await _select(m, _first_card_id(m))
	await _shot("ford_citybus")

	Menu.close_all()
	await _frames(3)
	print("RESULT: %d shots written, %d failed" % [_written, _failed])
	quit(0 if _failed == 0 and _written > 0 else 1)
