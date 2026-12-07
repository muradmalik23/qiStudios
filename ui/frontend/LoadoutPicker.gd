extends Control
## Lobby loadout picker (modal). Starter kit only (cost 0 BB); upgrades happen at rest stops.
##   const LoadoutPicker := preload("res://ui/frontend/LoadoutPicker.gd")
##   var p: Control = LoadoutPicker.new(); add_child(p); p.confirmed.connect(...); p.open(current)
## Options come from res://data/weapons/starters.json when it exists, else the GDD §1 starters.
## Static helpers (starters / default_loadout / sanitize / item_name / summary_rows) are used
## by Lobby.gd too. Mouse + keyboard (arrows/Tab browse, Enter selects, Esc cancels).
## No class_name on purpose.

signal confirmed(loadout: Dictionary)
signal cancelled

const FeStyle := preload("res://ui/frontend/FeStyle.gd")
const FeButton := preload("res://ui/frontend/FeButton.gd")
const FeApi := preload("res://ui/frontend/FeApi.gd")

const STARTERS_JSON := "res://data/weapons/starters.json"
const SLOTS: Array[Dictionary] = [
	{"key": "primary", "label": "PRIMARY", "short": "PRI"},
	{"key": "secondary", "label": "SECONDARY", "short": "SEC"},
	{"key": "melee", "label": "MELEE", "short": "MEL"},
	{"key": "gadget1", "label": "GADGET", "short": "GAD"},
]
const DEFAULT_STARTERS: Dictionary = {
	"primary": [
		{"id": "zucrow_carbine", "name": "Zucrow Pulse Carbine", "icon": "rifle",
			"stats": "FULL AUTO · 24 PLASMA · 630 RPM · MAG 36",
			"blurb": "1.5x vs shields. Every 12th shot in a burst is a free tracer that pings the target for the whole team."},
	],
	"secondary": [
		{"id": "slide_rule_sidearm", "name": "Slide-Rule Sidearm", "icon": "pistol",
			"stats": "SEMI · 42 KINETIC · MAG 12 · ∞ RESERVE",
			"blurb": "Headshots refund 1 round. The \"analog\" sight never needs batteries."},
	],
	"melee": [
		{"id": "boilermaker_sledge", "name": "Boilermaker Sledge", "icon": "sledge",
			"stats": "95 SWING · 220 CHARGED SLAM · 6 M SHOCKWAVE",
			"blurb": "The slam staggers for 1.2 s and shatters BRITTLE targets for x3. Hit a frozen robot for a +10 BB rivet bonus."},
	],
	"gadget1": [
		{"id": "textbook_grenade", "name": "MA 26100 Textbook Grenade", "icon": "book",
			"stats": "120 KINETIC · 6 M RADIUS · 1.0 S FUSE",
			"blurb": "Applies \"Overwhelmed\": targets take +25% damage and move 30% slower for 6 s. Calculus hurts."},
		{"id": "bluelight_emp", "name": "Blue-Light EMP Charge", "icon": "emp",
			"stats": "95 EMP · 12 M · 8 S STUN",
			"blurb": "Opens Hot-Box hatches during the stun window. Drones drop out of the sky."},
		{"id": "detour_wall", "name": "Orange-Barrel Detour Wall", "icon": "barrel",
			"stats": "5 BARRELS · 6 M WIDE · 1,200 HP · 40 S",
			"blurb": "Robots path around it like real road construction. Touching it means DETOUR: stunned and confused for 1.5 s."},
	],
}
const TEASERS: Dictionary = {
	"primary": {"name": "More hardware at rest stops", "stats": "SPEND BOILER BUCKS MID-RUN"},
	"secondary": {"name": "Tier I–III upgrades", "stats": "MODS UNLOCK AT REST STOPS"},
	"melee": {"name": "Forge-glow upgrades", "stats": "UPGRADE AT PETE'S ZA"},
}

static var _cache: Dictionary = {}

var _sel: Dictionary = {}          # slot key -> item id
var _cards: Dictionary = {}        # slot key -> Array[OptionCard]
var _detail_name: Label
var _detail_stats: Label
var _detail_blurb: Label
var _detail_slot: Label
var _confirm_btn: Button
var _cancel_btn: Button
var _panel: PanelContainer
var _built: bool = false


# ---------------------------------------------------------------- static data helpers
static func starters() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var out: Dictionary = DEFAULT_STARTERS.duplicate(true)
	if FileAccess.file_exists(STARTERS_JSON):
		var txt := FileAccess.get_file_as_string(STARTERS_JSON)
		var parsed: Variant = JSON.parse_string(txt)
		if parsed is Dictionary:
			for s in SLOTS:
				var k: String = s["key"]
				var arr: Variant = (parsed as Dictionary).get(k, null)
				if arr is Array and not (arr as Array).is_empty():
					var items: Array = []
					for e in arr:
						if e is Dictionary and str(e.get("id", "")) != "":
							var d: Dictionary = (e as Dictionary).duplicate()
							var known: Dictionary = _find_default(k, str(d["id"]))
							for f in ["name", "stats", "blurb", "icon"]:
								if not d.has(f):
									d[f] = known.get(f, str(d["id"]).capitalize() if f == "name" else "")
							items.append(d)
					if not items.is_empty():
						out[k] = items
	_cache = out
	return out


static func _find_default(slot: String, id: String) -> Dictionary:
	for e in DEFAULT_STARTERS.get(slot, []):
		if str(e["id"]) == id:
			return e
	return {}


static func default_loadout() -> Dictionary:
	var st := starters()
	var out := {}
	for s in SLOTS:
		var k: String = s["key"]
		var arr: Array = st.get(k, [])
		if not arr.is_empty():
			out[k] = {"id": str(arr[0]["id"]), "tier": 0, "mods": []}
	return out


## Returns a valid starter loadout: unknown / missing slots fall back to the first option.
static func sanitize(raw: Variant) -> Dictionary:
	var out := default_loadout()
	if not (raw is Dictionary):
		return out
	var st := starters()
	for s in SLOTS:
		var k: String = s["key"]
		var v: Variant = (raw as Dictionary).get(k, null)
		var id := ""
		if v is Dictionary:
			id = str((v as Dictionary).get("id", ""))
		elif v is String or v is StringName:
			id = str(v)
		for e in st.get(k, []):
			if str(e["id"]) == id:
				out[k] = {"id": id, "tier": 0, "mods": []}
	return out


static func item_name(id: String) -> String:
	var st := starters()
	for k in st.keys():
		for e in st[k]:
			if str(e["id"]) == id:
				return str(e.get("name", id))
	return id.capitalize()


static func item(slot: String, id: String) -> Dictionary:
	for e in starters().get(slot, []):
		if str(e["id"]) == id:
			return e
	return {}


## Compact display names for lobby cards / briefing (full names stay in the picker).
const SHORT_NAMES := {"textbook_grenade": "Textbook Grenade", "bluelight_emp": "Blue-Light EMP", "detour_wall": "Detour Wall"}


static func short_name(id: String) -> String:
	if SHORT_NAMES.has(id):
		return str(SHORT_NAMES[id])
	return item_name(id)


## [[short_slot_label, display_name], ...] for the lobby cards.
static func summary_rows(loadout: Variant) -> Array:
	var lo := sanitize(loadout)
	var rows: Array = []
	for s in SLOTS:
		var k: String = s["key"]
		if lo.has(k):
			rows.append([str(s["short"]), short_name(str(lo[k]["id"]))])
	return rows


# ---------------------------------------------------------------- lifecycle
func _ready() -> void:
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.008, 0.01, 0.86)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cc)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", FeStyle.box(Color(0.045, 0.045, 0.05, 0.97), Color(FeStyle.GOLD, 0.45), 1,
		[FeStyle.CHAMFER * 2, 0, FeStyle.CHAMFER * 2, 0], Vector4(48, 40, 48, 40)))
	_panel.custom_minimum_size = Vector2(1840, 0)
	cc.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 26)
	_panel.add_child(v)

	# header
	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 2)
	hdr.add_child(hv)
	hv.add_child(FeStyle.kicker("Starter kit · cost 0 BB", 18, FeStyle.GOLD, 5))
	hv.add_child(FeStyle.heading("Loadout", 64, FeStyle.TEXT))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)
	var tip := FeStyle.label("Everyone starts with the same tools.\nTiers, mods and new hardware unlock at rest stops.", 22, &"medium", FeStyle.TEXT_DIM)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tip.size_flags_vertical = Control.SIZE_SHRINK_END
	hdr.add_child(tip)
	v.add_child(FeStyle.hairline(FeStyle.LINE_STRONG))

	# columns
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	v.add_child(cols)
	var st := starters()
	for s in SLOTS:
		var k: String = s["key"]
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 14)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(col)
		var head := HBoxContainer.new()
		col.add_child(head)
		head.add_child(FeStyle.kicker(str(s["label"]), 20, FeStyle.TEXT, 5))
		var hs := Control.new()
		hs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(hs)
		var arr: Array = st.get(k, [])
		head.add_child(FeStyle.kicker("Pick 1" if arr.size() > 1 else "Issued", 16,
			FeStyle.GOLD if arr.size() > 1 else FeStyle.TEXT_MUTED, 3))
		var list: Array = []
		for e in arr:
			var card := OptionCard.new()
			card.item = e
			card.slot_key = k
			card.slot_label = str(s["label"])
			card.pressed.connect(_on_pick.bind(card))
			card.focus_entered.connect(_show_detail.bind(card))
			card.mouse_entered.connect(_show_detail.bind(card))
			if arr.size() <= 1:
				card.size_flags_vertical = Control.SIZE_EXPAND_FILL   # single option = tall hero card
			col.add_child(card)
			list.append(card)
		_cards[k] = list

	# one slim "more later" strip instead of locked placeholder tiles
	var strip := PanelContainer.new()
	strip.name = "RestStopStrip"
	strip.add_theme_stylebox_override("panel", FeStyle.box(Color(0.06, 0.055, 0.05, 0.95), FeStyle.LINE, 1,
		[0, 0, 0, 0], Vector4(24, 10, 24, 10)))
	v.add_child(strip)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 16)
	strip.add_child(srow)
	var lock := LockGlyph.new()
	lock.custom_minimum_size = Vector2(22, 28)
	lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	srow.add_child(lock)
	var sk := FeStyle.kicker("More at rest stops", 18, FeStyle.GOLD, 4)
	sk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	srow.add_child(sk)
	var sl := FeStyle.label("Tiers I–III, mods and new hardware unlock mid-run. Spend Boiler Bucks at Pete's Za and the rest stops.", 20, &"medium", FeStyle.TEXT_DIM)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.clip_text = true
	sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	srow.add_child(sl)

	# detail strip
	var det := PanelContainer.new()
	det.add_theme_stylebox_override("panel", FeStyle.box(Color(1, 1, 1, 0.025), FeStyle.LINE, 1, [0, 0, FeStyle.CHAMFER, 0], Vector4(0, 0, 32, 0)))
	det.custom_minimum_size = Vector2(0, 150)
	v.add_child(det)
	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 28)
	det.add_child(dh)
	var bar := ColorRect.new()
	bar.color = FeStyle.GOLD_HOT
	bar.custom_minimum_size = Vector2(6, 0)
	dh.add_child(bar)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 4)
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	dh.add_child(dv)
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 18)
	dv.add_child(nrow)
	_detail_name = FeStyle.heading("", 38, FeStyle.TEXT)
	nrow.add_child(_detail_name)
	_detail_slot = FeStyle.kicker("", 16, FeStyle.TEXT_MUTED, 4)
	_detail_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nrow.add_child(_detail_slot)
	_detail_stats = FeStyle.kicker("", 17, FeStyle.GOLD, 3)
	dv.add_child(_detail_stats)
	_detail_blurb = FeStyle.label("", 23, &"medium", FeStyle.TEXT_DIM)
	_detail_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_detail_blurb)

	# footer
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 20)
	v.add_child(foot)
	var keys := HBoxContainer.new()
	keys.name = "KeyHints"
	keys.add_theme_constant_override("separation", 28)
	keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	keys.add_child(FeStyle.keycap("Arrows", "Browse"))
	keys.add_child(FeStyle.keycap("Enter", "Equip"))
	keys.add_child(FeStyle.keycap("Esc", "Cancel"))
	foot.add_child(keys)
	var fs := Control.new()
	fs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(fs)
	_cancel_btn = FeButton.new().setup("Cancel", &"secondary", 26)
	_cancel_btn.name = "PickerCancel"
	_cancel_btn.custom_minimum_size = Vector2(240, 80)
	_cancel_btn.set("click_sound", &"back")
	_cancel_btn.pressed.connect(cancel)
	foot.add_child(_cancel_btn)
	_confirm_btn = FeButton.new().setup("Confirm loadout", &"primary", 28)
	_confirm_btn.name = "PickerConfirm"
	_confirm_btn.custom_minimum_size = Vector2(420, 80)
	_confirm_btn.set("click_sound", &"confirm")
	_confirm_btn.pressed.connect(confirm)
	foot.add_child(_confirm_btn)


# ---------------------------------------------------------------- api
func open(current: Dictionary) -> void:
	_build()
	var lo := sanitize(current)
	_sel.clear()
	for k in lo.keys():
		_sel[k] = str(lo[k]["id"])
	_sync_selected()
	visible = true
	modulate.a = 0.0
	_panel.pivot_offset = _panel.size * 0.5
	_panel.scale = Vector2(0.97, 0.97)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, FeStyle.ANIM)
	tw.tween_property(_panel, "scale", Vector2.ONE, FeStyle.ANIM)
	var first: Control = _first_selected_card()
	if first != null:
		_show_detail(first)
		first.grab_focus.call_deferred()


func close() -> void:
	visible = false


func cancel() -> void:
	if not visible:
		return
	FeApi.ui_sound(&"back")
	close()
	cancelled.emit()


func confirm() -> void:
	if not visible:
		return
	var lo := current_loadout()
	close()
	confirmed.emit(lo)


func current_loadout() -> Dictionary:
	var out := {}
	for s in SLOTS:
		var k: String = s["key"]
		if _sel.has(k):
			out[k] = {"id": str(_sel[k]), "tier": 0, "mods": []}
	return sanitize(out)


## Test/demo helper: select option `id` in `slot`.
func select(slot: String, id: String) -> void:
	_build()
	if item(slot, id).is_empty():
		return
	_sel[slot] = id
	_sync_selected()


func _first_selected_card() -> Control:
	for s in SLOTS:
		for c in _cards.get(str(s["key"]), []):
			if (c as OptionCard).selected:
				return c
	return null


func _on_pick(card: OptionCard) -> void:
	if card.locked:
		return
	_sel[card.slot_key] = str(card.item.get("id", ""))
	FeApi.ui_sound(&"tab")
	_sync_selected()
	_show_detail(card)
	card.play_pick()


func _sync_selected() -> void:
	for k in _cards.keys():
		for c in _cards[k]:
			var oc: OptionCard = c
			oc.selected = str(oc.item.get("id", "")) == str(_sel.get(k, ""))
			oc.queue_redraw()


func _show_detail(card: OptionCard) -> void:
	if card.locked or _detail_name == null:
		return
	_detail_name.text = str(card.item.get("name", "")).to_upper()
	_detail_slot.text = card.slot_label + ("  ·  EQUIPPED" if card.selected else "")
	_detail_stats.text = str(card.item.get("stats", ""))
	_detail_blurb.text = str(card.item.get("blurb", ""))


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()


# ================================================================= option card
class OptionCard extends Button:
	const FS := preload("res://ui/frontend/FeStyle.gd")
	const API := preload("res://ui/frontend/FeApi.gd")
	var item: Dictionary = {}
	var slot_key: String = ""
	var slot_label: String = ""
	var selected: bool = false
	var locked: bool = false
	var _h: float = 0.0
	var _p: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, 168)
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		text = ""
		var e := StyleBoxEmpty.new()
		for s in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(s, e)

	func _ready() -> void:
		if locked:
			focus_mode = Control.FOCUS_NONE
			disabled = true
			mouse_default_cursor_shape = Control.CURSOR_ARROW
		mouse_entered.connect(_hov.bind(true))
		mouse_exited.connect(_hov.bind(false))
		focus_entered.connect(_hov.bind(true))
		focus_exited.connect(_hov.bind(false))

	func _hov(on: bool) -> void:
		if locked:
			return
		if on and _h < 0.5:
			API.ui_sound(&"hover")
		if not on and (has_focus() or is_hovered()):
			return
		var tw := create_tween()
		tw.tween_method(_set_h, _h, 1.0 if on else 0.0, FS.ANIM_FAST)

	func _set_h(x: float) -> void:
		_h = x
		queue_redraw()

	func _set_p(x: float) -> void:
		_p = x
		queue_redraw()

	func play_pick() -> void:
		var tw := create_tween()
		tw.tween_method(_set_p, 1.0, 0.0, FS.ANIM)

	func _poly(r: Rect2, c: float) -> PackedVector2Array:
		return PackedVector2Array([r.position + Vector2(c, 0), Vector2(r.end.x, r.position.y),
			Vector2(r.end.x, r.end.y - c), Vector2(r.end.x - c, r.end.y), Vector2(r.position.x, r.end.y), r.position + Vector2(0, c)])

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var poly := _poly(r, 14.0)
		var closed := poly.duplicate()
		closed.append(poly[0])
		if locked:
			draw_colored_polygon(poly, Color(1, 1, 1, 0.015))
			for i in poly.size():
				draw_dashed_line(poly[i], poly[(i + 1) % poly.size()], Color(1, 1, 1, 0.10), 1.0, 8.0, false)
			var c := Vector2(size.x * 0.5, size.y * 0.5 - 22)
			draw_arc(c + Vector2(0, -6), 9.0, PI, TAU, 12, Color(1, 1, 1, 0.22), 3.0, true)
			draw_rect(Rect2(c + Vector2(-13, -6), Vector2(26, 20)), Color(1, 1, 1, 0.22))
			draw_string(FS.tracked(&"semibold", 2), Vector2(0, c.y + 52), str(item.get("name", "")).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, FS.TEXT_MUTED)
			draw_string(FS.tracked(&"semibold", 3), Vector2(0, c.y + 78), str(item.get("stats", "")), HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color(FS.TEXT_MUTED, 0.7))
			return
		var bg := Color(0.075, 0.072, 0.068, 0.96).lerp(Color(0.10, 0.095, 0.085, 0.97), _h)
		if selected:
			bg = Color(0.15, 0.13, 0.085, 0.97).lerp(Color(0.19, 0.16, 0.10, 0.98), _h)
		draw_colored_polygon(poly, bg)
		var hero := size.y > 300.0
		# icon zone: right side on compact cards, big & centred on tall hero cards
		var accent := FS.GOLD_HOT if selected else FS.GOLD.lerp(FS.TEXT, 0.25)
		var icol := Color(accent, 0.95 if selected else 0.55 + 0.35 * _h)
		var ir := Rect2(size.x - 170, 18, 150, clampf(size.y - 116.0, 34.0, 74.0))
		if hero:
			var iw := minf(size.x - 80.0, 300.0)
			ir = Rect2((size.x - iw) * 0.5, size.y * 0.30 - iw * 0.25, iw, iw * 0.5)
			# soft glow plate behind the hero icon
			var gc := ir.get_center()
			for i in 6:
				draw_circle(gc, iw * 0.42 - i * iw * 0.05, Color(accent, 0.015 + 0.006 * i))
		_draw_icon(str(item.get("icon", "")), ir, icol)
		# text: stats first (may need two lines), name sits above them
		var stf := FS.tracked(&"semibold", 2)
		var stt := str(item.get("stats", ""))
		var sts := 17
		var stw := size.x - 44.0
		var st_lines: Array[String] = [stt]
		if stf.get_string_size(stt, HORIZONTAL_ALIGNMENT_LEFT, -1, sts).x > stw:
			var parts := stt.split(" · ")
			if parts.size() > 1:
				var half := int(ceil(parts.size() / 2.0))
				st_lines = [" · ".join(parts.slice(0, half)), " · ".join(parts.slice(half))]
		var st_col := Color(FS.GOLD, 0.9) if selected else FS.TEXT_DIM
		var sy := size.y - 24.0 - 24.0 * (st_lines.size() - 1)
		for li in st_lines.size():
			draw_string(stf, Vector2(22, sy + 24.0 * li), st_lines[li], HORIZONTAL_ALIGNMENT_LEFT, stw, sts, st_col)
		var nf := FS.tracked(&"bold", 1)
		var nm := str(item.get("name", "")).to_upper()
		var fsz := 30 if hero else 26
		var maxw := size.x - 44.0
		while fsz > 18 and nf.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x > maxw:
			fsz -= 1
		draw_string(nf, Vector2(22, sy - 32.0), nm, HORIZONTAL_ALIGNMENT_LEFT, maxw, fsz, FS.TEXT if selected or _h > 0.5 else Color(FS.TEXT, 0.88))
		# selected tag
		if selected:
			var tr := Rect2(18, 18, 142, 30)
			draw_colored_polygon(_poly(tr, 7.0), FS.GOLD_HOT)
			var cc := Vector2(tr.position.x + 18, tr.position.y + 15)
			draw_polyline(PackedVector2Array([cc + Vector2(-7, 0), cc + Vector2(-2, 5), cc + Vector2(7, -6)]), FS.BLACK, 2.5, true)
			draw_string(FS.tracked(&"bold", 2), Vector2(tr.position.x + 32, tr.position.y + 22), "EQUIPPED", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, FS.BLACK)
			draw_rect(Rect2(0, 14, 4, size.y - 28), FS.GOLD_HOT)
		# border
		var bc := FS.LINE_STRONG.lerp(FS.GOLD, _h)
		if selected:
			bc = FS.GOLD_HOT
		draw_polyline(closed, bc, 2.0 if (selected or _h > 0.5) else 1.2, true)
		if has_focus():
			var outer: PackedVector2Array = Geometry2D.offset_polygon(poly, 4.0, Geometry2D.JOIN_MITER)[0]
			outer.append(outer[0])
			draw_polyline(outer, Color(FS.GOLD_HOT, 0.45), 1.5, true)
		if _p > 0.001:
			draw_colored_polygon(poly, Color(1, 1, 1, 0.16 * _p))

	## Gold line-art + solid-fill icons, all drawn in the same language
	## (filled silhouette, dark cut lines, thin accent strokes).
	func _draw_icon(kind: String, r: Rect2, col: Color) -> void:
		var o := r.position
		var w := r.size.x
		var h := r.size.y
		var cut := Color(0, 0, 0, 0.5)
		var lw := maxf(2.0, h * 0.035)
		match kind:
			"rifle":
				var body := PackedVector2Array([o + Vector2(0, h * 0.40), o + Vector2(w * 0.20, h * 0.30), o + Vector2(w * 0.78, h * 0.30),
					o + Vector2(w * 0.80, h * 0.22), o + Vector2(w, h * 0.22), o + Vector2(w, h * 0.38), o + Vector2(w * 0.62, h * 0.48),
					o + Vector2(w * 0.55, h * 0.80), o + Vector2(w * 0.45, h * 0.80), o + Vector2(w * 0.44, h * 0.52), o + Vector2(w * 0.24, h * 0.52),
					o + Vector2(w * 0.10, h * 0.70), o + Vector2(0, h * 0.66)])
				draw_colored_polygon(body, col)
				draw_rect(Rect2(o + Vector2(w * 0.30, h * 0.12), Vector2(w * 0.26, h * 0.12)), col)
				for i in 3:
					draw_line(o + Vector2(w * (0.62 + i * 0.07), h * 0.30), o + Vector2(w * (0.62 + i * 0.07), h * 0.38), cut, lw)
			"pistol":
				var p := PackedVector2Array([o + Vector2(w * 0.25, h * 0.20), o + Vector2(w * 0.85, h * 0.20), o + Vector2(w * 0.85, h * 0.42),
					o + Vector2(w * 0.52, h * 0.42), o + Vector2(w * 0.48, h * 0.90), o + Vector2(w * 0.32, h * 0.90), o + Vector2(w * 0.36, h * 0.42),
					o + Vector2(w * 0.25, h * 0.42)])
				draw_colored_polygon(p, col)
				for i in 6:
					var x := o.x + w * (0.30 + i * 0.09)
					draw_line(Vector2(x, o.y + h * 0.22), Vector2(x, o.y + h * (0.28 if i % 2 == 0 else 0.32)), cut, lw * 0.75)
			"sledge":
				draw_line(o + Vector2(w * 0.15, h * 0.85), o + Vector2(w * 0.70, h * 0.30), col, maxf(5.0, h * 0.09))
				var hd := PackedVector2Array([o + Vector2(w * 0.55, h * 0.05), o + Vector2(w * 0.95, h * 0.45), o + Vector2(w * 0.80, h * 0.60), o + Vector2(w * 0.40, h * 0.20)])
				draw_colored_polygon(hd, col)
				draw_line(o + Vector2(w * 0.50, h * 0.15), o + Vector2(w * 0.85, h * 0.50), cut, lw)
			"book":
				# hardcover textbook, tilted, with page block, spine band, integral sign and throw arcs
				var c := o + Vector2(w * 0.56, h * 0.5)
				var bw := h * 0.62
				var bh := h * 0.84
				var rot := -0.22
				var corners := [Vector2(-bw * 0.5, -bh * 0.5), Vector2(bw * 0.5, -bh * 0.5), Vector2(bw * 0.5, bh * 0.5), Vector2(-bw * 0.5, bh * 0.5)]
				var cover := PackedVector2Array()
				var pages := PackedVector2Array()
				for v in corners:
					cover.append(c + (v as Vector2).rotated(rot))
					pages.append(c + ((v as Vector2) + Vector2(bh * 0.07, bh * 0.05)).rotated(rot))
				draw_colored_polygon(pages, Color(col, col.a * 0.45))
				for i in 3:
					var t := 0.25 + i * 0.25
					var a := c + Vector2(bw * 0.5 + bh * 0.02, -bh * 0.5 + bh * t).rotated(rot)
					draw_line(a, a + Vector2(bh * 0.05, bh * 0.04).rotated(rot), cut, 1.5)
				draw_colored_polygon(cover, col)
				# spine band
				var s0 := c + Vector2(-bw * 0.5 + bw * 0.14, -bh * 0.5).rotated(rot)
				var s1 := c + Vector2(-bw * 0.5 + bw * 0.14, bh * 0.5).rotated(rot)
				draw_line(s0, s1, cut, lw * 1.4)
				# title bar + integral sign
				var t0 := c + Vector2(-bw * 0.18, -bh * 0.30).rotated(rot)
				var t1 := c + Vector2(bw * 0.38, -bh * 0.30).rotated(rot)
				draw_line(t0, t1, cut, lw)
				draw_set_transform(c + Vector2(bw * 0.08, bh * 0.08).rotated(rot), rot, Vector2.ONE)
				var fs := int(h * 0.42)
				draw_string(FS.font(&"bold"), Vector2(-fs * 0.2, fs * 0.35), "∫", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, cut)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				# throw arcs
				for i in 3:
					var y := o.y + h * (0.30 + i * 0.18)
					draw_line(Vector2(o.x + w * (0.06 + i * 0.04), y), Vector2(o.x + w * (0.26 + i * 0.02), y), Color(col, col.a * (0.7 - i * 0.18)), lw)
			"emp":
				var c := o + Vector2(w * 0.5, h * 0.5)
				var s := h / 74.0
				draw_arc(c, h * 0.42, 0, TAU, 40, col, lw, true)
				draw_arc(c, h * 0.26, 0, TAU, 40, Color(col, col.a * 0.6), lw * 0.7, true)
				for i in 4:
					var a := PI * 0.25 + i * PI * 0.5
					draw_line(c + Vector2.from_angle(a) * h * 0.47, c + Vector2.from_angle(a) * h * 0.56, Color(col, col.a * 0.7), lw)
				draw_colored_polygon(PackedVector2Array([c + Vector2(4, -22) * s, c + Vector2(-10, 3) * s, c + Vector2(-1, 3) * s,
					c + Vector2(-5, 22) * s, c + Vector2(10, -4) * s, c + Vector2(1, -4) * s]), col)
			"barrel":
				# road-construction drum: tapered body, reflective bands, ballast ring + a DETOUR arrow sign
				var bx := o.x + w * 0.20
				var bw := h * 0.56
				var top := o.y + h * 0.10
				var bot := o.y + h * 0.86
				var drum := PackedVector2Array([Vector2(bx + bw * 0.10, top), Vector2(bx + bw * 0.90, top),
					Vector2(bx + bw, bot), Vector2(bx, bot)])
				draw_colored_polygon(drum, col)
				draw_rect(Rect2(bx + bw * 0.30, top - h * 0.07, bw * 0.40, h * 0.07), col)
				for i in 2:
					var y0 := top + (bot - top) * (0.22 + i * 0.36)
					var bh := (bot - top) * 0.16
					var inset0 := bw * 0.10 * (1.0 - (y0 - top) / (bot - top))
					var inset1 := bw * 0.10 * (1.0 - (y0 + bh - top) / (bot - top))
					draw_colored_polygon(PackedVector2Array([Vector2(bx + inset0, y0), Vector2(bx + bw - inset0, y0),
						Vector2(bx + bw - inset1, y0 + bh), Vector2(bx + inset1, y0 + bh)]), cut)
				draw_rect(Rect2(bx - bw * 0.12, bot, bw * 1.24, h * 0.08), col)
				# arrow sign on a post
				var sx := bx + bw + w * 0.10
				var sw := w - (sx - o.x) - 2.0
				var sy := o.y + h * 0.18
				var sh := h * 0.36
				draw_line(Vector2(sx + sw * 0.45, sy + sh), Vector2(sx + sw * 0.45, bot + h * 0.08), col, lw)
				var sign := PackedVector2Array([Vector2(sx, sy), Vector2(sx + sw * 0.72, sy), Vector2(sx + sw, sy + sh * 0.5),
					Vector2(sx + sw * 0.72, sy + sh), Vector2(sx, sy + sh)])
				draw_colored_polygon(sign, col)
				for i in 3:
					var xx := sx + sw * (0.14 + i * 0.2)
					draw_line(Vector2(xx, sy + sh * 0.22), Vector2(xx + sw * 0.1, sy + sh * 0.5), cut, lw)
					draw_line(Vector2(xx + sw * 0.1, sy + sh * 0.5), Vector2(xx, sy + sh * 0.78), cut, lw)
			_:
				draw_rect(r.grow(-20), col, false, 2.0)


# ================================================================= tiny lock glyph
class LockGlyph extends Control:
	const FS := preload("res://ui/frontend/FeStyle.gd")

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.5)
		var col := Color(FS.GOLD, 0.8)
		draw_arc(c + Vector2(0, -3), 6.5, PI, TAU, 12, col, 2.5, true)
		draw_line(c + Vector2(-6.5, -3), c + Vector2(-6.5, 1), col, 2.5)
		draw_line(c + Vector2(6.5, -3), c + Vector2(6.5, 1), col, 2.5)
		draw_rect(Rect2(c + Vector2(-10, 1), Vector2(20, 13)), col)
