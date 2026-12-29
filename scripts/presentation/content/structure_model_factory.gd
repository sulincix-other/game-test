class_name StructureModelFactory
extends RefCounted
## Builds primitive-only low-poly buildings and resource node placeholder models.
##
## Each builder returns a fresh Node3D centered on its footprint at x/z = 0 with
## the base resting on y = 0 and the readable front facing +Z. Models contain
## only Node3D / MeshInstance3D nodes: no scripts, no physics, no gameplay state.

const PropKit := preload("res://scripts/presentation/content/structure_prop_kit.gd")
const SettlementBuilders := preload("res://scripts/presentation/content/structure_settlement_builders.gd")
const MilitaryBuilders := preload("res://scripts/presentation/content/structure_military_builders.gd")
const FortificationBuilders := preload("res://scripts/presentation/content/structure_fortification_builders.gd")
const ResourceBuilders := preload("res://scripts/presentation/content/structure_resource_builders.gd")

## Watchtower is the tier-1 tower, so its 7.5 m original build is scaled to ~4.6 m
## to leave headroom for the taller Guard Tower (~5.2 m) and Ballista Tower (~5.6 m).
const WATCHTOWER_SCALE: float = 0.62


## Returns a new model for a known structure/resource key, or null if unknown.
static func build(key: StringName) -> Node3D:
	# Core fortifications and settlement halls live in split factories (visual pass).
	if BuildingCoreFortFactory.handles(key):
		return BuildingCoreFortFactory.build(key)
	if BuildingCoreHallFactory.handles(key):
		return BuildingCoreHallFactory.build(key)
	if SaplingModelFactory.is_known_key(key):
		return SaplingModelFactory.build(key)
	match key:
		&"building.house":
			return HouseStructureFactory.build()
		&"building.campfire":
			return _build_campfire()
		&"building.barracks":
			return _build_barracks()
		&"building.archery_range":
			return _build_archery_range()
		&"building.stable":
			return _build_stable()
		&"building.workshop":
			return _build_workshop()
		&"building.watchtower":
			return _build_watchtower()
		&"building.resource_camp":
			return _build_resource_camp()
		&"building.blacksmith":
			return _build_blacksmith()
		&"building.healing_shrine":
			return _build_healing_shrine()
		&"building.wooden_wall":
			return _build_wooden_wall()
		&"building.stone_wall":
			return _build_stone_wall()
		&"building.reinforced_wall":
			return _build_reinforced_wall()
		&"building.guard_tower":
			return _build_guard_tower()
		&"building.ballista_tower":
			return _build_ballista_tower()
		&"resource.wood":
			return _build_wood_resource()
		&"resource.stone":
			return _build_stone_resource()
		&"resource.gold":
			return _build_gold_resource()
		&"building.market", &"building.tavern", &"building.siege_foundry", &"building.command_post", &"building.university", &"building.grand_bastion", &"building.dock", &"resource.berry", &"resource.sheep", &"resource.deer", &"resource.boar", &"resource.fish":
			return FrontierStructureFactory.build(key)
		&"resource.tree_pine", &"resource.tree_oak", &"resource.tree_birch", &"resource.tree_maple", &"resource.stump":
			return ForestModelFactory.build(key)
		&"building.farm", &"building.mill", &"building.hunting_lodge", &"building.grand_armory", &"building.monastery", &"building.bazaar", &"building.great_wall", &"building.shipyard":
			return Wave2StructureFactory.build(key)
		&"building.dawnspire_sanctum", &"building.forgehold", &"building.wardengrove_lodge", &"building.caravanserai":
			return NationStructureFactory.build(key)
		&"building.castle", &"building.grand_castle":
			return CastleModelFactory.build()
		_:
			push_warning("StructureModelFactory: unknown structure key '%s'." % String(key))
			return null


# --- Legacy core builder delegates ------------------------------------------

static func _build_campfire() -> Node3D:
	return SettlementBuilders.build_campfire()


static func _build_workshop() -> Node3D:
	return SettlementBuilders.build_workshop()


static func _build_resource_camp() -> Node3D:
	return SettlementBuilders.build_resource_camp()


static func _build_blacksmith() -> Node3D:
	return SettlementBuilders.build_blacksmith()


static func _build_healing_shrine() -> Node3D:
	return SettlementBuilders.build_healing_shrine()


static func _build_barracks() -> Node3D:
	return MilitaryBuilders.build_barracks()


static func _build_archery_range() -> Node3D:
	return MilitaryBuilders.build_archery_range()


static func _build_stable() -> Node3D:
	return MilitaryBuilders.build_stable()


static func _build_watchtower() -> Node3D:
	return MilitaryBuilders.build_watchtower(WATCHTOWER_SCALE)


static func _build_wooden_wall() -> Node3D:
	return FortificationBuilders.build_wooden_wall()


static func _build_stone_wall() -> Node3D:
	return FortificationBuilders.build_stone_wall()


static func _build_reinforced_wall() -> Node3D:
	return FortificationBuilders.build_reinforced_wall()


static func _build_guard_tower() -> Node3D:
	return FortificationBuilders.build_guard_tower()


static func _build_ballista_tower() -> Node3D:
	return FortificationBuilders.build_ballista_tower()


static func _build_wood_resource() -> Node3D:
	return ResourceBuilders.build_wood_resource()


static func _build_stone_resource() -> Node3D:
	return ResourceBuilders.build_stone_resource()


static func _build_gold_resource() -> Node3D:
	return ResourceBuilders.build_gold_resource()


# --- Shared prop helpers (kept for other model factories) -------------------

static func _new_root(node_name: String) -> Node3D:
	return PropKit.new_root(node_name)


static func _add_crate(parent: Node3D, pos: Vector3, size: float, rot_y: float = 0.0, mat_id: StringName = &"wood") -> Node3D:
	return PropKit.add_crate(parent, pos, size, rot_y, mat_id)


static func _add_barrel(parent: Node3D, pos: Vector3, radius: float = 0.28, height: float = 0.66) -> void:
	PropKit.add_barrel(parent, pos, radius, height)


## Standing round archery target on a wooden post, facing +Z.
static func _add_target(parent: Node3D, pos: Vector3, rot_y: float = 0.0) -> Node3D:
	return PropKit.add_target(parent, pos, rot_y)


## Free-standing banner pole with a blue flag extending toward +X.
static func _add_banner(parent: Node3D, pos: Vector3, pole_height: float, flag_size: Vector2 = PropKit.DEFAULT_FLAG_SIZE, rot_y: float = 0.0) -> Node3D:
	return PropKit.add_banner(parent, pos, pole_height, flag_size, rot_y)


## Framed window with a dark recess, warm emissive panes and a stone/wood sill.
static func _add_window(parent: Node3D, pos: Vector3, width: float, height: float, rot_y: float = 0.0, lit: bool = true, sill_mat: StringName = &"wood_dark") -> Node3D:
	return PropKit.add_window(parent, pos, width, height, rot_y, lit, sill_mat)


## Iron fire bowl on a short tripod, with glowing coals and layered emissive flames.
static func _add_brazier(parent: Node3D, pos: Vector3, scale: float = 1.0) -> Node3D:
	return PropKit.add_brazier(parent, pos, scale)


## Tied burlap supply sack.
static func _add_sack(parent: Node3D, pos: Vector3, radius: float = 0.24, mat_id: StringName = &"canvas") -> void:
	PropKit.add_sack(parent, pos, radius, mat_id)
