extends Node

# Permanent Tier-5 White-Box Adversarial Test Suite for Protocol: Boilermaker (M6 Phase 2).
# Covers all 44 adversarial tests (T5_01..T5_44) spanning C1-C7, all 37 fixed bugs (B01-B37),
# all 6 post-E2E waves (M_WITT_NPC, M_GUI_AAA, M_AAA_FINISH, M_DENSITY, M_CONTENT_NPCS, M_AAA_REMASTER),
# and core robustness/teardown/signal-leak/orphan-node invariants.
#
# Strict typing & dynamic loading: zero compile-time preload() coupling to external scripts,
# zero Variant := inference, isolated per-test sandboxes, and full SaveManager slot hygiene.

var _tests: Array[Dictionary] = []
var _current_errors: Array[String] = []
var _sandbox: Node3D = null


func run_suite() -> Dictionary:
	var suite_start_ms: int = Time.get_ticks_msec()
	_tests.clear()
	_register_all_tests()

	var results: Array[Dictionary] = []
	var total: int = 0
	var passed: int = 0
	var failed: int = 0

	var orig_preset: int = _capture_graphics_preset()

	for entry: Dictionary in _tests:
		var t_id: String = str(entry.get("id", "T5_UNKNOWN"))
		var t_title: String = str(entry.get("title", ""))
		var t_fn: Callable = entry.get("fn", Callable()) as Callable

		_current_errors = []
		var t_start_ms: int = Time.get_ticks_msec()

		_reset_autoload_state(orig_preset)
		await _step_frames(1)

		var eb_before: int = _count_event_bus_connections()
		var orphans_before: int = _get_orphan_count()

		if t_fn.is_valid():
			@warning_ignore("redundant_await")
			await t_fn.call()
		else:
			_fail("Invalid callable for test %s" % t_id)

		await _teardown_sandbox()
		_reset_autoload_state(orig_preset)
		await _step_frames(2)

		var eb_after: int = _count_event_bus_connections()
		var orphans_after: int = _get_orphan_count()

		if eb_after != eb_before:
			_fail("EventBus connection leak in %s: before=%d after=%d" % [t_id, eb_before, eb_after])
		if orphans_after > orphans_before:
			_fail("Orphan node leak in %s: before=%d after=%d (delta=+%d)" % [
				t_id, orphans_before, orphans_after, orphans_after - orphans_before
			])

		var errs_copy: Array[String] = []
		errs_copy.assign(_current_errors)
		var ok: bool = errs_copy.is_empty()
		total += 1
		if ok:
			passed += 1
		else:
			failed += 1

		results.append({
			"id": t_id,
			"title": t_title,
			"passed": ok,
			"errors": errs_copy,
			"duration_ms": Time.get_ticks_msec() - t_start_ms,
		})

	return {
		"suite": "Tier5AdversarialSuite",
		"total": total,
		"passed": passed,
		"failed": failed,
		"duration_ms": Time.get_ticks_msec() - suite_start_ms,
		"results": results,
	}


func _register_all_tests() -> void:
	_add_test("T5_01", "export_presets.cfg & Runtime Media Completeness (C1/B01)", _t5_01_export_presets_and_media)
	_add_test("T5_02", "All 58 GLBs & AssetRegistry Traversal Hardening", _t5_02_glbs_and_asset_registry_traversal)
	_add_test("T5_03", "Static GPU/Resource Cache Teardown & Repopulation (C2/B02)", _t5_03_static_caches_teardown_and_repopulate)
	_add_test("T5_04", "Non-Finite Delta Sweep Across 5 Runtime Scripts (C3/B03)", _t5_04_non_finite_delta_sweep)
	_add_test("T5_05", "GraphicsPresetManager & GraphicsMenu Parity & Mutation Safety (C4/B04)", _t5_05_graphics_menu_and_presets)
	_add_test("T5_06", "PedestrianCrowdManager Boss-Evac Heat-0 & Tick-1 Recovery (C5/B05/B06)", _t5_06_crowd_boss_evac_and_heat_zero)
	_add_test("T5_07", "CampusInfillBuilder Shader Patching, Warning Guard & 4 Sectors (C6/B07)", _t5_07_campus_infill_shader_and_sectors)
	_add_test("T5_08", "ProfessorWittNPC Care Package, Cooldown, Quickhack & Look-At", _t5_08_professor_witt_npc_adversarial)
	_add_test("T5_09", "UIThemeFactory, Glass/Portrait Shaders, HUD & AdvisorPanel", _t5_09_gui_theme_hud_and_advisor_panel)
	_add_test("T5_10", "StoryAllyNPC 5 Profiles, 9-Phase Matrix, Unknown ID & Resync NaN", _t5_10_story_ally_npcs_matrix)
	_add_test("T5_11", "StoryAllyModal Live Cooldown Refresh, Re-Entry & Pause Parity (B11)", _t5_11_story_ally_modal_live_refresh)
	_add_test("T5_12", "BoilerKeyBreachMinigame Unloaded Guard, Tiers 1-3 & Bounds (B10)", _t5_12_boilerkey_breach_adversarial)
	_add_test("T5_13", "CircuitOverclockMinigame Unloaded Guard, Boards 1-3 KCL & Grit (B10)", _t5_13_circuit_overclock_adversarial)
	_add_test("T5_14", "BoilermakerTriviaMinigame Unloaded Guard, 5Q/8Q, Bounds & Persistence", _t5_14_boilermaker_trivia_adversarial)
	_add_test("T5_15", "TargetGalleryMinigame Lifecycle, Heat Suppression & 0-Orphan Disposal (B12)", _t5_15_target_gallery_zero_orphan)
	_add_test("T5_16", "StuntJumpManager 6 Ramps, Unknown-ID Rejection & Bounds (B08)", _t5_16_stunt_jump_validation)
	_add_test("T5_17", "MenusOverlay Activities Tab & GPS Waypoint Pin/Clear Sync", _t5_17_menus_overlay_activities_gps)
	_add_test("T5_18", "GameState & CampusDirector NaN-Sticky Recovery, Bounds & Curse (B09)", _t5_18_gamestate_and_director_nan_recovery)
	_add_test("T5_19", "SaveManager Corrupt JSON, Wrong Types, Invalid Slots & Legacy Compat", _t5_19_save_manager_corrupt_and_legacy)
	_add_test("T5_20", "MissionManager Strict Sequential Gating M01-M06 & Rapid Lifecycle", _t5_20_mission_manager_gating_lifecycle)
	_add_test("T5_21", "Combat & Boss (EnemyBase/PeteOmega/Player) Non-Finite Resilience", _t5_21_combat_boss_player_non_finite)
	_add_test("T5_22", "MainWorld & ProfessorWittAdvisor Teardown Signal/Orphan Parity (B13)", _t5_22_mainworld_and_witt_advisor_teardown)
	_add_test("T5_23", "Minigame Unloaded/Reset & Timeout Edge Guards (B14/B15)", _t5_23_minigame_unloaded_reset_timeout_edges)
	_add_test("T5_24", "CampusDirector NaN/INF Heat & TargetGallery Post-Expire Guard (B16/B17)", _t5_24_director_nan_heat_and_target_gallery_post_expire)
	_add_test("T5_25", "Non-Finite Boss HP Immunity Across Crowd/Audio/HUD & 2nd Boss (B18)", _t5_25_non_finite_boss_hp_immunity_and_second_encounter)
	_add_test("T5_26", "StoryAllyModal Freed-NPC Stale Callback & Builtin NaN-HP Resync (B19)", _t5_26_story_ally_modal_stale_callback_and_nan_resync)
	_add_test("T5_27", "CyberDeck NaN/Off-Tree Target & Player Seated Vehicle Guards (B20/B21)", _t5_27_cyberdeck_and_player_seated_vehicle_guards)
	_add_test("T5_28", "Tampered Save Canonical Stunt Allowlist (B22) & Whole-System Resilience", _t5_28_tampered_save_stunt_allowlist_and_resilience)
	_add_test("T5_29", "Detached & Off-Tree Vehicle Lifecycle & Re-Attach (B24)", _t5_29_detached_and_offtree_vehicle_lifecycle)
	_add_test("T5_30", "Overlapping Modal Pause Ownership Transfer Across HUD & Standalone (B25)", _t5_30_overlapping_modal_pause_ownership_transfer)
	_add_test("T5_31", "MinimapSubViewport Full-Map Teardown Inside HUD CanvasLayer (B26)", _t5_31_minimap_fullmap_teardown_inside_hud_canvaslayer)
	_add_test("T5_32", "Player CyberDeck & WeaponRig World VFX / Grenade Teardown Cleanup (B27)", _t5_32_player_combat_and_cyberdeck_vfx_teardown_cleanup)
	_add_test("T5_33", "BoilerKeyDoor Off-Tree & Seated-Vehicle Actor Rejection (B28)", _t5_33_boilerkey_door_offtree_actor_rejection)
	_add_test("T5_34", "FreeRoamActivities Busy-Parent Container Detach & Teardown (B29)", _t5_34_freeroam_container_detach_busy_parent_teardown)
	_add_test("T5_35", "Seated Player Teardown, MainWorld Exit, Post-Free Respawn & Off-Tree Vehicle Guards (B30)", _t5_35_seated_player_teardown_respawn_and_offtree_vehicle_guards)
	_add_test("T5_36", "Detached & Off-Tree WeaponRig & CyberDeckAbility Safety (B31)", _t5_36_detached_weapon_rig_and_cyberdeck_offtree_safety)
	_add_test("T5_37", "MinimapSubViewport Detach & Re-Attach Full-Map Recovery (B32)", _t5_37_minimap_detach_reattach_fullmap_recovery)
	_add_test("T5_38", "Tampered Save Canonical Weapon/Quickhack/Vehicle/Mission/Log/Ending Allowlists (B33)", _t5_38_tampered_save_canonical_id_allowlists)
	_add_test("T5_39", "M_AAA_REMASTER CC0 PBR (27 Maps), HDRIs, Export, BC7/BC6H, 10 Shaders, LOD/HDRI Switch & Credits", _t5_39_remaster_pbr_hdri_export_shaders_credits)
	_add_test("T5_40", "24 Solid-Masonry BoxOccluder3Ds Invariant, Enclosed Colliders, Zero Conflicts & Teardown Parity", _t5_40_landmark_box_occluders_invariant)
	_add_test("T5_41", "M_REMASTER_UI 6 OFL Fonts, 3D Witt Busts, 4096MB VRAM, Live Vulkan, 1080p/1440p HUD & B37 Re-Attach", _t5_41_editorial_ui_fonts_hud_and_reattach)
	_add_test("T5_42", "3 User Audio Fixes (CLI Dummy/Live, Parked Silence Gate, 0.20s/4096 Buffers) & B34 Audio Re-Attach", _t5_42_audio_fixes_silence_gate_and_reattach)
	_add_test("T5_43", "VehicleController Deferred Area3D, External Cam Cockpit Proximity Hygiene & B35 Freed-Driver Safety", _t5_43_vehicle_deferred_area_proximity_and_freed_driver)
	_add_test("T5_44", "B36 Freed-Instance Guards, Zero Reversed Guards Repo-Wide & PedestrianCrowdManager Compact GPU LOD", _t5_44_freed_instance_guards_and_crowd_compact_lod)


func _add_test(t_id: String, t_title: String, fn: Callable) -> void:
	_tests.append({
		"id": t_id,
		"title": t_title,
		"fn": fn,
	})


# ==============================================================================
# Shared Sandbox, Autoload & Assertion Helpers
# ==============================================================================

func _get_sandbox() -> Node3D:
	if _sandbox == null or not is_instance_valid(_sandbox):
		_sandbox = Node3D.new()
		_sandbox.name = "Tier5Sandbox"
		add_child(_sandbox)
	return _sandbox


func _teardown_sandbox() -> void:
	if _sandbox != null and is_instance_valid(_sandbox):
		_sandbox.queue_free()
	_sandbox = null
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false
		await tree.process_frame
		await tree.process_frame


func _step_frames(count: int = 1) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	for _i: int in range(maxi(1, count)):
		await tree.process_frame


func _get_autoload(autoload_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(autoload_name))


func _load_script(path: String) -> Script:
	if not ResourceLoader.exists(path):
		_fail("Script does not exist: %s" % path)
		return null
	var res: Resource = ResourceLoader.load(path)
	if not (res is Script):
		_fail("Failed to load Script: %s" % path)
		return null
	return res as Script


func _instantiate_scene(path: String, parent: Node = null) -> Node:
	if not ResourceLoader.exists(path):
		_fail("Scene does not exist: %s" % path)
		return null
	var res: Resource = ResourceLoader.load(path)
	if not (res is PackedScene):
		_fail("Resource is not PackedScene: %s" % path)
		return null
	var node: Node = (res as PackedScene).instantiate()
	if node == null:
		_fail("Failed to instantiate PackedScene: %s" % path)
		return null
	if parent != null:
		parent.add_child(node)
	return node


func _instantiate_script_node(path: String, parent: Node = null) -> Node:
	var scr: Script = _load_script(path)
	if scr == null:
		return null
	var inst: Variant = scr.call(&"new")
	if not (inst is Node):
		if inst is Object and not (inst is RefCounted):
			(inst as Object).free()
		_fail("Script did not instantiate Node: %s" % path)
		return null
	var node: Node = inst as Node
	if parent != null:
		parent.add_child(node)
	return node


func _capture_graphics_preset() -> int:
	var gpm: Node = _get_autoload(&"GraphicsPresetManager")
	if gpm != null and "current_preset" in gpm:
		return int(gpm.get("current_preset"))
	return 0


func _reset_autoload_state(orig_preset: int) -> void:
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false
	var mm: Node = _get_autoload(&"MissionManager")
	if mm != null and mm.has_method(&"reset_campaign"):
		mm.call(&"reset_campaign")
	var cd: Node = _get_autoload(&"CampusDirector")
	if cd != null and cd.has_method(&"reset_director"):
		cd.call(&"reset_director")
	var gs: Node = _get_autoload(&"GameState")
	if gs != null and gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")
	var witt: Node = _get_autoload(&"ProfessorWittAdvisor")
	if witt != null and witt.has_method(&"reset_session_state"):
		witt.call(&"reset_session_state")
	var gpm: Node = _get_autoload(&"GraphicsPresetManager")
	if gpm != null and gpm.has_method(&"set_preset"):
		gpm.call(&"set_preset", orig_preset)


func _count_event_bus_connections() -> int:
	var bus: Node = _get_autoload(&"EventBus")
	if bus == null:
		return 0
	var total: int = 0
	for sig_info: Dictionary in bus.get_signal_list():
		var sig_name: StringName = StringName(str(sig_info.get("name", "")))
		if sig_name != &"":
			total += bus.get_signal_connection_list(sig_name).size()
	return total


func _count_event_bus_connections_for_target(target_obj: Object) -> int:
	var bus: Node = _get_autoload(&"EventBus")
	if bus == null or target_obj == null:
		return 0
	var count: int = 0
	for sig_info: Dictionary in bus.get_signal_list():
		var sig_name: StringName = StringName(str(sig_info.get("name", "")))
		if sig_name == &"":
			continue
		for conn: Dictionary in bus.get_signal_connection_list(sig_name):
			var cb: Callable = conn.get("callable", Callable()) as Callable
			if cb.is_valid() and cb.get_object() == target_obj:
				count += 1
	return count


func _get_orphan_count() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _has_non_empty_mesh(root: Node) -> bool:
	if root == null:
		return false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				return true
		for ch: Node in cur.get_children():
			stack.append(ch)
	return false


func _find_files_recursive(dir_path: String, ext_lower: String) -> Array[String]:
	var out: Array[String] = []
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return out
	da.list_dir_begin()
	var entry: String = da.get_next()
	while not entry.is_empty():
		if not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if da.current_is_dir():
				out.append_array(_find_files_recursive(full, ext_lower))
			elif entry.to_lower().ends_with(ext_lower):
				out.append(full)
		entry = da.get_next()
	da.list_dir_end()
	out.sort()
	return out


func _fail(msg: String) -> void:
	_current_errors.append(msg)


func _assert_true(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _assert_false(cond: bool, msg: String) -> bool:
	if cond:
		_fail(msg)
		return false
	return true


func _assert_eq(actual: Variant, expected: Variant, msg: String) -> bool:
	if actual != expected:
		_fail("%s (actual=%s, expected=%s)" % [msg, str(actual), str(expected)])
		return false
	return true


func _assert_ge(actual: float, threshold: float, msg: String) -> bool:
	if not is_finite(actual) or actual < threshold:
		_fail("%s (actual=%s, expected>=%s)" % [msg, str(actual), str(threshold)])
		return false
	return true


func _assert_gt(actual: float, threshold: float, msg: String) -> bool:
	if not is_finite(actual) or actual <= threshold:
		_fail("%s (actual=%s, expected>%s)" % [msg, str(actual), str(threshold)])
		return false
	return true


func _assert_not_null(val: Variant, msg: String) -> bool:
	if val == null:
		_fail(msg)
		return false
	return true


func _assert_finite_float(val: float, msg: String) -> bool:
	if not is_finite(val):
		_fail("%s (got %s)" % [msg, str(val)])
		return false
	return true


func _assert_finite_vec3(v: Vector3, msg: String) -> bool:
	if not v.is_finite():
		_fail("%s (got %s)" % [msg, str(v)])
		return false
	return true


func _assert_finite_xform(xf: Transform3D, msg: String) -> bool:
	if not xf.is_finite():
		_fail("%s (got non-finite Transform3D)" % msg)
		return false
	return true


# ==============================================================================
# T5_01: export_presets.cfg + Runtime Media Completeness (C1 / B01)
# ==============================================================================

func _t5_01_export_presets_and_media() -> void:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load("res://export_presets.cfg")
	if not _assert_eq(err, OK, "export_presets.cfg must load cleanly"):
		return

	var inc_raw: String = str(cfg.get_value("preset.0", "include_filter", ""))
	var exc_raw: String = str(cfg.get_value("preset.0", "exclude_filter", ""))

	var inc_tokens: Array[String] = []
	for tok: String in inc_raw.split(",", false):
		inc_tokens.append(tok.strip_edges())
	var exc_tokens: Array[String] = []
	for tok: String in exc_raw.split(",", false):
		exc_tokens.append(tok.strip_edges())

	var required_inc: Array[String] = [
		"*.gd", "*.tscn", "*.gdshader", "*.jpg", "*.ogg", "*.wav",
		"*.json", "*.tres", "*.png", "*.glb", "*.ttf", "*.otf",
	]
	for req: String in required_inc:
		_assert_true(inc_tokens.has(req), "export_presets.cfg include_filter missing '%s'" % req)

	var required_exc: Array[String] = [
		".tools/*", "qa_captures/*", "docs/*", "tests/*", "build/*",
		".agents/*", ".git/*", "*.mp4", "*.bat", "*.md", "*.ps1", "LICENSE",
	]
	for req_e: String in required_exc:
		_assert_true(exc_tokens.has(req_e), "export_presets.cfg exclude_filter missing '%s'" % req_e)

	# Verify all 6 bundled TTF fonts load cleanly as Font
	var font_files: Array[String] = _find_files_recursive("res://assets/fonts", ".ttf")
	_assert_eq(font_files.size(), 6, "Expected 6 bundled TTF fonts under res://assets/fonts")
	for fpath: String in font_files:
		var fres: Resource = ResourceLoader.load(fpath)
		_assert_true(fres is Font, "Bundled font failed to load as Font: %s" % fpath)

	# Verify all 6 Witt JPG portraits load cleanly
	var witt_jpgs: Array[String] = _find_files_recursive("res://assets/textures/advisor", ".jpg")
	_assert_eq(witt_jpgs.size(), 6, "Expected 6 Witt portrait JPGs under res://assets/textures/advisor")
	for jpath: String in witt_jpgs:
		var jres: Resource = ResourceLoader.load(jpath)
		_assert_true(jres is Texture2D, "Witt portrait failed to load as Texture2D: %s" % jpath)

	# Verify all 13 Witt OGG voice clips load cleanly
	var witt_oggs: Array[String] = _find_files_recursive("res://assets/audio/advisor", ".ogg")
	_assert_eq(witt_oggs.size(), 13, "Expected 13 Witt voice OGGs under res://assets/audio/advisor")
	for opath: String in witt_oggs:
		var ores: Resource = ResourceLoader.load(opath)
		_assert_true(ores is AudioStream, "Witt voice clip failed to load as AudioStream: %s" % opath)

	# Verify 3D Filmic LUT PNG loads cleanly
	var lut_path: String = "res://assets/textures/luts/wet_night_filmic_lut_33.png"
	_assert_true(ResourceLoader.exists(lut_path), "Filmic LUT missing: %s" % lut_path)
	var lut_res: Resource = ResourceLoader.load(lut_path)
	_assert_true(lut_res is Texture2D or lut_res is Texture3D, "Filmic LUT must load as Texture2D/Texture3D")


# ==============================================================================
# T5_02: All 58 GLBs & AssetRegistry Traversal Hardening (M_AAA_FINISH)
# ==============================================================================

func _t5_02_glbs_and_asset_registry_traversal() -> void:
	var ar: Node = _get_autoload(&"AssetRegistry")
	var ar_script: Script = _load_script("res://autoload/AssetRegistry.gd")
	if not _assert_not_null(ar, "AssetRegistry autoload missing") or ar_script == null:
		return

	var glbs: Array[String] = _find_files_recursive("res://assets/models", ".glb")
	_assert_eq(glbs.size(), 58, "Expected exact 58 GLB models under res://assets/models")

	var instantiated_ok: int = 0
	for gpath: String in glbs:
		var aid: StringName = StringName(gpath.get_file().get_basename())
		var node_var: Variant = ar.call(&"instantiate_visual", aid)
		if node_var is Node3D:
			var n3d: Node3D = node_var as Node3D
			if _has_non_empty_mesh(n3d):
				instantiated_ok += 1
			else:
				_fail("AssetRegistry.instantiate_visual(&'%s') returned empty mesh hierarchy" % String(aid))
			n3d.free()
		else:
			_fail("AssetRegistry.instantiate_visual(&'%s') did not return Node3D" % String(aid))
	_assert_eq(instantiated_ok, glbs.size(), "All 58 GLBs must instantiate with non-empty meshes via AssetRegistry")

	var bad_ids: Array[StringName] = [
		&"",
		&"../etc/passwd",
		&"../../project.godot",
		&"foo/bar",
		&"foo\\bar",
	]
	for bad_id: StringName in bad_ids:
		var valid: bool = bool(ar_script.call(&"is_valid_asset_id", bad_id))
		_assert_false(valid, "AssetRegistry.is_valid_asset_id must reject traversal/empty ID '%s'" % String(bad_id))
		var fb_var: Variant = ar.call(&"instantiate_visual", bad_id)
		if _assert_true(fb_var is Node3D, "AssetRegistry.instantiate_visual must return safe fallback Node3D for '%s'" % String(bad_id)):
			(fb_var as Node3D).free()


# ==============================================================================
# T5_03: Repo-Wide Static GPU/Resource Cache Teardown & Repopulation (C2 / B02)
# ==============================================================================

func _t5_03_static_caches_teardown_and_repopulate() -> void:
	var ar: Node = _get_autoload(&"AssetRegistry")
	var synth: Node = _get_autoload(&"AudioSynthesizer")
	if not _assert_not_null(ar, "AssetRegistry missing") or not _assert_not_null(synth, "AudioSynthesizer missing"):
		return

	var ui_tf: Script = _load_script("res://ui/UIThemeFactory.gd")
	var sfx_p: Script = _load_script("res://audio/SFXPatches.gd")
	var dp_scr: Script = _load_script("res://entities/interactables/DestructibleProp.gd")
	var ht_scr: Script = _load_script("res://entities/interactables/HackableTerminal.gd")
	var cw_scr: Script = _load_script("res://entities/interactables/CircuitWorkbench.gd")
	var sj_scr: Script = _load_script("res://missions/StuntJumpManager.gd")
	var tg_scr: Script = _load_script("res://missions/TargetGalleryMinigame.gd")
	var ci_scr: Script = _load_script("res://procgen/CampusInfillBuilder.gd")
	var pd_scr: Script = _load_script("res://procgen/PropDensityPopulator.gd")
	var ml_scr: Script = _load_script("res://materials/MaterialLibrary.gd")

	if ui_tf == null or sfx_p == null or dp_scr == null or ht_scr == null or cw_scr == null \
			or sj_scr == null or tg_scr == null or ci_scr == null or pd_scr == null or ml_scr == null:
		return

	var sb: Node3D = _get_sandbox()

	# 1. Populate ALL 9 static caches + MaterialLibrary
	var f1: Variant = ui_tf.call(&"get_font", &"display_bold")
	var i1: Variant = ui_tf.call(&"get_icon", &"mentor_witt")
	var tmp_panel := PanelContainer.new()
	var g1: Variant = ui_tf.call(&"apply_glass_panel", tmp_panel)
	var p1: Variant = ui_tf.call(&"make_advisor_portrait_material")
	tmp_panel.free()
	_assert_true(f1 is Font and i1 is Texture2D and g1 is ShaderMaterial and p1 is ShaderMaterial,
		"UIThemeFactory initial population failed")

	sfx_p.call(&"bake_all_wavs")
	var dp_node: Node = _instantiate_scene("res://entities/interactables/DestructibleProp.tscn", sb)
	var ht_node: Node = _instantiate_scene("res://entities/interactables/HackableTerminal.tscn", sb)
	await _step_frames(1)
	if dp_node != null:
		dp_node.queue_free()
	if ht_node != null:
		ht_node.queue_free()
	await _step_frames(1)

	var cw_m1: Variant = cw_scr.call(&"_get_or_build_bench_mesh")
	var sj_m1: Variant = sj_scr.call(&"_get_or_build_ramp_mesh")
	var sj_s1: Variant = sj_scr.call(&"_get_or_build_wedge_shape")
	var tg_m1: Variant = tg_scr.call(&"_get_or_build_static_range_mesh")
	var tg_m2: Variant = tg_scr.call(&"_get_or_build_console_mesh")
	var tg_m3: Variant = tg_scr.call(&"_get_or_build_starship_target_mesh")
	var tg_m4: Variant = tg_scr.call(&"_get_or_build_valkyrie_target_mesh")
	var tg_m5: Variant = tg_scr.call(&"_get_or_build_gold_valkyrie_target_mesh")
	var tg_m6: Variant = tg_scr.call(&"_get_or_build_bullseye_mesh")
	var ci_mat1: Variant = ci_scr.call(&"_get_storefront_window_material")
	var pd_m1: Variant = pd_scr.call(&"get_bike_rack_mesh")
	var pd_b1: Variant = pd_scr.call(&"get_lamp_banner_mesh")
	var ml_m1: Variant = ml_scr.call(&"get_dark_metal")

	_assert_not_null(cw_m1, "CircuitWorkbench mesh failed initial build")
	_assert_not_null(sj_m1, "StuntJumpManager mesh failed initial build")
	_assert_not_null(sj_s1, "StuntJumpManager wedge shape failed initial build")
	_assert_true(tg_m1 != null and tg_m2 != null and tg_m3 != null and tg_m4 != null and tg_m5 != null and tg_m6 != null,
		"TargetGalleryMinigame 6 cached meshes failed initial build")
	_assert_not_null(ci_mat1, "CampusInfillBuilder storefront mat failed initial build")
	_assert_true(pd_m1 != null and pd_b1 != null, "PropDensityPopulator meshes failed initial build")
	_assert_not_null(ml_m1, "MaterialLibrary dark metal failed initial build")

	# Confirm caches are populated BEFORE exit teardown
	_assert_false((ui_tf.get("_font_cache") as Dictionary).is_empty(), "UIThemeFactory._font_cache should be populated")
	_assert_false((sfx_p.get("_wav_cache") as Dictionary).is_empty(), "SFXPatches._wav_cache should be populated")
	_assert_false((dp_scr.get("_mesh_cache") as Dictionary).is_empty(), "DestructibleProp._mesh_cache should be populated")
	_assert_false((ht_scr.get("_mesh_cache") as Dictionary).is_empty(), "HackableTerminal._mesh_cache should be populated")
	_assert_not_null(cw_scr.get("_cached_bench_mesh"), "CircuitWorkbench._cached_bench_mesh should be populated")
	_assert_not_null(sj_scr.get("_cached_ramp_mesh"), "StuntJumpManager._cached_ramp_mesh should be populated")
	_assert_not_null(sj_scr.get("_cached_wedge_shape"), "StuntJumpManager._cached_wedge_shape should be populated")
	_assert_not_null(tg_scr.get("_cached_static_mesh"), "TargetGalleryMinigame._cached_static_mesh should be populated")
	_assert_false((ci_scr.get("_mesh_cache") as Dictionary).is_empty(), "CampusInfillBuilder._mesh_cache should be populated")
	_assert_false((pd_scr.get("_mesh_cache") as Dictionary).is_empty(), "PropDensityPopulator._mesh_cache should be populated")

	# 2. Invoke AssetRegistry._exit_tree() and assert EVERY cache is empty / null
	ar.call(&"_exit_tree")

	_assert_true((ui_tf.get("_font_cache") as Dictionary).is_empty(), "UIThemeFactory._font_cache leaked after AssetRegistry._exit_tree()")
	_assert_true((ui_tf.get("_icon_cache") as Dictionary).is_empty(), "UIThemeFactory._icon_cache leaked after AssetRegistry._exit_tree()")
	_assert_eq(ui_tf.get("_white_pixel_tex"), null, "UIThemeFactory._white_pixel_tex leaked")
	_assert_eq(ui_tf.get("_glass_shader"), null, "UIThemeFactory._glass_shader leaked")
	_assert_eq(ui_tf.get("_portrait_shader"), null, "UIThemeFactory._portrait_shader leaked")
	_assert_true((sfx_p.get("_wav_cache") as Dictionary).is_empty(), "SFXPatches._wav_cache leaked after AssetRegistry._exit_tree()")
	_assert_true((dp_scr.get("_mesh_cache") as Dictionary).is_empty(), "DestructibleProp._mesh_cache leaked")
	_assert_true((ht_scr.get("_mesh_cache") as Dictionary).is_empty(), "HackableTerminal._mesh_cache leaked")
	_assert_eq(cw_scr.get("_cached_bench_mesh"), null, "CircuitWorkbench._cached_bench_mesh leaked")
	_assert_eq(sj_scr.get("_cached_ramp_mesh"), null, "StuntJumpManager._cached_ramp_mesh leaked")
	_assert_eq(sj_scr.get("_cached_wedge_shape"), null, "StuntJumpManager._cached_wedge_shape leaked")
	_assert_eq(tg_scr.get("_cached_static_mesh"), null, "TargetGalleryMinigame._cached_static_mesh leaked")
	_assert_eq(tg_scr.get("_cached_console_mesh"), null, "TargetGalleryMinigame._cached_console_mesh leaked")
	_assert_eq(tg_scr.get("_cached_starship_mesh"), null, "TargetGalleryMinigame._cached_starship_mesh leaked")
	_assert_eq(tg_scr.get("_cached_valkyrie_mesh"), null, "TargetGalleryMinigame._cached_valkyrie_mesh leaked")
	_assert_eq(tg_scr.get("_cached_gold_valkyrie_mesh"), null, "TargetGalleryMinigame._cached_gold_valkyrie_mesh leaked")
	_assert_eq(tg_scr.get("_cached_bullseye_mesh"), null, "TargetGalleryMinigame._cached_bullseye_mesh leaked")
	_assert_true((ci_scr.get("_mesh_cache") as Dictionary).is_empty(), "CampusInfillBuilder._mesh_cache leaked")
	_assert_true((pd_scr.get("_mesh_cache") as Dictionary).is_empty(), "PropDensityPopulator._mesh_cache leaked")
	_assert_true((pd_scr.get("_tex_cache") as Dictionary).is_empty(), "PropDensityPopulator._tex_cache leaked")
	_assert_true((pd_scr.get("_mat_cache") as Dictionary).is_empty(), "PropDensityPopulator._mat_cache leaked")

	# 3. Also verify AudioSynthesizer._exit_tree() clears SFXPatches._wav_cache and reconnect cleanly
	var wav_probe: Variant = sfx_p.call(&"get_wav_stream", &"sfx_ui_click")
	_assert_not_null(wav_probe, "SFXPatches failed repopulate before AudioSynthesizer._exit_tree()")
	synth.call(&"_exit_tree")
	_assert_true((sfx_p.get("_wav_cache") as Dictionary).is_empty(), "AudioSynthesizer._exit_tree() must clear SFXPatches._wav_cache")
	if synth.has_method(&"_connect_event_bus"):
		synth.call(&"_connect_event_bus")

	# 4. Verify EVERY single cache repopulates cleanly after teardown with zero nulls
	var f2: Variant = ui_tf.call(&"get_font", &"display_bold")
	var i2: Variant = ui_tf.call(&"get_icon", &"mentor_witt")
	var tmp_panel2 := PanelContainer.new()
	var g2: Variant = ui_tf.call(&"apply_glass_panel", tmp_panel2)
	var p2: Variant = ui_tf.call(&"make_advisor_portrait_material")
	tmp_panel2.free()
	_assert_true(f2 is Font and i2 is Texture2D and g2 is ShaderMaterial and p2 is ShaderMaterial,
		"UIThemeFactory failed clean repopulation after clear_cache()")

	var wav2: Variant = sfx_p.call(&"get_wav_stream", &"sfx_ui_click")
	_assert_true(wav2 is AudioStreamWAV, "SFXPatches failed clean repopulation")

	var dp_repop: Node = _instantiate_scene("res://entities/interactables/DestructibleProp.tscn", sb)
	var ht_repop: Node = _instantiate_scene("res://entities/interactables/HackableTerminal.tscn", sb)
	await _step_frames(1)
	_assert_false((dp_scr.get("_mesh_cache") as Dictionary).is_empty(), "DestructibleProp failed repopulation")
	_assert_false((ht_scr.get("_mesh_cache") as Dictionary).is_empty(), "HackableTerminal failed repopulation")
	if dp_repop != null:
		dp_repop.queue_free()
	if ht_repop != null:
		ht_repop.queue_free()

	_assert_not_null(cw_scr.call(&"_get_or_build_bench_mesh"), "CircuitWorkbench failed repopulation")
	_assert_not_null(sj_scr.call(&"_get_or_build_ramp_mesh"), "StuntJumpManager ramp mesh failed repopulation")
	_assert_not_null(sj_scr.call(&"_get_or_build_wedge_shape"), "StuntJumpManager wedge shape failed repopulation")
	_assert_true(
		tg_scr.call(&"_get_or_build_static_range_mesh") != null
		and tg_scr.call(&"_get_or_build_console_mesh") != null
		and tg_scr.call(&"_get_or_build_starship_target_mesh") != null
		and tg_scr.call(&"_get_or_build_valkyrie_target_mesh") != null
		and tg_scr.call(&"_get_or_build_gold_valkyrie_target_mesh") != null
		and tg_scr.call(&"_get_or_build_bullseye_mesh") != null,
		"TargetGalleryMinigame 6 meshes failed repopulation"
	)
	_assert_not_null(ci_scr.call(&"_get_storefront_window_material"), "CampusInfillBuilder failed repopulation")
	_assert_not_null(pd_scr.call(&"get_bike_rack_mesh"), "PropDensityPopulator failed repopulation")

	# Re-clear cleanly so caches start fresh
	ar.call(&"_exit_tree")
	sfx_p.call(&"bake_all_wavs")


# ==============================================================================
# T5_04: Non-Finite Delta (NAN/INF/-INF/-1.0/0.0) Sweep (C3 / B03)
# ==============================================================================

func _t5_04_non_finite_delta_sweep() -> void:
	var sb: Node3D = _get_sandbox()
	var bad_deltas: Array[float] = [NAN, INF, -INF, -1.0, 0.0]

	# 1. TitleScreen._process
	var ts: Node = _instantiate_scene("res://ui/TitleScreen.tscn", sb)
	if ts != null:
		await _step_frames(1)
		for d: float in bad_deltas:
			ts.call(&"_process", d)
		_assert_finite_float(float(ts.get("_elapsed")), "TitleScreen._elapsed poisoned by non-finite delta")
		var cam: Variant = ts.get("_orbit_camera")
		if cam is Node3D:
			_assert_finite_xform((cam as Node3D).transform, "TitleScreen orbital camera poisoned")
		var beam: Variant = ts.get("_panopticon_beam")
		if beam is Node3D:
			_assert_finite_xform((beam as Node3D).transform, "TitleScreen panopticon beam poisoned")
		ts.queue_free()
		await _step_frames(1)

	# 2. GraphicsMenu._process
	var gm: Node = _instantiate_script_node("res://ui/GraphicsMenu.gd", sb)
	if gm != null:
		gm.set("visible", true)
		await _step_frames(1)
		for d: float in bad_deltas:
			gm.call(&"_process", d)
		_assert_finite_float(float(gm.get("_telemetry_timer")), "GraphicsMenu._telemetry_timer poisoned by non-finite delta")
		gm.queue_free()
		await _step_frames(1)

	# 3. VehicleController._physics_process & _process
	var veh: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sb)
	if veh != null:
		await _step_frames(1)
		for d: float in bad_deltas:
			veh.call(&"_physics_process", d)
			veh.call(&"_process", d)
		_assert_finite_float(float(veh.get("_telemetry_accum")), "VehicleController._telemetry_accum poisoned")
		_assert_finite_float(float(veh.get("_chase_idle_timer")), "VehicleController._chase_idle_timer poisoned")
		_assert_finite_float(float(veh.get("steering")), "VehicleController.steering poisoned")
		var cp_cam: Variant = veh.get("_cockpit_cam")
		if cp_cam is Camera3D:
			_assert_finite_float((cp_cam as Camera3D).fov, "VehicleController cockpit FOV poisoned")
		var ch_cam: Variant = veh.get("_chase_cam")
		if ch_cam is Camera3D:
			_assert_finite_float((ch_cam as Camera3D).fov, "VehicleController chase FOV poisoned")
		if veh is Node3D:
			_assert_finite_xform((veh as Node3D).transform, "VehicleController transform poisoned")
		veh.queue_free()
		await _step_frames(1)

	# 4. KnoyGarageBay._process
	var kgb: Node = _instantiate_scene("res://entities/interactables/KnoyGarageBay.tscn", sb)
	if kgb != null:
		await _step_frames(1)
		for d: float in bad_deltas:
			kgb.call(&"_process", d)
		_assert_finite_float(float(kgb.get("_anim_time")), "KnoyGarageBay._anim_time poisoned")
		_assert_finite_float(float(kgb.get("_shutter_open_ratio")), "KnoyGarageBay._shutter_open_ratio poisoned")
		var bl: Variant = kgb.get("_beacon_left_pivot")
		if bl is Node3D:
			_assert_finite_xform((bl as Node3D).transform, "KnoyGarageBay left beacon poisoned")
		kgb.queue_free()
		await _step_frames(1)

	# 5. BrightspaceAudioLog._process
	var alog: Node = _instantiate_scene("res://entities/interactables/BrightspaceAudioLog.tscn", sb)
	if alog != null:
		alog.set("log_id", &"LOG_BS_01")
		await _step_frames(1)
		for d: float in bad_deltas:
			alog.call(&"_process", d)
		_assert_finite_float(float(alog.get("_anim_time")), "BrightspaceAudioLog._anim_time poisoned")
		var tp: Variant = alog.get("_tablet_pivot")
		if tp is Node3D:
			_assert_finite_xform((tp as Node3D).transform, "BrightspaceAudioLog tablet pivot poisoned")
		alog.queue_free()
		await _step_frames(1)


# ==============================================================================
# T5_05: GraphicsPresetManager & GraphicsMenu Parity + Mutation Safety (C4/B04)
# ==============================================================================

func _t5_05_graphics_menu_and_presets() -> void:
	var gpm: Node = _get_autoload(&"GraphicsPresetManager")
	if not _assert_not_null(gpm, "GraphicsPresetManager autoload missing"):
		return
	var sb: Node3D = _get_sandbox()
	var gm: Node = _instantiate_script_node("res://ui/GraphicsMenu.gd", sb)
	if gm == null:
		return
	await _step_frames(1)

	# 1. Mutation safety on GraphicsMenu.get_telemetry_snapshot()
	var snap1_var: Variant = gm.call(&"get_telemetry_snapshot")
	if _assert_true(snap1_var is Dictionary, "get_telemetry_snapshot() must return Dictionary"):
		var snap1: Dictionary = snap1_var as Dictionary
		snap1["__t5_poison__"] = "mutated"
		snap1["fps"] = -9999.0
		var snap2: Dictionary = gm.call(&"get_telemetry_snapshot") as Dictionary
		_assert_false(snap2.has("__t5_poison__"), "GraphicsMenu telemetry snapshot was mutated externally")

	# 2. Mutation safety on GraphicsPresetManager.get_preset_summary(0..2) & get_all_preset_names()
	for p_idx: int in range(3):
		var sum1: Dictionary = gpm.call(&"get_preset_summary", p_idx) as Dictionary
		var orig_name: String = str(sum1.get("name", ""))
		sum1["name"] = "MUTATED_PRESET"
		sum1["shadow_atlas_size"] = -1
		var sum2: Dictionary = gpm.call(&"get_preset_summary", p_idx) as Dictionary
		_assert_eq(str(sum2.get("name", "")), orig_name, "GraphicsPresetManager summary name mutated for preset %d" % p_idx)
		_assert_gt(float(sum2.get("shadow_atlas_size", 0)), 0.0, "GraphicsPresetManager shadow_atlas_size mutated")

	var names1: Array = gpm.call(&"get_all_preset_names") as Array
	var orig_count: int = names1.size()
	names1.clear()
	var names2: Array = gpm.call(&"get_all_preset_names") as Array
	_assert_eq(names2.size(), orig_count, "GraphicsPresetManager.get_all_preset_names() mutated externally")

	# 3. Preset transitions & invalid rejection
	_assert_true(bool(gpm.call(&"set_preset", &"HIGH")), "Transition to HIGH failed")
	_assert_eq(gpm.get("current_preset_name"), &"HIGH", "Preset name should be HIGH")
	_assert_true(bool(gpm.call(&"set_preset", &"LAPTOP")), "Transition to LAPTOP failed")
	_assert_eq(gpm.get("current_preset_name"), &"LAPTOP", "Preset name should be LAPTOP")
	_assert_false(bool(gpm.call(&"set_preset", &"POTATO_9000_INVALID")), "Invalid preset must be rejected")
	_assert_eq(gpm.get("current_preset_name"), &"LAPTOP", "Preset must remain LAPTOP after invalid request")
	_assert_true(bool(gpm.call(&"set_preset", &"RTX_ULTRA")), "Transition to RTX_ULTRA failed")
	_assert_eq(gpm.get("current_preset_name"), &"RTX_ULTRA", "Preset name should be RTX_ULTRA")

	# 4. Button subtitle parity against GraphicsPresetManager (B04)
	var rtx_btn: Button = gm.find_child("RtxUltraButton", true, false) as Button
	var high_btn: Button = gm.find_child("HighButton", true, false) as Button
	if _assert_not_null(rtx_btn, "GraphicsMenu missing RtxUltraButton"):
		_assert_true(rtx_btn.text.contains("64\u00b3"), "RtxUltraButton must advertise 64^3 Froxel Fog (got: %s)" % rtx_btn.text)
		_assert_true(rtx_btn.text.contains("4096\u00b2"), "RtxUltraButton must advertise 4096^2 Shadows (got: %s)" % rtx_btn.text)
		_assert_false(rtx_btn.text.contains("128\u00b3"), "RtxUltraButton must not advertise stale 128^3")
		_assert_false(rtx_btn.text.contains("8192\u00b2"), "RtxUltraButton must not advertise stale 8192^2")
	if _assert_not_null(high_btn, "GraphicsMenu missing HighButton"):
		_assert_true(high_btn.text.contains("64\u00b3"), "HighButton must advertise 64^3 Volumetric Fog (got: %s)" % high_btn.text)
		_assert_true(high_btn.text.contains("4096\u00b2"), "HighButton must advertise 4096^2 Shadows (got: %s)" % high_btn.text)
		_assert_false(high_btn.text.contains("96\u00b3"), "HighButton must not advertise stale 96^3")


# ==============================================================================
# T5_06: PedestrianCrowdManager Boss-Evac Heat-0 & Tick-1 Recovery (C5/B05/B06)
# ==============================================================================

func _t5_06_crowd_boss_evac_and_heat_zero() -> void:
	var bus: Node = _get_autoload(&"EventBus")
	if not _assert_not_null(bus, "EventBus autoload missing"):
		return
	var sb: Node3D = _get_sandbox()
	var pcm: Node = _instantiate_script_node("res://world/PedestrianCrowdManager.gd", sb)
	if pcm == null:
		return
	await _step_frames(1)

	# Place agent 0 explicitly inside the 54m Bell Tower boss arena so evacuation is deterministic
	var positions_var: Variant = pcm.get("_positions")
	if _assert_true(positions_var is PackedVector3Array and (positions_var as PackedVector3Array).size() > 0,
			"PedestrianCrowdManager must have active crowd agents"):
		var pos_arr: PackedVector3Array = positions_var as PackedVector3Array
		pos_arr[0] = Vector3(16.0, 0.02, 16.0)
		pcm.set("_positions", pos_arr)

	# 1. Trigger PETE-OMEGA boss spawn evacuation (hp > 0)
	bus.emit_signal(&"boss_health_changed", "PETE-OMEGA", 4200.0, 4200.0, 800.0, 800.0, 1)
	_assert_true(bool(pcm.get("_boss_arena_evac_active")), "Boss spawn must activate _boss_arena_evac_active")
	var states_after_boss: PackedInt32Array = pcm.get("_states") as PackedInt32Array
	_assert_eq(int(states_after_boss[0]), 2, "Agent inside boss arena must enter AgentState.FLEE (2)")

	# 2. B05: Heat dropping to 0 while boss is ALIVE must NOT cancel boss arena evacuation
	bus.emit_signal(&"heat_level_changed", 0, 0.0)
	_assert_true(bool(pcm.get("_boss_arena_evac_active")), "B05: Heat-0 drop must NOT clear _boss_arena_evac_active while boss lives")
	var states_after_h0: PackedInt32Array = pcm.get("_states") as PackedInt32Array
	_assert_eq(int(states_after_h0[0]), 2, "B05: Fleeing boss-evacuated agent must stay FLEE (2) after Heat-0")

	# 3. B06: Boss death at Heat 0 must calm crowds IMMEDIATELY with zero Tick-1 panic/flee oscillation
	bus.emit_signal(&"boss_health_changed", "PETE-OMEGA", 0.0, 4200.0, 0.0, 800.0, 3)
	_assert_false(bool(pcm.get("_boss_arena_evac_active")), "Boss defeat must clear _boss_arena_evac_active")
	pcm.call(&"step_simulation", 0.1)
	_assert_false(bool(pcm.get("panic_active")), "B06: Tick 1 after boss defeat at Heat 0 must NOT flip panic_active=true")
	_assert_eq(pcm.get("crowd_state"), &"calm", "B06: Tick 1 crowd_state must remain &'calm'")
	var states_tick1: PackedInt32Array = pcm.get("_states") as PackedInt32Array
	_assert_eq(int(states_tick1[0]), 0, "B06: Agent 0 must be restored to AgentState.WALK (0) by Tick 1")


# ==============================================================================
# T5_07: CampusInfillBuilder Shader Patching, Warning Guard & 4 Sectors (C6/B07)
# ==============================================================================

func _t5_07_campus_infill_shader_and_sectors() -> void:
	var ci: Script = _load_script("res://procgen/CampusInfillBuilder.gd")
	if ci == null:
		return

	# 1. Real shader patching
	ci.call(&"clear_cache")
	var real_sh: Shader = ResourceLoader.load("res://shaders/interior_window.gdshader") as Shader
	if _assert_not_null(real_sh, "res://shaders/interior_window.gdshader failed to load"):
		var patched_var: Variant = ci.call(&"_get_infill_window_shader", real_sh)
		if _assert_true(patched_var is Shader, "_get_infill_window_shader(real_sh) must return Shader"):
			var patched: Shader = patched_var as Shader
			_assert_true(patched != real_sh, "_get_infill_window_shader must clone patched shader, not return base")
			_assert_true(patched.code.contains("0.56, 0.72"), "Patched infill shader missing clamped roughness 0.56-0.72")
			_assert_true(patched.code.contains("0.58, mullion_mask"), "Patched infill shader missing 0.58 mullion roughness")

	# 2. Null shader & drifted shader fallback (emits expected WARNING: CampusInfillBuilder:)
	ci.call(&"clear_cache")
	var null_res: Variant = ci.call(&"_get_infill_window_shader", null)
	_assert_eq(null_res, null, "_get_infill_window_shader(null) must safely return null")

	ci.call(&"clear_cache")
	var drift_sh := Shader.new()
	drift_sh.code = "shader_type spatial; void fragment() { ALBEDO = vec3(0.5); }"
	var drift_res: Variant = ci.call(&"_get_infill_window_shader", drift_sh)
	_assert_eq(drift_res, drift_sh, "_get_infill_window_shader(drifted) must fall back to base shader cleanly")

	# 3. 4-sector spatial batching & clearance checks
	ci.call(&"clear_cache")
	var sb: Node3D = _get_sandbox()
	var infill_var: Variant = ci.call(&"build_campus_infill")
	if _assert_true(infill_var is Node3D, "build_campus_infill() must return Node3D"):
		var infill_root: Node3D = infill_var as Node3D
		sb.add_child(infill_root)
		var sector_names: Array[String] = [
			"InfillSector_SouthStrip",
			"InfillSector_NorthStrip",
			"InfillSector_EastQuad",
			"InfillSector_WestNorthQuad",
		]
		for sname: String in sector_names:
			var smi: MeshInstance3D = infill_root.get_node_or_null(sname) as MeshInstance3D
			if _assert_not_null(smi, "CampusInfillBuilder missing sector node '%s'" % sname):
				_assert_true(smi.mesh != null and smi.mesh.get_surface_count() > 0,
					"Infill sector '%s' has empty mesh" % sname)

	var rects_var: Variant = ci.call(&"get_infill_exclusion_rects")
	if _assert_true(rects_var is Array and not (rects_var as Array).is_empty(), "Exclusion rects must be non-empty"):
		var protected_pts: Dictionary = {
			"BellTowerCenter": Vector2(0.0, 0.0),
			"ProfWittCampusHub": Vector2(141.0, -149.2),
			"BHEESpawn": Vector2(145.0, -155.0),
		}
		for pt_label: Variant in protected_pts.keys():
			var pt: Vector2 = protected_pts[pt_label] as Vector2
			for r_var: Variant in (rects_var as Array):
				if r_var is Rect2:
					_assert_false((r_var as Rect2).has_point(pt),
						"CampusInfillBuilder exclusion rect overlaps protected point %s" % str(pt_label))

	ci.call(&"clear_cache")


# ==============================================================================
# T5_08: M_WITT_NPC ProfessorWittNPC Adversarial Probe
# ==============================================================================

func _t5_08_professor_witt_npc_adversarial() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()
	var witt: Node = _instantiate_scene("res://entities/interactables/ProfessorWittNPC.tscn", sb)
	if witt == null:
		return
	await _step_frames(1)

	# 1. CyberDeck quickhack immunity
	_assert_false(bool(witt.call(&"apply_quickhack", &"hack_optic_blind")), "ProfessorWittNPC must be immune to optic_blind")
	_assert_false(bool(witt.call(&"apply_quickhack", &"hack_short_circuit")), "ProfessorWittNPC must be immune to short_circuit")

	# 2. Care Package NaN recovery & prompt/cooldown update
	gs.set("hp", NAN)
	gs.set("armor", NAN)
	gs.set("cyber_ram", NAN)
	gs.set("grenade_count", 0)
	_assert_true(str(witt.call(&"get_interaction_prompt")).contains("Support"), "Initial prompt must offer Support")

	var ok1: bool = bool(witt.call(&"interact", null))
	_assert_true(ok1, "ProfessorWittNPC.interact() must succeed")
	_assert_eq(float(gs.get("hp")), 40.0, "Care package must recover NaN HP to 40.0")
	_assert_eq(float(gs.get("armor")), 35.0, "Care package must recover NaN Armor to 35.0")
	_assert_eq(float(gs.get("cyber_ram")), 6.0, "Care package must recover NaN Cyber-RAM to 6.0")
	_assert_ge(float(int(gs.get("grenade_count"))), 1.0, "Care package must grant >= 1 grenade")
	_assert_true(str(witt.call(&"get_interaction_prompt")).contains("Advice"), "Prompt must switch to Advice on cooldown")
	_assert_ge(float(witt.call(&"get_support_cooldown_remaining")), 44.0, "Support cooldown must activate (~45s)")

	# 3. Cooldown spam protection (no repeat heal)
	gs.call(&"set_health", 50.0, 20.0)
	witt.call(&"interact", null)
	_assert_eq(float(gs.get("hp")), 50.0, "Spamming interact() on cooldown must NOT heal HP")

	# 4. Coincident / NaN look-at & non-finite delta
	if witt is Node3D:
		var w3d: Node3D = witt as Node3D
		witt.call(&"face_world_position_immediate", w3d.global_position)
		witt.call(&"face_world_position_immediate", Vector3(NAN, INF, -INF))
		witt.call(&"_process", NAN)
		witt.call(&"_process", INF)
		_assert_finite_vec3(w3d.rotation, "ProfessorWittNPC rotation must stay finite")
		var pivots_var: Variant = witt.call(&"get_articulated_pivots")
		if pivots_var is Dictionary:
			for pv_key: Variant in (pivots_var as Dictionary).keys():
				var pnode: Variant = (pivots_var as Dictionary)[pv_key]
				if pnode is Node3D:
					_assert_finite_xform((pnode as Node3D).transform, "Witt pivot '%s' must stay finite" % str(pv_key))


# ==============================================================================
# T5_09: M_GUI_AAA UIThemeFactory, Glass/Portrait Shaders, HUD & AdvisorPanel
# ==============================================================================

func _t5_09_gui_theme_hud_and_advisor_panel() -> void:
	var ui_tf: Script = _load_script("res://ui/UIThemeFactory.gd")
	if ui_tf == null:
		return

	# 1. All 6 font roles + &"micro"
	var font_roles: Array[StringName] = [
		&"display_bold", &"display_semibold", &"body_medium",
		&"body_regular", &"mono_bold", &"mono_regular", &"micro",
	]
	for role: StringName in font_roles:
		var f_res: Variant = ui_tf.call(&"get_font", role)
		_assert_true(f_res is Font, "UIThemeFactory.get_font(&'%s') returned non-Font" % String(role))

	# 2. Representative 2x retina icons
	var icon_ids: Array[StringName] = [
		&"coil_nailer_2k1", &"cryo_scatter_12", &"lorentz_railgun",
		&"hack_short_circuit", &"grenade_emp", &"star_filled",
		&"vital_hp", &"boss_crown", &"mentor_witt",
	]
	for iid: StringName in icon_ids:
		var i_res: Variant = ui_tf.call(&"get_icon", iid)
		_assert_true(i_res is Texture2D, "UIThemeFactory.get_icon(&'%s') returned null" % String(iid))

	# 3. Glass panel & encrypted advisor portrait ShaderMaterials
	var test_panel := PanelContainer.new()
	var glass_mat_var: Variant = ui_tf.call(&"apply_glass_panel", test_panel)
	if _assert_true(glass_mat_var is ShaderMaterial, "apply_glass_panel() must return ShaderMaterial"):
		var gsh: Shader = (glass_mat_var as ShaderMaterial).shader
		_assert_true(gsh != null and gsh.resource_path.ends_with("hud_glass_panel.gdshader"),
			"Glass panel must bind hud_glass_panel.gdshader")
	test_panel.free()

	var port_mat_var: Variant = ui_tf.call(&"make_advisor_portrait_material")
	if _assert_true(port_mat_var is ShaderMaterial, "make_advisor_portrait_material() must return ShaderMaterial"):
		var psh: Shader = (port_mat_var as ShaderMaterial).shader
		_assert_true(psh != null and psh.resource_path.ends_with("advisor_portrait_comm.gdshader"),
			"Portrait material must bind advisor_portrait_comm.gdshader")

	# 4. HUD.tscn & AdvisorPanel.tscn zero-size safety & 0 EventBus leak on teardown
	var sb: Node3D = _get_sandbox()
	var eb_pre: int = _count_event_bus_connections()
	var hud: Node = _instantiate_scene("res://ui/HUD.tscn", sb)
	var adv: Node = _instantiate_scene("res://ui/AdvisorPanel.tscn", sb)
	await _step_frames(1)

	if hud is Control:
		(hud as Control).custom_minimum_size = Vector2.ZERO
		(hud as Control).size = Vector2.ZERO
	if adv is Control:
		(adv as Control).custom_minimum_size = Vector2.ZERO
		(adv as Control).size = Vector2.ZERO
	await _step_frames(1)

	if hud != null:
		hud.queue_free()
	if adv != null:
		adv.queue_free()
	await _step_frames(2)

	var eb_post: int = _count_event_bus_connections()
	_assert_eq(eb_post, eb_pre, "HUD.tscn + AdvisorPanel.tscn teardown leaked EventBus connections")


# ==============================================================================
# T5_10: M_CONTENT_NPCS All 5 StoryAllyNPC Profiles + 9-Phase Matrix + Resync
# ==============================================================================

func _t5_10_story_ally_npcs_matrix() -> void:
	var gs: Node = _get_autoload(&"GameState")
	var schemas_scr: Script = _load_script("res://core/Schemas.gd")
	if not _assert_not_null(gs, "GameState missing") or schemas_scr == null:
		return

	var sb: Node3D = _get_sandbox()
	var ally_ids: Array[StringName] = [
		&"elena_vance", &"torque_kowski", &"sable_dj", &"bhee_ta", &"walc_scout", &"unknown_ally",
	]
	var major_ids: Array[StringName] = [&"elena_vance", &"torque_kowski", &"sable_dj"]
	var elena_node: Node = null

	for aid: StringName in ally_ids:
		var npc: Node = _instantiate_scene("res://entities/interactables/StoryAllyNPC.tscn", sb)
		if npc == null:
			continue
		npc.call(&"configure_ally", {"ally_id": aid})
		await _step_frames(1)

		_assert_false(bool(npc.call(&"apply_quickhack", &"hack_optic_blind")),
			"StoryAllyNPC '%s' must be immune to quickhacks" % String(aid))

		if npc is Node3D:
			var n3d: Node3D = npc as Node3D
			npc.call(&"face_world_position_immediate", n3d.global_position)
			npc.call(&"face_world_position_immediate", Vector3(NAN, INF, -INF))
			_assert_finite_vec3(n3d.rotation, "StoryAllyNPC '%s' rotation non-finite" % String(aid))

		if aid == &"elena_vance":
			elena_node = npc

		if major_ids.has(aid):
			# Sweep all 9 phases: M01..M06 + Ending A + Ending B + Free-Roam
			var all_missions: Array = schemas_scr.get("ALL_MISSION_IDS") as Array
			for m_var: Variant in all_missions:
				var mid: StringName = m_var as StringName
				gs.set("is_freeroam", false)
				gs.set("ending_choice", &"")
				gs.set("current_mission_id", mid)
				var md: Dictionary = npc.call(&"build_modal_data", null) as Dictionary
				_assert_false(str(md.get("dialogue", "")).strip_edges().is_empty(),
					"Empty dialogue for %s on mission %s" % [String(aid), String(mid)])

			for end_id: StringName in [&"ending_a_hard_reset", &"ending_b_root_access"]:
				gs.set("is_freeroam", false)
				gs.set("current_mission_id", &"")
				gs.set("ending_choice", end_id)
				var md_end: Dictionary = npc.call(&"build_modal_data", null) as Dictionary
				_assert_false(str(md_end.get("dialogue", "")).strip_edges().is_empty(),
					"Empty dialogue for %s on ending %s" % [String(aid), String(end_id)])

			gs.set("is_freeroam", true)
			gs.set("current_mission_id", &"")
			gs.set("ending_choice", &"")
			var md_fr: Dictionary = npc.call(&"build_modal_data", null) as Dictionary
			_assert_false(str(md_fr.get("dialogue", "")).strip_edges().is_empty(),
				"Empty dialogue for %s in Free-Roam" % String(aid))

	# Verify Elena Safehouse Re-Sync recovers NaN armor & Cyber-RAM (B09)
	if _assert_not_null(elena_node, "Elena Vance NPC failed to instantiate"):
		gs.set("hp", 80.0)
		gs.set("armor", NAN)
		gs.set("cyber_ram", NAN)
		var res_var: Variant = elena_node.call(&"perform_safehouse_resync", null)
		_assert_true(res_var is Dictionary and bool((res_var as Dictionary).get("ok", false)),
			"Elena perform_safehouse_resync() must succeed")
		_assert_finite_float(float(gs.get("armor")), "B09: Elena resync left GameState.armor non-finite")
		_assert_finite_float(float(gs.get("cyber_ram")), "B09: Elena resync left GameState.cyber_ram non-finite")
		_assert_eq(float(gs.get("armor")), float(gs.get("max_armor")), "Elena resync must restore full armor")
		_assert_eq(float(gs.get("cyber_ram")), float(gs.get("max_cyber_ram")), "Elena resync must restore full Cyber-RAM")


# ==============================================================================
# T5_11: StoryAllyModal Live Cooldown Refresh, Re-Entry & Pause Parity (B11)
# ==============================================================================

func _t5_11_story_ally_modal_live_refresh() -> void:
	var sb: Node3D = _get_sandbox()
	var elena: Node = _instantiate_scene("res://entities/interactables/StoryAllyNPC.tscn", sb)
	var modal: Node = _instantiate_script_node("res://ui/StoryAllyModal.gd", sb)
	if elena == null or modal == null:
		return
	elena.call(&"configure_ally", {"ally_id": &"elena_vance"})
	await _step_frames(1)

	var data: Dictionary = elena.call(&"build_modal_data", null) as Dictionary
	data["pause_tree"] = true
	modal.call(&"open_for_ally", data)

	_assert_true(bool(modal.call(&"is_open")), "StoryAllyModal must be open")
	_assert_true(get_tree().paused, "StoryAllyModal with pause_tree=true must pause SceneTree")

	var acts_before: Array = modal.get("_actions") as Array
	_assert_ge(float(acts_before.size()), 2.0, "Elena modal must have >= 2 actions")
	_assert_false(bool((acts_before[1] as Dictionary).get("disabled", true)), "Safehouse Re-Sync must start enabled")

	# Invoke Safehouse Re-Sync (index 1)
	var click1: bool = bool(modal.call(&"trigger_action", 1))
	_assert_true(click1, "First Safehouse Re-Sync click must succeed")

	# B11: Verify _actions[1] and _action_buttons[1] refreshed IMMEDIATELY while preserving status text
	var acts_after: Array = modal.get("_actions") as Array
	var act1: Dictionary = acts_after[1] as Dictionary
	_assert_true(bool(act1.get("disabled", false)), "B11: _actions[1] must immediately switch to disabled=true")
	_assert_true(str(act1.get("label", "")).contains("Ready in"),
		"B11: _actions[1] label must immediately include 'Ready in' (got: %s)" % str(act1.get("label", "")))

	var btns: Array = modal.get("_action_buttons") as Array
	if btns.size() > 1 and btns[1] is Button:
		var btn1: Button = btns[1] as Button
		_assert_true(btn1.disabled, "B11: ActionBtn_1 must be disabled immediately")
		_assert_true(btn1.text.contains("Ready in"), "B11: ActionBtn_1 text must show cooldown (got: %s)" % btn1.text)

	var status_lbl: Variant = modal.get("_status_lbl")
	if status_lbl is Label:
		_assert_true((status_lbl as Label).text.contains("RE-SYNC COMPLETE"),
			"B11: Status banner text must be preserved after action refresh")

	# Second click must be rejected cleanly
	var click2: bool = bool(modal.call(&"trigger_action", 1))
	_assert_false(click2, "B11: Second trigger_action(1) on cooldown must return false")

	# Close & rapid re-entry pause parity
	modal.call(&"close_modal")
	_assert_false(bool(modal.call(&"is_open")), "StoryAllyModal must be closed")
	_assert_false(get_tree().paused, "StoryAllyModal.close_modal() must unpause SceneTree")

	for _cycle: int in range(3):
		var d_re: Dictionary = elena.call(&"build_modal_data", null) as Dictionary
		d_re["pause_tree"] = true
		modal.call(&"open_for_ally", d_re)
		_assert_true(get_tree().paused, "Rapid reopen must pause tree")
		modal.call(&"close_modal")
		_assert_false(get_tree().paused, "Rapid close must unpause tree")


# ==============================================================================
# T5_12: BoilerKeyBreachMinigame Unloaded Guard, Tiers 1-3 & Bounds (B10)
# ==============================================================================

func _t5_12_boilerkey_breach_adversarial() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()
	var mg: Node = _instantiate_script_node("res://ui/minigames/BoilerKeyBreachMinigame.gd", sb)
	if mg == null:
		return
	await _step_frames(1)

	# B10: Calling pick_cell(0, 0) on open_modal(false) before _start_tier() must return false with 0 errors
	mg.call(&"open_modal", false)
	var unloaded_pick: bool = bool(mg.call(&"pick_cell", 0, 0))
	_assert_false(unloaded_pick, "B10: BoilerKeyBreachMinigame.pick_cell(0,0) before grid load must return false")
	mg.call(&"close_modal")

	for tier: int in [1, 2, 3]:
		var grit_before: int = int(gs.get("grit_tokens"))
		mg.call(&"open_minigame", {"tier": tier, "seed": 100 + tier, "pause_tree": true})
		_assert_true(get_tree().paused, "BoilerKeyBreach tier %d must pause tree" % tier)

		# Out-of-bounds & wrong-axis rejection
		_assert_false(bool(mg.call(&"pick_cell", -1, 0)), "Negative row must be rejected")
		_assert_false(bool(mg.call(&"pick_cell", 99, 0)), "Out-of-bounds row must be rejected")
		_assert_false(bool(mg.call(&"pick_cell", 0, -1)), "Negative col must be rejected")
		_assert_false(bool(mg.call(&"pick_cell", 0, 99)), "Out-of-bounds col must be rejected")
		# Initial active axis is AXIS_ROW (row 0), so picking row 1 must be rejected
		_assert_false(bool(mg.call(&"pick_cell", 1, 0)), "Wrong-axis pick (row 1 when row 0 active) must be rejected")

		var path_var: Variant = mg.call(&"get_solution_path")
		if _assert_true(path_var is Array and (path_var as Array).size() >= 2,
				"BoilerKeyBreach tier %d must expose solution path" % tier):
			for cell_var: Variant in (path_var as Array):
				var cell: Vector2i = cell_var as Vector2i
				if bool(mg.get("_finished")):
					break
				var picked: bool = bool(mg.call(&"pick_cell", cell.x, cell.y))
				_assert_true(picked, "Solution cell %s failed on tier %d" % [str(cell), tier])

		_assert_true(bool(mg.get("_won")), "BoilerKeyBreach tier %d must be won via solution path" % tier)
		_assert_gt(float(int(gs.get("grit_tokens")) - grit_before), 0.0,
			"BoilerKeyBreach tier %d must award Grit tokens" % tier)
		if gs.has_method(&"get_cyber_ram_regen_multiplier"):
			_assert_gt(float(gs.call(&"get_cyber_ram_regen_multiplier")), 1.0,
				"BoilerKeyBreach tier %d must grant Cyber-RAM regen boost" % tier)

		mg.call(&"close_modal")
		_assert_false(get_tree().paused, "BoilerKeyBreach.close_modal() must unpause tree")


# ==============================================================================
# T5_13: CircuitOverclockMinigame Unloaded Guard, Boards 1-3 KCL & Grit (B10)
# ==============================================================================

func _t5_13_circuit_overclock_adversarial() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()
	var mg: Node = _instantiate_script_node("res://ui/minigames/CircuitOverclockMinigame.gd", sb)
	if mg == null:
		return
	await _step_frames(1)

	# B10: Calling rotate_tile(0,0) and solve_circuit() before load_board() must return cleanly with 0 errors
	var rot_unloaded: Variant = mg.call(&"rotate_tile", 0, 0)
	var solve_unloaded: Variant = mg.call(&"solve_circuit")
	_assert_true(rot_unloaded is Dictionary, "B10: rotate_tile() before load_board() must return Dictionary safely")
	_assert_true(solve_unloaded is Dictionary, "B10: solve_circuit() before load_board() must return Dictionary safely")

	for board: int in [1, 2, 3]:
		var grit_before: int = int(gs.get("grit_tokens"))
		mg.call(&"open_minigame", {"board": board, "seed": 200 + board, "pause_tree": true})
		_assert_true(get_tree().paused, "CircuitOverclock board %d must pause tree" % board)

		# Out-of-bounds rotate_tile must not crash
		var oob_res: Variant = mg.call(&"rotate_tile", -1, 99)
		_assert_true(oob_res is Dictionary, "Out-of-bounds rotate_tile must return Dictionary")

		# Exercise valid rotation + reset + known solution
		mg.call(&"rotate_tile", 1, 2, 1)
		mg.call(&"reset_board")
		var sol_var: Variant = mg.call(&"apply_known_solution")
		if _assert_true(sol_var is Dictionary, "apply_known_solution() must return Dictionary"):
			_assert_true(bool((sol_var as Dictionary).get("all_loads_locked", false)),
				"CircuitOverclock board %d must lock all KCL load nodes" % board)
		_assert_true(bool(mg.get("_won")), "CircuitOverclock board %d must mark _won=true" % board)
		_assert_gt(float(int(gs.get("grit_tokens")) - grit_before), 0.0,
			"CircuitOverclock board %d must award Grit tokens" % board)
		_assert_gt(float(gs.get("weapon_overcharge_timer")), 0.0,
			"CircuitOverclock board %d must activate Weapon Overcharge timer" % board)
		_assert_ge(float(gs.get("weapon_overcharge_multiplier")), 1.25,
			"CircuitOverclock board %d must set Weapon Overcharge multiplier >= 1.25" % board)

		mg.call(&"close_modal")
		_assert_false(get_tree().paused, "CircuitOverclock.close_modal() must unpause tree")


# ==============================================================================
# T5_14: BoilermakerTriviaMinigame Unloaded Guard, 5Q/8Q/12Q, Bounds & Persist
# ==============================================================================

func _t5_14_boilermaker_trivia_adversarial() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()
	var mg: Node = _instantiate_script_node("res://ui/minigames/BoilermakerTriviaMinigame.gd", sb)
	if mg == null:
		return
	await _step_frames(1)

	# 1. Unloaded answer_choice(0) rejected
	var unl: Dictionary = mg.call(&"answer_choice", 0) as Dictionary
	_assert_false(bool(unl.get("accepted", true)), "Unloaded BoilermakerTrivia.answer_choice(0) must be rejected")

	# 2. 5Q round with invalid index checks + streak
	mg.call(&"open_minigame", {"seed": 42, "question_count": 5, "pause_tree": true})
	_assert_true(get_tree().paused, "Trivia 5Q must pause tree")
	_assert_false(bool((mg.call(&"answer_choice", -1) as Dictionary).get("accepted", true)), "Index -1 must be rejected")
	_assert_false(bool((mg.call(&"answer_choice", 99) as Dictionary).get("accepted", true)), "Index 99 must be rejected")

	for q_i: int in range(5):
		var c_idx: int = int(mg.get("_correct_display_idx"))
		var ans: Dictionary = mg.call(&"answer_choice", c_idx) as Dictionary
		_assert_true(bool(ans.get("accepted", false)) and bool(ans.get("correct", false)),
			"5Q question %d correct answer failed" % q_i)
		mg.call(&"advance_question")

	_assert_true(bool(mg.get("_finished")), "5Q round must finish after 5 questions")
	_assert_eq(int(mg.get("_best_streak")), 5, "5Q perfect run must achieve streak=5")
	var score_5q: int = int(mg.get("_score"))
	_assert_gt(float(score_5q), 0.0, "5Q score must be positive")
	mg.call(&"close_modal")
	_assert_false(get_tree().paused, "Trivia close_modal() must unpause tree")

	# 3. 8Q round verifying higher streak score
	mg.call(&"open_minigame", {"seed": 77, "question_count": 8, "pause_tree": true})
	for q_i: int in range(8):
		var c_idx2: int = int(mg.get("_correct_display_idx"))
		var ans2: Dictionary = mg.call(&"answer_choice", c_idx2) as Dictionary
		_assert_true(bool(ans2.get("accepted", false)) and bool(ans2.get("correct", false)),
			"8Q question %d correct answer failed" % q_i)
		mg.call(&"advance_question")

	_assert_true(bool(mg.get("_finished")), "8Q round must finish after 8 questions")
	_assert_eq(int(mg.get("_best_streak")), 8, "8Q perfect run must achieve streak=8")
	var score_8q: int = int(mg.get("_score"))
	_assert_gt(float(score_8q), float(score_5q), "8Q streak score must exceed 5Q score")
	mg.call(&"close_modal")
	_assert_false(get_tree().paused, "Trivia 8Q close_modal() must unpause tree")

	# 4. 12Q round verifying marathon streak & high score persistence in GameState.side_activity_records
	mg.call(&"open_minigame", {"seed": 99, "question_count": 12, "pause_tree": true})
	for q_i: int in range(12):
		var c_idx3: int = int(mg.get("_correct_display_idx"))
		var ans3: Dictionary = mg.call(&"answer_choice", c_idx3) as Dictionary
		_assert_true(bool(ans3.get("accepted", false)) and bool(ans3.get("correct", false)),
			"12Q question %d correct answer failed" % q_i)
		mg.call(&"advance_question")

	_assert_true(bool(mg.get("_finished")), "12Q round must finish after 12 questions")
	_assert_eq(int(mg.get("_best_streak")), 12, "12Q perfect run must achieve streak=12")
	var score_12q: int = int(mg.get("_score"))
	_assert_gt(float(score_12q), float(score_8q), "12Q streak score must exceed 8Q score")

	var sar: Dictionary = gs.get("side_activity_records") as Dictionary
	var persisted_trivia: bool = false
	for k: Variant in sar.keys():
		if str(k).to_lower().contains("trivia"):
			var rec: Dictionary = sar[k] as Dictionary
			if int(rec.get("best_score", 0)) >= score_12q:
				persisted_trivia = true
	_assert_true(persisted_trivia, "Trivia 12Q high score must persist in GameState.side_activity_records")

	mg.call(&"close_modal")
	_assert_false(get_tree().paused, "Trivia 12Q close_modal() must unpause tree")


# ==============================================================================
# T5_15: TargetGalleryMinigame Lifecycle, Heat Suppression & 0-Orphan Disposal
# ==============================================================================

func _t5_15_target_gallery_zero_orphan() -> void:
	var cd: Node = _get_autoload(&"CampusDirector")
	if not _assert_not_null(cd, "CampusDirector autoload missing"):
		return
	var sb: Node3D = _get_sandbox()
	var tg: Node = _instantiate_script_node("res://missions/TargetGalleryMinigame.gd", sb)
	if tg == null:
		return
	await _step_frames(1)

	# 1. Start session -> heat suppression ON
	_assert_true(bool(tg.call(&"start_session", null, false, 30.0)), "start_session() must return true")
	_assert_true(bool(cd.get("weapon_discharge_heat_suppressed")), "start_session() must enable heat suppression")

	# 2. Double-start resets cleanly
	_assert_true(bool(tg.call(&"start_session", null, false, 30.0)), "Double start_session() must reset cleanly")
	var targets: Array = tg.call(&"get_active_targets") as Array
	_assert_ge(float(targets.size()), 2.0, "Wave 1 must spawn >= 2 active targets")

	# 3. B12: Score target 0 (weakpoint) & expire target 1 -> IMMEDIATE orphan delta MUST be 0!
	var orphans_pre: int = _get_orphan_count()
	var t0: Node3D = targets[0] as Node3D
	var t1: Node3D = targets[1] as Node3D
	t0.call(&"apply_weakpoint_damage", 100.0)
	t1.call(&"step_target", 10.0)
	var orphans_post_immediate: int = _get_orphan_count()

	_assert_eq(orphans_post_immediate - orphans_pre, 0,
		"B12: Target hit/expire must have 0 immediate detached orphan spike (got +%d)" % (orphans_post_immediate - orphans_pre))
	_assert_false(t0.visible, "B12: Scored target must hide immediately on same frame")
	_assert_false(t1.visible, "B12: Expired target must hide immediately on same frame")

	var st: Dictionary = tg.call(&"get_session_state") as Dictionary
	_assert_eq(int(st.get("bullseyes", 0)), 1, "Weakpoint hit must increment bullseyes")
	_assert_gt(float(int(st.get("score", 0))), 0.0, "Weakpoint hit must award points")

	# 4. cancel_session() restores heat suppression = false
	tg.call(&"cancel_session")
	_assert_false(bool(cd.get("weapon_discharge_heat_suppressed")), "cancel_session() must clear heat suppression")

	# 5. Premature queue_free() during active session restores heat suppression = false
	tg.call(&"start_session", null, false, 30.0)
	_assert_true(bool(cd.get("weapon_discharge_heat_suppressed")), "Second session must re-enable heat suppression")
	tg.queue_free()
	await _step_frames(2)
	_assert_false(bool(cd.get("weapon_discharge_heat_suppressed")), "Premature queue_free() must restore heat suppression=false")


# ==============================================================================
# T5_16: StuntJumpManager 6 Ramps, Unknown-ID Rejection & Bounds (B08)
# ==============================================================================

func _t5_16_stunt_jump_validation() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()
	var sjm: Node = _instantiate_script_node("res://missions/StuntJumpManager.gd", sb)
	if sjm == null:
		return
	await _step_frames(1)

	# 1. Exact 6 physical ramp nodes
	var ramps: Array = sjm.call(&"get_ramp_nodes") as Array
	_assert_eq(ramps.size(), 6, "StuntJumpManager must spawn exact 6 ramps")

	# 2. B08: 6 bogus unknown jump_ids MUST ALL fail with 0 Grit & 0 completed_ids pollution
	var grit_start: int = int(gs.get("grit_tokens"))
	for bi: int in range(6):
		var bogus_id: StringName = StringName("bogus_fake_jump_%d" % bi)
		var bres: Dictionary = sjm.call(&"evaluate_jump_completion", bogus_id, 55.0, 2.1, true, &"veh_turbo_gator", true) as Dictionary
		_assert_false(bool(bres.get("passed", true)), "B08: Bogus jump_id '%s' must be rejected" % String(bogus_id))
		_assert_eq(int(bres.get("reward_grit", -1)), 0, "B08: Bogus jump_id must award 0 Grit")

	_assert_eq(int(gs.get("grit_tokens")), grit_start, "B08: Bogus jump IDs must not change Grit tokens")
	var sum_bogus: Dictionary = sjm.call(&"get_progress_summary") as Dictionary
	_assert_eq(int(sum_bogus.get("completed_count", -1)), 0, "B08: Bogus IDs must not pollute completed_count")

	# 3. Boundary failures on canonical ID
	var first_id: StringName = &"stunt_01_mitch_daniels"
	_assert_false(bool((sjm.call(&"evaluate_jump_completion", first_id, 5.0, 1.0, true) as Dictionary).get("passed", true)),
		"Short distance (5m) must fail")
	_assert_false(bool((sjm.call(&"evaluate_jump_completion", first_id, 25.0, 0.2, true) as Dictionary).get("passed", true)),
		"Short air time (0.2s) must fail")
	_assert_false(bool((sjm.call(&"evaluate_jump_completion", first_id, 25.0, 1.0, false) as Dictionary).get("passed", true)),
		"Inverted landing must fail")
	_assert_false(bool((sjm.call(&"evaluate_jump_completion", first_id, NAN, 1.0, true) as Dictionary).get("passed", true)),
		"NaN distance must fail")
	_assert_false(bool((sjm.call(&"evaluate_jump_completion", first_id, INF, 1.0, true) as Dictionary).get("passed", true)),
		"INF distance must fail")
	_assert_false(bool((sjm.call(&"evaluate_jump_completion", first_id, 25.0, NAN, true) as Dictionary).get("passed", true)),
		"NaN air_time must fail")

	# 4. B08 part 2: STATE_ARMED non-finite velocity resets cleanly to STATE_IDLE
	var dummy_veh := RigidBody3D.new()
	dummy_veh.name = "DummyStuntVeh"
	sb.add_child(dummy_veh)
	dummy_veh.linear_velocity = Vector3(NAN, 5.0, 0.0)
	sjm.set("_tracked_vehicle", dummy_veh)
	sjm.set("_state", 1) # STATE_ARMED
	sjm.set("_armed_jump_id", first_id)
	sjm.set("_arm_timer", 1.0)
	sjm.call(&"_physics_process", 0.016)
	_assert_eq(int(sjm.get("_state")), 0, "B08: STATE_ARMED with non-finite velocity must reset to STATE_IDLE (0)")
	sjm.call(&"reset_runtime_tracking")
	dummy_veh.queue_free()

	# 5. All 6 canonical JUMP_SPECS IDs award exact 6*250 + 750 = 2250 Grit & master bonus paid once
	var defs: Array = sjm.call(&"get_jump_definitions") as Array
	_assert_eq(defs.size(), 6, "JUMP_SPECS must contain 6 definitions")
	for d_var: Variant in defs:
		var spec: Dictionary = d_var as Dictionary
		var jid: StringName = spec["id"] as StringName
		var cres: Dictionary = sjm.call(&"evaluate_jump_completion", jid, 28.0, 1.1, true, &"veh_pupd_interceptor", true) as Dictionary
		_assert_true(bool(cres.get("passed", false)), "Canonical jump '%s' must pass" % String(jid))

	var grit_after_6: int = int(gs.get("grit_tokens"))
	_assert_eq(grit_after_6 - grit_start, 2250, "6 canonical clears + master bonus must award exact 2250 Grit")

	# Re-clearing jump 1 at same distance must award 0 extra Grit (master bonus paid once)
	var repeat_res: Dictionary = sjm.call(&"evaluate_jump_completion", first_id, 28.0, 1.1, true, &"veh_pupd_interceptor", true) as Dictionary
	_assert_eq(int(repeat_res.get("reward_grit", -1)), 0, "Repeat jump without new record must award 0 Grit")
	_assert_false(bool(repeat_res.get("master_bonus_awarded", true)), "Master bonus must not pay twice")


# ==============================================================================
# T5_17: MenusOverlay Activities Tab & GPS Waypoint Pin/Clear Sync
# ==============================================================================

func _t5_17_menus_overlay_activities_gps() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()
	var mo: Node = _instantiate_script_node("res://ui/MenusOverlay.gd", sb)
	if mo == null:
		return
	await _step_frames(1)

	# 1. Open activities with empty side_activity_records
	gs.set("side_activity_records", {})
	mo.call(&"open_activities")
	await _step_frames(1)

	# 2. Open activities with populated side_activity_records
	gs.set("side_activity_records", {
		"stunt_jumps": {"completed_ids": ["stunt_01_mitch_daniels"], "completed_count": 1, "total_jumps": 6, "longest_jump_m": 32.5},
		"minigame_boilermaker_trivia": {"plays": 2, "best_score": 1900, "best_medal": "gold", "best_streak": 8},
	})
	mo.call(&"open_activities")
	await _step_frames(1)

	# 3. GPS waypoint pin & clear sync to GameState
	var target_pos := Vector3(138.0, 0.0, 355.0)
	mo.call(&"pin_activity_waypoint", target_pos, "StuntRamp_01")
	_assert_true(bool(gs.get("custom_waypoint_active")), "pin_activity_waypoint must activate GameState.custom_waypoint_active")
	var wp_pos: Vector3 = gs.get("custom_waypoint_pos") as Vector3
	_assert_true(wp_pos.distance_to(target_pos) < 0.05, "GameState.custom_waypoint_pos mismatch")
	_assert_eq(str(gs.get("custom_waypoint_label")), "StuntRamp_01", "GameState.custom_waypoint_label mismatch")

	mo.call(&"clear_activity_waypoint")
	_assert_false(bool(gs.get("custom_waypoint_active")), "clear_activity_waypoint must clear GameState.custom_waypoint_active")

	mo.call(&"close_all")
	_assert_false(get_tree().paused, "MenusOverlay.close_all() must leave SceneTree unpaused")


# ==============================================================================
# T5_18: GameState & CampusDirector NaN-Sticky Recovery, Bounds & Curse (B09)
# ==============================================================================

func _t5_18_gamestate_and_director_nan_recovery() -> void:
	var gs: Node = _get_autoload(&"GameState")
	var cd: Node = _get_autoload(&"CampusDirector")
	if not _assert_not_null(gs, "GameState missing") or not _assert_not_null(cd, "CampusDirector missing"):
		return

	# 1. B09: GameState NaN-sticky recovery across all 5 mutators
	gs.set("hp", NAN)
	gs.set("armor", NAN)
	gs.call(&"heal_player", 25.0, 30.0)
	_assert_eq(float(gs.get("hp")), 25.0, "B09: heal_player must recover NaN hp to 25.0")
	_assert_eq(float(gs.get("armor")), 30.0, "B09: heal_player must recover NaN armor to 30.0")

	gs.set("hp", NAN)
	gs.set("armor", NAN)
	gs.call(&"apply_player_damage", 10.0)
	_assert_finite_float(float(gs.get("hp")), "B09: apply_player_damage must recover NaN hp")
	_assert_finite_float(float(gs.get("armor")), "B09: apply_player_damage must recover NaN armor")
	_assert_eq(float(gs.get("hp")), 0.0, "B09: apply_player_damage from NaN hp should clamp to 0.0")

	gs.set("cyber_ram", NAN)
	gs.call(&"restore_cyber_ram", 4.0)
	_assert_eq(float(gs.get("cyber_ram")), 4.0, "B09: restore_cyber_ram must recover NaN cyber_ram to 4.0")

	gs.set("cyber_ram", NAN)
	var spent: bool = bool(gs.call(&"consume_cyber_ram", 2.0))
	_assert_false(spent, "B09: consume_cyber_ram from NaN must return false")
	_assert_eq(float(gs.get("cyber_ram")), 0.0, "B09: consume_cyber_ram must sanitize NaN cyber_ram to 0.0")

	gs.set("heat_score", NAN)
	gs.call(&"add_heat_score", 120.0)
	_assert_eq(float(gs.get("heat_score")), 120.0, "B09: add_heat_score must recover NaN heat_score to 120.0")

	# 2. B09: CampusDirector.add_heat recovery from NaN GameState.heat_score
	gs.set("heat_score", NAN)
	cd.call(&"add_heat", 80.0)
	_assert_eq(float(gs.get("heat_score")), 80.0, "B09: CampusDirector.add_heat must recover NaN heat_score to 80.0")

	# 3. CampusDirector heat bounds & curse toggle
	cd.call(&"clear_heat")
	cd.call(&"add_heat", NAN)
	_assert_eq(float(cd.call(&"get_heat_score")), 0.0, "add_heat(NAN) must leave heat at 0.0")
	cd.call(&"add_heat", INF)
	_assert_eq(float(cd.call(&"get_heat_score")), 0.0, "add_heat(INF) must leave heat at 0.0")
	cd.call(&"add_heat", -500.0)
	_assert_eq(float(cd.call(&"get_heat_score")), 0.0, "add_heat(-500) must clamp to 0.0")
	cd.call(&"add_heat", 99999.0)
	_assert_eq(float(cd.call(&"get_heat_score")), 1000.0, "add_heat(99999) must clamp to 1000.0")
	_assert_eq(int(cd.call(&"get_heat_stars")), 5, "1000.0 heat must map to 5 stars")
	cd.call(&"clear_heat")
	_assert_eq(float(cd.call(&"get_heat_score")), 0.0, "clear_heat() must reset heat to 0.0")

	cd.call(&"set_curse_disabled", true)
	_assert_true(bool(cd.call(&"is_curse_disabled")), "set_curse_disabled(true) failed")
	cd.call(&"set_curse_enabled", true)
	_assert_false(bool(cd.call(&"is_curse_disabled")), "set_curse_enabled(true) failed")


# ==============================================================================
# T5_19: SaveManager Corrupt JSON, Wrong Types, Invalid Slots & Legacy Compat
# ==============================================================================

func _t5_19_save_manager_corrupt_and_legacy() -> void:
	var sm: Node = _get_autoload(&"SaveManager")
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(sm, "SaveManager missing") or not _assert_not_null(gs, "GameState missing"):
		return

	# Snapshot pre-existing slot 0 bytes so ZERO leftover save files ever remain
	var slot_user_path: String = "user://save_slot_0.json"
	var slot_abs_path: String = ProjectSettings.globalize_path(slot_user_path)
	var had_original: bool = FileAccess.file_exists(slot_abs_path)
	var original_bytes := PackedByteArray()
	if had_original:
		original_bytes = FileAccess.get_file_as_bytes(slot_abs_path)

	# 1. Invalid slots rejected
	_assert_true(int(sm.call(&"load_slot", -1)) != OK, "load_slot(-1) must fail")
	_assert_true(int(sm.call(&"load_slot", 999)) != OK, "load_slot(999) must fail")
	_assert_true(int(sm.call(&"save_slot", -1)) != OK, "save_slot(-1) must fail")
	_assert_true(int(sm.call(&"save_slot", 999)) != OK, "save_slot(999) must fail")

	# 2. All 5 corrupt / wrong-top-level JSON payloads rejected with 0 crashes
	var bad_payloads: Array[String] = ["{truncated", "[]", "\"just_a_string\"", "12345", "null"]
	for payload: String in bad_payloads:
		var wf: FileAccess = FileAccess.open(slot_abs_path, FileAccess.WRITE)
		if _assert_not_null(wf, "Failed to write corrupt test payload to %s" % slot_abs_path):
			wf.store_string(payload)
			wf.flush()
			wf.close()
			var lerr: int = int(sm.call(&"load_slot", 0))
			_assert_true(lerr != OK, "SaveManager.load_slot(0) must reject bad payload: %s" % payload)

	# 3. Legacy pre-M_CONTENT_NPCS save (missing side_activity_records) loads cleanly
	gs.call(&"reset_for_campaign")
	gs.call(&"set_health", 77.0, 50.0)
	gs.set("grit_tokens", 1234)
	var save_err: int = int(sm.call(&"save_slot", 0))
	if _assert_eq(save_err, OK, "Baseline SaveManager.save_slot(0) failed"):
		var raw_text: String = FileAccess.get_file_as_string(slot_abs_path)
		var parser := JSON.new()
		if _assert_eq(parser.parse(raw_text), OK, "Saved JSON failed to parse"):
			var env_dict: Dictionary = parser.data as Dictionary
			var gs_dict: Dictionary = env_dict.get("game_state", {}) as Dictionary
			gs_dict.erase("side_activity_records")
			gs_dict["hp"] = 77.0
			gs_dict["grit_tokens"] = 1234
			env_dict["game_state"] = gs_dict
			var lwf: FileAccess = FileAccess.open(slot_abs_path, FileAccess.WRITE)
			if lwf != null:
				lwf.store_string(JSON.stringify(env_dict, "  "))
				lwf.flush()
				lwf.close()

			gs.call(&"reset_for_campaign")
			gs.set("grit_tokens", 0)
			var leg_err: int = int(sm.call(&"load_slot", 0))
			_assert_eq(leg_err, OK, "Legacy save missing side_activity_records must load with OK")
			_assert_eq(float(gs.get("hp")), 77.0, "Legacy save must restore hp=77.0")
			_assert_eq(int(gs.get("grit_tokens")), 1234, "Legacy save must restore grit_tokens=1234")
			_assert_true(gs.get("side_activity_records") is Dictionary,
				"Legacy save must initialize side_activity_records as Dictionary")

	# Strict slot hygiene restore / delete
	if had_original:
		var rf: FileAccess = FileAccess.open(slot_abs_path, FileAccess.WRITE)
		if rf != null:
			rf.store_buffer(original_bytes)
			rf.flush()
			rf.close()
	else:
		if FileAccess.file_exists(slot_abs_path):
			DirAccess.remove_absolute(slot_abs_path)
		var tmp_abs: String = slot_abs_path + ".tmp"
		if FileAccess.file_exists(tmp_abs):
			DirAccess.remove_absolute(tmp_abs)


# ==============================================================================
# T5_20: MissionManager Strict Sequential Gating M01-M06 & Rapid Lifecycle
# ==============================================================================

func _t5_20_mission_manager_gating_lifecycle() -> void:
	var mm: Node = _get_autoload(&"MissionManager")
	var gs: Node = _get_autoload(&"GameState")
	var schemas_scr: Script = _load_script("res://core/Schemas.gd")
	if not _assert_not_null(mm, "MissionManager missing") or not _assert_not_null(gs, "GameState missing") or schemas_scr == null:
		return

	gs.call(&"reset_for_campaign")
	mm.call(&"reset_campaign")

	var gated_ids: Array[StringName] = [
		schemas_scr.get("MISSION_M02") as StringName,
		schemas_scr.get("MISSION_M03") as StringName,
		schemas_scr.get("MISSION_M04") as StringName,
		schemas_scr.get("MISSION_M05") as StringName,
		schemas_scr.get("MISSION_M06") as StringName,
	]
	for mid: StringName in gated_ids:
		_assert_false(bool(mm.call(&"start_mission", mid)),
			"MissionManager must reject out-of-order start for '%s'" % String(mid))

	var m01: StringName = schemas_scr.get("MISSION_M01") as StringName
	_assert_true(bool(mm.call(&"start_mission", m01)), "MissionManager must start M01 cleanly")
	mm.call(&"abort_mission")
	_assert_true(bool(mm.call(&"start_mission", m01)), "Rapid restart of M01 after abort must succeed")
	mm.call(&"fail_mission", "tier5_adversarial_fail")
	_assert_true(bool(mm.call(&"start_mission", m01)), "Rapid restart of M01 after fail must succeed")
	mm.call(&"abort_mission")

	_assert_eq(mm.call(&"get_current_mission_id"), &"", "Active mission ID must be empty after abort")
	_assert_eq(mm.get("_active_controller"), null, "No dangling _active_controller after abort")


# ==============================================================================
# T5_21: Combat & Boss (EnemyBase / PeteOmegaBoss / Player) Non-Finite Resilience
# ==============================================================================

func _t5_21_combat_boss_player_non_finite() -> void:
	var sb: Node3D = _get_sandbox()
	var enemy: Node = _instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sb)
	var boss: Node = _instantiate_scene("res://entities/enemies/PeteOmegaBoss.tscn", sb)
	var player: Node = _instantiate_scene("res://entities/player/Player.tscn", sb)
	await _step_frames(1)

	var actors: Array[Node] = [enemy, boss, player]
	for actor: Node in actors:
		if actor == null:
			continue
		if actor.has_method(&"apply_damage"):
			actor.call(&"apply_damage", NAN, Vector3(NAN, INF, 0.0))
			actor.call(&"apply_damage", INF, Vector3.ZERO)
			actor.call(&"apply_damage", -50.0, Vector3.ZERO)
		if actor.has_method(&"apply_cryo"):
			actor.call(&"apply_cryo", NAN)
			actor.call(&"apply_cryo", INF)
		if actor.has_method(&"apply_emp"):
			actor.call(&"apply_emp", NAN, INF)
			actor.call(&"apply_emp", INF, NAN)
		if actor.has_method(&"_physics_process"):
			actor.call(&"_physics_process", NAN)
			actor.call(&"_physics_process", INF)
		if "hp" in actor:
			_assert_finite_float(float(actor.get("hp")), "%s.hp must remain finite" % actor.name)
		if "current_hp" in actor:
			_assert_finite_float(float(actor.get("current_hp")), "%s.current_hp must remain finite" % actor.name)
		if actor is Node3D:
			_assert_finite_xform((actor as Node3D).transform, "%s transform must remain finite" % actor.name)


# ==============================================================================
# T5_22: Full MainWorld & ProfessorWittAdvisor Teardown Parity (B13)
# ==============================================================================

func _t5_22_mainworld_and_witt_advisor_teardown() -> void:
	var witt: Node = _get_autoload(&"ProfessorWittAdvisor")
	if not _assert_not_null(witt, "ProfessorWittAdvisor missing"):
		return

	# 1. Full MainWorld load + free -> 0 EventBus leaks, 0 orphan nodes
	var sb: Node3D = _get_sandbox()
	var eb_pre: int = _count_event_bus_connections()
	var orph_pre: int = _get_orphan_count()

	var mw: Node = _instantiate_scene("res://world/MainWorld.tscn", sb)
	if mw != null:
		await _step_frames(2)
		mw.queue_free()
		await _step_frames(3)

	var eb_post: int = _count_event_bus_connections()
	var orph_post: int = _get_orphan_count()
	_assert_eq(eb_post, eb_pre, "MainWorld.tscn teardown leaked EventBus connections (before=%d after=%d)" % [eb_pre, eb_post])
	_assert_true(orph_post <= orph_pre, "MainWorld.tscn teardown leaked orphan nodes (before=%d after=%d)" % [orph_pre, orph_post])

	# 2. B13: ProfessorWittAdvisor._exit_tree() cleanly disconnects all 7 EventBus listeners
	var witt_conns_before: int = _count_event_bus_connections_for_target(witt)
	_assert_eq(witt_conns_before, 7, "ProfessorWittAdvisor must hold exact 7 EventBus listeners before teardown")

	witt.call(&"_exit_tree")
	var witt_conns_after: int = _count_event_bus_connections_for_target(witt)
	_assert_eq(witt_conns_after, 0, "B13: ProfessorWittAdvisor._exit_tree() must disconnect all 7 EventBus listeners")

	# Restore ProfessorWittAdvisor cleanly so runtime stays healthy
	witt.call(&"_connect_event_bus")
	witt.call(&"_prewarm_media_caches")
	var witt_conns_restored: int = _count_event_bus_connections_for_target(witt)
	_assert_eq(witt_conns_restored, 7, "ProfessorWittAdvisor._connect_event_bus() must restore all 7 EventBus listeners")


# ==============================================================================
# T5_23: Minigame Unloaded/Reset & Timeout Edge Guards (B14, B15)
# ==============================================================================

func _t5_23_minigame_unloaded_reset_timeout_edges() -> void:
	var sb: Node3D = _get_sandbox()

	# 1. B14: CircuitOverclockMinigame unloaded apply_known_solution() -> reset_board()
	var co: Node = _instantiate_script_node("res://ui/minigames/CircuitOverclockMinigame.gd", sb)
	if co != null:
		await _step_frames(1)
		var sol_var: Variant = co.call(&"apply_known_solution")
		if _assert_true(sol_var is Dictionary, "B14: Unloaded apply_known_solution() must return Dictionary"):
			_assert_true(bool((sol_var as Dictionary).get("all_loads_locked", false)),
				"B14: Unloaded apply_known_solution() must lock KCL loads")
		var init_rots_var: Variant = co.get("_initial_rotations")
		_assert_true(init_rots_var is Array and not (init_rots_var as Array).is_empty(),
			"B14: Unloaded apply_known_solution() must populate _initial_rotations")

		var rst_var: Variant = co.call(&"reset_board")
		_assert_true(rst_var is Dictionary, "B14: reset_board() after unloaded apply_known_solution() must return Dictionary with 0 OOB errors")
		_assert_false(bool(co.get("_finished")), "B14: reset_board() must clear _finished")

		# Jagged _tiles row safety
		var jagged_tiles: Array = [[]]
		co.set("_tiles", jagged_tiles)
		var jag_rot: Variant = co.call(&"rotate_tile", 0, 0, 1)
		_assert_true(jag_rot is Dictionary, "B14: rotate_tile(0, 0) on jagged _tiles must return Dictionary safely")
		var jag_rst: Variant = co.call(&"reset_board")
		_assert_true(jag_rst is Dictionary, "B14: reset_board() on jagged _tiles must return Dictionary safely")

		# queue_free() mid-round while pause_tree=true must unpause SceneTree
		co.call(&"open_minigame", {"board": 1, "seed": 301, "pause_tree": true})
		_assert_true(get_tree().paused, "CircuitOverclock open_minigame(pause_tree=true) must pause SceneTree")
		co.queue_free()
		await _step_frames(2)
		_assert_false(get_tree().paused, "CircuitOverclock queue_free() while paused must restore SceneTree.paused=false")

	# 2. B15: BoilermakerTriviaMinigame unloaded open_modal(false) + _process() timeout
	var bt: Node = _instantiate_script_node("res://ui/minigames/BoilermakerTriviaMinigame.gd", sb)
	if bt != null:
		await _step_frames(1)
		bt.call(&"open_modal", false)
		bt.set("_time_remaining", 0.01)
		bt.call(&"_process", 0.05)
		bt.call(&"_handle_timeout")
		_assert_false(bool(bt.get("_finished")), "B15: Unloaded BoilermakerTrivia timeout tick must return cleanly without finishing")

		# question_count=0 must clamp cleanly to >= 1
		bt.call(&"open_minigame", {"question_count": 0, "seed": 401, "pause_tree": false})
		var snap_var: Variant = bt.call(&"get_state_snapshot")
		if _assert_true(snap_var is Dictionary, "BoilermakerTrivia get_state_snapshot() must return Dictionary"):
			_assert_ge(float(int((snap_var as Dictionary).get("question_total", 0))), 1.0,
				"BoilermakerTrivia open_minigame(question_count=0) must clamp question_total >= 1")
		bt.call(&"close_modal")

		# queue_free() mid-round while pause_tree=true must unpause SceneTree
		bt.call(&"open_minigame", {"question_count": 5, "seed": 402, "pause_tree": true})
		_assert_true(get_tree().paused, "BoilermakerTrivia open_minigame(pause_tree=true) must pause SceneTree")
		bt.queue_free()
		await _step_frames(2)
		_assert_false(get_tree().paused, "BoilermakerTrivia queue_free() while paused must restore SceneTree.paused=false")

	# 3. BoilerKeyBreachMinigame unloaded open_modal(false) + duo push + timeout + double close
	var bk: Node = _instantiate_script_node("res://ui/minigames/BoilerKeyBreachMinigame.gd", sb)
	if bk != null:
		await _step_frames(1)
		bk.call(&"open_modal", false)
		bk.call(&"trigger_duo_push", true)
		bk.call(&"trigger_duo_push", false)
		bk.set("_time_remaining", 0.01)
		bk.call(&"_process", 0.05)
		bk.call(&"close_modal")
		bk.call(&"close_modal")
		_assert_false((bk as CanvasItem).visible, "BoilerKeyBreach double close_modal() must leave modal hidden")


# ==============================================================================
# T5_24: CampusDirector NaN/INF Heat & TargetGallery Post-Expire Guard (B16/B17)
# ==============================================================================

func _t5_24_director_nan_heat_and_target_gallery_post_expire() -> void:
	var gs: Node = _get_autoload(&"GameState")
	var cd: Node = _get_autoload(&"CampusDirector")
	if not _assert_not_null(gs, "GameState missing") or not _assert_not_null(cd, "CampusDirector missing"):
		return

	# 1. B16: CampusDirector.step_heat_decay() self-heals NAN, INF, -INF heat_score
	gs.set("heat_score", NAN)
	cd.call(&"step_heat_decay", 1.0)
	_assert_finite_float(float(gs.get("heat_score")), "B16: step_heat_decay() must heal GameState.heat_score from NAN")
	_assert_eq(float(gs.get("heat_score")), 0.0, "B16: step_heat_decay() must reset NAN heat_score to 0.0")

	gs.set("heat_score", INF)
	cd.call(&"step_heat_decay", 1.0)
	_assert_finite_float(float(gs.get("heat_score")), "B16: step_heat_decay() must heal GameState.heat_score from INF")
	_assert_eq(float(gs.get("heat_score")), 0.0, "B16: step_heat_decay() must reset INF heat_score to 0.0")

	gs.set("heat_score", -INF)
	cd.call(&"step_heat_decay", 1.0)
	_assert_eq(float(gs.get("heat_score")), 0.0, "B16: step_heat_decay() must reset -INF heat_score to 0.0")

	# B16: Panopticon locked step_simulation() recovers from NAN heat_score & adds positive finite heat
	cd.call(&"reset_director")
	cd.call(&"update_player_position", Vector3(20.0, 0.0, 20.0))
	gs.set("heat_score", NAN)
	cd.set("_is_panopticon_tracking", true)
	cd.set("_panopticon_lock_progress", 1.0)
	cd.set("_last_external_panopticon_heat_sec", -10.0)
	cd.call(&"step_simulation", 0.1)
	var pano_heat: float = float(gs.get("heat_score"))
	_assert_finite_float(pano_heat, "B16: Panopticon locked step_simulation() must heal NAN heat_score")
	_assert_gt(pano_heat, 0.0, "B16: Panopticon locked step_simulation() must accumulate positive finite heat")
	cd.call(&"reset_director")

	# 2. B17: TargetGalleryMinigame same-frame damage on expired target & step_target(NAN)
	var sb: Node3D = _get_sandbox()
	var tg: Node = _instantiate_script_node("res://missions/TargetGalleryMinigame.gd", sb)
	if tg == null:
		return
	await _step_frames(1)

	var hit_counter: Dictionary = {"count": 0}
	var hit_cb: Callable = func(_pts: int, _is_bull: bool, _streak: int, _tot: int) -> void:
		hit_counter["count"] = int(hit_counter["count"]) + 1
	tg.connect(&"target_hit", hit_cb)

	_assert_true(bool(tg.call(&"start_session", null, false, 30.0)), "TargetGallery start_session() failed")
	var targets: Array = tg.call(&"get_active_targets") as Array
	if _assert_ge(float(targets.size()), 2.0, "TargetGallery must spawn >= 2 active targets"):
		var t0: Node3D = targets[0] as Node3D
		var t1: Node3D = targets[1] as Node3D

		# Expire t1 and immediately strike it on the EXACT same frame before queue_free() flushes
		t1.call(&"step_target", 10.0)
		var dmg_wp: float = float(t1.call(&"apply_weakpoint_damage", 100.0))
		var dmg_body: float = float(t1.call(&"apply_damage", 100.0))
		_assert_eq(dmg_wp, 0.0, "B17: Same-frame apply_weakpoint_damage on expired target must return 0.0")
		_assert_eq(dmg_body, 0.0, "B17: Same-frame apply_damage on expired target must return 0.0")

		var st: Dictionary = tg.call(&"get_session_state") as Dictionary
		_assert_eq(int(st.get("score", -1)), 0, "B17: Expired target damage must not increase score")
		_assert_eq(int(st.get("hits", -1)), 0, "B17: Expired target damage must not increase hits")
		_assert_eq(int(st.get("bullseyes", -1)), 0, "B17: Expired target damage must not increase bullseyes")
		_assert_eq(int(hit_counter["count"]), 0, "B17: Expired target damage must emit 0 target_hit signals")

		# step_target(NAN/INF/negative) must never poison elapsed or position
		t0.call(&"step_target", NAN)
		t0.call(&"step_target", INF)
		t0.call(&"step_target", -5.0)
		_assert_finite_float(float(t0.get("elapsed")), "B17: step_target(NAN/INF) poisoned target elapsed")
		_assert_finite_vec3(t0.position, "B17: step_target(NAN/INF) poisoned target position")

	if tg.is_connected(&"target_hit", hit_cb):
		tg.disconnect(&"target_hit", hit_cb)
	tg.call(&"cancel_session")


# ==============================================================================
# T5_25: Non-Finite Boss HP Immunity Across Crowd/Audio/HUD & 2nd Boss (B18)
# ==============================================================================

func _t5_25_non_finite_boss_hp_immunity_and_second_encounter() -> void:
	var bus: Node = _get_autoload(&"EventBus")
	var audio: Node = _get_autoload(&"AudioSynthesizer")
	if not _assert_not_null(bus, "EventBus missing") or not _assert_not_null(audio, "AudioSynthesizer missing"):
		return

	var sb: Node3D = _get_sandbox()
	var pcm: Node = _instantiate_script_node("res://world/PedestrianCrowdManager.gd", sb)
	var hud: Node = _instantiate_scene("res://ui/HUD.tscn", sb)
	if pcm == null or hud == null:
		return
	await _step_frames(1)

	var pos_var: Variant = pcm.get("_positions")
	if _assert_true(pos_var is PackedVector3Array and (pos_var as PackedVector3Array).size() > 0,
			"PedestrianCrowdManager must have crowd positions"):
		var pos_arr: PackedVector3Array = pos_var as PackedVector3Array
		pos_arr[0] = Vector3(16.0, 0.02, 16.0)
		pcm.set("_positions", pos_arr)

	# 1. Start live Phase-3 PETE-OMEGA boss encounter
	bus.emit_signal(&"boss_health_changed", "PETE-OMEGA", 4200.0, 4200.0, 800.0, 800.0, 3)
	var boss_panel_var: Variant = hud.get("_boss_panel")
	_assert_true(bool(pcm.get("_boss_arena_evac_active")), "Live boss must activate PedestrianCrowdManager._boss_arena_evac_active")
	_assert_eq(int(audio.get("_boss_intensity_floor")), 3, "Live Phase-3 boss must set AudioSynthesizer._boss_intensity_floor=3")
	if _assert_true(boss_panel_var is Control, "HUDController._boss_panel missing"):
		_assert_true((boss_panel_var as Control).visible, "Live boss must show HUDController._boss_panel")

	# 2. B18: Inject NAN, INF, -INF boss hp -> all 3 listeners must preserve live boss state
	var bad_hps: Array[float] = [NAN, INF, -INF]
	for bad_hp: float in bad_hps:
		bus.emit_signal(&"boss_health_changed", "PETE-OMEGA", bad_hp, 4200.0, 800.0, 800.0, 3)
		_assert_true(bool(pcm.get("_boss_arena_evac_active")),
			"B18: PedestrianCrowdManager cancelled live boss evac on hp=%s" % str(bad_hp))
		_assert_eq(int(audio.get("_boss_intensity_floor")), 3,
			"B18: AudioSynthesizer dropped boss music floor on hp=%s" % str(bad_hp))
		if boss_panel_var is Control:
			_assert_true((boss_panel_var as Control).visible,
				"B18: HUDController hid live boss panel on hp=%s" % str(bad_hp))

	# 3. Real boss death (hp=0.0) at Heat 0 must clear all 3 cleanly
	bus.emit_signal(&"heat_level_changed", 0, 0.0)
	bus.emit_signal(&"boss_health_changed", "PETE-OMEGA", 0.0, 4200.0, 0.0, 800.0, 3)
	_assert_false(bool(pcm.get("_boss_arena_evac_active")), "Real boss death must clear _boss_arena_evac_active")
	_assert_eq(int(audio.get("_boss_intensity_floor")), 0, "Real boss death must reset _boss_intensity_floor=0")
	if boss_panel_var is Control:
		_assert_false((boss_panel_var as Control).visible, "Real boss death must hide _boss_panel")

	# 4. Second boss encounter after death at Heat 0 must re-evacuate arena agent into FLEE (2)
	var pos_arr2: PackedVector3Array = pcm.get("_positions") as PackedVector3Array
	pos_arr2[0] = Vector3(14.0, 0.02, 14.0)
	pcm.set("_positions", pos_arr2)
	bus.emit_signal(&"boss_health_changed", "PETE-OMEGA", 4200.0, 4200.0, 800.0, 800.0, 1)
	_assert_true(bool(pcm.get("_boss_arena_evac_active")), "Second boss encounter must re-activate _boss_arena_evac_active")
	var st2: PackedInt32Array = pcm.get("_states") as PackedInt32Array
	_assert_eq(int(st2[0]), 2, "Arena agent must re-enter AgentState.FLEE (2) on second boss encounter")

	# Restore clean defeated-boss state so AudioSynthesizer autoload stays at floor 0
	bus.emit_signal(&"boss_health_changed", "PETE-OMEGA", 0.0, 4200.0, 0.0, 800.0, 1)


# ==============================================================================
# T5_26: StoryAllyModal Freed-NPC Stale Callback & Builtin NaN-HP Resync (B19)
# ==============================================================================

func _t5_26_story_ally_modal_stale_callback_and_nan_resync() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()
	var elena: Node = _instantiate_scene("res://entities/interactables/StoryAllyNPC.tscn", sb)
	var modal: Node = _instantiate_script_node("res://ui/StoryAllyModal.gd", sb)
	if elena == null or modal == null:
		return
	elena.call(&"configure_ally", {"ally_id": &"elena_vance"})
	await _step_frames(1)

	# 1. B19: Open modal bound to Elena, free() Elena while modal is open, trigger actions 1 & 2
	var data: Dictionary = elena.call(&"build_modal_data", null) as Dictionary
	data["pause_tree"] = false
	modal.call(&"open_for_ally", data)

	gs.call(&"set_health", 60.0, 10.0)
	gs.call(&"set_cyber_ram", 1.0)
	elena.free()

	var r1: bool = bool(modal.call(&"trigger_action", 1))
	_assert_false(r1, "B19: trigger_action(1) on freed NPC stale callback must return false")
	_assert_eq(float(gs.get("armor")), 10.0, "B19: Freed NPC stale callback must grant 0 armor refill")
	_assert_eq(float(gs.get("cyber_ram")), 1.0, "B19: Freed NPC stale callback must grant 0 Cyber-RAM refill")
	var st_lbl_var: Variant = modal.get("_status_lbl")
	if st_lbl_var is Label:
		var st_txt1: String = (st_lbl_var as Label).text
		_assert_true(st_txt1.contains("ALLY UNAVAILABLE"),
			"B19: Stale callback must report ALLY UNAVAILABLE (got: %s)" % st_txt1)
		_assert_false(st_txt1.contains("RE-SYNC COMPLETE"),
			"B19: Stale callback must not report RE-SYNC COMPLETE")

	var r2: bool = bool(modal.call(&"trigger_action", 2))
	_assert_false(r2, "B19: trigger_action(2) launch_boilerkey_breach on freed NPC must return false")
	if st_lbl_var is Label:
		var st_txt2: String = (st_lbl_var as Label).text
		_assert_false(st_txt2.contains("INTEL LOGGED"),
			"B19: Stale launch action must NOT fall through to INTEL LOGGED (got: %s)" % st_txt2)
		_assert_true(st_txt2.contains("ALLY UNAVAILABLE"),
			"B19: Stale launch action must report ALLY UNAVAILABLE (got: %s)" % st_txt2)

	modal.call(&"close_modal")

	# 2. B19: Standalone builtin safehouse_resync with GameState.hp == NAN
	gs.set("hp", NAN)
	gs.set("armor", 10.0)
	gs.set("cyber_ram", 1.0)
	modal.call(&"open_for_ally", {"ally_id": &"elena_vance", "pause_tree": false})
	var builtin_ok: bool = bool(modal.call(&"trigger_action", 1))
	_assert_true(builtin_ok, "B19: Standalone builtin safehouse_resync must return true")
	_assert_finite_float(float(gs.get("hp")), "B19: Builtin safehouse_resync must sanitize NAN hp")
	_assert_eq(float(gs.get("armor")), float(gs.get("max_armor")),
		"B19: Builtin safehouse_resync must restore armor to max_armor even when hp was NAN")
	_assert_eq(float(gs.get("cyber_ram")), float(gs.get("max_cyber_ram")),
		"B19: Builtin safehouse_resync must restore cyber_ram to max_cyber_ram")
	modal.call(&"close_modal")

	# 3. Freeing open StoryAllyModal with pause_tree=true restores SceneTree.paused=false
	modal.call(&"open_for_ally", {"ally_id": &"elena_vance", "pause_tree": true})
	_assert_true(get_tree().paused, "StoryAllyModal open with pause_tree=true must pause SceneTree")
	modal.queue_free()
	await _step_frames(2)
	_assert_false(get_tree().paused, "Freeing open StoryAllyModal must restore SceneTree.paused=false")


# ==============================================================================
# T5_27: CyberDeck NaN/Off-Tree Target & Player Seated Vehicle Guards (B20/B21)
# ==============================================================================

func _t5_27_cyberdeck_and_player_seated_vehicle_guards() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()

	var player: Node = _instantiate_scene("res://entities/player/Player.tscn", sb)
	var enemy: Node = _instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sb)
	if player == null or enemy == null:
		return
	var p3d: Node3D = player as Node3D
	var e3d: Node3D = enemy as Node3D
	p3d.global_position = Vector3(0.0, 0.5, 0.0)
	e3d.global_position = Vector3(0.0, 0.5, -5.0)
	await _step_frames(1)

	# 1. B20: CyberDeckAbility rejects NaN target position, off-tree target, freed & null targets
	var deck: Node = player.get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/CyberDeckAbility")
	if _assert_not_null(deck, "Player.tscn missing CyberDeckAbility node"):
		gs.call(&"set_cyber_ram", float(gs.get("max_cyber_ram")))
		var ram_before: float = float(gs.get("cyber_ram"))

		e3d.global_position = Vector3(NAN, NAN, NAN)
		var nan_ok: bool = bool(deck.call(&"execute_quickhack", &"hack_short_circuit", e3d))
		_assert_false(nan_ok, "B20: execute_quickhack must reject enemy at Vector3(NAN,NAN,NAN)")
		_assert_eq(float(gs.get("cyber_ram")), ram_before, "B20: Rejected NaN target must spend 0 Cyber-RAM")

		# Restore finite transform before detaching so RenderingServer receives no NaN transform
		e3d.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, -5.0))
		sb.remove_child(e3d)
		var off_ok: bool = bool(deck.call(&"execute_quickhack", &"hack_short_circuit", e3d))
		_assert_false(off_ok, "B20: execute_quickhack must reject valid off-tree target with 0 C++ errors")
		_assert_eq(float(gs.get("cyber_ram")), ram_before, "B20: Rejected off-tree target must spend 0 Cyber-RAM")

		e3d.free()
		var freed_ok: bool = bool(deck.call(&"execute_quickhack", &"hack_short_circuit", e3d))
		_assert_false(freed_ok, "B20: execute_quickhack must reject freed target")
		var null_ok: bool = bool(deck.call(&"execute_quickhack", &"hack_short_circuit", null))
		_assert_false(null_ok, "B20: execute_quickhack must reject null target")
	else:
		e3d.queue_free()

	# 2. B21: PlayerController seated NaN vehicle & detached off-tree vehicle protection
	var veh: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sb)
	if veh == null:
		return
	var v3d: Node3D = veh as Node3D
	v3d.global_position = Vector3(5.0, 0.5, 0.0)
	p3d.global_position = Vector3(5.0, 0.5, 2.0)
	await _step_frames(1)

	var entered: bool = bool(player.call(&"enter_vehicle", v3d))
	_assert_true(entered, "PlayerController.enter_vehicle() must succeed")
	_assert_true(bool(player.get("_in_vehicle_seat")), "PlayerController must enter seated state")

	# Poison seated vehicle position to NAN -> PlayerController must keep finite global_position
	v3d.global_position = Vector3(NAN, NAN, NAN)
	player.call(&"_physics_process", 1.0 / 60.0)
	_assert_finite_vec3(p3d.global_position, "B21: Seated NaN vehicle poisoned PlayerController.global_position")
	_assert_finite_float(p3d.rotation.y, "B21: Seated NaN vehicle poisoned PlayerController.rotation.y")

	# Restore finite vehicle transform, then detach seated vehicle via remove_child() without freeing
	v3d.global_transform = Transform3D(Basis.IDENTITY, Vector3(5.0, 0.5, 0.0))
	sb.remove_child(v3d)
	player.call(&"_physics_process", 1.0 / 60.0)
	_assert_false(bool(player.get("_in_vehicle_seat")),
		"B21: Detached seated vehicle must restore PlayerController to on-foot state with 0 C++ errors")
	_assert_finite_vec3(p3d.global_position, "B21: Detached seated vehicle left non-finite player position")
	v3d.free()

	# Spawn fresh vehicle and stress rapid enter / [V] camera toggle / exit cycles
	var veh2: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sb)
	if veh2 != null:
		var v2_3d: Node3D = veh2 as Node3D
		v2_3d.global_transform = Transform3D(Basis.IDENTITY, Vector3(5.0, 0.5, 0.0))
		p3d.global_position = Vector3(5.0, 0.5, 2.0)
		await _step_frames(1)
		for _cycle: int in range(3):
			player.set("_vehicle_toggle_cooldown", 0.0)
			var ent_c: bool = bool(player.call(&"enter_vehicle", v2_3d))
			_assert_true(ent_c, "Rapid vehicle re-enter cycle failed")
			if v2_3d.has_method(&"toggle_camera_mode"):
				v2_3d.call(&"toggle_camera_mode")
				v2_3d.call(&"toggle_camera_mode")
			player.call(&"_physics_process", 1.0 / 60.0)
			player.set("_vehicle_toggle_cooldown", 0.0)
			var ext_c: bool = bool(player.call(&"exit_vehicle"))
			_assert_true(ext_c, "Rapid vehicle exit cycle failed")
			_assert_finite_vec3(p3d.global_position, "Rapid enter/exit/[V] spam left non-finite player position")


# ==============================================================================
# T5_28: Tampered Save Canonical Stunt Allowlist (B22) & Whole-System Resilience
# ==============================================================================

func _t5_28_tampered_save_stunt_allowlist_and_resilience() -> void:
	var sm: Node = _get_autoload(&"SaveManager")
	var gs: Node = _get_autoload(&"GameState")
	var mm: Node = _get_autoload(&"MissionManager")
	var cd: Node = _get_autoload(&"CampusDirector")
	var audio: Node = _get_autoload(&"AudioSynthesizer")
	var schemas_scr: Script = _load_script("res://core/Schemas.gd")
	if (
		not _assert_not_null(sm, "SaveManager missing")
		or not _assert_not_null(gs, "GameState missing")
		or not _assert_not_null(mm, "MissionManager missing")
		or not _assert_not_null(cd, "CampusDirector missing")
		or not _assert_not_null(audio, "AudioSynthesizer missing")
		or schemas_scr == null
	):
		return

	var sb: Node3D = _get_sandbox()

	# Snapshot pre-existing slot 0 bytes so ZERO leftover save files remain
	var slot_user_path: String = "user://save_slot_0.json"
	var slot_abs_path: String = ProjectSettings.globalize_path(slot_user_path)
	var had_original: bool = FileAccess.file_exists(slot_abs_path)
	var original_bytes := PackedByteArray()
	if had_original:
		original_bytes = FileAccess.get_file_as_bytes(slot_abs_path)

	# 1. B22: Tampered save payloads (1e350 overflow, wrong side_activity_records types, bogus stunt IDs)
	gs.call(&"reset_for_campaign")
	var base_save_err: int = int(sm.call(&"save_slot", 0))
	if _assert_eq(base_save_err, OK, "Baseline SaveManager.save_slot(0) failed in T5_28"):
		var raw_base: String = FileAccess.get_file_as_string(slot_abs_path)

		# 1a. 1e350 float overflow literal in valid save envelope must be rejected
		var overflow_json: String = raw_base.replace("\"hp\": 100", "\"hp\": 1e350")
		if overflow_json == raw_base:
			overflow_json = raw_base.replace("\"hp\":100", "\"hp\":1e350")
		var wf_ov: FileAccess = FileAccess.open(slot_abs_path, FileAccess.WRITE)
		if wf_ov != null:
			wf_ov.store_string(overflow_json)
			wf_ov.flush()
			wf_ov.close()
		var ov_err: int = int(sm.call(&"load_slot", 0))
		_assert_true(ov_err != OK, "SaveManager must reject 1e350 float overflow payload")

		# 1b. Corrupt side_activity_records types ([], null, "bad", 42) coerced cleanly to {}
		var base_parser := JSON.new()
		if _assert_eq(base_parser.parse(raw_base), OK, "Baseline saved JSON failed to parse"):
			var bad_sar_vals: Array = [[], null, "bad", 42]
			for bad_val: Variant in bad_sar_vals:
				var env_bad: Dictionary = (base_parser.data as Dictionary).duplicate(true)
				var gs_bad: Dictionary = env_bad.get("game_state", {}) as Dictionary
				gs_bad["side_activity_records"] = bad_val
				env_bad["game_state"] = gs_bad
				var wf_b: FileAccess = FileAccess.open(slot_abs_path, FileAccess.WRITE)
				if wf_b != null:
					wf_b.store_string(JSON.stringify(env_bad, "  "))
					wf_b.flush()
					wf_b.close()
				_assert_eq(int(sm.call(&"load_slot", 0)), OK,
					"Corrupt side_activity_records type (%s) must load cleanly" % str(bad_val))
				var loaded_sar: Variant = gs.get("side_activity_records")
				_assert_true(loaded_sar is Dictionary and (loaded_sar as Dictionary).is_empty(),
					"Corrupt side_activity_records (%s) must coerce to empty Dictionary" % str(bad_val))

			# 1c. B22: 5 bogus stunt IDs + negative stats -> bogus IDs stripped, stats >= 0, 0/6 UI, +250 Grit only
			var env_tamper: Dictionary = (base_parser.data as Dictionary).duplicate(true)
			var gs_tamper: Dictionary = env_tamper.get("game_state", {}) as Dictionary
			gs_tamper["hp"] = -50.0
			gs_tamper["armor"] = -20.0
			gs_tamper["grit_tokens"] = -100
			gs_tamper["heat_score"] = -40.0
			gs_tamper["side_activity_records"] = {
				"stunt_jumps": {
					"completed_ids": ["bogus_1", "bogus_2", "bogus_3", "bogus_4", "bogus_5"],
					"completed_count": 5,
					"total_jumps": 6,
					"master_bonus_paid": false,
					"best_distances": {"bogus_1": 99.0, "bogus_2": 88.0},
					"longest_jump_m": 0.0,
					"total_landings": 5,
				},
			}
			env_tamper["game_state"] = gs_tamper
			var wf_t: FileAccess = FileAccess.open(slot_abs_path, FileAccess.WRITE)
			if wf_t != null:
				wf_t.store_string(JSON.stringify(env_tamper, "  "))
				wf_t.flush()
				wf_t.close()

			_assert_eq(int(sm.call(&"load_slot", 0)), OK, "B22: Tampered stunt-jump save must load safely")
			_assert_ge(float(gs.get("hp")), 0.0, "Negative hp in save must clamp >= 0")
			_assert_ge(float(gs.get("armor")), 0.0, "Negative armor in save must clamp >= 0")
			_assert_ge(float(int(gs.get("grit_tokens"))), 0.0, "Negative grit_tokens in save must clamp >= 0")
			_assert_ge(float(gs.get("heat_score")), 0.0, "Negative heat_score in save must clamp >= 0")

			var sum_after: Dictionary = gs.call(&"get_stunt_jump_summary") as Dictionary
			_assert_eq(int(sum_after.get("completed_count", -1)), 0,
				"B22: Bogus stunt IDs must be stripped so completed_count == 0")
			_assert_true((sum_after.get("completed_ids", []) as Array).is_empty(),
				"B22: Bogus stunt IDs must be stripped from completed_ids")
			_assert_true((sum_after.get("best_distances", {}) as Dictionary).is_empty(),
				"B22: Bogus stunt IDs must be stripped from best_distances")

			# MenusOverlay must display 0 / 6
			var mo_chk: Node = _instantiate_script_node("res://ui/MenusOverlay.gd", sb)
			if mo_chk != null:
				await _step_frames(1)
				mo_chk.call(&"open_activities")
				var hdr_var: Variant = mo_chk.get("_activities_stunt_header_label")
				if _assert_true(hdr_var is Label, "MenusOverlay._activities_stunt_header_label missing"):
					var hdr_txt: String = (hdr_var as Label).text
					_assert_true(hdr_txt.contains("0 / 6"),
						"B22: MenusOverlay must show '0 / 6' after tampered save (got: %s)" % hdr_txt)
				mo_chk.call(&"close_all")
				mo_chk.queue_free()
				await _step_frames(1)

			# Clearing 1 real canonical jump must pay exact +250 Grit (NOT +1000 master bonus)
			var sjm: Node = _instantiate_script_node("res://missions/StuntJumpManager.gd", sb)
			if sjm != null:
				await _step_frames(1)
				var grit_pre: int = int(gs.get("grit_tokens"))
				var jres: Dictionary = sjm.call(
					&"evaluate_jump_completion",
					&"stunt_01_mitch_daniels",
					30.0,
					1.2,
					true,
					&"veh_pupd_interceptor",
					true
				) as Dictionary
				_assert_true(bool(jres.get("passed", false)), "B22: Canonical jump 1 must pass")
				_assert_false(bool(jres.get("master_bonus_awarded", true)),
					"B22: Master bonus must NOT trigger after 1 real jump on tampered save")
				_assert_eq(int(gs.get("grit_tokens")) - grit_pre, 250,
					"B22: 1 canonical jump must award exact +250 Grit (not +1000)")
				sjm.queue_free()
				await _step_frames(1)

			# Direct GameState.record_stunt_jump("bogus_id", 30.0) must be rejected
			var bogus_rec: Dictionary = gs.call(&"record_stunt_jump", "bogus_id", 30.0) as Dictionary
			_assert_false(bool(bogus_rec.get("is_first_clear", true)),
				"B22: GameState.record_stunt_jump('bogus_id') must reject non-canonical ID")
			_assert_eq(int(bogus_rec.get("completed_count", -1)), 1,
				"B22: completed_count must remain 1 after bogus record_stunt_jump()")

	# Strict slot hygiene restore / delete unconditionally
	if had_original:
		var rf: FileAccess = FileAccess.open(slot_abs_path, FileAccess.WRITE)
		if rf != null:
			rf.store_buffer(original_bytes)
			rf.flush()
			rf.close()
	else:
		if FileAccess.file_exists(slot_abs_path):
			DirAccess.remove_absolute(slot_abs_path)
		var tmp_abs: String = slot_abs_path + ".tmp"
		if FileAccess.file_exists(tmp_abs):
			DirAccess.remove_absolute(tmp_abs)

	# 2. Dual-ending mutual exclusivity & Provost Command Wheel resilience (0 Heat spike)
	var end_a: StringName = schemas_scr.get("ENDING_A_HARD_RESET") as StringName
	var end_b: StringName = schemas_scr.get("ENDING_B_ROOT_ACCESS") as StringName

	gs.call(&"reset_for_campaign")
	mm.call(&"reset_campaign")
	_assert_true(bool(mm.call(&"trigger_ending", end_a)), "Ending A trigger must succeed")
	_assert_false(bool(mm.call(&"trigger_ending", end_b)), "Ending B must be blocked after Ending A")
	_assert_false(bool(mm.call(&"is_provost_wheel_unlocked")), "Ending A must keep Provost Wheel locked")

	gs.call(&"reset_for_campaign")
	mm.call(&"reset_campaign")
	_assert_true(bool(mm.call(&"trigger_ending", end_b)), "Ending B trigger must succeed")
	_assert_false(bool(mm.call(&"trigger_ending", end_a)), "Ending A must be blocked after Ending B")
	_assert_true(bool(mm.call(&"is_provost_wheel_unlocked")), "Ending B must unlock Provost Wheel")

	cd.call(&"clear_heat")
	var had_fr_ctrl: bool = (mm.get("_freeroam_controller") != null)
	var bad_pos := Vector3(NAN, INF, -INF)
	for pwr: StringName in [&"summon_gold_stalkers", &"call_locomotive_vii", &"trigger_cryo_eruption"]:
		_assert_true(bool(mm.call(&"execute_provost_command", pwr, bad_pos)),
			"Provost power '%s' must sanitize non-finite world_pos and succeed" % String(pwr))
	_assert_false(bool(mm.call(&"execute_provost_command", &"bogus_provost_power", bad_pos)),
		"Unknown Provost power must be rejected")
	_assert_eq(float(cd.call(&"get_heat_score")), 0.0,
		"Provost Command Wheel powers must guarantee 0 Heat spike")
	mm.call(&"cleanup_provost_spawns")
	if not had_fr_ctrl:
		var fr_lazy: Variant = mm.get("_freeroam_controller")
		if is_instance_valid(fr_lazy) and fr_lazy is Node:
			mm.set("_freeroam_controller", null)
			(fr_lazy as Node).queue_free()
			await _step_frames(2)

	# 3. Audio & World non-finite resilience (0 non-finite PCM samples, 0 crashes)
	audio.call(&"play_sfx", &"bogus_patch_id", NAN, INF)
	audio.call(&"play_sfx_3d", &"coil_nailer_2k1", bad_pos, NAN, INF)
	var sfx_scr: Script = _load_script("res://audio/SFXPatches.gd")
	if sfx_scr != null:
		var sfx_pcm: PackedVector2Array = sfx_scr.call(&"generate_patch_pcm", &"coil_nailer_2k1", 256) as PackedVector2Array
		_assert_true(_all_pcm_samples_finite(sfx_pcm), "SFXPatches generated non-finite PCM sample")

	var voc: Node = _instantiate_script_node("res://audio/AureliusVocoder.gd", sb)
	if voc != null:
		voc.call(&"speak", "PROTOCOL BOILERMAKER TEST", NAN)
		voc.call(&"_process", NAN)
		var voc_pcm: PackedVector2Array = voc.call(&"generate_pcm_buffer", "TEST", 256) as PackedVector2Array
		_assert_true(_all_pcm_samples_finite(voc_pcm), "AureliusVocoder generated non-finite PCM sample")
		voc.call(&"stop")
		voc.queue_free()

	var seq: Node = _instantiate_script_node("res://audio/SynthwaveSequencer.gd", sb)
	if seq != null:
		seq.call(&"set_driving_speed_mps", NAN)
		seq.call(&"set_ducking", INF)
		seq.call(&"_process", NAN)
		var seq_pcm: PackedVector2Array = seq.call(&"generate_pcm_buffer", 256, 5) as PackedVector2Array
		_assert_true(_all_pcm_samples_finite(seq_pcm), "SynthwaveSequencer generated non-finite PCM sample")
		seq.call(&"stop")
		seq.queue_free()

	var eng: Node = _instantiate_script_node("res://audio/EngineAudioNode3D.gd", sb)
	if eng != null:
		eng.call(&"update_telemetry", NAN, INF, -INF, NAN)
		eng.call(&"_process", NAN)
		var eng_pcm: PackedVector2Array = eng.call(&"generate_pcm_buffer", 256, NAN, true) as PackedVector2Array
		_assert_true(_all_pcm_samples_finite(eng_pcm), "EngineAudioNode3D generated non-finite PCM sample")
		var skid_pcm: PackedVector2Array = eng.call(&"generate_skid_pcm_buffer", 256, NAN, INF) as PackedVector2Array
		_assert_true(_all_pcm_samples_finite(skid_pcm), "EngineAudioNode3D skid generated non-finite PCM sample")
		eng.queue_free()

	var wtc: Node = _instantiate_script_node("res://world/WeatherTimeController.gd", sb)
	if wtc != null:
		wtc.call(&"set_time_of_day", NAN)
		wtc.call(&"set_time_of_day", INF)
		wtc.call(&"set_time_of_day", 1e9)
		wtc.call(&"set_time_of_day", -1e9)
		wtc.call(&"set_rain_wetness", NAN)
		wtc.call(&"set_weather", &"bogus_weather_mode", true)
		wtc.call(&"_process", NAN)
		_assert_finite_float(float(wtc.call(&"get_time_of_day")), "WeatherTimeController time_of_day non-finite")
		_assert_finite_float(float(wtc.call(&"get_rain_wetness")), "WeatherTimeController rain_wetness non-finite")
		wtc.queue_free()

	var pec: Node = _instantiate_script_node("res://world/PanopticonEyeController.gd", sb)
	if pec != null:
		pec.call(&"has_line_of_sight", bad_pos, null)
		pec.call(&"_physics_process", NAN)
		pec.call(&"_physics_process", INF)
		pec.set("lock_progress", NAN)
		_assert_finite_float(float(pec.get("lock_progress")), "PanopticonEyeController lock_progress non-finite")
		pec.queue_free()

	var tm: Node = _instantiate_script_node("res://world/TrafficManager.gd", sb)
	if tm != null:
		tm.call(&"step_simulation", NAN)
		tm.call(&"step_simulation", INF)
		tm.call(&"_process", NAN)
		tm.queue_free()

	var pm: Node = _instantiate_script_node("res://entities/projectiles/ProjectileManager.gd", sb)
	if pm != null:
		pm.call(&"spawn_projectile", bad_pos, bad_pos, NAN, INF, null)
		pm.call(&"fire_hitscan_rail", bad_pos, bad_pos, NAN, INF, null)
		pm.call(&"_physics_process", NAN)
		pm.call(&"_process", INF)
		pm.queue_free()
	await _step_frames(2)

	# 4. UI teardown resilience: MinimapSubViewport full-map + standalone MenusOverlay minigame launch -> 0 leaks, 0 orphans
	var eb_pre: int = _count_event_bus_connections()
	var orph_pre: int = _get_orphan_count()

	var minimap: Node = _instantiate_script_node("res://ui/MinimapSubViewport.gd", sb)
	if minimap != null:
		await _step_frames(1)
		minimap.call(&"set_full_map", true)
		await _step_frames(1)
		minimap.queue_free()
		await _step_frames(2)

	var mo_st: Node = _instantiate_script_node("res://ui/MenusOverlay.gd", sb)
	if mo_st != null:
		await _step_frames(1)
		mo_st.call(&"open_activities")
		var launched: bool = bool(mo_st.call(&"launch_minigame", &"boilerkey_breach", {"tier": 1, "pause_tree": true}))
		_assert_true(launched, "Standalone MenusOverlay.launch_minigame('boilerkey_breach') must succeed")
		await _step_frames(1)
		mo_st.queue_free()
		await _step_frames(2)

	_assert_false(get_tree().paused, "Standalone MenusOverlay + minigame teardown must leave SceneTree unpaused")
	var eb_post: int = _count_event_bus_connections()
	var orph_post: int = _get_orphan_count()
	_assert_eq(eb_post, eb_pre, "MinimapSubViewport + MenusOverlay teardown leaked EventBus connections (before=%d after=%d)" % [eb_pre, eb_post])
	_assert_true(orph_post <= orph_pre, "MinimapSubViewport + MenusOverlay teardown leaked orphan nodes (before=%d after=%d)" % [orph_pre, orph_post])


func _all_pcm_samples_finite(frames: PackedVector2Array) -> bool:
	for sample: Vector2 in frames:
		if not is_finite(sample.x) or not is_finite(sample.y):
			return false
	return true


func _count_nodes_by_name_or_prefix(root: Node, exact_name: String, prefix: String) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var count: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur) or cur.is_queued_for_deletion():
			continue
		var n_str: String = String(cur.name)
		if (not exact_name.is_empty() and n_str == exact_name) or (not prefix.is_empty() and n_str.begins_with(prefix)):
			count += 1
		for ch: Node in cur.get_children():
			stack.append(ch)
	return count


# ==============================================================================
# T5_29: Detached & Off-Tree Vehicle Lifecycle & Re-Attach (B24)
# ==============================================================================

func _t5_29_detached_and_offtree_vehicle_lifecycle() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()

	var player: Node = _instantiate_scene("res://entities/player/Player.tscn", sb)
	if player == null:
		return
	var p3d: Node3D = player as Node3D
	p3d.global_position = Vector3(0.0, 0.5, 2.0)
	await _step_frames(1)

	# 1A: Same-frame remove_child(v1) + exit_vehicle(), plus direct off-tree exit_driver()
	var v1_node: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sb)
	if v1_node == null:
		return
	var v1: Node3D = v1_node as Node3D
	v1.global_position = Vector3(0.0, 0.5, 0.0)
	await _step_frames(1)

	_assert_true(bool(player.call(&"enter_vehicle", v1)), "T5_29(1A): enter_vehicle(v1) must succeed")
	_assert_true(bool(player.get("_in_vehicle_seat")), "T5_29(1A): Player must be seated in v1")
	sb.remove_child(v1)
	var exited_1a: bool = bool(player.call(&"exit_vehicle"))
	_assert_true(exited_1a, "T5_29(1A): Same-frame exit_vehicle() after remove_child(v1) must succeed")
	_assert_false(bool(player.get("_in_vehicle_seat")), "T5_29(1A): Player must return on-foot")
	_assert_false(bool(gs.get("is_in_vehicle")), "T5_29(1A): GameState.is_in_vehicle must clear")
	_assert_finite_vec3(p3d.global_position, "T5_29(1A): Player global_position must remain finite")

	# Direct off-tree exit_driver() (both empty driver and forced non-null driver) must emit 0 C++ errors
	var direct_exit_empty: Variant = v1.call(&"exit_driver", false)
	_assert_true(direct_exit_empty is Vector3 and (direct_exit_empty as Vector3).is_finite(),
		"T5_29(1A): Direct off-tree exit_driver() must return finite Vector3")
	v1.set("_current_driver", p3d)
	var direct_exit_active: Variant = v1.call(&"exit_driver", true)
	_assert_true(direct_exit_active is Vector3 and (direct_exit_active as Vector3).is_finite(),
		"T5_29(1A): Direct off-tree exit_driver() with driver set must return finite Vector3")
	_assert_true(v1.get("_current_driver") == null, "T5_29(1A): Direct off-tree exit_driver() must clear _current_driver")
	v1.free()

	# 1B: Same-frame remove_child(v1b) + enter_vehicle(v2) must recover and enter v2 cleanly
	var v1b_node: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sb)
	var v2_node: Node = _instantiate_scene("res://entities/vehicles/StarshipCarrier.tscn", sb)
	if v1b_node == null or v2_node == null:
		return
	var v1b: Node3D = v1b_node as Node3D
	var v2: Node3D = v2_node as Node3D
	v1b.global_position = Vector3(5.0, 0.5, 0.0)
	v2.global_position = Vector3(10.0, 0.5, 0.0)
	p3d.global_position = Vector3(5.0, 0.5, 2.0)
	await _step_frames(1)

	_assert_true(bool(player.call(&"enter_vehicle", v1b)), "T5_29(1B): enter_vehicle(v1b) must succeed")
	sb.remove_child(v1b)
	var switched_ok: bool = bool(player.call(&"enter_vehicle", v2))
	_assert_true(switched_ok, "T5_29(1B): Same-frame enter_vehicle(v2) after detaching v1b must succeed")
	_assert_true(bool(player.get("_in_vehicle_seat")), "T5_29(1B): Player must be seated in v2")
	_assert_true(player.get("_active_vehicle") == v2, "T5_29(1B): _active_vehicle must point to v2")
	_assert_true(bool(player.call(&"exit_vehicle")), "T5_29(1B): Exiting v2 must succeed")
	_assert_finite_vec3(p3d.global_position, "T5_29(1B): Player global_position must remain finite")
	v1b.free()
	v2.queue_free()
	await _step_frames(1)

	# 1C: Entering an off-tree vehicle must be rejected cleanly with 0 C++ errors
	var off_veh_node: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", null)
	if off_veh_node != null:
		var off_veh: Node3D = off_veh_node as Node3D
		_assert_false(bool(off_veh.call(&"can_enter", p3d)), "T5_29(1C): Off-tree VehicleController.can_enter() must return false")
		_assert_false(bool(off_veh.call(&"enter_driver", p3d)), "T5_29(1C): Off-tree VehicleController.enter_driver() must return false")
		_assert_false(bool(player.call(&"enter_vehicle", off_veh)), "T5_29(1C): PlayerController.enter_vehicle(off_tree) must return false")
		_assert_false(bool(player.get("_in_vehicle_seat")), "T5_29(1C): Player must not enter seated state on off-tree vehicle")
		off_veh.free()

	# 1D: Detach seated vehicle -> _physics_process() recovery -> re-attach -> can_enter() & enter_vehicle() succeed
	var v1d_node: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sb)
	if v1d_node == null:
		return
	var v1d: Node3D = v1d_node as Node3D
	v1d.global_position = Vector3(-5.0, 0.5, 0.0)
	p3d.global_position = Vector3(-5.0, 0.5, 2.0)
	await _step_frames(1)

	_assert_true(bool(player.call(&"enter_vehicle", v1d)), "T5_29(1D): Initial enter_vehicle(v1d) must succeed")
	sb.remove_child(v1d)
	_assert_true(v1d.get("_current_driver") == null, "T5_29(1D): VehicleController._exit_tree() must clear _current_driver")
	player.call(&"_physics_process", 1.0 / 60.0)
	_assert_false(bool(player.get("_in_vehicle_seat")), "T5_29(1D): Player._physics_process() must restore on-foot state")
	_assert_false(bool(gs.get("is_in_vehicle")), "T5_29(1D): GameState.is_in_vehicle must clear after detach recovery")

	sb.add_child(v1d)
	v1d.global_position = Vector3(-5.0, 0.5, 0.0)
	await _step_frames(1)
	_assert_true(bool(v1d.call(&"can_enter", p3d)), "T5_29(1D): Re-attached vehicle must be enterable (can_enter() == true)")
	_assert_true(bool(player.call(&"enter_vehicle", v1d)), "T5_29(1D): Player must be able to re-enter re-attached vehicle")
	_assert_true(bool(player.call(&"exit_vehicle")), "T5_29(1D): Final exit_vehicle() must succeed")
	_assert_finite_vec3(p3d.global_position, "T5_29(1D): Final player global_position must remain finite")


# ==============================================================================
# T5_30: Overlapping Modal Pause Ownership Transfer Across HUD & Standalone (B25)
# ==============================================================================

func _t5_30_overlapping_modal_pause_ownership_transfer() -> void:
	var eb: Node = _get_autoload(&"EventBus")
	if not _assert_not_null(eb, "EventBus missing"):
		return
	var sb: Node3D = _get_sandbox()
	var eb_pre: int = _count_event_bus_connections()
	var orph_pre: int = _get_orphan_count()

	# Scenario 3B: Standalone MenusOverlay closed + 2 open cached standalone minigames -> mo.queue_free()
	var sub_host := Node.new()
	sub_host.name = "StandaloneModalHost"
	sb.add_child(sub_host)

	var mo_st: Node = _instantiate_script_node("res://ui/MenusOverlay.gd", sub_host)
	if mo_st != null:
		await _step_frames(1)
		mo_st.call(&"open_activities")
		_assert_true(get_tree().paused, "T5_30(3B): MenusOverlay.open_activities() must pause SceneTree")
		_assert_true(bool(mo_st.get("_paused_by_self")), "T5_30(3B): MenusOverlay must own pause initially")

		var ok_bk: bool = bool(mo_st.call(&"launch_minigame", &"boilerkey_breach", {"tier": 1, "pause_tree": true}))
		var ok_co: bool = bool(mo_st.call(&"launch_minigame", &"circuit_overclock", {"board": 1, "pause_tree": true}))
		_assert_true(ok_bk and ok_co, "T5_30(3B): Both standalone minigames must launch cleanly")

		mo_st.call(&"close_menu")
		_assert_true(get_tree().paused, "T5_30(3B): Closing MenusOverlay while 2 minigames remain visible must keep tree paused")
		_assert_false(bool(mo_st.get("_paused_by_self")), "T5_30(3B): Closed MenusOverlay must release _paused_by_self")

		mo_st.queue_free()
		await _step_frames(2)
		_assert_false(get_tree().paused, "T5_30(3B): Freeing standalone MenusOverlay with 2 open cached minigames must unpause SceneTree")
		_assert_eq(sub_host.get_child_count(), 0, "T5_30(3B): All standalone minigame children must be freed cleanly")
	sub_host.queue_free()
	await _step_frames(2)

	# Scenarios 3C & 3D + non-pausing GraphicsMenu check inside real HUD.tscn
	var hud: Node = _instantiate_scene("res://ui/HUD.tscn", sb)
	if hud == null:
		return
	await _step_frames(1)

	var mo_hud_var: Variant = hud.call(&"get_menus_overlay")
	if _assert_true(mo_hud_var is Control, "T5_30: HUD.tscn must expose MenusOverlay"):
		var mo_hud: Control = mo_hud_var as Control

		# 3C: HUD MenusOverlay.open_activities() -> launch_minigame(boilerkey_breach) -> close_menu() -> bk.close_modal()
		mo_hud.call(&"open_activities")
		_assert_true(get_tree().paused, "T5_30(3C): HUD MenusOverlay must pause SceneTree")
		_assert_true(bool(mo_hud.get("_paused_by_self")), "T5_30(3C): HUD MenusOverlay must own pause initially")
		var launched_3c: bool = bool(mo_hud.call(&"launch_minigame", &"boilerkey_breach", {"tier": 1, "pause_tree": true}))
		_assert_true(launched_3c, "T5_30(3C): launch_minigame('boilerkey_breach') via HUD must succeed")
		var bk_var: Variant = hud.call(&"get_minigame_modal", &"boilerkey_breach")
		if _assert_true(bk_var is Control, "T5_30(3C): HUD must expose BoilerKeyBreachMinigame modal"):
			var bk_modal: Control = bk_var as Control
			_assert_true(bk_modal.visible, "T5_30(3C): BoilerKeyBreachMinigame must be visible")
			_assert_false(bool(bk_modal.get("_paused_by_self")), "T5_30(3C): Second modal starts with _paused_by_self == false")

			mo_hud.call(&"close_menu")
			_assert_true(get_tree().paused, "T5_30(3C): Closing MenusOverlay first must keep SceneTree paused while BoilerKey is open")
			_assert_true(bool(bk_modal.get("_paused_by_self")), "T5_30(3C): Pause ownership must transfer to BoilerKeyBreachMinigame")

			bk_modal.call(&"close_modal")
			_assert_false(get_tree().paused, "T5_30(3C): Closing final modal (BoilerKey) must restore SceneTree.paused == false")
			_assert_false(bool(bk_modal.get("_paused_by_self")), "T5_30(3C): BoilerKey _paused_by_self must clear on close")

		# 3D: HUD StoryAllyModal open -> EventBus.garage_opened opens MenusOverlay -> StoryAllyModal closes first -> MenusOverlay closes
		var opened_sam: bool = bool(hud.call(&"open_npc_modal", {"ally_id": &"elena_vance", "pause_tree": true}))
		var sam_var: Variant = hud.get("_story_ally_modal")
		if _assert_true(opened_sam and sam_var is Control, "T5_30(3D): HUD StoryAllyModal must open cleanly"):
			var sam: Control = sam_var as Control
			_assert_true(get_tree().paused, "T5_30(3D): StoryAllyModal must pause SceneTree")
			_assert_true(bool(sam.get("_paused_by_self")), "T5_30(3D): StoryAllyModal must own pause initially")

			eb.emit_signal(&"garage_opened", &"veh_pupd_interceptor")
			_assert_true(mo_hud.visible, "T5_30(3D): EventBus.garage_opened must open MenusOverlay")
			_assert_false(bool(mo_hud.get("_paused_by_self")), "T5_30(3D): Overlapping MenusOverlay starts with _paused_by_self == false")

			sam.call(&"close_modal")
			_assert_true(get_tree().paused, "T5_30(3D): Closing StoryAllyModal first must keep SceneTree paused for MenusOverlay")
			_assert_true(bool(mo_hud.get("_paused_by_self")), "T5_30(3D): Pause ownership must transfer to MenusOverlay")

			mo_hud.call(&"close_menu")
			_assert_false(get_tree().paused, "T5_30(3D): Closing final modal (MenusOverlay) must restore SceneTree.paused == false")
			_assert_false(bool(mo_hud.get("_paused_by_self")), "T5_30(3D): MenusOverlay _paused_by_self must clear on close")

		# Non-pausing overlay check: GraphicsMenu does NOT own pause; closing MenusOverlay must still unpause cleanly
		var gm_var: Variant = hud.call(&"get_graphics_menu")
		if gm_var is Control:
			var gm: Control = gm_var as Control
			mo_hud.call(&"open_pause")
			_assert_true(get_tree().paused, "T5_30(GM): MenusOverlay.open_pause() must pause SceneTree")
			gm.call(&"open_menu")
			mo_hud.call(&"close_menu")
			_assert_false(get_tree().paused,
				"T5_30(GM): Closing MenusOverlay while non-pausing GraphicsMenu is visible must unpause SceneTree")
			gm.call(&"close_menu")

	hud.queue_free()
	await _step_frames(2)

	var eb_post: int = _count_event_bus_connections()
	var orph_post: int = _get_orphan_count()
	_assert_eq(eb_post, eb_pre, "T5_30: Overlapping modal tests leaked EventBus connections (before=%d after=%d)" % [eb_pre, eb_post])
	_assert_true(orph_post <= orph_pre, "T5_30: Overlapping modal tests leaked orphan nodes (before=%d after=%d)" % [orph_pre, orph_post])


# ==============================================================================
# T5_31: MinimapSubViewport Full-Map Teardown Inside HUD CanvasLayer (B26)
# ==============================================================================

func _t5_31_minimap_fullmap_teardown_inside_hud_canvaslayer() -> void:
	var sb: Node3D = _get_sandbox()
	var eb_pre: int = _count_event_bus_connections()
	var orph_pre: int = _get_orphan_count()

	# 1. Real HUD.tscn (CanvasLayer) hierarchy: open full map -> free MinimapSubViewport while HUD stays alive
	var hud: Node = _instantiate_scene("res://ui/HUD.tscn", sb)
	if hud == null:
		return
	await _step_frames(1)

	var minimap: Node = hud.get_node_or_null("HUDRoot/MinimapSlot/MinimapViewportContainer/MinimapSubViewport")
	if _assert_not_null(minimap, "T5_31: HUD.tscn missing MinimapSubViewport"):
		minimap.call(&"set_full_map", true)
		await _step_frames(1)
		_assert_ge(float(_count_nodes_by_name_or_prefix(hud, "FullMapOverlay", "")), 1.0,
			"T5_31: FullMapOverlay must exist under HUD when full map is open")
		minimap.queue_free()
		await _step_frames(2)
		_assert_eq(_count_nodes_by_name_or_prefix(hud, "FullMapOverlay", ""), 0,
			"T5_31: FullMapOverlay must be freed cleanly when MinimapSubViewport is freed under living HUD")
	hud.queue_free()
	await _step_frames(2)

	# 2. Direct same-parent CanvasLayer/Control host (exact remove_child busy-parent trigger from B26)
	var layer := CanvasLayer.new()
	layer.name = "TestMinimapCanvasLayer"
	sb.add_child(layer)
	var host_ctrl := Control.new()
	host_ctrl.name = "DirectMinimapHost"
	layer.add_child(host_ctrl)

	var mm_direct: Node = _instantiate_script_node("res://ui/MinimapSubViewport.gd", host_ctrl)
	if mm_direct != null:
		await _step_frames(1)
		mm_direct.call(&"bind_overlay_controls", null, host_ctrl)
		mm_direct.call(&"set_full_map", true)
		await _step_frames(1)
		_assert_eq(_count_nodes_by_name_or_prefix(host_ctrl, "FullMapOverlay", ""), 1,
			"T5_31: Direct same-parent host must contain FullMapOverlay while open")
		mm_direct.queue_free()
		await _step_frames(2)
		_assert_eq(_count_nodes_by_name_or_prefix(host_ctrl, "FullMapOverlay", ""), 0,
			"T5_31: Direct same-parent FullMapOverlay must be freed cleanly with 0 C++ remove_child errors")
	layer.queue_free()
	await _step_frames(2)

	var eb_post: int = _count_event_bus_connections()
	var orph_post: int = _get_orphan_count()
	_assert_eq(eb_post, eb_pre, "T5_31: Minimap teardown leaked EventBus connections (before=%d after=%d)" % [eb_pre, eb_post])
	_assert_true(orph_post <= orph_pre, "T5_31: Minimap teardown leaked orphan nodes (before=%d after=%d)" % [orph_pre, orph_post])


# ==============================================================================
# T5_32: Player CyberDeck & WeaponRig World VFX / Grenade Teardown Cleanup (B27)
# ==============================================================================

func _t5_32_player_combat_and_cyberdeck_vfx_teardown_cleanup() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()
	var orph_pre: int = _get_orphan_count()

	var player: Node = _instantiate_scene("res://entities/player/Player.tscn", sb)
	var enemy: Node = _instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sb)
	if player == null or enemy == null:
		return
	var p3d: Node3D = player as Node3D
	var e3d: Node3D = enemy as Node3D
	p3d.global_position = Vector3(0.0, 0.5, 0.0)
	e3d.global_position = Vector3(0.0, 0.5, -5.0)
	await _step_frames(1)

	var deck: Node = player.get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/CyberDeckAbility")
	var rig: Node = player.get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig")
	if not _assert_not_null(deck, "T5_32: Missing CyberDeckAbility") or not _assert_not_null(rig, "T5_32: Missing WeaponRig"):
		return

	# 1. Spawn CyberDeckAbility world beam onto sandbox
	gs.call(&"set_cyber_ram", float(gs.get("max_cyber_ram")))
	var hack_ok: bool = bool(deck.call(&"execute_quickhack", &"hack_short_circuit", e3d))
	_assert_true(hack_ok, "T5_32: CyberDeck Short Circuit must succeed to spawn VFX_CyberDeckBeam")

	# 2. Spawn WeaponRig Lorentz railgun trail + EMP blast ring (+ global_emp_wave) + active GrenadeOrb
	_assert_true(bool(rig.call(&"equip_weapon", &"lorentz_railgun", true)), "T5_32: Equipping lorentz_railgun must succeed")
	_assert_true(bool(rig.call(&"fire_primary")), "T5_32: Firing lorentz_railgun must spawn VFX_rail_trail")
	rig.call(&"detonate_grenade_at", Vector3(0.0, 0.5, -4.0), &"grenade_emp")
	_assert_true(bool(rig.get("_emp_wave_active")), "T5_32: EMP detonation must activate _emp_wave_active")
	if gs.has_method(&"set_grenade_count"):
		gs.call(&"set_grenade_count", 3)
	else:
		gs.set("grenade_count", 3)
	var threw_ok: bool = bool(rig.call(&"throw_grenade"))
	_assert_true(threw_ok, "T5_32: throw_grenade() must succeed and spawn GrenadeOrb")

	var vfx_before: int = _count_nodes_by_name_or_prefix(sb, "", "VFX_")
	var orbs_before: int = _count_nodes_by_name_or_prefix(sb, "GrenadeOrb", "")
	_assert_ge(float(vfx_before), 3.0,
		"T5_32: Expected >= 3 world VFX_* nodes (CyberDeckBeam + rail_trail + emp_ring), found %d" % vfx_before)
	_assert_ge(float(orbs_before), 1.0,
		"T5_32: Expected >= 1 GrenadeOrb node on sandbox before player teardown, found %d" % orbs_before)

	# Immediately free Player while all world VFX & grenade orbs are still active
	player.queue_free()
	await _step_frames(2)

	var vfx_after: int = _count_nodes_by_name_or_prefix(sb, "", "VFX_")
	var orbs_after: int = _count_nodes_by_name_or_prefix(sb, "GrenadeOrb", "")
	_assert_eq(vfx_after, 0, "T5_32: B27 world VFX_* nodes leaked after Player.queue_free() (remaining=%d)" % vfx_after)
	_assert_eq(orbs_after, 0, "T5_32: B27 GrenadeOrb nodes leaked after Player.queue_free() (remaining=%d)" % orbs_after)

	var emp_param: Variant = RenderingServer.global_shader_parameter_get(&"global_emp_wave")
	if emp_param is Vector4:
		_assert_true((emp_param as Vector4).w < 0.0,
			"T5_32: B27 global_emp_wave.w must reset < 0.0 on WeaponRig teardown (got %s)" % str((emp_param as Vector4).w))

	enemy.queue_free()
	await _step_frames(2)
	var orph_post: int = _get_orphan_count()
	_assert_true(orph_post <= orph_pre, "T5_32: VFX teardown test leaked orphan nodes (before=%d after=%d)" % [orph_pre, orph_post])


# ==============================================================================
# T5_33: BoilerKeyDoor Off-Tree & Seated-Vehicle Actor Rejection (B28)
# ==============================================================================

func _t5_33_boilerkey_door_offtree_actor_rejection() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()

	var door_node: Node = _instantiate_scene("res://entities/interactables/BoilerKeyDoor.tscn", sb)
	if door_node == null:
		return
	door_node.set("door_id", &"HATCH_BHEE")
	await _step_frames(1)
	_assert_true(bool(door_node.get("is_tunnel_hatch")), "T5_33: HATCH_BHEE must configure as tunnel hatch")
	_assert_false(bool(door_node.call(&"is_effectively_locked")), "T5_33: HATCH_BHEE must be unlocked by default")

	var orig_in_tunnels: bool = bool(gs.get("is_in_steam_tunnels"))
	var orig_pos: Vector3 = Vector3(12.0, 0.5, -18.0)
	gs.set("player_position", orig_pos)

	# 1. Off-tree CharacterBody3D actor must be rejected by interact(), traverse_hatch(), and exit_tunnel() with 0 C++ errors
	var off_actor := CharacterBody3D.new()
	off_actor.name = "OffTreeActor"
	off_actor.position = Vector3(135.0, 0.5, -145.0)

	_assert_false(bool(door_node.call(&"interact", off_actor)),
		"T5_33: B28 interact(off_tree_actor) must return false with 0 C++ errors")
	_assert_false(bool(door_node.call(&"traverse_hatch", off_actor)),
		"T5_33: B28 traverse_hatch(off_tree_actor) must return false with 0 C++ errors")
	_assert_false(bool(door_node.call(&"exit_tunnel", off_actor)),
		"T5_33: B28 exit_tunnel(off_tree_actor) must return false with 0 C++ errors")
	_assert_eq(bool(gs.get("is_in_steam_tunnels")), orig_in_tunnels,
		"T5_33: B28 Off-tree actor rejection must not mutate GameState.is_in_steam_tunnels")
	_assert_true((gs.get("player_position") as Vector3).is_equal_approx(orig_pos),
		"T5_33: B28 Off-tree actor rejection must not mutate GameState.player_position")
	off_actor.free()

	# 2. Seated-in-vehicle player must still be rejected cleanly
	var player: Node = _instantiate_scene("res://entities/player/Player.tscn", sb)
	var veh: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sb)
	if player != null and veh != null:
		var p3d: Node3D = player as Node3D
		var v3d: Node3D = veh as Node3D
		v3d.global_position = Vector3(135.0, 0.5, -142.0)
		p3d.global_position = Vector3(135.0, 0.5, -140.0)
		await _step_frames(1)
		_assert_true(bool(player.call(&"enter_vehicle", v3d)), "T5_33: Player must enter vehicle cleanly")
		gs.set("player_position", orig_pos)
		_assert_false(bool(door_node.call(&"traverse_hatch", p3d)),
			"T5_33: Seated-in-vehicle player must still be rejected by traverse_hatch()")
		_assert_false(bool(door_node.call(&"interact", p3d)),
			"T5_33: Seated-in-vehicle player must still be rejected by interact()")
		_assert_eq(bool(gs.get("is_in_steam_tunnels")), orig_in_tunnels,
			"T5_33: Seated-in-vehicle rejection must not mutate GameState.is_in_steam_tunnels")
		_assert_true(bool(player.call(&"exit_vehicle")), "T5_33: Player exit_vehicle() cleanup must succeed")


# ==============================================================================
# T5_34: FreeRoamActivities Busy-Parent Container Detach & Teardown (B29)
# ==============================================================================

func _t5_34_freeroam_container_detach_busy_parent_teardown() -> void:
	var sb: Node3D = _get_sandbox()
	var eb_pre: int = _count_event_bus_connections()
	var orph_pre: int = _get_orphan_count()

	var host := Node3D.new()
	host.name = "FreeRoamBusyParentHost"
	sb.add_child(host)

	# 1. Start & abandon side_grand_prix leaving empty _activity_container on host -> host.remove_child(fra) + fra.free()
	var fra: Node = _instantiate_script_node("res://missions/FreeRoamActivities.gd", host)
	if fra == null:
		return
	fra.set("world_root_override", host)
	await _step_frames(1)

	_assert_true(bool(fra.call(&"start_activity", &"side_grand_prix", 0)),
		"T5_34: start_activity('side_grand_prix', 0) must succeed")
	_assert_not_null(fra.get("_activity_container"),
		"T5_34: _activity_container must be created on host")
	fra.call(&"abandon_activity")
	await _step_frames(1)

	host.remove_child(fra)
	fra.free()
	await _step_frames(2)

	_assert_eq(host.get_child_count(), 0,
		"T5_34: B29 host must have 0 remaining children after busy-parent remove_child(fra) (found %d)" % host.get_child_count())

	# 2. Verify queue_free() teardown path on same host cleanly disposes empty container too
	var fra2: Node = _instantiate_script_node("res://missions/FreeRoamActivities.gd", host)
	if fra2 != null:
		fra2.set("world_root_override", host)
		await _step_frames(1)
		_assert_true(bool(fra2.call(&"start_activity", &"side_grand_prix", 0)),
			"T5_34: Second start_activity('side_grand_prix', 0) must succeed")
		fra2.call(&"abandon_activity")
		await _step_frames(1)
		fra2.queue_free()
		await _step_frames(2)
		_assert_eq(host.get_child_count(), 0,
			"T5_34: B29 host must have 0 remaining children after fra2.queue_free() (found %d)" % host.get_child_count())

	host.queue_free()
	await _step_frames(2)

	var eb_post: int = _count_event_bus_connections()
	var orph_post: int = _get_orphan_count()
	_assert_eq(eb_post, eb_pre,
		"T5_34: FreeRoamActivities detach teardown leaked EventBus connections (before=%d after=%d)" % [eb_pre, eb_post])
	_assert_true(orph_post <= orph_pre,
		"T5_34: FreeRoamActivities detach teardown leaked orphan nodes (before=%d after=%d)" % [orph_pre, orph_post])


# ==============================================================================
# T5_35: Seated Player Teardown, MainWorld Exit, Post-Free Respawn & Off-Tree Vehicle Guards (B30)
# ==============================================================================

func _t5_35_seated_player_teardown_respawn_and_offtree_vehicle_guards() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()
	var eb_pre: int = _count_event_bus_connections()
	var orph_pre: int = _get_orphan_count()

	# A. Live MainWorld.tscn seated-player teardown (Pause -> Return to Title Screen flow)
	var mw: Node = _instantiate_scene("res://world/MainWorld.tscn", sb)
	if mw != null:
		await _step_frames(2)
		var mw_player: Node = mw.get_node_or_null("Player")
		var mw_veh: Node3D = null
		var vroot: Node = mw.get_node_or_null("VehiclesRoot")
		if vroot != null:
			for ch: Node in vroot.get_children():
				if ch is Node3D and ch.has_method(&"can_enter") and bool(ch.call(&"can_enter", mw_player)):
					mw_veh = ch as Node3D
					break
		if _assert_not_null(mw_player, "T5_35(MW): MainWorld missing Player") and _assert_not_null(mw_veh, "T5_35(MW): MainWorld missing enterable vehicle"):
			_assert_true(bool(mw_player.call(&"enter_vehicle", mw_veh)),
				"T5_35(MW): Player must enter vehicle in MainWorld")
			_assert_true(bool(gs.get("is_in_vehicle")),
				"T5_35(MW): GameState.is_in_vehicle must be true while seated")
			mw_veh.call(&"set_camera_mode", true)
			_assert_true(bool(gs.get("vehicle_third_person_camera")),
				"T5_35(MW): GameState.vehicle_third_person_camera must be true after set_camera_mode(true)")
		mw.queue_free()
		await _step_frames(3)
		_assert_false(bool(gs.get("is_in_vehicle")),
			"T5_35(MW): B30 MainWorld teardown while seated must clear GameState.is_in_vehicle")
		_assert_false(bool(gs.get("vehicle_third_person_camera")),
			"T5_35(MW): B30 MainWorld teardown while seated must clear GameState.vehicle_third_person_camera")
		_assert_eq(gs.get("active_vehicle_id"), &"",
			"T5_35(MW): B30 MainWorld teardown while seated must clear GameState.active_vehicle_id")
		_assert_false(get_tree().paused,
			"T5_35(MW): MainWorld teardown must leave SceneTree unpaused")

	# B. Seated player remove_child(p1) while v1 remains alive
	var v1_node: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sb)
	var p1_node: Node = _instantiate_scene("res://entities/player/Player.tscn", sb)
	var p2_node: Node = _instantiate_scene("res://entities/player/Player.tscn", sb)
	if v1_node == null or p1_node == null or p2_node == null:
		return
	var v1: Node3D = v1_node as Node3D
	var p1: Node3D = p1_node as Node3D
	var p2: Node3D = p2_node as Node3D
	v1.global_position = Vector3(0.0, 0.5, 0.0)
	p1.global_position = Vector3(0.0, 0.5, 2.0)
	p2.global_position = Vector3(2.0, 0.5, 2.0)
	await _step_frames(1)

	_assert_true(bool(p1.call(&"enter_vehicle", v1)), "T5_35(B): p1.enter_vehicle(v1) must succeed")
	sb.remove_child(p1)
	_assert_true(v1.get("_current_driver") == null,
		"T5_35(B): B30 detaching seated player must clear vehicle _current_driver")
	_assert_true(bool(v1.call(&"can_enter", p2)),
		"T5_35(B): B30 detaching seated player must leave vehicle enterable by p2")
	_assert_false(bool(gs.get("is_in_vehicle")),
		"T5_35(B): B30 detaching seated player must clear GameState.is_in_vehicle")
	_assert_false(bool(gs.get("vehicle_third_person_camera")),
		"T5_35(B): B30 detaching seated player must clear GameState.vehicle_third_person_camera")
	var cam_b: Variant = v1.call(&"get_cockpit_camera")
	if cam_b is Camera3D:
		_assert_false((cam_b as Camera3D).current,
			"T5_35(B): B30 detaching seated player must clear cockpit camera current flag")
	_assert_false(bool(v1.get("_cockpit_ssr_overrides_applied")),
		"T5_35(B): B30 detaching seated player must clear cockpit SSR hygiene")
	p1.free()

	# C. Seated player queue_free() while v1 remains alive
	var p3_node: Node = _instantiate_scene("res://entities/player/Player.tscn", sb)
	if p3_node == null:
		return
	var p3: Node3D = p3_node as Node3D
	p3.global_position = Vector3(-2.0, 0.5, 2.0)
	await _step_frames(1)

	_assert_true(bool(p2.call(&"enter_vehicle", v1)), "T5_35(C): p2.enter_vehicle(v1) must succeed")
	p2.queue_free()
	await _step_frames(2)
	_assert_true(v1.get("_current_driver") == null,
		"T5_35(C): B30 freeing seated player must clear vehicle _current_driver")
	_assert_true(bool(v1.call(&"can_enter", p3)),
		"T5_35(C): B30 freeing seated player must keep vehicle enterable")
	_assert_false(bool(gs.get("is_in_vehicle")),
		"T5_35(C): B30 freeing seated player must clear GameState.is_in_vehicle")
	var cam_c: Variant = v1.call(&"get_cockpit_camera")
	if cam_c is Camera3D:
		_assert_false((cam_c as Camera3D).current,
			"T5_35(C): B30 freeing seated player must clear cockpit camera current flag")
	_assert_false(bool(v1.get("_cockpit_ssr_overrides_applied")),
		"T5_35(C): B30 freeing seated player must clear cockpit SSR hygiene")

	# D. Seated vehicle freed -> p3.respawn() must clear GameState.is_in_vehicle & vehicle_third_person_camera
	_assert_true(bool(p3.call(&"enter_vehicle", v1)), "T5_35(D): p3.enter_vehicle(v1) must succeed")
	v1.call(&"set_camera_mode", true)
	_assert_true(bool(gs.get("is_in_vehicle")) and bool(gs.get("vehicle_third_person_camera")),
		"T5_35(D): GameState must track seated 3P camera before vehicle free")
	v1.free()
	p3.call(&"respawn", Vector3(4.0, 1.0, 4.0))
	_assert_false(bool(p3.get("_in_vehicle_seat")),
		"T5_35(D): B30 respawn() after freed vehicle must clear _in_vehicle_seat")
	_assert_false(bool(gs.get("is_in_vehicle")),
		"T5_35(D): B30 respawn() after freed vehicle must clear GameState.is_in_vehicle")
	_assert_false(bool(gs.get("vehicle_third_person_camera")),
		"T5_35(D): B30 respawn() after freed vehicle must clear GameState.vehicle_third_person_camera")
	_assert_finite_vec3(p3.global_position, "T5_35(D): Player global_position after respawn must be finite")

	# E. Off-tree Player entry rejection & detached Player respawn/damage/emp (0 C++ errors)
	var v2_node: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sb)
	if v2_node != null:
		var v2: Node3D = v2_node as Node3D
		v2.global_position = Vector3(8.0, 0.5, 0.0)
		await _step_frames(1)

		var off_p_node: Node = _instantiate_scene("res://entities/player/Player.tscn", null)
		if off_p_node != null:
			var off_p: Node3D = off_p_node as Node3D
			_assert_false(bool(v2.call(&"can_enter", off_p)),
				"T5_35(E): B30 can_enter(off_tree_player) must return false")
			_assert_false(bool(v2.call(&"enter_driver", off_p)),
				"T5_35(E): B30 enter_driver(off_tree_player) must return false")
			_assert_false(bool(off_p.call(&"enter_vehicle", v2)),
				"T5_35(E): B30 off_tree_player.enter_vehicle(v2) must return false")
			off_p.call(&"respawn", Vector3(10.0, 1.0, -5.0))
			off_p.call(&"apply_damage", 10.0, Vector3(NAN, 0.0, 0.0))
			off_p.call(&"apply_emp", 1.0, 5.0)
			_assert_finite_vec3(off_p.position, "T5_35(E): Off-tree Player.respawn() must set finite local position")
			off_p.free()

		# Also test mounted-then-detached Player.respawn()
		sb.remove_child(p3)
		p3.call(&"respawn", Vector3(12.0, 1.0, -6.0))
		_assert_finite_vec3(p3.position, "T5_35(E): Detached Player.respawn() must set finite local position")
		p3.free()
		v2.queue_free()
		await _step_frames(2)

	# F. Off-tree VehicleController public calls across InterceptorEV (siren) & BoilermakerSpecial (train horn) -> 0 C++ errors
	for veh_scene: String in [
		"res://entities/vehicles/InterceptorEV.tscn",
		"res://entities/vehicles/BoilermakerSpecial.tscn",
	]:
		var off_v_node: Node = _instantiate_scene(veh_scene, null)
		if off_v_node != null:
			off_v_node.call(&"set_camera_mode", true)
			off_v_node.call(&"set_camera_mode", false)
			off_v_node.call(&"trigger_horn_action")
			off_v_node.call(&"apply_quickhack", &"hack_can_hijack", null, {})
			off_v_node.call(&"apply_emp", 2.0, 15.0, null)
			off_v_node.call(&"apply_damage", 99999.0, Vector3.ZERO, null, &"kinetic", false)
			off_v_node.call(&"set_control_inputs", 1.0, 0.25, 0.0, false, true)
			off_v_node.free()

	var eb_post: int = _count_event_bus_connections()
	var orph_post: int = _get_orphan_count()
	_assert_eq(eb_post, eb_pre,
		"T5_35: Seated player & off-tree vehicle tests leaked EventBus connections (before=%d after=%d)" % [eb_pre, eb_post])
	_assert_true(orph_post <= orph_pre,
		"T5_35: Seated player & off-tree vehicle tests leaked orphan nodes (before=%d after=%d)" % [orph_pre, orph_post])


# ==============================================================================
# T5_36: Detached & Off-Tree WeaponRig & CyberDeckAbility Safety (B31)
# ==============================================================================

func _t5_36_detached_weapon_rig_and_cyberdeck_offtree_safety() -> void:
	var sb: Node3D = _get_sandbox()
	var orph_pre: int = _get_orphan_count()

	var in_enemy: Node = _instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sb)
	var off_enemy: Node = _instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", null)
	if in_enemy == null or off_enemy == null:
		if off_enemy != null:
			off_enemy.free()
		return
	(in_enemy as Node3D).global_position = Vector3(0.0, 0.5, -5.0)
	await _step_frames(1)

	# 1. Never-mounted Player.tscn
	var p_never: Node = _instantiate_scene("res://entities/player/Player.tscn", null)
	if p_never != null:
		var rig1: Node = p_never.get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig")
		var deck1: Node = p_never.get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/CyberDeckAbility")
		if _assert_not_null(rig1, "T5_36: Never-mounted Player missing WeaponRig") and _assert_not_null(deck1, "T5_36: Never-mounted Player missing CyberDeckAbility"):
			rig1.call(&"fire_primary")
			rig1.call(&"fire_secondary")
			var muz1: Variant = rig1.call(&"get_muzzle_world_position")
			_assert_true(muz1 is Vector3 and (muz1 as Vector3).is_finite(),
				"T5_36: Never-mounted get_muzzle_world_position() must return finite Vector3")
			rig1.call(&"throw_grenade")
			rig1.call(&"detonate_grenade_at", Vector3(NAN, 0.0, 0.0), &"grenade_emp")
			rig1.call(&"detonate_grenade_at", Vector3(NAN, 0.0, 0.0), &"grenade_thermite")
			deck1.call(&"execute_quickhack", &"hack_short_circuit", in_enemy)
			deck1.call(&"execute_quickhack", &"hack_short_circuit", off_enemy)
			deck1.call(&"register_weakpoint_hit", in_enemy, Vector3(NAN, 0.0, 0.0))
		p_never.free()

	# 2. Mounted-then-detached Player.tscn
	var p_det: Node = _instantiate_scene("res://entities/player/Player.tscn", sb)
	if p_det != null:
		await _step_frames(1)
		sb.remove_child(p_det)
		var rig2: Node = p_det.get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig")
		var deck2: Node = p_det.get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/CyberDeckAbility")
		if _assert_not_null(rig2, "T5_36: Detached Player missing WeaponRig") and _assert_not_null(deck2, "T5_36: Detached Player missing CyberDeckAbility"):
			rig2.call(&"fire_primary")
			rig2.call(&"fire_secondary")
			var muz2: Variant = rig2.call(&"get_muzzle_world_position")
			_assert_true(muz2 is Vector3 and (muz2 as Vector3).is_finite(),
				"T5_36: Detached get_muzzle_world_position() must return finite Vector3")
			rig2.call(&"throw_grenade")
			rig2.call(&"detonate_grenade_at", Vector3(NAN, 0.0, 0.0), &"grenade_emp")
			rig2.call(&"detonate_grenade_at", Vector3(NAN, 0.0, 0.0), &"grenade_thermite")
			deck2.call(&"execute_quickhack", &"hack_short_circuit", in_enemy)
			deck2.call(&"execute_quickhack", &"hack_short_circuit", off_enemy)
			deck2.call(&"register_weakpoint_hit", in_enemy, Vector3(NAN, 0.0, 0.0))
		p_det.free()

	var emp_param: Variant = RenderingServer.global_shader_parameter_get(&"global_emp_wave")
	if emp_param is Vector4:
		_assert_true((emp_param as Vector4).w < 0.0,
			"T5_36: Off-tree detonate_grenade_at() must not leave global_emp_wave active (w=%s)" % str((emp_param as Vector4).w))

	off_enemy.free()
	in_enemy.queue_free()
	await _step_frames(2)

	var orph_post: int = _get_orphan_count()
	_assert_true(orph_post <= orph_pre,
		"T5_36: Off-tree WeaponRig & CyberDeckAbility test leaked orphan nodes (before=%d after=%d)" % [orph_pre, orph_post])


# ==============================================================================
# T5_37: MinimapSubViewport Detach & Re-Attach Full-Map Recovery (B32)
# ==============================================================================

func _t5_37_minimap_detach_reattach_fullmap_recovery() -> void:
	var sb: Node3D = _get_sandbox()
	var eb_pre: int = _count_event_bus_connections()
	var orph_pre: int = _get_orphan_count()

	var hud: Node = _instantiate_scene("res://ui/HUD.tscn", sb)
	if hud == null:
		return
	await _step_frames(1)

	var mm: Node = hud.get_node_or_null("HUDRoot/MinimapSlot/MinimapViewportContainer/MinimapSubViewport")
	if _assert_not_null(mm, "T5_37: HUD.tscn missing MinimapSubViewport"):
		var mm_parent: Node = mm.get_parent()
		if _assert_not_null(mm_parent, "T5_37: MinimapSubViewport missing parent"):
			mm.call(&"set_full_map", true)
			await _step_frames(1)
			_assert_true(bool(mm.call(&"is_full_map_open")),
				"T5_37: Full map must open before detach")
			_assert_eq(_count_nodes_by_name_or_prefix(hud, "FullMapOverlay", ""), 1,
				"T5_37: Exactly 1 FullMapOverlay must exist under HUD when open")

			mm_parent.remove_child(mm)
			_assert_false(bool(mm.call(&"is_full_map_open")),
				"T5_37: B32 MinimapSubViewport._exit_tree() must reset is_full_map_open() == false")
			_assert_true(mm.get("_full_map_overlay") == null,
				"T5_37: B32 _full_map_overlay must be cleared on detach")
			await _step_frames(2)
			_assert_eq(_count_nodes_by_name_or_prefix(hud, "FullMapOverlay", ""), 0,
				"T5_37: FullMapOverlay must be freed after MinimapSubViewport detach")

			mm_parent.add_child(mm)
			await _step_frames(1)
			mm.call(&"set_full_map", true)
			await _step_frames(1)
			_assert_true(bool(mm.call(&"is_full_map_open")),
				"T5_37: B32 set_full_map(true) after re-attach must set is_full_map_open() == true")
			_assert_not_null(mm.get("_full_map_overlay"),
				"T5_37: B32 set_full_map(true) after re-attach must rebuild _full_map_overlay")
			_assert_eq(_count_nodes_by_name_or_prefix(hud, "FullMapOverlay", ""), 1,
				"T5_37: B32 Exactly 1 FullMapOverlay must exist under HUD after re-attach open")

			mm.call(&"set_full_map", false)
			_assert_false(bool(mm.call(&"is_full_map_open")),
				"T5_37: set_full_map(false) after recovery must close full map cleanly")

	hud.queue_free()
	await _step_frames(2)

	var eb_post: int = _count_event_bus_connections()
	var orph_post: int = _get_orphan_count()
	_assert_eq(eb_post, eb_pre,
		"T5_37: Minimap detach/re-attach test leaked EventBus connections (before=%d after=%d)" % [eb_pre, eb_post])
	_assert_true(orph_post <= orph_pre,
		"T5_37: Minimap detach/re-attach test leaked orphan nodes (before=%d after=%d)" % [orph_pre, orph_post])


# ==============================================================================
# T5_38: Tampered Save Canonical Weapon/Quickhack/Vehicle/Mission/Log/Ending Allowlists (B33)
# ==============================================================================

func _t5_38_tampered_save_canonical_id_allowlists() -> void:
	var sm: Node = _get_autoload(&"SaveManager")
	var gs: Node = _get_autoload(&"GameState")
	if not _assert_not_null(sm, "SaveManager missing") or not _assert_not_null(gs, "GameState missing"):
		return
	var sb: Node3D = _get_sandbox()

	var slot_user_path: String = "user://save_slot_0.json"
	var slot_abs_path: String = ProjectSettings.globalize_path(slot_user_path)
	var had_original: bool = FileAccess.file_exists(slot_abs_path)
	var original_bytes := PackedByteArray()
	if had_original:
		original_bytes = FileAccess.get_file_as_bytes(slot_abs_path)

	gs.call(&"reset_for_campaign")
	var base_err: int = int(sm.call(&"save_slot", 0))
	if _assert_eq(base_err, OK, "T5_38: Baseline SaveManager.save_slot(0) failed"):
		var raw_base: String = FileAccess.get_file_as_string(slot_abs_path)
		var parser := JSON.new()
		if _assert_eq(parser.parse(raw_base), OK, "T5_38: Baseline save JSON parse failed"):
			# 1. Pure-bogus tampered payload -> strip all non-canonical IDs and fall back safely
			var env1: Dictionary = (parser.data as Dictionary).duplicate(true)
			var gs1: Dictionary = env1.get("game_state", {}) as Dictionary
			gs1["unlocked_weapons"] = ["bogus_gun"]
			gs1["active_weapon_id"] = "bogus_gun"
			gs1["weapon_ammo"] = {"bogus_gun": {"mag": 999, "reserve": 999}}
			gs1["unlocked_quickhacks"] = ["bogus_hack"]
			gs1["active_quickhack_id"] = "bogus_hack"
			gs1["unlocked_vehicles"] = ["bogus_car"]
			gs1["completed_missions"] = ["bogus_m99"]
			gs1["current_mission_id"] = "bogus_m99"
			gs1["collected_audio_logs"] = ["LOG_BOGUS_99"]
			gs1["ending_choice"] = "ending_bogus"
			gs1["is_in_vehicle"] = true
			gs1["active_vehicle_id"] = "bogus_car"
			env1["game_state"] = gs1

			var wf1: FileAccess = FileAccess.open(slot_abs_path, FileAccess.WRITE)
			if wf1 != null:
				wf1.store_string(JSON.stringify(env1, "  "))
				wf1.flush()
				wf1.close()

			_assert_eq(int(sm.call(&"load_slot", 0)), OK,
				"T5_38: Tampered bogus-ID save must load safely")

			var weaps1: Array = gs.get("unlocked_weapons") as Array
			_assert_eq(weaps1.size(), 1, "T5_38: B33 unlocked_weapons must fall back to 1 canonical weapon")
			_assert_true(weaps1.has(&"coil_nailer_2k1"),
				"T5_38: B33 unlocked_weapons fallback must be coil_nailer_2k1")
			_assert_eq(gs.get("active_weapon_id"), &"coil_nailer_2k1",
				"T5_38: B33 active_weapon_id must fall back to coil_nailer_2k1")
			var ammo1: Dictionary = gs.get("weapon_ammo") as Dictionary
			_assert_false(ammo1.has(&"bogus_gun"),
				"T5_38: B33 weapon_ammo must strip bogus_gun entry")

			var hacks1: Array = gs.get("unlocked_quickhacks") as Array
			_assert_eq(hacks1.size(), 1, "T5_38: B33 unlocked_quickhacks must fall back to 1 canonical quickhack")
			_assert_true(hacks1.has(&"hack_short_circuit"),
				"T5_38: B33 unlocked_quickhacks fallback must be hack_short_circuit")
			_assert_eq(gs.get("active_quickhack_id"), &"hack_short_circuit",
				"T5_38: B33 active_quickhack_id must fall back to hack_short_circuit")
			_assert_true(bool(gs.call(&"has_quickhack", &"hack_short_circuit")),
				"T5_38: B33 has_quickhack(hack_short_circuit) must be true")

			_assert_true((gs.get("unlocked_vehicles") as Array).is_empty(),
				"T5_38: B33 bogus unlocked_vehicles must be stripped to []")
			_assert_true((gs.get("completed_missions") as Array).is_empty(),
				"T5_38: B33 bogus completed_missions must be stripped to []")
			_assert_eq(gs.get("current_mission_id"), &"",
				"T5_38: B33 bogus current_mission_id must reset to empty StringName")
			_assert_true((gs.get("collected_audio_logs") as Array).is_empty(),
				"T5_38: B33 bogus collected_audio_logs must be stripped to []")
			_assert_eq(gs.get("ending_choice"), &"",
				"T5_38: B33 bogus ending_choice must reset to empty StringName")
			_assert_false(bool(gs.get("is_in_vehicle")),
				"T5_38: B33 bogus active_vehicle_id must clear is_in_vehicle")
			_assert_eq(gs.get("active_vehicle_id"), &"",
				"T5_38: B33 bogus active_vehicle_id must reset to empty StringName")

			# Verify WeaponRig can switch to coil_nailer_2k1 cleanly after tampered save load
			var player: Node = _instantiate_scene("res://entities/player/Player.tscn", sb)
			if player != null:
				await _step_frames(1)
				var rig: Node = player.get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig")
				if _assert_not_null(rig, "T5_38: Player missing WeaponRig"):
					_assert_true(bool(rig.call(&"equip_weapon", &"coil_nailer_2k1", false)),
						"T5_38: B33 WeaponRig.equip_weapon('coil_nailer_2k1', false) must succeed after tampered save")
				player.queue_free()
				await _step_frames(2)

			# 2. Mixed valid + bogus IDs -> preserve canonical IDs, strip bogus IDs, preserve explicit empty unlocked_vehicles
			var env2: Dictionary = (parser.data as Dictionary).duplicate(true)
			var gs2: Dictionary = env2.get("game_state", {}) as Dictionary
			gs2["unlocked_weapons"] = ["bogus_gun", "lorentz_railgun", "coil_nailer_2k1"]
			gs2["active_weapon_id"] = "lorentz_railgun"
			gs2["unlocked_quickhacks"] = ["bogus_hack", "hack_can_hijack"]
			gs2["active_quickhack_id"] = "hack_can_hijack"
			gs2["unlocked_vehicles"] = ["bogus_car", "veh_pupd_interceptor"]
			gs2["completed_missions"] = ["bogus_m99", "M01_dead_week_wakeup"]
			gs2["current_mission_id"] = "M02_grand_theft_boilermaker"
			gs2["collected_audio_logs"] = ["LOG_BOGUS_99", "LOG_BS_01", "LOG_BS_10"]
			gs2["ending_choice"] = "ending_a_hard_reset"
			gs2["is_in_vehicle"] = true
			gs2["active_vehicle_id"] = "veh_pupd_interceptor"
			env2["game_state"] = gs2

			var wf2: FileAccess = FileAccess.open(slot_abs_path, FileAccess.WRITE)
			if wf2 != null:
				wf2.store_string(JSON.stringify(env2, "  "))
				wf2.flush()
				wf2.close()

			_assert_eq(int(sm.call(&"load_slot", 0)), OK,
				"T5_38: Mixed canonical/bogus save must load cleanly")
			var weaps2: Array = gs.get("unlocked_weapons") as Array
			_assert_eq(weaps2.size(), 2, "T5_38: Mixed weapons must keep exact 2 canonical IDs")
			_assert_true(weaps2.has(&"lorentz_railgun") and weaps2.has(&"coil_nailer_2k1"),
				"T5_38: Valid canonical weapons must round-trip cleanly")
			_assert_eq(gs.get("active_weapon_id"), &"lorentz_railgun",
				"T5_38: Valid active_weapon_id must round-trip cleanly")
			var hacks2: Array = gs.get("unlocked_quickhacks") as Array
			_assert_eq(hacks2.size(), 1, "T5_38: Mixed quickhacks must keep exact 1 canonical ID")
			_assert_true(hacks2.has(&"hack_can_hijack"), "T5_38: Valid canonical quickhack must round-trip")
			var vehs2: Array = gs.get("unlocked_vehicles") as Array
			_assert_eq(vehs2.size(), 1, "T5_38: Mixed vehicles must keep exact 1 canonical ID")
			_assert_true(vehs2.has(&"veh_pupd_interceptor"), "T5_38: Valid canonical vehicle must round-trip")
			var mis2: Array = gs.get("completed_missions") as Array
			_assert_eq(mis2.size(), 1, "T5_38: Mixed completed_missions must keep exact 1 canonical ID")
			_assert_true(mis2.has(&"M01_dead_week_wakeup"), "T5_38: Valid completed mission must round-trip")
			_assert_eq(gs.get("current_mission_id"), &"M02_grand_theft_boilermaker",
				"T5_38: Valid current_mission_id must round-trip")
			var logs2: Array = gs.get("collected_audio_logs") as Array
			_assert_eq(logs2.size(), 2, "T5_38: Mixed audio logs must keep exact 2 canonical IDs")
			_assert_true(logs2.has(&"LOG_BS_01") and logs2.has(&"LOG_BS_10"),
				"T5_38: Valid canonical audio logs must round-trip")
			_assert_eq(gs.get("ending_choice"), &"ending_a_hard_reset",
				"T5_38: Valid ending_choice must round-trip")
			_assert_true(bool(gs.get("is_in_vehicle")),
				"T5_38: Valid active_vehicle_id must preserve is_in_vehicle == true")
			_assert_eq(gs.get("active_vehicle_id"), &"veh_pupd_interceptor",
				"T5_38: Valid active_vehicle_id must round-trip")

			# 3. Explicitly serialized empty unlocked_vehicles = [] must be preserved
			var env3: Dictionary = (parser.data as Dictionary).duplicate(true)
			var gs3: Dictionary = env3.get("game_state", {}) as Dictionary
			gs3["unlocked_vehicles"] = []
			env3["game_state"] = gs3
			var wf3: FileAccess = FileAccess.open(slot_abs_path, FileAccess.WRITE)
			if wf3 != null:
				wf3.store_string(JSON.stringify(env3, "  "))
				wf3.flush()
				wf3.close()
			_assert_eq(int(sm.call(&"load_slot", 0)), OK,
				"T5_38: Explicit empty unlocked_vehicles save must load cleanly")
			_assert_true((gs.get("unlocked_vehicles") as Array).is_empty(),
				"T5_38: Explicitly serialized unlocked_vehicles=[] must stay empty")

	# Strict slot hygiene restore / delete unconditionally
	if had_original:
		var rf: FileAccess = FileAccess.open(slot_abs_path, FileAccess.WRITE)
		if rf != null:
			rf.store_buffer(original_bytes)
			rf.flush()
			rf.close()
	else:
		if FileAccess.file_exists(slot_abs_path):
			DirAccess.remove_absolute(slot_abs_path)
		var tmp_abs: String = slot_abs_path + ".tmp"
		if FileAccess.file_exists(tmp_abs):
			DirAccess.remove_absolute(tmp_abs)


# ==============================================================================
# T5_39: M_AAA_REMASTER CC0 PBR (27 Maps), HDRIs, Export, BC7/BC6H, 10 Shaders,
#        GraphicsPresetManager LOD/HDRI Switching & 5 CC0 Credit Manifests
# ==============================================================================

func _t5_39_remaster_pbr_hdri_export_shaders_credits() -> void:
	# 1. export_presets.cfg must include *.hdr, *.exr + all canonical runtime extensions & excludes
	var cfg := ConfigFile.new()
	if _assert_eq(cfg.load("res://export_presets.cfg"), OK, "T5_39: export_presets.cfg must load"):
		var inc_raw: String = str(cfg.get_value("preset.0", "include_filter", ""))
		var exc_raw: String = str(cfg.get_value("preset.0", "exclude_filter", ""))
		var inc_tokens: Array[String] = []
		for tok: String in inc_raw.split(",", false):
			inc_tokens.append(tok.strip_edges())
		var exc_tokens: Array[String] = []
		for tok: String in exc_raw.split(",", false):
			exc_tokens.append(tok.strip_edges())

		var req_inc: Array[String] = [
			"*.hdr", "*.exr", "*.ttf", "*.otf", "*.glb", "*.png", "*.jpg",
			"*.wav", "*.ogg", "*.tres", "*.gdshader", "*.gd", "*.tscn", "*.json",
		]
		for req: String in req_inc:
			_assert_true(inc_tokens.has(req), "T5_39: export_presets.cfg include_filter missing '%s'" % req)

		var req_exc: Array[String] = [
			".tools/*", "tests/*", "qa_captures/*", "docs/*", "build/*",
			".agents/*", "*.mp4", "*.ps1", "LICENSE",
		]
		for req_e: String in req_exc:
			_assert_true(exc_tokens.has(req_e), "T5_39: export_presets.cfg exclude_filter missing '%s'" % req_e)

	# 2. All 9 CC0 photogrammetry PBR sets (27/27 maps) + 2 Blue-Hour HDRIs + 33^3 Filmic LUT
	var mat_lib: Script = _load_script("res://materials/MaterialLibrary.gd")
	var gpm: Node = _get_autoload(&"GraphicsPresetManager")
	if mat_lib == null or not _assert_not_null(gpm, "T5_39: GraphicsPresetManager missing"):
		return

	var cc0_sets: Array[StringName] = [
		&"purdue_brick", &"indiana_limestone", &"wet_asphalt",
		&"campus_concrete_paver", &"campus_turf", &"brushed_metal",
		&"painted_steel", &"weathered_timber", &"worn_leather",
	]
	var loaded_pbr_maps: int = 0
	var bc_import_paths: Array[String] = []
	for sid: StringName in cc0_sets:
		var set_var: Variant = mat_lib.call(&"get_cc0_pbr_texture_set", sid)
		if _assert_true(set_var is Dictionary and (set_var as Dictionary).size() == 3,
				"T5_39: CC0 PBR set '%s' must return 3 maps" % String(sid)):
			var sdict: Dictionary = set_var as Dictionary
			for slot_key: String in ["albedo", "normal_gl", "arm"]:
				var tex_var: Variant = sdict.get(slot_key, null)
				if _assert_true(tex_var is Texture2D, "T5_39: CC0 PBR '%s.%s' failed to load" % [String(sid), slot_key]):
					var tex: Texture2D = tex_var as Texture2D
					_assert_gt(float(tex.get_width()), 0.0, "T5_39: '%s.%s' width must be > 0" % [String(sid), slot_key])
					_assert_gt(float(tex.get_height()), 0.0, "T5_39: '%s.%s' height must be > 0" % [String(sid), slot_key])
					loaded_pbr_maps += 1
					if not tex.resource_path.is_empty():
						bc_import_paths.append(tex.resource_path + ".import")
	_assert_eq(loaded_pbr_maps, 27, "T5_39: Expected exact 27/27 CC0 PBR texture maps loaded")

	var hdri_4k_path: String = "res://assets/textures/sky/west_lafayette_blue_hour_dusk_4k.hdr"
	var hdri_2k_path: String = "res://assets/textures/sky/west_lafayette_blue_hour_dusk_2k.hdr"
	var lut_path: String = "res://assets/textures/luts/wet_night_filmic_lut_33.png"
	for hpath: String in [hdri_4k_path, hdri_2k_path]:
		var hres: Resource = ResourceLoader.load(hpath)
		_assert_true(hres is Texture2D, "T5_39: Blue-Hour HDRI must load as Texture2D: %s" % hpath)
		bc_import_paths.append(hpath + ".import")
	var lut_res: Resource = ResourceLoader.load(lut_path)
	_assert_true(lut_res is Texture2D or lut_res is Texture3D, "T5_39: Filmic LUT must load as Texture2D/Texture3D")

	# Verify all 29 BC7/BC6H .import sidecars have compress/mode=2 & mipmaps/generate=true
	_assert_eq(bc_import_paths.size(), 29, "T5_39: Expected 29 BC7/BC6H .import sidecars (27 PBR + 2 HDRI)")
	for imp_path: String in bc_import_paths:
		var icfg := ConfigFile.new()
		if _assert_eq(icfg.load(imp_path), OK, "T5_39: Failed to load .import sidecar: %s" % imp_path):
			_assert_eq(int(icfg.get_value("params", "compress/mode", -1)), 2,
				"T5_39: Expected VRAM compression compress/mode=2 in %s" % imp_path)
			_assert_eq(bool(icfg.get_value("params", "mipmaps/generate", false)), true,
				"T5_39: Expected mipmaps/generate=true in %s" % imp_path)

	# 3. MaterialLibrary.validate_all_shaders() + all 10 remastered .gdshader RIDs
	var val_var: Variant = mat_lib.call(&"validate_all_shaders")
	if _assert_true(val_var is Dictionary, "T5_39: validate_all_shaders() must return Dictionary"):
		_assert_true(bool((val_var as Dictionary).get("ok", false)),
			"T5_39: MaterialLibrary.validate_all_shaders()['ok'] must be true")

	var remastered_shaders: Array[String] = [
		"res://shaders/purdue_brick.gdshader",
		"res://shaders/indiana_limestone.gdshader",
		"res://shaders/wet_asphalt.gdshader",
		"res://shaders/wet_concrete_paver.gdshader",
		"res://shaders/wet_campus_turf.gdshader",
		"res://shaders/storm_sky.gdshader",
		"res://shaders/volumetric_beam.gdshader",
		"res://shaders/tactical_visor_postfx.gdshader",
		"res://shaders/hud_glass_panel.gdshader",
		"res://shaders/advisor_portrait_comm.gdshader",
	]
	for spath: String in remastered_shaders:
		var sres: Resource = ResourceLoader.load(spath)
		if _assert_true(sres is Shader, "T5_39: Remastered shader failed to load: %s" % spath):
			var sh: Shader = sres as Shader
			_assert_true(sh.get_rid().is_valid(), "T5_39: Remastered shader has invalid RID: %s" % spath)
			_assert_false(sh.code.strip_edges().is_empty(), "T5_39: Remastered shader has empty code: %s" % spath)

	# 4. GraphicsPresetManager RTX_ULTRA <-> LAPTOP tex_lod_bias + live sky HDRI 4k <-> 2k switching
	var sb: Node3D = _get_sandbox()
	var brick_var: Variant = mat_lib.call(&"get_purdue_brick")
	var we := WorldEnvironment.new()
	we.name = "T5_39_WorldEnv"
	var env_var: Variant = gpm.call(&"create_default_night_environment", &"RTX_ULTRA")
	if env_var is Environment:
		we.environment = env_var as Environment
	sb.add_child(we)
	gpm.call(&"register_world_environment", we, null, true)
	gpm.call(&"apply_preset_by_name", &"RTX_ULTRA")

	var sky_mat: ShaderMaterial = null
	if we.environment != null and we.environment.sky != null and we.environment.sky.sky_material is ShaderMaterial:
		sky_mat = we.environment.sky.sky_material as ShaderMaterial

	if _assert_true(brick_var is ShaderMaterial, "T5_39: get_purdue_brick() must return ShaderMaterial") and _assert_not_null(sky_mat, "T5_39: WorldEnvironment sky_material must be ShaderMaterial"):
		var bmat: ShaderMaterial = brick_var as ShaderMaterial
		_assert_true(is_equal_approx(float(bmat.get_shader_parameter(&"tex_lod_bias")), 0.0),
			"T5_39: RTX_ULTRA brick tex_lod_bias must be 0.0")
		var hdri_ultra: Variant = sky_mat.get_shader_parameter(&"hdri_tex")
		_assert_true(hdri_ultra is Texture2D and (hdri_ultra as Texture2D).resource_path.ends_with("west_lafayette_blue_hour_dusk_4k.hdr"),
			"T5_39: RTX_ULTRA live sky hdri_tex must bind 4k HDRI")

		gpm.call(&"apply_preset_by_name", &"LAPTOP")
		_assert_true(is_equal_approx(float(bmat.get_shader_parameter(&"tex_lod_bias")), 1.25),
			"T5_39: LAPTOP brick tex_lod_bias must switch to 1.25")
		var hdri_laptop: Variant = sky_mat.get_shader_parameter(&"hdri_tex")
		_assert_true(hdri_laptop is Texture2D and (hdri_laptop as Texture2D).resource_path.ends_with("west_lafayette_blue_hour_dusk_2k.hdr"),
			"T5_39: LAPTOP live sky hdri_tex must switch to 2k HDRI")

		gpm.call(&"apply_preset_by_name", &"RTX_ULTRA")
		_assert_true(is_equal_approx(float(bmat.get_shader_parameter(&"tex_lod_bias")), 0.0),
			"T5_39: Returning to RTX_ULTRA must restore brick tex_lod_bias to 0.0")
		var hdri_back: Variant = sky_mat.get_shader_parameter(&"hdri_tex")
		_assert_true(hdri_back is Texture2D and (hdri_back as Texture2D).resource_path.ends_with("west_lafayette_blue_hour_dusk_4k.hdr"),
			"T5_39: Returning to RTX_ULTRA must restore live sky 4k HDRI")

	gpm.call(&"unregister_world_environment")
	we.queue_free()
	await _step_frames(1)

	# 5. All 5 docs/CC0_ASSET_CREDITS*.md manifests exist & non-empty
	var credit_docs: Array[String] = [
		"res://docs/CC0_ASSET_CREDITS.md",
		"res://docs/CC0_ASSET_CREDITS_PBR_SKY.md",
		"res://docs/CC0_ASSET_CREDITS_HUMANS.md",
		"res://docs/CC0_ASSET_CREDITS_FLAIR.md",
		"res://docs/CC0_ASSET_CREDITS_UI.md",
	]
	for dpath: String in credit_docs:
		_assert_true(FileAccess.file_exists(dpath), "T5_39: Missing CC0 attribution manifest: %s" % dpath)
		if FileAccess.file_exists(dpath):
			var txt: String = FileAccess.get_file_as_string(dpath)
			_assert_gt(float(txt.strip_edges().length()), 100.0,
				"T5_39: CC0 attribution manifest unexpectedly empty/tiny: %s" % dpath)


# ==============================================================================
# T5_40: 24 Solid-Masonry BoxOccluder3Ds Invariant (Occ_WALC Absent, Enclosed in
#        Solid Colliders, Zero Gameplay/Tunnel/WALC/Pedestrian Conflicts)
# ==============================================================================

func _t5_40_landmark_box_occluders_invariant() -> void:
	_assert_eq(bool(ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling", false)), true,
		"T5_40: project.godot must enable rendering/occlusion_culling/use_occlusion_culling")

	var sb: Node3D = _get_sandbox()
	var eb_pre: int = _count_event_bus_connections()
	var orph_pre: int = _get_orphan_count()

	var mw: Node = _instantiate_scene("res://world/MainWorld.tscn", sb)
	if mw == null:
		return
	await _step_frames(2)

	var landmarks_root: Node = mw.get_node_or_null("LandmarksRoot")
	var occ_root: Node = mw.get_node_or_null("LandmarksRoot/LandmarkOccluders")
	if _assert_not_null(landmarks_root, "T5_40: MainWorld missing LandmarksRoot") and _assert_not_null(occ_root, "T5_40: MainWorld missing LandmarksRoot/LandmarkOccluders"):
		var occ_children: Array[Node] = occ_root.get_children()
		_assert_eq(occ_children.size(), 24,
			"T5_40: Expected exact 24 BoxOccluder3D instances under LandmarksRoot/LandmarkOccluders")
		_assert_true(occ_root.get_node_or_null("Occ_WALC") == null,
			"T5_40: Occ_WALC must be absent (WALC has accessible playable interior)")

		var occ_aabbs: Array[Dictionary] = []
		var walc_interior := AABB(Vector3(76.0, 0.0, 17.0), Vector3(58.0, 22.0, 76.0))
		for ch: Node in occ_children:
			var cname: String = String(ch.name)
			_assert_false(cname.to_lower().contains("walc"),
				"T5_40: Occluder must not target WALC: %s" % cname)
			if not _assert_true(ch is OccluderInstance3D, "T5_40: Child is not OccluderInstance3D: %s" % cname):
				continue
			var oi: OccluderInstance3D = ch as OccluderInstance3D
			if not _assert_true(oi.occluder is BoxOccluder3D, "T5_40: Occluder is not BoxOccluder3D: %s" % cname):
				continue
			var box: BoxOccluder3D = oi.occluder as BoxOccluder3D
			var sz: Vector3 = box.size
			var pos: Vector3 = oi.global_position
			_assert_true(sz.is_finite() and sz.x > 0.0 and sz.y > 0.0 and sz.z > 0.0,
				"T5_40: BoxOccluder3D size must be finite & positive: %s" % cname)
			_assert_finite_vec3(pos, "T5_40: BoxOccluder3D global_position must be finite: %s" % cname)
			var aabb := AABB(pos - sz * 0.5, sz)
			_assert_ge(aabb.position.y, 0.0,
				"T5_40: Occluder min_y must be >= 0.0 (zero -12m Steam Tunnel overlap): %s" % cname)
			_assert_false(aabb.intersects(walc_interior),
				"T5_40: Occluder overlaps WALC playable interior: %s" % cname)
			occ_aabbs.append({"name": cname, "aabb": aabb})

		# Collect all solid StaticBody3D BoxShape3D colliders under LandmarksRoot
		var solid_boxes: Array[Dictionary] = []
		var stack: Array[Node] = [landmarks_root]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur == occ_root:
				continue
			if cur is CollisionShape3D:
				var cs: CollisionShape3D = cur as CollisionShape3D
				var pnode: Node = cs.get_parent()
				if pnode is StaticBody3D and cs.shape is BoxShape3D and not cs.disabled:
					solid_boxes.append({
						"inv_xf": cs.global_transform.affine_inverse(),
						"half": (cs.shape as BoxShape3D).size * 0.5,
					})
			for c2: Node in cur.get_children():
				stack.append(c2)

		_assert_gt(float(solid_boxes.size()), 0.0, "T5_40: LandmarksRoot must contain solid StaticBody3D BoxShape3D colliders")

		# Verify all 8 corners of all 24 occluders are strictly enclosed inside solid landmark colliders
		var unenclosed_corners: int = 0
		for orec: Dictionary in occ_aabbs:
			var oa: AABB = orec["aabb"] as AABB
			for ci: int in range(8):
				var corner: Vector3 = oa.get_endpoint(ci)
				var enclosed: bool = false
				for sbox: Dictionary in solid_boxes:
					var inv_xf: Transform3D = sbox["inv_xf"] as Transform3D
					var half: Vector3 = sbox["half"] as Vector3
					var lp: Vector3 = inv_xf * corner
					if absf(lp.x) <= half.x + 0.05 and absf(lp.y) <= half.y + 0.05 and absf(lp.z) <= half.z + 0.05:
						enclosed = true
						break
				if not enclosed:
					unenclosed_corners += 1
		_assert_eq(unenclosed_corners, 0,
			"T5_40: All 8 corners of all 24 BoxOccluder3Ds must lie inside solid LandmarksRoot colliders")

		# Verify 0 overlaps with gameplay nodes (Player, Vehicles, Interactables, NPCs, TargetGallery, StuntJumps)
		var gameplay_nodes: Array[Node3D] = []
		var player_n: Node = mw.get_node_or_null("Player")
		if player_n is Node3D:
			gameplay_nodes.append(player_n as Node3D)
		for grp_name: StringName in [
			&"vehicles", &"blue_light_callbox", &"boiler_key_doors",
			&"hackable_terminals", &"audio_logs", &"professor_witt_npc",
			&"story_ally_npc", &"activity_hub_marker", &"mission_coronas",
		]:
			for gn: Node in get_tree().get_nodes_in_group(grp_name):
				if is_instance_valid(gn) and gn is Node3D and mw.is_ancestor_of(gn):
					gameplay_nodes.append(gn as Node3D)
		var intr_root: Node = mw.get_node_or_null("InteractablesRoot")
		if intr_root != null:
			for ich: Node in intr_root.get_children():
				if ich is Node3D:
					gameplay_nodes.append(ich as Node3D)
		var stunts_n: Node = mw.get_node_or_null("StuntJumpManager")
		if stunts_n != null:
			for sch: Node in stunts_n.get_children():
				if sch is Node3D:
					gameplay_nodes.append(sch as Node3D)

		var gameplay_overlaps: int = 0
		for g3: Node3D in gameplay_nodes:
			var gp: Vector3 = g3.global_position
			if not gp.is_finite():
				continue
			for orec: Dictionary in occ_aabbs:
				var oa: AABB = orec["aabb"] as AABB
				if oa.has_point(gp):
					gameplay_overlaps += 1
					break
		_assert_eq(gameplay_overlaps, 0,
			"T5_40: Zero gameplay nodes (player/vehicles/interactables/NPCs/ramps) may overlap BoxOccluder3Ds")

		# Verify 0 pedestrian spawn overlaps
		var crowd_node: Node = mw.find_child("PedestrianCrowdManager", true, false)
		if _assert_not_null(crowd_node, "T5_40: MainWorld missing PedestrianCrowdManager"):
			var peds_var: Variant = crowd_node.call(&"get_pedestrian_positions")
			var ped_overlaps: int = 0
			if peds_var is Array:
				for pv: Variant in (peds_var as Array):
					if pv is Vector3 and (pv as Vector3).is_finite():
						var ped_pos: Vector3 = pv as Vector3
						for orec: Dictionary in occ_aabbs:
							if (orec["aabb"] as AABB).has_point(ped_pos):
								ped_overlaps += 1
								break
			_assert_eq(ped_overlaps, 0, "T5_40: Zero pedestrian spawns may overlap BoxOccluder3Ds")

	mw.queue_free()
	await _step_frames(3)
	var eb_post: int = _count_event_bus_connections()
	var orph_post: int = _get_orphan_count()
	_assert_eq(eb_post, eb_pre, "T5_40: MainWorld teardown leaked EventBus connections (before=%d after=%d)" % [eb_pre, eb_post])
	_assert_true(orph_post <= orph_pre, "T5_40: MainWorld teardown leaked orphan nodes (before=%d after=%d)" % [orph_pre, orph_post])


# ==============================================================================
# T5_41: M_REMASTER_UI 6 OFL Fonts, Zero Legacy Fonts, 3D Witt Bust Portraits,
#        [F2] 4096MB VRAM & Live Vulkan Badge, 0 Slop, 1080p/1440p HUD & B37
# ==============================================================================

func _t5_41_editorial_ui_fonts_hud_and_reattach() -> void:
	var ui_tf: Script = _load_script("res://ui/UIThemeFactory.gd")
	var eb: Node = _get_autoload(&"EventBus")
	var witt: Node = _get_autoload(&"ProfessorWittAdvisor")
	if ui_tf == null or not _assert_not_null(eb, "EventBus missing") or not _assert_not_null(witt, "ProfessorWittAdvisor missing"):
		return

	# 1. Exact 6 static SIL OFL TTF fonts on disk & zero deleted legacy fonts
	var expected_fonts: Array[String] = [
		"res://assets/fonts/IBMPlexMono-Bold.ttf",
		"res://assets/fonts/IBMPlexMono-Regular.ttf",
		"res://assets/fonts/Inter-Medium.ttf",
		"res://assets/fonts/Inter-Regular.ttf",
		"res://assets/fonts/SpaceGrotesk-Bold.ttf",
		"res://assets/fonts/SpaceGrotesk-SemiBold.ttf",
	]
	expected_fonts.sort()
	var found_fonts: Array[String] = _find_files_recursive("res://assets/fonts", ".ttf")
	_assert_eq(found_fonts, expected_fonts, "T5_41: assets/fonts must contain exact 6 SIL OFL TTF files")

	var deleted_legacy_fonts: Array[String] = [
		"res://assets/fonts/ChakraPetch-Bold.ttf",
		"res://assets/fonts/ChakraPetch-SemiBold.ttf",
		"res://assets/fonts/JetBrainsMono-Bold.ttf",
		"res://assets/fonts/JetBrainsMono-Regular.ttf",
		"res://assets/fonts/SpaceGrotesk-Medium.ttf",
		"res://assets/fonts/SpaceGrotesk-Regular.ttf",
	]
	for leg_path: String in deleted_legacy_fonts:
		_assert_false(FileAccess.file_exists(leg_path), "T5_41: Deleted legacy font still exists: %s" % leg_path)

	var inter_reg_var: Variant = ui_tf.call(&"get_font", &"body_regular")
	_assert_true(inter_reg_var is Font, "T5_41: UIThemeFactory body_regular must return Font")
	for role_sn: StringName in [&"display_bold", &"display_semibold", &"mono_bold", &"mono_regular"]:
		var f_var: Variant = ui_tf.call(&"get_font", role_sn)
		if _assert_true(f_var is FontFile, "T5_41: Role '%s' must load FontFile" % String(role_sn)):
			var ff: FontFile = f_var as FontFile
			_assert_true(ff.fallbacks.has(inter_reg_var),
				"T5_41: Role '%s' must include Inter-Regular fallback" % String(role_sn))

	# 2. All 6 1500x2000 3D Witt bust portraits load cleanly in AdvisorPanel
	var sb: Node3D = _get_sandbox()
	var adv_panel: Node = _instantiate_scene("res://ui/AdvisorPanel.tscn", sb)
	if adv_panel != null:
		await _step_frames(1)
		var exprs: Array[StringName] = [&"calm", &"encouraging", &"concerned", &"skeptical", &"profile_left", &"profile_right"]
		for expr: StringName in exprs:
			var ptex_var: Variant = witt.call(&"get_portrait_texture", expr)
			if _assert_true(ptex_var is Texture2D, "T5_41: Witt portrait missing for '%s'" % String(expr)):
				var ptex: Texture2D = ptex_var as Texture2D
				_assert_eq(ptex.get_width(), 1500, "T5_41: Witt 3D bust '%s' width must be 1500" % String(expr))
				_assert_eq(ptex.get_height(), 2000, "T5_41: Witt 3D bust '%s' height must be 2000" % String(expr))
			adv_panel.call(&"show_advisor_message", expr, "Check telemetry near Knoy Hall.", 4.0, true)
			var prect: TextureRect = adv_panel.get("_portrait_rect") as TextureRect
			if _assert_not_null(prect, "T5_41: AdvisorPanel missing _portrait_rect"):
				_assert_true(prect.texture is Texture2D, "T5_41: AdvisorPanel _portrait_rect must bind texture for '%s'" % String(expr))
		_assert_no_editorial_slop_in_tree(adv_panel, "AdvisorPanel")
		adv_panel.queue_free()
		await _step_frames(1)

	# 3. GraphicsMenu 4096 MB VRAM budget, live Vulkan badge (no "1.3"), and 0 slop across Title/Menus/Minigames
	var gm_script: Script = _load_script("res://ui/GraphicsMenu.gd")
	if gm_script != null:
		_assert_eq(float(gm_script.get("VRAM_BUDGET_MB")), 4096.0,
			"T5_41: GraphicsMenu.VRAM_BUDGET_MB must be 4096.0")

	var title_node: Node = _instantiate_scene("res://ui/TitleScreen.tscn", sb)
	if title_node != null:
		await _step_frames(1)
		_assert_no_editorial_slop_in_tree(title_node, "TitleScreen")
		title_node.queue_free()
		await _step_frames(2)

	var gm_standalone: Node = _instantiate_script_node("res://ui/GraphicsMenu.gd", sb)
	if gm_standalone != null:
		await _step_frames(1)
		var badge: String = str(gm_standalone.call(&"_get_vulkan_renderer_badge"))
		_assert_true(badge.contains("VULKAN"), "T5_41: GraphicsMenu Vulkan badge must mention VULKAN")
		_assert_false(badge.contains("1.3"), "T5_41: GraphicsMenu Vulkan badge must NOT hardcode '1.3' (got '%s')" % badge)
		gm_standalone.call(&"open_menu")
		await _step_frames(1)
		_assert_no_editorial_slop_in_tree(gm_standalone, "GraphicsMenu")
		gm_standalone.call(&"close_menu")
		gm_standalone.queue_free()
		await _step_frames(1)

	# 4. 1080p & 1440p unclipped HUD + dynamic AureliusBanner / BossHealthBar offset & collapse return + Menus/Modal/Minigames slop check
	var svp := SubViewport.new()
	svp.name = "T5_41_HUDViewport"
	svp.size = Vector2i(1920, 1080)
	svp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	sb.add_child(svp)

	var hud: Node = _instantiate_scene("res://ui/HUD.tscn", svp)
	if hud == null:
		return
	await _step_frames(2)

	# Check MenusOverlay (all 5 tabs), StoryAllyModal & all 3 minigame modals for 0 slop
	var mo_var: Variant = hud.call(&"get_menus_overlay")
	if _assert_true(mo_var is Control, "T5_41: HUD missing MenusOverlay"):
		var mo_ctrl: Control = mo_var as Control
		for tab_sn: StringName in [&"pause", &"garage", &"logs", &"provost", &"activities"]:
			mo_ctrl.call(&"open_menu", tab_sn)
			await _step_frames(1)
			_assert_no_editorial_slop_in_tree(mo_ctrl, "MenusOverlay[%s]" % String(tab_sn))
		mo_ctrl.call(&"close_menu")

	hud.call(&"open_npc_modal", {"ally_id": &"elena_vance", "pause_tree": false})
	await _step_frames(1)
	var sam_var: Variant = hud.get("_story_ally_modal")
	if _assert_true(sam_var is Control, "T5_41: HUD missing StoryAllyModal"):
		_assert_no_editorial_slop_in_tree(sam_var as Node, "StoryAllyModal")
		(sam_var as Control).call(&"close_modal")

	for mg_id: StringName in [&"boilerkey_breach", &"circuit_overclock", &"boilermaker_trivia"]:
		hud.call(&"open_minigame", mg_id, {"pause_tree": false})
		await _step_frames(1)
		var mg_ctrl_var: Variant = hud.call(&"get_minigame_modal", mg_id)
		if _assert_true(mg_ctrl_var is Control, "T5_41: HUD missing minigame modal '%s'" % String(mg_id)):
			_assert_no_editorial_slop_in_tree(mg_ctrl_var as Node, "Minigame[%s]" % String(mg_id))
			(mg_ctrl_var as Control).call(&"close_modal")

	# Long multi-line AureliusBanner + visible BossHealthBar at 1920x1080 and 2560x1440
	var banner_var: Variant = hud.call(&"get_aurelius_banner")
	var boss_panel: Control = hud.get_node_or_null("HUDRoot/BossHealthBar") as Control
	var long_pa: String = "Academic Probation Directive 18: Present BoilerKey credentials immediately at Hovde Hall checkpoint or face full autonomous containment across Memorial Mall and Engineering Mall."

	for vp_sz: Vector2i in [Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		svp.size = vp_sz
		var hud_root: Control = hud.get_node_or_null("HUDRoot") as Control
		if hud_root != null:
			hud_root.size = Vector2(vp_sz)
		await _step_frames(2)
		if boss_panel != null:
			boss_panel.visible = true
		if banner_var is Control:
			(banner_var as Control).call(&"show_broadcast", "AURELIUS", long_pa, 3, 8.0)
		await _step_frames(2)

		var zones_var: Variant = hud.call(&"get_hud_zone_rects")
		if zones_var is Dictionary:
			var zones: Dictionary = zones_var as Dictionary
			var vp_rect := Rect2(Vector2.ZERO, Vector2(vp_sz))
			for zname: Variant in zones.keys():
				var zrect: Rect2 = zones[zname] as Rect2
				var zctrl: Control = hud_root.get_node_or_null(str(zname)) as Control if hud_root != null else null
				if zctrl == null or not zctrl.visible:
					continue
				_assert_true(
					zrect.position.x >= -1.0 and zrect.position.y >= -1.0
					and zrect.end.x <= vp_rect.size.x + 1.0 and zrect.end.y <= vp_rect.size.y + 1.0,
					"T5_41: HUD zone '%s' clipped outside %dx%d viewport (rect=%s)" % [str(zname), vp_sz.x, vp_sz.y, str(zrect)]
				)
			if zones.has("AureliusBanner") and zones.has("BossHealthBar"):
				var br: Rect2 = zones["AureliusBanner"] as Rect2
				var bhr: Rect2 = zones["BossHealthBar"] as Rect2
				_assert_ge(bhr.position.y, br.end.y - 0.5,
					"T5_41: BossHealthBar overlaps expanded AureliusBanner at %dx%d (banner_end=%.1f boss_top=%.1f)" % [
						vp_sz.x, vp_sz.y, br.end.y, bhr.position.y
					])

		if banner_var is Control:
			(banner_var as Control).call(&"dismiss")
		await _step_frames(2)
		if boss_panel != null:
			_assert_true(is_equal_approx(boss_panel.offset_top, 108.0),
				"T5_41: BossHealthBar must return to baseline offset_top=108.0 on banner dismiss (got %.1f)" % boss_panel.offset_top)

	_assert_no_editorial_slop_in_tree(hud, "HUD")
	hud.queue_free()
	svp.queue_free()
	await _step_frames(2)

	# 5. B37: Detach & Re-Attach EventBus + Viewport.size_changed + Minimap draw recovery with 0 leaks
	var eb_b37_pre: int = _count_event_bus_connections()
	var orph_b37_pre: int = _get_orphan_count()

	var hud2: Node = _instantiate_scene("res://ui/HUD.tscn", sb)
	if hud2 == null:
		return
	await _step_frames(1)

	var mo2: Control = hud2.call(&"get_menus_overlay") as Control
	var gm2: Control = hud2.call(&"get_graphics_menu") as Control
	var sam2: Control = hud2.get("_story_ally_modal") as Control
	var mm2: Node = hud2.call(&"get_minimap") as Node
	var mm2_ov: Control = hud2.get_node_or_null("HUDRoot/MinimapSlot/MinimapOverlay") as Control
	var root_vp: Viewport = get_viewport()

	var hud_eb_before: int = _count_event_bus_connections_for_target(hud2)
	var mo_eb_before: int = _count_event_bus_connections_for_target(mo2)
	var gm_eb_before: int = _count_event_bus_connections_for_target(gm2)
	var mm_eb_before: int = _count_event_bus_connections_for_target(mm2)

	_assert_gt(float(hud_eb_before), 0.0, "T5_41(B37): HUD must have EventBus connections before detach")
	_assert_gt(float(mo_eb_before), 0.0, "T5_41(B37): MenusOverlay must have EventBus connections before detach")
	_assert_gt(float(gm_eb_before), 0.0, "T5_41(B37): GraphicsMenu must have EventBus connections before detach")
	_assert_gt(float(mm_eb_before), 0.0, "T5_41(B37): MinimapSubViewport must have EventBus connections before detach")

	# Detach entire HUD subtree
	sb.remove_child(hud2)
	_assert_eq(_count_event_bus_connections_for_target(hud2), 0, "T5_41(B37): HUD must disconnect EventBus on detach")
	_assert_eq(_count_event_bus_connections_for_target(mo2), 0, "T5_41(B37): MenusOverlay must disconnect EventBus on detach")
	_assert_eq(_count_event_bus_connections_for_target(gm2), 0, "T5_41(B37): GraphicsMenu must disconnect EventBus on detach")
	_assert_eq(_count_event_bus_connections_for_target(mm2), 0, "T5_41(B37): MinimapSubViewport must disconnect EventBus on detach")
	if root_vp != null:
		_assert_false(root_vp.size_changed.is_connected(Callable(mo2, &"_sync_standalone_rect")),
			"T5_41(B37): MenusOverlay must disconnect vp.size_changed on detach")
		_assert_false(root_vp.size_changed.is_connected(Callable(gm2, &"_sync_standalone_rect")),
			"T5_41(B37): GraphicsMenu must disconnect vp.size_changed on detach")
		_assert_false(root_vp.size_changed.is_connected(Callable(sam2, &"_sync_viewport_layout")),
			"T5_41(B37): StoryAllyModal must disconnect vp.size_changed on detach")
	if mm2_ov != null and mm2 != null:
		_assert_false(mm2_ov.draw.is_connected(Callable(mm2, &"_draw_minimap_radar")),
			"T5_41(B37): MinimapSubViewport must disconnect _mini_overlay.draw on detach")

	# Re-attach entire HUD subtree
	sb.add_child(hud2)
	await _step_frames(1)
	_assert_eq(_count_event_bus_connections_for_target(hud2), hud_eb_before,
		"T5_41(B37): HUD must restore exact EventBus connections on re-attach")
	_assert_eq(_count_event_bus_connections_for_target(mo2), mo_eb_before,
		"T5_41(B37): MenusOverlay must restore exact EventBus connections on re-attach")
	_assert_eq(_count_event_bus_connections_for_target(gm2), gm_eb_before,
		"T5_41(B37): GraphicsMenu must restore exact EventBus connections on re-attach")
	_assert_eq(_count_event_bus_connections_for_target(mm2), mm_eb_before,
		"T5_41(B37): MinimapSubViewport must restore exact EventBus connections on re-attach")
	if root_vp != null:
		_assert_true(root_vp.size_changed.is_connected(Callable(mo2, &"_sync_standalone_rect")),
			"T5_41(B37): MenusOverlay must reconnect vp.size_changed on re-attach")
		_assert_true(root_vp.size_changed.is_connected(Callable(gm2, &"_sync_standalone_rect")),
			"T5_41(B37): GraphicsMenu must reconnect vp.size_changed on re-attach")
		_assert_true(root_vp.size_changed.is_connected(Callable(sam2, &"_sync_viewport_layout")),
			"T5_41(B37): StoryAllyModal must reconnect vp.size_changed on re-attach")
	if mm2_ov != null and mm2 != null:
		_assert_true(mm2_ov.draw.is_connected(Callable(mm2, &"_draw_minimap_radar")),
			"T5_41(B37): MinimapSubViewport must reconnect _mini_overlay.draw on re-attach")

	# Verify live signal reactivity after re-attach
	eb.emit_signal(&"heat_level_changed", 3, 450.0)
	_assert_eq(int(hud2.get("_heat_stars")), 3, "T5_41(B37): Re-attached HUD must react to EventBus.heat_level_changed")
	eb.emit_signal(&"garage_opened", &"veh_pupd_interceptor")
	_assert_true(mo2.visible, "T5_41(B37): Re-attached MenusOverlay must react to EventBus.garage_opened")
	mo2.call(&"close_menu")
	eb.emit_signal(&"graphics_preset_changed", &"HIGH")
	_assert_true(gm2.has_method(&"refresh_telemetry"), "T5_41(B37): Re-attached GraphicsMenu must stay responsive")

	hud2.queue_free()
	await _step_frames(2)
	_assert_eq(_count_event_bus_connections(), eb_b37_pre, "T5_41(B37): HUD re-attach test leaked EventBus connections")
	_assert_true(_get_orphan_count() <= orph_b37_pre, "T5_41(B37): HUD re-attach test leaked orphan nodes")


func _assert_no_editorial_slop_in_tree(root: Node, label_ctx: String) -> void:
	var slash_pair: String = "/" + "/"
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		var txt: String = ""
		if cur is Label:
			txt = (cur as Label).text
		elif cur is Button:
			txt = (cur as Button).text
		elif cur is RichTextLabel:
			txt = (cur as RichTextLabel).text
		if not txt.is_empty():
			var upper: String = txt.to_upper()
			_assert_false(txt.contains(slash_pair),
				"T5_41: Forbidden '//' slop in %s (%s): '%s'" % [label_ctx, cur.name, txt])
			_assert_false(upper.contains("VULKAN 1.3"),
				"T5_41: Forbidden hardcoded 'VULKAN 1.3' in %s (%s): '%s'" % [label_ctx, cur.name, txt])
			_assert_false(upper.contains("2800 MB") or upper.contains("2,800 MB"),
				"T5_41: Forbidden legacy '2800 MB' cap in %s (%s): '%s'" % [label_ctx, cur.name, txt])
		for ch: Node in cur.get_children():
			stack.append(ch)


# ==============================================================================
# T5_42: All 3 User Audio Fixes (CLI Live vs Dummy, 0.20s/4096 Buffers,
#        Grounded Parked-Vehicle Silence Gate) & B34 Audio Detach/Re-Attach
# ==============================================================================

func _t5_42_audio_fixes_silence_gate_and_reattach() -> void:
	# 1. CLI Audio Driver Contracts: run_game.bat live vs run_e2e_suite.ps1 & run_tier5.ps1 Dummy
	var bat_text: String = FileAccess.get_file_as_string("res://run_game.bat")
	_assert_false(bat_text.is_empty(), "T5_42: run_game.bat must exist and be non-empty")
	_assert_false(bat_text.to_lower().contains("--audio-driver") and bat_text.to_lower().contains("dummy"),
		"T5_42: run_game.bat MUST keep real live audio (no --audio-driver Dummy)")

	var e2e_ps1: String = FileAccess.get_file_as_string("res://tests/run_e2e_suite.ps1")
	var vis_idx: int = e2e_ps1.find("function Invoke-VisualPhase")
	_assert_ge(float(vis_idx), 0.0, "T5_42: tests/run_e2e_suite.ps1 missing Invoke-VisualPhase")
	if vis_idx >= 0:
		var vis_slice: String = e2e_ps1.substr(vis_idx, mini(2500, e2e_ps1.length() - vis_idx))
		_assert_true(vis_slice.contains("--audio-driver") and vis_slice.contains("Dummy"),
			"T5_42: Invoke-VisualPhase in run_e2e_suite.ps1 must enforce --audio-driver Dummy")

	var t5_ps1: String = FileAccess.get_file_as_string("res://tests/tier5/run_tier5.ps1")
	_assert_true(t5_ps1.contains("--audio-driver") and t5_ps1.contains("Dummy"),
		"T5_42: tests/tier5/run_tier5.ps1 must enforce --audio-driver Dummy")

	# 2. BUFFER_LENGTH_SEC == 0.20 & MAX_PUSH_FRAMES_PER_TICK == 4096 across all 3 generators
	var eng_scr: Script = _load_script("res://audio/EngineAudioNode3D.gd")
	var seq_scr: Script = _load_script("res://audio/SynthwaveSequencer.gd")
	var voc_scr: Script = _load_script("res://audio/AureliusVocoder.gd")
	if eng_scr == null or seq_scr == null or voc_scr == null:
		return
	for pair: Array in [
		["EngineAudioNode3D", eng_scr],
		["SynthwaveSequencer", seq_scr],
		["AureliusVocoder", voc_scr],
	]:
		var sname: String = str(pair[0])
		var scr: Script = pair[1] as Script
		_assert_true(is_equal_approx(float(scr.get("BUFFER_LENGTH_SEC")), 0.20),
			"T5_42: %s.BUFFER_LENGTH_SEC must be 0.20" % sname)
		_assert_eq(int(scr.get("MAX_PUSH_FRAMES_PER_TICK")), 4096,
			"T5_42: %s.MAX_PUSH_FRAMES_PER_TICK must be 4096" % sname)

	# 3. Grounded parked-vehicle silence gate across all 4 vehicles + offline PCM parity + NaN/INF resilience
	var sb: Node3D = _get_sandbox()
	var vehicle_specs: Array[Array] = [
		["BoilermakerSpecial", "res://entities/vehicles/BoilermakerSpecial.tscn", &"locomotive_v8"],
		["InterceptorEV", "res://entities/vehicles/InterceptorEV.tscn", &"pursuit_ev"],
		["StarshipCarrier", "res://entities/vehicles/StarshipCarrier.tscn", &"utility_twin"],
		["HoverMicro", "res://entities/vehicles/HoverMicro.tscn", &"scooter_ev"],
	]
	for vspec: Array in vehicle_specs:
		var vlabel: String = str(vspec[0])
		var vpath: String = str(vspec[1])
		var prof_id: StringName = vspec[2] as StringName
		var veh: Node = _instantiate_scene(vpath, sb)
		if veh == null:
			continue
		await _step_frames(1)
		var ea: Node = veh.get("_engine_audio") as Node
		if _assert_not_null(ea, "T5_42: %s missing _engine_audio" % vlabel):
			ea.set("allow_dummy_driver_playback", true)
			await _step_frames(2)
			var pl: AudioStreamPlayer3D = ea.get("_player") as AudioStreamPlayer3D
			_assert_false(bool(ea.call(&"is_engine_active")), "T5_42: %s parked engine must start inactive" % vlabel)
			_assert_true(pl != null and not pl.playing, "T5_42: %s parked vehicle must be strictly silent on spawn" % vlabel)

			# Wake on enter_driver -> stop on exit_driver
			var drv := Node3D.new()
			sb.add_child(drv)
			_assert_true(bool(veh.call(&"enter_driver", drv)), "T5_42: %s enter_driver() must succeed" % vlabel)
			_assert_true(bool(ea.call(&"is_engine_active")), "T5_42: %s engine must wake on enter_driver()" % vlabel)
			_assert_true(pl != null and pl.playing and pl.has_stream_playback(),
				"T5_42: %s live playback must engage on enter_driver()" % vlabel)
			veh.call(&"exit_driver")
			_assert_false(bool(ea.call(&"is_engine_active")), "T5_42: %s engine must deactivate on exit_driver()" % vlabel)
			for _k: int in range(8):
				ea.call(&"_process", 0.08)
			_assert_true(pl != null and not pl.playing, "T5_42: %s parked engine must return to stopped silence after exit_driver()" % vlabel)
			drv.free()

			# Wake on throttle/movement/horn -> return to stopped silence
			ea.call(&"update_telemetry", 0.5, 0.4, 0.0, 6.0)
			ea.call(&"_process", 0.05)
			_assert_true(pl != null and pl.playing, "T5_42: %s must wake on throttle/movement" % vlabel)
			ea.call(&"update_telemetry", 0.15, 0.0, 0.0, 0.0)
			for _k2: int in range(8):
				ea.call(&"_process", 0.08)
			_assert_true(pl != null and not pl.playing, "T5_42: %s must return to silence when stationary" % vlabel)

			ea.call(&"trigger_horn", false)
			ea.call(&"_process", 0.05)
			_assert_true(pl != null and pl.playing, "T5_42: %s must wake on horn trigger" % vlabel)
			ea.call(&"stop_horn")
			for _k3: int in range(8):
				ea.call(&"_process", 0.08)
			_assert_true(pl != null and not pl.playing, "T5_42: %s must return to silence after horn expiry" % vlabel)

			# NaN/INF resilience
			ea.call(&"update_telemetry", NAN, INF, -INF, NAN)
			ea.call(&"_process", NAN)
			ea.call(&"_process", INF)
			_assert_finite_float(float(ea.get("_rpm_norm")), "T5_42: %s _rpm_norm must stay finite" % vlabel)

			# Offline PCM parity (2048 finite frames, RMS > 0.1)
			var pcm_var: Variant = eng_scr.call(&"synthesize_profile_buffer", prof_id, 2048, 0.65, false, false, 0.0, 18.0)
			if _assert_true(pcm_var is PackedVector2Array, "T5_42: %s offline PCM must return PackedVector2Array" % vlabel):
				var pcm: PackedVector2Array = pcm_var as PackedVector2Array
				_assert_eq(pcm.size(), 2048, "T5_42: %s offline PCM must have 2048 frames" % vlabel)
				var sum_sq: float = 0.0
				var all_fin: bool = true
				for f: Vector2 in pcm:
					if not is_finite(f.x) or not is_finite(f.y):
						all_fin = false
						break
					sum_sq += 0.5 * (f.x * f.x + f.y * f.y)
				_assert_true(all_fin, "T5_42: %s offline PCM contains non-finite samples" % vlabel)
				_assert_gt(sqrt(sum_sq / maxf(1.0, float(pcm.size()))), 0.1,
					"T5_42: %s offline PCM RMS must exceed 0.1" % vlabel)

		veh.queue_free()
		await _step_frames(1)

	# 4. B34: Detach & Re-Attach Recovery across EngineAudioNode3D, SynthwaveSequencer, AureliusVocoder & InterceptorEV
	var eb: Node = _get_autoload(&"EventBus")
	var eb_b34_pre: int = _count_event_bus_connections()

	# 4A: EngineAudioNode3D standalone
	var eng: Node = _instantiate_script_node("res://audio/EngineAudioNode3D.gd", sb)
	if eng != null:
		eng.set("allow_dummy_driver_playback", true)
		await _step_frames(1)
		eng.call(&"set_engine_active", true)
		var epl: AudioStreamPlayer3D = eng.get("_player") as AudioStreamPlayer3D
		_assert_true(epl != null and epl.playing and epl.has_stream_playback(),
			"T5_42(B34): EngineAudioNode3D must play before detach")
		sb.remove_child(eng)
		_assert_true(epl != null and epl.stream == null, "T5_42(B34): EngineAudioNode3D._exit_tree() must release stream")
		_assert_eq(float(eng.get("_live_gain_smooth")), 0.0, "T5_42(B34): _exit_tree() must zero _live_gain_smooth")
		_assert_eq(float(eng.get("_horn_timer")), 0.0, "T5_42(B34): _exit_tree() must zero _horn_timer")
		sb.add_child(eng)
		await _step_frames(1)
		_assert_true(epl != null and epl.stream is AudioStreamGenerator and is_equal_approx((epl.stream as AudioStreamGenerator).buffer_length, 0.20),
			"T5_42(B34): EngineAudioNode3D re-attach must restore AudioStreamGenerator(0.20)")
		eng.call(&"set_engine_active", true)
		_assert_true(epl != null and epl.playing and epl.has_stream_playback(),
			"T5_42(B34): EngineAudioNode3D must restore native playback after re-attach")
		eng.queue_free()

	# 4B: SynthwaveSequencer standalone + EventBus recovery
	var seq: Node = _instantiate_script_node("res://audio/SynthwaveSequencer.gd", sb)
	if seq != null and eb != null:
		seq.set("allow_dummy_driver_playback", true)
		await _step_frames(1)
		seq.call(&"start")
		var spl: AudioStreamPlayer = seq.get("_player") as AudioStreamPlayer
		eb.emit_signal(&"heat_level_changed", 3, 450.0)
		_assert_eq(int(seq.call(&"get_heat_level")), 3, "T5_42(B34): SynthwaveSequencer heat before detach must be 3")
		sb.remove_child(seq)
		_assert_true(spl != null and spl.stream == null, "T5_42(B34): SynthwaveSequencer._exit_tree() must release stream")
		_assert_eq(_count_event_bus_connections_for_target(seq), 0, "T5_42(B34): SynthwaveSequencer must disconnect EventBus on detach")
		sb.add_child(seq)
		await _step_frames(1)
		_assert_true(spl != null and spl.stream is AudioStreamGenerator and is_equal_approx((spl.stream as AudioStreamGenerator).buffer_length, 0.20),
			"T5_42(B34): SynthwaveSequencer re-attach must restore AudioStreamGenerator(0.20)")
		eb.emit_signal(&"heat_level_changed", 5, 950.0)
		_assert_eq(int(seq.call(&"get_heat_level")), 5,
			"T5_42(B34): Re-attached SynthwaveSequencer must track EventBus.heat_level_changed")
		seq.call(&"start")
		_assert_true(spl != null and spl.playing and spl.has_stream_playback(),
			"T5_42(B34): Re-attached SynthwaveSequencer must restore native playback")
		seq.queue_free()

	# 4C: AureliusVocoder standalone
	var voc: Node = _instantiate_script_node("res://audio/AureliusVocoder.gd", sb)
	if voc != null:
		voc.set("allow_dummy_driver_playback", true)
		await _step_frames(1)
		voc.call(&"speak", "Protocol Boilermaker diagnostic active.", 2.0)
		var vpl: AudioStreamPlayer = voc.get("_player") as AudioStreamPlayer
		_assert_true(vpl != null and vpl.playing and vpl.has_stream_playback(),
			"T5_42(B34): AureliusVocoder must play before detach")
		sb.remove_child(voc)
		_assert_true(vpl != null and vpl.stream == null, "T5_42(B34): AureliusVocoder._exit_tree() must release stream")
		sb.add_child(voc)
		await _step_frames(1)
		_assert_true(vpl != null and vpl.stream is AudioStreamGenerator and is_equal_approx((vpl.stream as AudioStreamGenerator).buffer_length, 0.20),
			"T5_42(B34): AureliusVocoder re-attach must restore AudioStreamGenerator(0.20)")
		voc.call(&"speak", "Resuming campus broadcast.", 2.0)
		_assert_true(vpl != null and vpl.playing and vpl.has_stream_playback(),
			"T5_42(B34): Re-attached AureliusVocoder must restore native playback")
		voc.queue_free()

	# 4D: Re-attached InterceptorEV.tscn starts strictly silent & plays on enter_driver()
	var iev: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sb)
	if iev != null:
		await _step_frames(1)
		var iea: Node = iev.get("_engine_audio") as Node
		if iea != null:
			iea.set("allow_dummy_driver_playback", true)
			var ipl: AudioStreamPlayer3D = iea.get("_player") as AudioStreamPlayer3D
			sb.remove_child(iev)
			sb.add_child(iev)
			await _step_frames(2)
			_assert_true(ipl != null and ipl.stream is AudioStreamGenerator and is_equal_approx((ipl.stream as AudioStreamGenerator).buffer_length, 0.20),
				"T5_42(B34): Re-attached InterceptorEV must restore AudioStreamGenerator(0.20)")
			_assert_true(ipl != null and not ipl.playing,
				"T5_42(B34): Re-attached parked InterceptorEV must start strictly silent")
			var drv_iev := Node3D.new()
			sb.add_child(drv_iev)
			_assert_true(bool(iev.call(&"enter_driver", drv_iev)), "T5_42(B34): Re-attached InterceptorEV enter_driver() must succeed")
			_assert_true(ipl != null and ipl.playing and ipl.has_stream_playback(),
				"T5_42(B34): Re-attached InterceptorEV must play live engine audio on enter_driver()")
			iev.call(&"exit_driver")
			drv_iev.free()
		iev.queue_free()

	await _step_frames(2)
	_assert_eq(_count_event_bus_connections(), eb_b34_pre, "T5_42(B34): Audio re-attach tests leaked EventBus connections")


# ==============================================================================
# T5_43: VehicleController Deferred Area3D, External Camera Proximity Cockpit
#        Hygiene & B35 Freed-Driver Safety
# ==============================================================================

func _t5_43_vehicle_deferred_area_proximity_and_freed_driver() -> void:
	var sb: Node3D = _get_sandbox()
	var orph_pre: int = _get_orphan_count()

	# 1. BoilermakerSpecial deferred Area3D (_entry_zone & _cowcatcher_area) 0-error frame-0 / valid frame-1
	var bms: Node = _instantiate_scene("res://entities/vehicles/BoilermakerSpecial.tscn", sb)
	if bms == null:
		return
	await _step_frames(1)

	var ez: Area3D = bms.get("_entry_zone") as Area3D
	var cc: Area3D = bms.get("_cowcatcher_area") as Area3D
	if _assert_not_null(ez, "T5_43: BoilermakerSpecial missing _entry_zone"):
		_assert_true(ez.monitoring, "T5_43: _entry_zone.monitoring must be true on frame 1")
		_assert_true(ez.monitorable, "T5_43: _entry_zone.monitorable must be true on frame 1")
	if _assert_not_null(cc, "T5_43: BoilermakerSpecial missing _cowcatcher_area"):
		_assert_true(cc.monitoring, "T5_43: _cowcatcher_area.monitoring must be true on frame 1")
		_assert_false(cc.monitorable, "T5_43: _cowcatcher_area.monitorable must be false on frame 1")

	# 2. _is_fp_cockpit_active() external camera proximity hide/restore & NaN camera safety
	var cp_cam: Camera3D = bms.call(&"get_cockpit_camera") as Camera3D
	if _assert_not_null(cp_cam, "T5_43: BoilermakerSpecial missing cockpit camera"):
		var ext_cam := Camera3D.new()
		ext_cam.name = "T5_43_ExternalCam"
		sb.add_child(ext_cam)
		ext_cam.make_current()

		# Move external active camera right onto cockpit cam (<= 0.4m)
		ext_cam.global_position = cp_cam.global_position
		bms.call(&"_process", 0.016)
		_assert_true(bool(bms.call(&"_is_fp_cockpit_active")),
			"T5_43: _is_fp_cockpit_active() must trigger when active external Camera3D is <= 0.4m from cockpit")
		_assert_true(bool(bms.get("_cockpit_ssr_overrides_applied")),
			"T5_43: Cockpit SSR/mesh hide hygiene must apply when external cam enters cockpit proximity")
		var hidden_list: Array = bms.get("_cockpit_hidden_saved") as Array
		_assert_gt(float(hidden_list.size()), 0.0,
			"T5_43: Exterior/wheel meshes must be hidden while in FP cockpit proximity")
		var tracked_hidden_nodes: Array[Node3D] = []
		for hrec_v: Variant in hidden_list:
			if hrec_v is Dictionary:
				var hn: Variant = (hrec_v as Dictionary).get("node", null)
				if is_instance_valid(hn) and hn is Node3D:
					var hn3: Node3D = hn as Node3D
					_assert_false(hn3.visible, "T5_43: Tracked exterior/wheel mesh must be hidden in cockpit mode")
					tracked_hidden_nodes.append(hn3)

		# Move external camera far away -> 100% restored
		ext_cam.global_position = cp_cam.global_position + Vector3(0.0, 6.0, 24.0)
		bms.call(&"_process", 0.016)
		_assert_false(bool(bms.call(&"_is_fp_cockpit_active")),
			"T5_43: _is_fp_cockpit_active() must clear when external camera leaves proximity")
		_assert_false(bool(bms.get("_cockpit_ssr_overrides_applied")),
			"T5_43: Cockpit SSR hygiene must revert when external camera leaves proximity")
		for hn3: Node3D in tracked_hidden_nodes:
			_assert_true(hn3.visible, "T5_43: Hidden exterior/wheel mesh must restore visible == true")

		# NaN camera position safety
		ext_cam.global_position = Vector3(NAN, NAN, NAN)
		_assert_false(bool(bms.call(&"_is_fp_cockpit_active")),
			"T5_43: NaN external camera global_position must safely return false")
		bms.call(&"_process", 0.016)
		ext_cam.clear_current(false)
		ext_cam.free()

	bms.queue_free()
	await _step_frames(1)

	# 3. B35: Freed non-Player driver zero-SCRIPT ERROR auto-cleanup & manual exit_driver() recovery
	var veh: Node = _instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sb)
	if veh == null:
		return
	await _step_frames(1)
	var ea: Node = veh.get("_engine_audio") as Node
	var vcp: Camera3D = veh.call(&"get_cockpit_camera") as Camera3D
	if ea != null:
		ea.set("allow_dummy_driver_playback", true)

	# 3A: Direct compute_safe_exit_position() + exit_driver() after driver.free()
	var drv1 := Node3D.new()
	sb.add_child(drv1)
	_assert_true(bool(veh.call(&"enter_driver", drv1)), "T5_43(B35-A): enter_driver(drv1) must succeed")
	_assert_true(bool(veh.get("_cockpit_ssr_overrides_applied")), "T5_43(B35-A): Cockpit SSR overrides must be active while seated")
	drv1.free()

	var safe_pos: Variant = veh.call(&"compute_safe_exit_position")
	_assert_true(safe_pos is Vector3 and (safe_pos as Vector3).is_finite(),
		"T5_43(B35-A): compute_safe_exit_position() with freed driver must return finite Vector3 with 0 SCRIPT ERRORs")
	var exit_pos: Variant = veh.call(&"exit_driver")
	_assert_true(exit_pos is Vector3 and (exit_pos as Vector3).is_finite(),
		"T5_43(B35-A): exit_driver() with freed driver must return finite Vector3")
	_assert_false(bool(veh.get("_has_driver")), "T5_43(B35-A): _has_driver must clear")
	_assert_true(veh.get("_current_driver") == null, "T5_43(B35-A): _current_driver must clear")
	if ea != null:
		_assert_false(bool(ea.call(&"is_engine_active")), "T5_43(B35-A): _engine_audio must silence on freed-driver exit")
	if vcp != null:
		_assert_false(vcp.current, "T5_43(B35-A): _cockpit_cam.current must clear on freed-driver exit")
	_assert_false(bool(veh.get("_cockpit_ssr_overrides_applied")),
		"T5_43(B35-A): Wheels & exterior meshes must restore on freed-driver exit")
	_assert_true(bool(veh.call(&"can_enter")), "T5_43(B35-A): Vehicle must become enterable again")

	# 3B: Auto-cleanup on _physics_process() after driver.free()
	var drv2 := Node3D.new()
	sb.add_child(drv2)
	_assert_true(bool(veh.call(&"enter_driver", drv2)), "T5_43(B35-B): enter_driver(drv2) must succeed")
	drv2.free()
	veh.call(&"_physics_process", 1.0 / 60.0)
	_assert_false(bool(veh.get("_has_driver")), "T5_43(B35-B): _physics_process() must auto-clear freed driver")
	if ea != null:
		_assert_false(bool(ea.call(&"is_engine_active")), "T5_43(B35-B): _physics_process() auto-cleanup must silence engine audio")
	if vcp != null:
		_assert_false(vcp.current, "T5_43(B35-B): _physics_process() auto-cleanup must clear _cockpit_cam.current")
	_assert_false(bool(veh.get("_cockpit_ssr_overrides_applied")),
		"T5_43(B35-B): _physics_process() auto-cleanup must restore hidden wheels & exterior meshes")
	_assert_true(bool(veh.call(&"can_enter")), "T5_43(B35-B): Vehicle must be enterable after auto-cleanup")

	# 3C: Auto-cleanup on _process() and set_camera_mode() after driver.free()
	var drv3 := Node3D.new()
	sb.add_child(drv3)
	_assert_true(bool(veh.call(&"enter_driver", drv3)), "T5_43(B35-C): enter_driver(drv3) must succeed")
	drv3.free()
	veh.call(&"set_camera_mode", true)
	veh.call(&"_process", 0.016)
	_assert_false(bool(veh.get("_has_driver")), "T5_43(B35-C): set_camera_mode()/_process() must auto-clear freed driver")
	if ea != null:
		_assert_false(bool(ea.call(&"is_engine_active")), "T5_43(B35-C): set_camera_mode() auto-cleanup must silence engine audio")
	_assert_false(bool(veh.get("_cockpit_ssr_overrides_applied")),
		"T5_43(B35-C): set_camera_mode() auto-cleanup must restore wheels & exterior meshes")
	_assert_true(bool(veh.call(&"can_enter")), "T5_43(B35-C): Vehicle must remain enterable")

	veh.queue_free()
	await _step_frames(2)
	_assert_true(_get_orphan_count() <= orph_pre, "T5_43: Vehicle test leaked orphan nodes")


# ==============================================================================
# T5_44: B36 Freed-Instance Guards, Zero Reversed Guards Repo-Wide &
#        PedestrianCrowdManager Compact GPU LOD Edge Cases
# ==============================================================================

func _t5_44_freed_instance_guards_and_crowd_compact_lod() -> void:
	var cd: Node = _get_autoload(&"CampusDirector")
	if not _assert_not_null(cd, "CampusDirector missing"):
		return
	var sb: Node3D = _get_sandbox()

	# 1. B36: CampusDirector.check_curse_protocol(freed_node3d) returns false with 0 SCRIPT ERRORs
	var freed_n3d := Node3D.new()
	freed_n3d.position = Vector3.ZERO
	freed_n3d.free()
	_assert_false(bool(cd.call(&"check_curse_protocol", freed_n3d)),
		"T5_44(B36): CampusDirector.check_curse_protocol(freed_node3d) must return false with 0 SCRIPT ERRORs")

	# 2. B36: StoryAllyModal.open_for_ally with freed npc_ref & actor opens cleanly with null refs
	var modal_node: Node = _instantiate_script_node("res://ui/StoryAllyModal.gd", sb)
	if modal_node != null:
		await _step_frames(1)
		var freed_npc := Node.new()
		var freed_actor := Node.new()
		freed_npc.free()
		freed_actor.free()
		modal_node.call(&"open_for_ally", {
			"ally_id": &"elena_vance",
			"npc_ref": freed_npc,
			"actor": freed_actor,
			"pause_tree": false,
		})
		_assert_true((modal_node as CanvasItem).visible,
			"T5_44(B36): StoryAllyModal.open_for_ally() with freed refs must complete and set visible == true")
		_assert_true(modal_node.get("_npc_ref") == null,
			"T5_44(B36): StoryAllyModal must null freed _npc_ref")
		_assert_true(modal_node.get("_actor_ref") == null,
			"T5_44(B36): StoryAllyModal must null freed _actor_ref")
		modal_node.call(&"close_modal")
		modal_node.queue_free()
		await _step_frames(1)

	# 3. Repo-wide static lock: 0 reversed `is ... and is_instance_valid(...)` patterns in production .gd scripts
	var re_rev := RegEx.new()
	re_rev.compile("\\bis\\b.*is_instance_valid")
	var prod_dirs: Array[String] = [
		"res://autoload", "res://core", "res://audio", "res://entities",
		"res://materials", "res://missions", "res://procgen", "res://ui",
		"res://world", "res://tests/tier5",
	]
	var reversed_hits: Array[String] = []
	for pdir: String in prod_dirs:
		for gd_path: String in _find_files_recursive(pdir, ".gd"):
			var src_text: String = FileAccess.get_file_as_string(gd_path)
			var src_lines: PackedStringArray = src_text.split("\n")
			for li: int in range(src_lines.size()):
				var code_line: String = src_lines[li]
				var hash_pos: int = code_line.find("#")
				if hash_pos >= 0:
					code_line = code_line.substr(0, hash_pos)
				if re_rev.search(code_line) != null:
					reversed_hits.append("%s:%d" % [gd_path, li + 1])
	_assert_eq(reversed_hits.size(), 0,
		"T5_44(B36): Production .gd scripts must have 0 reversed type-before-validity guards (found: %s)" % ", ".join(reversed_hits))

	# 4. PedestrianCrowdManager compact GPU LOD visible_instance_count (0, partial, -1)
	var crowd: Node = _instantiate_script_node("res://world/PedestrianCrowdManager.gd", sb)
	if crowd == null:
		return
	await _step_frames(1)

	var total_agents: int = int(crowd.call(&"get_crowd_count"))
	_assert_gt(float(total_agents), 0.0, "T5_44: PedestrianCrowdManager must spawn agents")

	var mmi_r: MultiMeshInstance3D = crowd.get("_mmi_raincoat") as MultiMeshInstance3D
	var mmi_u: MultiMeshInstance3D = crowd.get("_mmi_umbrella") as MultiMeshInstance3D
	var mmi_j: MultiMeshInstance3D = crowd.get("_mmi_jacket") as MultiMeshInstance3D
	var mmi_s: MultiMeshInstance3D = crowd.get("_mmi_shadow") as MultiMeshInstance3D
	if (
		_assert_not_null(mmi_r, "T5_44: Missing _mmi_raincoat")
		and _assert_not_null(mmi_u, "T5_44: Missing _mmi_umbrella")
		and _assert_not_null(mmi_j, "T5_44: Missing _mmi_jacket")
		and _assert_not_null(mmi_s, "T5_44: Missing _mmi_shadow")
	):
		var mm_r: MultiMesh = mmi_r.multimesh
		var mm_u: MultiMesh = mmi_u.multimesh
		var mm_j: MultiMesh = mmi_j.multimesh
		var mm_s: MultiMesh = mmi_s.multimesh

		# Case A: All-far -> visible_instance_count == 0 on all 4 MultiMeshes
		var dists_far := PackedFloat32Array()
		dists_far.resize(total_agents)
		dists_far.fill(999999.0)
		crowd.set("_cam_dist_sq", dists_far)
		crowd.call(&"_update_multimesh_transforms_internal", true, true, Vector3(9999.0, 0.0, 9999.0), false)
		_assert_eq(mm_r.visible_instance_count, 0, "T5_44: All-far raincoat visible_instance_count must be 0")
		_assert_eq(mm_u.visible_instance_count, 0, "T5_44: All-far umbrella visible_instance_count must be 0")
		_assert_eq(mm_j.visible_instance_count, 0, "T5_44: All-far jacket visible_instance_count must be 0")
		_assert_eq(mm_s.visible_instance_count, 0, "T5_44: All-far shadow visible_instance_count must be 0")

		# Case B: Partial-near (even indices close, odd indices far) -> 0 < vis < instance_count
		var dists_half := PackedFloat32Array()
		dists_half.resize(total_agents)
		var expected_near: int = 0
		for i: int in range(total_agents):
			if (i & 1) == 0:
				dists_half[i] = 25.0
				expected_near += 1
			else:
				dists_half[i] = 999999.0
		crowd.set("_cam_dist_sq", dists_half)
		crowd.call(&"_update_multimesh_transforms_internal", true, true, Vector3.ZERO, false)
		for mm_pair: Array in [["raincoat", mm_r], ["umbrella", mm_u], ["jacket", mm_j], ["shadow", mm_s]]:
			var mlabel: String = str(mm_pair[0])
			var mm: MultiMesh = mm_pair[1] as MultiMesh
			if mm.instance_count > 1:
				_assert_true(mm.visible_instance_count > 0 and mm.visible_instance_count < mm.instance_count,
					"T5_44: Partial-near %s visible_instance_count must satisfy 0 < %d < %d" % [
						mlabel, mm.visible_instance_count, mm.instance_count
					])
		_assert_eq(mm_r.visible_instance_count + mm_u.visible_instance_count + mm_j.visible_instance_count, expected_near,
			"T5_44: Partial-near visible pedestrian sum must equal exact near agent count")
		_assert_eq(mm_s.visible_instance_count, expected_near,
			"T5_44: Partial-near visible shadow count must equal exact near agent count")

		# Case C: use_cam_lod == false -> visible_instance_count == -1 on all 4 MultiMeshes
		crowd.call(&"_update_multimesh_transforms_internal", true, false, Vector3.ZERO, false)
		_assert_eq(mm_r.visible_instance_count, -1, "T5_44: use_cam_lod=false raincoat visible_instance_count must be -1")
		_assert_eq(mm_u.visible_instance_count, -1, "T5_44: use_cam_lod=false umbrella visible_instance_count must be -1")
		_assert_eq(mm_j.visible_instance_count, -1, "T5_44: use_cam_lod=false jacket visible_instance_count must be -1")
		_assert_eq(mm_s.visible_instance_count, -1, "T5_44: use_cam_lod=false shadow visible_instance_count must be -1")

	crowd.queue_free()
	await _step_frames(2)
