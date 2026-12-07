extends CanvasLayer
## BOILER DOWN — PvE co-op HUD controller (ui/hud/PveHUD.tscn root).
## Original art, Valorant/Apex-inspired layout (docs/pve/NET_HUD_AUDIO_RESEARCH.md §3).
##
## Find it from gameplay code:   var hud := get_tree().get_first_node_in_group("hud")
## PUBLIC API (all safe to call any time, from any peer; HUD is purely local):
##   show_prompt(text:String, action:StringName=&"interact", hold_progress:float=-1.0)   # "Hold [E] to revive ALICE"
##   hide_prompt()
##   toast(text:String, kind:StringName=&"info")            # info|good|warn|bad|loot|bucks
##   announce(text:String, speaker:String="", duration:=3.5)  # big banner + subtitle
##   subtitle(speaker:String, text:String, duration:=3.0)
##   hit_marker(crit:bool=false, kill:bool=false)
##   damage_number(world_pos:Vector3, amount:float, crit:=false, shield:=false)
##   damage_from(world_pos:Vector3, amount:float)           # damage-direction arc
##   bucks_gain(amount:int, reason:String="")
##   kill_feed_push(entry:Dictionary)                       # {killer, killer_color:int, weapon, victim, headshot:bool, local:bool}
##   bind_player(node:Node)                                 # normally automatic via EventBus.local_player_ready
##   set_state(partial:Dictionary) / preview_mode           # test harness feeds fake data (disables live polling)
##
## HUD MODEL (Dictionary `state`, pushed to widgets via apply_state; see PERF below for the cadence):
##   hp,max_hp,shield,max_shield,shield_tier:int(0-4), life:int(0 ALIVE,1 DOWNED,2 DEAD), bleed_left,bleed_max,
##   revive_progress:float(0..1), reviver_name:String, self_revives:int, bucks:int, name:String, color:int,
##   weapon:{id,name,tier,mag,mag_size,reserve,fire_mode,reloading:bool,reload_progress:float,heavy:bool}
##   slots:[{slot,id,name,tier,active:bool,key}]  abilities:[{id,name,key,charges,max_charges,cooldown,cooldown_max,icon}]
##   squad:[{peer_id,name,color,hp,max_hp,shield,max_shield,shield_tier,life,bleed_left,bleed_max,revive_progress,ping_ms,pos:Vector3,speaking:bool}]
##   player_pos:Vector3, player_yaw:float (radians, Godot yaw; forward = -Z rotated), camera:Camera3D
##   map:{sectors:[{id,name,state,center:Vector2(x,z),radius,polygon:PackedVector2Array}], rest_stops:[{id,name,pos:Vector3,state}],
##        objectives:[{pos:Vector3,label,kind}], pings:[{pos:Vector3,color:int,kind}]}
##   objective:{title,subtitle,lines:[{text,done:bool,progress:float}],distance:float,timer:float,pos:Vector3}
##   sector_capture:{active:bool,name,progress:float(0..1),state:StringName,contested:bool}
##   boss:{active:bool,name,subtitle,hp,max_hp,shield,max_shield,phase:int,phases:int}
##   spectate:{active:bool,target_name,target_color:int,respawn_hint:String}
##   match_state:StringName, revive_target:{name,progress}  (you reviving someone)

const HS := preload("res://ui/hud/HudStyle.gd")
const W := "res://ui/hud/widgets/"

## name -> [script, screen_anchor, anchor_offset(1440p px), design_size, fullscreen]
## Order = draw order (later draws on top).
const WIDGETS := [
	["vignette", "Vignette.gd", Vector2(0, 0), Vector2.ZERO, Vector2.ZERO, true],
	["damage_arcs", "DamageArcs.gd", Vector2(0, 0), Vector2.ZERO, Vector2.ZERO, true],
	["damage_numbers", "DamageNumbers.gd", Vector2(0, 0), Vector2.ZERO, Vector2.ZERO, true],
	["minimap", "Minimap.gd", Vector2(0, 0), Vector2(32, 32), Vector2(300, 300), false],
	["objective", "ObjectiveTracker.gd", Vector2(0, 0), Vector2(32, 352), Vector2(440, 220), false],
	["compass", "Compass.gd", Vector2(0.5, 0), Vector2(0, 28), Vector2(960, 64), false],
	["boss_bar", "BossBar.gd", Vector2(0.5, 0), Vector2(0, 118), Vector2(1120, 96), false],
	["sector_capture", "SectorCaptureBar.gd", Vector2(0.5, 0), Vector2(0, 224), Vector2(640, 84), false],
	["bucks", "BucksCounter.gd", Vector2(1, 0), Vector2(-32, 32), Vector2(320, 64), false],
	["kill_feed", "KillFeed.gd", Vector2(1, 0), Vector2(-32, 172), Vector2(680, 320), false],
	["toasts", "Toasts.gd", Vector2(1, 0.5), Vector2(-32, 60), Vector2(460, 300), false],
	["squad", "SquadCards.gd", Vector2(0, 1), Vector2(32, -210), Vector2(520, 330), false],
	["vitals", "VitalsCard.gd", Vector2(0, 1), Vector2(32, -32), Vector2(520, 168), false],
	["abilities", "AbilityBar.gd", Vector2(0.5, 1), Vector2(0, -32), Vector2(520, 124), false],
	["ammo", "AmmoPanel.gd", Vector2(1, 1), Vector2(-32, -32), Vector2(560, 188), false],
	["subtitles", "AnnouncerBanner.gd", Vector2(0, 0), Vector2.ZERO, Vector2.ZERO, true],
	["crosshair", "Crosshair.gd", Vector2(0.5, 0.5), Vector2.ZERO, Vector2(160, 160), false],
	["hit_marker", "HitMarker.gd", Vector2(0.5, 0.5), Vector2.ZERO, Vector2(160, 160), false],
	["prompt", "InteractPrompt.gd", Vector2(0.5, 0.5), Vector2(0, 150), Vector2(700, 120), false],
	["downed", "DownedOverlay.gd", Vector2(0, 0), Vector2.ZERO, Vector2.ZERO, true],
	["spectate", "SpectateOverlay.gd", Vector2(0, 0), Vector2.ZERO, Vector2.ZERO, true],
]

var preview_mode := false
var state: Dictionary = {}
var settings: Dictionary = {
	"hud_scale": 1.0, "colorblind": "none", "high_contrast": false, "damage_numbers": true,
	"hit_markers": true, "subtitles": true, "subtitle_size": 1.0, "reduce_shake": false,
	"crosshair": {"style": "cross", "color": "#4FFFD0", "size": 10.0, "gap": 5.0, "outline": true, "thickness": 2.0, "dot": true},
}
var widgets: Dictionary = {}          # name -> Control
var root: Control = null

var _player_ref: WeakRef = null
var _local_peer := 1
var _last_bucks := -1
var _ammo_cache := {"mag": -1, "reserve": -1}
var _weapon_cache := {"id": &"", "slot": &"primary"}
var _map_cache := {"sectors": {}, "rest_stops": {}}
var _objective_cache := {}
var _boss_cache := {"active": false}
var _capture_cache := {"active": false}
var _prompt_timeout := 0.0
var _prev_life := 0
var _bleed_max_seen := 35.0
var _reload_total := 0.0
var _shield_seen := {}         # target instance_id -> last observed shield (for shield-hit damage number color)
var _auto_prompt := false      # true while the HUD itself is showing the "Hold E to revive" prompt
var _ext_prompt := false       # true while gameplay code owns the prompt (show_prompt called externally)
var _legacy_prompt_seen := false

# ------------------------------------------------------------------ PERF (docs/pve/requests/map_to_all_cpu_budget.md)
# Live polling is tiered instead of running everything every frame:
#   every frame : camera, player position/yaw (minimap, compass, damage arcs read these)
#   FAST  30 Hz : vitals, ammo/loadout, squad, revive links, hold-interactor ring, boss position, spectate
#   SLOW   4 Hz : sector map, objective, rest stops, capture gating (plus immediately on their EventBus signals)
#   CACHE  1 Hz : group lookups (players, rest stops, interactor, boss), weapon rig, InputMap key labels
# Widgets in PER_FRAME_WIDGETS step their animations inside apply_state, so they get it every frame;
# the rest only get apply_state when a poll tick actually produced new data. Hidden HUD = no processing at all.
const FAST_DT := 1.0 / 30.0
const SLOW_DT := 0.25
const CACHE_DT := 1.0
const PER_FRAME_WIDGETS := ["damage_arcs", "minimap", "objective", "compass", "boss_bar", "sector_capture", "squad"]
const SPECTATE_OFF := {"active": false}
var _fast_acc := 1.0
var _slow_acc := 1.0
var _cache_acc := 1.0
var _per_frame: Array = []          # widgets fed every frame
var _all_widgets: Array = []        # every widget, draw order
var _players: Array = []            # cached group "player"
var _rest_nodes: Array = []         # cached group "rest_stop"
var _interactor_ref: WeakRef = null # cached group "objective_interactor"
var _boss_ref: WeakRef = null       # cached group "boss"
var _rig_ref: WeakRef = null        # cached weapon rig of the bound player
var _key_cache := {}                # "action|fallback" -> key label
static var _obj_re: RegEx = null    # compiled once (was compiled per call, per objective line, per frame)
static var _clean_memo := {}        # raw objective text -> cleaned text

const GADGET_ICONS := {"grenade": "grenade", "textbook": "grenade", "emp": "emp", "wall": "wall", "detour": "wall",
	"barrel": "wall", "drone": "drone", "pete": "drone", "hack": "hack", "circuit": "hack", "med": "medkit", "heal": "medkit",
	"tray": "drone", "jetpack": "drone"}

func _ready() -> void:
	layer = 20
	add_to_group("hud")
	root = Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	for spec in WIDGETS:
		var path: String = W + spec[1]
		if not ResourceLoader.exists(path):
			continue
		var scr = load(path)
		if scr == null or not (scr is Script) or not (scr as Script).can_instantiate():
			# one broken widget (e.g. mid-edit parse error) must never take the whole HUD down
			push_warning("PveHUD: failed to load widget %s" % path)
			continue
		var w = scr.new()
		if not (w is Control):
			continue
		w.name = String(spec[0]).to_pascal_case()
		w.set("hud", self)
		w.set("screen_anchor", spec[2])
		w.set("anchor_offset", spec[3])
		if not spec[5]:
			w.set("design_size", spec[4])
		w.set("fullscreen", spec[5])
		root.add_child(w)
		widgets[spec[0]] = w
		_all_widgets.append(w)
		if PER_FRAME_WIDGETS.has(spec[0]):
			_per_frame.append(w)
	_load_settings()
	_connect_bus()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_try_autobind()
	_parse_probe_args()

# ------------------------------------------------------------------ verification probes
# --hud_probe          : print a HUD_PROBE line every 5 s with what the HUD is actually displaying (real match runs)
# --hud_shot=<path>    : save a screenshot of the real match at --hud_shot_at=<sec> (default 20); windowed runs only
var _probe := false
var _probe_t := 0.0
var _shot_path := ""
var _shot_at := 20.0
var _life_t := 0.0

func _parse_probe_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--hud_probe":
			_probe = true
		elif a.begins_with("--hud_shot="):
			_shot_path = a.substr(11)
		elif a.begins_with("--hud_shot_at="):
			_shot_at = a.substr(14).to_float()
		elif a == "--hud_perf":
			_perf = true
		elif a.begins_with("--hud_perf_mode="):
			_perf = true
			_perf_mode = a.substr(16)
		elif a == "--hud_perf_spin":
			_perf_spin = true
		elif a == "--hud_perf_bisect":
			_ab_bisect = true
	if _perf_mode == "ab":
		_ab_setup()
	if _perf:
		# run after every other node's _process, then time the rest of the frame up to render start
		# (the deferred redraw flush where every queued widget _draw runs) via frame_pre_draw.
		process_priority = 100000
		RenderingServer.frame_pre_draw.connect(_on_perf_pre_draw)
	if _perf_mode == "hidden":
		set_hud_hidden(true)
	elif _perf_mode == "off":
		for k in widgets:
			widgets[k].set_process(false)
		root.visible = false

# --hud_perf [--hud_perf_mode=hidden|off] : HUD_PERF line every 5 s with the HUD's own CPU cost
# (poll/apply µs inside PveHUD._process, widget redraws per frame) and the engine's TIME_PROCESS for A/B runs.
var _perf := false
var _perf_mode := ""
var _perf_t := 0.0
var _perf_n := 0
var _perf_poll := 0
var _perf_apply := 0
var _perf_tp := 0.0
var _perf_fps := 0.0
var _perf_draw0 := 0
var _perf_spin := false        # --hud_perf_spin: fake constant mouse-look (minimap/compass worst case)
var _perf_flush := 0
var _perf_proc_end := 0

func _on_perf_pre_draw() -> void:
	if _perf_proc_end > 0:
		_perf_flush += Time.get_ticks_usec() - _perf_proc_end
		_perf_proc_end = 0

# --hud_perf_mode=ab [--hud_perf_bisect] : in-match A/B. Cycles phases every AB_WIN s inside ONE run (kills run-to-run
# noise): "on" (HUD visible), "off" (HUD disabled), and with --hud_perf_bisect "-<widget>" (everything but that widget).
# Each phase skips AB_SETTLE s, then prints HUD_AB with fps, frame ms, process ms, the viewport's measured render
# CPU/GPU ms and canvas draw calls.
const AB_WIN := 6.0
const AB_SETTLE := 1.5
var _ab_bisect := false
var _ab_phases: Array = []
var _ab_i := -1
var _ab_t := 0.0
var _ab_off := false
var _ab_skip: Node = null
var _ab_acc: Dictionary = {}

func _ab_setup() -> void:
	var base: Array = ["on", "off"]
	if _ab_bisect:
		for k in widgets:
			base.append("-" + String(k))
	for _r in 6:
		_ab_phases.append_array(base)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_ab_next()

func _ab_apply_phase(ph: String) -> void:
	if _ab_skip != null and is_instance_valid(_ab_skip):
		_ab_skip.visible = true
		_ab_skip.set_process(true)
	_ab_skip = null
	_ab_off = ph == "off"
	root.visible = not _ab_off
	for k in widgets:
		widgets[k].set_process(not _ab_off)
	if ph.begins_with("-"):
		_ab_skip = widgets.get(StringName(ph.substr(1)), widgets.get(ph.substr(1)))
		if _ab_skip != null:
			_ab_skip.visible = false
			_ab_skip.set_process(false)
	if not _ab_off:
		_poll_now()

func _ab_next() -> void:
	_ab_i += 1
	_ab_t = 0.0
	_ab_acc = {"n": 0, "dt": 0.0, "tp": 0.0, "rc": 0.0, "rg": 0.0, "su": 0.0, "dc": 0.0, "pr": 0.0}
	if _ab_i < _ab_phases.size():
		_ab_apply_phase(String(_ab_phases[_ab_i]))

func _ab_tick(delta: float) -> void:
	if _ab_i >= _ab_phases.size():
		return
	_ab_t += delta
	if _ab_t > AB_SETTLE:
		var vp := get_viewport().get_viewport_rid()
		_ab_acc.n += 1
		_ab_acc.dt += delta
		_ab_acc.tp += Performance.get_monitor(Performance.TIME_PROCESS)
		_ab_acc.rc += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		_ab_acc.rg += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		_ab_acc.su += RenderingServer.get_frame_setup_time_cpu()
		_ab_acc.dc += RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		_ab_acc.pr += RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	if _ab_t >= AB_WIN:
		var n := float(maxi(1, int(_ab_acc.n)))
		print("HUD_AB i=%d phase=%s frames=%d fps=%.1f frame_ms=%.2f proc_ms=%.2f rcpu_ms=%.2f rgpu_ms=%.2f setup_ms=%.2f canvas_dc=%.0f canvas_prim=%.0f" % [
			_ab_i, String(_ab_phases[_ab_i]), int(_ab_acc.n), n / maxf(0.001, float(_ab_acc.dt)), float(_ab_acc.dt) / n * 1000.0,
			float(_ab_acc.tp) / n * 1000.0, float(_ab_acc.rc) / n, float(_ab_acc.rg) / n, float(_ab_acc.su) / n, float(_ab_acc.dc) / n, float(_ab_acc.pr) / n])
		_ab_next()

func _tick_perf(delta: float, poll_us: int, apply_us: int) -> void:
	_perf_t += delta
	_perf_n += 1
	_perf_poll += poll_us
	_perf_apply += apply_us
	_perf_tp += Performance.get_monitor(Performance.TIME_PROCESS)
	_perf_fps += Performance.get_monitor(Performance.TIME_FPS)
	if _perf_t >= 5.0:
		var n := float(maxi(1, _perf_n))
		print("HUD_PERF t=%.0f mode=%s%s frames=%d poll_us=%.0f apply_us=%.0f hud_us=%.0f draws_per_frame=%.2f flush_us=%.0f time_process_ms=%.2f fps=%.1f" % [
			_life_t, _perf_mode if _perf_mode != "" else "on", "+spin" if _perf_spin else "", _perf_n, _perf_poll / n, _perf_apply / n,
			(_perf_poll + _perf_apply) / n, (HS.draw_count - _perf_draw0) / n, _perf_flush / n, _perf_tp / n * 1000.0, _perf_fps / n])
		_perf_flush = 0
		_perf_t = 0.0
		_perf_n = 0
		_perf_poll = 0
		_perf_apply = 0
		_perf_tp = 0.0
		_perf_fps = 0.0
		_perf_draw0 = HS.draw_count

func _tick_probes(delta: float) -> void:
	_life_t += delta
	if _probe:
		_probe_t += delta
		if _probe_t >= 5.0:
			_probe_t = 0.0
			var wpn: Dictionary = state.get("weapon", {})
			var obj: Dictionary = state.get("objective", {})
			var mp: Dictionary = state.get("map", {})
			print("HUD_PROBE t=%.0f bound=%s peer=%d name=%s hp=%.0f/%.0f sh=%.0f/%.0f life=%d bucks=%d wpn=%s tier=%d mag=%s/%s slots=%d abil=%d squad=%d obj=\"%s\" sectors=%d stops=%d markers=%d boss=%s" % [
				_life_t, str(local_player() != null), _local_peer, str(state.get("name", "")),
				float(state.get("hp", 0)), float(state.get("max_hp", 0)), float(state.get("shield", 0)), float(state.get("max_shield", 0)),
				int(state.get("life", 0)), int(state.get("bucks", 0)), str(wpn.get("name", "")), int(wpn.get("tier", 0)),
				str(wpn.get("mag", "?")), str(wpn.get("reserve", "?")), (state.get("slots", []) as Array).size(),
				(state.get("abilities", []) as Array).size(), (state.get("squad", []) as Array).size(), str(obj.get("title", "")),
				(mp.get("sectors", []) as Array).size(), (mp.get("rest_stops", []) as Array).size(), (mp.get("objectives", []) as Array).size(),
				str(bool(state.get("boss", {}).get("active", false)))])
	if _shot_path != "" and _life_t >= _shot_at and DisplayServer.get_name() != "headless":
		# no await here (coroutines from _process tripped GDScript "stack underflow"); the viewport
		# texture read in _process returns the last fully drawn frame, which is what we want.
		var p := _shot_path
		_shot_path = ""
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(p.get_base_dir())
		var err := img.save_png(p)
		print("HUD_SHOT: %s %dx%d err=%d" % [p, img.get_width(), img.get_height(), err])

# ------------------------------------------------------------------ layout
func _layout() -> void:
	if root == null:
		return
	var vs: Vector2 = root.get_viewport_rect().size
	var sc: float = clampf(float(settings.get("hud_scale", 1.0)), 0.6, 1.5)
	for k in widgets:
		var w: Control = widgets[k]
		if w.get("fullscreen"):
			w.position = Vector2.ZERO
			w.size = vs
			w.scale = Vector2.ONE
			continue
		var a: Vector2 = w.get("screen_anchor")
		var off: Vector2 = w.get("anchor_offset")
		var ds: Vector2 = w.get("design_size")
		w.size = ds
		w.pivot_offset = Vector2.ZERO
		w.scale = Vector2(sc, sc)
		w.position = a * vs + off * sc - a * ds * sc
	for k in widgets:
		widgets[k].call("on_settings_changed")

# ------------------------------------------------------------------ settings
func _settings_node() -> Node:
	return get_node_or_null("/root/Settings")

func _load_settings() -> void:
	var st := _settings_node()
	if st != null and st.has_method("get_value"):
		settings.hud_scale = float(st.get_value("gameplay", "hud_scale", settings.hud_scale))
		settings.damage_numbers = bool(st.get_value("gameplay", "damage_numbers", settings.damage_numbers))
		settings.hit_markers = bool(st.get_value("gameplay", "hit_markers", settings.hit_markers))
		var ch = st.get_value("gameplay", "crosshair", settings.crosshair)
		if ch is Dictionary:
			var merged: Dictionary = settings.crosshair.duplicate()
			merged.merge(ch, true)
			settings.crosshair = merged
		settings.colorblind = String(st.get_value("accessibility", "colorblind", settings.colorblind))
		settings.high_contrast = bool(st.get_value("accessibility", "high_contrast_hud", settings.high_contrast))
		settings.reduce_shake = bool(st.get_value("accessibility", "reduce_shake", settings.reduce_shake))
		settings.subtitles = bool(st.get_value("audio", "subtitles", settings.subtitles))
		var ss = st.get_value("accessibility", "subtitle_size", settings.subtitle_size)
		settings.subtitle_size = _subtitle_scale(ss)
	_apply_settings()

func _subtitle_scale(v) -> float:
	if v is String or v is StringName:
		match String(v):
			"small": return 0.85
			"large": return 1.25
			"huge", "xl": return 1.5
		return 1.0
	return clampf(float(v), 0.6, 2.0)

## Test/harness override. Keys as in `settings`.
func apply_settings_override(over: Dictionary) -> void:
	settings.merge(over, true)
	_apply_settings()

func _apply_settings() -> void:
	HS.colorblind = String(settings.get("colorblind", "none"))
	HS.high_contrast = bool(settings.get("high_contrast", false))
	_layout()

func _on_settings_changed(_section, _key, _value) -> void:
	_key_cache.clear()
	_load_settings()

# ------------------------------------------------------------------ event bus
func _bus() -> Node:
	return get_node_or_null("/root/EventBus")

func _c(sig: String, cb: Callable) -> bool:
	var eb := _bus()
	if eb == null or not eb.has_signal(sig):
		return false
	if not eb.is_connected(sig, cb):
		eb.connect(sig, cb)
	return true

func _connect_bus() -> void:
	_c("local_player_ready", bind_player)
	_c("settings_changed", _on_settings_changed)
	_c("damage_dealt", _on_damage_dealt)
	if not _c("player_hurt", _on_player_hurt):
		_c("player_damaged", _on_legacy_player_damaged)
	_c("currency_changed", _on_currency_changed)
	_c("enemy_killed", _on_enemy_killed)
	_c("kill_feed", kill_feed_push)
	_c("player_downed", _on_player_downed)
	_c("player_revived", _on_player_revived)
	_c("player_died", _on_player_died)
	_c("player_respawned", _on_player_respawned)
	_c("squad_wiped", _on_squad_wiped)
	_c("weapon_changed", _on_weapon_changed)
	_c("ammo_changed", _on_ammo_changed)
	_c("weapon_fired", _on_legacy_weapon_fired)
	_c("weapon_switched", _on_legacy_weapon_switched)
	_c("objective_changed", _on_objective_changed)
	_c("sector_state_changed", _on_sector_state_changed)
	_c("rest_stop_state_changed", _on_rest_stop_state_changed)
	_c("boss_spawned", _on_boss_spawned)
	_c("boss_health_changed", _on_boss_health_changed)
	_c("boss_defeated", _on_boss_defeated)
	_c("announcer_line", _on_announcer_line)
	_c("bark", _on_bark)
	_c("interaction_prompt_changed", _on_legacy_prompt)
	_c("match_state_changed", _on_match_state_changed)

func _is_local(peer_id: int) -> bool:
	return peer_id == _local_peer or peer_id == 0

# ------------------------------------------------------------------ binding & polling
func _try_autobind() -> void:
	if _player_ref != null and _player_ref.get_ref() != null:
		return
	var tree := get_tree()
	if tree == null:
		return
	_local_peer = _my_peer_id()
	for p in tree.get_nodes_in_group("player"):
		if p is Node and (str(p.name) == str(_local_peer) or int(HS.g(p, "peer_id", -1)) == _local_peer):
			bind_player(p)
			return
	var ps := tree.get_nodes_in_group("player")
	if ps.size() == 1:
		bind_player(ps[0])

func _my_peer_id() -> int:
	var net := get_node_or_null("/root/Net")
	if net != null and net.has_method("local_peer_id"):
		return int(net.call("local_peer_id"))
	if multiplayer != null and multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 1

func bind_player(node: Node) -> void:
	if node == null:
		return
	_player_ref = weakref(node)
	_local_peer = _my_peer_id()
	var pid = HS.g(node, "peer_id", null)
	if pid != null and int(pid) > 0:
		_local_peer = int(pid)
	_last_bucks = -1
	_rig_ref = null
	_cache_acc = CACHE_DT
	_poll_now()
	print("HUD_BOUND peer=%d node=%s" % [_local_peer, str(node.get_path()) if node.is_inside_tree() else str(node.name)])

func local_player() -> Node:
	return _player_ref.get_ref() if _player_ref != null else null

func set_state(partial: Dictionary) -> void:
	state.merge(partial, true)

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec() if _perf else 0
	if _perf_mode == "ab":
		_ab_tick(delta)
	if _perf_mode == "off" or _ab_off or (_hud_hidden and root != null and not root.visible):
		# HUD fully faded out (pause menu / photo mode / perf A-B baseline): nothing to show, so nothing
		# to poll. set_hud_hidden(false) forces a full refresh on the way back in.
		if _perf:
			_life_t += delta
			_tick_perf(delta, 0, 0)
			_perf_proc_end = Time.get_ticks_usec()
		return
	var fresh := true
	if not preview_mode:
		fresh = _poll_live(delta)
	if _prompt_timeout > 0.0:
		_prompt_timeout -= delta
		if _prompt_timeout <= 0.0:
			hide_prompt()
	var t1 := Time.get_ticks_usec() if _perf else 0
	# widgets that animate inside apply_state get it every frame; the rest only when a poll produced data
	for w in (_all_widgets if fresh else _per_frame):
		if w == _ab_skip:
			continue
		w.apply_state(state)
	if _perf:
		_tick_perf(delta, t1 - t0, Time.get_ticks_usec() - t1)
	if _probe or _shot_path != "":
		_tick_probes(delta)
	elif _perf:
		_life_t += delta
	if _perf:
		_perf_proc_end = Time.get_ticks_usec()

## Forces every poll tier to run on the next frame (after unhide, rebind, or a state-change signal).
func _poll_now(slow: bool = true) -> void:
	_fast_acc = FAST_DT
	if slow:
		_slow_acc = SLOW_DT

## Returns true when a poll tick refreshed `state` this frame (FAST tier), false on in-between frames.
func _poll_live(delta: float) -> bool:
	_fast_acc += delta
	_slow_acc += delta
	_cache_acc += delta
	var p := local_player()
	# --- every frame: only the cheap reads the per-frame widgets (minimap/compass/arcs) need
	state.camera = get_viewport().get_camera_3d()
	if p is Node3D:
		state.player_pos = (p as Node3D).global_position
		state.player_yaw = float(HS.g(p, "net_yaw", (p as Node3D).global_rotation.y))
	if _perf_spin:
		state.camera = null
		state.player_yaw = _life_t * 1.6
	if _fast_acc < FAST_DT:
		return false
	_fast_acc = 0.0
	if _cache_acc >= CACHE_DT:
		_cache_acc = 0.0
		_refresh_caches(p)
	# --- FAST tier (30 Hz)
	if p != null:
		state.hp = float(HS.g(p, "hp", HS.g(p, "_local_hp", 100.0)))
		state.max_hp = maxf(1.0, float(HS.g(p, "max_hp", HS.g(p, "_local_max_hp", 100.0))))
		state.shield = float(HS.g(p, "shield", HS.g(p, "_local_armor", 0.0)))
		state.max_shield = float(HS.g(p, "max_shield", HS.g(p, "_local_max_armor", 100.0)))
		state.shield_tier = int(HS.g(p, "shield_tier", clampi(int(round((state.max_shield - 50.0) / 25.0)), 0, 4)))
		state.life = int(HS.g(p, "life_state", 0))
		state.bleed_left = float(HS.g(p, "bleed_left", 0.0))
		if state.life == 1 and _prev_life != 1:
			_bleed_max_seen = maxf(1.0, state.bleed_left)
		_bleed_max_seen = maxf(_bleed_max_seen, state.bleed_left)
		state.bleed_max = float(HS.g(p, "bleed_max", _bleed_max_seen))
		_prev_life = state.life
		var rp := float(HS.g(p, "revive_progress", 0.0))
		state.revive_progress = rp if rp <= 1.0 else clampf(rp / 4.0, 0.0, 1.0)
		state.self_revives = int(HS.g(p, "self_revives_left", HS.g(p, "self_revives", 0)))
		state.self_reviving = bool(HS.g(p, "self_reviving", false))
		state.bucks = int(HS.g(p, "boiler_bucks", state.get("bucks", 0)))
		if _last_bucks >= 0 and state.bucks > _last_bucks and not _bus_has("currency_changed"):
			bucks_gain(state.bucks - _last_bucks)
		_last_bucks = state.bucks
		if _slow_acc >= SLOW_DT or not state.has("name"):
			state.name = String(HS.g(p, "display_name", _peer_name(_local_peer)))
			state.color = int(HS.g(p, "color_index", _peer_color(_local_peer)))
		_poll_weapon(p)
		_poll_abilities(p)
	state.squad = _poll_squad(p)
	if p != null:
		_poll_revive_links(p)
		_poll_hold_interactor()
	# --- SLOW tier (4 Hz, or right after an objective/sector/match signal)
	if _slow_acc >= SLOW_DT:
		_slow_acc = 0.0
		state.map = _poll_map()
		state.objective = _poll_objective()
		state.sector_capture = _gated_capture()
	state.boss = _boss_cache
	if bool(_boss_cache.get("active", false)):
		var bn: Node = _boss_ref.get_ref() if _boss_ref != null else null
		if bn == null:
			bn = get_tree().get_first_node_in_group("boss")
			_boss_ref = weakref(bn) if bn != null else null
		if bn is Node3D and (bn as Node3D).is_inside_tree():
			_boss_cache.pos = (bn as Node3D).global_position
	var life := int(state.get("life", 0))
	if life == 2:
		var tgt := _spectate_target(p)
		state.spectate = {"active": true, "target_name": tgt.get("name", "TEAMMATE"), "target_color": tgt.get("color", 0),
			"respawn_hint": String(HS.g(p, "respawn_hint", "Respawn at next sector capture — or a teammate pays 750 BB at a Blue-Light"))}
	else:
		state.spectate = SPECTATE_OFF
	return true

## CACHE tier: group scans and node lookups that used to run every frame.
func _refresh_caches(p: Node) -> void:
	var tree := get_tree()
	if p == null:
		_try_autobind()
		p = local_player()
	_players = tree.get_nodes_in_group("player")
	_rest_nodes = tree.get_nodes_in_group("rest_stop")
	var oi := tree.get_first_node_in_group("objective_interactor")
	_interactor_ref = weakref(oi) if oi != null else null
	if bool(_boss_cache.get("active", false)):
		var bn := tree.get_first_node_in_group("boss")
		_boss_ref = weakref(bn) if bn != null else null
	_rig_ref = null
	if p != null:
		var rig := _find_rig(p)
		_rig_ref = weakref(rig) if rig != null else null
	_key_cache.clear()   # rebinds are rare; 1 Hz refresh keeps keycaps honest without per-frame InputMap walks

## Cached weapon rig of the bound player (re-resolved if it was freed / swapped).
func _rig(p: Node) -> Node:
	var r: Node = _rig_ref.get_ref() if _rig_ref != null else null
	if r == null or not r.is_inside_tree():
		r = _find_rig(p)
		_rig_ref = weakref(r) if r != null else null
	return r

## Capture bar only while the local player stands inside the contested sector. Match flags the whole current
## sector "contested" the moment it unlocks, so an ungated bar would nag you from across campus.
func _gated_capture() -> Dictionary:
	var active := bool(_capture_cache.get("active", false))
	var sectors: Array = []
	var mp = state.get("map", {})
	if mp is Dictionary:
		sectors = mp.get("sectors", [])
	var sid := StringName(_capture_cache.get("id", &"")) if active else &""
	if sid == &"":
		for s in sectors:
			if s is Dictionary and bool(s.get("is_current", false)) and StringName(s.get("state", &"")) == &"contested":
				sid = StringName(s.get("id", &""))
				break
	var ppos = state.get("player_pos")
	if sid == &"":
		return _capture_cache if (active and not (ppos is Vector3)) else {"active": false}
	for k in sectors.size():
		var s = sectors[k]
		if not (s is Dictionary) or StringName(s.get("id", &"")) != sid:
			continue
		var out := {"active": true, "id": sid, "state": &"contested", "contested": true,
			"index": k + 1, "count": sectors.size(),
			"name": String(s.get("name", _capture_cache.get("name", String(sid).capitalize()))),
			"progress": float(s.get("progress", _capture_cache.get("progress", 0.0)))}
		if ppos is Vector3:
			var p2 := Vector2(ppos.x, ppos.z)
			var poly = s.get("polygon")
			if poly is PackedVector2Array and (poly as PackedVector2Array).size() >= 3:
				if not Geometry2D.is_point_in_polygon(p2, poly):
					return {"active": false}
			elif s.get("center") is Vector2 and float(s.get("radius", 0.0)) > 0.0:
				if (s.center as Vector2).distance_to(p2) > float(s.radius):
					return {"active": false}
		return out
	return {"active": false} if ppos is Vector3 else _capture_cache

## Match objective strings are written for chat, not a HUD: strip tips, "(0.0 / 14 s)" and "(1/3)" tails, how-to suffixes.
static func _clean_obj_text(t: String) -> String:
	if _clean_memo.has(t):
		return _clean_memo[t]
	var raw := t
	var i := t.find("Tip:")
	if i >= 0:
		t = t.substr(0, i)
	i = t.find(" - ")
	if i > 0:
		t = t.substr(0, i)
	t = t.strip_edges()
	if _obj_re == null:
		_obj_re = RegEx.create_from_string("(\\s*\\([^()]*\\)|\\s*[—–-]\\s*\\d+(\\.\\d+)?\\s*%)\\s*$")
	for _k in 4:
		var nt := _obj_re.sub(t, "").strip_edges()
		if nt == t:
			break
		t = nt
	t = t.trim_suffix(":").strip_edges()
	if _clean_memo.size() > 128:
		_clean_memo.clear()   # objective strings with live counters ("(3.2 / 14 s)") would otherwise grow it forever
	_clean_memo[raw] = t
	return t

func _current_sector_info() -> Dictionary:
	var mp = state.get("map", {})
	if not (mp is Dictionary):
		return {}
	var secs: Array = mp.get("sectors", [])
	for k in secs.size():
		var s = secs[k]
		if s is Dictionary and bool(s.get("is_current", false)):
			return {"name": String(s.get("name", "")), "index": k + 1, "count": secs.size()}
	return {}

func _bus_has(sig: String) -> bool:
	var eb := _bus()
	return eb != null and eb.has_signal(sig)

func _find_rig(p: Node) -> Node:
	if p.has_method("get_weapon_rig"):
		var r = p.call("get_weapon_rig")
		if r is Node:
			return r
	var rig: Node = p.get_node_or_null("WeaponRig")
	if rig == null:
		rig = p.find_child("WeaponRig", true, false)
	return rig

func _key_for(action: String, fallback: String) -> String:
	var ck := action + "|" + fallback
	if _key_cache.has(ck):
		return _key_cache[ck]
	var txt := _key_for_uncached(action, fallback)
	_key_cache[ck] = txt
	return txt

func _key_for_uncached(action: String, fallback: String) -> String:
	var st := _settings_node()
	if st != null and st.has_method("get_action_key_text") and InputMap.has_action(action):
		var txt := String(st.call("get_action_key_text", StringName(action))).strip_edges()
		if txt != "":
			return txt.to_upper()
	if InputMap.has_action(action):
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey:
				var kc: int = (ev as InputEventKey).physical_keycode
				if kc == 0:
					kc = (ev as InputEventKey).keycode
				if kc != 0:
					return OS.get_keycode_string(kc).to_upper()
			elif ev is InputEventMouseButton:
				return "M%d" % (ev as InputEventMouseButton).button_index
	return fallback

func _gadget_icon(id: String) -> String:
	var low := id.to_lower()
	for k in GADGET_ICONS:
		if low.contains(k):
			return GADGET_ICONS[k]
	return "grenade"

func _poll_weapon(p: Node) -> void:
	var rig := _rig(p)
	if rig != null and rig.has_method("get_ammo_state"):
		var a = rig.call("get_ammo_state")
		if a is Dictionary and not a.is_empty():
			var info: Dictionary = state.get("weapon", {}).duplicate()
			var wid := String(a.get("weapon_id", info.get("id", "")))
			info.id = StringName(wid)
			info.name = String(a.get("name", wid.replace("_", " "))).to_upper()
			info.tier = int(a.get("tier", info.get("tier", 0)))
			info.slot = StringName(a.get("slot", &"primary"))
			info.mag = int(a.get("mag", info.get("mag", 0)))
			info.reserve = int(a.get("reserve", info.get("reserve", 0)))
			info.mag_size = maxi(1, int(a.get("mag_size", maxi(int(info.get("mag_size", 30)), info.mag))))
			info.reloading = bool(a.get("is_reloading", false))
			var rr := float(a.get("reload_remaining", 0.0))
			if info.reloading:
				_reload_total = maxf(_reload_total, rr)
				info.reload_progress = clampf(1.0 - rr / maxf(_reload_total, 0.01), 0.0, 1.0)
			else:
				_reload_total = 0.0
				info.reload_progress = 0.0
			if float(a.get("energy_max", 0.0)) > 0.0:
				info.energy = float(a.get("energy", 0.0))
				info.energy_max = float(a.get("energy_max", 1.0))
			if int(a.get("charges_max", 0)) > 0:
				info.charges = int(a.get("charges", 0))
				info.charges_max = int(a.get("charges_max", 0))
			if a.has("fire_mode"):
				info.fire_mode = String(a.fire_mode).to_upper()
			if a.has("grenade_count"):
				info.grenades = int(a.grenade_count)
			_weapon_cache.slot = info.slot
			state.weapon = info
			if rig.has_method("get_charge_progress"):
				state.charge = float(rig.call("get_charge_progress"))
			_poll_loadout(rig, info.slot)
			return
	if rig != null and rig.has_method("get_hud_weapon_info"):
		state.weapon = rig.call("get_hud_weapon_info")
	else:
		var wid: StringName = _weapon_cache.id
		if wid == &"":
			wid = StringName(HS.g(p, "weapon_id", &""))
		var info: Dictionary = state.get("weapon", {}).duplicate()
		info.id = wid
		info.name = String(wid).replace("_", " ").to_upper() if wid != &"" else "SIDEARM"
		info.tier = int(info.get("tier", 0))
		if _ammo_cache.mag >= 0:
			info.mag = _ammo_cache.mag
			info.reserve = _ammo_cache.reserve
		info.mag_size = maxi(int(info.get("mag_size", 30)), int(info.get("mag", 0)))
		state.weapon = info
	if rig != null and rig.has_method("get_loadout_view"):
		_poll_loadout(rig, _weapon_cache.slot)
	elif rig != null and rig.has_method("get_hud_slots"):
		state.slots = rig.call("get_hud_slots")
	else:
		var lo = HS.g(p, "loadout", {})
		if lo is Dictionary and not lo.is_empty():
			var slots := []
			var keys := {"primary": "1", "secondary": "2", "heavy": "3", "melee": "4"}
			for sname in ["primary", "secondary", "heavy", "melee"]:
				var e = lo.get(sname, {})
				if e is Dictionary and not e.is_empty():
					slots.append({"slot": sname, "id": e.get("id", &""), "name": String(e.get("id", "")).replace("_", " ").to_upper(),
						"tier": int(e.get("tier", 0)), "active": StringName(sname) == _weapon_cache.slot, "key": keys[sname]})
			state.slots = slots

func _poll_loadout(rig: Node, active_slot) -> void:
	if not rig.has_method("get_loadout_view"):
		return
	var lv = rig.call("get_loadout_view")
	if not (lv is Array):
		return
	var slots := []
	var abil := []
	var keys := {"primary": ["weapon_1", "1"], "secondary": ["weapon_2", "2"], "heavy": ["weapon_3", "3"], "melee": ["melee", "V"],
		"gadget1": ["gadget_1", "G"], "gadget2": ["gadget_2", "Q"]}
	for e in lv:
		if not (e is Dictionary):
			continue
		var sname := String(e.get("slot", ""))
		var id := String(e.get("id", ""))
		if id == "":
			continue
		var kk: Array = keys.get(sname, ["", ""])
		if sname.begins_with("gadget"):
			var frac := clampf(float(e.get("cooldown_frac", 0.0)), 0.0, 1.0)
			var cd_s := float(e.get("cooldown", -1.0))
			var ab := {"id": id, "name": String(e.get("name", id)).to_upper(), "key": _key_for(kk[0], kk[1]),
				"charges": int(e.get("charges", 1)), "max_charges": int(e.get("charges_max", e.get("max_charges", maxi(1, int(e.get("charges", 1)))))),
				"icon": _gadget_icon(id), "tier": int(e.get("tier", 0))}
			if cd_s >= 0.0 and frac > 0.0:
				ab.cooldown = cd_s
				ab.cooldown_max = cd_s / frac
			else:
				ab.cooldown = frac
				ab.cooldown_max = 1.0
				ab.hide_seconds = true
			abil.append(ab)
		else:
			slots.append({"slot": sname, "id": StringName(id), "name": String(e.get("name", id.replace("_", " "))).to_upper(),
				"tier": int(e.get("tier", 0)), "active": StringName(sname) == StringName(active_slot), "key": _key_for(kk[0], kk[1])})
	state.slots = slots
	if not abil.is_empty():
		state.abilities = abil

func _poll_abilities(p: Node) -> void:
	if not (state.get("abilities", []) as Array).is_empty():
		var rig := _rig(p)
		if rig != null and rig.has_method("get_loadout_view"):
			return
	for src in [p, p.get_node_or_null("WeaponRig"), p.get_node_or_null("CyberDeckAbility")]:
		if src != null and src.has_method("get_hud_abilities"):
			state.abilities = src.call("get_hud_abilities")
			return

func _peer_name(pid: int) -> String:
	var net := get_node_or_null("/root/Net")
	if net != null:
		var pl = net.get("players")
		if pl is Dictionary and pl.has(pid):
			return String(pl[pid].get("name", "P%d" % pid))
	return "YOU" if pid == _local_peer else "P%d" % pid

func _peer_color(pid: int) -> int:
	var net := get_node_or_null("/root/Net")
	if net != null:
		var pl = net.get("players")
		if pl is Dictionary and pl.has(pid):
			return int(pl[pid].get("color", 0))
	return 0

func _peer_ping(pid: int) -> int:
	var net := get_node_or_null("/root/Net")
	if net != null and net.has_method("get_ping_ms"):
		return int(net.call("get_ping_ms", pid))
	return -1

func _poll_squad(local: Node) -> Array:
	var out := []
	for n in _players:
		if n == local or not is_instance_valid(n) or not (n is Node) or not (n as Node).is_inside_tree():
			continue
		var pid := int(HS.g(n, "peer_id", str(n.name).to_int()))
		var rp := float(HS.g(n, "revive_progress", 0.0))
		out.append({
			"peer_id": pid, "name": _peer_display(n), "color": int(HS.g(n, "color_index", _peer_color(pid))),
			"hp": float(HS.g(n, "hp", 100.0)), "max_hp": float(HS.g(n, "max_hp", 100.0)),
			"shield": float(HS.g(n, "shield", 0.0)), "max_shield": float(HS.g(n, "max_shield", 100.0)),
			"shield_tier": int(HS.g(n, "shield_tier", 2)), "life": int(HS.g(n, "life_state", 0)),
			"bleed_left": float(HS.g(n, "bleed_left", 0.0)), "bleed_max": float(HS.g(n, "bleed_max", 35.0)),
			"revive_progress": rp if rp <= 1.0 else clampf(rp / 4.0, 0.0, 1.0),
			"ping_ms": _peer_ping(pid), "pos": (n as Node3D).global_position if n is Node3D else Vector3.ZERO,
			"yaw": float(HS.g(n, "net_yaw", (n as Node3D).global_rotation.y if n is Node3D else 0.0)),
		})
	out.sort_custom(func(a, b): return a.peer_id < b.peer_id)
	return out

func _spectate_target(p: Node) -> Dictionary:
	if p != null and p.has_method("get_spectate_target_name"):
		var nm := String(p.call("get_spectate_target_name")).strip_edges()
		if nm.to_lower().begins_with("spectating"):
			nm = nm.substr(10).strip_edges()
		if nm != "":
			for m in state.get("squad", []):
				if String(m.name).to_upper() == nm.to_upper():
					return m
			return {"name": nm, "color": 0}
	var tp = HS.g(p, "spectate_peer", null)
	for m in state.get("squad", []):
		if tp != null and int(m.peer_id) == int(tp):
			return m
	for m in state.get("squad", []):
		if int(m.life) == 0:
			return m
	return {}

func _poll_map() -> Dictionary:
	var m := get_node_or_null("/root/Match")
	if m != null and m.has_method("get_hud_map_data"):
		var d = m.call("get_hud_map_data")
		if d is Dictionary:
			return d
	var out := {"sectors": _map_cache.sectors.values(), "rest_stops": _map_cache.rest_stops.values(), "objectives": [], "pings": []}
	if m != null:
		if m.has_method("get_sector_map_data"):
			var sd = m.call("get_sector_map_data")
			if sd is Array and not sd.is_empty():
				var secs := []
				for s in sd:
					if s is Dictionary:
						var e: Dictionary = s.duplicate()
						e.state = StringName(e.get("state", &"locked"))
						if not e.has("radius") and e.get("polygon") is PackedVector2Array:
							var c: Vector2 = e.get("center", Vector2.ZERO)
							var r := 0.0
							for v in (e.polygon as PackedVector2Array):
								r = maxf(r, c.distance_to(v))
							e.radius = r
						secs.append(e)
				out.sectors = secs
		if m.has_method("get_markers"):
			var mk = m.call("get_markers")
			if mk is Array:
				var objs := []
				for k in mk:
					if k is Dictionary and k.get("pos") is Vector3:
						objs.append({"pos": k.pos, "label": String(k.get("label", "")), "kind": StringName(k.get("kind", &"objective"))})
				out.objectives = objs
	var rs := get_node_or_null("/root/RestStops")
	if rs != null and rs.has_method("get_hud_rest_stops"):
		var r2 = rs.call("get_hud_rest_stops")
		if r2 is Array:
			out.rest_stops = r2
	elif (out.rest_stops as Array).is_empty():
		var stops := []
		for n in _rest_nodes:
			if is_instance_valid(n) and n is Node3D and (n as Node3D).is_inside_tree():
				stops.append({"id": StringName(n.name), "name": String(HS.g(n, "display_name", n.name)),
					"pos": (n as Node3D).global_position, "state": StringName(HS.g(n, "state", &"open"))})
		out.rest_stops = stops
	return out

func _poll_objective() -> Dictionary:
	var m := get_node_or_null("/root/Match")
	if m != null and m.has_method("get_hud_objective"):
		var d = m.call("get_hud_objective")
		if d is Dictionary:
			return d
	if m != null and m.has_method("get_objective_text"):
		var raw := String(m.call("get_objective_text"))
		var st := String(m.call("get_state")) if m.has_method("get_state") else ""
		var ph := String(m.call("get_phase")) if m.has_method("get_phase") else ""
		if st != "":
			state.match_state = StringName(st)
		var o := {"title": _clean_obj_text(raw), "subtitle": st.to_upper(), "lines": []}
		var done_n := 0
		var total := 0
		var have_active_pos := false
		if m.has_method("get_objectives"):
			var lst = m.call("get_objectives")
			if lst is Array:
				for it in lst:
					if it is Dictionary:
						var dn := bool(it.get("done", false))
						var act := bool(it.get("active", false))
						total += 1
						if dn:
							done_n += 1
						o.lines.append({"text": _clean_obj_text(String(it.get("text", ""))), "done": dn, "progress": float(it.get("progress", 0.0)), "active": act})
						if not dn and it.get("pos") is Vector3 and (not o.has("pos") or (act and not have_active_pos)):
							o.pos = it.pos
							have_active_pos = act
		var cur := _current_sector_info()
		if ph == "breather":
			o.title = "Breather"
			o.subtitle = "NEXT CLASS SOON  ·  VOTE TO SKIP"
		elif st == "sector" and not cur.is_empty() and String(cur.name) != "":
			o.title = "Liberate %s" % String(cur.name)
			o.subtitle = "SECTOR %d/%d" % [int(cur.index), int(cur.count)]
			if total > 0:
				o.subtitle += "  ·  %d/%d DONE" % [done_n, total]
		if (o.lines as Array).is_empty() and m.has_method("get_objective_progress"):
			var gp := float(m.call("get_objective_progress"))
			if gp > 0.001 and ph != "breather":
				o.lines.append({"text": "Progress", "done": false, "progress": gp, "active": true})
		if m.has_method("get_breather_time_left"):
			var bt := float(m.call("get_breather_time_left"))
			if bt > 0.0:
				o.timer = bt
		if o.has("pos") and state.get("player_pos") is Vector3:
			o.distance = (state.player_pos as Vector3).distance_to(o.pos)
		if String(o.title) != "":
			return o
	return _objective_cache

# ------------------------------------------------------------------ public API
func _w(n: String) -> Control:
	return widgets.get(n, null)

## PUBLIC: show an interact prompt. Gameplay code owns it until hide_prompt() (or timeout).
## hold_progress in 0..1 draws a hold ring around the keycap; -1 = tap prompt.
func show_prompt(text: String, action: StringName = &"interact", hold_progress: float = -1.0, timeout: float = 0.0) -> void:
	_ext_prompt = true
	_auto_prompt = false
	_raw_show_prompt(text, action, hold_progress)
	_prompt_timeout = timeout

func hide_prompt() -> void:
	_ext_prompt = false
	_raw_hide_prompt()

func _raw_show_prompt(text: String, action: StringName, hold_progress: float) -> void:
	var w := _w("prompt")
	if w != null and w.has_method("show_prompt"):
		w.call("show_prompt", text, action, hold_progress)

func _raw_hide_prompt() -> void:
	var w := _w("prompt")
	if w != null and w.has_method("hide_prompt"):
		w.call("hide_prompt")

## Derives revive UI from synced Combat vars: who I'm reviving, who is reviving me,
## and an automatic "Hold E to revive NAME" prompt when a downed teammate is in range.
func _poll_revive_links(p: Node) -> void:
	var squad: Array = state.get("squad", [])
	var by_pid := {}
	for m in squad:
		by_pid[int(m.peer_id)] = m
	# who am I reviving?
	var rv_peer := int(HS.g(p, "reviving_peer", 0))
	if rv_peer <= 0 and p.has_method("is_reviving") and bool(p.call("is_reviving")):
		for m in squad:
			if int(m.life) == 1 and float(m.revive_progress) > 0.0:
				rv_peer = int(m.peer_id)
				break
	if rv_peer > 0 and by_pid.has(rv_peer):
		var tm: Dictionary = by_pid[rv_peer]
		state.revive_target = {"name": tm.name, "progress": float(tm.revive_progress), "color": tm.color}
	else:
		state.erase("revive_target")
	# who is reviving me?
	var reviver := ""
	for n in _players:
		if not is_instance_valid(n):
			continue
		if n != p and int(HS.g(n, "reviving_peer", 0)) == _local_peer and _local_peer > 0:
			reviver = _peer_display(n)
			break
	if reviver == "" and int(state.get("life", 0)) == 1 and float(state.get("revive_progress", 0.0)) > 0.0:
		var lr := int(HS.g(p, "last_reviver_peer", 0))
		if lr > 0 and by_pid.has(lr):
			reviver = String(by_pid[lr].name)
	if reviver != "":
		state.reviver_name = reviver
	else:
		state.erase("reviver_name")
	# automatic revive prompt (never stomps a gameplay-owned prompt; off once Combat drives prompts)
	if _ext_prompt or _legacy_prompt_seen:
		return
	var want := false
	if int(state.get("life", 0)) == 0 and p is Node3D:
		var me := (p as Node3D).global_position
		var best := 1e9
		var best_m = null
		for m in squad:
			if int(m.life) != 1:
				continue
			var d := me.distance_to(m.pos)
			if d <= 2.5 and d < best:
				best = d
				best_m = m
		if rv_peer > 0:
			best_m = null  # DownedOverlay draws the "REVIVING <NAME>" ring around the crosshair; no duplicate prompt ring
		if best_m != null:
			want = true
			var prog := float(best_m.revive_progress) if rv_peer == int(best_m.peer_id) else -1.0
			var label := ("Reviving %s" if prog > 0.0 else "Hold to revive %s") % String(best_m.name)
			_raw_show_prompt(label, &"interact", prog)
			_auto_prompt = true
	if not want and _auto_prompt:
		_auto_prompt = false
		_raw_hide_prompt()

## Match's ObjectiveInteractor exposes a local hold bar; draw it as a hold-ring prompt.
var _hold_shown := false
func _poll_hold_interactor() -> void:
	var oi: Node = _interactor_ref.get_ref() if _interactor_ref != null else null
	if oi == null or not oi.has_method("get_hold_info"):
		return
	var hi = oi.call("get_hold_info")
	if hi is Dictionary and bool(hi.get("visible", false)):
		_raw_show_prompt(String(hi.get("label", "Hold to interact")), &"interact", clampf(float(hi.get("progress", 0.0)), 0.0, 1.0))
		_hold_shown = true
	elif _hold_shown:
		_hold_shown = false
		if not _ext_prompt and not _auto_prompt:
			_raw_hide_prompt()

func _peer_display(n: Node) -> String:
	var pid := int(HS.g(n, "peer_id", str(n.name).to_int()))
	var dn := String(HS.g(n, "display_name", ""))
	return dn if dn != "" else _peer_name(pid)

func toast(text: String, kind: StringName = &"info") -> void:
	var w := _w("toasts")
	if w != null and w.has_method("push"):
		w.call("push", text, kind)

## PUBLIC (pause menu, group "hud"): hide/show the visuals with a <150 ms fade. Once faded out, the HUD and
## every widget stop processing entirely (zero CPU); showing it again forces a full refresh first.
var _hud_hidden := false
var _hide_tween: Tween
func set_hud_hidden(hidden: bool) -> void:
	_hud_hidden = hidden
	if root == null:
		return
	if _hide_tween != null and _hide_tween.is_valid():
		_hide_tween.kill()
	if not hidden:
		root.visible = true
		_set_widgets_processing(true)
		_cache_acc = CACHE_DT
		_poll_now()
	_hide_tween = create_tween()
	_hide_tween.tween_property(root, "modulate:a", 0.0 if hidden else 1.0, 0.12)
	if hidden:
		_hide_tween.tween_callback(func() -> void:
			if _hud_hidden:
				root.visible = false
				_set_widgets_processing(false))

func _set_widgets_processing(on: bool) -> void:
	for w in _all_widgets:
		w.set_process(on)

func is_hud_hidden() -> bool:
	return _hud_hidden

func announce(text: String, speaker: String = "", duration: float = 3.5) -> void:
	var w := _w("subtitles")
	if w != null and w.has_method("announce"):
		w.call("announce", text, speaker, duration)

func subtitle(speaker: String, text: String, duration: float = 3.0) -> void:
	if not bool(settings.get("subtitles", true)):
		return
	var w := _w("subtitles")
	if w != null and w.has_method("subtitle"):
		w.call("subtitle", speaker, text, duration)

func hit_marker(crit: bool = false, kill: bool = false) -> void:
	if not bool(settings.get("hit_markers", true)):
		return
	var w := _w("hit_marker")
	if w != null and w.has_method("show_hit"):
		w.call("show_hit", crit, kill)

func damage_number(world_pos: Vector3, amount: float, crit: bool = false, shield: bool = false) -> void:
	if not bool(settings.get("damage_numbers", true)):
		return
	var w := _w("damage_numbers")
	if w != null and w.has_method("spawn"):
		w.call("spawn", world_pos, amount, crit, shield)

func damage_from(world_pos: Vector3, amount: float) -> void:
	var w := _w("damage_arcs")
	if w != null and w.has_method("add_hit"):
		w.call("add_hit", world_pos, amount)
	var v := _w("vignette")
	if v != null and v.has_method("flash"):
		v.call("flash", amount)

func bucks_gain(amount: int, reason: String = "") -> void:
	var w := _w("bucks")
	if w != null and w.has_method("gain"):
		w.call("gain", amount, reason)

func kill_feed_push(entry: Dictionary) -> void:
	var w := _w("kill_feed")
	if w != null and w.has_method("push"):
		w.call("push", entry)

# ------------------------------------------------------------------ bus handlers
func _on_damage_dealt(peer_id: int, _target: Node, amount: float, crit: bool, pos: Vector3) -> void:
	if not _is_local(peer_id):
		return
	var shield_hit := false
	if _target != null and is_instance_valid(_target):
		# shield is read post-damage, so remember the pre-hit value per target (last shield hit still counts)
		var iid := _target.get_instance_id()
		var sh := float(HS.g(_target, "shield", 0.0))
		shield_hit = sh > 0.0 or float(_shield_seen.get(iid, 0.0)) > 0.0
		_shield_seen[iid] = sh
		if _shield_seen.size() > 256:
			_shield_seen.clear()
	hit_marker(crit, false)
	damage_number(pos, amount, crit, shield_hit)

func _on_player_hurt(peer_id: int, amount: float, from_pos: Vector3) -> void:
	if _is_local(peer_id):
		damage_from(from_pos, amount)

func _on_legacy_player_damaged(amount: float, world_source: Vector3, _is_emp: bool) -> void:
	damage_from(world_source, amount)

func _on_currency_changed(peer_id: int, amount: int) -> void:
	if not _is_local(peer_id):
		return
	if _last_bucks >= 0 and amount > _last_bucks:
		bucks_gain(amount - _last_bucks)
	_last_bucks = amount
	state.bucks = amount

func _on_enemy_killed(_t: StringName, killer_peer: int, _pos: Vector3, _bounty: int, weakpoint: bool) -> void:
	if _is_local(killer_peer):
		hit_marker(weakpoint, true)

func _on_player_downed(peer_id: int) -> void:
	var n := _peer_name(peer_id)
	if _is_local(peer_id):
		return
	kill_feed_push({"killer": "", "weapon": "DOWNED", "victim": n, "victim_color": _peer_color(peer_id), "event": "downed"})
	toast("%s is down. Revive them!" % n, &"bad")

func _on_player_revived(peer_id: int, by_peer: int) -> void:
	kill_feed_push({"killer": _peer_name(by_peer), "killer_color": _peer_color(by_peer), "weapon": "REVIVED", "victim": _peer_name(peer_id), "victim_color": _peer_color(peer_id), "event": "revive"})

func _on_player_died(peer_id: int) -> void:
	kill_feed_push({"killer": "", "weapon": "DROPPED THE CLASS", "victim": _peer_name(peer_id), "victim_color": _peer_color(peer_id), "event": "dead"})

func _on_player_respawned(peer_id: int) -> void:
	if not _is_local(peer_id):
		toast("%s is back in class" % _peer_name(peer_id), &"good")

func _on_squad_wiped() -> void:
	announce("SQUAD WIPED — RETAKING FROM LAST REST STOP", "", 4.0)

func _on_weapon_changed(peer_id: int, slot: StringName, weapon_id: StringName) -> void:
	if _is_local(peer_id):
		_weapon_cache = {"id": weapon_id, "slot": slot}

func _on_ammo_changed(peer_id: int, mag: int, reserve: int) -> void:
	if _is_local(peer_id):
		_ammo_cache = {"mag": mag, "reserve": reserve}

func _on_legacy_weapon_fired(weapon_id: StringName, _muzzle: Vector3, mag: int, reserve: int) -> void:
	if _bus_has("ammo_changed"):
		return
	_weapon_cache.id = weapon_id
	_ammo_cache = {"mag": mag, "reserve": reserve}

func _on_legacy_weapon_switched(weapon_id: StringName, mag: int, reserve: int) -> void:
	if _bus_has("weapon_changed"):
		return
	_weapon_cache.id = weapon_id
	_ammo_cache = {"mag": mag, "reserve": reserve}

func _on_objective_changed(text: String, progress: float) -> void:
	_objective_cache = {"title": text, "lines": [], "progress": progress}
	_poll_now()

func _on_sector_state_changed(sector_id: StringName, st: StringName, progress: float) -> void:
	var e: Dictionary = _map_cache.sectors.get(sector_id, {"id": sector_id, "name": String(sector_id).capitalize()})
	var prev := StringName(e.get("state", &""))
	e.state = st
	e.progress = progress
	_map_cache.sectors[sector_id] = e
	_poll_now()
	if st == &"contested":
		_capture_cache = {"active": true, "id": sector_id, "name": e.name, "progress": progress, "state": st, "contested": true}
	elif st == &"liberated":
		_capture_cache = {"active": false}
		if prev != &"liberated":
			announce("%s LIBERATED" % String(e.name).to_upper(), "", 3.5)
	else:
		_capture_cache = {"active": false}

func _on_rest_stop_state_changed(stop_id: StringName, st: StringName) -> void:
	var e: Dictionary = _map_cache.rest_stops.get(stop_id, {"id": stop_id, "name": String(stop_id).capitalize()})
	e.state = st
	_map_cache.rest_stops[stop_id] = e
	if st == &"open":
		toast("%s is open: eat, heal, shop" % String(e.name), &"good")

func _on_boss_spawned(boss_id: StringName, display_name: String) -> void:
	_boss_cache = {"active": true, "id": boss_id, "name": display_name, "hp": 1.0, "max_hp": 1.0, "shield": 0.0, "max_shield": 0.0, "phase": 1, "phases": 3}

func _on_boss_health_changed(boss_name: String, hp: float, max_hp: float, shield: float, max_shield: float, phase: int) -> void:
	var b: Dictionary = _boss_cache.duplicate()
	b.active = hp > 0.0
	b.name = boss_name if boss_name != "" else b.get("name", "BOSS")
	b.hp = hp; b.max_hp = max_hp; b.shield = shield; b.max_shield = max_shield; b.phase = phase
	b.phases = maxi(int(b.get("phases", 3)), phase)
	_boss_cache = b

func _on_boss_defeated(_boss_id: StringName) -> void:
	_boss_cache = {"active": false}

func _on_announcer_line(_line_id: StringName, text: String) -> void:
	if text != "":
		subtitle("ANNOUNCER", text, 3.5)

func _on_bark(speaker: StringName, _line_id: StringName, text: String, _pos: Vector3) -> void:
	if text != "":
		subtitle(String(speaker).to_upper(), text, 3.0)

func _on_legacy_prompt(vis: bool, key_hint: String, label: String) -> void:
	# Combat/Match drive "Hold E to revive NAME" / "Hold E to hack" through this signal; once we've
	# seen it, the HUD's own auto revive prompt stands down for good (no double-prompting).
	_legacy_prompt_seen = true
	if _auto_prompt:
		_auto_prompt = false
	if vis:
		_ext_prompt = true
		var w := _w("prompt")
		if w != null and w.has_method("show_prompt_key"):
			w.call("show_prompt_key", label, key_hint)
		else:
			show_prompt(label, &"interact")
	else:
		hide_prompt()

func _on_match_state_changed(st: StringName) -> void:
	state.match_state = st
	_poll_now()
