extends SceneTree
## Foundation parse sweep: loads every .gd under res:// (excluding generated/tool dirs) and a set of key
## scenes, then prints a PASS/FAIL line per item. Parse errors are also printed by the engine itself
## ("SCRIPT ERROR: Parse Error"), so grep the log for both.
## Usage: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/foundation/parse_all.gd

const SKIP_DIRS: Array[String] = [".godot", ".tools", "build", ".git", "qa_captures", "addons"]
const KEY_SCENES: Array[String] = [
	"res://ui/TitleScreen.tscn",
	"res://world/PurdueOneToOneWorld.tscn",
	"res://ui/HUD.tscn",
	"res://entities/player/Player.tscn",
	"res://entities/interactables/BlueLightCallbox.tscn",
	"res://entities/interactables/KnoyGarageBay.tscn",
	"res://entities/interactables/CircuitWorkbench.tscn",
	"res://entities/interactables/HackableTerminal.tscn",
	"res://entities/interactables/DestructibleProp.tscn",
]


func _initialize() -> void:
	var scripts: Array[String] = []
	_collect("res://", scripts)
	scripts.sort()
	var fails: int = 0
	for p: String in scripts:
		var res: Resource = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_REUSE)
		var ok: bool = res is GDScript and (res as GDScript).can_instantiate()
		# can_instantiate() is false for scripts that failed to compile.
		if not ok:
			fails += 1
		print("[PARSE] %s %s" % ["PASS" if ok else "FAIL", p])
	var sfails: int = 0
	for sp: String in KEY_SCENES:
		if not ResourceLoader.exists(sp):
			print("[SCENE] MISSING %s" % sp)
			continue
		var ps: Resource = ResourceLoader.load(sp)
		var sok: bool = ps is PackedScene and (ps as PackedScene).can_instantiate()
		if not sok:
			sfails += 1
		print("[SCENE] %s %s" % ["PASS" if sok else "FAIL", sp])
	print("[SUMMARY] scripts=%d script_fails=%d scenes=%d scene_fails=%d" % [scripts.size(), fails, KEY_SCENES.size(), sfails])
	quit(0 if fails == 0 and sfails == 0 else 1)


func _collect(dir_path: String, out: Array[String]) -> void:
	var d: DirAccess = DirAccess.open(dir_path)
	if d == null:
		return
	d.include_hidden = false
	d.list_dir_begin()
	var n: String = d.get_next()
	while n != "":
		var full: String = dir_path.path_join(n) if dir_path != "res://" else "res://" + n
		if d.current_is_dir():
			if not SKIP_DIRS.has(n):
				_collect(full, out)
		elif n.ends_with(".gd"):
			out.append(full)
		n = d.get_next()
	d.list_dir_end()
