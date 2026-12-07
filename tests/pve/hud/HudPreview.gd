extends Node3D
## HUD self-test harness: renders PveHUD over a simple 3D backdrop with fake, animated data.
## Run (windowed, Vulkan; hold .tools\capture.lock):
##   godot --audio-driver Dummy --path . --resolution 1920x1080 res://tests/pve/hud/HudPreview.tscn -- --scenario=combat --shot=C:/abs/out.png
## Args (after --): --scenario=combat|lowhp|downed|spectate|boss|capture|reviving|calm
##                  --shot=PATH  --shot_delay=SEC (default 2.2)  --hud_scale=F  --colorblind=protan|deutan|tritan
##                  --high_contrast  --stay (don't quit after shot)  --size=WxH (forces window size)

const HUD_SCENE := "res://ui/hud/PveHUD.tscn"

var hud: Node = null
var cam: Camera3D = null
var args := {}
var t := 0.0
var _shot_done := false
var _next_feed := 0.4
var _next_dmg := 0.25
var _next_hurt := 0.9
var _next_toast := 0.6
var _feed_i := 0
var _enemies: Array[Node3D] = []

const FEED := [
	{"killer": "Murad", "killer_color": 0, "weapon": "Zucrow Pulse Carbine", "victim": "Rogue Delivery Bot", "headshot": true, "local": true},
	{"killer": "Jess", "killer_color": 1, "weapon": "Boilermaker Sledge", "victim": "TA-Bot Proctor", "headshot": false},
	{"killer": "", "weapon": "DOWNED", "victim": "Dev", "victim_color": 2, "event": "downed"},
	{"killer": "Sam", "killer_color": 3, "weapon": "Train-Whistle Sonic Cannon", "victim": "PowerPoint Sniper", "headshot": true},
	{"killer": "Murad", "killer_color": 0, "weapon": "REVIVED", "victim": "Dev", "victim_color": 2, "event": "revive", "local": true},
]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a).trim_prefix("--")
		var i := s.find("=")
		if i >= 0:
			args[s.substr(0, i)] = s.substr(i + 1)
		else:
			args[s] = true
	_force_size()
	_build_backdrop()
	hud = load(HUD_SCENE).instantiate()
	hud.set("preview_mode", true)
	add_child(hud)
	var over := {}
	if args.has("hud_scale"): over.hud_scale = float(args.hud_scale)
	if args.has("colorblind"): over.colorblind = String(args.colorblind)
	if args.has("high_contrast"): over.high_contrast = true
	if not over.is_empty():
		hud.call("apply_settings_override", over)
	_seed_state()

func scenario() -> String:
	return String(args.get("scenario", "combat"))

## Settings/graphics autoloads may force fullscreen from user://settings.cfg — the harness overrides it.
func _force_size() -> void:
	if not args.has("size"):
		return
	var wh := String(args.size).split("x")
	if wh.size() != 2:
		return
	var want := Vector2i(int(wh[0]), int(wh[1]))
	var win := get_window()
	if win.mode != Window.MODE_WINDOWED:
		win.mode = Window.MODE_WINDOWED
	win.borderless = true
	if win.size != want:
		win.size = want
	win.position = Vector2i.ZERO

# ------------------------------------------------------------------ backdrop
func _build_backdrop() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.32, 0.5, 0.78)
	mat.sky_horizon_color = Color(0.86, 0.82, 0.74)
	mat.ground_horizon_color = Color(0.5, 0.46, 0.4)
	mat.ground_bottom_color = Color(0.2, 0.19, 0.17)
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_density = 0.004
	env.fog_light_color = Color(0.8, 0.78, 0.74)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.42, 0.3)
	ground.material_override = gm
	add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1869
	var brick := StandardMaterial3D.new()
	brick.albedo_color = Color(0.55, 0.27, 0.2)
	var conc := StandardMaterial3D.new()
	conc.albedo_color = Color(0.72, 0.7, 0.66)
	for i in 26:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(rng.randf_range(10, 34), rng.randf_range(8, 30), rng.randf_range(10, 30))
		b.mesh = bm
		b.material_override = brick if i % 3 != 0 else conc
		var ang := rng.randf() * TAU
		var r := rng.randf_range(45, 180)
		b.position = Vector3(cos(ang) * r, bm.size.y * 0.5, sin(ang) * r - 40.0)
		add_child(b)
	var path := MeshInstance3D.new()
	var pmesh := PlaneMesh.new()
	pmesh.size = Vector2(8, 400)
	path.mesh = pmesh
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.62, 0.6, 0.56)
	path.material_override = pmat
	path.position = Vector3(0, 0.02, -100)
	add_child(path)
	# A few "robots" (red-eyed boxes) as damage-number anchors.
	var robo := StandardMaterial3D.new()
	robo.albedo_color = Color(0.18, 0.19, 0.22)
	robo.metallic = 0.6
	for i in 3:
		var e := MeshInstance3D.new()
		var em := CapsuleMesh.new()
		em.radius = 0.6
		em.height = 2.2
		e.mesh = em
		e.material_override = robo
		e.position = Vector3(-6 + i * 6.5, 1.1, -18 - i * 5)
		add_child(e)
		_enemies.append(e)
	cam = Camera3D.new()
	cam.fov = 80
	cam.position = Vector3(0, 1.7, 0)
	cam.rotation_degrees = Vector3(-2, 0, 0)
	add_child(cam)
	cam.make_current()

# ------------------------------------------------------------------ fake data
func _seed_state() -> void:
	var sectors := [
		{"id": &"res_halls_west", "name": "West Res Halls", "state": &"liberated", "center": Vector2(-160, 40), "radius": 90.0,
			"polygon": PackedVector2Array([Vector2(-260, -20), Vector2(-90, -40), Vector2(-70, 120), Vector2(-240, 140)])},
		{"id": &"engineering_mall", "name": "Engineering Mall", "state": &"contested", "center": Vector2(0, -60), "radius": 80.0,
			"polygon": PackedVector2Array([Vector2(-80, -150), Vector2(90, -140), Vector2(80, 20), Vector2(-75, 25)])},
		{"id": &"memorial_mall", "name": "Memorial Mall", "state": &"locked", "center": Vector2(150, -20), "radius": 80.0,
			"polygon": PackedVector2Array([Vector2(90, -140), Vector2(260, -120), Vector2(250, 90), Vector2(80, 20)])},
		{"id": &"pmu", "name": "Purdue Memorial Union", "state": &"locked", "center": Vector2(30, 120), "radius": 70.0,
			"polygon": PackedVector2Array([Vector2(-75, 25), Vector2(80, 20), Vector2(110, 200), Vector2(-60, 210)])},
	]
	var st := {
		"name": "Murad", "color": 0,
		"hp": 100.0, "max_hp": 100.0, "shield": 75.0, "max_shield": 100.0, "shield_tier": 3,
		"life": 0, "bleed_left": 0.0, "bleed_max": 35.0, "revive_progress": 0.0, "self_revives": 0,
		"bucks": 2350,
		"weapon": {"id": &"zucrow_carbine", "name": "Zucrow Pulse Carbine", "tier": 2, "mag": 27, "mag_size": 36, "reserve": 216, "fire_mode": "AUTO", "reloading": false, "reload_progress": 0.0},
		"slots": [
			{"slot": "primary", "id": &"zucrow_carbine", "name": "Zucrow Pulse Carbine", "tier": 2, "active": true, "key": "1"},
			{"slot": "secondary", "id": &"slayter_sidearm", "name": "Slayter Sidearm", "tier": 1, "active": false, "key": "2"},
			{"slot": "heavy", "id": &"train_whistle", "name": "Train-Whistle Sonic Cannon", "tier": 4, "active": false, "key": "3"},
			{"slot": "melee", "id": &"sledge", "name": "Boilermaker Sledge", "tier": 0, "active": false, "key": "4"},
		],
		"abilities": [
			{"id": &"textbook_grenade", "name": "Textbook Grenade", "key": "G", "charges": 2, "max_charges": 3, "cooldown": 0.0, "cooldown_max": 0.0, "icon": "grenade"},
			{"id": &"blue_light_emp", "name": "Blue-Light EMP", "key": "Q", "charges": 1, "max_charges": 2, "cooldown": 0.0, "cooldown_max": 0.0, "icon": "emp"},
			{"id": &"pete_bot", "name": "Pete-Bot Drone", "key": "T", "charges": 0, "max_charges": 1, "cooldown": 41.0, "cooldown_max": 75.0, "icon": "drone"},
			{"id": &"short_circuit", "name": "Short-Circuit", "key": "X", "charges": 1, "max_charges": 1, "cooldown": 0.0, "cooldown_max": 20.0, "icon": "hack"},
		],
		"squad": [
			{"peer_id": 2, "name": "Jess", "color": 1, "hp": 82.0, "max_hp": 100.0, "shield": 50.0, "max_shield": 100.0, "shield_tier": 2, "life": 0, "ping_ms": 18, "pos": Vector3(-22, 0, -30)},
			{"peer_id": 3, "name": "Dev", "color": 2, "hp": 0.0, "max_hp": 100.0, "shield": 0.0, "max_shield": 75.0, "shield_tier": 1, "life": 1, "bleed_left": 21.0, "bleed_max": 35.0, "revive_progress": 0.35, "ping_ms": 42, "pos": Vector3(14, 0, -48)},
			{"peer_id": 4, "name": "Sam", "color": 3, "hp": 34.0, "max_hp": 100.0, "shield": 0.0, "max_shield": 100.0, "shield_tier": 2, "life": 0, "ping_ms": 95, "pos": Vector3(40, 0, 10), "speaking": true},
			{"peer_id": 5, "name": "Priya", "color": 4, "hp": 0.0, "max_hp": 100.0, "shield": 0.0, "max_shield": 100.0, "shield_tier": 4, "life": 2, "ping_ms": 160, "pos": Vector3(-70, 0, 60)},
		],
		"player_pos": Vector3(0, 0, 0), "player_yaw": 0.0, "camera": cam,
		"map": {
			"sectors": sectors,
			"rest_stops": [
				{"id": &"wiley", "name": "Wiley Dining Court", "pos": Vector3(-140, 0, 60), "state": &"open"},
				{"id": &"windsor", "name": "Windsor Dining Court", "pos": Vector3(60, 0, -110), "state": &"occupied"},
				{"id": &"cfa_pmu", "name": "Chick-fil-A @ PMU", "pos": Vector3(20, 0, 130), "state": &"closed"},
			],
			"objectives": [
				{"pos": Vector3(-20, 0, -90), "label": "A", "kind": "hack"},
				{"pos": Vector3(35, 0, -70), "label": "B", "kind": "destroy"},
				{"pos": Vector3(-10, 0, -20), "label": "C", "kind": "hold", "done": true},
				# far cluster (real-match style: several get_markers for one distant sector) -> one rim glyph + count
				{"pos": Vector3(-560, 0, 40), "label": "Secure the generator", "kind": "objective"},
				{"pos": Vector3(-575, 0, 55), "label": "Hold the courtyard", "kind": "objective"},
				{"pos": Vector3(-550, 0, 70), "label": "Extraction", "kind": "extraction"},
				{"pos": Vector3(-590, 0, 30), "label": "Clear spawners", "kind": "objective"},
			],
			"pings": [{"pos": Vector3(25, 0, -40), "color": 1, "kind": "enemy"}],
		},
		"objective": {"title": "LIBERATE ENGINEERING MALL", "subtitle": "SECTOR B · 2 OF 3 NODES",
			"lines": [
				{"text": "Hack the Turnstile Sentry", "done": true, "progress": 1.0},
				{"text": "Fix the construction (3/5 spawners)", "done": false, "progress": 0.6},
				{"text": "Hold the Fountain node", "done": false, "progress": 0.0},
			], "distance": 84.0, "timer": 0.0, "pos": Vector3(-20, 0, -90)},
		"sector_capture": {"active": false},
		"boss": {"active": false},
		"spectate": {"active": false},
		"match_state": &"sector",
	}
	match scenario():
		"lowhp":
			st.hp = 18.0; st.shield = 0.0
		"downed":
			st.hp = 0.0; st.shield = 0.0; st.life = 1; st.bleed_left = 19.0; st.revive_progress = 0.45; st.reviver_name = "Jess"; st.self_revives = 2
		"spectate":
			st.hp = 0.0; st.shield = 0.0; st.life = 2
			st.spectate = {"active": true, "target_name": "Jess", "target_color": 1, "respawn_hint": "Respawn at next sector capture — or a teammate pays 750 BB at a Blue-Light"}
		"boss":
			st.boss = {"active": true, "name": "CARILLON OVERLORD", "subtitle": "PURDUE BELL TOWER", "hp": 5800.0, "max_hp": 9000.0, "shield": 900.0, "max_shield": 2000.0, "phase": 2, "phases": 3, "pos": Vector3(30, 0, -60)}
			st.objective = {"title": "SILENCE THE BELL TOWER", "subtitle": "FINAL EXAM", "lines": [{"text": "Shoot the bell weakpoints after each toll", "done": false, "progress": 0.5}], "distance": 40.0}
		"capture":
			st.sector_capture = {"active": true, "name": "Engineering Fountain Node", "progress": 0.62, "state": &"contested", "contested": true, "index": 4, "count": 6}
			# worst-case Match title (pre-shortening) -> must wrap to 2 rows, not "...IS BOA..."
			st.objective = {"title": "THE BOILERMAKER SPECIAL IS BOARDING", "subtitle": "SECTOR 4 · ESCORT", "lines": [{"text": "Hold the platform until the train departs", "done": false, "progress": 0.4}], "distance": 25.0, "timer": 42.0}
		"reviving":
			st.revive_target = {"name": "Dev", "progress": 0.55}
		"calm":
			st.squad = st.squad.slice(0, 2)
			st.player_pos = Vector3(-110, 0, 30)  # inside West Res Halls, near the Wiley rest stop
			# Engineering Mall just fell -> tracker already points at the next sector (no stale "Liberate Engineering Mall")
			st.objective = {"title": "LIBERATE WEST RES HALLS", "subtitle": "SECTOR C · 0 OF 2 NODES", "lines": [{"text": "Restock at Wiley Dining Court", "done": false}, {"text": "Hack the Windsor laundry node", "done": false}], "distance": 150.0}
	hud.call("set_state", st)

func _process(delta: float) -> void:
	t += delta
	if t < 1.5:
		_force_size()
	if hud == null:
		return
	var s: Dictionary = hud.get("state")
	var sc := scenario()
	# animate the look direction slowly so compass/minimap rotate
	cam.rotation.y = sin(t * 0.25) * 0.5
	s.player_yaw = cam.rotation.y
	# ammo ticking
	var w: Dictionary = s.weapon
	if sc == "combat" or sc == "boss":
		w.mag = int(36 - fmod(t * 6.0, 36.0))
		if w.mag <= 4:
			w.reloading = true
			w.reload_progress = 1.0 - float(w.mag) / 4.0
		else:
			w.reloading = false
	if sc == "lowhp":
		w.mag = 4
	# cooldown sweep
	for ab in s.abilities:
		if float(ab.cooldown_max) > 0.0 and float(ab.cooldown) > 0.0:
			ab.cooldown = maxf(0.0, float(ab.cooldown) - delta)
	if s.life == 1:
		s.bleed_left = maxf(0.0, float(s.bleed_left) - delta)
		s.revive_progress = fmod(0.45 + t * 0.12, 1.0)
	if s.sector_capture.get("active", false):
		s.sector_capture.progress = fmod(0.62 + t * 0.03, 1.0)
	if s.has("revive_target"):
		s.revive_target.progress = fmod(0.55 + t * 0.2, 1.0)
		hud.call("show_prompt", "Hold to revive DEV", &"interact", float(s.revive_target.progress))
	# teammate headings so minimap arrows turn
	for i in s.squad.size():
		s.squad[i].yaw = sin(t * 0.3 + float(i) * 1.9) * 2.5 + float(i) * 1.3
	if sc == "boss" and s.boss.get("active", false):
		# chunky periodic hits so the boss bar's damage trail is visible
		if fmod(t, 0.7) < delta:
			s.boss.hp = maxf(3100.0, float(s.boss.hp) - 220.0)
	_squadfx_tick(delta, s, sc)
	_selffx_tick(delta, s, sc)
	# events
	if sc in ["combat", "boss", "lowhp", "capture"]:
		_next_feed -= delta
		if _next_feed <= 0.0:
			_next_feed = 0.55
			if _feed_i < FEED.size():
				hud.call("kill_feed_push", FEED[_feed_i])
				_feed_i += 1
		_next_dmg -= delta
		if _next_dmg <= 0.0:
			_next_dmg = 0.18
			var e: Node3D = _enemies[randi() % _enemies.size()]
			var crit := randf() < 0.3
			var shield := randf() < 0.35
			hud.call("damage_number", e.global_position + Vector3(randf_range(-0.4, 0.4), 1.0 + randf() * 0.5, 0), (48.0 if crit else 24.0) * (1.5 if shield else 1.0), crit, shield)
			hud.call("hit_marker", crit, randf() < 0.1)
		_next_hurt -= delta
		if _next_hurt <= 0.0:
			_next_hurt = 1.1
			hud.call("damage_from", Vector3(randf_range(-30, 30), 1, randf_range(-30, 30)), 15.0)
	_next_toast -= delta
	if _next_toast <= 0.0 and _next_toast > -100.0:
		_next_toast = -1000.0
		if sc == "combat":
			hud.call("toast", "WILEY DINING COURT IS OPEN — EAT, HEAL, SHOP", &"good")
			hud.call("toast", "New weapon: Junior Tesla Rifle", &"loot")
			hud.call("bucks_gain", 45, "Rogue Delivery Bot")
			hud.call("subtitle", "JESS", "Shields are up on the bot, swap to plasma!", 6.0)
			hud.call("show_prompt", "Buy Venti Overclock — 225 BB", &"interact")
		elif sc == "capture":
			hud.call("announce", "SECTOR UNDER CONTEST", "", 6.0)
		elif sc == "boss":
			hud.call("announce", "PHASE 2 — THE BELLS TOLL", "", 6.0)
			hud.call("subtitle", "CARILLON OVERLORD", "Class is in session. Attendance is mandatory.", 6.0)
		elif sc == "downed":
			pass
		elif sc == "lowhp":
			hud.call("show_prompt", "Hold to revive DEV", &"interact", 0.0)
	if args.has("shot") and not _shot_done and t >= float(args.get("shot_delay", 2.2)):
		_shot_done = true
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := String(args.shot)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var err := img.save_png(path)
		print("HUDPREVIEW_SHOT: %s %dx%d err=%d window=%s mode=%d" % [path, img.get_width(), img.get_height(), err, str(get_window().size), get_window().mode])
		if not args.has("stay"):
			get_tree().quit(0 if err == OK else 1)
	if args.has("quit_after") and t > float(args.quit_after):
		get_tree().quit(0)


# ------------------------------------------------------------------ squad / feed / toast / banner fake events
var _sq_fx_done := false

func _squadfx_tick(delta: float, s: Dictionary, sc: String) -> void:
	var sq = s.get("squad", [])
	if sq is Array:
		for m in sq:
			# calm = between fights: nobody is downed / being revived
			if sc == "calm" and m is Dictionary and int(m.get("life", 0)) == 1:
				m.life = 0; m.hp = 85.0; m.shield = 50.0; m.revive_progress = 0.0; m.bleed_left = 0.0
			if m is Dictionary and int(m.get("life", 0)) == 1:
				m.bleed_left = maxf(0.0, float(m.get("bleed_left", 0.0)) - delta)
				m.revive_progress = fmod(0.35 + t * 0.15, 1.0)
		# a teammate takes a hit shortly before the shot so the damage trail is visible
		if sc == "combat" and t > 1.75 and sq.size() > 0 and float(sq[0].get("hp", 0.0)) > 60.0:
			sq[0].hp = 52.0
			sq[0].shield = 25.0
	if _sq_fx_done or t < 0.7:
		return
	_sq_fx_done = true
	match sc:
		"combat":
			hud.call("toast", "+45 BB · Rogue Delivery Bot", &"bucks")
			hud.call("toast", "+45 BB · Rogue Delivery Bot", &"bucks")
			hud.call("subtitle", "SAM", "Shields cracked! Somebody tell the vending machines to stop shooting.", 6.0)
		"downed":
			hud.call("kill_feed_push", {"killer": "TA-Bot Proctor", "weapon": "Pop Quiz Laser", "victim": "Murad", "victim_color": 0, "event": "downed"})
			hud.call("toast", "YOU'RE DOWN — CRAWL TO COVER", &"bad")
			hud.call("subtitle", "JESS", "Hang on, Murad — I'm not losing my lab partner to a Roomba.", 6.0)
		"spectate":
			hud.call("kill_feed_push", {"killer": "", "weapon": "DROPPED THE CLASS", "victim": "Murad", "victim_color": 0, "event": "dead"})
			hud.call("kill_feed_push", {"killer": "Jess", "killer_color": 1, "weapon": "Boilermaker Sledge", "victim": "TA-Bot Proctor", "headshot": false})
			hud.call("toast", "Spectating JESS — respawn at next sector capture", &"info")
			hud.call("subtitle", "JESS", "Don't worry, I'll carry the group project. Again.", 6.0)
		"calm":
			hud.call("announce", "ENGINEERING MALL LIBERATED", "Dean of Students", 6.0)
			hud.call("subtitle", "ANNOUNCER", "Engineering Mall is back in Purdue hands. Please return all borrowed robots to the front desk.", 6.0)
			hud.call("toast", "Found Senior Plasma Repeater", &"loot")
			hud.call("toast", "Shield cells running low", &"warn")
			hud.call("toast", "Rest stop ahead: Wiley Dining Court", &"info")


# ------------------------------------------------------------------ own vitals / bucks / ability fake events (vitals-ammo builder)
var _self_fx := {}

func _selffx_tick(_delta: float, s: Dictionary, sc: String) -> void:
	if sc == "heavy" or sc == "energy":
		_selffx_heavy(s, sc)
		return
	if sc == "unarmed":
		# empty weapon + no abilities -> neutral compact UNARMED, ability bar hidden; no shield
		s.weapon = {"name": "", "id": "", "mag": 0, "reserve": 0}
		s.abilities = []
		s.max_shield = 0.0
		s.shield = 0.0
		return
	if sc != "combat":
		return
	# a Short-Circuit cooldown that finishes just before the shot -> "ready" flash
	if not _self_fx.has("cd"):
		_self_fx.cd = true
		var abl = s.get("abilities", [])
		if abl is Array and abl.size() > 3:
			abl[3].cooldown = 2.05
	# take a hit that breaks the shield shortly before the shot -> crack + damage-chunk trail
	if t > 1.8 and not _self_fx.has("hit"):
		_self_fx.hit = true
		s.shield = 0.0
		s.hp = 64.0
	# bounty with an explained part (gain) + an unexplained remainder (derived popup), count-up tween
	if t > 1.5 and not _self_fx.has("bucks"):
		_self_fx.bucks = true
		hud.call("bucks_gain", 120, "Turnstile Sentry")
		s.bucks = int(s.get("bucks", 0)) + 165

# "heavy": charge-type heavy weapon mid charge-up; "energy": energy weapon overheated (vitals-ammo builder)
func _selffx_heavy(s: Dictionary, sc: String) -> void:
	var heavy := sc == "heavy"
	if heavy:
		s.weapon = {"id": "carillon_launcher", "name": "Carillon Thumper", "tier": 3, "fire_mode": "CHARGE",
			"charges": 2, "charges_max": 3, "reserve": 6, "grenades": 2, "heavy": true}
		s.charge = 0.6
	else:
		s.weapon = {"id": "arc_lance", "name": "Ross-Ade Arc Lance", "tier": 2, "fire_mode": "BEAM",
			"energy": 0.0, "energy_max": 100.0}
		s.charge = 0.0
	var sl = s.get("slots", [])
	if sl is Array:
		for e in sl:
			if e is Dictionary:
				e.active = String(e.get("slot", "")) == ("heavy" if heavy else "primary")
