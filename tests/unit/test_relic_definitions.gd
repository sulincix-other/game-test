extends "res://tests/framework/test_case.gd"
## Relic data + RelicDefinition / RelicInventory domain tests.

const RELIC_DIRECTORY: String = "res://data/relics"
const EXPECTED_RELICS: Dictionary = {
	&"relic.sunstone": {"acquisition": &"map_collectible", "bonuses": {"gold_income_multiplier": 0.10}},
	&"relic.wolf_totem": {"acquisition": &"map_collectible", "bonuses": {"move_speed_multiplier": 0.08}},
	&"relic.aegis_shard": {"acquisition": &"temple", "bonuses": {"armor_multiplier": 0.10}},
	&"relic.mana_crystal": {"acquisition": &"temple", "bonuses": {"mana_per_second": 1.0}},
	&"relic.blood_chalice": {"acquisition": &"temple", "bonuses": {"lifesteal_fraction": 0.15}},
	&"relic.storm_feather": {"acquisition": &"map_collectible", "bonuses": {"ranged_range_bonus": 1.0}},
	&"relic.iron_seal": {"acquisition": &"map_collectible", "bonuses": {"building_health_multiplier": 0.12}},
	&"relic.ancient_crown": {"acquisition": &"temple", "bonuses": {"hero_aura_radius_multiplier": 0.15}},
}


func test_all_eight_relic_resources_load_and_validate() -> void:
	var files: Array[String] = _relic_files()
	assert_greater(float(files.size()), 7.0, "expected at least 8 relic .tres files")
	var seen: Dictionary = {}
	for path: String in files:
		var relic: RelicDefinition = load(path) as RelicDefinition
		assert_not_null(relic, "%s should load as RelicDefinition" % path)
		if relic == null:
			continue
		assert_true(relic is ContentResource, "%s should extend ContentResource" % path)
		assert_true(relic.validate().is_empty(), "%s validation errors: %s" % [path, str(relic.validate())])
		assert_true(relic.is_valid())
		assert_eq(relic.get_content_kind(), &"relic")
		assert_eq(relic.get_resource_id(), relic.relic_id)
		assert_false(relic.get_description().strip_edges().is_empty())
		assert_false(relic.get_display_name().strip_edges().is_empty())
		seen[relic.relic_id] = relic
	assert_eq(seen.size(), EXPECTED_RELICS.size())
	for expected_id: StringName in EXPECTED_RELICS.keys():
		assert_true(seen.has(expected_id), "missing relic %s" % expected_id)
		if not seen.has(expected_id):
			continue
		var relic: RelicDefinition = seen[expected_id] as RelicDefinition
		var expected: Dictionary = EXPECTED_RELICS[expected_id] as Dictionary
		assert_eq(relic.acquisition, expected["acquisition"], "%s acquisition" % expected_id)
		var expected_bonuses: Dictionary = expected["bonuses"] as Dictionary
		for key: String in expected_bonuses.keys():
			assert_almost_eq(relic.get_bonus(key), float(expected_bonuses[key]), 0.0001, "%s %s" % [expected_id, key])


func test_acquisition_helpers_and_combine_bonuses() -> void:
	var sunstone: RelicDefinition = load("res://data/relics/sunstone.tres") as RelicDefinition
	var crown: RelicDefinition = load("res://data/relics/ancient_crown.tres") as RelicDefinition
	var crystal: RelicDefinition = load("res://data/relics/mana_crystal.tres") as RelicDefinition
	assert_true(sunstone.is_map_collectible())
	assert_false(sunstone.is_temple_relic())
	assert_true(crown.is_temple_relic())
	var combined: Dictionary = RelicDefinition.combine_bonuses([sunstone, crown, crystal, null])
	assert_almost_eq(float(combined["gold_income_multiplier"]), 0.10)
	assert_almost_eq(float(combined["hero_aura_radius_multiplier"]), 0.15)
	assert_almost_eq(float(combined["mana_per_second"]), 1.0)
	# Stacking the same relic definition twice adds its deltas again.
	var stacked: Dictionary = sunstone.apply_to_bonuses(sunstone.apply_to_bonuses({"gold_income_multiplier": 0.05}))
	assert_almost_eq(float(stacked["gold_income_multiplier"]), 0.25)
	assert_almost_eq(float(sunstone.get_bonus("gold_income_multiplier")), 0.10)
	assert_almost_eq(float(sunstone.get_bonus("armor_multiplier", 9.0)), 9.0)


func test_validation_rejects_bad_relic_fields() -> void:
	var base: RelicDefinition = _relic()
	assert_true(base.is_valid())
	var bad_id: RelicDefinition = _relic()
	bad_id.relic_id = &""
	_assert_error(bad_id, "relic_id")
	var bad_name: RelicDefinition = _relic()
	bad_name.display_name = "  "
	_assert_error(bad_name, "display_name")
	var bad_acquisition: RelicDefinition = _relic()
	bad_acquisition.acquisition = &"shop"
	_assert_error(bad_acquisition, "acquisition")
	var empty_bonuses: RelicDefinition = _relic()
	empty_bonuses.bonuses = {}
	_assert_error(empty_bonuses, "bonuses must not be empty")
	var unknown_key: RelicDefinition = _relic()
	unknown_key.bonuses = {"luck_multiplier": 0.2}
	_assert_error(unknown_key, "unknown key")
	var negative: RelicDefinition = _relic()
	negative.bonuses = {"gold_income_multiplier": -0.1}
	_assert_error(negative, "greater than zero")
	var zero: RelicDefinition = _relic()
	zero.bonuses = {"move_speed_multiplier": 0.0}
	_assert_error(zero, "greater than zero")
	var huge: RelicDefinition = _relic()
	huge.bonuses = {"armor_multiplier": 99.0}
	_assert_error(huge, "exceeds the maximum")
	var wrong_type: RelicDefinition = _relic()
	wrong_type.bonuses = {"mana_per_second": "one"}
	_assert_error(wrong_type, "must be a number")
	var bad_icon: RelicDefinition = _relic()
	bad_icon.icon_path = "res://assets/ui/relics/does_not_exist.png"
	_assert_error(bad_icon, "icon_path")
	var disabled: RelicDefinition = _relic()
	disabled.enabled = false
	assert_true(disabled.is_valid(), "enabled is a content flag, not a validation error")


func test_inventory_collect_auto_equips_and_respects_slots() -> void:
	var inventory := RelicInventory.new()
	assert_eq(inventory.get_slot_count(), RelicInventory.DEFAULT_SLOT_COUNT)
	var sunstone: RelicDefinition = _relic(&"relic.sunstone", "map_collectible", {"gold_income_multiplier": 0.10})
	var totem: RelicDefinition = _relic(&"relic.wolf_totem", "map_collectible", {"move_speed_multiplier": 0.08})
	var crown: RelicDefinition = _relic(&"relic.ancient_crown", "temple", {"hero_aura_radius_multiplier": 0.15})
	var crystal: RelicDefinition = _relic(&"relic.mana_crystal", "temple", {"mana_per_second": 1.0})

	var first: Dictionary = inventory.collect(sunstone)
	assert_true(bool(first["ok"]))
	assert_true(bool(first["collected"]))
	assert_true(bool(first["equipped"]))
	assert_eq(int(first["slot_index"]), 0)
	assert_true(inventory.collect(totem)["equipped"])
	assert_true(inventory.collect(crown)["equipped"])
	assert_eq(inventory.get_free_slot_count(), 0)

	var fourth: Dictionary = inventory.collect(crystal)
	assert_true(bool(fourth["ok"]), "collection continues when slots are full")
	assert_true(bool(fourth["collected"]))
	assert_false(bool(fourth["equipped"]))
	assert_eq(inventory.get_owned_ids().size(), 4)
	assert_eq(inventory.get_equipped_ids(), [&"relic.sunstone", &"relic.wolf_totem", &"relic.ancient_crown"] as Array[StringName])
	var duplicate: Dictionary = inventory.collect(sunstone)
	assert_false(bool(duplicate["ok"]))
	assert_eq(duplicate["reason"], RelicInventory.REASON_ALREADY_OWNED)
	assert_eq(inventory.get_owned_ids().size(), 4, "duplicates are never added")

	var equip: Dictionary = inventory.equip(crystal)
	assert_false(bool(equip["ok"]))
	assert_eq(equip["reason"], RelicInventory.REASON_NO_FREE_SLOT)
	assert_eq(inventory.get_owned_ids().size(), 4, "duplicates are never added")


func test_inventory_equip_unequip_swap_and_bonuses() -> void:
	var inventory := RelicInventory.new(2)
	var sunstone: RelicDefinition = _relic(&"relic.sunstone", "map_collectible", {"gold_income_multiplier": 0.10})
	var totem: RelicDefinition = _relic(&"relic.wolf_totem", "map_collectible", {"move_speed_multiplier": 0.08})
	var crown: RelicDefinition = _relic(&"relic.ancient_crown", "temple", {"hero_aura_radius_multiplier": 0.15})
	inventory.collect(sunstone)
	inventory.collect(totem)
	var unequipped: Dictionary = inventory.unequip(&"relic.totem_missing")
	assert_false(bool(unequipped["ok"]))
	assert_eq(unequipped["reason"], RelicInventory.REASON_NOT_EQUIPPED)
	var ok_unequip: Dictionary = inventory.unequip(&"relic.wolf_totem")
	assert_true(bool(ok_unequip["ok"]))
	assert_false(inventory.is_equipped(&"relic.wolf_totem"))
	assert_true(inventory.is_owned(&"relic.wolf_totem"))

	var not_owned: Dictionary = inventory.equip(crown)
	assert_false(bool(not_owned["ok"]))
	assert_eq(not_owned["reason"], RelicInventory.REASON_NOT_OWNED)
	inventory.collect(crown)
	assert_false(bool(inventory.equip(totem)["ok"]), "two relics in two slots leave no room")
	var swapped: Dictionary = inventory.replace_slot(1, totem)
	assert_true(bool(swapped["ok"]))
	assert_eq(swapped["reason"], RelicInventory.REASON_OK)
	assert_eq(inventory.get_equipped_ids(), [&"relic.sunstone", &"relic.wolf_totem"] as Array[StringName])
	assert_false(inventory.is_equipped(&"relic.ancient_crown"))
	assert_true(inventory.is_owned(&"relic.ancient_crown"))
	var bad_slot: Dictionary = inventory.replace_slot(9, crown)
	assert_false(bool(bad_slot["ok"]))
	assert_eq(bad_slot["reason"], RelicInventory.REASON_INVALID_SLOT)

	var bonuses: Dictionary = inventory.get_global_bonuses()
	assert_almost_eq(float(bonuses["gold_income_multiplier"]), 0.10)
	assert_almost_eq(float(bonuses["move_speed_multiplier"]), 0.08)
	assert_almost_eq(float(inventory.get_effective_multiplier("move_speed_multiplier")), 1.08)
	assert_almost_eq(float(inventory.get_effective_bonus("ranged_range_bonus", 6.0)), 6.0)
	assert_false(bonuses.has("hero_aura_radius_multiplier"), "unequipped relic contributes nothing")
	inventory.unequip(&"relic.sunstone")
	assert_almost_eq(float(inventory.get_bonus("gold_income_multiplier")), 0.0)

	inventory.set_slot_count(1)
	assert_eq(inventory.get_slot_count(), 1)
	assert_eq(inventory.get_equipped_ids().size(), 1)
	inventory.set_slot_count(0)
	assert_eq(inventory.get_slot_count(), 0, "zero-slot heroes cannot equip relics")
	assert_eq(inventory.get_equipped_ids().size(), 0)
	assert_true(inventory.is_owned(&"relic.wolf_totem"), "unequipped relics stay owned")


func test_inventory_configure_slots_and_reject_invalid_relics() -> void:
	var inventory := RelicInventory.new()
	var definition: HeroDefinition = load("res://data/heroes/knight.tres") as HeroDefinition
	inventory.configure(definition)
	var slots: Variant = definition.get("relic_slots")
	var expected: int = int(slots) if (slots is int or slots is float) else 3
	assert_eq(inventory.get_slot_count(), clampi(expected, 0, 8))
	inventory.set_slot_count(50)
	assert_eq(inventory.get_slot_count(), RelicInventory.MAX_SLOT_COUNT)
	inventory.set_slot_count(-3)
	assert_eq(inventory.get_slot_count(), RelicInventory.MIN_SLOT_COUNT)
	assert_eq(inventory.get_slot_count(), 0)

	var invalid: Dictionary = inventory.collect(null)
	assert_false(bool(invalid["ok"]))
	assert_eq(invalid["reason"], RelicInventory.REASON_INVALID_RELIC)
	var broken: RelicDefinition = _relic()
	broken.relic_id = &""
	assert_eq(inventory.collect(broken)["reason"], RelicInventory.REASON_INVALID_RELIC)
	var disabled: RelicDefinition = _relic()
	disabled.enabled = false
	assert_eq(inventory.collect(disabled)["reason"], RelicInventory.REASON_DISABLED)
	assert_eq(inventory.get_owned_ids().size(), 0)


func _relic_files() -> Array[String]:
	var files: Array[String] = []
	var dir: DirAccess = DirAccess.open(RELIC_DIRECTORY)
	if dir == null:
		return files
	dir.list_dir_begin()
	var entry_name: String = dir.get_next()
	while entry_name != "":
		if not dir.current_is_dir() and entry_name.ends_with(".tres"):
			files.append("%s/%s" % [RELIC_DIRECTORY, entry_name])
		entry_name = dir.get_next()
	dir.list_dir_end()
	files.sort()
	return files


func _relic(
	relic_id: StringName = &"relic.test",
	acquisition: StringName = RelicDefinition.ACQUISITION_MAP_COLLECTIBLE,
	bonuses: Dictionary = {"gold_income_multiplier": 0.10}
) -> RelicDefinition:
	var relic := RelicDefinition.new()
	relic.relic_id = relic_id
	relic.display_name = "Test Relic"
	relic.description = "Test relic description."
	relic.acquisition = acquisition
	relic.bonuses = bonuses
	return relic


func _assert_error(relic: RelicDefinition, fragment: String) -> void:
	var errors: PackedStringArray = relic.validate()
	var found: bool = false
	for error: String in errors:
		if error.contains(fragment):
			found = true
	assert_true(found, "expected validation error containing '%s', got %s" % [fragment, str(errors)])
	assert_false(relic.is_valid())
