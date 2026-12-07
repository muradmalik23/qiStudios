extends SceneTree
## MAP team test: data/purdue/far_roads.bin (FRD1 far road ring, tools/map/bake_far_roads.py) + far_roads_meta.json.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_osm_far_roads.gd

const BIN_PATH: String = "res://data/purdue/far_roads.bin"
const META_PATH: String = "res://data/purdue/far_roads_meta.json"
const TERRAIN_PATH: String = "res://procgen/terrain/TerrainData.gd"
## Wabash crossings the review asked for, matched against name/ref (lower-case substrings; any one hit counts).
const EXPECTED_CROSSINGS: Dictionary = {
	"Sagamore Pkwy (US 52) bridge": ["sagamore"],
	"Harrison Bridge (South St / SR 26)": ["south street", "harrison"],
	"Main St bridge (Columbia St)": ["columbia street", "main street"],
	"John T. Myers pedestrian bridge (old Brown/Main St)": ["myers", "meyers"],
	"State St bridge (Old US 231)": ["old us highway 231", "state street"],
	"US 52/US 231 south bridge": ["us 52;us 231"],
}

var _fails: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		print("FAIL: ", label)
		_fails += 1


func _initialize() -> void:
	var t0: int = Time.get_ticks_msec()
	_check(FileAccess.file_exists(BIN_PATH), "far_roads.bin exists")
	_check(FileAccess.file_exists(META_PATH), "far_roads_meta.json exists")
	if _fails > 0:
		_finish()
		return
	var b: PackedByteArray = FileAccess.get_file_as_bytes(BIN_PATH)
	_check(b.size() > 64 and b.slice(0, 4).get_string_from_ascii() == "FRD1", "magic FRD1")
	var npl: int = b.decode_u32(4)
	var nv: int = b.decode_u32(8)
	var qxz: float = b.decode_float(12)
	var qy: float = b.decode_float(16)
	var inner := Rect2(Vector2(b.decode_float(20), b.decode_float(24)), Vector2.ZERO)
	inner.end = Vector2(b.decode_float(28), b.decode_float(32))
	var clip := Rect2(Vector2(b.decode_float(36), b.decode_float(40)), Vector2.ZERO)
	clip.end = Vector2(b.decode_float(44), b.decode_float(48))
	var outer := Rect2(Vector2(b.decode_float(52), b.decode_float(56)), Vector2.ZERO)
	outer.end = Vector2(b.decode_float(60), b.decode_float(64))
	var hdr_end: int = 68 + npl * 8
	_check(b.size() == hdr_end + nv * 6, "size matches header (%d polylines, %d verts, %d bytes)" % [npl, nv, b.size()])
	_check(npl >= 2000 and nv >= 10000, "plenty of far roads (%d polylines, %d verts)" % [npl, nv])
	_check(is_equal_approx(qxz, 0.25) and is_equal_approx(qy, 0.02), "quant 0.25 / 0.02")
	_check(clip.encloses(inner) and outer.encloses(clip), "rects nested inner<clip<outer")

	var td: Script = load(TERRAIN_PATH) as Script
	_check(td != null and bool(td.call(&"ensure_loaded")), "TerrainData loads")

	var sides: Dictionary = {"east": 0.0, "west": 0.0, "north": 0.0, "south": 0.0}
	var bad_in: int = 0
	var bad_out: int = 0
	var ground_checked: int = 0
	var ground_bad: int = 0
	var worst: float = 0.0
	var bridge_polys: int = 0
	var bridge_bad: int = 0
	var vo: int = hdr_end
	for p: int in npl:
		var off: int = 68 + p * 8
		var n: int = b.decode_u16(off)
		var flags: int = b.decode_u8(off + 3)
		var w: float = float(b.decode_u16(off + 4)) / 100.0
		if n < 2 or w < 1.5 or w > 40.0:
			bad_out += 1
		var is_bridge: bool = (flags & 1) != 0
		var is_tunnel: bool = (flags & 2) != 0
		if is_bridge:
			bridge_polys += 1
		var prev := Vector2.INF
		for k: int in n:
			var x: float = float(b.decode_s16(vo)) * qxz
			var z: float = float(b.decode_s16(vo + 2)) * qxz
			var y: float = float(b.decode_s16(vo + 4)) * qy
			vo += 6
			var q := Vector2(x, z)
			# strictly inside the inner rect (beyond 1 quant) = overlaps the near roads -> wrong
			if inner.grow(-0.5).has_point(q):
				bad_in += 1
			if not outer.grow(0.5).has_point(q):
				bad_out += 1
			if prev != Vector2.INF:
				var seg: float = prev.distance_to(q)
				var mid := (prev + q) * 0.5
				if mid.x > clip.end.x:
					sides["east"] += seg
				elif mid.x < clip.position.x:
					sides["west"] += seg
				elif mid.y < clip.position.y:
					sides["north"] += seg
				elif mid.y > clip.end.y:
					sides["south"] += seg
			prev = q
			if td == null:
				continue
			if is_bridge:
				var g: float = float(td.call(&"height_at", x, z))
				if y < g + 0.3:
					bridge_bad += 1
			elif not is_tunnel and (k % 7) == 0:
				var g2: float = float(td.call(&"height_at", x, z))
				var d: float = y - g2
				ground_checked += 1
				worst = maxf(worst, absf(d - 0.18))
				if d < 0.0 or d > 0.36:
					ground_bad += 1
	_check(vo == b.size(), "vertex stream fully consumed")
	_check(bad_in == 0, "no far-road vertex inside the near-road inner rect (%d)" % bad_in)
	_check(bad_out == 0, "all vertices inside outer rect, sane counts/widths (%d bad)" % bad_out)
	for s: String in sides:
		_check(float(sides[s]) > 20000.0, "far roads %s of the near clip: %.1f km" % [s, float(sides[s]) / 1000.0])
	_check(ground_checked > 2000 and ground_bad == 0,
		"non-bridge Y = TerrainData.height_at + lift [0,0.36] (%d checked, %d bad)" % [ground_checked, ground_bad])
	_check(bridge_polys >= 10 and bridge_bad == 0,
		"bridge decks >= ground+0.3 (%d bridge polylines, %d low verts)" % [bridge_polys, bridge_bad])

	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
	_check(meta is Dictionary, "meta parses")
	if meta is Dictionary:
		var md: Dictionary = meta
		_check(int(md.get("polylines", -1)) == npl and int(md.get("vertices", -1)) == nv, "meta counts match bin")
		var cross: Array = md.get("wabash_crossings", [])
		_check(cross.size() >= 5, "Wabash bridge ways found: %d" % cross.size())
		var far_cross: int = 0
		for c: Variant in cross:
			var cd: Dictionary = c
			if (cd.get("polylines", []) as Array).size() > 0:
				far_cross += 1
				for pi: Variant in cd["polylines"]:
					var fl: int = b.decode_u8(68 + int(pi) * 8 + 3)
					_check((fl & 1) != 0, "Wabash crossing way/%d polyline %d flagged bridge" % [int(cd.get("osm_id", 0)), int(pi)])
		_check(far_cross >= 2, "Wabash crossings carried by far_roads.bin: %d" % far_cross)
		for label: String in EXPECTED_CROSSINGS:
			var hit: String = ""
			for c2: Variant in cross:
				var nm: String = (str((c2 as Dictionary).get("name", "")) + " | " + str((c2 as Dictionary).get("ref", ""))).to_lower()
				for key: String in EXPECTED_CROSSINGS[label]:
					if nm.contains(key):
						hit = nm
				if hit != "":
					break
			_check(hit != "", "Wabash crossing present: %s (%s)" % [label, hit])

	print("INFO: worst |dy-0.18| %.3f, test time %d ms" % [worst, Time.get_ticks_msec() - t0])
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
