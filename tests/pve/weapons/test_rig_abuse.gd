extends SceneTree
## Adversarial (client-abuse) tests for the WeaponRig host pipeline + P0-5 solo-host predict/server_fire isolation.
## Part 1 (solo host, owner = peer 1): predict() must not mutate the entry server_fire() spends.
## Part 2 (owner flipped to peer 2 = "remote client"): catch abuse, forged hold/charge/slam, NaN/bad args, loadout abuse.

const H := preload("res://tests/pve/weapons/_harness.gd")
const WeaponDB := preload("res://data/weapons/weapon_db.gd")
const LoadoutScript := preload("res://entities/weapons/Loadout.gd")

var _fired: Array = []
var _rejects: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _on_fired(slot, wid, fx) -> void:
	_fired.append([slot, wid, fx])


func _on_rej(slot, reason) -> void:
	_rejects.append([slot, reason])


func _equip(rig: Node, slot: StringName, id: StringName) -> void:
	if rig.loadout.has_slot(slot) and StringName(str(rig.get_slot_entry(slot).get("id", ""))) == id:
		rig.loadout.remove(slot)
	rig.give_weapon(slot, id, 0)
	rig.switch_slot(slot)
	await H.await_sec(self, 0.8)


func _run() -> void:
	var w: Dictionary = H.build(self, {"watchdog_sec": 120.0})
	await H.await_physics(self, 3)
	var rig: Node = w.rig
	var player: Node = w.player
	rig.connect(&"host_fired", _on_fired)
	rig.connect(&"fire_rejected", _on_rej)
	var dummy: Node = H.spawn_dummy(w, Vector3(0, 0, -10), 1.0e7)
	await H.await_physics(self, 2)

	# ================================================================ Part 1: P0-5 solo host
	# Train whistle: 3 charges -> exactly 2 after one local (predict + host) shot.
	await _equip(rig, &"heavy", &"train_whistle_cannon")
	var we: Dictionary = rig.loadout.get_entry(&"heavy")
	we["charges"] = 3.0
	var n0 := _fired.size()
	var okw: bool = rig._local_fire(&"heavy", {"charge": 1.0, "hold_sec": 0.6}, false)
	await H.await_physics(self, 2)
	H.ok(okw and _fired.size() - n0 == 1, "P0-5 whistle: local fire accepted by host (fired %d, rejects %s)" % [_fired.size() - n0, str(_rejects.slice(-2))])
	H.near(float(rig.loadout.get_entry(&"heavy").get("charges", -1.0)), 2.0, 0.01, "P0-5 whistle: charges 3 -> 2 per shot (no predict double-spend)")

	# Boomerang: a fresh throw must be accepted (predict used to set in_flight on the shared entry -> host rejected).
	await _equip(rig, &"melee", &"unfinished_p_boomerang")
	n0 = _fired.size()
	var r0 := _rejects.size()
	var okb: bool = rig._local_fire(&"melee", {}, false)
	await H.await_physics(self, 2)
	H.ok(okb and _fired.size() - n0 == 1 and _rejects.size() == r0, "P0-5 boomerang: solo throw accepted (fired %d, new rejects %s)" % [_fired.size() - n0, str(_rejects.slice(r0))])
	var bst: Variant = rig.loadout.get_entry(&"melee").get("state", {})
	H.ok(bst is Dictionary and bool(bst.get("in_flight", false)), "P0-5 boomerang: host state in_flight after throw")

	# Tesla: one tick drains one tick's worth (not 2x).
	await _equip(rig, &"primary", &"tesla_arc_rifle")
	var te: Dictionary = rig.loadout.get_entry(&"primary")
	var tst: Dictionary = rig.get_stats(&"primary")
	var tp: Dictionary = tst.get("params", {})
	var batt := float(tp.get("battery", 100.0))
	te["energy"] = batt
	var tick_drain := float(tp.get("drain_per_sec", 0.0)) / maxf(1.0, float(tp.get("tick_hz", 10.0)))
	var okt: bool = rig._local_fire(&"primary", {}, false)
	await H.await_physics(self, 1)
	var drained := batt - float(rig.loadout.get_entry(&"primary").get("energy", batt))
	print("tesla tick drain expected ~%.3f, got %.3f" % [tick_drain, drained])
	H.ok(okt and drained > 0.0 and drained <= tick_drain * 1.5 + 0.01, "P0-5 tesla: one tick drains 1x (%.3f, expected ~%.3f)" % [drained, tick_drain])

	# ---- Library Mode: active weapon's aggro_radius_mult -> owner meta pve_aggro_radius_mult (host), cleared on switch.
	await _equip(rig, &"primary", &"zucrow_carbine")
	H.ok(rig.apply_mod(&"primary", &"library_mode"), "apply_mod library_mode on primary")
	await H.await_physics(self, 1)
	H.near(float(player.get_meta(&"pve_aggro_radius_mult", 1.0)), 0.5, 0.001, "library_mode: owner pve_aggro_radius_mult 0.5 while primary active")
	rig.switch_slot(&"secondary")
	await H.await_physics(self, 1)
	H.ok(not player.has_meta(&"pve_aggro_radius_mult"), "library_mode: meta cleared when switching to an unmodded slot")
	rig.switch_slot(&"primary")
	await H.await_physics(self, 1)
	H.near(float(player.get_meta(&"pve_aggro_radius_mult", 1.0)), 0.5, 0.001, "library_mode: meta restored on switch back")

	# ================================================================ Part 2: remote client abuse
	player.peer_id = 2
	H.eq(rig.get_owner_peer_id(), 2, "owner flipped to remote peer 2")
	H.eq(rig._my_id(), 1, "test process is host peer 1")

	# ---- catch abuse: carbine spam with catch=true must still hit the rate bucket.
	await _equip(rig, &"primary", &"zucrow_carbine")
	rig.loadout.get_entry(&"primary")["mag"] = 999.0
	var ok_n := 0
	var rate_n := 0
	for _i in 12:
		var rc: Dictionary = H.request_fire_as_client(rig, &"primary", dummy, {"catch": true})
		if bool(rc.get("ok", false)):
			ok_n += 1
		elif str(rc.get("reason", "")) == "rate":
			rate_n += 1
	H.ok(ok_n <= 4 and rate_n >= 8, "catch abuse: carbine catch-spam rate limited (ok %d, rate %d of 12)" % [ok_n, rate_n])
	var sc: Dictionary = rig._sanitize_params({"catch": true}, &"primary", rig.get_stats(&"primary"), 2)
	H.ok(not sc.has("catch"), "catch stripped for non-boomerang")

	# ---- forged rail charge (no trigger-down notice).
	await _equip(rig, &"heavy", &"lorentz_railgun")
	var rst: Dictionary = rig.get_stats(&"heavy")
	var cs := maxf(0.01, float(rst.get("charge_sec", 0.35)))
	var forged := {"charge": 1.0, "hold_sec": 5.0, "charged": true, "host_charge": 1.0, "host_hold_sec": 5.0}
	var s1: Dictionary = rig._sanitize_params(forged, &"heavy", rst, 2)
	H.ok(float(s1.get("host_hold_sec", 99.0)) <= 0.15 + 1e-4, "forged rail: host_hold_sec clamped to tolerance (%s)" % str(s1.get("host_hold_sec")))
	H.ok(float(s1.get("host_charge", 99.0)) <= 0.15 / cs + 1e-4, "forged rail: host_charge clamped (%s <= %.3f)" % [str(s1.get("host_charge")), 0.15 / cs])
	H.ok(not s1.has("charged"), "forged rail: client 'charged' flag stripped")
	# Real hold: trigger-down notice, then 0.5 s.
	rig._host_trigger_down(2, &"heavy")
	await H.await_sec(self, 0.5)
	var s2: Dictionary = rig._sanitize_params({"charge": 1.0, "hold_sec": 0.5}, &"heavy", rst, 2)
	H.ok(float(s2.get("host_hold_sec", 0.0)) >= 0.45 and float(s2.get("host_charge", 0.0)) >= 0.99, "honest rail hold 0.5 s: host_hold_sec %s, host_charge %s" % [str(s2.get("host_hold_sec")), str(s2.get("host_charge"))])
	var s3: Dictionary = rig._sanitize_params({"charge": 1.0, "hold_sec": 0.5}, &"heavy", rst, 2)
	H.ok(float(s3.get("host_charge", 99.0)) <= 0.15 / cs + 1e-4, "replayed release without new trigger-down is clamped again (%s)" % str(s3.get("host_charge")))
	H.ok(rig._sanitize_params({"charge": 1.0}, &"heavy", rst, 1).get("host_charge", 0.0) == 1.0, "host-local sender (peer 1) is trusted")
	rig._host_trigger_down(3, &"heavy")
	H.ok(rig._host_hold_sec(&"heavy") <= 0.0, "trigger-down from a non-owner peer ignored")
	# End-to-end: forged remote rail shot is not honored as charged (rail rejects it 'undercharged').
	rig.loadout.get_entry(&"heavy")["mag"] = 5.0
	var rr: Dictionary = H.request_fire_as_client(rig, &"heavy", dummy, forged)
	H.eq(str(rr.get("reason", "ok")), "undercharged", "forged remote rail shot rejected by host as undercharged")
	H.near(float(rig.loadout.get_entry(&"heavy").get("mag", 0.0)), 5.0, 0.01, "forged remote rail shot spent no ammo")

	# ---- forged sledge slam.
	await _equip(rig, &"melee", &"boilermaker_sledge")
	var mst: Dictionary = rig.get_stats(&"melee")
	var slam_sec := float(mst.get("params", {}).get("slam_hold_sec", 0.7))
	var m1: Dictionary = rig._sanitize_params({"hold_sec": 5.0, "slam": true, "charge": 1.0}, &"melee", mst, 2)
	H.ok(not bool(m1.get("slam", true)), "forged slam without trigger-down -> slam false")
	rig._host_trigger_down(2, &"melee")
	await H.await_sec(self, slam_sec + 0.1)
	var m2: Dictionary = rig._sanitize_params({"hold_sec": slam_sec + 0.1}, &"melee", mst, 2)
	H.ok(bool(m2.get("slam", false)), "honest slam hold %.2f s -> slam true (host_hold_sec %s)" % [slam_sec + 0.1, str(m2.get("host_hold_sec"))])
	rig._host_trigger_down(2, &"melee")
	await H.await_sec(self, slam_sec + 0.1)
	var m3: Dictionary = rig._sanitize_params({"hold_sec": slam_sec + 0.1, "quick": true}, &"melee", mst, 2)
	H.ok(not bool(m3.get("slam", true)), "quick-melee never slams")

	# ---- NaN / bad args.
	rig.switch_slot(&"primary")
	await H.await_sec(self, 0.8)
	var head: Vector3 = H.head_pos(w)
	H.eq(str(H.request_fire_as_client(rig, &"primary", dummy, {}, {"dir": Vector3(NAN, 0, -1), "ignore_rate": true}).get("reason", "")), "non_finite", "NaN dir -> non_finite")
	H.eq(str(H.request_fire_as_client(rig, &"primary", dummy, {}, {"origin": Vector3(INF, 0, 0), "ignore_rate": true}).get("reason", "")), "non_finite", "INF origin -> non_finite")
	H.eq(str(H.request_fire_as_client(rig, &"primary", dummy, {}, {"dir": Vector3.ZERO, "ignore_rate": true}).get("reason", "")), "bad_dir", "zero dir -> bad_dir")
	H.eq(str(H.request_fire_as_client(rig, &"primary", dummy, {}, {"sender": 3, "ignore_rate": true}).get("reason", "")), "bad_sender", "spoofed sender 3 -> bad_sender")
	H.eq(str(H.request_fire_as_client(rig, &"primary", dummy, {}, {"origin": head + Vector3(0, 6, 0), "ignore_rate": true}).get("reason", "")), "bad_origin", "origin 6 m off -> bad_origin")
	rig.request_fire("primary", "not_a_vector", 42, 0, {})
	H.eq(str(rig.last_reject_reason), "bad_args", "request_fire with non-Vector3 args -> bad_args")
	var sn: Dictionary = rig._sanitize_params({"charge": NAN, "hold_sec": INF, "v": Vector3(NAN, 0, 0), "obj": dummy, "arr": [1, 2]}, &"primary", rig.get_stats(&"primary"), 2)
	H.ok(not sn.has("v") and not sn.has("obj") and not sn.has("arr"), "sanitize strips non-finite vectors, objects, arrays (%s)" % str(sn.keys()))
	H.ok(not sn.has("charge") or is_finite(float(sn["charge"])), "sanitize: NaN charge never survives")
	H.ok(not sn.has("hold_sec") or is_finite(float(sn["hold_sec"])), "sanitize: INF hold_sec never survives")

	# ---- loadout abuse (A's Loadout.sanitize_lobby, used by the rig's host path).
	var evil := {"primary": {"id": "zucrow_carbine", "tier": 7, "mods": ["hail_purdue_keychain"], "mag": 9999, "reserve": 9999},
		"heavy": {"id": "lorentz_railgun", "tier": 3}, "secondary": "tesla_arc_rifle", "bogus": "zucrow_carbine", "gadget1": 12345}
	var lo: RefCounted = LoadoutScript.sanitize_lobby(evil)
	H.ok(lo != null, "sanitize_lobby returns a Loadout")
	if lo != null:
		if lo.has_slot(&"primary"):
			var pe: Dictionary = lo.get_entry(&"primary")
			H.eq(int(pe.get("tier", -1)), 0, "loadout abuse: tier forced to 0")
			H.eq((pe.get("mods", []) as Array).size(), 0, "loadout abuse: mods stripped")
			H.ok(float(pe.get("mag", 0.0)) <= float(lo.stats(&"primary").get("mag", 0.0)) + 0.01, "loadout abuse: mag not client-controlled (%s)" % str(pe.get("mag")))
		var sec_id := str(lo.get_entry(&"secondary").get("id", "")) if lo.has_slot(&"secondary") else ""
		H.ok(sec_id != "tesla_arc_rifle", "loadout abuse: primary weapon in secondary slot rejected (%s)" % sec_id)
		var hv := str(lo.get_entry(&"heavy").get("id", "")) if lo.has_slot(&"heavy") else ""
		var heavy_starters: Variant = WeaponDB.starters().get("heavy", [])
		var rail_is_starter := heavy_starters is Array and (heavy_starters as Array).has("lorentz_railgun")
		H.ok(hv != "lorentz_railgun" or rail_is_starter, "loadout abuse: non-starter heavy rejected (%s, starter=%s)" % [hv, rail_is_starter])

	H.done(self)
