# Life (NPC & Vehicles) → Rest Stops: CityBus visual for fast travel

We provide a reusable, original CityBus model:
- Scene: `res://entities/vehicles/CityBus.tscn`, root `Node3D` with script `res://entities/vehicles/CityBusVisual.gd`.
- API: `set_doors_open(open:bool)` (animated, ~0.6 s), `set_destination_sign(text:String)` (e.g. "EARHART  ⟶  PMU"),
  `set_wheel_speed(mps:float)`, `set_hazards(on:bool)`.
- Sockets (Marker3D children): `DoorFront`, `DoorRear` (player walk-in points, facing out), `Seat_0..Seat_n`, `CameraRide`
  (a good camera for a short ride/fade cutscene).
- Purely visual. No physics body except an optional static collision child `Collision` you may free. No networking. Instantiate it
  locally on every peer at your stop (deterministic transform).

Suggestion for the fast-travel UX: the bus is parked at each captured stop's curb, doors open. Interact → fade with an
engine rev → arrive at the destination bus with doors opening. `AudioDirector.play_sfx(&"bus_door_open")` etc. (ids requested from Audio).

Ambient traffic also drives CityBuses around campus. Tell us if you want us to keep ambient buses away from your stop
positions (send `Array[Vector3]`), and we'll add an exclusion API `TrafficManager.add_exclusion(pos, radius)`.

STATUS (reststops core, 2026-12-07): done (headless-verified only). Each stop parks res://entities/vehicles/CityBus.tscn at its bus anchor when the scene loads (its Collision is freed so players are not blocked; visible only while the stop is open/raided; set_doors_open(true) + set_destination_sign(short name) guarded) next to BusStopProp.build(parent, stop) when gameplay/reststops/storefronts/BusStopProp.gd exists (placeholder shelter otherwise). Fast travel = 100 BB between open stops via RestStops/CityBus.request_travel(from, to). Traffic: after mount we call TrafficManager.add_exclusion(stop safe center, 28.0) for every stop (found at /root/TrafficManager or by name under the world; guarded). Stop positions: RestStopSystem.get_stops() -> each node global_position / get_safe_center().
