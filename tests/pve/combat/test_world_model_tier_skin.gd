extends "res://tests/pve/combat/combat_test_base.gd"
## weapons_to_combat_world_model_tier_skin: third-person weapon models carry the active weapon's tier and
## equipped skin. Host computes synced weapon_tier/weapon_skin from loadout + metas; avatar rebuilds on
## tier/skin change; both props are in the StateSync replication config (so remotes get them).

const AvatarScript := preload("res://gameplay/revive/PlayerAvatar.gd")
const SKIN_WEAPON := &"textbook_grenade"
const SKIN_ID := &"waffle_fry"


func _run() -> void:
	# --- replication config carries the props
	var packed: PackedScene = load(PLAYER_SCENE_PATH)
	var probe: Node = packed.instantiate()
	var sync := probe.get_node_or_null("StateSync") as MultiplayerSynchronizer
	var paths: Array = []
	if sync != null and sync.replication_config != null:
		for pth: NodePath in sync.replication_config.get_properties():
			paths.append(String(pth))
	probe.free()
	check(paths.has(".:weapon_tier"), "StateSync replicates weapon_tier")
	check(paths.has(".:weapon_skin"), "StateSync replicates weapon_skin")

	# --- avatar: tier + skin reach build_world_model; rebuild on tier/skin change only
	var av: Node3D = AvatarScript.new()
	_world.add_child(av)
	await physics_frames(1)
	av.call(&"set_weapon", SKIN_WEAPON, 2, SKIN_ID)
	var hm: Node = av.get("_hand_model")
	if check(hm != null and is_instance_valid(hm), "world model built for %s" % SKIN_WEAPON):
		check(int(hm.get_meta(&"weapon_tier", -1)) == 2, "world model tier 2 (%s)" % hm.get_meta(&"weapon_tier", -1))
		check(StringName(hm.get_meta(&"weapon_skin", &"")) == SKIN_ID, "world model skin %s" % hm.get_meta(&"weapon_skin", ""))
	check(av.call(&"get_weapon_tier") == 2 and av.call(&"get_weapon_skin") == SKIN_ID, "avatar reports tier/skin")
	av.call(&"set_weapon", SKIN_WEAPON, 2, SKIN_ID)
	check(av.get("_hand_model") == hm, "same id+tier+skin -> no rebuild")
	av.call(&"set_weapon", SKIN_WEAPON, 3, SKIN_ID)
	var hm2: Node = av.get("_hand_model")
	check(hm2 != hm and hm2 != null and int(hm2.get_meta(&"weapon_tier", -1)) == 3, "tier change -> rebuild with tier 3")
	av.call(&"set_weapon", SKIN_WEAPON, 3, &"")
	var hm3: Node = av.get("_hand_model")
	check(hm3 != hm2 and hm3 != null and StringName(hm3.get_meta(&"weapon_skin", &"x")) == &"", "skin removed -> rebuild unskinned")
	av.queue_free()

	# --- controller (host/offline): computes synced props from loadout + metas, pushes to avatar
	var p: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	if p == null:
		return
	if not check("weapon_tier" in p and "weapon_skin" in p, "PlayerController has weapon_tier/weapon_skin"):
		return
	# Simulate what WeaponRig/ShopService write on the host.
	p.set("loadout", {"primary": {"id": "boilermaker_rifle", "tier": 1, "mods": []}, "gadget_1": {"id": String(SKIN_WEAPON), "tier": 4, "mods": []}})
	p.set_meta(&"weapon_slot", &"gadget_1")
	p.set_meta(&"weapon_skins", {String(SKIN_WEAPON): String(SKIN_ID)})
	p.set("weapon_id", SKIN_WEAPON)
	p.call("_host_refresh_weapon_cosmetics")
	check(int(p.get("weapon_tier")) == 4, "host weapon_tier from active loadout slot (%s)" % p.get("weapon_tier"))
	check(StringName(p.get("weapon_skin")) == SKIN_ID, "host weapon_skin from weapon_skins meta (%s)" % p.get("weapon_skin"))
	# Invalid skin for this weapon -> none.
	p.set_meta(&"weapon_skins", {String(SKIN_WEAPON): "not_a_skin"})
	p.call("_host_refresh_weapon_cosmetics")
	check(StringName(p.get("weapon_skin")) == &"", "unknown skin ignored (%s)" % p.get("weapon_skin"))
	p.set_meta(&"weapon_skins", {String(SKIN_WEAPON): String(SKIN_ID)})
	p.call("_host_refresh_weapon_cosmetics")
	# Avatar push (simulate the client path: synced props -> avatar).
	var pav: Variant = p.get("_avatar")
	if pav is Node and is_instance_valid(pav):
		p.call("_update_avatar", 1.0 / 60.0)
		check(int((pav as Node).call(&"get_weapon_tier")) == 4 and StringName((pav as Node).call(&"get_weapon_skin")) == SKIN_ID,
			"controller pushes tier/skin to the avatar (%s/%s)" % [(pav as Node).call(&"get_weapon_tier"), (pav as Node).call(&"get_weapon_skin")])
		# Client-side: synced props change without a weapon_id change -> rebuild.
		p.set("weapon_tier", 2)
		p.call("_update_avatar", 1.0 / 60.0)
		check(int((pav as Node).call(&"get_weapon_tier")) == 2, "tier-only change re-pushes to the avatar")
	else:
		info("player has no _avatar instance")
	# Switch to the primary: tier follows, skin clears (no skin for it).
	p.set_meta(&"weapon_slot", &"primary")
	p.set("weapon_id", &"boilermaker_rifle")
	p.call("_host_refresh_weapon_cosmetics")
	check(int(p.get("weapon_tier")) == 1 and StringName(p.get("weapon_skin")) == &"", "primary: tier 1, no skin (%s/%s)" % [p.get("weapon_tier"), p.get("weapon_skin")])
