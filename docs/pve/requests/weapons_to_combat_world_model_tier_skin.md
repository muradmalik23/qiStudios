# Weapons → Combat & Life: third-person weapon model tier and skin

From: Weapons lead.

`gameplay/revive/PlayerAvatar.gd:191` calls `ViewmodelFactory.build_world_model(weapon_id, tier)`. Tier is always 0, and no skin is passed.

The host now writes `owner.loadout` (with tier), `owner.weapon_id`, and player metas `weapon_tier` / `weapon_slot`. Player meta `weapon_skins` holds the skins (keyed by weapon_id; slot keys are also accepted).

**Ask:** in `set_weapon`, read the tier from `owner.get_meta("weapon_tier", 0)`, or from the loadout entry for the active slot, so remote players show the rarity glow. Then call the skin-aware helper:
```gdscript
var m: Variant = factory.call(&"build_world_model_for", weapon_id, tier, owner_player) if factory.has_method(&"build_world_model_for") else factory.call(&"build_world_model", weapon_id, tier)
```
`build_world_model_for(id, tier, owner, scale=1.0)` resolves the owner's skin itself. Rebuild when the tier or the skin changes, not only when the id changes.

STATUS: open

STATUS: done (combat r7). Two new synced properties on PlayerController: `weapon_tier: int` and `weapon_skin: StringName`, added to the StateSync config as properties/33 and properties/34 (spawn=true, on_change). The host recomputes them at 5 Hz in `_host_refresh_weapon_cosmetics()`.
- Tier comes from the loadout entry for meta `weapon_slot` whose id matches `weapon_id`. If none, any loadout entry with that id; if none, meta `weapon_tier`.
- Skin comes from `WeaponSkins.skin_for_owner(player, weapon_id, slot)`. Unknown skins are dropped.
- We did not call `build_world_model_for(id, tier, owner)`. The `weapon_skins`/`weapon_tier` metas exist only on the host, so on a client that call would always resolve to no skin. `PlayerAvatar.set_weapon(id, tier, skin)` calls `build_world_model(id, tier, 1.0, skin)` with the replicated values instead.
- The avatar rebuilds when the id, tier or skin changes. The hand model carries metas `weapon_tier` and `weapon_skin`.
- Test: tests/pve/combat/test_world_model_tier_skin.gd passes 16/16.
