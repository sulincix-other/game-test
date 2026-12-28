class_name GarrisonCatalog
extends RefCounted
## Static garrison metadata for alarm-shelter hosts (Town Center + defensive towers).
##
## Data lives here as constants keyed by stable building id so gameplay rules do
## not depend on [BuildingDefinition] edits. BuildingDefinition may later expose
## optional `garrison_aura_radius` / `garrison_capacity` fields; see
## docs/integration/garrison_alarm_world_patch.md for the additive field snippet.
##
## Defensive-tower audit (all building resources with the `tower` tag):
## Watchtower, Guard Tower, Ballista Tower and Grand Bastion. All four are
## purely defensive towers and are included; walls, gates and every other
## building (including Campfire / Healing Shrine auras) are not hosts.

const TOWN_CENTER_BUILDING_ID: StringName = &"building.town_center"
const WATCHTOWER_BUILDING_ID: StringName = &"building.watchtower"
const GUARD_TOWER_BUILDING_ID: StringName = &"building.guard_tower"
const BALLISTA_TOWER_BUILDING_ID: StringName = &"building.ballista_tower"
const GRAND_BASTION_BUILDING_ID: StringName = &"building.grand_bastion"

const TOWN_CENTER_AURA_RADIUS: float = 12.0
const TOWN_CENTER_CAPACITY: int = 10
const WATCHTOWER_AURA_RADIUS: float = 7.0
const WATCHTOWER_CAPACITY: int = 4
const GUARD_TOWER_AURA_RADIUS: float = 8.0
const GUARD_TOWER_CAPACITY: int = 6
const BALLISTA_TOWER_AURA_RADIUS: float = 8.0
const BALLISTA_TOWER_CAPACITY: int = 6
const GRAND_BASTION_AURA_RADIUS: float = 9.0
const GRAND_BASTION_CAPACITY: int = 8

const HOST_KIND_TOWN_CENTER: StringName = &"town_center"
const HOST_KIND_TOWER: StringName = &"tower"

const TOWN_CENTER_ENTRY: Dictionary = {
	"building_id": TOWN_CENTER_BUILDING_ID,
	"display_name": "Town Center",
	"host_kind": HOST_KIND_TOWN_CENTER,
	"aura_radius": TOWN_CENTER_AURA_RADIUS,
	"capacity": TOWN_CENTER_CAPACITY,
	"defensive_tower": false,
}

const DEFENSIVE_TOWER_ENTRIES: Array[Dictionary] = [
	{
		"building_id": WATCHTOWER_BUILDING_ID,
		"display_name": "Watchtower",
		"host_kind": HOST_KIND_TOWER,
		"aura_radius": WATCHTOWER_AURA_RADIUS,
		"capacity": WATCHTOWER_CAPACITY,
		"defensive_tower": true,
	},
	{
		"building_id": GUARD_TOWER_BUILDING_ID,
		"display_name": "Guard Tower",
		"host_kind": HOST_KIND_TOWER,
		"aura_radius": GUARD_TOWER_AURA_RADIUS,
		"capacity": GUARD_TOWER_CAPACITY,
		"defensive_tower": true,
	},
	{
		"building_id": BALLISTA_TOWER_BUILDING_ID,
		"display_name": "Ballista Tower",
		"host_kind": HOST_KIND_TOWER,
		"aura_radius": BALLISTA_TOWER_AURA_RADIUS,
		"capacity": BALLISTA_TOWER_CAPACITY,
		"defensive_tower": true,
	},
	{
		"building_id": GRAND_BASTION_BUILDING_ID,
		"display_name": "Grand Bastion",
		"host_kind": HOST_KIND_TOWER,
		"aura_radius": GRAND_BASTION_AURA_RADIUS,
		"capacity": GRAND_BASTION_CAPACITY,
		"defensive_tower": true,
	},
]

const DEFENSIVE_TOWER_IDS: Array[StringName] = [
	WATCHTOWER_BUILDING_ID,
	GUARD_TOWER_BUILDING_ID,
	BALLISTA_TOWER_BUILDING_ID,
	GRAND_BASTION_BUILDING_ID,
]

const HOST_IDS: Array[StringName] = [
	TOWN_CENTER_BUILDING_ID,
	WATCHTOWER_BUILDING_ID,
	GUARD_TOWER_BUILDING_ID,
	BALLISTA_TOWER_BUILDING_ID,
	GRAND_BASTION_BUILDING_ID,
]


## True when [param building_id] can host a garrison alarm.
static func is_host(building_id: StringName) -> bool:
	return HOST_IDS.has(building_id)


## True only for the Town Center id.
static func is_town_center(building_id: StringName) -> bool:
	return building_id == TOWN_CENTER_BUILDING_ID


## True for defensive tower host ids (Watchtower, Guard Tower, Ballista Tower, Grand Bastion).
static func is_defensive_tower(building_id: StringName) -> bool:
	return DEFENSIVE_TOWER_IDS.has(building_id)


## Copy of the metadata entry for [param building_id], or `{}` when not a host.
static func get_entry(building_id: StringName) -> Dictionary:
	if building_id == TOWN_CENTER_BUILDING_ID:
		return TOWN_CENTER_ENTRY.duplicate(true)
	for entry: Dictionary in DEFENSIVE_TOWER_ENTRIES:
		if (entry["building_id"] as StringName) == building_id:
			return entry.duplicate(true)
	return {}


## Aura radius in metres for a host building id (0.0 when not a host).
static func get_aura_radius(building_id: StringName) -> float:
	var entry: Dictionary = get_entry(building_id)
	return float(entry.get("aura_radius", 0.0))


## Garrison capacity for a host building id (0 when not a host).
static func get_capacity(building_id: StringName) -> int:
	var entry: Dictionary = get_entry(building_id)
	return int(entry.get("capacity", 0))


## Display name for a host building id (empty when not a host).
static func get_display_name(building_id: StringName) -> String:
	var entry: Dictionary = get_entry(building_id)
	return String(entry.get("display_name", ""))


## Copy of every host building id in catalogue order (Town Center first).
static func get_host_ids() -> Array[StringName]:
	return HOST_IDS.duplicate()


## Copy of every defensive tower building id in catalogue order.
static func get_defensive_tower_ids() -> Array[StringName]:
	return DEFENSIVE_TOWER_IDS.duplicate()


## Copy of every metadata entry (Town Center first, then towers).
static func get_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = [TOWN_CENTER_ENTRY.duplicate(true)]
	for entry: Dictionary in DEFENSIVE_TOWER_ENTRIES:
		entries.append(entry.duplicate(true))
	return entries
