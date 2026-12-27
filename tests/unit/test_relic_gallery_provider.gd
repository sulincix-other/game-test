extends "res://tests/framework/test_case.gd"
## RelicGalleryProvider: optional relic directory scan via duck-typed loading.
## Passes trivially (empty gallery) when `res://data/relics` does not exist yet.


func after_each() -> void:
	EventBus.reset()


func test_gallery_reflects_directory_presence() -> void:
	var provider := RelicGalleryProvider.new()
	assert_eq(provider.is_available(), DirAccess.open("res://data/relics") != null)
	var relics: Array[Dictionary] = provider.get_relics()
	if not provider.is_available():
		assert_eq(provider.get_count(), 0)
		assert_true(relics.is_empty())
		assert_true(provider.get_relic(&"relic.sunstone").is_empty())
		assert_false(provider.has_relic(&"relic.sunstone"))
		return
	assert_true(provider.get_count() > 0, "relic directory exists and exposes at least one loadable relic")
	assert_eq(relics.size(), provider.get_count())
	var previous_id: String = ""
	var seen: Dictionary = {}
	for raw_entry: Variant in relics:
		var entry: Dictionary = raw_entry as Dictionary
		var relic_id: StringName = entry.get("id", &"") as StringName
		assert_true(relic_id != &"", "relic has a stable id")
		assert_false(seen.has(relic_id), "relic ids are unique")
		seen[relic_id] = true
		assert_true(String(relic_id) > previous_id, "gallery is sorted by id")
		previous_id = String(relic_id)
		assert_greater(float(String(entry.get("display_name", "")).length()), 0.0)
		assert_true(entry.has("description") and entry.has("icon_path") and entry.has("tags") and entry.has("stat_modifiers"))
		assert_true(entry.has("source_path") and entry.has("owned") and entry.has("definition"))
		assert_false(bool(entry["owned"]), "no owned ids means nothing is owned")
		assert_eq(entry["id"], provider.get_relic(relic_id).get("id", &""), "get_relic matches the gallery entry")


func test_owned_filtering_and_refresh_are_consistent() -> void:
	var provider := RelicGalleryProvider.new()
	provider.refresh()
	provider.refresh()
	var relics: Array[Dictionary] = provider.get_relics()
	if relics.is_empty():
		assert_true(provider.get_relics([&"relic.anything"] as Array[StringName]).is_empty())
		return
	var first_id: StringName = relics[0]["id"] as StringName
	var owned_ids: Array[StringName] = [first_id]
	var marked: Array[Dictionary] = provider.get_relics(owned_ids)
	assert_true(bool(marked[0]["owned"]), "owned id is flagged on its gallery entry")
	var owned_count: int = 0
	for raw_entry: Variant in marked:
		if bool((raw_entry as Dictionary).get("owned", false)):
			owned_count += 1
	assert_eq(owned_count, 1)
	assert_true(provider.has_relic(first_id))
	assert_true(bool(provider.get_relic(first_id, owned_ids).get("owned", false)))
	assert_false(bool(provider.get_relic(first_id).get("owned", true)))
	assert_true(provider.get_relic(&"relic.does_not_exist", owned_ids).is_empty())
	assert_false(provider.has_relic(&"relic.does_not_exist"))
	var copy: Dictionary = provider.get_relic(first_id)
	(copy["stat_modifiers"] as Dictionary)["tampered"] = 1.0
	assert_false((provider.get_relic(first_id)["stat_modifiers"] as Dictionary).has("tampered"), "entries are returned as copies")


func test_missing_directory_yields_empty_gallery() -> void:
	var provider := RelicGalleryProvider.new("res://data/definitely_missing_relics_dir")
	assert_false(provider.is_available())
	assert_eq(provider.get_count(), 0)
	assert_true(provider.get_relics().is_empty())
	assert_true(provider.get_relic(&"relic.any").is_empty())
	assert_false(provider.has_relic(&"relic.any"))
