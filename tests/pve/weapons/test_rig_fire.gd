extends SceneTree
## WeaponRig host fire pipeline: rate buckets, ammo, reload, single-load revolver, validation, programmatic triggers.

const H := preload("res://tests/pve/weapons/_harness.gd")
const WeaponDB := preload("res://data/weapons/weapon_db.gd")

var _fired: Array = []
var _rejects: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _find(pred: Callable) -> StringName:
	for id in WeaponDB.all_ids():
		var d: Dictionary = WeaponDB.get_def(id)
		if pred.call(d):
			return StringName(str(id))
	return &""


func _on_fired(slot, wid, fx) -> void:
	_fired.append([slot, wid, fx])


func _on_rej(slot, reason) -> void:
	_rejects.append([slot, reason])


func _count_since(n0: int) -> int:
	return _fired.size() - n0


func _run() -> void:
	var w: Dictionary = H.build(self, {})
	await H.await_physics(self, 3)
	var rig: Node = w.rig
	var player: Node = w.player
	rig.connect(&"host_fired", _on_fired)
	rig.connect(&"fire_rejected", _on_rej)
	var dummy: Node = H.spawn_dummy(w, Vector3(0, 0, -10), 1.0e7)
	await H.await_physics(self, 2)

	# ---------------------------------------------------------------- rate buckets (auto carbine burst cap 3, jitter-tolerant)
	var r1: Dictionary = H.fire_at(rig, &"primary", dummy, {}, {"ignore_rate": false})
	var r2: Dictionary = H.fire_at(rig, &"primary", dummy, {}, {"ignore_rate": false})
	var r2b: Dictionary = H.fire_at(rig, &"primary", dummy, {}, {"ignore_rate": false})
	var r3: Dictionary = {}
	var extra_ok := 0
	for _k in 4:
		r3 = H.fire_at(rig, &"primary", dummy, {}, {"ignore_rate": false})
		if bool(r3.get("ok", false)):
			extra_ok += 1
		else:
			break
	H.ok(bool(r1.get("ok", false)) and bool(r2.get("ok", false)) and bool(r2b.get("ok", false)), "auto: 3 instant shots allowed (burst cap 3)")
	# wall-clock refill (0.8 x interval ~ 76 ms) can add at most one token while the shots execute
	H.ok(str(r3.get("reason", "")) == "rate" and extra_ok <= 1, "auto: burst beyond cap rejected 'rate' (extra ok %d, last %s)" % [extra_ok, str(r3.get("reason", "ok"))])
	H.ok(float(dummy.get("hp")) < 1.0e7, "dummy took damage from carbine (hp %s)" % dummy.get("hp"))

	# ammo decrement
	var e: Dictionary = rig.loadout.get_entry(&"primary")
	var m0 := float(e.mag)
	H.fire_at(rig, &"primary", dummy)
	H.near(float(rig.get_slot_entry(&"primary").mag), m0 - 1.0, 0.01, "carbine mag -1 per shot")
	e["mag"] = 0.0
	var rz: Dictionary = H.fire_at(rig, &"primary", dummy)
	H.eq(str(rz.get("reason", "")), "no_ammo", "mag 0 -> no_ammo")

	# reload
	var st: Dictionary = rig.get_stats(&"primary")
	var res0 := float(e.reserve)
	H.ok(rig.reload(), "reload() starts")
	H.ok(rig.is_reloading(), "is_reloading true")
	e["mag"] = 0.0
	var rr: Dictionary = H.fire_at(rig, &"primary", dummy)
	H.eq(str(rr.get("reason", "")), "reloading", "fire during reload -> reloading")
	await H.await_sec(self, float(st.get("reload_sec", 1.5)) + 0.25)
	H.ok(not rig.is_reloading(), "reload finished")
	H.near(float(rig.get_slot_entry(&"primary").mag), float(st.mag), 0.01, "mag full after reload")
	H.ok(float(rig.get_slot_entry(&"primary").reserve) < res0, "reserve consumed (%s -> %s)" % [res0, rig.get_slot_entry(&"primary").reserve])

	# semi sidearm cap 1
	var sec_id := StringName(str(rig.get_slot_entry(&"secondary").get("id", "")))
	var sec_mode := str(rig.get_stats(&"secondary").get("fire_mode", ""))
	print("secondary = ", sec_id, " mode=", sec_mode)
	H.ok(rig.switch_slot(&"secondary"), "switch to secondary")
	await H.await_physics(self, 2)
	if sec_mode == "semi":
		var s1: Dictionary = H.fire_at(rig, &"secondary", dummy, {}, {"ignore_rate": false})
		var s1b: Dictionary = H.fire_at(rig, &"secondary", dummy, {}, {"ignore_rate": false})
		var s2: Dictionary = H.fire_at(rig, &"secondary", dummy, {}, {"ignore_rate": false})
		H.ok(bool(s1.get("ok", false)) and bool(s1b.get("ok", false)), "semi: 2 bunched shots ok (jitter burst cap 2)")
		H.eq(str(s2.get("reason", "")), "rate", "semi: instant 3rd shot rejected 'rate'")
	else:
		print("SKIP: secondary not semi (%s), semi-bucket case" % sec_mode)

	# ---------------------------------------------------------------- validation
	var head: Vector3 = H.head_pos(w)
	var dir := H.dir_to(w, dummy)
	H.eq(str(rig._host_fire(5, &"secondary", head, dir, 0, {}, true).get("reason", "")), "bad_sender", "sender 5 -> bad_sender")
	H.eq(str(rig._host_fire(1, &"secondary", head + Vector3(5, 0, 0), dir, 0, {}, true).get("reason", "")), "bad_origin", "origin 5 m off -> bad_origin")
	H.eq(str(rig._host_fire(1, &"secondary", head, dir * 2.0, 0, {}, true).get("reason", "")), "bad_dir", "dir len 2 -> bad_dir")
	H.eq(str(rig._host_fire(1, &"primary", head, dir, 0, {}, true).get("reason", "")), "not_active", "inactive primary -> not_active")
	var g1: Dictionary = rig._host_fire(1, &"gadget1", head, dir, 0, {}, true)
	H.ok(bool(g1.get("ok", false)), "gadget1 quick-use while secondary active ok (%s)" % str(g1.get("reason", "")))
	player.weapons_enabled = false
	H.eq(str(rig._host_fire(1, &"secondary", head, dir, 0, {}, true).get("reason", "")), "cannot_use", "weapons disabled -> cannot_use")
	player.weapons_enabled = true
	player.in_vehicle = true
	H.eq(str(rig._host_fire(1, &"secondary", head, dir, 0, {}, true).get("reason", "")), "vehicle", "in vehicle -> vehicle")
	player.in_vehicle = false
	H.ok(_rejects.size() >= 6, "fire_rejected signal emitted (%d)" % _rejects.size())

	# ---------------------------------------------------------------- revolver single-load
	var rev := _find(func(d): return str(d.get("kind", "")) == "hitscan" and str(d.get("reload_mode", "")) == "single")
	if rev == &"":
		rev = _find(func(d): return str(d.get("id", "")).contains("revolver"))
	H.ok(rev != &"", "revolver id found: " + String(rev))
	if rev != &"":
		var rslot := StringName(str(WeaponDB.get_def(rev).get("slot", "secondary")))
		rig.give_weapon(rslot, rev, 0)
		rig.switch_slot(rslot)
		await H.await_physics(self, 3)
		var rst: Dictionary = rig.get_stats(rslot)
		print("revolver stats reload_mode=", rst.get("reload_mode"), " per=", rst.get("reload_per_round"), " mag=", rst.get("mag"))
		var re: Dictionary = rig.loadout.get_entry(rslot)
		re["mag"] = 2.0
		re["reserve"] = 30.0
		var per := float(rst.get("reload_per_round", 0.45))
		H.ok(rig.reload(), "revolver reload starts")
		await H.await_sec(self, per * 1.5)
		var mag_mid := float(rig.get_slot_entry(rslot).mag)
		H.ok(mag_mid >= 3.0 - 0.01 and mag_mid < float(rst.mag), "single-load: one round in after ~1.5 per (mag %s)" % mag_mid)
		H.ok(rig.is_reloading(), "still reloading mid-cycle")
		var rf: Dictionary = H.fire_at(rig, rslot, dummy)
		H.ok(bool(rf.get("ok", false)), "fire interrupts single-load reload (%s)" % str(rf.get("reason", "")))
		H.ok(not rig.is_reloading(), "reload cancelled by fire")

	# ---------------------------------------------------------------- programmatic triggers (local input path)
	rig.give_weapon(&"primary", &"zucrow_carbine", 0)
	rig.switch_slot(&"primary")
	await H.await_sec(self, 0.6)
	var pe: Dictionary = rig.loadout.get_entry(&"primary")
	pe["mag"] = 999.0
	var rpm := float(rig.get_stats(&"primary").get("rpm", 600))
	var n0 := _fired.size()
	rig.set_trigger(true)
	await H.await_sec(self, 1.0)
	rig.set_trigger(false)
	var na := _count_since(n0)
	var want := rpm / 60.0
	H.ok(absf(na - want) <= maxf(2.0, want * 0.2), "auto 1 s: %d shots (rpm %s -> ~%.1f)" % [na, rpm, want])

	if sec_mode == "semi":
		rig.switch_slot(&"secondary")
		await H.await_sec(self, 0.6)
		rig.loadout.get_entry(&"secondary")["mag"] = float(rig.get_stats(&"secondary").get("mag", 8))
		n0 = _fired.size()
		rig.set_trigger(true)
		await H.await_sec(self, 0.5)
		rig.set_trigger(false)
		await H.await_physics(self, 2)
		H.eq(_count_since(n0), 1, "semi held 0.5 s -> exactly 1 shot")

	var rail := _find(func(d): return str(d.get("kind", "")) == "rail")
	if rail != &"":
		rig.give_weapon(&"heavy", rail, 0)
		rig.switch_slot(&"heavy")
		await H.await_sec(self, 0.8)
		n0 = _fired.size()
		rig.set_trigger(true)
		await H.await_sec(self, 0.5)
		var cp: float = rig.get_charge_progress()
		H.ok(cp > 0.0, "railgun charge progress > 0 while held (%.2f)" % cp)
		rig.set_trigger(false)
		await H.await_physics(self, 3)
		H.eq(_count_since(n0), 1, "railgun release -> 1 shot")
		if _count_since(n0) >= 1:
			var fx: Dictionary = _fired[_fired.size() - 1][2]
			print("rail fx keys: ", fx.keys())
	else:
		H.ok(false, "no rail weapon found")

	var tesla := _find(func(d): return str(d.get("fire_mode", "")) == "hold" and str(d.get("kind", "")) == "beam")
	if tesla != &"":
		var tslot := StringName(str(WeaponDB.get_def(tesla).get("slot", "heavy")))
		rig.give_weapon(tslot, tesla, 0)
		rig.switch_slot(tslot)
		await H.await_sec(self, 0.8)
		n0 = _fired.size()
		rig.set_trigger(true)
		await H.await_sec(self, 0.5)
		rig.set_trigger(false)
		await H.await_physics(self, 2)
		var nt := _count_since(n0)
		H.ok(nt >= 5 and nt <= 13, "hold beam %s 0.5 s -> %d ticks" % [tesla, nt])
	else:
		H.ok(false, "no hold beam weapon found (tesla expected)")

	var mel_id := StringName(str(rig.get_slot_entry(&"melee").get("id", "")))
	var mel_mode := str(rig.get_stats(&"melee").get("fire_mode", ""))
	print("melee = ", mel_id, " mode=", mel_mode)
	if mel_mode == "melee_charge":
		rig.switch_slot(&"melee")
		await H.await_sec(self, 0.6)
		n0 = _fired.size()
		rig.set_trigger(true)
		await H.await_sec(self, 0.8)
		rig.set_trigger(false)
		await H.await_physics(self, 3)
		H.eq(_count_since(n0), 1, "melee_charge hold 0.8 s + release -> 1 swing")
		if _count_since(n0) >= 1:
			print("melee fx: ", _fired[_fired.size() - 1][2].get("hold", "?"))
	else:
		print("SKIP: melee not melee_charge (%s)" % mel_mode)

	# ---------------------------------------------------------------- gadget input actions (never both legacy + new)
	var added: Array = []
	for a in [&"gadget_1", &"gadget_2"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
			added.append(a)
	H.eq(rig.gadget_action_name(1), &"gadget_1", "gadget_1 action replaces legacy throw_grenade")
	H.eq(rig.gadget_action_name(2), &"gadget_2", "gadget_2 action replaces legacy toggle_grenade")
	for a in [&"gadget_1", &"gadget_2"]:
		InputMap.erase_action(a)
	H.eq(rig.gadget_action_name(1), &"throw_grenade", "legacy throw_grenade used only when gadget_1 missing")
	H.eq(rig.gadget_action_name(2), &"toggle_grenade", "legacy toggle_grenade used only when gadget_2 missing")
	for a in [&"gadget_1", &"gadget_2"]:
		if not added.has(a):
			InputMap.add_action(a)

	# ---------------------------------------------------------------- host-owned hit: exactly ONE damage_dealt / kill_feed
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		var dd: Array = []
		var kf: Array = []
		var on_dd := func(_p, t, _d, _c, _pos): dd.append(t)
		var on_kf := func(en): kf.append(en)
		bus.connect(&"damage_dealt", on_dd)
		if bus.has_signal(&"kill_feed"):
			bus.connect(&"kill_feed", on_kf)
		rig.switch_slot(&"primary")
		rig.loadout.get_entry(&"primary")["mag"] = 10.0
		await H.await_sec(self, 0.6)
		var d2: Node = H.spawn_dummy(w, Vector3(0, 0, -6), 1.0e6)
		await H.await_physics(self, 2)
		var c0 := int(d2.count(&"apply_damage"))
		var rh: Dictionary = H.fire_at(rig, &"primary", d2)
		await H.await_physics(self, 2)
		var hits := int(d2.count(&"apply_damage")) - c0
		var dd_n := dd.filter(func(t): return t == d2).size()
		H.ok(bool(rh.get("ok", false)) and hits >= 1, "host-owned carbine shot hit (hits %d)" % hits)
		H.eq(dd_n, hits, "host-owned hit -> exactly one damage_dealt per hit (no relay re-emit)")
		# kill: a 1-HP dummy
		var d3: Node = H.spawn_dummy(w, Vector3(0, 0, -6), 1.0)
		await H.await_physics(self, 2)
		var kf0 := kf.size()
		var dd0 := dd.filter(func(t): return t == d3).size()
		await H.await_sec(self, 0.2)
		H.fire_at(rig, &"primary", d3)
		await H.await_physics(self, 3)
		var killed := float(d3.get("hp")) <= 0.0 if is_instance_valid(d3) else true
		H.ok(killed, "1-HP dummy killed")
		H.eq(dd.filter(func(t): return t == d3).size() - dd0, 1, "kill shot -> exactly one damage_dealt")
		H.eq(kf.size() - kf0, 1, "kill -> exactly one kill_feed")
		bus.disconnect(&"damage_dealt", on_dd)
		if bus.is_connected(&"kill_feed", on_kf):
			bus.disconnect(&"kill_feed", on_kf)
	else:
		H.ok(false, "EventBus.damage_dealt missing")

	# ---------------------------------------------------------------- modal gating + ADS via PlayerInput
	H.ok(not rig._modal_open(), "no modal open -> input not gated")
	var modal := Node.new()
	modal.add_to_group(&"modal_ui")
	root.add_child(modal)
	H.ok(rig._modal_open(), "modal_ui node present -> _modal_open true")
	H.ok(not rig._input_allowed(), "modal open -> _input_allowed false (all polled input gated)")
	modal.queue_free()
	await H.await_physics(self, 1)
	var gs := GDScript.new()
	gs.source_code = "extends Node\nvar ads := true\nfunc is_ads_requested() -> bool:\n\treturn ads\n"
	gs.reload()
	var fake_in := Node.new()
	fake_in.set_script(gs)
	fake_in.name = "Input"
	var had_input: Node = player.get_node_or_null(^"Input")
	if had_input == null:
		player.add_child(fake_in)
		H.ok(rig._ads_input_held(), "ADS reads Player/Input.is_ads_requested() (true)")
		fake_in.set("ads", false)
		H.ok(not rig._ads_input_held(), "ADS reads Player/Input.is_ads_requested() (false)")
		fake_in.queue_free()
	else:
		print("SKIP: player already has an Input child; ADS hook")

	H.done(self)
