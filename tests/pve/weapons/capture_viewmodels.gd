extends SceneTree
## Vulkan capture harness for weapon viewmodels (contract §8/§9). Mimics the in-game first-person framing:
## world camera fov 82 (layers 1-19) + viewmodel SubViewport overlay camera fov 68 (layer 20 only,
## transparent bg, own lighting rig: moon key + street rim) exactly like FirstPersonCamera3D.gd.
## The model sits at pose().rest (hip) / pose().ads (ADS, cameras get ads_fov like the real rig).
##
## RUN ONLY WHILE HOLDING .tools\capture.lock (Vulkan, not headless):
##   .tools\godot\Godot_v4.6.3-stable_win64_console.exe --audio-driver Dummy --path . --resolution 1600x900 \
##       -s res://tests/pve/weapons/capture_viewmodels.gd -- --ids=zucrow_carbine,slide_rule_sidearm --tiers=0,4 \
##       --out=build/captures/weapons/H1/ --ads --turntable
## Args (after --):
##   --ids=a,b,c      weapon ids (default: all 16)          --tiers=0,4   tiers (default 0)
##   --out=dir/       output dir relative to project root   --ads         also capture the ADS pose
##   --turntable      also capture a 3/4 view + pure side profile (silhouette review, model centred)
##   --fire           capture an extra "fire" frame (fire_t=0.08, firing=true, charge=1) to check flares/kick
##   --state=k:v,...  extra anim state for every frame, e.g. --state=energy:0.3,heat:0.8
##   --no-backdrop    plain grey background
## Output: <out>/<id>_t<tier>_<view>.png   views: hip, ads, fire, q34, side

const VMFactory := preload("res://entities/weapons/viewmodels/ViewmodelFactory.gd")
const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const WORLD_FOV: float = 82.0
const VM_FOV: float = 68.0
const VM_LAYER: int = 1 << 19

var _ids: Array[StringName] = []
var _tiers: Array[int] = [0]
var _out: String = "build/captures/weapons/H1/"
var _ads: bool = false
var _turntable: bool = false
var _fire: bool = false
var _backdrop: bool = true
var _extra_state: Dictionary = {}
var _skin: StringName = &""

var _world_cam: Camera3D
var _vm_cam: Camera3D
var _vm_anchor: Node3D
var _scene: Node3D
var _saved: int = 0
var _failed: int = 0


func _initialize() -> void:
	_parse_args()
	_build_scene()
	_run.call_deferred()


func _parse_args() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ids="):
			for s: String in a.substr(6).split(",", false):
				_ids.append(StringName(s.strip_edges()))
		elif a.begins_with("--tiers="):
			_tiers.clear()
			for s2: String in a.substr(8).split(",", false):
				_tiers.append(int(s2))
		elif a.begins_with("--out="):
			_out = a.substr(6)
		elif a == "--ads":
			_ads = true
		elif a == "--turntable":
			_turntable = true
		elif a == "--fire":
			_fire = true
		elif a.begins_with("--skin="):
			_skin = StringName(a.substr(7).strip_edges())
		elif a == "--no-backdrop":
			_backdrop = false
		elif a.begins_with("--state="):
			for kv: String in a.substr(8).split(",", false):
				var p: PackedStringArray = kv.split(":")
				if p.size() == 2:
					_extra_state[p[0]] = float(p[1])
	if _ids.is_empty():
		_ids = VMFactory.all_ids()
	if not _out.ends_with("/"):
		_out += "/"


# --- Scene -----------------------------------------------------------------------
func _build_scene() -> void:
	_scene = Node3D.new()
	_scene.name = "CaptureScene"
	root.add_child(_scene)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.20, 0.42)
	sky_mat.sky_horizon_color = Color(0.92, 0.62, 0.42)
	sky_mat.sky_curve = 0.18
	sky_mat.sky_energy_multiplier = 1.15
	sky_mat.ground_bottom_color = Color(0.10, 0.10, 0.12)
	sky_mat.ground_horizon_color = Color(0.50, 0.40, 0.36)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	if _backdrop:
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.75
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.fog_enabled = true
		env.fog_light_color = Color(0.50, 0.46, 0.52)
		env.fog_density = 0.0025
		env.fog_sky_affect = 0.15
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.34, 0.35, 0.37)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.5, 0.5, 0.52)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	_scene.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "DuskSun"
	sun.light_color = Color(1.0, 0.80, 0.66)
	sun.light_energy = 1.0
	sun.rotation_degrees = Vector3(-24.0, -140.0, 0.0)
	sun.shadow_enabled = true
	_scene.add_child(sun)

	if _backdrop:
		_build_campus()

	_world_cam = Camera3D.new()
	_world_cam.name = "WorldCam"
	_world_cam.fov = WORLD_FOV
	_world_cam.near = 0.05
	_world_cam.cull_mask = 0x7FFFF
	_world_cam.position = Vector3(0, 1.62, 0)
	_world_cam.current = true
	_scene.add_child(_world_cam)

	_vm_anchor = Node3D.new()
	_vm_anchor.name = "ViewmodelAnchor"
	_world_cam.add_child(_vm_anchor)
	_add_vm_lighting(_vm_anchor)

	# Viewmodel overlay pipeline (same as Player.tscn / FirstPersonCamera3D._configure_viewmodel_pipeline).
	var layer := CanvasLayer.new()
	layer.name = "ViewmodelCanvasLayer"
	root.add_child(layer)
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cont.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cont)
	var svp := SubViewport.new()
	svp.transparent_bg = true
	svp.own_world_3d = false
	svp.msaa_3d = Viewport.MSAA_4X
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	cont.add_child(svp)
	_vm_cam = Camera3D.new()
	_vm_cam.name = "ViewmodelCamera3D"
	_vm_cam.cull_mask = VM_LAYER
	_vm_cam.near = 0.02
	_vm_cam.far = 10.0
	_vm_cam.fov = VM_FOV
	var vm_env := Environment.new()
	vm_env.background_mode = Environment.BG_CLEAR_COLOR
	vm_env.sky = sky
	vm_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	vm_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	vm_env.ambient_light_sky_contribution = 0.72
	vm_env.ambient_light_energy = 0.90
	vm_env.ambient_light_color = Color(0.24, 0.29, 0.38, 1.0)
	vm_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	vm_env.tonemap_exposure = 1.02
	vm_env.tonemap_white = 8.0
	_vm_cam.environment = vm_env
	_vm_cam.current = true
	svp.add_child(_vm_cam)


func _add_vm_lighting(parent: Node3D) -> void:
	var moon := OmniLight3D.new()
	moon.name = "ViewmodelMoonKey"
	moon.position = Vector3(-0.38, 0.42, 0.12)
	moon.light_color = Color(0.76, 0.84, 0.96)
	moon.light_energy = 1.15
	moon.light_specular = 0.85
	moon.omni_range = 2.8
	moon.light_cull_mask = VM_LAYER
	parent.add_child(moon)
	var rim := OmniLight3D.new()
	rim.name = "ViewmodelStreetRim"
	rim.position = Vector3(0.52, -0.14, -0.78)
	rim.light_color = Color(1.0, 0.78, 0.5)
	rim.light_energy = 0.62
	rim.light_specular = 0.75
	rim.omni_range = 2.6
	rim.light_cull_mask = VM_LAYER
	parent.add_child(rim)


func _build_campus() -> void:
	var ground := Kit.box(_scene, "Ground", Vector3(200, 0.2, 200), Vector3(0, -0.1, 0), Kit.mat(Color(0.20, 0.21, 0.20), 0.0, 0.9))
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Kit.box(_scene, "Walk", Vector3(4.0, 0.02, 120), Vector3(0, 0.01, -40), Kit.mat(Kit.COL_LIMESTONE.darkened(0.35), 0.0, 0.8))
	var brick: StandardMaterial3D = Kit.mat(Color(0.48, 0.22, 0.16), 0.0, 0.85)
	var lime: StandardMaterial3D = Kit.mat(Kit.COL_LIMESTONE.darkened(0.15), 0.0, 0.8)
	var win: StandardMaterial3D = Kit.emissive(Color(1.0, 0.82, 0.55), 1.6)
	var specs: Array = [
		[Vector3(-14, 6, -30), Vector3(14, 12, 10)], [Vector3(15, 7.5, -36), Vector3(16, 15, 12)],
		[Vector3(-2, 9, -62), Vector3(26, 18, 12)], [Vector3(-30, 5, -14), Vector3(10, 10, 18)],
		[Vector3(30, 5, -12), Vector3(10, 10, 16)],
	]
	for i: int in specs.size():
		var c: Vector3 = specs[i][0]
		var sz: Vector3 = specs[i][1]
		Kit.box(_scene, "Bldg%d" % i, sz, c, brick)
		Kit.box(_scene, "Cornice%d" % i, Vector3(sz.x + 0.6, 0.6, sz.z + 0.6), c + Vector3(0, sz.y * 0.5, 0), lime)
		var face_z: float = c.z + sz.z * 0.5 + 0.03
		var rows: int = int(sz.y / 3.0)
		var cols: int = int(sz.x / 2.5)
		for r: int in rows:
			for k: int in cols:
				if (r * 7 + k * 3 + i) % 3 == 0:
					continue
				Kit.box(_scene, "W", Vector3(1.0, 1.3, 0.05), Vector3(c.x - sz.x * 0.5 + 1.25 + k * 2.5, c.y - sz.y * 0.5 + 1.8 + r * 3.0, face_z), win)
	for j: int in 6:
		var z: float = -6.0 - j * 9.0
		for sx: float in [-3.2, 3.2]:
			Kit.cyl(_scene, "Pole", 0.06, 4.0, Vector3(sx, 2.0, z), Kit.mat(Kit.COL_BOILER_BLACK, 0.6, 0.4), "y", 8)
			Kit.sphere(_scene, "Lamp", 0.18, Vector3(sx, 4.05, z), Kit.emissive(Color(1.0, 0.8, 0.5), 3.0))
			if j < 3:
				var ol := OmniLight3D.new()
				ol.position = Vector3(sx, 3.8, z)
				ol.light_color = Color(1.0, 0.75, 0.45)
				ol.light_energy = 1.4
				ol.omni_range = 9.0
				ol.light_cull_mask = 0x7FFFF
				_scene.add_child(ol)


# --- Capture loop ------------------------------------------------------------------
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + _out))
	for _i: int in 4:
		await process_frame
	for id: StringName in _ids:
		for tier: int in _tiers:
			await _capture_weapon(id, tier)
	print("CAPTURE DONE: saved=%d failed=%d out=%s" % [_saved, _failed, _out])
	quit(0 if _failed == 0 else 1)


func _state(fire: bool) -> Dictionary:
	var s: Dictionary = {"fire_t": 1.0, "reload_t": -1.0, "charge": 0.0, "heat": 0.0, "energy": 1.0, "equip_t": 1.0, "firing": false, "ads": 0.0}
	if fire:
		s["fire_t"] = 0.08
		s["firing"] = true
		s["charge"] = 1.0
		s["heat"] = 0.6
	for k: Variant in _extra_state:
		s[k] = _extra_state[k]
	return s


func _capture_weapon(id: StringName, tier: int) -> void:
	var model: Node3D = VMFactory.build_viewmodel(id, tier, _skin)
	var skin_tag: String = ("_" + String(_skin)) if String(model.get_meta("skin_id", "")) != "" else ""
	var p: Dictionary = VMFactory.pose(id)
	_vm_anchor.add_child(model)
	var views: Array[String] = ["hip"]
	if _ads:
		views.append("ads")
	if _fire:
		views.append("fire")
	if _turntable:
		views.append("q34")
		views.append("side")
	for view: String in views:
		var ads: float = 1.0 if view == "ads" else 0.0
		var fov_delta: float = float(p.get("ads_fov", 0.0)) * ads
		_world_cam.fov = WORLD_FOV + fov_delta
		_vm_cam.fov = clampf(VM_FOV + fov_delta * 0.25, 56.0, 78.0)
		model.rotation_degrees = Vector3.ZERO
		if view == "q34" or view == "side":
			_vm_cam.fov = VM_FOV
			_world_cam.fov = WORLD_FOV
			var aabb: AABB = VMFactory.model_aabb(model)
			var yaw: float = -90.0 if view == "side" else -125.0
			model.rotation_degrees = Vector3(0.0, yaw, 0.0)
			var c: Vector3 = model.basis * aabb.get_center()
			var extent: float = maxf(aabb.size.length(), 0.15)
			var dist: float = extent * 0.5 / tan(deg_to_rad(VM_FOV * 0.5)) * 1.25
			model.position = Vector3(0.0, 0.0, -dist) - c
		else:
			var rest: Vector3 = p.get("rest", Vector3(0.22, -0.2, -0.44))
			var adsp: Vector3 = p.get("ads", rest)
			model.position = rest.lerp(adsp, ads)
		var s: Dictionary = _state(view == "fire")
		s["ads"] = ads
		for _f: int in 6:
			VMFactory.animate(id, model, s, 1.0 / 60.0)
			_vm_cam.global_transform = _world_cam.global_transform
			await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var path: String = "res://%s%s%s_t%d_%s.png" % [_out, String(id), skin_tag, tier, view]
		if img == null or img.is_empty():
			push_error("capture failed: %s" % path)
			_failed += 1
			continue
		var err: int = img.save_png(ProjectSettings.globalize_path(path))
		if err == OK:
			_saved += 1
			print("saved ", path, " custom=", VMFactory.has_custom(id))
		else:
			_failed += 1
			push_error("save failed %s err=%d" % [path, err])
	model.queue_free()
	await process_frame
