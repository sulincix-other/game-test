extends "res://tests/framework/test_case.gd"
## HeroAbilityTree tests: level gating, overrides, duck-typed AbilityDefinition
## verification and safe handling of missing ability files.

const KNIGHT_PATH: String = "res://data/heroes/knight.tres"
const VANGUARD_PATH: String = "res://data/heroes/vanguard.tres"


class _StubAbility extends Resource:
	var ability_id: StringName = &""
	var display_name: String = ""
	var description: String = ""
	var unlock_level: int = 0
	var valid: bool = true

	func get_resource_id() -> StringName:
		return ability_id

	func get_display_name() -> String:
		return display_name if not display_name.is_empty() else String(ability_id)

	func get_description() -> String:
		return description

	func get_content_kind() -> StringName:
		return &"ability"

	func is_valid() -> bool:
		return valid and ability_id != &""


func test_default_schedule_follows_ability_ids_order() -> void:
	var definition: HeroDefinition = _hero([&"ability.a", &"ability.b", &"ability.c", &"ability.d"])
	var tree := HeroAbilityTree.new()
	tree.configure(definition, {}, {})
	assert_eq(tree.get_ability_ids(), [&"ability.a", &"ability.b", &"ability.c", &"ability.d"] as Array[StringName])
	assert_eq(tree.get_unlock_level(&"ability.a"), 1)
	assert_eq(tree.get_unlock_level(&"ability.b"), 2)
	assert_eq(tree.get_unlock_level(&"ability.c"), 3)
	assert_eq(tree.get_unlock_level(&"ability.d"), 5)
	assert_eq(tree.get_unlock_level(&"ability.unknown"), 0)
	assert_false(tree.is_unlocked(&"ability.c", 2))
	assert_true(tree.is_unlocked(&"ability.c", 3))
	assert_true(tree.is_unlocked(&"ability.unknown", 99) == false, "unknown abilities never unlock")
	assert_eq(tree.get_abilities_unlocked_at(2), [&"ability.b"] as Array[StringName])


func test_library_unlock_level_and_metadata_are_respected() -> void:
	var definition: HeroDefinition = _hero([&"ability.alpha", &"ability.beta"])
	var alpha: _StubAbility = _stub(&"ability.alpha", "Alpha Strike", "Hits one foe.")
	alpha.unlock_level = 4
	var beta: _StubAbility = _stub(&"ability.beta", "Beta Ward", "Shields allies.")
	var library: Dictionary = {&"ability.alpha": alpha, &"ability.beta": beta}
	var tree := HeroAbilityTree.new()
	tree.configure(definition, {}, library)
	assert_eq(tree.get_unlock_level(&"ability.alpha"), 4, "library unlock_level overrides the default schedule")
	assert_eq(tree.get_unlock_level(&"ability.beta"), 2)
	assert_true(tree.is_verified(&"ability.alpha"))
	assert_eq(String(tree.get_entries()[0]["display_name"]), "Beta Ward")
	assert_eq(String(tree.get_entries()[1]["description"]), "Hits one foe.")
	assert_eq(tree.get_ability_definition(&"ability.alpha"), alpha)
	assert_true(tree.validate_ability_ids().is_empty(), "resolved valid abilities pass validation")


func test_overrides_by_id_and_by_level() -> void:
	var definition: HeroDefinition = _hero([&"ability.a"])
	var library: Dictionary = {&"ability.a": _stub(&"ability.a"), &"ability.b": _stub(&"ability.b"), &"ability.c": _stub(&"ability.c")}
	var tree := HeroAbilityTree.new()
	tree.configure(definition, {&"ability.a": 26, 4: [&"ability.b", &"ability.c"], &"ability.b": 6}, library)
	assert_eq(tree.get_unlock_level(&"ability.a"), 10, "out-of-range override clamps to max_level")
	assert_eq(tree.get_unlock_level(&"ability.b"), 6, "later id override wins")
	assert_eq(tree.get_unlock_level(&"ability.c"), 4)
	assert_eq(tree.get_ability_ids(), [&"ability.c", &"ability.b", &"ability.a"] as Array[StringName], "entries sort by unlock level")
	assert_eq(tree.get_unlocked_abilities(3), [] as Array[StringName])
	assert_eq(tree.get_locked_abilities(3), [&"ability.c", &"ability.b", &"ability.a"] as Array[StringName])
	assert_eq(tree.get_unlocked_abilities(4), [&"ability.c"] as Array[StringName])
	assert_eq(tree.get_locked_abilities(4), [&"ability.b", &"ability.a"] as Array[StringName])
	assert_eq(tree.get_unlocked_abilities(10), [&"ability.c", &"ability.b", &"ability.a"] as Array[StringName])


func test_newly_unlocked_across_level_ranges() -> void:
	var definition: HeroDefinition = _hero([&"ability.a", &"ability.b", &"ability.c", &"ability.d", &"ability.e"])
	var tree := HeroAbilityTree.new()
	tree.configure(definition, {}, {})
	# Default schedule: a@1, b@2, c@3, d@5, e@7.
	assert_eq(tree.get_newly_unlocked(1, 3), [&"ability.b", &"ability.c"] as Array[StringName])
	assert_eq(tree.get_newly_unlocked(3, 5), [&"ability.d"] as Array[StringName])
	assert_eq(tree.get_newly_unlocked(2, 2), [] as Array[StringName])
	assert_eq(tree.get_newly_unlocked(5, 2), [] as Array[StringName], "downward ranges unlock nothing")
	assert_eq(tree.get_newly_unlocked(1, 10), [&"ability.b", &"ability.c", &"ability.d", &"ability.e"] as Array[StringName])


func test_missing_ability_definitions_never_crash() -> void:
	var definition: HeroDefinition = _hero([&"ability.missing_one", &"ability.missing_two"])
	var tree := HeroAbilityTree.new()
	tree.configure(definition, {}, {})
	assert_eq(tree.get_ability_ids().size(), 2, "entries stay listed even without definitions")
	assert_false(tree.is_verified(&"ability.missing_one"))
	assert_null(tree.get_ability_definition(&"ability.missing_one"))
	assert_eq(tree.get_missing_ability_ids(), [&"ability.missing_one", &"ability.missing_two"] as Array[StringName])
	var errors: PackedStringArray = tree.validate_ability_ids()
	assert_eq(errors.size(), 2)
	assert_true(errors[0].contains("ability.missing_one"))
	assert_eq(tree.get_unlock_level(&"ability.missing_two"), 2, "level schedule still resolves")


func test_invalid_library_entries_are_treated_as_missing() -> void:
	var broken: _StubAbility = _stub(&"ability.broken")
	broken.valid = false
	var no_id: Resource = Resource.new()
	var library: Dictionary = {&"ability.broken": broken, &"ability.no_id": no_id, &"ability.wrong_type": "not a resource"}
	var tree := HeroAbilityTree.new()
	tree.configure(_hero([&"ability.broken", &"ability.no_id", &"ability.wrong_type"]), {}, library)
	assert_eq(tree.get_missing_ability_ids().size(), 3)
	assert_eq(tree.validate_ability_ids().size(), 3)


func test_auto_scan_of_project_ability_directory() -> void:
	var library: Dictionary = HeroAbilityTree.load_ability_library()
	var files: Array[String] = []
	var dir: DirAccess = DirAccess.open(HeroAbilityTree.ABILITY_DIRECTORY)
	if dir != null:
		dir.list_dir_begin()
		var entry_name: String = dir.get_next()
		while entry_name != "":
			if not dir.current_is_dir() and entry_name.ends_with(".tres"):
				files.append(entry_name)
			entry_name = dir.get_next()
		dir.list_dir_end()
	assert_eq(library.size(), files.size(), "every loadable ability .tres is indexed")
	for key: Variant in library.keys():
		assert_true(String(key).begins_with("ability."), "indexed ability id '%s' should use the ability.* prefix" % String(key))
	var tree := HeroAbilityTree.new()
	tree.configure(load(KNIGHT_PATH) as HeroDefinition)
	assert_greater(float(tree.get_ability_ids().size()), 2.0)
	assert_true(tree.get_missing_ability_ids().is_empty(), "knight abilities resolve to project definitions: %s" % str(tree.get_missing_ability_ids()))
	assert_true(tree.validate_ability_ids().is_empty())
	assert_not_null(tree.get_ability_definition(&"ability.command_aura"))


func test_project_hero_definitions_have_valid_ability_trees() -> void:
	for path: String in [KNIGHT_PATH, VANGUARD_PATH, "res://data/heroes/crimson_knight.tres"]:
		var definition: HeroDefinition = load(path) as HeroDefinition
		assert_not_null(definition, "%s should load" % path)
		if definition == null:
			continue
		assert_true(definition.validate().is_empty(), "%s: %s" % [path, str(definition.validate())])
		assert_greater(float(definition.ability_ids.size()), 1.0, "%s declares abilities" % path)
		var tree := HeroAbilityTree.new()
		tree.configure(definition)
		assert_true(tree.get_missing_ability_ids().is_empty(), "%s missing abilities: %s" % [path, str(tree.get_missing_ability_ids())])
		assert_eq(tree.get_unlock_level(definition.ability_ids[0]), 1, "signature ability unlocks at level 1")


func _hero(ability_ids: Array[StringName]) -> HeroDefinition:
	var definition := HeroDefinition.new()
	definition.hero_id = &"hero.tree_test"
	definition.display_name = "Tree Test"
	definition.max_health = 100.0
	definition.move_speed = 5.0
	definition.arrival_distance = 0.3
	definition.ability_ids = ability_ids
	return definition


func _stub(ability_id: StringName, display_name: String = "", description: String = "") -> _StubAbility:
	var ability := _StubAbility.new()
	ability.ability_id = ability_id
	ability.display_name = display_name
	ability.description = description
	return ability
