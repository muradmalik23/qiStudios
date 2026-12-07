extends SceneTree
## landmarks-c: headless build probe for the Engineering Fountain (tri count, child summary, build time).

func _init() -> void:
	var B: Script = load("res://procgen/EngineeringFountainBuilder.gd")
	var t0 := Time.get_ticks_usec()
	var n: Node3D = B.build({})
	var dt := float(Time.get_ticks_usec() - t0) / 1000.0
	var shapes := 0
	for c in n.find_children("*", "CollisionShape3D", true, false):
		shapes += 1
	print("FOUNTAIN_PROBE tris=", n.get_meta("tri_count"), " build_ms=", dt, " shapes=", shapes,
		" anchor=", (n.get_node("FountainAnchor") as Node3D).position)
	for c in n.get_node("FountainAnchor").get_children():
		print("  child ", c.name, " ", c.get_class())
	n.free()
	quit()
