extends "res://tests/framework/test_case.gd"
## CounterHintProvider: registry-based counter hints, duck-typed profile
## subjects, optional CounterRules/DamageMatrix adapters and tag/role
## fallback, ranked counter units and counter_hint publication.

const VALID_SOURCES: Array[StringName] = [&"counter_rules", &"damage_matrix", &"tag_role_fallback", &"none"]


class StubEntity extends RefCounted:
	var definition: Variant = null

	func get_definition() -> Variant:
		return definition


var _hints: Array[Dictionary] = []


func after_each() -> void:
	EventBus.reset()
	_hints.clear()
	CounterHintProvider.clear_caches()


func _on_hint(payload: Dictionary) -> void:
	_hints.append(payload)


func test_optional_adapter_detection_matches_files() -> void:
	var provider := CounterHintProvider.new()
	assert_eq(provider.has_counter_rules(), ResourceLoader.exists("res://scripts/domain/combat/counter_rules.gd"))
	assert_eq(provider.has_damage_matrix(), ResourceLoader.exists("res://scripts/domain/combat/damage_matrix.gd"))


func test_registry_matchups_produce_hints() -> void:
	var provider := CounterHintProvider.new()
	var spear_vs_cavalry: Dictionary = provider.get_hint(&"unit.spearman", &"unit.cavalry")
	assert_true(bool(spear_vs_cavalry.get("ok", false)), "spearman vs cavalry resolves")
	assert_eq(spear_vs_cavalry.get("attacker_id", &""), &"unit.spearman")
	assert_eq(spear_vs_cavalry.get("target_id", &""), &"unit.cavalry")
	assert_greater(float(spear_vs_cavalry.get("multiplier", 1.0)), 1.0, "spearman counters cavalry")
	assert_true(VALID_SOURCES.has(spear_vs_cavalry.get("source", &"") as StringName))
	var text: String = String(spear_vs_cavalry.get("text", ""))
	assert_true(text.to_lower().contains("counter") or text.to_lower().contains("bonus"), "hint text explains the counter: %s" % text)
	var archer_vs_infantry: Dictionary = provider.get_hint(&"unit.archer", &"unit.spearman")
	assert_greater(float(archer_vs_infantry.get("multiplier", 1.0)), 1.0, "ranged pressures infantry")
	var siege_vs_tower: Dictionary = provider.get_hint(&"unit.catapult", &"building.watchtower")
	assert_greater(float(siege_vs_tower.get("multiplier", 1.0)), 1.0, "siege pressures fortified buildings")
	assert_eq(siege_vs_tower.get("target_role", &""), &"")
	var neutral: Dictionary = provider.get_hint(&"unit.worker", &"unit.worker")
	assert_true(bool(neutral.get("ok", false)))
	assert_almost_eq(float(neutral.get("multiplier", 0.0)), 1.0, 0.001, "worker vs worker is neutral")
	assert_eq(neutral.get("source", &""), &"none")
	assert_almost_eq(provider.get_multiplier(&"unit.worker", &"unit.worker"), 1.0, 0.001)


func test_dict_profiles_use_tag_and_role_fallback() -> void:
	var provider := CounterHintProvider.new()
	var anti_cavalry: Dictionary = {
		"id": &"unit.custom_guard", "display_name": "Custom Guard", "role": &"infantry", "tags": [&"anti_cavalry"],
	}
	var raider: Dictionary = {"id": &"unit.raider", "display_name": "Raider", "role": &"cavalry", "tags": [&"cavalry"]}
	var tag_hint: Dictionary = provider.get_hint(anti_cavalry, raider)
	assert_true(bool(tag_hint.get("ok", false)))
	assert_almost_eq(float(tag_hint.get("multiplier", 0.0)), 1.4, 0.001, "anti_<role> tag counter multiplier")
	assert_eq(tag_hint.get("attacker_name", ""), "Custom Guard")
	assert_true(String(tag_hint.get("text", "")).contains("counters"))
	var tagged_attacker: Dictionary = {
		"id": &"unit.beast_slayer", "display_name": "Beast Slayer", "role": &"infantry",
		"bonus_damage_by_tag": {&"beast": 1.6},
	}
	var beast: Dictionary = {"id": &"unit.dire_wolf", "display_name": "Dire Wolf", "role": &"infantry", "tags": [&"beast"]}
	var bonus_hint: Dictionary = provider.get_hint(tagged_attacker, beast)
	assert_almost_eq(float(bonus_hint.get("multiplier", 0.0)), 1.6, 0.001, "bonus_damage_by_tag is honored")
	assert_true(VALID_SOURCES.has(bonus_hint.get("source", &"") as StringName))
	var cavalry: Dictionary = {"id": &"unit.raider_horse", "display_name": "Raider Horse", "role": &"cavalry"}
	var bowman: Dictionary = {"id": &"unit.bowman", "display_name": "Bowman", "role": &"ranged"}
	var cavalry_hint: Dictionary = provider.get_hint(cavalry, bowman)
	assert_almost_eq(float(cavalry_hint.get("multiplier", 0.0)), 1.35, 0.001, "cavalry counters ranged")
	var siege: Dictionary = {"id": &"unit.trebuchet_x", "display_name": "Trebuchet", "role": &"siege"}
	var fort: Dictionary = {"id": &"building.bastion_x", "display_name": "Bastion", "kind": &"building", "armor_type": &"fortified"}
	var siege_hint: Dictionary = provider.get_hint(siege, fort)
	assert_almost_eq(float(siege_hint.get("multiplier", 0.0)), 1.5, 0.001, "siege counters fortified")
	var infantry: Dictionary = {"id": &"unit.halberd_x", "display_name": "Halberdier", "role": &"infantry"}
	var anti_siege: Dictionary = {"id": &"unit.halberd_x", "display_name": "Halberdier", "role": &"infantry"}
	var siege_hint_inf: Dictionary = provider.get_hint(anti_siege, siege)
	assert_almost_eq(float(siege_hint_inf.get("multiplier", 0.0)), 1.3, 0.001, "infantry counters siege")
	assert_true(bool(provider.get_hint(infantry, fort).get("ok", false)))


func test_damage_matrix_adapter_is_used_when_available() -> void:
	var provider := CounterHintProvider.new()
	if not provider.has_damage_matrix():
		return
	var matrix_script: Script = load("res://scripts/domain/combat/damage_matrix.gd") as Script
	if matrix_script == null:
		return
	var attacker: Dictionary = {"id": &"unit.pierce_x", "display_name": "Piercer", "role": &"infantry", "damage_type": &"pierce"}
	var target: Dictionary = {"id": &"unit.heavy_x", "display_name": "Heavy", "role": &"infantry", "armor_type": &"heavy", "tags": []}
	var expected_matrix: float = float(matrix_script.call("get_multiplier", &"pierce", &"heavy"))
	var hint: Dictionary = provider.get_hint(attacker, target)
	if expected_matrix > 1.0001:
		assert_greater(float(hint.get("multiplier", 0.0)), 1.0, "damage matrix advantage surfaces as a hint")
		assert_true(VALID_SOURCES.has(hint.get("source", &"") as StringName))


func test_invalid_subjects_fail_softly() -> void:
	var provider := CounterHintProvider.new()
	var missing: Dictionary = provider.get_hint(null, null)
	assert_false(bool(missing.get("ok", true)))
	assert_almost_eq(float(missing.get("multiplier", 0.0)), 1.0, 0.001)
	assert_eq(missing.get("source", &""), &"none")
	assert_false(bool(provider.get_hint(&"unit.does_not_exist", &"unit.archer").get("ok", true)))
	assert_false(bool(provider.get_hint({}, &"unit.archer").get("ok", true)))
	assert_almost_eq(provider.get_multiplier(&"unit.does_not_exist", &"unit.archer"), 1.0, 0.001)
	assert_eq(provider.get_counter_units(null).size(), 0)
	assert_eq(provider.get_counter_units(&"unit.does_not_exist").size(), 0)


func test_subject_forms_resolve_equivalently() -> void:
	var provider := CounterHintProvider.new()
	var spear_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.spearman")
	var cavalry_def: UnitDefinition = SkirmishContentRegistry.get_unit_definition(&"unit.cavalry")
	if spear_def == null or cavalry_def == null:
		return
	var by_id: Dictionary = provider.get_hint(&"unit.spearman", &"unit.cavalry")
	var by_string: Dictionary = provider.get_hint("unit.spearman", "unit.cavalry")
	var by_definition: Dictionary = provider.get_hint(spear_def, cavalry_def)
	var spear_entity := StubEntity.new()
	spear_entity.definition = spear_def
	var cavalry_entity := StubEntity.new()
	cavalry_entity.definition = cavalry_def
	var by_entity: Dictionary = provider.get_hint(spear_entity, cavalry_entity)
	for hint: Dictionary in [by_string, by_definition, by_entity]:
		assert_true(bool(hint.get("ok", false)))
		assert_eq(hint.get("attacker_id", &""), by_id.get("attacker_id", &""))
		assert_eq(hint.get("target_id", &""), by_id.get("target_id", &""))
		assert_almost_eq(float(hint.get("multiplier", 0.0)), float(by_id.get("multiplier", -1.0)), 0.001)


func test_ranked_counter_units_and_available_filter() -> void:
	var provider := CounterHintProvider.new()
	var ranked: Array[Dictionary] = provider.get_counter_units(&"unit.cavalry")
	assert_greater(float(ranked.size()), 0.0, "cavalry has at least one counter unit in the registry")
	var previous: float = INF
	for entry: Dictionary in ranked:
		var multiplier: float = float(entry.get("multiplier", 0.0))
		assert_greater(multiplier, 1.0, "only positive counters are listed")
		assert_true(multiplier <= previous + 0.0001, "results are sorted by multiplier descending")
		previous = multiplier
		assert_true(entry.has("unit_id") and entry.has("display_name") and entry.has("text"))
		assert_greater(float(String(entry.get("text", "")).length()), 0.0)
	var available: Array[StringName] = [&"unit.spearman", &"unit.militia"]
	var candidates: Array[Dictionary] = provider.get_counter_units(&"unit.cavalry", available)
	var filtered: Array[StringName] = []
	for entry: Dictionary in candidates:
		filtered.append(entry["unit_id"] as StringName)
	assert_true(filtered.has(&"unit.spearman"))
	assert_false(filtered.has(&"unit.militia"), "non-countering unit is filtered out")
	var none: Array[Dictionary] = provider.get_counter_units(&"unit.cavalry", [&"unit.militia", &"unit.missing_unit"] as Array[StringName])
	assert_eq(none.size(), 0)


func test_publish_hint_emits_counter_hint_payload() -> void:
	var provider := CounterHintProvider.new()
	EventBus.subscribe(&"counter_hint", Callable(self, "_on_hint"))
	var delivered: int = provider.publish_hint(&"unit.spearman", &"unit.cavalry")
	assert_eq(delivered, 1)
	assert_eq(_hints.size(), 1)
	var payload: Dictionary = _hints[0]
	assert_eq(payload.get("attacker_id", &""), &"unit.spearman")
	assert_eq(payload.get("target_id", &""), &"unit.cavalry")
	assert_greater(float(payload.get("multiplier", 1.0)), 1.0)
	assert_greater(float(String(payload.get("text", "")).length()), 0.0)
	assert_eq(provider.publish_hint(null, null), 0)
	assert_eq(_hints.size(), 1)


func test_clear_caches_is_safe() -> void:
	CounterHintProvider.clear_caches()
	var provider := CounterHintProvider.new()
	assert_true(bool(provider.get_hint(&"unit.spearman", &"unit.cavalry").get("ok", false)))
	CounterHintProvider.clear_caches()
	assert_true(bool(provider.get_hint(&"unit.spearman", &"unit.cavalry").get("ok", false)))
