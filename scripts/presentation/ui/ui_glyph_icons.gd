class_name UiGlyphIcons
extends RefCounted
## Shared procedural menu/overlay glyph library (48x48 RGBA8, cached
## ImageTextures, warm wood/leather/brass palette). Reuses [HudIconDraw]
## primitives and forwards `hud:<key>` ids to [HudIconLoader]. No binary assets.

const CATALOG: Script = preload("res://scripts/presentation/ui/ui_glyph_catalog.gd")
const DRAW: Script = preload("res://scripts/presentation/skirmish/hud_icon_draw.gd")
const HUD_LOADER: Script = preload("res://scripts/presentation/skirmish/hud_icon_loader.gd")

const BRASS := Color("#c79a52")
const BRASS_DARK := Color("#8a6535")
const LEATHER := Color("#6e4b2f")
const PARCH := Color("#e8dcc0")
const OK_GREEN := Color("#7fc46a")
const SKY := Color("#7fb4e8")
const ROSE := Color("#d06a5a")
const INK := Color("#141a22")
const FUR := Color("#ede2c8")

static var _cache: Dictionary = {}


static func get_icon(key: StringName) -> Texture2D:
	var resolved: StringName = CATALOG.resolve_key(key)
	var text: String = String(resolved)
	if text.begins_with("hud:"):
		return HUD_LOADER.get_icon(StringName(text.substr(4)))
	var cached: Texture2D = _cache.get(resolved) as Texture2D
	if cached != null:
		return cached
	var texture: ImageTexture = ImageTexture.create_from_image(draw_icon(resolved))
	_cache[resolved] = texture
	return texture


static func clear_cache() -> void:
	_cache.clear()


static func get_cached_icon_count() -> int:
	return _cache.size()


static func is_cached(key: StringName) -> bool:
	return _cache.has(CATALOG.resolve_key(key))


static func draw_icon(key: StringName) -> Image:
	var resolved: StringName = CATALOG.resolve_key(key)
	var img: Image = DRAW._canvas()
	_draw_glyph(img, resolved)
	DRAW._finish_icon(img)
	return img


static func _draw_glyph(img: Image, key: StringName) -> void:
	match key:
		&"ui.play":
			DRAW._poly(img, PackedVector2Array([Vector2(15, 9), Vector2(39, 24), Vector2(15, 39)]), DRAW.GOLD)
			DRAW._line(img, Vector2(16, 11), Vector2(16, 37), DRAW.YELLOW, 2.0)
			DRAW._disc(img, 24, 24, 20.0, Color(0, 0, 0, 0))
			DRAW._ring(img, 24, 24, 20.0, 2.5, BRASS)
		&"ui.eye", &"ui.eye_off":
			_eye(img, key == &"ui.eye_off")
		&"ui.robot":
			_robot(img)
		&"ui.person":
			_person(img, 24.0, 10.0, DRAW.BLUE)
		&"ui.players":
			_person(img, 15.0, 16.0, DRAW.BLUE)
			_person(img, 33.0, 16.0, DRAW.TEAL)
			_person(img, 24.0, 11.0, DRAW.GOLD)
		&"ui.shield":
			_shield(img, BRASS, DRAW.BLUE)
		&"ui.flag":
			_flag(img, DRAW.RED, DRAW.GOLD, false)
		&"ui.territory":
			_flag(img, DRAW.GOLD, DRAW.CREAM, true)
		&"ui.surrender":
			_flag(img, FUR, DRAW.STONE, true)
		&"ui.map":
			_map(img)
		&"ui.compass":
			_compass(img)
		&"ui.dice":
			_dice(img)
		&"ui.seed":
			_seed(img)
		&"ui.age_outpost":
			_tent(img)
		&"ui.age_feudal":
			_keep(img, false)
		&"ui.age_castle":
			_keep(img, true)
		&"ui.age_crown":
			_crown(img)
		&"ui.resource_wood":
			_logs(img)
		&"ui.resource_stone":
			_stone(img)
		&"ui.resource_gold":
			_gold(img)
		&"ui.resource_food":
			_food(img)
		&"ui.coin":
			_coin(img)
		&"ui.gear":
			_gear(img)
		&"ui.help":
			_help(img)
		&"ui.exit":
			_exit(img)
		&"ui.back":
			DRAW._line(img, Vector2(38, 24), Vector2(14, 24), BRASS, 5.0)
			DRAW._poly(img, PackedVector2Array([Vector2(6, 24), Vector2(19, 13), Vector2(19, 35)]), BRASS)
			DRAW._line(img, Vector2(14, 24), Vector2(36, 24), PARCH, 2.0)
		&"ui.chevron_right":
			DRAW._line(img, Vector2(17, 9), Vector2(32, 24), BRASS, 5.0)
			DRAW._line(img, Vector2(32, 24), Vector2(17, 39), BRASS, 5.0)
		&"ui.chevron_down":
			DRAW._line(img, Vector2(9, 17), Vector2(24, 32), BRASS, 5.0)
			DRAW._line(img, Vector2(24, 32), Vector2(39, 17), BRASS, 5.0)
		&"ui.close":
			DRAW._line(img, Vector2(12, 12), Vector2(36, 36), ROSE, 6.0)
			DRAW._line(img, Vector2(36, 12), Vector2(12, 36), ROSE, 6.0)
		&"ui.check":
			DRAW._line(img, Vector2(9, 25), Vector2(20, 36), OK_GREEN, 6.0)
			DRAW._line(img, Vector2(20, 36), Vector2(40, 12), OK_GREEN, 6.0)
		&"ui.cross":
			DRAW._line(img, Vector2(12, 12), Vector2(36, 36), DRAW.RED, 6.0)
			DRAW._line(img, Vector2(36, 12), Vector2(12, 36), DRAW.RED, 6.0)
		&"ui.swords":
			_swords(img)
		&"ui.music":
			_music(img)
		&"ui.sound":
			_sound(img)
		&"ui.accessibility":
			_person(img, 24.0, 9.0, BRASS)
			DRAW._line(img, Vector2(7, 21), Vector2(41, 21), DRAW.CREAM, 4.0)
			DRAW._line(img, Vector2(24, 20), Vector2(18, 42), DRAW.CREAM, 4.0)
			DRAW._line(img, Vector2(24, 20), Vector2(31, 42), DRAW.CREAM, 4.0)
		&"ui.controls":
			_mouse(img)
		&"ui.restart":
			_restart(img)
		&"ui.lock":
			_lock(img)
		&"ui.chat":
			_chat(img)
		&"ui.menu":
			for row_y: int in [12, 22, 32]:
				DRAW._rect(img, 9, row_y, 30, 5, BRASS)
		&"ui.camera":
			DRAW._rect(img, 6, 15, 26, 20, DRAW.STEEL)
			DRAW._poly(img, PackedVector2Array([Vector2(32, 20), Vector2(43, 13), Vector2(43, 37), Vector2(32, 30)]), DRAW.SLATE)
			DRAW._ring(img, 18, 25, 6.5, 2.5, INK)
		&"ui.hero_knight", &"ui.hero_ranger", &"ui.hero_rogue", &"ui.hero_commander", &"ui.hero_mage":
			_hero_class(img, key)
		&"ui.trait_good":
			DRAW._poly(img, PackedVector2Array([Vector2(24, 7), Vector2(39, 25), Vector2(30, 25), Vector2(30, 41), Vector2(18, 41), Vector2(18, 25), Vector2(9, 25)]), OK_GREEN)
		&"ui.trait_bad":
			DRAW._poly(img, PackedVector2Array([Vector2(24, 41), Vector2(39, 23), Vector2(30, 23), Vector2(30, 7), Vector2(18, 7), Vector2(18, 23), Vector2(9, 23)]), ROSE)
		_:
			DRAW._draw_generic(img)


# --- Shared motif builders -----------------------------------------------------

static func _eye(img: Image, slashed: bool) -> void:
	var lens := PackedVector2Array([
		Vector2(4, 24), Vector2(13, 14), Vector2(24, 11), Vector2(35, 14),
		Vector2(44, 24), Vector2(35, 34), Vector2(24, 37), Vector2(13, 34),
	])
	DRAW._poly(img, lens, FUR)
	DRAW._ring(img, 24, 24, 9.5, 3.0, DRAW.BLUE)
	DRAW._disc(img, 24, 24, 4.5, INK)
	DRAW._disc(img, 21, 21, 1.6, FUR)
	if slashed:
		DRAW._rect(img, 21, 5, 6, 38, DRAW.DARK)
		DRAW._line(img, Vector2(11, 8), Vector2(37, 40), ROSE, 4.0)


static func _robot(img: Image) -> void:
	DRAW._rect(img, 11, 14, 26, 24, DRAW.STEEL)
	DRAW._rect(img, 14, 18, 20, 14, DRAW.DARK)
	DRAW._disc(img, 19, 25, 3.0, SKY)
	DRAW._disc(img, 29, 25, 3.0, SKY)
	DRAW._rect(img, 6, 21, 5, 9, BRASS_DARK)
	DRAW._rect(img, 37, 21, 5, 9, BRASS_DARK)
	DRAW._rect(img, 23, 6, 2, 8, DRAW.STONE)
	DRAW._disc(img, 24, 6, 2.8, ROSE)
	DRAW._rect(img, 19, 39, 10, 4, BRASS_DARK)


static func _person(img: Image, cx: float, top: float, cloth: Color) -> void:
	var scale: float = 1.0 if cx == 24.0 and top <= 11.0 else 0.72
	var head_r: float = 5.5 * scale
	var head_y: float = top + head_r
	DRAW._disc(img, cx, head_y, head_r, FUR)
	var shoulder_y: float = top + head_r * 2.0 + 2.0 * scale
	var half: float = 10.0 * scale
	DRAW._poly(img, PackedVector2Array([
		Vector2(cx - half, 41), Vector2(cx - half * 0.8, shoulder_y + 4.0 * scale),
		Vector2(cx, shoulder_y), Vector2(cx + half * 0.8, shoulder_y + 4.0 * scale),
		Vector2(cx + half, 41),
	]), cloth)
	DRAW._rect(img, int(cx - half), 38, int(half * 2.0), 3, BRASS_DARK)


static func _shield(img: Image, rim: Color, field: Color) -> void:
	DRAW._poly(img, PackedVector2Array([
		Vector2(9, 9), Vector2(39, 9), Vector2(39, 25), Vector2(32, 36),
		Vector2(24, 42), Vector2(16, 36), Vector2(9, 25),
	]), rim)
	DRAW._poly(img, PackedVector2Array([
		Vector2(13, 13), Vector2(35, 13), Vector2(35, 24), Vector2(29, 33),
		Vector2(24, 37), Vector2(19, 33), Vector2(13, 24),
	]), field)
	DRAW._rect(img, 22, 13, 4, 25, BRASS)
	DRAW._rect(img, 13, 21, 22, 4, BRASS)


static func _flag(img: Image, cloth: Color, trim: Color, base_ring: bool) -> void:
	DRAW._rect(img, 11, 7, 4, 35, DRAW.WOOD)
	DRAW._disc(img, 13, 7, 3.0, trim)
	DRAW._poly(img, PackedVector2Array([
		Vector2(15, 10), Vector2(41, 12), Vector2(34, 19), Vector2(41, 27), Vector2(15, 28),
	]), cloth)
	DRAW._line(img, Vector2(15, 11), Vector2(36, 13), trim, 2.0)
	if base_ring:
		DRAW._ring(img, 24, 41, 5.0, 2.0, trim)


static func _map(img: Image) -> void:
	DRAW._poly(img, PackedVector2Array([Vector2(6, 11), Vector2(18, 7), Vector2(18, 37), Vector2(6, 41)]), PARCH)
	DRAW._poly(img, PackedVector2Array([Vector2(18, 7), Vector2(30, 11), Vector2(30, 41), Vector2(18, 37)]), DRAW.CREAM)
	DRAW._poly(img, PackedVector2Array([Vector2(30, 11), Vector2(42, 7), Vector2(42, 37), Vector2(30, 41)]), PARCH)
	DRAW._line(img, Vector2(18, 8), Vector2(18, 36), BRASS_DARK, 1.5)
	DRAW._line(img, Vector2(30, 12), Vector2(30, 40), BRASS_DARK, 1.5)
	DRAW._line(img, Vector2(10, 31), Vector2(15, 23), DRAW.FOREST, 2.5)
	DRAW._line(img, Vector2(22, 18), Vector2(26, 28), ROSE, 3.0)
	DRAW._line(img, Vector2(22, 28), Vector2(26, 18), ROSE, 3.0)
	DRAW._disc(img, 36, 21, 3.0, DRAW.GOLD)


static func _compass(img: Image) -> void:
	DRAW._disc(img, 24, 24, 20.0, DRAW.DARK)
	DRAW._ring(img, 24, 24, 19.0, 2.5, BRASS)
	DRAW._disc(img, 24, 24, 15.0, DRAW.SLATE)
	DRAW._poly(img, PackedVector2Array([Vector2(24, 7), Vector2(28, 24), Vector2(24, 41), Vector2(20, 24)]), PARCH)
	DRAW._poly(img, PackedVector2Array([Vector2(7, 24), Vector2(24, 20), Vector2(41, 24), Vector2(24, 28)]), BRASS)
	DRAW._poly(img, PackedVector2Array([Vector2(24, 7), Vector2(28, 24), Vector2(24, 24)]), ROSE)
	DRAW._disc(img, 24, 24, 3.0, DRAW.GOLD)


static func _dice(img: Image) -> void:
	DRAW._rect(img, 8, 8, 32, 32, FUR)
	DRAW._frame(img, 8, 8, 32, 32, LEATHER, 2)
	for pip: Vector2 in [Vector2(16, 16), Vector2(32, 16), Vector2(24, 24), Vector2(16, 32), Vector2(32, 32)]:
		DRAW._disc(img, pip.x, pip.y, 3.2, INK)


static func _seed(img: Image) -> void:
	DRAW._disc(img, 24, 32, 9.0, DRAW.WOOD)
	DRAW._disc(img, 21, 30, 3.0, BRASS)
	DRAW._line(img, Vector2(24, 24), Vector2(24, 12), DRAW.FOREST, 3.0)
	DRAW._poly(img, PackedVector2Array([Vector2(24, 18), Vector2(13, 12), Vector2(20, 21)]), DRAW.FOREST)
	DRAW._poly(img, PackedVector2Array([Vector2(25, 16), Vector2(36, 9), Vector2(30, 19)]), OK_GREEN)


static func _tent(img: Image) -> void:
	DRAW._poly(img, PackedVector2Array([Vector2(24, 6), Vector2(43, 39), Vector2(5, 39)]), DRAW.WOOD)
	DRAW._poly(img, PackedVector2Array([Vector2(24, 12), Vector2(31, 39), Vector2(17, 39)]), DRAW.DARK)
	DRAW._line(img, Vector2(24, 6), Vector2(43, 39), BRASS, 2.5)
	DRAW._line(img, Vector2(24, 6), Vector2(5, 39), BRASS, 2.5)
	DRAW._rect(img, 6, 39, 36, 3, LEATHER)


static func _keep(img: Image, grand: bool) -> void:
	var low: Color = DRAW.STONE
	DRAW._rect(img, 11, 19, 26, 22, low)
	DRAW._rect(img, 9, 13, 30, 7, low)
	for i: int in range(4):
		DRAW._rect(img, 9 + i * 8, 8, 5, 6, low)
	if grand:
		DRAW._rect(img, 18, 5, 12, 10, DRAW.STONE)
		DRAW._rect(img, 21, 2, 4, 6, low)
		DRAW._rect(img, 20, 8, 8, 4, DRAW.GOLD)
	DRAW._rect(img, 21, 29, 6, 12, DRAW.DARK)
	DRAW._rect(img, 14, 23, 4, 5, DRAW.DARK)
	DRAW._rect(img, 30, 23, 4, 5, DRAW.DARK)
	DRAW._rect(img, 10, 39, 28, 4, BRASS_DARK)
	DRAW._rect(img, 23, 2, 2, 9, BRASS)


static func _crown(img: Image) -> void:
	DRAW._poly(img, PackedVector2Array([
		Vector2(7, 34), Vector2(9, 14), Vector2(18, 23), Vector2(24, 8),
		Vector2(30, 23), Vector2(39, 14), Vector2(41, 34)
	]), DRAW.GOLD)
	DRAW._rect(img, 8, 34, 32, 6, BRASS_DARK)
	DRAW._disc(img, 24, 7, 2.8, ROSE)
	DRAW._disc(img, 8, 13, 2.4, SKY)
	DRAW._disc(img, 40, 13, 2.4, SKY)
	DRAW._disc(img, 16, 34, 2.5, ROSE)
	DRAW._disc(img, 24, 34, 2.5, OK_GREEN)
	DRAW._disc(img, 32, 34, 2.5, SKY)


static func _logs(img: Image) -> void:
	DRAW._rect(img, 8, 18, 32, 8, DRAW.WOOD)
	DRAW._rect(img, 8, 29, 32, 8, LEATHER)
	DRAW._disc(img, 40, 22, 4.0, BRASS)
	DRAW._disc(img, 40, 33, 4.0, BRASS)
	DRAW._ring(img, 40, 22, 4.0, 1.5, LEATHER)
	DRAW._ring(img, 40, 33, 4.0, 1.5, LEATHER)
	DRAW._line(img, Vector2(13, 22), Vector2(30, 22), BRASS_DARK, 1.5)


static func _stone(img: Image) -> void:
	DRAW._poly(img, PackedVector2Array([
		Vector2(8, 34), Vector2(12, 16), Vector2(25, 10), Vector2(39, 18), Vector2(42, 35), Vector2(26, 41),
	]), DRAW.STONE)
	DRAW._poly(img, PackedVector2Array([Vector2(12, 16), Vector2(25, 10), Vector2(28, 22), Vector2(16, 26)]), DRAW.CREAM)
	DRAW._line(img, Vector2(28, 22), Vector2(41, 34), DRAW.SLATE, 1.5)
	DRAW._line(img, Vector2(28, 22), Vector2(16, 26), DRAW.SLATE, 1.5)
	DRAW._line(img, Vector2(16, 26), Vector2(10, 34), DRAW.SLATE, 1.5)


static func _gold(img: Image) -> void:
	DRAW._disc(img, 17, 31, 10.0, DRAW.GOLD)
	DRAW._ring(img, 17, 31, 9.0, 2.0, BRASS_DARK)
	DRAW._disc(img, 31, 31, 10.0, DRAW.GOLD)
	DRAW._ring(img, 31, 31, 9.0, 2.0, BRASS_DARK)
	DRAW._disc(img, 24, 17, 10.0, DRAW.YELLOW)
	DRAW._ring(img, 24, 17, 9.0, 2.0, BRASS_DARK)
	DRAW._rect(img, 22, 12, 4, 10, DRAW.GOLD)


static func _food(img: Image) -> void:
	DRAW._disc(img, 24, 28, 13.0, DRAW.RED)
	DRAW._disc(img, 20, 24, 4.0, ROSE)
	DRAW._line(img, Vector2(24, 15), Vector2(27, 7), DRAW.WOOD, 2.5)
	DRAW._poly(img, PackedVector2Array([Vector2(27, 11), Vector2(38, 8), Vector2(31, 16)]), DRAW.FOREST)


static func _coin(img: Image) -> void:
	DRAW._disc(img, 24, 24, 18.0, DRAW.GOLD)
	DRAW._ring(img, 24, 24, 17.0, 2.5, BRASS_DARK)
	DRAW._disc(img, 24, 24, 12.0, DRAW.YELLOW)
	DRAW._poly(img, PackedVector2Array([Vector2(24, 14), Vector2(28, 24), Vector2(24, 34), Vector2(20, 24)]), BRASS_DARK)
	DRAW._disc(img, 24, 24, 2.5, FUR)


static func _gear(img: Image) -> void:
	for tooth_x: int in [20, 24]:
		DRAW._rect(img, tooth_x, 5, 4, 9, DRAW.STEEL)
		DRAW._rect(img, tooth_x, 34, 4, 9, DRAW.STEEL)
	for tooth_y: int in [20, 24]:
		DRAW._rect(img, 5, tooth_y, 9, 4, DRAW.STEEL)
		DRAW._rect(img, 34, tooth_y, 9, 4, DRAW.STEEL)
	for corner: Vector2 in [Vector2(11, 11), Vector2(31, 11), Vector2(11, 31), Vector2(31, 31)]:
		DRAW._rect(img, int(corner.x), int(corner.y), 6, 6, DRAW.STEEL)
	DRAW._disc(img, 24, 24, 14.0, DRAW.STEEL)
	DRAW._disc(img, 24, 24, 6.0, DRAW.DARK)
	DRAW._ring(img, 24, 24, 16.0, 1.5, BRASS_DARK)


static func _help(img: Image) -> void:
	DRAW._disc(img, 24, 24, 19.0, BRASS_DARK)
	DRAW._disc(img, 24, 24, 16.0, DRAW.GOLD)
	DRAW._bow_arc(img, Vector2(24, 18), 7.5, PI * 1.1, PI * 2.25, INK, 4.0)
	DRAW._line(img, Vector2(28, 23), Vector2(24, 27), INK, 4.0)
	DRAW._disc(img, 24, 34, 3.0, INK)


static func _exit(img: Image) -> void:
	DRAW._rect(img, 8, 9, 22, 30, LEATHER)
	DRAW._frame(img, 8, 9, 22, 30, BRASS_DARK, 2)
	DRAW._rect(img, 16, 22, 8, 4, DRAW.DARK)
	DRAW._line(img, Vector2(20, 24), Vector2(41, 24), DRAW.GOLD, 5.0)
	DRAW._poly(img, PackedVector2Array([Vector2(43, 24), Vector2(32, 15), Vector2(32, 33)]), DRAW.GOLD)


static func _swords(img: Image) -> void:
	DRAW._line(img, Vector2(12, 36), Vector2(36, 10), DRAW.STEEL, 5.0)
	DRAW._line(img, Vector2(36, 36), Vector2(12, 10), DRAW.STEEL, 5.0)
	DRAW._line(img, Vector2(14, 14), Vector2(20, 20), DRAW.CREAM, 2.0)
	DRAW._line(img, Vector2(34, 14), Vector2(28, 20), DRAW.CREAM, 2.0)
	DRAW._line(img, Vector2(8, 32), Vector2(16, 40), BRASS, 3.0)
	DRAW._line(img, Vector2(40, 32), Vector2(32, 40), BRASS, 3.0)
	DRAW._disc(img, 11, 38, 3.0, LEATHER)
	DRAW._disc(img, 37, 38, 3.0, LEATHER)


static func _music(img: Image) -> void:
	DRAW._disc(img, 15, 35, 5.5, DRAW.GOLD)
	DRAW._disc(img, 34, 31, 5.5, DRAW.GOLD)
	DRAW._rect(img, 18, 12, 3, 24, DRAW.CREAM)
	DRAW._rect(img, 37, 8, 3, 24, DRAW.CREAM)
	DRAW._poly(img, PackedVector2Array([Vector2(18, 12), Vector2(40, 7), Vector2(40, 14), Vector2(18, 19)]), DRAW.CREAM)


static func _sound(img: Image) -> void:
	DRAW._poly(img, PackedVector2Array([Vector2(6, 19), Vector2(14, 19), Vector2(24, 10), Vector2(24, 38), Vector2(14, 29), Vector2(6, 29)]), PARCH)
	DRAW._bow_arc(img, Vector2(24, 24), 8.0, -0.9, 0.9, DRAW.GOLD, 3.0)
	DRAW._bow_arc(img, Vector2(24, 24), 14.0, -0.8, 0.8, DRAW.GOLD, 3.0)


static func _mouse(img: Image) -> void:
	DRAW._rect(img, 13, 6, 22, 36, PARCH)
	DRAW._frame(img, 13, 6, 22, 36, DRAW.DARK, 2)
	DRAW._rect(img, 13, 6, 22, 13, DRAW.STEEL)
	DRAW._line(img, Vector2(24, 6), Vector2(24, 19), DRAW.DARK, 2.0)
	DRAW._rect(img, 22, 9, 4, 8, DRAW.GOLD)
	DRAW._line(img, Vector2(5, 31), Vector2(10, 25), BRASS, 2.5)
	DRAW._line(img, Vector2(43, 31), Vector2(38, 25), BRASS, 2.5)


static func _restart(img: Image) -> void:
	DRAW._bow_arc(img, Vector2(24, 24), 14.0, -PI * 0.35, PI * 1.25, DRAW.TEAL, 5.0)
	DRAW._poly(img, PackedVector2Array([Vector2(35, 7), Vector2(42, 20), Vector2(28, 17)]), DRAW.TEAL)
	DRAW._disc(img, 24, 24, 4.0, DRAW.GOLD)


static func _lock(img: Image) -> void:
	DRAW._bow_arc(img, Vector2(24, 20), 9.0, PI, TAU, DRAW.STEEL, 4.0)
	DRAW._rect(img, 15, 18, 4, 7, DRAW.STEEL)
	DRAW._rect(img, 29, 18, 4, 7, DRAW.STEEL)
	DRAW._rect(img, 10, 23, 28, 19, DRAW.GOLD)
	DRAW._frame(img, 10, 23, 28, 19, BRASS_DARK, 2)
	DRAW._disc(img, 24, 31, 3.0, INK)
	DRAW._rect(img, 22, 32, 4, 6, INK)


static func _chat(img: Image) -> void:
	DRAW._rect(img, 7, 9, 34, 24, PARCH)
	DRAW._poly(img, PackedVector2Array([Vector2(15, 33), Vector2(22, 33), Vector2(12, 42)]), PARCH)
	DRAW._frame(img, 7, 9, 34, 24, BRASS_DARK, 2)
	for dot_x: int in [16, 24, 32]:
		DRAW._disc(img, dot_x, 21, 2.5, DRAW.SLATE)


static func _hero_class(img: Image, key: StringName) -> void:
	if key == &"ui.hero_knight":
		DRAW._poly(img, PackedVector2Array([Vector2(11, 34), Vector2(12, 18), Vector2(24, 8), Vector2(36, 18), Vector2(37, 34)]), DRAW.STEEL)
		DRAW._rect(img, 14, 22, 20, 5, DRAW.DARK)
		DRAW._rect(img, 22, 22, 4, 5, DRAW.STEEL)
		DRAW._poly(img, PackedVector2Array([Vector2(24, 6), Vector2(34, 10), Vector2(28, 15)]), ROSE)
		DRAW._line(img, Vector2(24, 6), Vector2(24, 13), BRASS, 2.5)
	elif key == &"ui.hero_ranger":
		DRAW._bow_arc(img, Vector2(20, 24), 15.0, -1.15, 1.15, DRAW.WOOD, 4.0)
		DRAW._line(img, Vector2(20, 9), Vector2(20, 39), PARCH, 1.5)
		DRAW._line(img, Vector2(14, 24), Vector2(40, 24), BRASS, 3.0)
		DRAW._poly(img, PackedVector2Array([Vector2(43, 24), Vector2(35, 19), Vector2(35, 29)]), DRAW.GOLD)
	elif key == &"ui.hero_rogue":
		DRAW._line(img, Vector2(12, 38), Vector2(36, 12), DRAW.STEEL, 5.0)
		DRAW._line(img, Vector2(15, 35), Vector2(39, 13), DRAW.CREAM, 1.5)
		DRAW._line(img, Vector2(11, 29), Vector2(25, 41), BRASS, 3.5)
		DRAW._disc(img, 12, 39, 3.0, LEATHER)
	elif key == &"ui.hero_mage":
		DRAW._line(img, Vector2(22, 42), Vector2(27, 16), DRAW.WOOD, 4.0)
		DRAW._disc(img, 28, 12, 7.0, DRAW.BLUE)
		DRAW._ring(img, 28, 12, 6.5, 2.0, SKY)
		DRAW._disc(img, 26, 10, 2.0, FUR)
	else:
		UiGlyphIcons._flag(img, DRAW.GOLD, ROSE, true)
		DRAW._poly(img, PackedVector2Array([Vector2(30, 6), Vector2(33, 11), Vector2(39, 12), Vector2(35, 16), Vector2(36, 21), Vector2(30, 18), Vector2(24, 21), Vector2(25, 16), Vector2(21, 12), Vector2(27, 11)]), DRAW.GOLD)
