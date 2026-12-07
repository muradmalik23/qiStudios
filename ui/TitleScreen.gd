extends Control
## RETIRED legacy title screen (BOILER DOWN PvE).
##
## The real front-end is res://ui/frontend/FrontEnd.tscn. This stub is kept so old
## references keep working: project.godot main_scene (until Foundation switches it),
## Net.LEGACY_TITLE_SCENE, NetBoot.FALLBACK_MAIN, and the foundation boot tests.
## - When it's the current scene, it swaps to FrontEnd.tscn.
## - When it's embedded somewhere else (tests), it instances FrontEnd as a child.

const FRONTEND_SCENE := "res://ui/frontend/FrontEnd.tscn"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not ResourceLoader.exists(FRONTEND_SCENE):
		push_warning("TitleScreen (retired): %s missing" % FRONTEND_SCENE)
		return
	var tree := get_tree()
	if tree != null and tree.current_scene == self:
		tree.call_deferred("change_scene_to_file", FRONTEND_SCENE)
		return
	var ps := load(FRONTEND_SCENE) as PackedScene
	if ps != null:
		add_child(ps.instantiate())
