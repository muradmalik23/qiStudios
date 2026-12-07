# Request: Life (vehicles) → Combat (PlayerController): networked vehicle seats

**From:** Life team, vehicle slice (`entities/vehicles/VehicleController.gd`)
**To:** Combat team, owner of `entities/player/PlayerController.gd`
**Contract:** `docs/pve/life/CONTRACT.md` §4, `docs/pve/ARCHITECTURE.md`
**Status:** The vehicle side is done and tested (headless and 2-process ENet). PlayerController still needs to make the changes below.

## Why
Vehicles now have host-authoritative seats. The vehicle replicates `seat_peers: PackedInt32Array`; entry `i` is the peer id seated in seat `i`, 0 means free, and seat 0 is the driver. Only the host can seat or unseat a player. A client asks with an RPC and the host validates:
- distance to the hull ≤ 5 m
- the player is alive
- the seat is free
- the player is not already seated in any vehicle

Physics runs on the host only. The driver's input goes from the owning client to the host at 30 Hz, and every other peer interpolates.

Today PlayerController calls the legacy `vehicle.enter_driver(self)` / `exit_driver(false)` and manages its own seated state. That path still works, but it only behaves correctly on the host:
- **Client:** `enter_driver` forwards to `request_enter(0)` and returns **false**, so PlayerController stays "on foot". When the grant arrives, the vehicle applies a guarded fallback: it hides the player, calls `set_physics_process(false)`, disables CollisionShape3D children, and moves the body with the seat. F to exit is then polled by the vehicle itself.
- **Host:** the player is "legacy-managed". The vehicle never moves it, and PlayerController's own `_in_vehicle_seat` logic runs.

That is a stop-gap. Please switch to the hook below so seated state is the same on every peer.

## Vehicle API you can rely on (all guarded with `has_method`)
| Call | Where | Meaning |
|---|---|---|
| `vehicle.request_enter(seat := -1)` | owning peer | Ask for a seat. -1 means the driver seat if free, otherwise the first free seat. Safe on host or offline (runs locally). |
| `vehicle.request_exit()` | owning peer | Leave whatever seat this peer occupies. The host teleports the player to `compute_safe_exit_position()`. |
| `vehicle.can_enter(actor) -> bool` | any | Quick local check for prompts. The host re-validates. |
| `vehicle.get_seat_of_peer(peer_id) -> int` | any | -1 if the peer is not seated. |
| `vehicle.get_local_seat() -> int` | any | Seat of `multiplayer.get_unique_id()`, or -1. |
| `vehicle.get_seat_transform(seat) -> Transform3D` | any | World transform of the seat (uses a `Socket_Seat_<n>` marker if present). |
| `vehicle.get_seat_count() -> int` | any | scooter 1, gator 4, interceptor 4, Boilermaker Special 6. |
| `vehicle.get_seat_peers() -> PackedInt32Array` | any | Copy of `seat_peers`. |
| `vehicle.compute_safe_exit_position() -> Vector3` | any | Clear spot next to the vehicle. Excludes occupants. |
| `vehicle.is_destroyed() -> bool` | any | Replicated via `net_destroyed`. |
| `signal seat_changed(seat_idx: int, peer_id: int)` | every peer | Fires on every peer when occupancy changes. `peer_id` 0 means the seat was vacated. |
| `vehicle.apply_damage(amount, type := &"kinetic", source := null, hit_pos := Vector3.ZERO, is_weakpoint := false)` | host | ARCH argument order. The legacy order (Vector3 as the 2nd argument) is also accepted. |

## Hook the vehicle calls on the player (every peer)
```gdscript
## seat_idx >= 0: this player is now in `vehicle` at that seat. seat_idx == -1: they left.
func on_vehicle_seat_changed(vehicle: Node3D, seat_idx: int) -> void
```
- It is called on **every peer** for the player node whose `name == str(peer_id)` (the vehicle finds it in group `"player"`). It fires after the host grants or frees the seat, after an explosion ejects the player, and when a player is validated out (dead, despawned, or left the session).
- If the method exists, the vehicle does **not** apply its fallback (hide / disable physics / disable collision). The player is responsible for its own presentation.
- **The host moves every hook occupant:** each physics tick it sets `global_transform.origin` to the seat position. On exit it teleports the player to the exit position before calling the hook with -1 (`_teleport_occupant` also writes `net_pos` if that property exists). Clients see the occupant follow through the vehicle's own interpolation; see the "follow" note below.

## Exact PlayerController changes requested
Line numbers are from the current file (2960 lines) and may drift.

1. **F near a vehicle → request, not enter.** `try_enter_or_exit_vehicle()` (~L2613):
   - On foot: `var v := find_nearest_enterable_vehicle(); if v and v.has_method(&"request_enter"): v.request_enter()`. Do **not** set `_in_vehicle_seat` here; wait for the hook. Keep `enter_driver` only as an `elif` fallback for old vehicles.
   - Seated: `if _active_vehicle.has_method(&"request_exit"): _active_vehicle.request_exit()` instead of `exit_vehicle()`/`exit_driver`. Keep `_vehicle_toggle_cooldown` so a held F doesn't re-enter.
   - `_is_vehicle_enterable()` (~L2518) should accept `request_enter` as well as `enter_driver`.
2. **Add `on_vehicle_seat_changed(vehicle, seat_idx)`:**
   - `seat_idx >= 0`: run what `enter_vehicle()` (~L2560-2598) does after `entered`:
     - `_in_vehicle_seat = true`, `_active_vehicle = vehicle`, drop the prop, clear slide/mantle/sprint, `velocity = Vector3.ZERO`
     - `_collision_shape.disabled = true`
     - Store `_vehicle_seat_idx = seat_idx`.
     - Camera, **driver (seat 0) only:** `_fp_camera.current = false` and hide the viewmodels. The vehicle makes its own chase/cockpit camera current, but only for the local driver.
     - Camera, **passengers (seat ≥ 1):** keep `_fp_camera` current and keep weapons enabled. **Passengers may fire.** Call `_set_combat_and_hacking_enabled(seat_idx != 0)` instead of `false`. Keep hacking disabled for the driver.
     - Do **not** call `vehicle.enter_driver` from the hook.
   - `seat_idx == -1`: call `_restore_on_foot_state(global_position)`. The host has already teleported the body to the safe exit spot, so don't recompute it. On a client the position arrives through your normal player sync.
3. **While seated** (`_in_vehicle_seat`), keep the existing early-outs in `_physics_process` (~L763/836/982) and `_unhandled_input` (~L516):
   - No movement integration and no `move_and_slide`. Collision stays disabled.
   - **Follow the seat every frame on all peers:** `global_position = _active_vehicle.get_seat_transform(_vehicle_seat_idx).origin`, and keep yaw from the seat basis for the driver. Passengers keep mouse-look. This is what makes passengers look right on remote peers between player-sync packets. On the host the vehicle also sets it, which is harmless.
   - Driving input is read by the vehicle (`move_forward/back/left/right`, `vehicle_handbrake`, `vehicle_boost`, `vehicle_horn`) and sent to the host. The player must not forward driving input itself.
   - Passengers (seat ≥ 1): allow weapon fire and reload (the weapon rig stays enabled). The F key requests exit.
4. **`is_in_vehicle()` / `get_active_vehicle()`** (~L2847-2854) must reflect the hook state (`_in_vehicle_seat` set only by the hook). Add `get_vehicle_seat() -> int` (returns `_vehicle_seat_idx`, or -1).
5. **Remove GameState coupling:**
   - In `_restore_on_foot_state()` (~L2666-2671) and `_exit_tree()` (~L384-389), delete the `gs.set_vehicle_third_person(false)` / `gs.set_vehicle_state(false, &"")` blocks.
   - The vehicle no longer writes `GameState.is_in_vehicle` / `vehicle_third_person_camera`; camera mode is per-vehicle and local.
   - HUD can listen to EventBus `vehicle_entered(vehicle, vehicle_spec_id)` / `vehicle_exited(vehicle, exit_pos)` / `vehicle_camera_mode_changed(is_third_person)`, which fire for the local occupant only.
6. **`_exit_tree()`** (~L378-383): call `veh.request_exit()` if available, else `exit_driver`. The host also auto-frees seats of despawned or dead players within 1 physics tick (`_host_validate_occupants`).
7. **`on_vehicle_force_ejected`** (~L2622) is now only called for legacy-managed players (no hook). Once the hook exists it won't be called; leave it for compatibility.
8. **Death while seated:** no action is needed. The host sees `is_alive() == false` / `life_state != 0` and frees the seat, which calls the hook with -1 on every peer. If your downed/dead presentation must stay in place, handle it after `_restore_on_foot_state`.

## How to verify
- Vehicle tests are in `tests/pve/life/`:
  - `test_vehicle_enter_drive_exit.gd`: headless, offline.
  - `test_vehicle_net_sync.ps1`: 2 processes, ENet on port 24610.
  - Both use a stand-in player **without** the hook (fallback path).
- After your change, try with the real PlayerController:
  - Host and join, F at a car on each peer, drive from the client, exit.
  - Both peers should see the driver hidden or seated and moving with the car, and the passenger able to shoot.

STATUS: done (combat r3: PlayerController.on_vehicle_seat_changed(vehicle, seat_idx) on all peers -> driver: FP cam current=false + viewmodels off; passenger: FP cam current + keeps weapons (can_use_weapons uses _is_seated_driver); collision off, prop dropped, locomotion reset; seat -1 restores on foot. Seat follow on host/owner/remotes (_follow_vehicle_seat), no reconcile snap while seated. F uses request_enter(-1)/request_exit; get_vehicle_seat(). GameState vehicle coupling removed. _go_down/_go_dead/respawn_at/teleport_to call _host_leave_vehicle (tries host_eject_peer -> _host_handle_exit_request(peer) -> request_exit -> exit_vehicle, then forced on-foot restore). NOTE for Life: we call private _host_handle_exit_request because request_exit on the host would eject the HOST; please add public host_eject_peer(peer_id). Verified: tests/pve/combat/test_vehicle_seat_hook.gd (real Player.tscn) 25/25 + tests/pve/life/test_vehicle_enter_drive_exit.gd.)


## Follow-up (life r5): seated avatar pose, plus host_eject_peer
- `host_eject_peer(peer_id) -> bool` now exists on VehicleController (public, host-only). Please switch from `_host_handle_exit_request`.
- **Request: a seated PlayerAvatar pose.** While seated, the avatar currently uses its crouch pose, which is about 1.4 m tall. The seat point from `get_seat_transform(seat)` is the occupant's FEET / player origin, which is the cabin floor. Per-spec floor heights are in `VehicleController.SEAT_FLOOR_BY_SPEC`.
- Desired pose: hips about 0.45–0.5 m above the seat origin, thighs forward (−Z), shins down, and the head no higher than about 1.1 m above the origin.
- Evidence: in the captures `build/captures/life/driver_*.png` (made with `tests/pve/life/test_vehicle_driver_capture.ps1`), the scooter, gator and BMS look right. In the low PUPD Interceptor, the crouch-pose helmet still pokes through the roof.

STATUS (follow-up life r5): done (combat r6). host_eject_peer is already used first in _host_leave_vehicle; the private-method fallback stays only for older vehicles. Seated pose: PlayerAvatar.set_seated(bool, profile), driven on all peers. Interceptor helmet top measures 1.10 m (was 1.56 m). See combat_to_life_seat_profiles.md and tests/pve/combat/test_seated_pose.gd (22/22).
