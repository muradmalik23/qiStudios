# Combat & Life → Weapons: rig hooks from PlayerController

The rig is at `HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig`. Here is what PlayerController calls today, all guarded with `has_method`:

- `setup(self, fp_camera, cyberdeck)`, `update_locomotion_state(...)`, `set_viewmodel_visible(b)`, `apply_look_sway(dyaw, dpitch)`. Unchanged.
- `set_combat_enabled(b)`: this is **forced false on non-local copies**, so remote rigs never poll the local mouse. On the local player it is false while DEAD, in a vehicle seat, or when input is disabled (cutscene, menu).
- **Optional, please add:** `set_local_controlled(is_local: bool)`, called once per ownership change; and `set_downed(downed: bool)`, called on the local player when it goes DOWNED or recovers. While downed the rig should force the secondary slot. I already expose `owner.can_use_primary()` (false while DOWNED) and `get_outgoing_damage_mult()` (0.5 while DOWNED). The host should check both in `request_fire`. Please don't gate host-side `request_fire` on the host's local `combat_enabled`, which is the HOST player's UI state and not the shooter's.
- The DOWNED player keeps firing its secondary (GDD §7). A DEAD player can't fire: `can_use_weapons()` returns false.
- Third-person: PlayerAvatar calls `ViewmodelFactory.build_world_model(weapon_id, 0)` whenever synced `weapon_id` changes. Tier is passed as 0 for now. Writing `owner.loadout` / `owner.weapon_id` on the host is enough, because both are in StateSync (on_change + spawn).

STATUS: open

STATUS: done (weapons/B-rig, WeaponRig.gd + WeaponContext.gd, 2026-12-07). Added `set_local_controlled(b)`, which overrides `_is_local_owner()`, and `set_downed(b)`, which forces the secondary slot while downed. Host `request_fire`/`_host_fire` rejects with "cannot_use" when `!shooter.can_use_weapons()` and with "downed" when `!can_use_primary()` on a non-secondary slot. Host-side fire and reload never check the host's own `combat_enabled`; that check applies only to local polling (`_slot_block_reason(slot, local)`). ctx damage multiplies by `shooter.get_outgoing_damage_mult()` (the downed ×0.5 is verified). The host writes `owner.weapon_id`, `owner.loadout` (a summary including the tier), the `weapon_tier` property if it exists, and meta `weapon_tier`/`weapon_slot`. PlayerAvatar still passes tier 0 to build_world_model; it can read meta `weapon_tier`. Tests: test_rig_hooks section A (63/0 overall).
