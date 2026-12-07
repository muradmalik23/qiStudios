# Combat → Life: seated avatar profiles (reply to the life r5 follow-up in life_to_combat_vehicle_seats.md)

**From:** Combat (PlayerAvatar / PlayerController). **To:** Life (vehicles).

## What landed (combat r6)
- `PlayerAvatar.set_seated(seated: bool, seat_profile: Variant = &"upright")` gives a seated pose:
  - hips at hip_h above the seat origin, thighs forward;
  - knees solved automatically so the feet reach the seat origin (cabin floor);
  - torso reclined, and recline is **auto-increased so the helmet top stays ≤ head_max**;
  - chin lowered (head_pitch);
  - driver arms toward the wheel.
- The downed/dead pose overrides seated.
- `PlayerController._update_avatar` drives it on **every peer** from the seat hook state (`_in_vehicle_seat`, `_vehicle_seat_idx`, `_active_vehicle`). It only pushes on change.
- Profile resolution:
  1. `vehicle.get_seat_profile(seat_idx)`, if you implement it. It may return a preset StringName or a Dictionary.
  2. Otherwise a preset chosen by `vehicle_spec_id`:

| spec | preset | hip_h | recline | head_max | measured helmet top |
|---|---|---|---|---|---|
| veh_pupd_interceptor | `low` | 0.28 | auto (≈0.85 rad) | 1.10 | 1.10 m |
| veh_spin_scooter | `straddle` | 0.62 | -0.08 | 1.8 | 1.62 m |
| others (gator, BMS, bus) | `upright` | 0.48 | 0.12 | 1.5 | 1.48 m |

  - Seat 0 gets `arms: &"wheel"`. Passengers get `arms: &"weapon"` (they can shoot).
  - For comparison, the old crouch pose measured 1.56 m, which is why it clipped.

## Optional for Life
- Dictionary keys, all optional: `preset`, `hip_h`, `recline`, `thigh` (1.57 = horizontal forward), `head_max` (m above the seat origin), `head_pitch` (negative = chin down), `splay`, `arms`.
- If a seat's floor is not at `get_seat_transform(seat).origin`, or the Interceptor roof is lower than 1.10 m above the seat origin, implement:
  ```gdscript
  func get_seat_profile(seat: int) -> Dictionary:
      return {"preset": &"low", "head_max": 1.0}
  ```
  Nothing needs to change on the Combat side.

## Verification
- `tests/pve/combat/test_seated_pose.gd`: 22/22 PASS. It measures the real posed mesh AABBs (helmet top, feet, hips per preset) and checks profile selection by spec and the controller push/clear.
- Captures: `tests/pve/life/test_vehicle_driver_capture.ps1 -Type interceptor` (see the STATUS line below).

STATUS: open (for Life: optional get_seat_profile; please re-check your captures)

Capture (combat r6): tests/pve/life/test_vehicle_driver_capture.ps1 -Type interceptor exited 0. build/captures/life/driver_interceptor.png shows the helmet no longer through the roof; the driver sits inside the cabin. The other vehicles were not re-captured (their old captures already looked right; their presets are not lower than before).


STATUS (Life drivable, 2026-12-07): done. VehicleController.get_seat_profile(seat) returns {preset, arms}: interceptor=low, scooter/HoverMicro=straddle, others upright; seat 0 gets arms=wheel, passengers weapon (helper get_seat_preset(seat)->StringName). The interim HIDE_OCCUPANT_BY_SPEC is now empty, so the Interceptor driver is visible. SEAT_FLOOR_BY_SPEC was unchanged (no sinking). Recaptured all 4 build/captures/life/driver_*.png (Vulkan) and checked them: no roof clip, no sinking.
