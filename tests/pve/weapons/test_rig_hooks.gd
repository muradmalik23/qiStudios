extends SceneTree
## Rig parts of four request docs addressed to weapons:
##  A combat_to_weapons_rig_hooks   (host never gates on its own combat_enabled, downed/dead, outgoing mult, owner props)
##  B hud_to_weapons_ammo_state_keys (ammo-state keys + fire_mode label, loadout view gadget keys, charge progress)
##  C reststops_to_weapons_shop_api  (refill_slot int/name/id, add_charges by id, apply_mod roll, perk multipliers, skins)
##  D audio_to_weapons_double_triggers (each rig event plays exactly once through AudioDirector)

const H := preload("res://tests/pve/weapons/_harness.gd")


class FakeAudio extends Node:
	var log: Array = []

	func play_weapon(id, event, pos = null, _opts: Dictionary = {}) -> void:
		log.append(["w", StringName(str(id)), StringName(str(event)), pos])

	func play_sfx(id, pos = null, _opts: Dictionary = {}) -> void:
		log.append(["s", StringName(str(id)), &"", pos])

	func count(event: StringName, id: StringName = &"") -> int:
		var n := 0
		for e in log:
			if e[0] == "w" and e[2] == event and (id == &"" or e[1] == id):
				n += 1
		return n


func _initialize() -> void:
	_run.call_deferred()


func _equip(rig: Node, slot: StringName, id: StringName, tier: int = 0, switch := true) -> void:
	if rig.loadout.has_slot(slot):
		rig.loadout.remove(slot)
	rig.give_weapon(slot, id, tier)
	if switch:
		rig.switch_slot(slot)
	await H.await_sec(self, 0.5)


func _hp_drop(dummy: Node, f: Callable) -> float:
	var before := float(dummy.get("hp"))
	f.call()
	return before - float(dummy.get("hp"))


func _run() -> void:
	# ---- fake AudioDirector (swap out the real autoload if present)
	var real_ad := root.get_node_or_null(^"AudioDirector")
	if real_ad != null:
		real_ad.name = "AudioDirectorReal"
	var ad := FakeAudio.new()
	ad.name = "AudioDirector"
	root.add_child(ad)

	var w: Dictionary = H.build(self, {"watchdog_sec": 200.0})
	await H.await_physics(self, 3)
	var rig: Node = w.rig
	var player: Node = w.player
	var dummy: Node = H.spawn_dummy(w, Vector3(0, 0, -8), 1.0e7)
	await H.await_physics(self, 2)

	# ================================================================ A. rig hooks
	H.ok(rig.has_method(&"set_local_controlled") and rig.has_method(&"set_downed"), "A: set_local_controlled / set_downed exist")
	await _equip(rig, &"primary", &"zucrow_carbine")
	rig.set_combat_enabled(false)
	H.eq(rig._slot_block_reason(&"primary"), "combat_disabled", "A: local path still gated by combat_enabled=false")
	H.eq(rig._slot_block_reason(&"primary", false), "", "A: host path ignores the host's own combat_enabled")
	player.peer_id = 2   # remote shooter on a host copy (PlayerController forces combat_enabled false there)
	rig.loadout.get_entry(&"primary")["mag"] = 30.0
	var r1: Dictionary = H.request_fire_as_client(rig, &"primary", dummy, {}, {"ignore_rate": true})
	H.ok(bool(r1.get("ok", false)), "A: remote fire accepted while host rig combat_enabled=false (reason %s)" % str(r1.get("reason", "")))
	rig.set_combat_enabled(true)
	# downed: primary rejected 'downed', secondary allowed (host checks shooter.can_use_primary()).
	player.set_downed(true)
	var r2: Dictionary = H.request_fire_as_client(rig, &"primary", dummy, {}, {"ignore_rate": true})
	H.eq(str(r2.get("reason", "ok")), "downed", "A: downed remote shooter primary fire rejected 'downed'")
	player.set_downed(false)
	player.life_state = 2
	var r3: Dictionary = H.request_fire_as_client(rig, &"primary", dummy, {}, {"ignore_rate": true})
	H.eq(str(r3.get("reason", "ok")), "cannot_use", "A: DEAD shooter (can_use_weapons false) rejected 'cannot_use'")
	player.life_state = 0
	player.peer_id = 1
	# local set_downed forces the secondary slot.
	rig.set_downed(true)
	await H.await_physics(self, 1)
	H.eq(rig.get_active_slot(), &"secondary", "A: set_downed(true) forces the secondary slot")
	H.ok(not rig.switch_slot(&"primary"), "A: switching off secondary refused while downed")
	rig.set_downed(false)
	# outgoing damage mult: downed x0.5 through ctx.deal_damage
	var cst: Dictionary = rig.get_stats(&"secondary")
	var ctx = H.make_ctx(w, StringName(str(cst.get("id", "slide_rule_sidearm"))), cst, rig.get_slot_entry(&"secondary"))
	var d_alive := _hp_drop(dummy, func(): ctx.deal_damage(dummy, 100.0, &"kinetic", dummy.global_position))
	player.set_downed(true)
	var d_down := _hp_drop(dummy, func(): ctx.deal_damage(dummy, 100.0, &"kinetic", dummy.global_position))
	player.set_downed(false)
	H.near(d_down / maxf(0.001, d_alive), 0.5, 0.01, "A: ctx damage applies get_outgoing_damage_mult (downed %.1f vs alive %.1f)" % [d_down, d_alive])
	# owner props: weapon_id / loadout / tier written by the host on switch.
	await _equip(rig, &"heavy", &"lorentz_railgun", 2)
	H.eq(String(player.weapon_id), "lorentz_railgun", "A: owner.weapon_id written on switch")
	H.ok(player.loadout is Dictionary and (player.loadout as Dictionary).has("heavy") and int(player.loadout["heavy"].get("tier", -1)) == 2, "A: owner.loadout summary written with tier")
	H.eq(int(player.get_meta(&"weapon_tier", -1)), 2, "A: owner meta weapon_tier = active tier")

	# ================================================================ B. HUD keys
	rig.switch_slot(&"primary")
	await H.await_physics(self, 1)
	var am: Dictionary = rig.get_ammo_state()
	var missing: Array = []
	for k in ["weapon_id", "slot", "name", "tier", "tier_name", "mag", "mag_size", "reserve", "is_reloading", "reload_remaining",
			"energy", "energy_max", "charges", "charges_max", "grenade_count", "fire_mode", "fire_mode_raw", "cooldown", "cooldown_max", "reload_sec", "charge"]:
		if not am.has(k):
			missing.append(k)
	H.ok(missing.is_empty(), "B: get_ammo_state has all HUD keys (missing %s)" % str(missing))
	H.eq(str(am.get("fire_mode", "")), "AUTO", "B: carbine fire_mode label AUTO")
	H.ok(str(am.get("name", "")) != "" and str(am.get("name", "")) != "zucrow_carbine", "B: name is the display name (%s)" % str(am.get("name", "")))
	rig.switch_slot(&"heavy")
	await H.await_physics(self, 1)
	H.eq(str(rig.get_ammo_state().get("fire_mode", "")), "CHARGE", "B: railgun fire_mode label CHARGE")
	H.eq(int(rig.get_ammo_state().get("tier", -1)), 2, "B: ammo_state tier = 2 for the Senior rail")
	rig.switch_slot(&"secondary")
	await H.await_physics(self, 1)
	H.eq(str(rig.get_ammo_state().get("fire_mode", "")), "SEMI", "B: sidearm fire_mode label SEMI")
	await _equip(rig, &"primary", &"tesla_arc_rifle")
	H.eq(str(rig.get_ammo_state().get("fire_mode", "")), "BEAM", "B: tesla fire_mode label BEAM")
	await _equip(rig, &"gadget2", &"pete_bot_drone", 0, false)
	var lv: Array = rig.get_loadout_view()
	var g2: Dictionary = {}
	for v in lv:
		if v.get("slot") == &"gadget2":
			g2 = v
	var lmiss: Array = []
	for k in ["slot", "id", "name", "tier", "mag", "reserve", "charges", "charges_max", "cooldown", "cooldown_max", "cooldown_frac", "fire_mode"]:
		if not g2.has(k):
			lmiss.append(k)
	H.ok(not g2.is_empty() and lmiss.is_empty(), "B: loadout view gadget entry has cooldown/charges_max/name/tier (missing %s)" % str(lmiss))
	rig.loadout.get_entry(&"gadget2")["cooldown"] = 7.0
	rig._tick_entries(0.0, rig._now())
	var g2b: Dictionary = {}
	for v in rig.get_loadout_view():
		if v.get("slot") == &"gadget2":
			g2b = v
	H.near(float(g2b.get("cooldown", 0.0)), 7.0, 0.01, "B: gadget cooldown seconds exposed (7s)")
	rig.loadout.get_entry(&"gadget2")["cooldown"] = 0.0
	# charge progress (rail)
	rig.switch_slot(&"heavy")
	await H.await_sec(self, 0.5)
	rig.loadout.get_entry(&"heavy")["mag"] = 5.0
	H.near(rig.get_charge_progress(), 0.0, 1e-4, "B: charge progress 0 when idle")
	ad.log.clear()
	rig.set_trigger(true)
	await H.await_sec(self, 0.15)
	var cp: float = rig.get_charge_progress()
	H.ok(cp > 0.0 and cp <= 1.0, "B: charge progress in (0,1] while charging rail (%.3f)" % cp)
	await H.await_sec(self, 0.6)
	H.near(rig.get_charge_progress(), 1.0, 1e-4, "B: charge progress clamps at 1.0")
	H.eq(ad.count(&"charge", &"lorentz_railgun"), 1, "D: rail charge cue played exactly once")
	rig.set_trigger(false)
	await H.await_physics(self, 3)
	H.near(rig.get_charge_progress(), 0.0, 1e-4, "B: charge progress back to 0 after release")

	# ================================================================ C. shop API
	await _equip(rig, &"primary", &"zucrow_carbine")
	var pe: Dictionary = rig.loadout.get_entry(&"primary")
	var se: Dictionary = rig.loadout.get_entry(&"secondary")
	var sst: Dictionary = rig.get_stats(&"secondary")
	pe["reserve"] = 0.0
	se["reserve"] = 0.0
	se["mag"] = 0.0
	var sec_inf := bool(sst.get("infinite_reserve", false))
	H.ok(rig.refill_slot(0, 1.0), "C: refill_slot(int 0) accepted")
	H.near(float(pe.get("reserve", 0.0)), float(rig.get_stats(&"primary").get("reserve", 0)), 0.01, "C: refill_slot(0) filled primary reserve")
	H.near(float(se.get("reserve", 0.0)) + float(se.get("mag", 0.0)), 0.0, 0.01, "C: refill_slot(0) did NOT touch secondary")
	H.ok(rig.refill_slot(&"secondary", 1.0), "C: refill_slot(&\"secondary\") accepted")
	H.ok(float(se.get("mag", 0.0)) > 0.0 or float(se.get("reserve", 0.0)) > 0.0, "C: refill_slot(secondary) refilled it (inf=%s mag %.0f res %.0f)" % [str(sec_inf), float(se.get("mag", 0.0)), float(se.get("reserve", 0.0))])
	H.ok(not rig.refill_slot(99, 1.0), "C: refill_slot(bad index) returns false")
	await _equip(rig, &"gadget1", &"textbook_grenade", 0, false)
	var ge: Dictionary = rig.loadout.get_entry(&"gadget1")
	var gmax := float(rig.get_stats(&"gadget1").get("mag", 0))
	ge["mag"] = 0.0
	H.ok(rig.add_charges(&"textbook_grenade", 1), "C: add_charges(weapon id) accepted")
	H.near(float(ge.get("mag", 0.0)), 1.0, 0.01, "C: add_charges(id, 1) -> 1 grenade")
	rig.add_charges(4, 99)
	H.near(float(ge.get("mag", 0.0)), gmax, 0.01, "C: add_charges(int 4 = gadget1, 99) capped at carry max %.0f" % gmax)
	H.ok(not rig.add_charges(&"bluelight_emp", 1) or rig.loadout.slot_for_id(&"bluelight_emp") != &"", "C: add_charges(unheld id) returns false")
	await _equip(rig, &"primary", &"zucrow_carbine")
	H.ok(rig.apply_mod(0, &"library_mode", 0.7), "C: apply_mod(int slot, mod, roll) accepted")
	var rolls: Dictionary = rig.get_slot_entry(&"primary").get("state", {}).get("mod_rolls", {})
	H.near(float(rolls.get("library_mode", -1.0)), 0.7, 1e-4, "C: apply_mod stored the roll in entry.state.mod_rolls")
	H.ok(rig.set_mod_roll(&"primary", &"library_mode", 0.2), "C: set_mod_roll accepted")
	rolls = rig.get_slot_entry(&"primary").get("state", {}).get("mod_rolls", {})
	H.near(float(rolls.get("library_mode", -1.0)), 0.2, 1e-4, "C: set_mod_roll replaced the roll")

	# ---- perks (FakePlayer has no get_stat_mult; PerkService absent -> owner meta perk_mods)
	await _equip(rig, &"primary", &"zucrow_carbine")
	await _equip(rig, &"gadget2", &"pete_bot_drone", 0, false)
	rig.switch_slot(&"primary")
	await H.await_physics(self, 2)
	var base_st: Dictionary = rig.get_stats(&"primary")
	var iv0: float = rig._interval(rig._stats(&"primary"), false)
	rig.loadout.get_entry(&"primary")["mag"] = 0.0
	var rl0: float = float(rig._make_reload(&"primary").get("total", 0.0))
	var mag0 := int(rig.get_ammo_state().get("mag_size", 0))
	var spr0 := float(base_st.get("spread_deg", 0.0))
	var gde: Dictionary = rig.loadout.get_entry(&"gadget2")
	gde["cooldown"] = 10.0
	rig._tick_entries(1.0, rig._now())
	var cd0 := 10.0 - float(gde.get("cooldown", 10.0))
	var pctx = H.make_ctx(w, &"zucrow_carbine", rig._stats(&"primary"), rig.get_slot_entry(&"primary"))
	var dmg0 := _hp_drop(dummy, func(): pctx.deal_damage(dummy, 100.0, &"kinetic", dummy.global_position))
	player.set_meta(&"perk_mods", {"dmg": 2.0, "fire_rate": 2.0, "reload": 2.0, "mag_size": 1.5, "gadget_recharge": 2.0, "spread": 0.5})
	rig.refresh_perks()
	var iv1: float = rig._interval(rig._stats(&"primary"), false)
	rig.loadout.get_entry(&"primary")["mag"] = 0.0
	var rl1: float = float(rig._make_reload(&"primary").get("total", 0.0))
	var mag1 := int(rig.get_ammo_state().get("mag_size", 0))
	var spr1 := float(rig.get_stats(&"primary").get("spread_deg", 0.0))
	gde["cooldown"] = 10.0
	rig._tick_entries(1.0, rig._now())
	var cd1 := 10.0 - float(gde.get("cooldown", 10.0))
	var dmg1 := _hp_drop(dummy, func(): pctx.deal_damage(dummy, 100.0, &"kinetic", dummy.global_position))
	H.near(iv1, iv0 / 2.0, 1e-4, "C perk fire_rate x2: interval %.4f -> %.4f" % [iv0, iv1])
	H.near(rl1, rl0 / 2.0, 1e-3, "C perk reload x2 (speed): reload %.3f -> %.3f s" % [rl0, rl1])
	H.eq(mag1, roundi(mag0 * 1.5), "C perk mag_size x1.5: mag %d -> %d" % [mag0, mag1])
	H.near(spr1, spr0 * 0.5, 1e-4, "C perk spread x0.5: spread_deg %.3f -> %.3f" % [spr0, spr1])
	H.near(cd1, cd0 * 2.0, 1e-3, "C perk gadget_recharge x2: cooldown per 1 s %.2f -> %.2f" % [cd0, cd1])
	H.near(dmg1 / maxf(0.001, dmg0), 2.0, 0.01, "C perk dmg x2: %.1f -> %.1f" % [dmg0, dmg1])
	# reload to the perked mag size
	rig.loadout.get_entry(&"primary")["reserve"] = 500.0
	rig.loadout.get_entry(&"primary")["mag"] = 0.0
	H.ok(rig.reload(), "C perk mag_size: reload started")
	await H.await_sec(self, rl1 + 0.3)
	H.near(float(rig.loadout.get_entry(&"primary").get("mag", 0.0)), float(mag1), 0.01, "C perk mag_size: reload fills to %d" % mag1)
	# perked mag survives Loadout refill / clamp / net sync (A's mag_mult_source wiring)
	H.ok(rig.refill_slot(&"primary", 1.0), "C perk mag_size: refill_slot accepted")
	H.near(float(rig.loadout.get_entry(&"primary").get("mag", 0.0)), float(mag1), 0.01, "C perk mag_size x1.5 survives refill_slot (mag %d)" % mag1)
	if rig.loadout.has_method(&"effective_max_mag"):
		H.near(float(rig.loadout.effective_max_mag(&"primary")), float(mag1), 0.01, "C perk mag_size: Loadout.effective_max_mag == rig mag_size %d" % mag1)
	var lnet: Dictionary = rig.loadout.to_net()
	rig._sync_loadout(lnet, rig.active_slot, rig._sw_seq)
	H.near(float(rig.loadout.get_entry(&"primary").get("mag", 0.0)), float(mag1), 0.01, "C perk mag_size survives _sync_loadout into the existing loadout")
	rig.loadout = null
	rig._sync_loadout(lnet, &"primary", rig._sw_seq)
	H.near(float(rig.loadout.get_entry(&"primary").get("mag", 0.0)), float(mag1), 0.01, "C perk mag_size survives _sync_loadout into a FRESH loadout (source wired before from_net)")
	# garbage values -> neutral
	player.set_meta(&"perk_mods", {"dmg": NAN, "fire_rate": -3.0, "reload": "fast", "mag_size": INF})
	rig.refresh_perks()
	var pm: Dictionary = rig.get_perk_mults()
	H.ok(is_equal_approx(float(pm["dmg"]), 1.0) and is_equal_approx(float(pm["fire_rate"]), 1.0) and is_equal_approx(float(pm["reload"]), 1.0) and is_equal_approx(float(pm["mag_size"]), 1.0), "C perk garbage (NaN/neg/string/inf) -> 1.0 (%s)" % str(pm))
	player.remove_meta(&"perk_mods")
	rig.refresh_perks()
	H.near(rig._interval(rig._stats(&"primary"), false), iv0, 1e-5, "C perk removed -> base interval restored")
	H.near(float(rig.loadout.get_entry(&"primary").get("mag", 0.0)), float(mag0), 0.01, "C perk removed -> perked full mag clamped back to base %d" % mag0)
	player.set_meta(&"perk_mods", {"mag_size": 1.5})
	rig.refresh_perks()
	H.near(float(rig.loadout.get_entry(&"primary").get("mag", 0.0)), float(mag1), 0.01, "C perk re-added -> full mag topped up to %d via refresh_mag_mult" % mag1)
	player.remove_meta(&"perk_mods")
	rig.refresh_perks()

	# ---- skins (H1's WeaponSkins): rig resolves owner meta weapon_skins by weapon id or slot
	player.set_meta(&"weapon_skins", {"textbook_grenade": "waffle_fry"})
	H.eq(String(rig._skin_for(&"textbook_grenade")), "waffle_fry", "C skins: weapon_skins[weapon_id] resolved")
	player.set_meta(&"weapon_skins", {"gadget1": "waffle_fry"})
	H.eq(String(rig._skin_for(&"textbook_grenade")), "waffle_fry", "C skins: weapon_skins[slot] (ShopService format) resolved")
	player.set_meta(&"weapon_skins", {"textbook_grenade": "no_such_skin"})
	H.eq(String(rig._skin_for(&"textbook_grenade")), "", "C skins: unknown skin ignored")
	player.remove_meta(&"weapon_skins")

	# ================================================================ D. audio: every rig event exactly once
	await _equip(rig, &"primary", &"zucrow_carbine")
	await H.await_sec(self, 0.4)
	rig.loadout.get_entry(&"primary")["mag"] = 30.0
	ad.log.clear()
	var okf: bool = rig._local_fire(&"primary", {}, false)
	await H.await_physics(self, 3)
	H.ok(okf, "D: local carbine shot fired")
	H.eq(ad.count(&"fire", &"zucrow_carbine"), 1, "D: one local shot (solo host: predict + host fx) -> exactly 1 'fire'")
	ad.log.clear()
	rig.switch_slot(&"secondary")
	await H.await_physics(self, 2)
	H.eq(ad.count(&"equip"), 1, "D: one switch -> exactly 1 'equip'")
	ad.log.clear()
	rig.switch_slot(&"primary")
	await H.await_sec(self, 0.5)
	rig.loadout.get_entry(&"primary")["mag"] = 0.0
	rig.loadout.get_entry(&"primary")["reserve"] = 100.0
	ad.log.clear()
	rig._try_fire(&"primary", {}, false, true)
	await H.await_physics(self, 2)
	H.eq(ad.count(&"empty"), 1, "D: dry fire -> exactly 1 'empty'")
	H.eq(ad.count(&"reload"), 1, "D: dry fire auto-reload -> exactly 1 'reload'")
	await H.await_sec(self, 2.2)
	ad.log.clear()
	rig.loadout.get_entry(&"primary")["mag"] = 5.0
	rig.reload()
	await H.await_physics(self, 2)
	H.eq(ad.count(&"reload"), 1, "D: manual reload -> exactly 1 'reload'")
	await H.await_sec(self, 2.2)
	# grenade throw (quick slot) -> exactly one 'fire' for the textbook
	await _equip(rig, &"gadget1", &"textbook_grenade", 0, false)
	ad.log.clear()
	var okg: bool = rig._local_fire(&"gadget1", {}, false)
	await H.await_physics(self, 3)
	H.ok(okg, "D: textbook throw fired")
	H.eq(ad.count(&"fire", &"textbook_grenade"), 1, "D: textbook throw -> exactly 1 'fire'")
	# remote shooter on the host: host hears it once (positional), never 2D equip/reload for the peer
	player.peer_id = 2
	rig.set_local_controlled(false)   # PlayerController does this for a remote puppet at spawn
	ad.log.clear()
	rig.switch_slot(&"secondary")
	await H.await_physics(self, 2)
	H.eq(ad.count(&"equip"), 0, "D: host-side switch of a REMOTE player's rig plays no 2D 'equip' on the host")
	rig.switch_slot(&"primary")
	await H.await_physics(self, 2)
	rig.loadout.get_entry(&"primary")["mag"] = 30.0
	ad.log.clear()
	var rr: Dictionary = H.request_fire_as_client(rig, &"primary", dummy, {}, {"ignore_rate": true})
	await H.await_physics(self, 2)
	var rfire := ad.count(&"fire", &"zucrow_carbine")
	var rpos: Variant = null
	for e in ad.log:
		if e[0] == "w" and e[2] == &"fire":
			rpos = e[3]
	H.ok(bool(rr.get("ok", false)) and rfire == 1 and rpos is Vector3, "D: remote client's shot -> host plays exactly 1 positional 'fire' (count %d, pos %s)" % [rfire, str(rpos)])
	player.peer_id = 1
	rig.set_local_controlled(true)

	H.done(self)
