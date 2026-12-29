class_name HudIconLoader
extends RefCounted
## Loader/cache for procedural HUD icons: resolves the category once, paints
## the matching glyph into a fresh RGBA8 canvas, runs the shared outline pass
## and caches the resulting ImageTexture per icon key.

const CATALOG: Script = preload("res://scripts/presentation/skirmish/hud_icon_catalog.gd")
const DRAW: Script = preload("res://scripts/presentation/skirmish/hud_icon_draw.gd")
const UNITS: Script = preload("res://scripts/presentation/skirmish/hud_icon_units.gd")
const BUILDINGS: Script = preload("res://scripts/presentation/skirmish/hud_icon_buildings.gd")
const ACTIONS: Script = preload("res://scripts/presentation/skirmish/hud_icon_actions.gd")
const RESOURCES: Script = preload("res://scripts/presentation/skirmish/hud_icon_resources.gd")
const PROGRESSION: Script = preload("res://scripts/presentation/skirmish/hud_icon_progression.gd")

static var _cache: Dictionary = {}


static func get_icon(key: StringName) -> Texture2D:
	var cache_key: StringName = key if key != &"" else &"generic"
	var cached: Texture2D = _cache.get(cache_key) as Texture2D
	if cached != null:
		return cached
	var image: Image = draw_icon(String(cache_key))
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_cache[cache_key] = texture
	return texture


static func clear_cache() -> void:
	_cache.clear()


static func get_cached_icon_count() -> int:
	return _cache.size()


## Paints one 48x48 icon image (without caching). Unknown keys fall back to the
## deterministic generic glyph through their category's own fallback chain.
static func draw_icon(key: String) -> Image:
	var img: Image = DRAW._canvas()
	var category: StringName = CATALOG.category_for(key)
	if category == CATALOG.CATEGORY_UNIT:
		UNITS._draw_unit(img, key)
	elif category == CATALOG.CATEGORY_BUILDING:
		BUILDINGS._draw_building(img, key)
	elif category == CATALOG.CATEGORY_ACTION:
		ACTIONS._draw_action(img, key)
	elif category == CATALOG.CATEGORY_RESOURCE:
		RESOURCES._draw_resource(img, key)
	elif category == CATALOG.CATEGORY_SPECIALIZATION:
		PROGRESSION._draw_specialization(img, key)
	elif category == CATALOG.CATEGORY_WORKER:
		PROGRESSION._draw_worker_role(img, key)
	elif category == CATALOG.CATEGORY_AGE:
		PROGRESSION._draw_age(img, key)
	elif category == CATALOG.CATEGORY_TECH:
		PROGRESSION._draw_tech(img, key)
	elif category == CATALOG.CATEGORY_STANCE:
		PROGRESSION._draw_stance(img, key)
	else:
		DRAW._draw_generic(img)
	DRAW._finish_icon(img)
	return img
