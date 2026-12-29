class_name IconThumbnailCache
extends BuildingThumbnailCache
## Generalised command-menu icon thumbnail cache: renders a 3D thumbnail for
## every tile category, not only buildings.
##
## Sources per icon key:
## - [code]building.*[/code]: real [PlaceholderModelFactory] structure model (via
##   the definition's model_key, as in [BuildingThumbnailCache]).
## - [code]unit.*[/code]: real unit/hero/naval character model factory model.
## - [code]worker.*[/code] / [code]specialization.worker.*[/code]: worker model
##   plus the representative tool accent from [IconPropFactory].
## - [code]tech.*[/code], [code]age.*[/code], [code]action.*[/code],
##   [code]stance.*[/code], [code]resource.*[/code]: primitive low-poly emblem
##   props from [IconPropFactory] / [IconPropEmblemFactory].
##
## Batches/caches exactly like [BuildingThumbnailCache] (same queue, MAX_BATCH,
## thumbnail_ready signal, clear(), and headless/dummy 2D fallback). Renders at a
## slightly larger 160 px canvas with category-tuned framing so tiles are crisp.
##
## Icons are never shipped as PNGs: rendered sprites live in the process-wide
## in-memory shared cache only (no res:// files, no user:// disk persistence).
## On rendered clients [HudIconPrewarm] renders all keys in the background at
## startup; HUD/inspect caches share those results and use the 2D vector glyph
## fallback while a key is pending.

const ICON_THUMBNAIL_SIZE: int = 160

const UNIT_VIEW_YAW_DEG: float = 28.0
const UNIT_VIEW_PITCH_DEG: float = 18.0
const UNIT_FRAME_FILL: float = 0.94
const BUILDING_VIEW_YAW_DEG: float = 35.0
const BUILDING_VIEW_PITCH_DEG: float = 25.0
const BUILDING_FRAME_FILL: float = 0.92
const PROP_VIEW_YAW_DEG: float = 32.0
const PROP_VIEW_PITCH_DEG: float = 22.0
const PROP_FRAME_FILL: float = 0.90


## Pure source resolution for an icon key: returns a capture spec dictionary
## [code]{"kind", "key", "category"}[/code] or empty when the key is unsupported.
## Building keys resolve through [param definition] when supplied.
static func resolve_icon_spec(icon_key: StringName, definition: Variant = null) -> Dictionary:
	if icon_key == &"" or HudIconCatalog.is_glyph_only(icon_key):
		return {}
	if String(icon_key).begins_with("building."):
		var model_key: StringName = BuildingThumbnailCache.resolve_model_key(icon_key, definition)
		if model_key == &"":
			return {}
		return {"kind": &"model", "key": model_key, "category": &"building", "source_key": icon_key}
	if String(icon_key).begins_with("unit."):
		var unit_model: StringName = icon_key
		if definition is Dictionary:
			var raw_key: String = str((definition as Dictionary).get("model_key", ""))
			if not raw_key.is_empty():
				unit_model = StringName(raw_key)
		elif definition is Object:
			var raw_prop: Variant = (definition as Object).get("model_key")
			if raw_prop != null and not str(raw_prop).is_empty():
				unit_model = StringName(str(raw_prop))
		if PlaceholderModelFactory.is_known_key(unit_model):
			return {"kind": &"model", "key": unit_model, "category": &"unit", "source_key": icon_key}
		return _prop_spec(icon_key, &"unit")
	if PlaceholderModelFactory.is_known_key(icon_key):
		var known_category: StringName = &"unit" if String(icon_key).begins_with("hero.") else &"building"
		return {"kind": &"model", "key": icon_key, "category": known_category, "source_key": icon_key}
	if IconPropFactory.handles_key(icon_key):
		return _prop_spec(icon_key, &"prop")
	return {}


## True when [param icon_key] has a 3D source (building/unit model or icon prop).
static func has_3d_source(icon_key: StringName, definition: Variant = null) -> bool:
	return not resolve_icon_spec(icon_key, definition).is_empty()


static func _prop_spec(icon_key: StringName, category: StringName) -> Dictionary:
	var resolved: Dictionary = IconPropFactory.resolve_prop(icon_key)
	var text: String = String(icon_key)
	var prop_category: StringName = &"prop"
	if text.begins_with("tech."):
		prop_category = &"tech"
	elif text.begins_with("age."):
		prop_category = &"age"
	elif text.begins_with("worker.") or text.begins_with("specialization."):
		prop_category = &"worker"
	elif text.begins_with("action.") or text.begins_with("stance."):
		prop_category = &"action"
	elif text.begins_with("resource."):
		prop_category = &"resource"
	return {
		"kind": &"prop",
		"key": StringName(str(resolved.get("prop", &"generic"))),
		"variant": int(resolved.get("variant", 0)),
		"category": prop_category if category != &"unit" else &"unit",
		"source_key": icon_key,
	}


## Retained for API compatibility: icons are rendered dynamically into memory,
## never loaded from res:// assets.
static func prerendered_path(_icon_key: StringName) -> String:
	return ""


## Retained for API compatibility: no shipped pre-rendered icon exists.
static func has_prerendered(_icon_key: StringName) -> bool:
	return false


## All icon keys that can produce a 3D icon (drives startup prewarm and tools).
## Unknown keys are skipped at resolve time.
static func collect_icon_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	var seen: Dictionary = {}
	for _pass: int in range(1):
		for raw_key: Variant in SkirmishHudIcons.KNOWN_KEYS:
			var key: StringName = StringName(str(raw_key))
			if not seen.has(key):
				seen[key] = true
				keys.append(key)
		for raw_list: Variant in [
			IconPropFactory.TECH_PROP_KEYS, IconPropFactory.AGE_PROP_KEYS,
			IconPropFactory.WORKER_PROP_KEYS, IconPropFactory.ACTION_PROP_KEYS,
			IconPropFactory.STANCE_PROP_KEYS, IconPropFactory.RESOURCE_PROP_KEYS,
			PlaceholderModelFactory.CHARACTER_KEYS, PlaceholderModelFactory.STRUCTURE_KEYS,
		]:
			for raw_key: Variant in raw_list as Array:
				var key: StringName = StringName(str(raw_key))
				if not seen.has(key):
					seen[key] = true
					keys.append(key)
		for raw_id: Variant in SkirmishContentRegistry.get_unit_definitions().keys():
			var key: StringName = StringName(str(raw_id))
			if not seen.has(key):
				seen[key] = true
				keys.append(key)
		for raw_id: Variant in SkirmishContentRegistry.get_building_definitions().keys():
			var key: StringName = StringName(str(raw_id))
			if not seen.has(key):
				seen[key] = true
				keys.append(key)
		for raw_id: Variant in SkirmishContentRegistry.get_technology_ids():
			var key: StringName = StringName(str(raw_id))
			if not seen.has(key):
				seen[key] = true
				keys.append(key)
		for raw_id: Variant in SkirmishContentRegistry.get_worker_specialization_ids():
			var key: StringName = StringName(str(raw_id))
			if not seen.has(key):
				seen[key] = true
				keys.append(key)
		for raw_id: Variant in SkirmishContentRegistry.get_age_ids():
			var key: StringName = StringName(str(raw_id))
			if not seen.has(key):
				seen[key] = true
				keys.append(key)
		for extra: StringName in [&"action.hud", &"action.plant", &"action.hero", &"action.recall_hero"]:
			if not seen.has(extra):
				seen[extra] = true
				keys.append(extra)
	keys.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return keys


## Definition lookup used when resolving a key for prewarm/HUD tiles.
static func definition_for_key(icon_key: StringName) -> Variant:
	var text: String = String(icon_key)
	if text.begins_with("building."):
		return SkirmishContentRegistry.get_building_definition(icon_key)
	if text.begins_with("unit."):
		return SkirmishContentRegistry.get_unit_definition(icon_key)
	return null


## Keys that actually have a 3D source (about 202 of collect_icon_keys()).
static func collect_renderable_icon_keys() -> Array[StringName]:
	var result: Array[StringName] = []
	for icon_key: StringName in collect_icon_keys():
		if has_3d_source(icon_key, definition_for_key(icon_key)):
			result.append(icon_key)
	return result


## Queues a whole set of icon keys on this cache without starting one batch per
## key: every claim is registered first, then batches run in the background.
## Keys already cached, owned by another instance (e.g. startup prewarm) or
## awaiting a shared capture are not duplicated; foreign owners are asked to
## prioritize the key.
func preload_many(icon_keys: Array[StringName]) -> void:
	if not is_available() or not is_inside_tree():
		return
	for icon_key: StringName in icon_keys:
		if icon_key == &"" or _cache.has(icon_key) or _pending.has(icon_key) or _failed.has(icon_key):
			continue
		var cached: Texture2D = _lookup_sprite(icon_key)
		if cached != null:
			_cache[icon_key] = cached
			continue
		var definition: Variant = definition_for_key(icon_key)
		var spec: Dictionary = resolve_icon_spec(icon_key, definition)
		if spec.is_empty():
			_failed[icon_key] = true
			continue
		_enqueue_spec(icon_key, spec, false, false)
	if not _queue.is_empty() and not _batch_running:
		_run_batch()


func _sprite_cache_tag() -> StringName:
	return &"icon"


func _resolve_spec(icon_id: StringName, definition: Variant) -> Dictionary:
	return resolve_icon_spec(icon_id, definition)


func _build_model(spec: Dictionary) -> Node3D:
	var kind: StringName = StringName(str(spec.get("kind", &"model")))
	var key: StringName = StringName(str(spec.get("key", &"")))
	if kind == &"model":
		if key == &"building.wooden_bridge":
			return WoodenBridgeModel.build()
		if WallChainGhostPreview.is_ditch_model_key(key):
			return WallChainGhostPreview.build_ditch_model()
		if not PlaceholderModelFactory.is_known_key(key):
			return null
		return PlaceholderModelFactory.build_model(key)
	if kind == &"prop":
		return IconPropFactory.build(key, int(spec.get("variant", 0)))
	return null


func _thumbnail_size() -> int:
	return ICON_THUMBNAIL_SIZE


func _view_params(spec: Dictionary) -> Vector3:
	var category: StringName = StringName(str(spec.get("category", &"prop")))
	if category == &"unit":
		return Vector3(UNIT_VIEW_YAW_DEG, UNIT_VIEW_PITCH_DEG, UNIT_FRAME_FILL)
	if category == &"building":
		return Vector3(BUILDING_VIEW_YAW_DEG, BUILDING_VIEW_PITCH_DEG, BUILDING_FRAME_FILL)
	return Vector3(PROP_VIEW_YAW_DEG, PROP_VIEW_PITCH_DEG, PROP_FRAME_FILL)


func _viewport_node_name() -> String:
	return "IconThumbnailViewport"
