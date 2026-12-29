extends "res://tests/framework/test_case.gd"
## Domain tests for castle auto-fire and tower defense rules: attack parameters,
## garrison auras, vision ranges, and linked tower mechanics.


func test_castle_attack_profile_exists() -> void:
	var profile: Dictionary = CastleAutoFireRules.get_attack_profile(&"building.castle")
	assert_false(profile.is_empty(), "Castle should have attack profile")


func test_castle_attack_damage() -> void:
	var damage: float = CastleAutoFireRules.get_attack_damage(&"building.castle")
	assert_almost_eq(damage, 32.0, 0.001, "Castle deals 32 damage")


func test_castle_attack_range() -> void:
	var range: float = CastleAutoFireRules.get_attack_range(&"building.castle")
	assert_almost_eq(range, 11.5, 0.001, "Castle has 11.5 meter range")


func test_castle_attack_interval() -> void:
	var interval: float = CastleAutoFireRules.get_attack_interval(&"building.castle")
	assert_almost_eq(interval, 1.0, 0.001, "Castle attacks once per second")


func test_grand_castle_attack_damage() -> void:
	var damage: float = CastleAutoFireRules.get_attack_damage(&"building.grand_castle")
	assert_almost_eq(damage, 46.0, 0.001, "Grand Castle deals 46 damage")


func test_grand_castle_attack_range() -> void:
	var range: float = CastleAutoFireRules.get_attack_range(&"building.grand_castle")
	assert_almost_eq(range, 13.0, 0.001, "Grand Castle has 13 meter range")


func test_grand_castle_attack_interval() -> void:
	var interval: float = CastleAutoFireRules.get_attack_interval(&"building.grand_castle")
	assert_almost_eq(interval, 0.85, 0.001, "Grand Castle attacks every 0.85 seconds")


func test_watchtower_attack_profile() -> void:
	var damage: float = CastleAutoFireRules.get_attack_damage(&"building.watchtower")
	var range: float = CastleAutoFireRules.get_attack_range(&"building.watchtower")
	assert_almost_eq(damage, 24.0, 0.001, "Watchtower deals 24 damage")
	assert_almost_eq(range, 10.0, 0.001, "Watchtower has 10 meter range")


func test_has_auto_attack_castle() -> void:
	assert_true(CastleAutoFireRules.has_auto_attack(&"building.castle"), "Castle has auto-attack")


func test_has_auto_attack_watchtower() -> void:
	assert_true(CastleAutoFireRules.has_auto_attack(&"building.watchtower"), "Watchtower has auto-attack")


func test_has_auto_attack_no_attack_building() -> void:
	var profile: Dictionary = {}
	profile["attack_damage"] = 0.0
	profile["attack_range"] = 10.0
	# Buildings with no damage cannot auto-attack
	var damage: float = CastleAutoFireRules.get_attack_damage(&"building.nonexistent")
	assert_almost_eq(damage, 0.0, 0.001, "Nonexistent building has no attack")


func test_town_center_garrison_radius() -> void:
	var radius: float = CastleAutoFireRules.get_garrison_aura_radius(&"building.town_center")
	assert_almost_eq(radius, 12.0, 0.001, "Town Center has 12 meter garrison radius")


func test_town_center_garrison_capacity() -> void:
	var capacity: int = CastleAutoFireRules.get_garrison_capacity(&"building.town_center")
	assert_eq(capacity, 10, "Town Center shelters 10 workers")


func test_watchtower_garrison_radius() -> void:
	var radius: float = CastleAutoFireRules.get_garrison_aura_radius(&"building.watchtower")
	assert_almost_eq(radius, 7.0, 0.001, "Watchtower has 7 meter garrison radius")


func test_watchtower_garrison_capacity() -> void:
	var capacity: int = CastleAutoFireRules.get_garrison_capacity(&"building.watchtower")
	assert_eq(capacity, 4, "Watchtower shelters 4 workers")


func test_guard_tower_garrison_profile() -> void:
	var radius: float = CastleAutoFireRules.get_garrison_aura_radius(&"building.guard_tower")
	var capacity: int = CastleAutoFireRules.get_garrison_capacity(&"building.guard_tower")
	assert_almost_eq(radius, 8.0, 0.001, "Guard tower has 8 meter radius")
	assert_eq(capacity, 6, "Guard tower shelters 6 workers")


func test_has_garrison_aura_town_center() -> void:
	assert_true(CastleAutoFireRules.has_garrison_aura(&"building.town_center"), "Town Center has garrison aura")


func test_has_garrison_aura_watchtower() -> void:
	assert_true(CastleAutoFireRules.has_garrison_aura(&"building.watchtower"), "Watchtower has garrison aura")


func test_has_garrison_aura_no_aura_building() -> void:
	var radius: float = CastleAutoFireRules.get_garrison_aura_radius(&"building.nonexistent")
	var capacity: int = CastleAutoFireRules.get_garrison_capacity(&"building.nonexistent")
	assert_almost_eq(radius, 0.0, 0.001, "Nonexistent building has no radius")
	assert_eq(capacity, 0, "Nonexistent building has no capacity")


func test_castle_vision_range() -> void:
	var vision: float = CastleAutoFireRules.get_vision_range(&"building.castle")
	assert_almost_eq(vision, 18.0, 0.001, "Castle has 18 meter vision")


func test_grand_castle_vision_range() -> void:
	var vision: float = CastleAutoFireRules.get_vision_range(&"building.grand_castle")
	assert_almost_eq(vision, 20.0, 0.001, "Grand Castle has 20 meter vision")


func test_watchtower_vision_range() -> void:
	var vision: float = CastleAutoFireRules.get_vision_range(&"building.watchtower")
	assert_almost_eq(vision, 15.0, 0.001, "Watchtower has 15 meter vision")


func test_can_link_auras_two_towers() -> void:
	assert_true(
		CastleAutoFireRules.can_link_auras(&"building.watchtower", &"building.guard_tower"),
		"Two towers can link auras"
	)


func test_can_link_auras_tower_and_town_center() -> void:
	assert_true(
		CastleAutoFireRules.can_link_auras(&"building.watchtower", &"building.town_center"),
		"Tower and Town Center can link auras"
	)


func test_can_link_auras_nonexistent() -> void:
	assert_false(
		CastleAutoFireRules.can_link_auras(&"building.nonexistent", &"building.watchtower"),
		"Nonexistent building cannot link auras"
	)


func test_get_linked_garrison_capacity() -> void:
	var total: int = CastleAutoFireRules.get_linked_garrison_capacity(&"building.watchtower", &"building.guard_tower")
	assert_eq(total, 10, "Linked towers should sum capacity (4 + 6)")


func test_get_linked_garrison_capacity_nonexistent() -> void:
	var total: int = CastleAutoFireRules.get_linked_garrison_capacity(&"building.nonexistent", &"building.watchtower")
	assert_eq(total, 0, "Nonexistent building cannot link")


func test_should_auto_attack_in_range() -> void:
	assert_true(
		CastleAutoFireRules.should_auto_attack(&"building.castle", true),
		"Castle should attack when enemy in range"
	)


func test_should_auto_attack_no_enemy() -> void:
	assert_false(
		CastleAutoFireRules.should_auto_attack(&"building.castle", false),
		"Castle should not attack without enemies"
	)


func test_get_role_description_castle() -> void:
	var description: String = CastleAutoFireRules.get_role_description(&"building.castle")
	assert_false(description.is_empty(), "Castle should have role description")
	assert_true(description.to_lower().contains("castle"), "Description should mention castle")


func test_get_attack_buildings_array() -> void:
	var buildings: Array[StringName] = CastleAutoFireRules.get_attack_buildings()
	assert_true(&"building.castle" in buildings, "Castle should be in attack buildings")
	assert_true(&"building.watchtower" in buildings, "Watchtower should be in attack buildings")


func test_get_garrison_buildings_array() -> void:
	var buildings: Array[StringName] = CastleAutoFireRules.get_garrison_buildings()
	assert_true(&"building.town_center" in buildings, "Town Center should be in garrison buildings")
	assert_true(&"building.watchtower" in buildings, "Watchtower should be in garrison buildings")


func test_grand_bastion_profiles() -> void:
	var damage: float = CastleAutoFireRules.get_attack_damage(&"building.grand_bastion")
	var radius: float = CastleAutoFireRules.get_garrison_aura_radius(&"building.grand_bastion")
	var capacity: int = CastleAutoFireRules.get_garrison_capacity(&"building.grand_bastion")
	
	assert_almost_eq(damage, 38.0, 0.001, "Grand Bastion deals 38 damage")
	assert_almost_eq(radius, 9.0, 0.001, "Grand Bastion has 9 meter radius")
	assert_eq(capacity, 8, "Grand Bastion shelters 8 workers")
