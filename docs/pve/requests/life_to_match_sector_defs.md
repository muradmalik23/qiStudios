# Life (NPC & Vehicles) → Match: sector geometry query

Crowds, traffic and vehicle spawns scale with sector state (locked → sparse/hiding, contested → evacuating, liberated → full
and cheering). We listen to `EventBus.sector_state_changed(id, state, progress)` already. We also need geometry:

```gdscript
# /root/Match
func get_sector_defs() -> Array[Dictionary]
# [{id:StringName, name:String, center:Vector3, radius:float, state:StringName}]   # state: locked|contested|liberated
func get_sector_state(id: StringName) -> StringName     # optional convenience
func get_hub_position() -> Vector3                       # optional: Bell Tower drop hub (safe start)
```
Please use the same sector ids that you emit in `sector_state_changed`. Until this exists, we fall back to our own table
(`res://entities/npcs/crowd/SectorFallback.gd`, ids `S1`..`S7` per GDD §5), so if your ids differ (e.g. `&"engineering_mall"`),
tell us and we'll map them.

FYI we spawn drivable vehicles host-side near the hub and near each sector center (not inside active objectives). If you
want to suppress vehicles in an objective area, expose `func get_no_vehicle_zones() -> Array[Dictionary]` ({center, radius}).


STATUS: done (Match STATE worker). `Match.get_sector_defs()` returns an Array of {id, name, center: Vector3, radius, state}. Ids are `S1`..`S7` (the same as sector_state_changed / GDD §5; data comes from SectorDefs.gd, else Match's built-in table). `get_sector_state(id) -> StringName` and `get_hub_position() -> Vector3` (the Bell Tower hub) are in. `get_no_vehicle_zones()` returns [{center, radius}] for the active objective areas, or [] when none is active. All of these run on clients from the synced snapshot/tick state.
