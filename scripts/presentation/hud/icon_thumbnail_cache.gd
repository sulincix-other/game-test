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
	if icon_key == &"":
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


func _resolve_spec(icon_id: StringName, definition: Variant) -> Dictionary:
	return resolve_icon_spec(icon_id, definition)


func _build_model(spec: Dictionary) -> Node3D:
	var kind: StringName = StringName(str(spec.get("kind", &"model")))
	var key: StringName = StringName(str(spec.get("key", &"")))
	if kind == &"model":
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
