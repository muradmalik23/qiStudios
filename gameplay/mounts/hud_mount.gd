extends RefCounted
## HUD team mount (ARCHITECTURE §8). Instantiates ui/hud/PveHUD.tscn on every peer (host + clients).
## The HUD is purely local; it binds to the local player via EventBus.local_player_ready.

const HUD_SCENE := "res://ui/hud/PveHUD.tscn"
const MATCH_OVERLAY := "res://ui/frontend/MatchOverlay.tscn"

static func mount(world: Node3D) -> void:
	if world == null or not is_instance_valid(world):
		return
	if DisplayServer.get_name() == "headless" and not OS.has_feature("hud_headless"):
		# Still mount in headless so logic tests can find the HUD, but it costs nothing to draw.
		pass
	if world.get_tree() != null and world.get_tree().get_first_node_in_group("hud") != null:
		return  # already mounted (e.g. re-entry)
	if not ResourceLoader.exists(HUD_SCENE):
		push_warning("hud_mount: %s missing" % HUD_SCENE)
		return
	var ps: PackedScene = load(HUD_SCENE)
	if ps == null:
		return
	var hud := ps.instantiate()
	hud.name = "PveHUD"
	world.add_child(hud)
	# Retire the legacy HUD if the world still instanced it.
	for legacy_name in ["HUD", "HUDController"]:
		var old := world.get_node_or_null(legacy_name)
		if old != null and old != hud and old is CanvasLayer:
			old.visible = false
			old.process_mode = Node.PROCESS_MODE_DISABLED
	# Frontend request (docs/pve/requests/frontend_to_hud_mount_match_overlay.md): pause/results overlay.
	if ResourceLoader.exists(MATCH_OVERLAY) and world.get_node_or_null("MatchOverlay") == null:
		var mo_ps = load(MATCH_OVERLAY)
		if mo_ps is PackedScene:
			var mo: Node = (mo_ps as PackedScene).instantiate()
			mo.name = "MatchOverlay"
			world.add_child(mo)
