class_name SkirmishHudIcons
extends RefCounted
## Procedural 48x48 RGBA8 HUD icons drawn from code (no external assets).
##
## Presentation-only: `get_icon(key)` returns a cached ImageTexture; unknown
## keys fall back to a deterministic generic glyph so the HUD never crashes.
## Palette/primitives, key catalog, icon loader and glyph families live in the
## `hud_icon_*.gd` helpers; this class keeps the public API as thin delegates.

const DRAW: Script = preload("res://scripts/presentation/skirmish/hud_icon_draw.gd")
const CATALOG: Script = preload("res://scripts/presentation/skirmish/hud_icon_catalog.gd")
const LOADER: Script = preload("res://scripts/presentation/skirmish/hud_icon_loader.gd")

const SIZE: int = DRAW.SIZE
const GOLD: Color = DRAW.GOLD
const CREAM: Color = DRAW.CREAM
const STEEL: Color = DRAW.STEEL
const BLUE: Color = DRAW.BLUE
const RED: Color = DRAW.RED
const WOOD: Color = DRAW.WOOD
const STONE: Color = DRAW.STONE
const SLATE: Color = DRAW.SLATE
const DARK: Color = DRAW.DARK
const ORANGE: Color = DRAW.ORANGE
const YELLOW: Color = DRAW.YELLOW
const FOREST: Color = DRAW.FOREST
const TEAL: Color = DRAW.TEAL
const PURPLE: Color = DRAW.PURPLE
const CLEAR: Color = DRAW.CLEAR

## Every authored content/action key with a dedicated procedural glyph.
## `tech.*` keys are always known (deterministic per-key emblem).
const KNOWN_KEYS: Array[StringName] = CATALOG.KNOWN_KEYS
const TECH_ORDER: Array[String] = CATALOG.TECH_ORDER


static func get_icon(key: StringName) -> Texture2D:
	return LOADER.get_icon(key)


static func clear_cache() -> void:
	LOADER.clear_cache()


static func get_cached_icon_count() -> int:
	return LOADER.get_cached_icon_count()


static func is_known_key(key: StringName) -> bool:
	return CATALOG.is_known_key(key)


static func _draw_icon(key: String) -> Image:
	return LOADER.draw_icon(key)
