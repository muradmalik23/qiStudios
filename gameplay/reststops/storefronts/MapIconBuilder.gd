extends RefCounted
## Rest-stop map icon: a tall billboard pin above the roof (REST STOPS team, art-retail).
## Usage: var icon: Node3D = MapIconBuilder.build(parent, stop, anchors["icon_height"])
##        MapIconBuilder.set_state(icon, "open")   # occupied | capturing | open | raided | closed
## The disc/glyph are one flat mesh with a billboard material, so the whole pin always faces the camera.
## Glyph: cup for cafes/coffee brands, fork+knife otherwise. Unshaded so it reads at night and from far.

const STATE_COLORS := {
	"occupied": Color(0.9, 0.12, 0.1),
	"capturing": Color(1.0, 0.68, 0.05),
	"open": Color(0.15, 0.8, 0.3),
	"raided": Color(0.6, 0.2, 0.9),
	"closed": Color(0.5, 0.5, 0.52),
}
const STATE_TEXT := {"occupied": "OCCUPIED", "capturing": "CAPTURING", "open": "OPEN", "raided": "RAID!", "closed": "CLOSED"}
const CUP_STYLES := ["starbucks", "aubonpain", "panera", "cafe", "coffee", "leaps", "burrow"]


static func build(parent: Node3D, stop: Dictionary = {}, height: float = 12.0) -> Node3D:
	var root := Node3D.new()
	root.name = "MapIcon"
	root.position = Vector3(0, height, 0)
	parent.add_child(root)
	var r: float = float(stop.get("icon_radius", 1.4))
	var sg: Dictionary = stop.get("signage", {}) if stop.get("signage", {}) is Dictionary else {}
	var style: String = str(sg.get("style", ""))
	var kind: String = str(stop.get("kind", ""))
	var cup: bool = kind == "cafe" or CUP_STYLES.has(style) or str(stop.get("icon", "")) == "cup"
	# white ring + pin tail (behind), state disc, glyph (front)
	var ring_mat := _bb_mat(Color(1, 1, 1), 0)
	var disc_mat := _bb_mat(STATE_COLORS["occupied"], 1)
	var glyph_mat := _bb_mat(Color(1, 1, 1), 2)
	var ring := _mi(root, "Ring", ring_mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_disc(st, Vector2.ZERO, r * 1.13, 40, -0.04)
	_tri(st, Vector2(-r * 0.62, -r * 0.85), Vector2(r * 0.62, -r * 0.85), Vector2(0, -r * 1.85), -0.04)
	ring.mesh = st.commit()
	var disc := _mi(root, "Disc", disc_mat)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_disc(st, Vector2.ZERO, r, 40, 0.0)
	_tri(st, Vector2(-r * 0.5, -r * 0.82), Vector2(r * 0.5, -r * 0.82), Vector2(0, -r * 1.66), 0.0)
	disc.mesh = st.commit()
	var glyph := _mi(root, "Glyph", glyph_mat)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if cup:
		_glyph_cup(st, r)
	else:
		_glyph_fork_knife(st, r)
	glyph.mesh = st.commit()
	# thin light beam down toward the roof (helps locate the stop from far)
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.06
	cm.height = maxf(2.0, height * 0.35)
	cm.radial_segments = 6
	beam.mesh = cm
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.albedo_color = Color(STATE_COLORS["occupied"], 0.45)
	beam.material_override = beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position = Vector3(0, -r * 1.7 - cm.height * 0.5, 0)
	root.add_child(beam)
	# name + state labels under the pin
	var title: String = str(sg.get("title", stop.get("display_name", "")))
	var nl := Label3D.new()
	nl.name = "NameLabel"
	nl.text = title
	nl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	nl.shaded = false
	nl.font_size = 96
	nl.outline_size = 18
	nl.outline_modulate = Color(0, 0, 0, 0.9)
	nl.pixel_size = clampf(4.2 / maxf(1.0, float(title.length()) * 96.0 * 0.6), 0.004, 0.012)
	nl.position = Vector3(0, r * 1.62, 0)
	nl.no_depth_test = true
	nl.render_priority = 3
	nl.outline_render_priority = 2
	root.add_child(nl)
	var sl := Label3D.new()
	sl.name = "StateLabel"
	sl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sl.shaded = false
	sl.font_size = 96
	sl.outline_size = 16
	sl.outline_modulate = Color(0, 0, 0, 0.9)
	sl.pixel_size = 0.006
	sl.position = Vector3(0, r * 2.3, 0)
	sl.no_depth_test = true
	sl.render_priority = 3
	sl.outline_render_priority = 2
	root.add_child(sl)
	root.set_meta("icon_mats", [disc_mat, beam_mat])
	set_state(root, str(stop.get("state", "occupied")))
	return root


## occupied=red, capturing=amber, open=green, raided=purple, closed=grey.
static func set_state(node: Node, state: String) -> void:
	if node == null or not node.has_meta("icon_mats"):
		return
	var col: Color = STATE_COLORS.get(state, STATE_COLORS["closed"])
	var mats: Array = node.get_meta("icon_mats")
	if mats.size() >= 1 and mats[0] is StandardMaterial3D:
		(mats[0] as StandardMaterial3D).albedo_color = col
	if mats.size() >= 2 and mats[1] is StandardMaterial3D:
		(mats[1] as StandardMaterial3D).albedo_color = Color(col, 0.45)
	var sl: Label3D = node.get_node_or_null("StateLabel") as Label3D
	if sl != null:
		sl.text = str(STATE_TEXT.get(state, state.to_upper()))
		sl.modulate = col.lightened(0.35)
	node.set_meta("icon_state", state)


static func _bb_mat(col: Color, prio: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = prio
	m.no_depth_test = true  # never hidden by roofs / walls; draw order via render_priority
	return m


static func _mi(parent: Node3D, n: String, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _v(st: SurfaceTool, p: Vector2, z: float) -> void:
	st.set_normal(Vector3(0, 0, 1))
	st.add_vertex(Vector3(p.x, p.y, z))


static func _tri(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, z: float) -> void:
	_v(st, a, z)
	_v(st, b, z)
	_v(st, c, z)


static func _quad(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, d: Vector2, z: float) -> void:
	_tri(st, a, b, c, z)
	_tri(st, a, c, d, z)


static func _rect(st: SurfaceTool, x0: float, y0: float, x1: float, y1: float, z: float) -> void:
	_quad(st, Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1), z)


static func _disc(st: SurfaceTool, c: Vector2, r: float, seg: int, z: float, a0: float = 0.0, a1: float = TAU) -> void:
	for i in seg:
		var t0: float = lerpf(a0, a1, float(i) / float(seg))
		var t1: float = lerpf(a0, a1, float(i + 1) / float(seg))
		_tri(st, c, c + Vector2(cos(t0), sin(t0)) * r, c + Vector2(cos(t1), sin(t1)) * r, z)


static func _arc(st: SurfaceTool, c: Vector2, r0: float, r1: float, a0: float, a1: float, seg: int, z: float) -> void:
	for i in seg:
		var t0: float = lerpf(a0, a1, float(i) / float(seg))
		var t1: float = lerpf(a0, a1, float(i + 1) / float(seg))
		var d0 := Vector2(cos(t0), sin(t0))
		var d1 := Vector2(cos(t1), sin(t1))
		_quad(st, c + d0 * r0, c + d0 * r1, c + d1 * r1, c + d1 * r0, z)


static func _glyph_fork_knife(st: SurfaceTool, r: float) -> void:
	var z: float = 0.04
	# fork (left)
	var fx: float = -0.3 * r
	_rect(st, fx - 0.055 * r, -0.62 * r, fx + 0.055 * r, 0.02 * r, z)
	_quad(st, Vector2(fx - 0.06 * r, 0.0), Vector2(fx + 0.06 * r, 0.0), Vector2(fx + 0.2 * r, 0.16 * r), Vector2(fx - 0.2 * r, 0.16 * r), z)
	for k in 4:
		var tx: float = fx - 0.2 * r + (0.4 * r - 0.06 * r) * float(k) / 3.0
		_rect(st, tx, 0.14 * r, tx + 0.06 * r, 0.6 * r, z)
	# knife (right)
	var kx: float = 0.3 * r
	_rect(st, kx - 0.065 * r, -0.62 * r, kx + 0.065 * r, -0.02 * r, z)
	_quad(st, Vector2(kx - 0.09 * r, -0.04 * r), Vector2(kx + 0.11 * r, -0.04 * r), Vector2(kx + 0.11 * r, 0.42 * r), Vector2(kx - 0.09 * r, 0.3 * r), z)
	_disc(st, Vector2(kx + 0.01 * r, 0.42 * r), 0.1 * r, 10, z, 0.0, PI)
	_tri(st, Vector2(kx - 0.09 * r, 0.3 * r), Vector2(kx + 0.11 * r, 0.42 * r), Vector2(kx - 0.09 * r, 0.42 * r), z)


static func _glyph_cup(st: SurfaceTool, r: float) -> void:
	var z: float = 0.04
	_quad(st, Vector2(-0.42 * r, 0.2 * r), Vector2(0.28 * r, 0.2 * r), Vector2(0.2 * r, -0.42 * r), Vector2(-0.34 * r, -0.42 * r), z)
	_arc(st, Vector2(0.27 * r, -0.08 * r), 0.11 * r, 0.21 * r, -PI * 0.5, PI * 0.5, 10, z)
	_rect(st, -0.55 * r, -0.56 * r, 0.42 * r, -0.47 * r, z)
	for k in 3:
		var sx: float = -0.28 * r + 0.2 * r * float(k)
		_quad(st, Vector2(sx, 0.3 * r), Vector2(sx + 0.06 * r, 0.3 * r), Vector2(sx + 0.12 * r, 0.62 * r), Vector2(sx + 0.06 * r, 0.62 * r), z)
