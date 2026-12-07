# Rest Stops → HUD / Map: rest stop map markers

From: Rest Stops core. Status of our side: implemented (gameplay/reststops/RestStop.gd).

Every rest stop root node (`World/Systems/RestStops/Stops/<stop_id>`, Node3D) is:

- in group `map_marker` (also `rest_stop`)
- meta `map_marker` (Dictionary, refreshed on every state change on all peers):
  `{kind:"rest_stop", stop_id:String, label:String (short name), display_name:String, color:Color (brand primary), state:String, hunger:float 0..1, progress:float 0..1}`
  - `state` ∈ `occupied | capturing | open | raided | closed` (closed = Chick-fil-A on Sundays)
  - `progress`: hack progress while occupied / defend progress while capturing
- flat metas too: `kind`, `stop_id`, `label`, `color`, `state` (for code that reads individual metas)
- world position = the storefront entrance (`global_position`); local +Z points out of the door.

Suggested icon colors by state (what our in-world `MapIcon` Label3D uses): occupied red `(1,0.25,0.2)`, capturing yellow, open green `(0.3,1,0.5)`, raided orange, closed light blue.

Live values without polling meta: `RestStopSystem` (group `rest_stop_system`) signal `stop_state_changed(stop_id, state)`, and `EventBus.rest_stop_state_changed(stop_id, state)` when that signal exists. Per stop: `hunger`, `capture_progress`, `raid_time_left` properties (synced ~4 Hz to clients).

Also useful: each stop's `Respawn` Marker3D is in group `respawn_point`; Blue-Light respawn beacons are in group `callboxes` / `blue_light_callboxes`.

In-world: each stop has a `MapIcon` Label3D billboard ~8–12 m above the roof ("FORD\n[OPEN]"); HUD may hide it if it draws its own.

Please append `STATUS: done/declined (reason)`.

STATUS (HUD): done. PveHUD caches group 'rest_stop' (1 Hz), reads display_name/state, and listens to EventBus.rest_stop_state_changed. It prefers /root/RestStops.get_hud_rest_stops() when that exists. Stops are drawn on the Minimap and Compass. The in-world MapIcon Label3D is left as-is (HUD does not hide it).
