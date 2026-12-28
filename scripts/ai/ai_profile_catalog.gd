class_name AiProfileCatalog
extends RefCounted
## Read-only catalog over the authored AI profile resources under
## `res://data/ai_profiles`. Used by pre-match setup (Game Setup / nation
## select summary), [MatchSetupState] sanitization and [SkirmishWorld] AI
## controller plumbing. Purely data access; no runtime match state is stored.

const DEFAULT_PROFILE_ID: StringName = &"ai_profile.aggressive_rusher"
## Display order in the Game Setup selector.
const ORDERED_PROFILE_IDS: Array[StringName] = [
	&"ai_profile.aggressive_rusher",
	&"ai_profile.turtle_defender",
	&"ai_profile.economic_boomer",
	&"ai_profile.naval_dominator",
	&"ai_profile.magic_arcane",
]

static var _profiles: Dictionary = {}
static var _loaded: bool = false


## Clears the cached profile dictionary (tests / hot reload).
static func reset_cache() -> void:
	_profiles.clear()
	_loaded = false


## Every valid authored profile keyed by profile_id (cached, deterministic).
static func get_profiles() -> Dictionary:
	if not _loaded:
		_loaded = true
		_profiles = AiProfileDefinition.load_profiles()
	return _profiles


## Ordered selectable ids: authored display order first, then any extra valid
## profiles sorted by id so new data files appear without code changes.
static func get_ids() -> Array[StringName]:
	var profiles: Dictionary = get_profiles()
	var result: Array[StringName] = []
	for profile_id: StringName in ORDERED_PROFILE_IDS:
		if profiles.has(profile_id) and not result.has(profile_id):
			result.append(profile_id)
	var extras: Array[StringName] = []
	for raw_id: Variant in profiles.keys():
		var id: StringName = StringName(String(raw_id))
		if not result.has(id) and not extras.has(id):
			extras.append(id)
	extras.sort_custom(func(a: StringName, b: StringName) -> bool:
		return String(a) < String(b))
	result.append_array(extras)
	if result.is_empty():
		result.append(DEFAULT_PROFILE_ID)
	return result


## True when [param profile_id] names a loaded, valid AI profile.
static func is_valid_profile_id(profile_id: StringName) -> bool:
	return String(profile_id) != "" and get_profiles().has(profile_id)


## Valid profile id for [param profile_id]; empty/unknown ids normalize to the
## default aggressive rusher profile.
static func normalize(profile_id: StringName) -> StringName:
	if is_valid_profile_id(profile_id):
		return profile_id
	return DEFAULT_PROFILE_ID


## Loaded definition for [param profile_id] (falls back to the default).
static func get_profile(profile_id: StringName) -> AiProfileDefinition:
	var profiles: Dictionary = get_profiles()
	var normalized: StringName = normalize(profile_id)
	var profile: AiProfileDefinition = profiles.get(normalized, null) as AiProfileDefinition
	if profile == null:
		profile = AiProfileDefinition.load_profile(DEFAULT_PROFILE_ID)
	return profile


## Display label for [param profile_id] (never empty).
static func get_label(profile_id: StringName) -> String:
	var profile: AiProfileDefinition = get_profile(profile_id)
	if profile != null and not profile.display_name.strip_edges().is_empty():
		return profile.display_name
	return String(normalize(profile_id)).get_slice(".", 1).capitalize()


## Authored summary/description for [param profile_id].
static func get_description(profile_id: StringName) -> String:
	var profile: AiProfileDefinition = get_profile(profile_id)
	return profile.description if profile != null else ""


## Authored tags for [param profile_id] as display strings.
static func get_tags(profile_id: StringName) -> PackedStringArray:
	var result := PackedStringArray()
	var profile: AiProfileDefinition = get_profile(profile_id)
	if profile == null:
		return result
	for tag: StringName in profile.tags:
		var text: String = String(tag).strip_edges()
		if not text.is_empty():
			result.append(text)
	return result


## Compact tooltip/summary line for [param profile_id].
static func get_summary_line(profile_id: StringName) -> String:
	var description: String = get_description(profile_id).strip_edges()
	var tags: PackedStringArray = get_tags(profile_id)
	var tag_text: String = ", ".join(tags) if not tags.is_empty() else "standard"
	if description.is_empty():
		return "%s — %s" % [get_label(profile_id), tag_text]
	return "%s — %s  [%s]" % [get_label(profile_id), description, tag_text]
