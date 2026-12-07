extends SceneTree
## Verifies the project-wide theme (gui/theme/custom) gives un-themed Controls Chakra Petch,
## including other teams' UI (ShopMenu, AureliusBanner).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/frontend/test_theme.gd

const THEME_PATH := "res://ui/frontend/ProjectTheme.tres"
var _fails := 0


func _ok(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _is_chakra(f: Font) -> bool:
	if f == null:
		return false
	var p := f.resource_path
	if p == "" and f is FontVariation:
		var b := (f as FontVariation).base_font
		p = b.resource_path if b != null else ""
	return p.contains("ChakraPetch")


func _labels(n: Node, out: Array) -> void:
	if n is Label or n is Button:
		out.append(n)
	for c in n.get_children():
		_labels(c, out)


func _font_key(f: Font) -> String:
	if f == null:
		return "null"
	if f == ThemeDB.fallback_font:
		return "GODOT_DEFAULT"
	if f is SystemFont:
		return "SystemFont(%s)" % ",".join((f as SystemFont).font_names.slice(0, 2))
	if f is FontVariation and (f as FontVariation).base_font != null:
		return "var:" + _font_key((f as FontVariation).base_font)
	return f.resource_path.get_file()


## Theme-inherited text must be Chakra Petch; explicit overrides must be Chakra/IBM Plex Mono
## (the project's fonts), never Godot's default. SystemFont overrides are reported (owner: that team).
func _check_tree(n: Node, tag: String) -> void:
	var ls: Array = []
	_labels(n, ls)
	var seen := {}
	var inherited_bad := 0
	var default_hits := 0
	var system_hits := 0
	for l in ls:
		var c := l as Control
		var f: Font = c.get_theme_font("font")
		var k := _font_key(f)
		seen[k] = int(seen.get(k, 0)) + 1
		if k == "GODOT_DEFAULT":
			default_hits += 1
		if k.begins_with("SystemFont"):
			system_hits += 1
		if not c.has_theme_font_override("font") and not _is_chakra(f) and not k.begins_with("SystemFont"):
			inherited_bad += 1
	print("  %s: %d text controls, fonts: %s" % [tag, ls.size(), seen])
	_ok(ls.size() > 0, "%s has text controls" % tag)
	_ok(default_hits == 0, "%s: no control renders Godot's default font" % tag)
	_ok(inherited_bad == 0, "%s: every theme-inherited control uses Chakra Petch" % tag)
	if system_hits > 0:
		print("INFO: %s: %d controls use an explicit SystemFont override (owner team's choice; not themeable)" % [tag, system_hits])


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := load(THEME_PATH) as Theme
	_ok(t != null, "ProjectTheme.tres loads")
	if t != null:
		_ok(_is_chakra(t.default_font), "default_font is Chakra Petch (%s)" % t.default_font.resource_path)
	var custom := str(ProjectSettings.get_setting("gui/theme/custom", ""))
	_ok(custom == THEME_PATH, "gui/theme/custom = %s" % custom)

	var plain := Label.new()
	plain.text = "x"
	root.add_child(plain)
	await process_frame
	_ok(_is_chakra(plain.get_theme_font("font")), "plain Label -> Chakra Petch")
	var btn := Button.new()
	root.add_child(btn)
	await process_frame
	_ok(_is_chakra(btn.get_theme_font("font")), "plain Button -> Chakra Petch")
	_ok(plain.get_theme_font_size("font_size") == 16, "default font size unchanged (16) -> no layout shifts")

	# Other teams' UI
	if ResourceLoader.exists("res://ui/shop/ShopMenu.tscn"):
		var shop: Node = (load("res://ui/shop/ShopMenu.tscn") as PackedScene).instantiate()
		root.add_child(shop)
		await process_frame
		await process_frame
		_check_tree(shop, "ShopMenu")
		shop.queue_free()
	var banner_script := load("res://ui/AureliusBanner.gd") as Script
	if banner_script != null:
		var banner: Node = banner_script.new()
		root.add_child(banner)
		await process_frame
		await process_frame
		_check_tree(banner, "AureliusBanner")
		banner.queue_free()

	await process_frame
	print("PASS: theme" if _fails == 0 else "FAIL: theme (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
