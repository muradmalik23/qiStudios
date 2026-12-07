# NetEntitySync â€” usage for enemies, vehicles, pickups and players

`net/NetEntitySync.gd` is a component that replicates an entity's transform from the host, plus any extra properties you choose. Clients render the transform smoothly, about 100 ms behind the host. Offline it does nothing beyond copying values. It has no `class_name`, so preload it:

```gdscript
const NetEntitySync := preload("res://net/NetEntitySync.gd")
```

## 1. Attach it on every peer before the node enters the tree
Each peer must create the synchronizer at the same path **before** the entity is added to the tree, so the spawn packet finds it. The two places that meet this rule:

- **The entity's `_init()`**: the simplest option. It works for host spawns and client spawns alike:
  ```gdscript
  extends CharacterBody3D
  const NetEntitySync := preload("res://net/NetEntitySync.gd")
  var hp: int = 100
  var ai_state: int = 0
  func _init() -> void:
      NetEntitySync.attach(self, [":hp", ":ai_state"])
  ```
  If the node comes from a `.tscn`, `_init` runs on instantiate and the child gets added then. That also works.
- **`apply_spawn_data(data)` or the spawn_function**. `net_mount` calls `apply_spawn_data` on every peer before the spawner adds the node.

You can also put a `Node` named `NetEntitySync` with this script directly into the entity scene. It builds its `Sync` child in `_enter_tree`, and `extra_props` is exported.

Do **not** attach after `add_child`. The host replicates fine in that case, but clients may miss the synchronizer and log "node not found". `attach()` warns when this happens.

## 2. What you get
```
Enemy (your Node3D / CharacterBody3D)
 â””â”€ NetEntitySync          net_pos: Vector3, net_yaw: float, drive_transform: bool
     â””â”€ Sync               MultiplayerSynchronizer, root_path "../.." (= Enemy)
```
- `NetEntitySync:net_pos` and `NetEntitySync:net_yaw` use mode ALWAYS (unreliable, every `interval`, 0.05 s = 20 Hz by default) with spawn=true.
- Extra props such as `":hp"` are **relative to the entity**. They use ON_CHANGE (delta, reliable-ish) with spawn=true. To override, pass a dictionary: `{path=":seed", mode="never", spawn=true}`. Modes are `always`, `on_change` and `never`.
- **Host / authority** (offline included): every physics tick it copies `global_position` and `global_rotation.y` into `net_*`. This happens after your own `_physics_process`, because children run after parents. It never moves your node. "Authority" means the entity root's multiplayer authority, which by default is 1, the host.
- **Clients**: each received update goes into an interpolation buffer, and `_process` sets your `global_position` and yaw (`global_rotation.y`, keeping x/z) to the value from 100 ms ago. The buffer snaps on jumps over 8 m, so teleports don't slide, and extrapolates at most 150 ms when packets are late.

## 3. Rules for entity scripts
- **Authority comes from the entity root.** The component reads `target.get_multiplayer_authority()` and copies it onto itself and `Sync` whenever the two differ. This happens in `_enter_tree`, in `_ready`, and on every frame. Change authority on the **entity** (recursive or not, before or after attach); never set it on `NetEntitySync`/`Sync` directly, because the next frame overwrites it. Whichever peer holds the entity's authority writes `net_*`; every other peer interpolates. Every peer must apply the same authority. The easiest way is to set it in the spawn_function or in `_enter_tree` from replicated data, so the synchronizer is never rejected as "unauthorized".
- **Simulate only on the host.** In `_physics_process`, `if not multiplayer.is_server(): return` (or skip the movement code). Otherwise gravity and AI on the client will fight the interpolation.
- Extra props must be real script `var`s on the entity, for example `var hp`. Write them only on the host. Clients read them, and setters fire on clients when values change.
- To apply the transform yourself (custom smoothing, animation blending), set `$NetEntitySync.drive_transform = false` and read `$NetEntitySync.get_interpolated()`, which returns `{pos, yaw, ok}`.
- After a host-side teleport, call `$NetEntitySync.capture_now()` so the next packet already carries the new position.
- Players: the root's authority stays 1, so the host sends `net_pos`. The owning client's own player should normally run local prediction instead, so set `drive_transform = false` on the local player only, and keep it true for remote players.
- Pitch, velocity and the like: add them as extra props (`":net_pitch"`, `":velocity"`). For per-frame values, use `{path=":velocity", mode="always"}`.

## 4. Generic helper
`NetEntitySync.make_synchronizer(root, props, interval := 0.05, root_path := NodePath("..")) -> MultiplayerSynchronizer`
builds a synchronizer named `Sync` with a `SceneReplicationConfig`. Add it as a **direct child of the node its paths are relative to** (`root_path ".."`), or pass a different `root_path`. Props are `"node:prop"` strings (ALWAYS, spawn) or `{path, mode, spawn}` dictionaries. The same "before entering the tree on every peer" rule applies.

## 5. Standalone interpolation
```gdscript
var ip := NetEntitySync.Interp.new()     # capacity 32, delay_ms 100, max_extrapolate_ms 150, snap_distance 8.0
ip.push(Time.get_ticks_msec(), pos, yaw)
var s := ip.sample(Time.get_ticks_msec() - 100)   # {pos, yaw, ok}
```

## 6. Tests
`tests/pve/net/test_entity_sync.gd` covers Interp math, the config, the offline host path, and a simulated remote path using a foreign authority in one process. The real two-process test is in the harness (`tools/run_lan_test.ps1`).
