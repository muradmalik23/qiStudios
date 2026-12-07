# WEAPONS team: internal contract (v1)

This contract binds every Weapons sub-worker. It sits under `docs/pve/ARCHITECTURE.md`, which wins if the two conflict.
Design numbers come from `docs/pve/GDD.md` §1. Godot 4.6.3 and GDScript only. **No new `class_name`.** Use `preload`/`load` for everything.
The only existing `class_name` we keep is `WeaponRig`. Every file must parse at all times, so write whole, valid files.

## 0. Team, ownership and who talks to whom
| Worker | Owns (exclusive write) |
|---|---|
| **lead** | this file, `entities/weapons/viewmodels/ViewmodelKit.gd` (style anchor; artists may *append* helpers, but tell H1), `docs/pve/reports/weapons.md`, `docs/pve/requests/weapons_to_*.md` (other workers append sections to the requests they need) |
| **A data** | `data/weapons/**` (defs/*.json, mods.json, weapon_db.gd, catalog.gd), `entities/weapons/Loadout.gd`, `entities/player/CyberDeckAbility.gd`, `docs/pve/requests/weapons_to_audio_sfx.md`, `tests/pve/weapons/test_data_*.gd`, `tests/pve/weapons/test_loadout_*.gd` |
| **B rig/net core** | `entities/player/WeaponRig.gd`, `entities/weapons/WeaponContext.gd`, `entities/weapons/behaviors/BehaviorRegistry.gd`, `entities/weapons/behaviors/_base.gd`, `tests/pve/weapons/_harness.gd`, `tests/pve/weapons/_dummy_target.gd`, `tests/pve/weapons/test_rig_*.gd`, `tests/pve/weapons/test_net_*.gd` |
| **C ballistics** | `entities/weapons/behaviors/{hitscan,projectile,pellets,rail}.gd`, `entities/projectiles/**` (ProjectileManager), tests `test_w01_carbine.gd test_w02_nailer.gd test_w03_cryo.gd test_w05_sliderule.gd test_w06_revolver.gd test_w08_railgun.gd` |
| **D energy & fire** | `entities/weapons/behaviors/{beam,cone,stream}.gd`, `entities/weapons/world/{Briquette,CookoutSmoke}.gd`, tests `test_w04_tesla.gd test_w07_sonic.gd test_w09_grill.gd` |
| **E physical** | `entities/weapons/behaviors/{lob,melee,boomerang}.gd`, `entities/weapons/world/{MortarShell,BoomerangProjectile}.gd`, tests `test_w10_drum.gd test_w11_sledge.gd test_w12_boomerang.gd` |
| **F gadgets** | `entities/weapons/behaviors/{deploy_drone,throwable,deploy_wall}.gd`, `entities/weapons/world/{PeteBotDrone,ThrownGadget,DetourWall}.gd`, tests `test_w13_petebot.gd test_w14_textbook.gd test_w15_emp.gd test_w16_detour.gd` |
| **G VFX** | `entities/weapons/fx/**` (WeaponFX.gd + helpers), `tests/pve/weapons/capture_vfx.gd`, `test_fx_*.gd` |
| **H1 viewmodels 1–6** | `entities/weapons/viewmodels/ViewmodelFactory.gd`, `vm_zucrow_carbine.gd vm_coil_nailer_2k1.gd vm_cryo_scatter_12.gd vm_tesla_arc_rifle.gd vm_slide_rule_sidearm.gd vm_grade_curve_revolver.gd`, `tests/pve/weapons/capture_viewmodels.gd` |
| **H2 viewmodels 7–10** | `vm_train_whistle_cannon.gd vm_lorentz_railgun.gd vm_tailgate_grill.gd vm_drum_mortar.gd` |
| **H3 viewmodels 11–16 + world props** | `vm_boilermaker_sledge.gd vm_unfinished_p_boomerang.gd vm_pete_bot_drone.gd vm_textbook_grenade.gd vm_bluelight_emp.gd vm_detour_wall.gd`, `entities/weapons/viewmodels/WorldModels.gd` (static builders for thrown/deployed props: Pete-Bot drone, orange barrel + sign, boomerang P, textbook, EMP puck, drum shell, briquette) |

To change a file you don't own, message its owner with the exact change you need. Shared logs go to `build/logs/weapons/<worker>/`.

## 1. Weapon IDs (StringName), in GDD order
| # | id | slot | kind (behavior script) | fire_mode |
|---|---|---|---|---|
| 1 | `zucrow_carbine` | primary | hitscan | auto |
| 2 | `coil_nailer_2k1` | primary | projectile (+alt arc-pin) | semi |
| 3 | `cryo_scatter_12` | primary | pellets | pump |
| 4 | `tesla_arc_rifle` | primary | beam | hold |
| 5 | `slide_rule_sidearm` | secondary | hitscan | semi |
| 6 | `grade_curve_revolver` | secondary | hitscan | semi |
| 7 | `train_whistle_cannon` | heavy | cone | charge |
| 8 | `lorentz_railgun` | heavy | rail | charge |
| 9 | `tailgate_grill` | heavy | stream | hold |
| 10 | `drum_mortar` | heavy | lob | semi |
| 11 | `boilermaker_sledge` | melee | melee | melee_charge |
| 12 | `unfinished_p_boomerang` | melee | boomerang | throw |
| 13 | `pete_bot_drone` | gadget | deploy_drone | deploy |
| 14 | `textbook_grenade` | gadget | throwable | throw |
| 15 | `bluelight_emp` | gadget | throwable | throw |
| 16 | `detour_wall` | gadget | deploy_wall | deploy |

Loadout slots: `&"primary", &"secondary", &"heavy", &"melee", &"gadget1", &"gadget2"`. A gadget-slot id is valid in either gadget1 or gadget2.

## 2. Data (worker A)
`data/weapons/defs/<id>.json` has one weapon per file. Required keys (use 0/empty when a key doesn't apply):
```
id, name, nickname, slot, kind, fire_mode, damage_type (kinetic|plasma|cryo|emp|thermite|railgun),
damage, pellets, rpm, mag, reserve, infinite_reserve, reload_sec, ammo_per_shot, range_m,
spread_deg, ads_spread_mult, crit_mult, shield_mult, frozen_mult, muzzle_speed, charge_sec,
recoil {kick, pitch, yaw, trauma}, price, starter (bool),
flavor (GDD tooltip), feel (GDD feel line), color (hex, primary FX color), color2 (hex),
sfx {fire, fire_alt, charge, reload, dry, equip, impact, special...}  (AudioDirector ids, see §7),
params { mechanic-specific numbers, see below },
perks { senior: {id, name, desc}, grad: {id, name, desc} }
```
Mechanic `params` (all from GDD; A fills them in, and behavior workers read them, never hard-code):
- carbine `{tracer_every:12, ping_sec:5}` · nailer `{alt_damage:45, alt_cost:2, alt_chains:3, alt_chain_radius:10, alt_stun:1.5, alt_cooldown:0.45, nail_stick_sec:10}`
- cryo `{cryo_per_pellet:1, brittle_stacks:2}` · tesla `{tick_hz:20, battery:100, drain_per_sec:12, recharge_per_sec:25, recharge_delay:1.0, chains:2, chain_radius:6, chain_falloff:0.6, stun_hold_sec:3.0, stun_sec:0.75, wet_bonus_chains:2}`
- slide-rule `{headshot_refund:1}` · revolver `{curve_chamber:6, curve_crit:2.5, curve_kill_refund:2, single_load_sec:0.45}`
- sonic `{cone_deg:40, knockback_m:12, charges:3, charge_regen_sec:4, stagger_hp_cap:1000, full_shield_mult:2.0, stagger_sec:1.0, grad_line_range:30}`
- railgun `{pierce:3, overcharge_sec:1.5, overcharge_mult:1.8, wall_pierce_m:0.5}`
- grill `{tick_hz:15, fuel:200, fuel_per_sec:15, briquette_dps:25, briquette_sec:4, briquette_every_ticks:5, smoke_heal_per_sec:3, smoke_radius:3.5, smoke_sec:5}`
- drum `{aoe_radius:5, reveal_radius:20, reveal_sec:4, hatch_mult:2.5, shell_speed:28, gravity:14}`
- sledge `{swing_sec:0.8, slam_hold_sec:0.7, slam_damage:220, slam_radius:6, slam_stagger:1.2, brittle_mult:3.0, rivet_bb:10, reach_m:2.6}`
- boomerang `{range_m:25, back_damage:70, max_hits_each_way:4, cooldown:1.2, catch_window:0.25, catch_bonus:0.5, speed:24, grad_split:3}`
- petebot `{turret_damage:12, turret_rpm:400, life_sec:45, hp:300, cooldown:75, follow_m:3, taunt_radius:10, taunt_sec:3, taunt_every:15, range_m:30}`
- textbook `{radius:6, fuse:1.0, carry:3, overwhelmed_mult:1.25, overwhelmed_slow:0.30, overwhelmed_sec:6, boss_mult:1.10, boss_sec:3}`
- emp `{radius:12, stun_sec:8, carry:2}` · detour `{width_m:6, barrels:5, hp:1200, life_sec:40, carry:2, detour_stun:1.5}`

`data/weapons/weapon_db.gd` (`extends RefCounted`, static, caches parsed JSON):
- `get_def(id) -> Dictionary` (read-only copy), `has(id)`, `all_ids() -> Array[StringName]`, `ids_for_slot(slot) -> Array[StringName]`
- `compute_stats(id, tier:int=0, mods:Array=[]) -> Dictionary` returns the def plus scaled fields (`damage`, `params.*damage*`, `mag`, `reserve`, `reload_sec`, `spread_deg`, `range_m`, `crit_chance`, ...) and adds `tier`, `tier_name`, `tier_color`, `mod_slots`, `active_perks:Array[StringName]` (senior perk id at tier>=3, grad perk id at tier 4), `mods`, `fire_interval` (=60/rpm). Rarity per GDD: dmg x[1,1.1,1.22,1.36,1.5], mag/charges x[1,1.1,1.2,1.3,1.4], mod slots [1,1,2,2,3].
- Mods live in `data/weapons/mods.json` (GDD mod list with category, price, effect numbers). `compute_stats` applies them.

`data/weapons/catalog.gd` (`extends RefCounted`, static) is what the Rest Stops shop reads:
`TIERS` (name, rarity, color, price_mult, drop_weight), `weapon_price(id, tier)`, `mod_price(mod_id)`, `upgrade_price(id, from_tier)` (Junior→Senior 1500, Senior→Grad 3000; returns -1 if not bench-upgradable), `ammo_price(id, fraction)`, `gadget_refill_price(id)`, `shop_entries(filter:={}) -> Array[Dictionary]` `{id, name, nickname, slot, tier, price, flavor, color}`, `roll_tier(rng:RandomNumberGenerator, boss:=false) -> int`, `mod_ids()`, `get_mod(mod_id)`.

`entities/weapons/Loadout.gd` (`extends RefCounted`) holds per-player state. The host is authoritative, and the client keeps a predicted mirror.
- `SLOTS`, `var entries: Dictionary` slot → `{id, tier, mods:Array, mag:float, reserve:float, energy:float, charges:float, cooldown:float, state:Dictionary}` (`state` is free per-behavior scratch, e.g. revolver chamber index, tesla hold time)
- `give(slot, id, tier) -> bool` (a duplicate id raises the tier by one, capped at Junior=2), `remove(slot)`, `has_slot(slot)`, `get_entry(slot) -> Dictionary`, `stats(slot) -> Dictionary` (cached compute_stats; invalidated on change), `apply_mod(slot, mod_id) -> bool` (checks slot count and duplicate category), `upgrade(slot) -> bool`, `refill(fraction:=1.0)`, `slot_for_id(id) -> StringName`, `to_net() -> Dictionary` / `from_net(d)` (plain types only), `static func starter() -> Loadout` (primary=zucrow_carbine, secondary=slide_rule_sidearm, melee=boilermaker_sledge, gadget1=textbook_grenade, gadget2=bluelight_emp, heavy empty).

## 3. WeaponRig (worker B), `entities/player/WeaponRig.gd`
It is a node under every player (`HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig`) on every peer, and the node path is identical across peers (player node name = peer id).
- **Local owner** = `owner_player` whose peer id == `multiplayer.get_unique_id()`. A legacy/offline player whose name doesn't parse to an int counts as local with peer 1. Only the local rig reads Input, builds the viewmodel and runs prediction. Remote rigs don't build viewmodels.
- **Keep the public API** (shims are fine): `setup(owner, cam, cyberdeck)`, `set_combat_enabled`, `set_controls_enabled`, `set_viewmodel_visible`, `get_active_weapon_id`, `get_ammo_state` (same keys as before, plus `slot`, `tier`, `tier_color`, `energy`, `charges`, `max_*`), `is_reloading`, `is_aiming`, `get_ads_blend`, `get_crosshair_target_info`, `get_charge_progress`, `apply_look_sway`, `update_locomotion_state`, `equip_weapon(id)`, `cycle_weapon(step)`, `fire_primary`, `fire_secondary`, `reload`, `throw_grenade`, `get_muzzle_world_position`, `get_grenade_count`, `get_active_grenade_type`, `static compute_expected_damage` (via weapon_db).
- **New API, used by the Rest Stops shop and others (host calls; no-op + warning on clients):** `give_weapon(slot, id, tier:=0) -> bool`, `refill_ammo(fraction:=1.0)`, `apply_mod(slot, mod_id) -> bool`, `upgrade_weapon(slot) -> bool`, `get_loadout() -> Dictionary` (to_net), `set_loadout(d)`, `get_slot_entry(slot)`, `switch_slot(slot)`, `get_active_slot()`, `get_owner_peer_id()`, `get_stats(slot)`.
- **Input mapping** (only if `InputMap.has_action`): `weapon_1..4` → primary/secondary/heavy/melee; `weapon_5`/`weapon_6` if present → gadget1/gadget2; `throw_grenade` → use gadget1; `gadget_2` (else `toggle_grenade`) → use gadget2; `melee` (if present) → quick melee; `weapon_next/prev`, `reload`, `fire_primary` (fire), `fire_secondary` (ADS, or alt-fire for weapons whose def has `params.alt_*`).
- **Fire modes handled generically by the rig:** auto, semi (input buffer), pump, hold (tick at `params.tick_hz` while held), charge (hold to charge; release fires with `params.charge`), melee_charge (tap = swing; hold ≥ `slam_hold_sec` = slam on release), throw, deploy.
- **Net flow:**
  1. The local client calls the behavior's `predict(...)` (cosmetic only), spends ammo predictively, then calls `request_fire(slot, origin, dir, seq, params)`. That is `rpc_id(1, ...)`, or a direct call when it is the server.
  2. The host validates sender == owner peer, alive/combat-enabled, rate (≥ 0.8 × interval), ammo, origin within 3 m of the owner's head, and normalized dir. It then calls `behavior.server_fire(ctx, stats, entry, origin, dir, params) -> Dictionary fx` and spends authoritative ammo.
  3. The host broadcasts `fire_fx(seq, peer, weapon_id, fx)` (unreliable, `call_local`). Every peer calls `behavior.play_fx(rig, stats, fx, is_shooter)`. The shooter skips the parts it already predicted (behaviors decide).
  4. Ammo/loadout corrections go to the owner via `_sync_entry(slot, entry_net)`, `_sync_loadout(net_dict)` and `_sync_active(slot)` (to all, so others see the weapon id). If `owner_player` has `loadout` / `weapon_id` properties (synced by Combat), the rig writes them on the host.
  5. World entities that weapons create (drone, wall, boomerang, briquettes, smoke, mortar shells) are simulated on the host. Clients see cosmetic replicas driven by `rig._world_fx(kind, data)` (reliable spawn/despawn) and `rig._world_state(kind, uid, data)` (unreliable, ≤ 15 Hz). Use `ctx.spawn_world(...)` and `rig.replicate_world(...)`; never use the Net spawners.
  6. Reload: `request_reload(slot)`. Switch: `request_switch(slot)`. Both are host-validated.
- Rarity glow, recoil, ADS (FOV + pose from the vm script's `pose()`), viewmodel bob/sway, raise on switch, and reload dip all live in the rig. The rig calls `vm_script.animate(model, anim_state, delta)` every frame for the active viewmodel.
- Emits `EventBus.weapon_changed(peer, slot, id)` and `ammo_changed(peer, mag, reserve)` on the owner's machine. It still emits legacy `weapon_fired` for old listeners.

### Player API we rely on (`docs/pve/requests/combat_to_all_player_api.md`; always guard with has_method)
`is_local()`, `peer_id`, `display_name`, `is_alive()`, `can_use_weapons()`, `can_use_primary()` (false while DOWNED: secondary only), `get_outgoing_damage_mult()` (0.5 while downed), `get_aim_origin()/get_aim_direction()`, `get_fp_camera()`, `is_in_vehicle()`, `heal(amount, overheal)`, `add_boiler_bucks(delta)`, synced `weapon_id`. Players are in group `player`, and live ones are in `player_alive`. The initial loadout comes from `Net.players[peer].loadout` if present (lobby pick), else `Loadout.starter()`.

## 4. Behaviors, `entities/weapons/behaviors/<kind>.gd`
Each one is `extends RefCounted` with **static** functions (any it doesn't need can be omitted; the rig checks `has_method` on the script):
```gdscript
static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary
    # authoritative. Return {} or {"ok": false} to reject (no ammo spent). Return fx payload {"ok": true, ...plain types only...}.
    # May set fx["ammo"] = N to override ammo spent (default stats.ammo_per_shot); may mutate entry.state.
static func predict(rig, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> void   # local cosmetic
static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void                                     # all peers
static func tick_entry(entry: Dictionary, stats: Dictionary, delta: float, firing: bool) -> void   # regen battery/charges/cooldowns (host+owner)
static func can_fire(entry: Dictionary, stats: Dictionary) -> bool                                  # optional extra gate (e.g. boomerang in flight)
static func alt_fire(ctx, stats, entry, origin, dir, params) -> Dictionary                          # optional (nailer arc-pin); predicted via predict_alt
static func replicate(rig, kind: StringName, data: Dictionary) -> void                              # client-side world replica handler for _world_fx/_world_state
```
`BehaviorRegistry.gd` maps kind → script path and `load()`s lazily (a missing file means the weapon is disabled with a warning, not a crash).

## 5. WeaponContext (worker B), host-only helper passed to `server_fire`
Fields: `rig`, `owner` (player Node3D), `peer_id`, `space` (PhysicsDirectSpaceState3D), `world` (Node for spawned entities), `weapon_id`, `now` (sec).
Methods (all guarded and null-safe):
- `raycast(origin, dir, range_m, opts:={}) -> Dictionary` → `{hit:bool, position, normal, collider, target:Node|null, weakpoint:bool, wp_area}`. It excludes the owner and other players, and passes through non-combat trigger areas. opts: `mask`, `ignore:Array`.
- `raycast_pierce(origin, dir, range_m, max_targets:int, wall_pierce_m:=0.0) -> Array[Dictionary]`
- `targets_in_radius(center, radius, opts:={}) -> Array[Node3D]` (enemies group + physics; `opts.los:=false`)
- `targets_in_cone(origin, dir, range_m, half_angle_deg, opts:={}) -> Array[Node3D]`
- `deal_damage(target, amount, dmg_type, hit_pos, weakpoint:=false, opts:={}) -> Dictionary {dealt:float, killed:bool}`. This applies the Overwhelmed multiplier (meta `pve_overwhelmed_until` / `pve_overwhelmed_mult`), mod core procs, `opts.shield_mult`, and global damage buffs (`owner.get_damage_multiplier()` if present). It calls the enemy's `apply_damage(amount, hit_pos, source=owner, type, weakpoint)`, detects kills (`is_dead`/`is_alive()` before vs. after), emits `EventBus.damage_dealt(peer, target, dealt, crit, pos)` on the host and relays it to the owner client via the rig, and on a kill broadcasts `kill_feed({killer, weapon, victim, headshot})`. **EnemyBase already applies the weakpoint mult, the plasma 1.5x vs shield and the 3x brittle shatter. Do not double-apply them.**
- `apply_status(target, status:StringName, p:={})`: `stagger{sec}`, `emp{sec, damage}`, `cryo{stacks}`, `clear_cryo`, `knockback{vec}`, `overwhelmed{mult, slow, sec}`, `burn{dps, sec}`, `detour{sec}`, `reveal{sec}`, `taunt{node, sec}`. It uses the enemy's method when present (`apply_stagger`, `apply_emp`, `apply_cryo`, `apply_knockback`, `apply_slow`, `apply_taunt`, `apply_status`) and otherwise falls back to metas `pve_<status>_until` plus best-effort physics (velocity push).
- `heal_player(player, amount)`, `players_in_radius(center, r) -> Array`, `spawn_world(script_path, init:Dictionary) -> Node` (host; adds under `world` and gives it `rig`/`ctx` refs), `reveal(target, sec)` (sets meta and is included in fx so all peers draw a marker), `award_bb(amount, reason)` (via `owner.add_currency`/Match if present, guarded).

## 6. VFX (worker G), `entities/weapons/fx/WeaponFX.gd`
It is a static library (`extends RefCounted`). Every function is safe headless (it returns null when there is no tree or the parent is null) and self-cleaning (an FX node ages out and frees itself). The world parent is `WeaponFX.world_parent(from_node)`. Main API (stub signatures are already in the file; G fills them in):
`tracer(parent, from, to, color, width:=0.02, life:=0.08)`, `beam_arc(parent, from, to, color, jag:=0.25, life:=0.1, width:=0.03)`, `impact(parent, pos, normal, color, kind:=&"spark", scale:=1.0)`, `ring(parent, pos, radius, color, life:=0.5, thickness:=0.2)`, `burst(parent, pos, color, count:=12, speed:=6.0, life:=0.5, size:=0.06)`, `muzzle_world(parent, pos, dir, color, scale:=1.0)` (third-person/remote flash), `cone_ripple(parent, origin, dir, range_m, half_angle_deg, color, life:=0.35)`, `flame_jet(parent, from, dir, length, color, life:=0.12)`, `smoke_puff(parent, pos, color, radius, life)`, `text_pop(parent, pos, text, color, size:=0.5, life:=1.0)` (A+ stamp, ∫∂Σ formulas, "DETOUR"), `confetti(parent, pos, colors:Array, count:=40)`, `reveal_marker(parent, target:Node3D, sec, color)` (drawn through walls), `light_flash(parent, pos, color, energy, range, life)`, `decal_stick(parent, pos, normal, kind, life)` (nails stuck in walls, ink stamps).
Per-weapon presets: `muzzle_preset(weapon_id) -> Dictionary` and `impact_preset(weapon_id)`, built from the def's `color`/`color2`.

## 7. Audio (see `docs/pve/requests/audio_to_weapons_sound_api.md`)
Weapons never create AudioStreamPlayers. Standard events use `WeaponRig.sfx_weapon(weapon_id, event, pos)` → `/root/AudioDirector.play_weapon(weapon_id, event, pos)` (events: `fire|alt_fire|charge|reload|equip|empty|impact`). Play them **once per event**: the shooter plays immediately in predict, and other peers play in `play_fx` (never from synced vars). Continuous weapons fire at ~8 Hz max. Special one-offs use `WeaponRig.sfx(id, pos=null, opts={})` → `AudioDirector.play_sfx(id, pos, opts)`. Both calls are silent when AudioDirector is missing (headless-safe). Remove all legacy `AudioSynthesizer` calls. Id naming: `wpn_<short>_<event>`, e.g. `wpn_carbine_fire`, `wpn_carbine_tail`, `wpn_nailer_fire`, `wpn_nailer_arcpin`, `wpn_cryo_fire`, `wpn_cryo_pump`, `wpn_tesla_loop`, `wpn_sonic_charge`, `wpn_sonic_whistle_full`, `wpn_rail_charge`, `wpn_rail_fire`, `wpn_grill_loop`, `wpn_drum_launch`, `wpn_drum_boom`, `wpn_sledge_swing`, `wpn_sledge_slam`, `wpn_boomerang_whistle`, `wpn_boomerang_catch_perfect`, `wpn_petebot_deploy`, `wpn_textbook_pages`, `wpn_emp_strobe`, `wpn_detour_thunk`, plus the generic `wpn_dry_fire`, `wpn_reload_generic`, `wpn_equip_generic`, `wpn_hit_body`, `wpn_hit_crit`, `wpn_hit_shield`, `wpn_kill_confirm`. Worker A writes the full list (with description, length, priority and "shooter-local vs 3D") to `docs/pve/requests/weapons_to_audio_sfx.md`, and the defs reference the same ids.

## 8. Viewmodels (H1–H3), `entities/weapons/viewmodels/vm_<id>.gd`
Each is `extends RefCounted` with static functions:
```gdscript
static func build(tier: int) -> Node3D        # root faces -Z (barrel forward), origin ~ grip; real-world-ish size (~0.5-0.9 m long for rifles)
static func pose() -> Dictionary              # {rest: Vector3, ads: Vector3, ads_fov: float (negative deg), sprint_rot: Vector3}
static func animate(model: Node3D, s: Dictionary, delta: float) -> void   # s: {fire_t (0..1 since last shot), reload_t (0..1 or -1), charge (0..1), heat (0..1), energy (0..1), equip_t, firing:bool, ads:float}
```
The required child `Marker3D` is named `Muzzle` (FX spawn). An optional `Marker3D` named `Optic` is used for ADS alignment. Meshes are built procedurally through `ViewmodelKit` (shared palette: obsidian, gunmetal, old-gold, copper, plus per-weapon accents). Meshes must have readable silhouettes at 1080p and stylized bevel/chamfer detail, not only raw boxes. Every model gets **rarity accent** geometry (emissive strips/rings in the tier color, `ViewmodelKit.rarity_material(tier)`). The rig puts all meshes on viewmodel layer 20 (`ViewmodelKit.stamp_viewmodel`).
`ViewmodelFactory.gd` (H1): `build(id, tier) -> Node3D`, `pose(id)`, `animate(id, model, s, delta)`, and `build_world_model(id, tier)` (a scaled-down third-person version for remote players / pickups).

## 9. Tests (`tests/pve/weapons/`)
These are SceneTree scripts: `extends SceneTree`, `_initialize()` runs the test, prints `PASS:`/`FAIL:` and `quit(0|1)`. Run with
`.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/<test>.gd`.
Worker B's `_harness.gd` builds a minimal world (floor, a wall, a fake player named "1" in group `player`, a camera, and a WeaponRig with an OfflineMultiplayerPeer) and spawns `_dummy_target.gd` enemies (CharacterBody3D, group `enemies`, ENEMIES_NPCS layer, hp/shield, with `apply_damage/apply_emp/apply_cryo/apply_stagger/...` matching EnemyBase signatures and recording calls). Each mechanic test asserts the numbers from the GDD. At least one integration test per worker uses a **real** enemy scene (e.g. `StarshipEnforcer`) when it loads.
Screenshots: Vulkan (no `--headless`) under `.tools\capture.lock` (create it atomically, delete it in `finally`). Output goes to `build/captures/weapons/<worker>/*.png`. **Open the PNGs and look at them.** Iterate until they look good.
