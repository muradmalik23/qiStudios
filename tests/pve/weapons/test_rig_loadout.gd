extends SceneTree
## WeaponRig loadout / shop API / viewmodel + pose tests (worker B).

const H := preload("res://tests/pve/weapons/_harness.gd")
const WeaponDB := preload("res://data/weapons/weapon_db.gd")

var _changed: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _id_of_kind(kind: String) -> StringName:
	for id in WeaponDB.all_ids():
		if str(WeaponDB.get_def(id).get("kind", "")) == kind:
			return StringName(str(id))
	return &""


func _on_changed(peer, slot, id) -> void:
	_changed.append([peer, slot, id])


func _run() -> void:
	var w: Dictionary = H.build(self, {})
	await H.await_physics(self, 3)
	var rig: Node = w.rig
	var player: Node = w.player
	H.ok(rig != null, "rig instantiated")
	var bus: Node = root.get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal(&"weapon_changed"):
		bus.connect(&"weapon_changed", _on_changed)

	# starter loadout
	var view: Array = rig.get_loadout_view()
	H.eq(view.size(), 6, "loadout view has 6 entries")
	H.eq(rig.get_active_weapon_id(), &"zucrow_carbine", "starter active = zucrow_carbine")
	H.eq(rig.get_active_slot(), &"primary", "starter active slot primary")
	H.ok(bool(view[2].get("empty", false)), "heavy slot empty in starter")
	H.eq(StringName(str(view[4].get("id", ""))), &"textbook_grenade", "gadget1 textbook")
	H.ok(int(view[4].get("charges", 0)) > 0 and int(view[4].get("charges", 0)) == int(view[4].get("charges_max", -1)), "gadget1 charges full (%s/%s)" % [view[4].get("charges"), view[4].get("charges_max")])
	H.eq(StringName(str(player.weapon_id)), &"zucrow_carbine", "host wrote owner.weapon_id")
	var st: Dictionary = rig.get_ammo_state()
	for k in ["weapon_id", "mag", "reserve", "mag_size", "is_reloading", "slot", "tier", "tier_color", "energy", "charges", "max_mag", "max_reserve", "grenade_count", "grenade_type", "fire_mode"]:
		H.ok(st.has(k), "ammo_state has key " + k)
	H.ok(int(st.mag) > 0 and int(st.mag) == int(st.mag_size), "carbine mag full %s/%s" % [st.mag, st.mag_size])
	H.eq(rig.get_grenade_count(), int(view[4].get("charges", 0)), "get_grenade_count == gadget1 mag")

	# give / duplicate upgrade / mods / upgrade
	var rail := _id_of_kind("rail")
	H.ok(rail != &"", "railgun id found: " + String(rail))
	H.ok(rig.give_weapon(&"heavy", rail, 0), "give_weapon heavy railgun")
	H.eq(StringName(str(rig.get_slot_entry(&"heavy").get("id", ""))), rail, "heavy holds railgun")
	H.ok(rig.give_weapon(&"primary", &"zucrow_carbine", 0), "duplicate carbine accepted")
	H.eq(int(rig.get_slot_entry(&"primary").get("tier", -1)), 1, "duplicate pickup upgrades tier 0 -> 1")
	var modded := false
	for mid in WeaponDB.mod_ids():
		if rig.apply_mod(&"primary", mid, 0.5):
			modded = true
			H.ok((rig.get_slot_entry(&"primary").get("mods", []) as Array).has(StringName(str(mid))), "mod %s stored" % mid)
			H.ok(rig.get_stats(&"primary").get("mods", []).size() == 1, "stats reflect mod")
			break
	H.ok(modded, "some mod applies to carbine")
	H.ok(rig.give_weapon(&"primary", &"zucrow_carbine", 0), "second duplicate")
	H.eq(int(rig.get_slot_entry(&"primary").get("tier", -1)), 2, "duplicate tier capped path -> 2")
	H.ok(rig.give_weapon(&"primary", &"zucrow_carbine", 0), "third duplicate")
	H.eq(int(rig.get_slot_entry(&"primary").get("tier", -1)), 2, "duplicate cap stays Junior(2)")
	H.ok(rig.upgrade_weapon(&"primary"), "bench upgrade 2 -> 3")
	H.eq(int(rig.get_slot_entry(&"primary").get("tier", -1)), 3, "tier 3 after upgrade")

	# refill / charges
	var g1: Dictionary = rig.get_slot_entry(&"gadget1")
	rig.loadout.get_entry(&"gadget1")["mag"] = 0.0
	H.ok(rig.add_charges(&"gadget1", 1), "add_charges ok")
	H.near(float(rig.get_slot_entry(&"gadget1").mag), 1.0, 0.001, "gadget1 +1 charge")
	rig.add_charges(&"gadget1", 99)
	H.near(float(rig.get_slot_entry(&"gadget1").mag), float(g1.mag), 0.001, "add_charges capped at max")
	rig.loadout.get_entry(&"secondary")["mag"] = 0.0
	rig.loadout.get_entry(&"secondary")["reserve"] = 0.0
	H.ok(rig.refill_slot(&"secondary", 1.0), "refill_slot ok")
	H.ok(float(rig.get_slot_entry(&"secondary").mag) > 0.0, "refill_slot refilled mag")
	rig.loadout.get_entry(&"primary")["reserve"] = 0.0
	rig.refill_ammo(1.0)
	H.ok(float(rig.get_slot_entry(&"primary").reserve) > 0.0, "refill_ammo refilled reserve")

	# switching + events
	_changed.clear()
	H.ok(rig.switch_slot(&"heavy"), "switch to heavy")
	H.eq(rig.get_active_weapon_id(), rail, "active is railgun")
	H.ok(_changed.size() >= 1 and StringName(str(_changed[-1][2])) == rail, "EventBus.weapon_changed emitted with railgun")
	await H.await_physics(self, 2)
	H.eq(StringName(str(player.weapon_id)), rail, "owner.weapon_id follows switch")
	H.ok(rig.cycle_weapon(1), "cycle forward")
	H.eq(rig.get_active_slot(), &"melee", "cycle heavy -> melee")
	H.ok(rig.equip_weapon(&"zucrow_carbine"), "equip_weapon by id")
	H.eq(rig.get_active_slot(), &"primary", "equip_weapon -> primary")

	# viewmodel (local rig)
	await H.await_frames(self, 3)
	var pivot: Node3D = rig.get_node_or_null("ViewmodelScalePivot")
	H.ok(pivot != null, "viewmodel pivot built for local rig")
	var model: Node3D = rig.get_weapon_mesh_node()
	H.ok(model != null and model.visible, "active viewmodel model visible")
	H.ok(model != null and model.find_child("Muzzle", true, false) != null, "viewmodel has Muzzle")
	var mz: Vector3 = rig.get_muzzle_world_position()
	var head: Vector3 = H.head_pos(w)
	H.ok(mz.is_finite() and mz.distance_to(head) < 1.5, "muzzle world pos near head (%.2f m)" % mz.distance_to(head))
	rig.switch_slot(&"secondary")
	await H.await_frames(self, 2)
	var m2: Node3D = rig.get_weapon_mesh_node()
	H.ok(m2 != null and m2 != model and m2.visible and not model.visible, "viewmodel swapped on switch")
	rig.switch_slot(&"primary")

	# ADS
	rig.set_aiming(true)
	await H.await_sec(self, 0.5)
	H.ok(rig.is_aiming(), "is_aiming with ADS input")
	H.ok(rig.get_ads_blend() > 0.9, "ads blend -> 1 (%.2f)" % rig.get_ads_blend())
	var pp: Node3D = rig.get_node("ViewmodelScalePivot/WeaponPosePivot")
	H.ok(absf(pp.position.x) < 0.1, "ADS pose centers weapon (x=%.3f)" % pp.position.x)
	rig.set_aiming(false)
	await H.await_sec(self, 0.5)
	H.ok(rig.get_ads_blend() < 0.1, "ads blend -> 0")
	# sprint pose
	rig.update_locomotion_state(1.2, true, false)
	await H.await_sec(self, 0.6)
	H.ok(pp.rotation.y > 0.3, "sprint pose rotates weapon (rot.y=%.2f)" % pp.rotation.y)
	rig.update_locomotion_state(0.0, true, false)

	# downed -> secondary only
	player.set_downed(true)
	rig.set_downed(true)
	H.eq(rig.get_active_slot(), &"secondary", "downed auto-switches to secondary")
	H.ok(not rig.switch_slot(&"primary"), "cannot switch to primary while downed")
	player.set_downed(false)
	rig.set_downed(false)

	# set_loadout dict
	H.ok(rig.set_loadout({"primary": {"id": "zucrow_carbine", "tier": 4, "mods": []}}), "set_loadout lobby dict")
	H.eq(int(rig.get_slot_entry(&"primary").tier), 4, "set_loadout tier 4")
	H.ok(rig.get_slot_entry(&"melee").size() > 0, "set_loadout fills starter melee")
	H.done(self)
