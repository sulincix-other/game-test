class_name MapDefinitionLoader
extends RefCounted

static func load_generator_config() -> Dictionary:
	var path = "res://data/maps/map_generator_config.json"
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Failed to load map generator config: %s" % path)
		return {}
	var json = JSON.new()
	var error = json.parse(file.get_as_text())
	if error != OK:
		push_error("JSON parse error in %s: %s" % [path, json.get_error_message()])
		return {}
	return json.data as Dictionary


static func get_archetype_rules(archetype_id: StringName) -> Dictionary:
	var config = load_generator_config()
	if config.is_empty():
		return {}
	var archetypes = config.get("archetype_generation", {})
	var rules = archetypes.get(archetype_id, {}).get("rules", {})
	return rules


static func get_water_strategy() -> Dictionary:
	var config = load_generator_config()
	return config.get("water_strategy", {})


static func get_forest_strategy() -> Dictionary:
	var config = load_generator_config()
	return config.get("forest_strategy", {})


static func get_resource_placement() -> Dictionary:
	var config = load_generator_config()
	return config.get("strategic_resource_placement", {})


static func get_archetype_definition(archetype_id: StringName) -> Dictionary:
	var config = load_generator_config()
	if config.is_empty():
		return {}
	var archetypes = config.get("archetype_generation", {})
	return archetypes.get(archetype_id, {})


static func validate_config() -> PackedStringArray:
	var errors = PackedStringArray()
	var config = load_generator_config()
	
	if config.is_empty():
		errors.append("Generator config is empty")
		return errors
	
	var archetypes = config.get("archetype_generation", {})
	if archetypes.is_empty():
		errors.append("No archetypes defined in config")
		return errors
	
	for arch_id: String in archetypes.keys():
		var arch = archetypes[arch_id]
		if not arch.has("rules"):
			errors.append("Archetype '%s' missing 'rules' section" % arch_id)
			continue
		
		var rules = arch["rules"]
		
		if not rules.has("water"):
			errors.append("Archetype '%s' missing water rules" % arch_id)
		
		if not rules.has("forests"):
			errors.append("Archetype '%s' missing forest rules" % arch_id)
		
		if not rules.has("strategic_resources"):
			errors.append("Archetype '%s' missing strategic_resources rules" % arch_id)
		
		if not rules.has("spawns"):
			errors.append("Archetype '%s' missing spawn rules" % arch_id)
	
	return errors
