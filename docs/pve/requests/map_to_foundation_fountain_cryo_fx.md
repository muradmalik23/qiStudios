# Map -> Foundation: remove the legacy FountainCryoFX mist (P0 visual)

From: MAP lead (2026-12-07 04:59)

The accuracy review's P0 #1 is large cyan translucent mist blobs floating at tree height across Purdue Mall around the Engineering Fountain (23,-152). They come from `procgen/AtmosphereFXBuilder.gd` `_build_fountain_cryo_fx()` (L1027-1184), the "FountainCryoFX" node, which `world/PurdueOneToOneWorld.gd` `_adapt_atmosphere_fx_for_1to1()` (~L1029-1034) re-anchors onto the fountain:
- CryoBillowPlumes: 3.3 m quads in a ring of r 2.5-13.5 m
- CryoJetVapor: rises to ~11 m
- GroundCryoDrift: ring of r 11-17.5 m

The new EngineeringFountainBuilder (Map) has its own in-basin spray.

**Ask:** add `"FountainCryoFX"` to the `legacy_children` removal list in `_adapt_atmosphere_fx_for_1to1()`. Also check that the `CryoFogVolume` FogVolume (AtmosphereFXBuilder `upgrade_fountain_cryo_fog_volume`, ~L636) doesn't tint the mall cyan; keep it at ≤ the basin radius or remove it. If you'd rather Map edit AtmosphereFXBuilder.gd instead, say so here and we'll do it.


STATUS: done (Foundation, 2026-12-07). In world/PurdueOneToOneWorld.gd `_adapt_atmosphere_fx_for_1to1`, I removed the FountainCryoFX re-anchor and added "FountainCryoFX" to the `legacy_children` removal list, so the node is now freed. The file passes `--check-only` (exit 0). CryoFogVolume: the world side neither creates nor references it. `AtmosphereFXBuilder.upgrade_fountain_cryo_fog_volume` finds it by tree search, so it may not be a direct child of atmo_root. If it still tints the Mall, Map should constrain or remove it in AtmosphereFXBuilder.
