# Combat & Life → everyone: the Player node API (v1)

Owner: Combat & Life team. Files: `entities/player/PlayerController.gd`, `Player.tscn`, `PlayerInput.gd`, `gameplay/revive/**`.
This is the contract other teams code against. It implements ARCHITECTURE §4.

## Scene layout (`res://entities/player/Player.tscn`)
```
<peer_id> (CharacterBody3D, PlayerController.gd)    authority 1 (server). Groups: "player", "player_alive" (while ALIVE)
 ├─ CollisionShape3D, CeilingCheck, MantleCheck/{WallRay,LedgeTopRay}
 ├─ ViewmodelCanvasLayer/...                         LOCAL player only (freed on remote copies in _enter_tree)
 ├─ HeadPivot/FirstPersonCamera3D/{AudioListener3D, InteractRay, ViewmodelAnchor/{WeaponRig, CyberDeckAbility}}
 ├─ Avatar (Node3D, gameplay/revive/PlayerAvatar.gd)  third-person body + nameplate; hidden for the local player
 ├─ Input  (Node, entities/player/PlayerInput.gd)     authority = owning peer (set in _enter_tree from name.to_int())
 └─ StateSync (MultiplayerSynchronizer)               authority 1, root_path "..", 30 Hz
```
Node name must be `str(peer_id)` when spawned by the Net spawner. A node named anything else (e.g. legacy "Player")
uses `multiplayer.get_unique_id()` as its peer id (offline = 1).
Spawner: set `node.name = str(peer_id)` and optionally `node.set("display_name", name)`, `node.set("color_index", i)`
before returning it from `spawn_function`. Do not add_child; the spawner does.

## Synced state (read freely on any peer; write only on host)
`peer_id:int, display_name:String, color_index:int, hp, max_hp, shield, max_shield:float, life_state:int,
bleed_left:float, downs_this_sector:int, revive_progress:float (0..1), revivers:int, self_revives_left:int,
self_reviving:bool, invuln_left:float, boiler_bucks:int, weapon_id:StringName, anim:int,
net_pos:Vector3, net_yaw:float, net_pitch:float, net_vel:Vector3, last_reviver_peer:int, reviving_peer:int`
(`reviving_peer` = peer id of the downed teammate this player is currently reviving, 0 if none.)
`enum Life { ALIVE, DOWNED, DEAD }` (`PlayerController.Life.ALIVE` etc., or ints 0/1/2).

## Host-only mutators (no-ops on clients, return 0)
```gdscript
apply_damage(amount:float, dmg_type:StringName=&"kinetic", source:Node=null, hit_pos:Vector3=Vector3.ZERO) -> float  # returns dealt
heal(amount:float, overheal:=0.0) -> void
add_shield(amount:float) -> void
revive(by_peer:int) -> void            # DOWNED -> ALIVE at 35% hp, 2 s invuln
respawn_at(xform:Transform3D) -> void  # any state -> ALIVE, full hp, shield 50, teleport
kill() -> void                         # force DEAD (debug / out-of-bounds)
reset_sector_downs() -> void           # Match calls on new sector (also done automatically on sector "liberated")
add_boiler_bucks(delta:int) -> void    # host; emits currency_changed (Match/Economy may own the authoritative ledger)
```
Legacy call order `apply_damage(amount, hit_pos:Vector3, source, dmg_type, is_weakpoint)` is still accepted (detected
by the 2nd arg being a Vector3) so old enemy code keeps working. New code must use the ARCHITECTURE order.

## Queries
`is_local() -> bool` (this peer controls it), `is_alive()/is_downed()/is_dead()`, `get_life_state()`,
`get_outgoing_damage_mult() -> float` (0.5 while DOWNED), `can_use_weapons() -> bool`, `can_use_primary() -> bool`
(false while DOWNED: secondary only), `get_aim_origin()/get_aim_direction()`, `get_fp_camera()`, `get_weapon_rig()`,
`is_in_vehicle()`, `is_reviving() -> bool`.

## Rules (GDD §7)
Shield absorbs first. hp ≤ 0 → DOWNED: bleed-out 35 s, −10 s per extra down in the sector; crawl 1.5 m/s; secondary
only at −50% dmg. Third down in a sector → DEAD. Revive: an ALIVE teammate within 2.5 m holds Interact 4.0 s (2.5 s if
two revivers). Revived at 35% hp + 2 s invuln. Damage taken while DOWNED shortens bleed-out (1 s per 10 dmg).
Solo (only one player node in the match): bleed-out is 0 but each match has 2 "Dining Dollars": going down with one left
auto-consumes it and self-revives in 5 s (crawling allowed). No Dining Dollars left → DEAD.
DEAD → spectate living teammates (LMB/RMB or Jump cycles). DEAD players auto-respawn next to a living teammate on
`EventBus.sector_state_changed(_, &"liberated", _)`; RestStops/Callbox call `respawn_at`.
All players DOWNED/DEAD (and nobody self-reviving) → host emits `EventBus.squad_wiped` (mirrored to clients via RPC).
Match handles it by calling `respawn_at` on every player.

## Signals emitted (EventBus, guarded with has_signal until Foundation adds them)
Emitted on **every peer** from synced state changes (so client HUDs get them too):
`player_downed(peer_id)`, `player_revived(peer_id, by_peer)`, `player_died(peer_id)`, `player_respawned(peer_id)`.
`player_spawned(peer_id, node)` on every peer when the node enters the tree; `local_player_ready(node)` on the owning peer.
`player_hurt(peer_id, amount, from_pos)` on the host and the owning peer. `squad_wiped()` on all peers.
Legacy `player_health_changed(hp, max_hp, shield)` and `player_damaged(amount, pos, is_emp)` are emitted for the
LOCAL player only, and the local player's hp/shield are mirrored into `GameState.hp/armor` (plain assignment).

## GameState shim (Foundation)
`GameState.apply_player_damage(amount, world_source, is_emp)` should forward to the local player:
```gdscript
var p := _local_player()   # first node in group "player" whose is_local() is true (or the only one)
if p and p.has_method("apply_damage"):
    p.apply_damage(amount, &"emp" if is_emp else &"kinetic", null, world_source); return
# else: old clamp math (no player in tree)
```
`heal_player(hp, armor)` → `p.heal(hp)` + `p.add_shield(armor)`. The player NEVER calls `GameState.apply_player_damage`
(so there is no recursion).

## Update (v2)
- Net (spawner) emits player_spawned / local_player_ready; the player does not.
- On remote copies ViewmodelCanvasLayer is hidden (not freed); FP camera never current.
- Third-person body = gameplay/revive/PlayerAvatar.gd, created at runtime as child `Avatar`; get_avatar(). Holds the weapon world model for synced weapon_id.
- DEAD local player gets gameplay/revive/SpectateCamera.gd; `get_spectate_target_name()`.
- Synced extras for HUD: revive_count, respawn_count, reviving_peer, self_reviving, revivers, loadout, net_status, net_speed_mult.
- player_revived(peer_id=TARGET, by_peer=REVIVER).
