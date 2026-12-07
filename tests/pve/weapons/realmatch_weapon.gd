extends SceneTree
## H3 test helper: boots the REAL game (FrontEnd main scene + all autoloads, same user args as
## tests/pve/hud/realmatch_shot.ps1) and, once the local WeaponRig exists, gives + equips the weapon
## named by --vm_give=<weapon_id>[:tier]. The PveHUD --hud_shot probe then captures the real match.
## Test-only; uses only public WeaponRig API (give_weapon / switch_slot / equip_weapon).

const TRY_SLOTS := [&"primary", &"secondary", &"heavy", &"melee", &"gadget1", &"gadget2"]

var _id := ""
var _tier := 0
var _t := 0.0
var _found_at := -1.0
var _done := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vm_give="):
			var v := a.substr(10).split(":")
			_id = v[0]
			if v.size() > 1:
				_tier = int(v[1])
	print("VM_GIVE init id=%s tier=%d" % [_id, _tier])
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))


func _find_rig(_n: Node) -> Node:
	# Cheap lookup (the world tree is huge): players are in group "player", rig is a "WeaponRig" child.
	for p in get_nodes_in_group("player"):
		var r := p.find_child("WeaponRig", true, false)
		if r != null and r.get("loadout") != null:
			return r
	return null


func _process(delta: float) -> bool:
	_t += delta
	if _done or _id == "":
		return false
	if get_nodes_in_group("player").is_empty():
		return false
	var rig := _find_rig(root)
	if rig == null:
		return false
	if _found_at < 0.0:
		_found_at = _t
		print("VM_GIVE rig found t=%.1f %s" % [_t, rig.get_path()])
	if _t - _found_at < 3.0:
		return false
	if rig.call("equip_weapon", _id):
		_done = true
		print("VM_GIVE equipped existing id=%s slot=%s" % [_id, rig.call("get_active_slot")])
		return false
	for s in TRY_SLOTS:
		if rig.call("give_weapon", s, _id, _tier):
			var ok: bool = rig.call("switch_slot", s)
			print("VM_GIVE gave id=%s slot=%s switched=%s" % [_id, s, ok])
			_done = true
			return false
	print("VM_GIVE FAILED to give id=%s" % _id)
	_done = true
	return false
