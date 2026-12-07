extends "res://tests/pve/combat/combat_test_base.gd"
## squad_wiped: emitted exactly once when all players DOWNED/DEAD; not while a solo self-revive is pending.


func _wiped_flag(p: Node) -> Variant:
	if has_m(p, "is_squad_wiped"):
		return bool(p.call("is_squad_wiped"))
	return null


func _report_flag(p: Node, expected: bool, label: String) -> void:
	var f: Variant = _wiped_flag(p)
	if f == null:
		info("no is_squad_wiped() on player; flag check skipped: %s" % label)
	else:
		check(bool(f) == expected, "%s (is_squad_wiped()=%s)" % [label, f])


func _run() -> void:
	if not has_sig("squad_wiped"):
		info("EventBus.squad_wiped missing; relying on is_squad_wiped() if present")
	var a: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	var b: Node = await spawn_player("2", Vector3(5, 0.5, 0))
	if a == null or b == null:
		return
	if not require_api(a, ["apply_damage"]):
		return

	clear_sigs()
	dmg(a, 1000.0)
	await physics_frames(4)
	check(life(a) == DOWNED, "A DOWNED")
	check_sig("squad_wiped", 0, "one of two down -> not wiped")
	_report_flag(a, false, "one of two down -> flag false")
	dmg(b, 1000.0)
	await physics_frames(4)
	check(life(b) == DOWNED, "B DOWNED")
	check_sig("squad_wiped", 1, "both DOWNED -> squad_wiped exactly once")
	_report_flag(a, true, "both DOWNED -> flag true")
	await advance([a, b], 1.0)
	dmg(a, 5.0)
	await physics_frames(4)
	check_sig("squad_wiped", 1, "still exactly once after more frames/damage")

	# ---- solo
	await despawn(a)
	await despawn(b)
	var s: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	if s == null:
		return
	clear_sigs()
	check(int(gv(s, "self_revives_left", -1)) == 2, "solo has 2 Dining Dollars (%s)" % gv(s, "self_revives_left"))
	dmg(s, 1000.0)
	await physics_frames(4)
	check(life(s) == DOWNED and bool(gv(s, "self_reviving", false)), "solo down with dollars -> self-reviving (%s)" % state_str(s))
	check_sig("squad_wiped", 0, "solo self-revive pending -> NOT wiped")
	_report_flag(s, false, "solo self-reviving -> flag false")

	# burn the remaining dollar(s) then go down with none
	var guard := 0
	while int(gv(s, "self_revives_left", 0)) > 0 or life(s) != ALIVE:
		guard += 1
		if guard > 4:
			break
		if life(s) == DOWNED:
			await advance([s], 5.2)
			await advance([s], 2.2)
			continue
		if has_m(s, "reset_sector_downs"):
			s.call("reset_sector_downs")
		dmg(s, 1000.0)
		await physics_frames(3)
	check_sig("squad_wiped", 0, "solo: no wipe during self-revives")
	clear_sigs()
	if has_m(s, "reset_sector_downs"):
		s.call("reset_sector_downs")
	dmg(s, 1000.0)
	await physics_frames(4)
	check(life(s) == DEAD, "solo with 0 dollars down -> DEAD (%s)" % state_str(s))
	check_sig("squad_wiped", 1, "solo charges exhausted + dead -> squad_wiped once")
	_report_flag(s, true, "solo dead -> flag true")
