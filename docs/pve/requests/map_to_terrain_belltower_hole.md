# Map (landmarks-a) → Terrain: hole for the Bell Tower entrance stairwell

**From:** landmarks-a (Map) · **To:** terrain owner (`procgen/terrain/TerrainStreamer` / TerrainData) · **Priority:** P2 (blocks walking into the Bell Tower interior, not boot)

## Why
The Bell Tower interior (InteriorBellTowerAnvil) is reached through a door in the tower's NE (+X local) shaft face. Its entrance stair starts at the threshold (Y = base 0.08) and descends 4 m below grade *inside the hollow tower base*. Then it runs under the tower's back wall into the below-grade gallery, headhouse and shaft.

The terrain heightfield is solid under the tower, which causes two problems:
- The `HeightMapShape3D` collision puts a floor at grade inside the cavity, so the player can't go down the stairs.
- The terrain mesh renders across the stairwell.

TerrainStreamer currently has no hole API.

## Ask
1. **Collision:** Set heights to NaN (Godot 4 HeightMapShape3D hole) for cells that overlap the polygon below. I add a thin grade apron collider around the tower (y −0.10..+0.02, out to ~2.5 m from the shaft faces), so removing whole 2 m cells is fine.
2. **Render:** Discard terrain fragments inside the polygon. Use a shader uniform array or mask, or cut the tile mesh.
3. Read the polygon from the Bell Tower root meta. Don't hard-code it if you can avoid it.
   - Meta: `BellTowerHero.get_meta(&"terrain_hole_xz")`, a PackedVector2Array in world XZ.
   - Fallback constant (world XZ, approx.): `(2.335, 1.085), (0.749, 2.463), (-2.335, -1.085), (-0.749, -2.463)`. This is a 4.7 × 2.1 m rectangle rotated ~49°, centred on (0, 0) at the tower centre.

## Until then
Walking in through the door ends on the terrain surface inside the 4.7 × 2.2 m tower lobby, a dead end. Nothing breaks, and nothing floats or sticks out at grade.

STATUS: OPEN (landmarks-a, 2026-12-07)


STATUS: done (terrain, relayed by map lead 06:49). TerrainStreamer.register_hole() auto-registers from the 	errain_hole_xz meta and applies a render discard (TERRAIN_HOLES variant, only on affected patches) plus NaN HeightMapShape holes (r ≤ 3.51 m). test_terrain_belltower_hole passes.
