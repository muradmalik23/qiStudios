class_name PhysicsLayers
extends RefCounted
## Canonical 3D Jolt Physics collision layers, masks, query masks, and setters.
## Matches project.godot [layer_names] and docs/03 Section 3.2 verbatim.

# 1-based layer indices (for set_collision_layer_value / ProjectSettings inspection)
const LAYER_WORLD_STATIC: int = 1
const LAYER_PLAYER_BODY: int = 2
const LAYER_VEHICLES: int = 3
const LAYER_ENEMIES_NPCS: int = 4
const LAYER_DYNAMIC_PROPS: int = 5
const LAYER_PROJ_PLAYER: int = 6
const LAYER_PROJ_ENEMY: int = 7
const LAYER_INTERACT_HACK: int = 8

# Bitmask constants (Layers 1..8)
const WORLD_STATIC: int = 0x01   # 1
const PLAYER_BODY: int = 0x02    # 2
const VEHICLES: int = 0x04       # 4
const ENEMIES_NPCS: int = 0x08   # 8
const DYNAMIC_PROPS: int = 0x10  # 16
const PROJ_PLAYER: int = 0x20    # 32
const PROJ_ENEMY: int = 0x40     # 64
const INTERACT_HACK: int = 0x80  # 128

# Canonical collision_mask bitmasks (docs/03 §3.2)
const MASK_WORLD_STATIC: int = 0x00   # 0: static world does not actively scan
const MASK_PLAYER_BODY: int = 0x1D    # 29: WORLD_STATIC | VEHICLES | ENEMIES_NPCS | DYNAMIC_PROPS
const MASK_VEHICLES: int = 0x1F       # 31: WORLD_STATIC | PLAYER_BODY | VEHICLES | ENEMIES_NPCS | DYNAMIC_PROPS
const MASK_ENEMIES_NPCS: int = 0x1F   # 31: WORLD_STATIC | PLAYER_BODY | VEHICLES | ENEMIES_NPCS | DYNAMIC_PROPS
const MASK_DYNAMIC_PROPS: int = 0x1F  # 31: WORLD_STATIC | PLAYER_BODY | VEHICLES | ENEMIES_NPCS | DYNAMIC_PROPS
const MASK_PROJ_PLAYER: int = 0x9D    # 157: WORLD_STATIC | VEHICLES | ENEMIES_NPCS | DYNAMIC_PROPS | INTERACT_HACK
const MASK_PROJ_ENEMY: int = 0x17     # 23: WORLD_STATIC | PLAYER_BODY | VEHICLES | DYNAMIC_PROPS
const MASK_INTERACT_HACK: int = 0x06  # 6: PLAYER_BODY | VEHICLES

# Special raycast / shape-query masks (docs/03 §3.2 & spec_extract §2.2)
const MASK_HACK_QUERY: int = 0x8C     # 140: VEHICLES | ENEMIES_NPCS | INTERACT_HACK
const MASK_LOS_OCCLUSION: int = 0x07  # 7: WORLD_STATIC | PLAYER_BODY | VEHICLES

const LAYER_NAMES: Dictionary = {
	LAYER_WORLD_STATIC: "WORLD_STATIC",
	LAYER_PLAYER_BODY: "PLAYER_BODY",
	LAYER_VEHICLES: "VEHICLES",
	LAYER_ENEMIES_NPCS: "ENEMIES_NPCS",
	LAYER_DYNAMIC_PROPS: "DYNAMIC_PROPS",
	LAYER_PROJ_PLAYER: "PROJ_PLAYER",
	LAYER_PROJ_ENEMY: "PROJ_ENEMY",
	LAYER_INTERACT_HACK: "INTERACT_HACK",
}


static func apply(node: CollisionObject3D, layer_bits: int, mask_bits: int) -> void:
	if node == null:
		return
	node.collision_layer = layer_bits
	node.collision_mask = mask_bits


static func configure_static(node: CollisionObject3D) -> void:
	apply(node, WORLD_STATIC, MASK_WORLD_STATIC)


static func configure_player(node: CollisionObject3D) -> void:
	apply(node, PLAYER_BODY, MASK_PLAYER_BODY)


static func configure_vehicle(node: CollisionObject3D) -> void:
	apply(node, VEHICLES, MASK_VEHICLES)


static func configure_enemy(node: CollisionObject3D) -> void:
	apply(node, ENEMIES_NPCS, MASK_ENEMIES_NPCS)


static func configure_prop(node: CollisionObject3D) -> void:
	apply(node, DYNAMIC_PROPS, MASK_DYNAMIC_PROPS)


static func configure_player_projectile(node: CollisionObject3D) -> void:
	apply(node, PROJ_PLAYER, MASK_PROJ_PLAYER)


static func configure_enemy_projectile(node: CollisionObject3D) -> void:
	apply(node, PROJ_ENEMY, MASK_PROJ_ENEMY)


static func configure_interactable(node: CollisionObject3D) -> void:
	apply(node, INTERACT_HACK, MASK_INTERACT_HACK)


static func configure_raycast(
	ray: RayCast3D,
	mask_bits: int,
	collide_with_areas: bool = false,
	collide_with_bodies: bool = true
) -> void:
	if ray == null:
		return
	ray.collision_mask = mask_bits
	ray.collide_with_areas = collide_with_areas
	ray.collide_with_bodies = collide_with_bodies


static func configure_hack_raycast(ray: RayCast3D) -> void:
	configure_raycast(ray, MASK_HACK_QUERY, true, true)


static func configure_los_raycast(ray: RayCast3D) -> void:
	configure_raycast(ray, MASK_LOS_OCCLUSION, false, true)


static func configure_player_hitscan_raycast(ray: RayCast3D) -> void:
	configure_raycast(ray, MASK_PROJ_PLAYER, true, true)


static func make_ray_query(
	from_pos: Vector3,
	to_pos: Vector3,
	mask_bits: int,
	exclude: Array[RID] = [],
	collide_with_areas: bool = false,
	collide_with_bodies: bool = true
) -> PhysicsRayQueryParameters3D:
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos, mask_bits, exclude)
	query.collide_with_areas = collide_with_areas
	query.collide_with_bodies = collide_with_bodies
	return query


static func is_in_layer(node: CollisionObject3D, layer_bit: int) -> bool:
	if node == null:
		return false
	return (node.collision_layer & layer_bit) != 0
