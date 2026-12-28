class_name SkirmishHudIcons
extends RefCounted
## Procedural 48x48 RGBA8 HUD icons drawn from code (no external assets).
##
## Presentation-only: `get_icon(key)` returns a cached ImageTexture; unknown
## keys fall back to a deterministic generic glyph so the HUD never crashes.

const SIZE: int = 48
const GOLD := Color("#d8b45a")
const CREAM := Color("#e6dcc3")
const STEEL := Color("#9aa5ad")
const BLUE := Color("#3f7fbf")
const RED := Color("#c0453a")
const WOOD := Color("#8d6a45")
const STONE := Color("#8d8a82")
const SLATE := Color("#2b3440")
const DARK := Color("#1c2430")
const ORANGE := Color("#f08a2e")
const YELLOW := Color("#f7d154")
const FOREST := Color("#4f8a4f")
const TEAL := Color("#3f9a8f")
const PURPLE := Color("#8a63b8")
const CLEAR := Color(0.0, 0.0, 0.0, 0.0)

static var _cache: Dictionary = {}


static func get_icon(key: StringName) -> Texture2D:
	var cache_key: StringName = key if key != &"" else &"generic"
	if _cache.has(cache_key):
		return _cache[cache_key] as Texture2D
	var image: Image = _draw_icon(String(cache_key))
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	_cache[cache_key] = texture
	return texture


static func clear_cache() -> void:
	_cache.clear()


static func get_cached_icon_count() -> int:
	return _cache.size()


## Every authored content/action key with a dedicated procedural glyph.
## `tech.*` keys are always known (deterministic per-key emblem).
const KNOWN_KEYS: Array[StringName] = [
	# Units (land roster).
	&"unit.worker", &"unit.militia", &"unit.swordsman", &"unit.spearman",
	&"unit.halberdier", &"unit.berserker", &"unit.archer", &"unit.crossbowman",
	&"unit.skirmisher", &"unit.longbowman", &"unit.healer", &"unit.banner_bearer",
	&"unit.scout", &"unit.lancer", &"unit.cavalry", &"unit.war_hound",
	&"unit.catapult", &"unit.ballista", &"unit.man_at_arms",
	&"unit.rogue", &"unit.mercenary", &"unit.slinger", &"unit.horse_archer",
	&"unit.pikeman", &"unit.marksman", &"unit.knight", &"unit.royal_guard",
	&"unit.battle_mage", &"unit.alchemist", &"unit.trebuchet",
	&"unit.battering_ram", &"unit.fire_thrower", &"unit.paladin", &"unit.champion",
	# Naval units.
	&"unit.fishing_boat", &"unit.war_galley", &"unit.ram_ship",
	&"unit.fire_ship", &"unit.flagship",
	# Buildings.
	&"building.town_center", &"building.campfire", &"building.house", &"building.resource_camp", &"building.barracks",
	&"building.archery_range", &"building.stable", &"building.workshop",
	&"building.watchtower", &"building.guard_tower", &"building.ballista_tower",
	&"building.blacksmith", &"building.healing_shrine", &"building.wooden_wall",
	&"building.stone_wall", &"building.reinforced_wall",
	&"building.market", &"building.tavern", &"building.siege_foundry",
	&"building.command_post", &"building.university", &"building.grand_bastion",
	&"building.dock", &"building.wooden_bridge",
	# Resources.
	&"resource.wood", &"resource.stone", &"resource.gold", &"resource.food",
	&"resource.population", &"resource.berry", &"resource.sheep",
	&"resource.deer", &"resource.boar", &"resource.fish",
	# Actions.
	&"action.build", &"action.train", &"action.drill", &"action.specialize",
	&"action.focus", &"action.stop", &"action.research", &"action.upgrade",
	&"action.upgrade_gate", &"action.upgrade_tower", &"action.recall_hero", &"action.hero",
	&"action.plant",
	# Hero skills (HeroSkillRules ids).
	&"ability.warhorse", &"ability.mend_allies", &"ability.call_retinue",
	&"ability.dawn_benediction", &"ability.sandstorm", &"ability.iron_oath",
	&"ability.hawkeye_volley",
	&"action.hud_toggle", &"action.log", &"action.help", &"action.prev",
	&"action.next", &"action.close", &"action.lock", &"action.chat", &"action.menu",
	# Worker specializations and stances.
	&"specialization.worker.farmer", &"specialization.worker.miner",
	&"specialization.worker.builder",
	&"stance.aggressive", &"stance.defend", &"stance.patrol",
	# Ages, worker role ids and progression (see data/ages, data/worker_specializations).
	&"age.outpost", &"age.feudal", &"age.castle", &"age.imperial",
	&"worker.farmer", &"worker.miner", &"worker.builder",
	&"worker.lumberjack", &"worker.fisherman", &"worker.trader", &"worker.scholar",
	# Roster expansion wave 2 (units and buildings landed with ages/techs).
	&"unit.hunter", &"unit.axeman", &"unit.outrider", &"unit.foot_knight",
	&"unit.templar", &"unit.cataphract", &"unit.monk", &"unit.war_priest",
	&"unit.scorpion", &"unit.bombard", &"unit.assassin", &"unit.archmage",
	&"unit.dragoon", &"unit.legionnaire", &"unit.warlord",
	&"building.farm", &"building.mill", &"building.hunting_lodge",
	&"building.grand_armory", &"building.monastery", &"building.bazaar",
	&"building.great_wall", &"building.shipyard",
	# Roster expansion wave 3 (naval line, nation rosters and nation buildings).
	&"unit.priest", &"unit.scout_skiff", &"unit.merchant_cog",
	&"unit.ballista_galley", &"unit.turtle_ship", &"unit.bombard_galleon",
	&"unit.transport_ship",
	&"unit.dawnblade", &"unit.luminarch", &"unit.ironbreaker",
	&"unit.runebreaker", &"unit.thornstalker", &"unit.stagrider",
	&"unit.dune_lancer", &"unit.sandcaller",
	&"building.field", &"building.dawnspire_sanctum", &"building.forgehold",
	&"building.wardengrove_lodge", &"building.caravanserai",
	# Building tier variants and wall gates.
	&"building.barracks_veteran", &"building.barracks_elite",
	&"building.archery_range_veteran", &"building.archery_range_elite",
	&"building.stable_veteran", &"building.stable_elite",
	&"building.wooden_gate", &"building.stone_gate",
	&"building.reinforced_gate", &"building.great_gate",
]


static func is_known_key(key: StringName) -> bool:
	var text: String = String(key)
	if text.begins_with("tech.") and text.length() > 5:
		return true
	if text.begins_with("age.") and text.length() > 4:
		return true
	if text.begins_with("worker.") and text.length() > 7:
		return true
	return KNOWN_KEYS.has(key)


static func _draw_icon(key: String) -> Image:
	var img: Image = _canvas()
	if key.begins_with("unit."):
		_draw_unit(img, key)
	elif key.begins_with("building."):
		_draw_building(img, key)
	elif key.begins_with("action.") or key.begins_with("ability."):
		_draw_action(img, key)
	elif key.begins_with("resource."):
		_draw_resource(img, key)
	elif key.begins_with("specialization."):
		_draw_specialization(img, key)
	elif key.begins_with("worker."):
		_draw_worker_role(img, key)
	elif key.begins_with("age."):
		_draw_age(img, key)
	elif key.begins_with("tech."):
		_draw_tech(img, key)
	elif key.begins_with("stance."):
		_draw_stance(img, key)
	else:
		_draw_generic(img)
	_finish_icon(img)
	return img


## Post-pass: adds a crisp 1px dark silhouette outline around opaque pixels and
## a subtle 1px bottom shade, so glyphs read cleanly on slate tiles.
static func _finish_icon(img: Image) -> void:
	var src: Image = img.duplicate() as Image
	var outline: Color = Color(0.047, 0.063, 0.09, 0.92)
	for y: int in range(SIZE):
		for x: int in range(SIZE):
			var px: Color = src.get_pixel(x, y)
			if px.a <= 0.12:
				var near: bool = false
				for dy: int in range(-1, 2):
					for dx: int in range(-1, 2):
						if dx == 0 and dy == 0:
							continue
						var nx: int = x + dx
						var ny: int = y + dy
						if nx >= 0 and ny >= 0 and nx < SIZE and ny < SIZE:
							if src.get_pixel(nx, ny).a >= 0.5:
								near = true
								break
					if near:
						break
				if near:
					img.set_pixel(x, y, outline)
			elif y + 1 < SIZE and src.get_pixel(x, y + 1).a <= 0.12:
				img.set_pixel(x, y, Color(px.r * 0.72, px.g * 0.72, px.b * 0.78, px.a))


# --- Drawing primitives ------------------------------------------------------

static func _canvas() -> Image:
	var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(CLEAR)
	return img


static func _px(img: Image, x: int, y: int, color: Color) -> void:
	if x >= 0 and y >= 0 and x < SIZE and y < SIZE:
		img.set_pixel(x, y, color)


static func _rect(img: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	var x0: int = maxi(x, 0)
	var y0: int = maxi(y, 0)
	var x1: int = mini(x + w, SIZE)
	var y1: int = mini(y + h, SIZE)
	if x1 <= x0 or y1 <= y0:
		return
	img.fill_rect(Rect2i(x0, y0, x1 - x0, y1 - y0), color)


static func _frame(img: Image, x: int, y: int, w: int, h: int, color: Color, t: int = 2) -> void:
	_rect(img, x, y, w, t, color)
	_rect(img, x, y + h - t, w, t, color)
	_rect(img, x, y, t, h, color)
	_rect(img, x + w - t, y, t, h, color)


static func _disc(img: Image, cx: float, cy: float, r: float, color: Color) -> void:
	if r <= 0.0:
		return
	var x0: int = maxi(int(floor(cx - r)), 0)
	var x1: int = mini(int(ceil(cx + r)), SIZE - 1)
	var y0: int = maxi(int(floor(cy - r)), 0)
	var y1: int = mini(int(ceil(cy + r)), SIZE - 1)
	var r2: float = r * r
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var dx: float = float(x) + 0.5 - cx
			var dy: float = float(y) + 0.5 - cy
			if dx * dx + dy * dy <= r2:
				img.set_pixel(x, y, color)


static func _ring(img: Image, cx: float, cy: float, r: float, thickness: float, color: Color) -> void:
	var inner: float = maxf(r - thickness, 0.0)
	var x0: int = maxi(int(floor(cx - r)), 0)
	var x1: int = mini(int(ceil(cx + r)), SIZE - 1)
	var y0: int = maxi(int(floor(cy - r)), 0)
	var y1: int = mini(int(ceil(cy + r)), SIZE - 1)
	var r2: float = r * r
	var in2: float = inner * inner
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var dx: float = float(x) + 0.5 - cx
			var dy: float = float(y) + 0.5 - cy
			var d2: float = dx * dx + dy * dy
			if d2 <= r2 and d2 >= in2:
				img.set_pixel(x, y, color)


static func _line(img: Image, a: Vector2, b: Vector2, color: Color, thickness: float = 3.0) -> void:
	var delta: Vector2 = b - a
	var steps: int = maxi(int(ceil(maxf(absf(delta.x), absf(delta.y)))), 1)
	var radius: float = maxf(thickness * 0.5, 0.5)
	for step: int in range(steps + 1):
		var t: float = float(step) / float(steps)
		var point: Vector2 = a + delta * t
		_disc(img, point.x, point.y, radius, color)


static func _poly(img: Image, points: PackedVector2Array, color: Color) -> void:
	var count: int = points.size()
	if count < 3:
		return
	var min_x: int = SIZE
	var min_y: int = SIZE
	var max_x: int = 0
	var max_y: int = 0
	for point: Vector2 in points:
		min_x = mini(min_x, int(floor(point.x)))
		max_x = maxi(max_x, int(ceil(point.x)))
		min_y = mini(min_y, int(floor(point.y)))
		max_y = maxi(max_y, int(ceil(point.y)))
	for y: int in range(maxi(min_y, 0), mini(max_y, SIZE - 1) + 1):
		for x: int in range(maxi(min_x, 0), mini(max_x, SIZE - 1) + 1):
			if _point_in_poly(float(x) + 0.5, float(y) + 0.5, points):
				img.set_pixel(x, y, color)


static func _point_in_poly(px: float, py: float, points: PackedVector2Array) -> bool:
	var inside: bool = false
	var count: int = points.size()
	var j: int = count - 1
	for i: int in range(count):
		var a: Vector2 = points[i]
		var b: Vector2 = points[j]
		if ((a.y > py) != (b.y > py)) and (px < (b.x - a.x) * (py - a.y) / (b.y - a.y) + a.x):
			inside = not inside
		j = i
	return inside


static func _tri(img: Image, a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	_poly(img, PackedVector2Array([a, b, c]), color)


# --- Units -------------------------------------------------------------------

static func _draw_unit(img: Image, key: String) -> void:
	match key:
		"unit.worker":
			_line(img, Vector2(13, 39), Vector2(33, 13), WOOD, 5.0)
			_line(img, Vector2(24, 10), Vector2(42, 18), STEEL, 5.0)
			_rect(img, 30, 8, 6, 6, GOLD)
		"unit.militia":
			_poly(img, PackedVector2Array([
				Vector2(24, 8), Vector2(38, 15), Vector2(36, 32), Vector2(24, 42),
				Vector2(12, 32), Vector2(10, 15),
			]), STEEL)
			_poly(img, PackedVector2Array([
				Vector2(24, 13), Vector2(33, 18), Vector2(31, 30), Vector2(24, 36),
				Vector2(17, 30), Vector2(15, 18),
			]), BLUE)
			_line(img, Vector2(24, 16), Vector2(24, 33), GOLD, 3.0)
		"unit.swordsman":
			_poly(img, PackedVector2Array([
				Vector2(20, 34), Vector2(20, 10), Vector2(24, 3), Vector2(28, 10), Vector2(28, 34),
			]), STEEL)
			_line(img, Vector2(24, 8), Vector2(24, 31), CREAM, 1.5)
			_rect(img, 13, 34, 22, 4, GOLD)
			_rect(img, 22, 38, 4, 7, WOOD)
			_disc(img, 24, 45, 2.5, GOLD)
		"unit.spearman":
			_line(img, Vector2(11, 41), Vector2(33, 12), WOOD, 3.5)
			_poly(img, PackedVector2Array([Vector2(36, 3), Vector2(41, 15), Vector2(30, 13)]), STEEL)
			_rect(img, 26, 18, 5, 4, GOLD)
		"unit.halberdier":
			_line(img, Vector2(11, 41), Vector2(36, 8), WOOD, 3.5)
			_poly(img, PackedVector2Array([
				Vector2(30, 10), Vector2(43, 10), Vector2(43, 23), Vector2(33, 20),
			]), STEEL)
			_poly(img, PackedVector2Array([Vector2(36, 7), Vector2(41, 2), Vector2(40, 10)]), GOLD)
		"unit.berserker":
			_line(img, Vector2(12, 39), Vector2(35, 11), WOOD, 3.5)
			_line(img, Vector2(36, 39), Vector2(13, 11), WOOD, 3.5)
			_poly(img, PackedVector2Array([
				Vector2(30, 8), Vector2(43, 8), Vector2(41, 21), Vector2(31, 17),
			]), STEEL)
			_poly(img, PackedVector2Array([
				Vector2(18, 8), Vector2(5, 8), Vector2(7, 21), Vector2(17, 17),
			]), STEEL)
		"unit.archer":
			_bow_arc(img, Vector2(15, 24), 18.0, -1.15, 1.15, WOOD, 3.5)
			_line(img, Vector2(22, 8), Vector2(22, 40), CREAM, 1.5)
			_line(img, Vector2(14, 24), Vector2(42, 24), STEEL, 2.5)
			_tri(img, Vector2(46, 24), Vector2(38, 20), Vector2(38, 28), GOLD)
		"unit.crossbowman":
			_line(img, Vector2(7, 26), Vector2(41, 26), WOOD, 4.0)
			_line(img, Vector2(31, 9), Vector2(38, 26), STEEL, 3.0)
			_line(img, Vector2(31, 43), Vector2(38, 26), STEEL, 3.0)
			_line(img, Vector2(31, 11), Vector2(31, 41), CREAM, 1.5)
			_tri(img, Vector2(46, 26), Vector2(38, 22), Vector2(38, 30), GOLD)
		"unit.skirmisher":
			_line(img, Vector2(11, 38), Vector2(34, 11), WOOD, 3.0)
			_poly(img, PackedVector2Array([Vector2(36, 4), Vector2(40, 14), Vector2(31, 13)]), STEEL)
			_disc(img, 16, 31, 9.0, BLUE)
			_ring(img, 16, 31, 9.0, 2.0, GOLD)
		"unit.longbowman":
			_bow_arc(img, Vector2(13, 24), 21.0, -1.25, 1.25, WOOD, 4.5)
			_line(img, Vector2(20, 4), Vector2(20, 44), CREAM, 1.5)
			_line(img, Vector2(12, 24), Vector2(43, 24), STEEL, 2.5)
			_tri(img, Vector2(47, 24), Vector2(39, 20), Vector2(39, 28), GOLD)
			_rect(img, 16, 21, 7, 5, GOLD)
		"unit.healer":
			_disc(img, 24, 24, 16.0, FOREST)
			_ring(img, 24, 24, 16.0, 2.5, GOLD)
			_rect(img, 21, 12, 6, 24, CREAM)
			_rect(img, 12, 21, 24, 6, CREAM)
		"unit.banner_bearer":
			_line(img, Vector2(14, 7), Vector2(14, 43), WOOD, 3.5)
			_poly(img, PackedVector2Array([
				Vector2(17, 9), Vector2(41, 13), Vector2(36, 24), Vector2(17, 22),
			]), BLUE)
			_line(img, Vector2(19, 15), Vector2(36, 18), GOLD, 1.5)
			_disc(img, 14, 6, 3.0, GOLD)
		"unit.scout":
			_horse(img, BLUE, 0)
		"unit.lancer":
			_horse(img, CREAM, 1)
			_line(img, Vector2(6, 42), Vector2(44, 6), STEEL, 2.5)
			_tri(img, Vector2(47, 3), Vector2(38, 6), Vector2(43, 12), GOLD)
		"unit.cavalry":
			_horse(img, GOLD, 2)
		"unit.war_hound":
			_poly(img, PackedVector2Array([
				Vector2(11, 17), Vector2(18, 7), Vector2(23, 14), Vector2(31, 8),
				Vector2(37, 18), Vector2(35, 30), Vector2(28, 35), Vector2(28, 43),
				Vector2(16, 43), Vector2(18, 33), Vector2(11, 27),
			]), WOOD)
			_rect(img, 17, 35, 12, 4, RED)
			_disc(img, 29, 21, 2.2, CREAM)
			_disc(img, 38, 25, 2.5, DARK)
		"unit.catapult":
			_disc(img, 12, 37, 6.0, WOOD)
			_disc(img, 12, 37, 2.5, STEEL)
			_disc(img, 36, 37, 6.0, WOOD)
			_disc(img, 36, 37, 2.5, STEEL)
			_line(img, Vector2(7, 31), Vector2(41, 31), WOOD, 4.5)
			_line(img, Vector2(32, 30), Vector2(15, 11), WOOD, 4.0)
			_poly(img, PackedVector2Array([
				Vector2(10, 8), Vector2(20, 8), Vector2(18, 15), Vector2(11, 14),
			]), STEEL)
			_disc(img, 11, 6, 4.0, STONE)
		"unit.ballista":
			_rect(img, 9, 34, 30, 6, WOOD)
			_disc(img, 14, 41, 3.5, STEEL)
			_disc(img, 34, 41, 3.5, STEEL)
			_line(img, Vector2(7, 23), Vector2(42, 23), STEEL, 3.5)
			_line(img, Vector2(24, 12), Vector2(34, 23), STEEL, 3.0)
			_line(img, Vector2(24, 34), Vector2(34, 23), STEEL, 3.0)
			_poly(img, PackedVector2Array([Vector2(47, 23), Vector2(39, 18), Vector2(39, 28)]), GOLD)
		"unit.man_at_arms":
			_disc(img, 24, 21, 12.0, STEEL)
			_rect(img, 12, 21, 24, 12, STEEL)
			_rect(img, 15, 25, 18, 4, DARK)
			_rect(img, 22, 2, 4, 10, GOLD)
			_rect(img, 10, 33, 28, 4, BLUE)
		_:
			if not _draw_roster_unit(img, key) and not _draw_expansion_unit(img, key):
				_draw_generic(img)


static func _bow_arc(img: Image, center: Vector2, radius: float, a0: float, a1: float, color: Color, thickness: float) -> void:
	var steps: int = 16
	var previous: Vector2 = center + Vector2(cos(a0), sin(a0)) * radius
	for step: int in range(1, steps + 1):
		var angle: float = lerpf(a0, a1, float(step) / float(steps))
		var point: Vector2 = center + Vector2(cos(angle), sin(angle)) * radius
		_line(img, previous, point, color, thickness)
		previous = point


static func _horse(img: Image, accent: Color, accent_kind: int) -> void:
	# Stylised horse head facing right; accent adds a class marker.
	_poly(img, PackedVector2Array([
		Vector2(13, 43), Vector2(24, 43), Vector2(35, 24), Vector2(31, 11),
		Vector2(23, 13), Vector2(21, 23), Vector2(13, 27),
	]), CREAM)
	_poly(img, PackedVector2Array([
		Vector2(30, 21), Vector2(42, 19), Vector2(43, 26), Vector2(34, 30),
	]), CREAM)
	_tri(img, Vector2(27, 12), Vector2(31, 3), Vector2(34, 12), CREAM)
	_disc(img, 37, 21, 1.8, DARK)
	_line(img, Vector2(26, 13), Vector2(34, 15), accent, 3.0)
	if accent_kind == 1:
		_rect(img, 13, 28, 12, 4, accent)
	elif accent_kind == 2:
		_disc(img, 18, 27, 5.0, accent)
		_ring(img, 18, 27, 5.0, 1.5, DARK)
	else:
		_poly(img, PackedVector2Array([
			Vector2(14, 30), Vector2(24, 32), Vector2(20, 42), Vector2(14, 38),
		]), accent)


# --- Buildings ---------------------------------------------------------------

static func _draw_building(img: Image, key: String) -> void:
	match key:
		"building.town_center":
			# Stone keep with battlement crown, timber hall and central watch tower.
			_rect(img, 6, 30, 36, 13, STONE)
			_rect(img, 6, 24, 36, 6, CREAM)
			_poly(img, PackedVector2Array([Vector2(4, 25), Vector2(24, 12), Vector2(44, 25)]), RED)
			for merlon_x: int in range(8, 42, 7):
				_rect(img, merlon_x, 20, 4, 5, STONE)
			_rect(img, 21, 12, 6, 22, STONE)
			_poly(img, PackedVector2Array([Vector2(24, 4), Vector2(30, 13), Vector2(18, 13)]), RED)
			_rect(img, 22, 31, 4, 8, DARK)
			_frame(img, 6, 30, 36, 13, DARK, 2)
			_line(img, Vector2(38, 38), Vector2(44, 38), GOLD, 2.5)
			_line(img, Vector2(42, 38), Vector2(42, 45), GOLD, 2.5)
		"building.campfire":
			_line(img, Vector2(11, 39), Vector2(37, 33), WOOD, 4.5)
			_line(img, Vector2(11, 33), Vector2(37, 39), WOOD, 4.5)
			_poly(img, PackedVector2Array([
				Vector2(24, 5), Vector2(33, 20), Vector2(30, 30), Vector2(18, 30), Vector2(15, 20),
			]), ORANGE)
			_poly(img, PackedVector2Array([
				Vector2(24, 13), Vector2(29, 23), Vector2(24, 29), Vector2(19, 23),
			]), YELLOW)
		"building.house":
			# Timber-frame cottage: steep red roof, plaster walls, chimney and lit windows.
			_rect(img, 10, 23, 28, 20, CREAM)
			_rect(img, 9, 23, 30, 3, WOOD)
			_rect(img, 11, 35, 26, 3, WOOD)
			_poly(img, PackedVector2Array([Vector2(5, 25), Vector2(24, 8), Vector2(43, 25)]), RED)
			_frame(img, 10, 23, 28, 20, DARK, 2)
			_rect(img, 33, 7, 5, 12, STONE)
			_rect(img, 19, 31, 8, 12, WOOD)
			_rect(img, 30, 29, 5, 5, YELLOW)
			_rect(img, 13, 29, 5, 5, YELLOW)
		"building.resource_camp":
			_poly(img, PackedVector2Array([Vector2(6, 26), Vector2(24, 8), Vector2(42, 26)]), WOOD)
			_rect(img, 10, 26, 28, 15, CREAM)
			_rect(img, 20, 31, 8, 10, WOOD)
			_rect(img, 11, 13, 26, 3, GOLD)
		"building.barracks":
			_poly(img, PackedVector2Array([Vector2(5, 22), Vector2(24, 7), Vector2(43, 22)]), RED)
			_rect(img, 9, 22, 30, 19, STONE)
			_rect(img, 20, 29, 8, 12, WOOD)
			_frame(img, 9, 22, 30, 19, DARK, 2)
			_line(img, Vector2(24, 2), Vector2(24, 9), GOLD, 2.5)
		"building.archery_range":
			_ring(img, 23, 24, 15.0, 4.0, RED)
			_ring(img, 23, 24, 8.0, 3.5, CREAM)
			_disc(img, 23, 24, 3.5, GOLD)
			_line(img, Vector2(28, 26), Vector2(44, 10), STEEL, 2.5)
			_tri(img, Vector2(45, 9), Vector2(37, 11), Vector2(42, 16), GOLD)
		"building.stable":
			_poly(img, PackedVector2Array([Vector2(5, 24), Vector2(24, 8), Vector2(43, 24)]), WOOD)
			_rect(img, 9, 24, 30, 17, CREAM)
			_rect(img, 19, 30, 10, 11, DARK)
			_line(img, Vector2(24, 29), Vector2(24, 41), WOOD, 2.0)
			_ring(img, 24, 17, 5.0, 2.5, GOLD)
		"building.workshop":
			_poly(img, PackedVector2Array([
				Vector2(8, 34), Vector2(16, 34), Vector2(16, 26), Vector2(34, 26),
				Vector2(34, 30), Vector2(42, 30), Vector2(42, 38), Vector2(30, 38),
				Vector2(30, 43), Vector2(8, 43),
			]), STEEL)
			_line(img, Vector2(12, 10), Vector2(34, 26), WOOD, 4.0)
			_rect(img, 8, 7, 14, 8, GOLD)
		"building.watchtower":
			_poly(img, PackedVector2Array([Vector2(14, 43), Vector2(18, 16), Vector2(30, 16), Vector2(34, 43)]), STONE)
			_rect(img, 14, 10, 20, 7, STONE)
			_rect(img, 14, 8, 5, 5, DARK)
			_rect(img, 22, 8, 5, 5, DARK)
			_rect(img, 29, 8, 5, 5, DARK)
			_rect(img, 21, 27, 6, 9, DARK)
			_poly(img, PackedVector2Array([Vector2(24, 3), Vector2(28, 9), Vector2(24, 9), Vector2(20, 9)]), GOLD)
		"building.guard_tower":
			_poly(img, PackedVector2Array([Vector2(11, 43), Vector2(16, 18), Vector2(32, 18), Vector2(37, 43)]), STONE)
			_rect(img, 11, 10, 26, 9, STONE)
			_frame(img, 11, 10, 26, 9, DARK, 2)
			_poly(img, PackedVector2Array([
				Vector2(24, 22), Vector2(31, 26), Vector2(30, 35), Vector2(24, 40),
				Vector2(18, 35), Vector2(17, 26),
			]), BLUE)
			_line(img, Vector2(24, 26), Vector2(24, 36), GOLD, 2.0)
		"building.ballista_tower":
			_poly(img, PackedVector2Array([Vector2(14, 43), Vector2(18, 20), Vector2(30, 20), Vector2(34, 43)]), STONE)
			_rect(img, 14, 13, 20, 8, STONE)
			_line(img, Vector2(8, 18), Vector2(40, 18), STEEL, 3.0)
			_poly(img, PackedVector2Array([Vector2(45, 18), Vector2(37, 13), Vector2(37, 23)]), GOLD)
		"building.blacksmith":
			_poly(img, PackedVector2Array([
				Vector2(10, 22), Vector2(38, 22), Vector2(33, 29), Vector2(30, 29),
				Vector2(30, 35), Vector2(18, 35), Vector2(18, 29), Vector2(15, 29),
			]), STEEL)
			_rect(img, 10, 35, 28, 7, DARK)
			_tri(img, Vector2(24, 4), Vector2(30, 13), Vector2(18, 13), ORANGE)
			_tri(img, Vector2(24, 8), Vector2(27, 13), Vector2(21, 13), YELLOW)
		"building.healing_shrine":
			_poly(img, PackedVector2Array([Vector2(8, 42), Vector2(8, 20), Vector2(24, 6), Vector2(40, 20), Vector2(40, 42)]), STONE)
			_poly(img, PackedVector2Array([Vector2(14, 42), Vector2(14, 22), Vector2(24, 13), Vector2(34, 22), Vector2(34, 42)]), FOREST)
			_rect(img, 21, 20, 6, 18, CREAM)
			_rect(img, 15, 26, 18, 6, CREAM)
		"building.wooden_wall":
			for index: int in range(4):
				var x: int = 5 + index * 10
				_poly(img, PackedVector2Array([
					Vector2(x, 42), Vector2(x, 12), Vector2(x + 4, 6), Vector2(x + 8, 12), Vector2(x + 8, 42),
				]), WOOD)
				_line(img, Vector2(x + 4, 14), Vector2(x + 4, 40), DARK, 1.0)
			_rect(img, 4, 22, 40, 4, GOLD)
		"building.stone_wall":
			_rect(img, 5, 12, 38, 30, STONE)
			for row: int in range(3):
				var y: int = 12 + row * 10
				_line(img, Vector2(5, y), Vector2(43, y), DARK, 1.5)
				var offset: int = 0 if row % 2 == 0 else 8
				for col: int in range(3):
					var x: int = 5 + offset + col * 16
					if x < 43:
						_line(img, Vector2(x, y), Vector2(x, y + 10), DARK, 1.5)
			_frame(img, 5, 12, 38, 30, DARK, 2)
		"building.reinforced_wall":
			_rect(img, 5, 14, 38, 28, STONE)
			_frame(img, 5, 14, 38, 28, DARK, 2)
			_line(img, Vector2(5, 28), Vector2(43, 28), DARK, 1.5)
			_line(img, Vector2(18, 14), Vector2(18, 28), DARK, 1.5)
			_line(img, Vector2(30, 28), Vector2(30, 42), DARK, 1.5)
			_poly(img, PackedVector2Array([
				Vector2(24, 4), Vector2(35, 9), Vector2(33, 18), Vector2(24, 22),
				Vector2(15, 18), Vector2(13, 9),
			]), GOLD)
			_rect(img, 21, 8, 6, 10, DARK)
		"building.barracks_veteran":
			_draw_building(img, "building.barracks")
			_rect(img, 7, 4, 12, 3, STEEL)
			_rect(img, 34, 4, 7, 3, STEEL)
		"building.barracks_elite":
			_draw_building(img, "building.barracks")
			_rect(img, 7, 4, 12, 3, GOLD)
			_disc(img, 24, 4, 2.6, GOLD)
			_rect(img, 34, 4, 7, 3, GOLD)
		"building.archery_range_veteran":
			_draw_building(img, "building.archery_range")
			_rect(img, 5, 40, 11, 3, STEEL)
			_rect(img, 5, 35, 11, 3, STEEL)
		"building.archery_range_elite":
			_draw_building(img, "building.archery_range")
			_rect(img, 5, 40, 11, 3, GOLD)
			_disc(img, 10, 34, 3.0, GOLD)
		"building.stable_veteran":
			_draw_building(img, "building.stable")
			_rect(img, 33, 39, 11, 3, STEEL)
			_rect(img, 33, 34, 11, 3, STEEL)
		"building.stable_elite":
			_draw_building(img, "building.stable")
			_rect(img, 33, 39, 11, 3, GOLD)
			_disc(img, 38, 33, 3.0, GOLD)
		"building.wooden_gate":
			_rect(img, 8, 10, 32, 32, WOOD)
			_rect(img, 13, 17, 9, 21, WOOD.lightened(0.15))
			_rect(img, 26, 17, 9, 21, WOOD.lightened(0.15))
			_frame(img, 8, 10, 32, 32, DARK, 2)
			_line(img, Vector2(24, 12), Vector2(24, 40), DARK, 2.0)
			_rect(img, 8, 8, 5, 6, WOOD.darkened(0.2))
			_rect(img, 35, 8, 5, 6, WOOD.darkened(0.2))
			_disc(img, 20, 28, 2.2, GOLD)
			_disc(img, 28, 28, 2.2, GOLD)
		"building.stone_gate":
			_rect(img, 6, 12, 36, 30, STONE)
			_frame(img, 6, 12, 36, 30, DARK, 2)
			_rect(img, 7, 8, 6, 6, STONE)
			_rect(img, 20, 8, 8, 6, STONE)
			_rect(img, 35, 8, 6, 6, STONE)
			_poly(img, PackedVector2Array([
				Vector2(16, 42), Vector2(16, 27), Vector2(24, 19), Vector2(32, 27), Vector2(32, 42),
			]), DARK)
			_line(img, Vector2(21, 22), Vector2(21, 42), STEEL, 2.0)
			_line(img, Vector2(24, 20), Vector2(24, 42), STEEL, 1.6)
			_line(img, Vector2(27, 22), Vector2(27, 42), STEEL, 2.0)
		"building.reinforced_gate":
			_rect(img, 5, 13, 38, 29, STONE)
			_frame(img, 5, 13, 38, 29, DARK, 2)
			for crenel: int in range(4):
				_rect(img, 6 + crenel * 10, 8, 6, 6, STONE)
			_poly(img, PackedVector2Array([
				Vector2(15, 42), Vector2(15, 28), Vector2(24, 20), Vector2(33, 28), Vector2(33, 42),
			]), DARK)
			_line(img, Vector2(20, 24), Vector2(20, 42), STEEL, 2.0)
			_line(img, Vector2(24, 21), Vector2(24, 42), STEEL, 1.6)
			_line(img, Vector2(28, 24), Vector2(28, 42), STEEL, 2.0)
			_poly(img, PackedVector2Array([
				Vector2(24, 3), Vector2(29, 7), Vector2(27, 12), Vector2(24, 14),
				Vector2(21, 12), Vector2(19, 7),
			]), GOLD)
		"building.great_gate":
			_rect(img, 4, 15, 40, 27, STONE)
			_frame(img, 4, 15, 40, 27, GOLD, 1.6)
			_poly(img, PackedVector2Array([Vector2(4, 16), Vector2(13, 5), Vector2(22, 16)]), RED)
			_poly(img, PackedVector2Array([Vector2(26, 16), Vector2(35, 5), Vector2(44, 16)]), RED)
			_poly(img, PackedVector2Array([
				Vector2(17, 42), Vector2(17, 29), Vector2(24, 22), Vector2(31, 29), Vector2(31, 42),
			]), DARK)
			_line(img, Vector2(21, 26), Vector2(21, 42), GOLD, 1.8)
			_line(img, Vector2(27, 26), Vector2(27, 42), GOLD, 1.8)
			_disc(img, 24, 13, 3.0, GOLD)
		_:
			if not _draw_roster_building(img, key) and not _draw_expansion_building(img, key):
				_draw_generic(img)


# --- Actions / resources / specializations / stances / tech / generic --------

static func _draw_action(img: Image, key: String) -> void:
	match key:
		"action.build":
			_line(img, Vector2(12, 39), Vector2(33, 16), WOOD, 4.5)
			_poly(img, PackedVector2Array([
				Vector2(26, 8), Vector2(42, 14), Vector2(37, 24), Vector2(22, 18),
			]), STEEL)
		"action.train":
			_poly(img, PackedVector2Array([
				Vector2(10, 30), Vector2(24, 12), Vector2(38, 30), Vector2(35, 42), Vector2(13, 42),
			]), STEEL)
			_rect(img, 18, 24, 12, 6, DARK)
			_rect(img, 35, 8, 4, 12, GOLD)
			_rect(img, 31, 12, 12, 4, GOLD)
		"action.drill":
			_poly(img, PackedVector2Array([
				Vector2(20, 34), Vector2(20, 12), Vector2(24, 5), Vector2(28, 12), Vector2(28, 34),
			]), CREAM)
			_rect(img, 14, 34, 20, 4, GOLD)
			_rect(img, 22, 38, 4, 6, WOOD)
			_poly(img, PackedVector2Array([Vector2(36, 16), Vector2(42, 26), Vector2(36, 36), Vector2(31, 36), Vector2(37, 26), Vector2(31, 16)]), RED)
		"action.specialize":
			_poly(img, PackedVector2Array([
				Vector2(24, 4), Vector2(29, 17), Vector2(43, 18), Vector2(32, 27), Vector2(36, 41),
				Vector2(24, 33), Vector2(12, 41), Vector2(16, 27), Vector2(5, 18), Vector2(19, 17),
			]), GOLD)
			_disc(img, 24, 22, 5.0, CREAM)
		"action.focus":
			_ring(img, 24, 24, 14.0, 3.0, GOLD)
			_ring(img, 24, 24, 5.0, 2.5, CREAM)
			_rect(img, 22, 4, 4, 10, GOLD)
			_rect(img, 22, 34, 4, 10, GOLD)
			_rect(img, 4, 22, 10, 4, GOLD)
			_rect(img, 34, 22, 10, 4, GOLD)
		"action.stop":
			_poly(img, PackedVector2Array([
				Vector2(15, 5), Vector2(33, 5), Vector2(43, 15), Vector2(43, 33), Vector2(33, 43),
				Vector2(15, 43), Vector2(5, 33), Vector2(5, 15),
			]), RED)
			_rect(img, 13, 21, 22, 6, CREAM)
		"action.research":
			_poly(img, PackedVector2Array([
				Vector2(9, 10), Vector2(24, 13), Vector2(39, 10), Vector2(39, 37), Vector2(24, 40),
				Vector2(9, 37),
			]), CREAM)
			_line(img, Vector2(24, 13), Vector2(24, 40), SLATE, 2.0)
			_line(img, Vector2(13, 18), Vector2(21, 19), SLATE, 2.0)
			_line(img, Vector2(13, 24), Vector2(21, 25), SLATE, 2.0)
			_line(img, Vector2(27, 19), Vector2(35, 18), SLATE, 2.0)
			_line(img, Vector2(27, 25), Vector2(35, 24), SLATE, 2.0)
		"action.upgrade":
			_poly(img, PackedVector2Array([Vector2(24, 5), Vector2(41, 24), Vector2(31, 24), Vector2(31, 36), Vector2(17, 36), Vector2(17, 24), Vector2(7, 24)]), GOLD)
			_rect(img, 9, 38, 30, 5, STEEL)
		"action.upgrade_gate":
			# Stone gatehouse: twin towers, arched opening and raised portcullis.
			_rect(img, 6, 14, 11, 28, STONE)
			_rect(img, 31, 14, 11, 28, STONE)
			_rect(img, 6, 10, 11, 5, STEEL)
			_rect(img, 31, 10, 11, 5, STEEL)
			_poly(img, PackedVector2Array([
				Vector2(17, 20), Vector2(24, 14), Vector2(31, 20), Vector2(31, 42), Vector2(17, 42),
			]), SLATE)
			_frame(img, 17, 22, 14, 20, WOOD, 2)
			_rect(img, 23, 24, 2, 16, STEEL)
			_rect(img, 19, 28, 10, 2, STEEL)
			_rect(img, 19, 35, 10, 2, STEEL)
			_poly(img, PackedVector2Array([Vector2(24, 3), Vector2(30, 10), Vector2(18, 10)]), GOLD)
		"action.upgrade_tower":
			# Crenellated watchtower with arrow slit and a gold chevron.
			_poly(img, PackedVector2Array([Vector2(13, 42), Vector2(16, 16), Vector2(32, 16), Vector2(35, 42)]), STONE)
			_rect(img, 11, 5, 7, 12, STEEL)
			_rect(img, 20, 5, 8, 12, STEEL)
			_rect(img, 30, 5, 7, 12, STEEL)
			_rect(img, 13, 16, 22, 4, SLATE)
			_rect(img, 22, 23, 4, 10, DARK)
			_poly(img, PackedVector2Array([Vector2(24, 45), Vector2(31, 38), Vector2(27, 38), Vector2(27, 31), Vector2(21, 31), Vector2(21, 38), Vector2(17, 38)]), GOLD)
		"action.recall_hero":
			# Fallen hero's helm rising from a Town Center gate with a recall arrow.
			_poly(img, PackedVector2Array([Vector2(24, 5), Vector2(37, 16), Vector2(37, 27), Vector2(24, 31), Vector2(11, 27), Vector2(11, 16)]), STEEL)
			_rect(img, 20, 9, 8, 16, CREAM)
			_rect(img, 17, 24, 14, 4, GOLD)
			_rect(img, 7, 33, 34, 5, STONE)
			_rect(img, 11, 38, 8, 5, STONE)
			_rect(img, 29, 38, 8, 5, STONE)
			_poly(img, PackedVector2Array([Vector2(24, 44), Vector2(30, 36), Vector2(26, 36), Vector2(26, 31), Vector2(22, 31), Vector2(22, 36), Vector2(18, 36)]), GOLD)
		"action.hero":
			# Armoured hero helm with a gold crest.
			_poly(img, PackedVector2Array([Vector2(24, 6), Vector2(37, 16), Vector2(37, 30), Vector2(24, 38), Vector2(11, 30), Vector2(11, 16)]), STEEL)
			_rect(img, 19, 14, 10, 17, CREAM)
			_rect(img, 21, 19, 3, 6, DARK)
			_rect(img, 26, 19, 3, 6, DARK)
			_rect(img, 16, 31, 16, 4, GOLD)
			_poly(img, PackedVector2Array([Vector2(24, 2), Vector2(30, 10), Vector2(18, 10)]), RED)
		"action.plant":
			# Hand-planted sapling in a soil mound with fresh green leaves.
			_rect(img, 8, 39, 32, 5, WOOD)
			_rect(img, 11, 37, 26, 3, FOREST)
			_rect(img, 22, 20, 4, 19, STEEL)
			_poly(img, PackedVector2Array([Vector2(22, 29), Vector2(10, 25), Vector2(8, 16), Vector2(18, 18), Vector2(24, 25)]), FOREST)
			_poly(img, PackedVector2Array([Vector2(26, 25), Vector2(33, 14), Vector2(42, 13), Vector2(40, 22), Vector2(28, 29)]), FOREST)
			_poly(img, PackedVector2Array([Vector2(24, 17), Vector2(19, 9), Vector2(25, 6), Vector2(30, 12), Vector2(28, 19)]), YELLOW)
			_line(img, Vector2(24, 27), Vector2(17, 19), FOREST, 2.0)
			_line(img, Vector2(24, 24), Vector2(36, 18), GOLD, 2.0)
		"ability.warhorse":
			# Horse head silhouette with rein and gold mane.
			_poly(img, PackedVector2Array([Vector2(13, 42), Vector2(16, 24), Vector2(24, 12), Vector2(26, 4), Vector2(32, 8), Vector2(36, 18), Vector2(31, 27), Vector2(25, 27), Vector2(25, 42)]), WOOD)
			_poly(img, PackedVector2Array([Vector2(26, 4), Vector2(32, 8), Vector2(29, 16), Vector2(24, 12)]), GOLD)
			_disc(img, 31.0, 15.0, 1.8, DARK)
			_line(img, Vector2(16, 28), Vector2(30, 34), RED, 2.5)
		"ability.mend_allies":
			# Healing pulse: cream cross inside a green ring with gold sparkles.
			_ring(img, 24, 24, 18.0, 3.5, FOREST)
			_rect(img, 20, 11, 8, 26, CREAM)
			_rect(img, 11, 20, 26, 8, CREAM)
			_disc(img, 24.0, 24.0, 4.0, FOREST)
			_disc(img, 39.0, 10.0, 2.5, YELLOW)
			_disc(img, 9.0, 38.0, 2.5, YELLOW)
		"ability.call_retinue":
			# War banner with two soldier pips marching beneath it.
			_rect(img, 21, 5, 4, 38, WOOD)
			_poly(img, PackedVector2Array([Vector2(25, 7), Vector2(42, 13), Vector2(25, 22)]), RED)
			_disc(img, 13.0, 34.0, 4.0, STEEL)
			_rect(img, 9, 38, 8, 7, STEEL)
			_disc(img, 35.0, 34.0, 4.0, CREAM)
			_rect(img, 31, 38, 8, 7, CREAM)
		"ability.dawn_benediction":
			# Rising sun over a gold halo (Aurelith nation skill).
			_ring(img, 24, 26, 15.0, 3.0, GOLD)
			_poly(img, PackedVector2Array([Vector2(24, 13), Vector2(33, 30), Vector2(28, 30), Vector2(28, 38), Vector2(20, 38), Vector2(20, 30), Vector2(15, 30)]), YELLOW)
			_rect(img, 8, 40, 32, 4, CREAM)
			_disc(img, 24.0, 24.0, 4.5, ORANGE)
		"ability.sandstorm":
			# Swirling desert vortex with two dust arcs (Dunescar nation skill).
			_disc(img, 24, 26, 14.0, ORANGE)
			_ring(img, 24, 26, 9.0, 3.0, YELLOW)
			_ring(img, 24, 26, 3.5, 2.5, WOOD)
			_line(img, Vector2(6, 14), Vector2(30, 10), CREAM, 3.0)
			_line(img, Vector2(20, 42), Vector2(42, 36), CREAM, 3.0)
		"ability.iron_oath":
			# Iron tower shield bound by an oath band (Ironvale nation skill).
			_poly(img, PackedVector2Array([Vector2(24, 5), Vector2(40, 11), Vector2(38, 30), Vector2(24, 43), Vector2(10, 30), Vector2(8, 11)]), STEEL)
			_frame(img, 18, 9, 12, 30, SLATE, 2)
			_rect(img, 11, 21, 26, 6, GOLD)
			_disc(img, 24.0, 24.0, 3.5, CREAM)
		"ability.hawkeye_volley":
			# Drawn bow with three gold arrows fanning (Thornwood nation skill).
			_ring(img, 20, 24, 15.0, 3.5, WOOD)
			_line(img, Vector2(20, 9), Vector2(20, 39), CREAM, 2.0)
			_line(img, Vector2(12, 24), Vector2(44, 24), GOLD, 3.0)
			_line(img, Vector2(14, 18), Vector2(40, 12), GOLD, 2.5)
			_line(img, Vector2(14, 30), Vector2(40, 36), GOLD, 2.5)
			_poly(img, PackedVector2Array([Vector2(45, 24), Vector2(38, 20), Vector2(38, 28)]), GOLD)
		"action.hud_toggle":
			_poly(img, PackedVector2Array([
				Vector2(5, 24), Vector2(12, 15), Vector2(24, 11), Vector2(36, 15), Vector2(43, 24),
				Vector2(36, 33), Vector2(24, 37), Vector2(12, 33),
			]), CREAM)
			_disc(img, 24, 24, 8.5, BLUE)
			_disc(img, 24, 24, 4.0, DARK)
			_disc(img, 21.0, 21.0, 1.8, CREAM)
			_ring(img, 24, 24, 8.5, 1.5, GOLD)
		"action.log":
			_rect(img, 10, 9, 28, 30, CREAM)
			_rect(img, 14, 15, 5, 4, GOLD)
			_rect(img, 22, 15, 12, 4, SLATE)
			_rect(img, 14, 23, 5, 4, GOLD)
			_rect(img, 22, 23, 12, 4, SLATE)
			_rect(img, 14, 31, 5, 4, GOLD)
			_rect(img, 22, 31, 12, 4, SLATE)
		"action.help":
			_ring(img, 24, 24, 17.0, 3.5, GOLD)
			_poly(img, PackedVector2Array([
				Vector2(18, 15), Vector2(24, 10), Vector2(31, 15), Vector2(31, 21),
				Vector2(24, 27), Vector2(24, 30), Vector2(20, 30), Vector2(20, 25),
				Vector2(27, 20), Vector2(27, 17), Vector2(24, 15), Vector2(21, 17),
			]), CREAM)
			_disc(img, 23.0, 37.0, 3.2, CREAM)
		"action.prev":
			_line(img, Vector2(31, 10), Vector2(16, 24), CREAM, 5.0)
			_line(img, Vector2(16, 24), Vector2(31, 38), CREAM, 5.0)
		"action.next":
			_line(img, Vector2(17, 10), Vector2(32, 24), CREAM, 5.0)
			_line(img, Vector2(32, 24), Vector2(17, 38), CREAM, 5.0)
		"action.close":
			_line(img, Vector2(13, 13), Vector2(35, 35), RED, 5.0)
			_line(img, Vector2(35, 13), Vector2(13, 35), RED, 5.0)
		"action.lock":
			_ring(img, 24, 18, 9.0, 4.0, STEEL)
			_rect(img, 11, 22, 26, 20, GOLD)
			_rect(img, 21, 29, 6, 9, DARK)
		"action.chat":
			_poly(img, PackedVector2Array([Vector2(15, 30), Vector2(12, 42), Vector2(25, 32)]), CREAM)
			_rect(img, 7, 8, 34, 25, CREAM)
			_frame(img, 7, 8, 34, 25, DARK, 2)
			_disc(img, 16.0, 20.5, 3.0, SLATE)
			_disc(img, 24.0, 20.5, 3.0, SLATE)
			_disc(img, 32.0, 20.5, 3.0, SLATE)
		"action.menu":
			_rect(img, 8, 12, 32, 5, CREAM)
			_rect(img, 8, 22, 32, 5, CREAM)
			_rect(img, 8, 32, 32, 5, CREAM)
			_rect(img, 6, 11, 4, 7, GOLD)
			_rect(img, 6, 21, 4, 7, GOLD)
			_rect(img, 6, 31, 4, 7, GOLD)
		_:
			_draw_generic(img)


static func _draw_resource(img: Image, key: String) -> void:
	match key:
		"resource.wood":
			# Bright crossed logs + green sprout: unmistakable warm-orange wood.
			var bark_light := Color("#f0a041")
			var bark_mid := Color("#d07625")
			var bark_dark := Color("#8c431a")
			var cut_face := Color("#ffe7b4")
			var cut_ring := Color("#b56a26")
			# Back log (top-left to right), large pale end face on the left.
			_rect(img, 10, 10, 29, 13, bark_mid)
			_rect(img, 12, 11, 25, 4, bark_light)
			_rect(img, 12, 19, 25, 3, bark_dark)
			_disc(img, 10, 16, 8.0, cut_face)
			_ring(img, 10, 16, 8.0, 2.2, bark_dark)
			_ring(img, 10, 16, 4.4, 1.6, cut_ring)
			_disc(img, 10, 16, 1.8, bark_dark)
			# Front log offset lower-right, end face on the right.
			_rect(img, 8, 27, 29, 13, bark_light)
			_rect(img, 10, 28, 25, 4, Color("#ffc45f"))
			_rect(img, 10, 36, 25, 3, bark_mid)
			_disc(img, 37, 33, 8.0, cut_face)
			_ring(img, 37, 33, 8.0, 2.2, bark_dark)
			_ring(img, 37, 33, 4.4, 1.6, cut_ring)
			_disc(img, 37, 33, 1.8, bark_dark)
			# Fresh green leaf sprout on top: colour + shape cue.
			_poly(img, PackedVector2Array([
				Vector2(31, 12), Vector2(35, 3), Vector2(45, 4), Vector2(42, 13), Vector2(35, 16),
			]), Color("#53b84a"))
			_line(img, Vector2(34, 15), Vector2(40, 8), Color("#b8ef8f"), 2.0)
		"resource.stone":
			# Cool blue-grey faceted boulders with sharp angular silhouettes.
			var slate_mid := Color("#7d95ab")
			var slate_light := Color("#c6dcec")
			var slate_bright := Color("#eef7ff")
			var slate_dark := Color("#42586b")
			_poly(img, PackedVector2Array([
				Vector2(4, 40), Vector2(9, 25), Vector2(20, 11), Vector2(31, 16),
				Vector2(41, 29), Vector2(36, 42), Vector2(10, 42),
			]), slate_mid)
			_poly(img, PackedVector2Array([
				Vector2(20, 11), Vector2(31, 16), Vector2(25, 25), Vector2(12, 24), Vector2(17, 16),
			]), slate_light)
			_poly(img, PackedVector2Array([
				Vector2(25, 25), Vector2(31, 16), Vector2(41, 29), Vector2(36, 42), Vector2(27, 36),
			]), slate_dark)
			_poly(img, PackedVector2Array([
				Vector2(12, 24), Vector2(25, 25), Vector2(27, 36), Vector2(10, 42), Vector2(4, 40), Vector2(9, 25),
			]), Color("#60798f"))
			_poly(img, PackedVector2Array([
				Vector2(20, 11), Vector2(24, 14), Vector2(18, 20), Vector2(15, 17),
			]), slate_bright)
			# Small secondary rock on the right.
			_poly(img, PackedVector2Array([
				Vector2(31, 42), Vector2(35, 32), Vector2(44, 34), Vector2(46, 42),
			]), Color("#93adc3"))
			_poly(img, PackedVector2Array([
				Vector2(35, 32), Vector2(44, 34), Vector2(40, 37), Vector2(36, 36),
			]), slate_light)
			_line(img, Vector2(25, 25), Vector2(27, 36), slate_dark, 2.0)
			_line(img, Vector2(12, 24), Vector2(10, 42), slate_dark, 2.0)
		"resource.gold":
			# Bright double coin stack with bold shine and white-gold sparkle.
			var gold_bright := Color("#ffe45c")
			var gold_mid := Color("#ffc82e")
			var gold_deep := Color("#b97812")
			var gold_shine := Color("#fff6b8")
			_disc(img, 31, 17, 12.5, gold_mid)
			_ring(img, 31, 17, 12.5, 2.6, gold_deep)
			_ring(img, 31, 17, 7.5, 1.6, gold_bright)
			_disc(img, 21, 29, 15.5, gold_deep)
			_disc(img, 21, 29, 13.0, gold_mid)
			_ring(img, 21, 29, 13.0, 2.2, gold_bright)
			_poly(img, PackedVector2Array([
				Vector2(21, 18), Vector2(24.5, 25), Vector2(32, 25.5), Vector2(26, 30),
				Vector2(28, 37.5), Vector2(21, 33.5), Vector2(14, 37.5), Vector2(16, 30),
				Vector2(10, 25.5), Vector2(17.5, 25),
			]), gold_shine)
			_disc(img, 21, 28.5, 2.2, Color("#fffdf0"))
			_line(img, Vector2(33, 11), Vector2(37, 8), gold_shine, 2.6)
			_line(img, Vector2(35, 15), Vector2(40, 14), gold_shine, 2.0)
		"resource.population":
			_disc(img, 24, 15, 8.0, CREAM)
			_poly(img, PackedVector2Array([
				Vector2(9, 42), Vector2(12, 30), Vector2(24, 25), Vector2(36, 30), Vector2(39, 42),
			]), BLUE)
			_rect(img, 21, 26, 6, 16, GOLD)
		_:
			if not _draw_food_resource(img, key):
				_draw_generic(img)


static func _draw_specialization(img: Image, key: String) -> void:
	match key:
		"specialization.worker.farmer":
			for index: int in range(3):
				var x: int = 14 + index * 10
				_line(img, Vector2(24, 42), Vector2(x, 12), GOLD, 3.0)
				_disc(img, x, 11, 4.5, YELLOW)
			_rect(img, 15, 34, 18, 5, FOREST)
		"specialization.worker.miner":
			_line(img, Vector2(12, 40), Vector2(32, 14), WOOD, 4.5)
			_line(img, Vector2(22, 12), Vector2(41, 18), STEEL, 5.0)
			_poly(img, PackedVector2Array([
				Vector2(8, 40), Vector2(16, 32), Vector2(24, 38), Vector2(20, 44), Vector2(10, 44),
			]), STONE)
			_disc(img, 35, 36, 5.0, GOLD)
		"specialization.worker.builder":
			_line(img, Vector2(13, 38), Vector2(32, 14), WOOD, 4.5)
			_poly(img, PackedVector2Array([
				Vector2(25, 8), Vector2(42, 13), Vector2(38, 23), Vector2(22, 17),
			]), STEEL)
			_rect(img, 8, 36, 13, 7, RED)
			_rect(img, 23, 36, 13, 7, STONE)
			_rect(img, 15, 30, 13, 6, GOLD)
		_:
			_draw_generic(img)


static func _draw_stance(img: Image, key: String) -> void:
	match key:
		"stance.aggressive":
			_line(img, Vector2(9, 39), Vector2(37, 11), CREAM, 3.5)
			_line(img, Vector2(39, 39), Vector2(11, 11), CREAM, 3.5)
			_rect(img, 8, 36, 9, 4, GOLD)
			_rect(img, 31, 36, 9, 4, GOLD)
			_tri(img, Vector2(24, 4), Vector2(31, 12), Vector2(17, 12), RED)
		"stance.defend":
			_poly(img, PackedVector2Array([
				Vector2(24, 6), Vector2(39, 12), Vector2(37, 30), Vector2(24, 42),
				Vector2(11, 30), Vector2(9, 12),
			]), BLUE)
			_frame(img, 13, 13, 22, 22, GOLD, 2)
			_rect(img, 22, 14, 4, 18, CREAM)
		"stance.patrol":
			_bow_arc(img, Vector2(24, 24), 14.0, -2.6, -0.4, GOLD, 3.5)
			_bow_arc(img, Vector2(24, 24), 14.0, 0.5, 2.7, GOLD, 3.5)
			_tri(img, Vector2(38, 14), Vector2(31, 12), Vector2(35, 20), CREAM)
			_tri(img, Vector2(10, 34), Vector2(17, 36), Vector2(13, 28), CREAM)
			_disc(img, 24, 24, 4.0, CREAM)
		_:
			_draw_generic(img)


static func _draw_worker_role(img: Image, key: String) -> void:
	# Distinct role glyphs for the registry `worker.*` ids (specializations use
	# `specialization.worker.*`). Each carries a small trade badge in the corner.
	match key:
		"worker.farmer":
			_line(img, Vector2(24, 42), Vector2(15, 12), GOLD, 3.0)
			_line(img, Vector2(24, 42), Vector2(24, 8), GOLD, 3.0)
			_line(img, Vector2(24, 42), Vector2(33, 12), GOLD, 3.0)
			_disc(img, 15, 11, 4.0, YELLOW)
			_disc(img, 24, 7, 4.0, YELLOW)
			_disc(img, 33, 11, 4.0, YELLOW)
			_rect(img, 12, 34, 24, 6, FOREST)
			_frame(img, 35, 34, 9, 9, FOREST, 2)
		"worker.miner":
			_line(img, Vector2(8, 42), Vector2(31, 10), WOOD, 4.0)
			_line(img, Vector2(17, 8), Vector2(43, 16), STEEL, 4.5)
			_poly(img, PackedVector2Array([
				Vector2(6, 38), Vector2(15, 29), Vector2(25, 34), Vector2(22, 43), Vector2(8, 44),
			]), STONE)
			_disc(img, 36, 32, 4.5, GOLD)
			_frame(img, 35, 34, 9, 9, GOLD, 2)
		"worker.builder":
			_line(img, Vector2(12, 40), Vector2(31, 13), WOOD, 4.0)
			_poly(img, PackedVector2Array([
				Vector2(24, 7), Vector2(42, 12), Vector2(38, 22), Vector2(21, 16),
			]), STEEL)
			_rect(img, 7, 36, 14, 7, RED)
			_rect(img, 22, 36, 13, 7, STONE)
			_frame(img, 35, 34, 9, 9, RED, 2)
		"worker.lumberjack":
			_line(img, Vector2(10, 42), Vector2(28, 12), WOOD, 4.0)
			_poly(img, PackedVector2Array([
				Vector2(20, 6), Vector2(42, 10), Vector2(40, 24), Vector2(26, 20),
			]), STEEL)
			_rect(img, 8, 32, 24, 8, WOOD)
			_rect(img, 8, 32, 4, 8, CREAM)
			_frame(img, 35, 34, 9, 9, WOOD, 2)
		"worker.fisherman":
			_poly(img, PackedVector2Array([
				Vector2(7, 24), Vector2(21, 12), Vector2(35, 24), Vector2(21, 36),
			]), TEAL)
			_tri(img, Vector2(41, 24), Vector2(32, 14), Vector2(32, 34), TEAL)
			_disc(img, 16, 22, 2.2, DARK)
			_line(img, Vector2(10, 39), Vector2(38, 39), STEEL, 2.5)
			_frame(img, 35, 34, 9, 9, TEAL, 2)
		"worker.trader":
			_disc(img, 24, 24, 15.0, GOLD)
			_ring(img, 24, 24, 15.0, 2.5, WOOD)
			_rect(img, 21, 14, 6, 20, DARK)
			_rect(img, 15, 21, 18, 6, DARK)
			_frame(img, 35, 34, 9, 9, BLUE, 2)
		"worker.scholar":
			_rect(img, 8, 10, 32, 28, CREAM)
			_rect(img, 8, 10, 5, 28, PURPLE)
			_line(img, Vector2(16, 18), Vector2(34, 18), SLATE, 2.4)
			_line(img, Vector2(16, 25), Vector2(34, 25), SLATE, 2.4)
			_line(img, Vector2(16, 32), Vector2(28, 32), SLATE, 2.4)
			_frame(img, 35, 34, 9, 9, PURPLE, 2)
		_:
			_disc(img, 24, 20, 9.0, STEEL)
			_rect(img, 12, 30, 24, 12, BLUE)
			_frame(img, 35, 34, 9, 9, GOLD, 2)


static func _draw_age(img: Image, key: String) -> void:
	match key:
		"age.outpost":
			_poly(img, PackedVector2Array([Vector2(6, 38), Vector2(24, 10), Vector2(42, 38)]), WOOD)
			_poly(img, PackedVector2Array([Vector2(24, 10), Vector2(42, 38), Vector2(24, 38)]), WOOD.darkened(0.18))
			_tri(img, Vector2(24, 40), Vector2(31, 24), Vector2(17, 24), DARK)
			_line(img, Vector2(24, 10), Vector2(24, 4), GOLD, 2.4)
			_tri(img, Vector2(24, 4), Vector2(37, 7), Vector2(24, 10), BLUE)
			_line(img, Vector2(6, 40), Vector2(42, 40), GOLD, 3.0)
		"age.feudal":
			_rect(img, 14, 15, 20, 26, STONE)
			_rect(img, 12, 11, 6, 8, STONE)
			_rect(img, 21, 11, 6, 8, STONE)
			_rect(img, 30, 11, 6, 8, STONE)
			_rect(img, 20, 28, 8, 13, DARK)
			_rect(img, 8, 39, 32, 4, SLATE)
			_line(img, Vector2(24, 11), Vector2(24, 4), GOLD, 2.2)
			_tri(img, Vector2(24, 4), Vector2(38, 8), Vector2(24, 11), RED)
			_frame(img, 14, 15, 20, 26, GOLD, 2)
		"age.castle":
			_rect(img, 10, 18, 28, 23, STONE)
			_rect(img, 6, 12, 9, 29, STONE)
			_rect(img, 33, 12, 9, 29, STONE)
			_rect(img, 6, 9, 4, 5, STONE)
			_rect(img, 26, 9, 4, 5, STONE)
			_rect(img, 36, 9, 4, 5, STONE)
			_rect(img, 20, 27, 8, 14, DARK)
			_rect(img, 11, 6, 5, 7, STONE)
			_rect(img, 32, 6, 5, 7, STONE)
			_frame(img, 10, 18, 28, 23, GOLD, 2)
			_frame(img, 6, 12, 9, 29, GOLD, 2)
			_frame(img, 33, 12, 9, 29, GOLD, 2)
		"age.imperial":
			_poly(img, PackedVector2Array([
				Vector2(7, 36), Vector2(10, 15), Vector2(19, 25), Vector2(24, 9),
				Vector2(29, 25), Vector2(38, 15), Vector2(41, 36),
			]), GOLD)
			_rect(img, 7, 36, 34, 6, PURPLE)
			_frame(img, 7, 36, 34, 6, CREAM, 2)
			_disc(img, 24, 15, 3.4, RED)
			_disc(img, 11, 20, 2.6, BLUE)
			_disc(img, 37, 20, 2.6, BLUE)
			_rect(img, 20, 29, 8, 5, CREAM)
		_:
			_disc(img, 24, 24, 15.0, GOLD)
			_ring(img, 24, 24, 15.0, 2.5, DARK)
			_poly(img, PackedVector2Array([
				Vector2(13, 29), Vector2(15, 17), Vector2(21, 23), Vector2(24, 13),
				Vector2(27, 23), Vector2(33, 17), Vector2(35, 29),
			]), DARK)


const TECH_ORDER: Array[String] = [
	"tech.agriculture", "tech.bronze_weapons", "tech.fletching", "tech.husbandry",
	"tech.masonry", "tech.toolmaking", "tech.iron_weapons", "tech.bodkin_arrow",
	"tech.scale_armor", "tech.conscription", "tech.castle_engineering", "tech.veteran_arms",
	"tech.volley_tactics", "tech.imperial_guard", "tech.imperial_logistics", "tech.chain_mail",
	"tech.hunting_tactics", "tech.arms_mastery", "tech.engineering_corps", "tech.imperial_administration",
]


static func _draw_tech(img: Image, key: String) -> void:
	# Deterministic per-tech emblem. Known techs use their authored index so
	# every technology gets a unique accent/frame/pip/motif combination; future
	# unknown tech ids fall back to a hash-derived combination.
	var variant: int = TECH_ORDER.find(key)
	if variant < 0:
		variant = absi(key.hash())
	var accents: Array[Color] = [GOLD, BLUE, RED, FOREST, PURPLE, TEAL]
	var accent: Color = accents[variant % accents.size()]
	var shape: int = (variant / accents.size()) % 4
	var pips: int = 1 + (variant / 24) % 4
	var motif: int = (variant / 96) % 2
	match shape:
		0:
			_disc(img, 24, 24, 17.0, DARK)
			_ring(img, 24, 24, 17.0, 3.0, accent)
			_disc(img, 24, 24, 8.0, CREAM)
		1:
			_poly(img, PackedVector2Array([Vector2(24, 5), Vector2(43, 24), Vector2(24, 43), Vector2(5, 24)]), DARK)
			_frame(img, 8, 8, 32, 32, accent, 3)
			_ring(img, 24, 24, 8.0, 3.0, CREAM)
		2:
			_poly(img, PackedVector2Array([Vector2(24, 4), Vector2(43, 40), Vector2(5, 40)]), DARK)
			_frame(img, 14, 22, 20, 14, accent, 3)
			_disc(img, 24, 29, 4.0, CREAM)
		_:
			_rect(img, 7, 7, 34, 34, DARK)
			_frame(img, 7, 7, 34, 34, accent, 3)
			_rect(img, 12, 22, 24, 4, CREAM)
	if motif == 1:
		_disc(img, 24, 15, 3.2, accent)
		_disc(img, 24, 15, 1.5, CREAM)
	else:
		_line(img, Vector2(15, 10), Vector2(33, 10), accent, 2.4)
		_line(img, Vector2(15, 36), Vector2(33, 36), accent, 2.4)
	for index: int in range(pips):
		var px: int = 11 + index * 7
		_rect(img, px, 40, 5, 4, accent)


static func _draw_expansion_unit(img: Image, key: String) -> bool:
	match key:
		"unit.hunter":
			_bow_arc(img, Vector2(18, 25), 16.0, -1.1, 1.1, WOOD, 3.4)
			_line(img, Vector2(24, 8), Vector2(24, 42), CREAM, 1.5)
			_poly(img, PackedVector2Array([Vector2(36, 10), Vector2(44, 18), Vector2(38, 20)]), STEEL)
			_tri(img, Vector2(15, 10), Vector2(25, 10), Vector2(20, 3), FOREST)
			_rect(img, 13, 34, 22, 4, GOLD)
		"unit.axeman":
			_line(img, Vector2(10, 42), Vector2(34, 10), WOOD, 4.0)
			_poly(img, PackedVector2Array([
				Vector2(26, 8), Vector2(42, 4), Vector2(44, 19), Vector2(33, 22),
			]), STEEL)
			_poly(img, PackedVector2Array([
				Vector2(24, 12), Vector2(32, 18), Vector2(26, 24),
			]), CREAM)
			_rect(img, 12, 34, 24, 4, RED)
		"unit.outrider":
			_poly(img, PackedVector2Array([
				Vector2(8, 34), Vector2(16, 24), Vector2(32, 24), Vector2(42, 32),
				Vector2(40, 40), Vector2(30, 38), Vector2(28, 43), Vector2(22, 43),
				Vector2(20, 38), Vector2(12, 40),
			]), WOOD)
			_disc(img, 36, 22, 5.0, WOOD)
			_line(img, Vector2(8, 14), Vector2(42, 8), STEEL, 2.4)
			_tri(img, Vector2(44, 7), Vector2(35, 6), Vector2(37, 12), GOLD)
			_rect(img, 14, 26, 12, 5, RED)
		"unit.foot_knight":
			_poly(img, PackedVector2Array([
				Vector2(15, 12), Vector2(25, 12), Vector2(27, 26), Vector2(24, 38),
				Vector2(16, 38), Vector2(13, 26),
			]), STEEL)
			_rect(img, 18, 4, 4, 9, GOLD)
			_poly(img, PackedVector2Array([
				Vector2(27, 16), Vector2(42, 16), Vector2(42, 34), Vector2(34, 42),
				Vector2(27, 34),
			]), BLUE)
			_frame(img, 27, 16, 15, 26, GOLD, 2)
		"unit.templar":
			_poly(img, PackedVector2Array([
				Vector2(24, 8), Vector2(37, 16), Vector2(35, 35), Vector2(24, 43),
				Vector2(13, 35), Vector2(11, 16),
			]), CREAM)
			_rect(img, 22, 14, 4, 22, RED)
			_rect(img, 15, 21, 18, 4, RED)
			_disc(img, 24, 11, 5.5, STEEL)
			_frame(img, 22, 14, 4, 22, CREAM, 1)
			_line(img, Vector2(6, 38), Vector2(38, 8), STEEL, 2.2)
		"unit.cataphract":
			_poly(img, PackedVector2Array([
				Vector2(6, 34), Vector2(15, 22), Vector2(34, 22), Vector2(43, 31),
				Vector2(40, 40), Vector2(29, 38), Vector2(27, 43), Vector2(21, 43),
				Vector2(19, 38), Vector2(10, 40),
			]), STEEL)
			_poly(img, PackedVector2Array([
				Vector2(12, 28), Vector2(34, 28), Vector2(36, 35), Vector2(10, 35),
			]), GOLD)
			_disc(img, 36, 20, 4.5, STEEL)
			_line(img, Vector2(7, 12), Vector2(44, 12), WOOD, 2.6)
			_tri(img, Vector2(46, 12), Vector2(37, 8), Vector2(37, 16), CREAM)
		"unit.monk":
			_poly(img, PackedVector2Array([
				Vector2(24, 12), Vector2(36, 26), Vector2(36, 42), Vector2(12, 42),
				Vector2(12, 26),
			]), WOOD)
			_disc(img, 24, 12, 6.5, CREAM)
			_ring(img, 24, 12, 10.0, 2.2, GOLD)
			_line(img, Vector2(24, 22), Vector2(24, 38), GOLD, 2.0)
			_line(img, Vector2(18, 29), Vector2(30, 29), GOLD, 2.0)
		"unit.war_priest":
			_poly(img, PackedVector2Array([
				Vector2(24, 10), Vector2(38, 26), Vector2(36, 42), Vector2(12, 42),
				Vector2(10, 26),
			]), PURPLE)
			_disc(img, 24, 11, 6.0, CREAM)
			_line(img, Vector2(24, 22), Vector2(24, 38), GOLD, 2.2)
			_line(img, Vector2(17, 27), Vector2(31, 27), GOLD, 2.2)
			_line(img, Vector2(36, 40), Vector2(41, 6), WOOD, 2.6)
			_disc(img, 42, 6, 3.2, YELLOW)
			_ring(img, 24, 11, 9.0, 1.6, GOLD)
		"unit.scorpion":
			_rect(img, 8, 28, 32, 6, WOOD)
			_rect(img, 12, 34, 5, 10, WOOD)
			_rect(img, 31, 34, 5, 10, WOOD)
			_line(img, Vector2(10, 20), Vector2(38, 20), STEEL, 3.0)
			_line(img, Vector2(12, 20), Vector2(20, 28), WOOD, 2.4)
			_line(img, Vector2(36, 20), Vector2(28, 28), WOOD, 2.4)
			_line(img, Vector2(6, 20), Vector2(44, 20), CREAM, 1.8)
			_tri(img, Vector2(46, 20), Vector2(38, 16), Vector2(38, 24), GOLD)
		"unit.bombard":
			_poly(img, PackedVector2Array([
				Vector2(6, 24), Vector2(30, 18), Vector2(33, 26), Vector2(10, 32),
			]), DARK)
			_ring(img, 34, 20, 6.0, 3.0, STEEL)
			_disc(img, 36, 20, 2.2, ORANGE)
			_disc(img, 14, 38, 6.0, WOOD)
			_disc(img, 14, 38, 2.0, GOLD)
			_disc(img, 34, 38, 6.0, WOOD)
			_disc(img, 34, 38, 2.0, GOLD)
			_rect(img, 20, 26, 4, 10, WOOD)
		"unit.assassin":
			_poly(img, PackedVector2Array([
				Vector2(24, 6), Vector2(35, 16), Vector2(34, 38), Vector2(24, 43),
				Vector2(14, 38), Vector2(13, 16),
			]), DARK)
			_rect(img, 18, 19, 4, 2, RED)
			_rect(img, 26, 19, 4, 2, RED)
			_line(img, Vector2(8, 38), Vector2(24, 22), STEEL, 2.4)
			_line(img, Vector2(40, 38), Vector2(24, 22), STEEL, 2.4)
			_rect(img, 24, 32, 9, 3, PURPLE)
		"unit.archmage":
			_tri(img, Vector2(24, 3), Vector2(40, 24), Vector2(8, 24), BLUE)
			_rect(img, 9, 24, 30, 4, GOLD)
			_disc(img, 24, 16, 3.5, YELLOW)
			_disc(img, 24, 20, 5.0, CREAM)
			_poly(img, PackedVector2Array([
				Vector2(16, 28), Vector2(32, 28), Vector2(36, 42), Vector2(12, 42),
			]), BLUE)
			_line(img, Vector2(40, 40), Vector2(43, 10), WOOD, 2.6)
			_disc(img, 43, 8, 4.0, TEAL)
			_ring(img, 43, 8, 5.5, 1.5, CREAM)
		"unit.dragoon":
			_poly(img, PackedVector2Array([
				Vector2(7, 36), Vector2(15, 25), Vector2(32, 25), Vector2(41, 33),
				Vector2(38, 40), Vector2(29, 38), Vector2(27, 43), Vector2(21, 43),
				Vector2(19, 38), Vector2(11, 41),
			]), WOOD)
			_disc(img, 35, 23, 4.5, WOOD)
			_rect(img, 22, 12, 5, 18, STEEL)
			_rect(img, 20, 8, 9, 5, DARK)
			_disc(img, 25, 8, 2.0, ORANGE)
			_rect(img, 12, 28, 10, 4, GOLD)
		"unit.legionnaire":
			_line(img, Vector2(10, 42), Vector2(36, 8), WOOD, 3.2)
			_tri(img, Vector2(39, 4), Vector2(31, 12), Vector2(39, 14), STEEL)
			_rect(img, 12, 16, 20, 26, RED)
			_frame(img, 12, 16, 20, 26, GOLD, 2)
			_rect(img, 20, 24, 4, 12, GOLD)
			_rect(img, 16, 29, 12, 4, GOLD)
			_poly(img, PackedVector2Array([Vector2(18, 16), Vector2(26, 16), Vector2(22, 8)]), CREAM)
		"unit.warlord":
			_disc(img, 24, 22, 12.0, STEEL)
			_tri(img, Vector2(11, 16), Vector2(5, 4), Vector2(17, 10), CREAM)
			_tri(img, Vector2(37, 16), Vector2(43, 4), Vector2(31, 10), CREAM)
			_rect(img, 16, 21, 5, 3, RED)
			_rect(img, 27, 21, 5, 3, RED)
			_poly(img, PackedVector2Array([Vector2(16, 34), Vector2(32, 34), Vector2(38, 44), Vector2(10, 44)]), RED)
			_rect(img, 20, 34, 8, 6, GOLD)
			_line(img, Vector2(6, 42), Vector2(34, 10), WOOD, 3.4)
			_poly(img, PackedVector2Array([Vector2(29, 8), Vector2(44, 4), Vector2(42, 18)]), STEEL)
			_rect(img, 18, 4, 12, 4, GOLD)
		"unit.priest":
			_poly(img, PackedVector2Array([
				Vector2(16, 17), Vector2(32, 17), Vector2(38, 43), Vector2(10, 43),
			]), CREAM)
			_poly(img, PackedVector2Array([
				Vector2(20, 17), Vector2(28, 17), Vector2(29, 43), Vector2(19, 43),
			]), PURPLE)
			_disc(img, 24, 12, 7.0, CREAM)
			_rect(img, 21, 11, 6, 5, DARK)
			_rect(img, 23, 20, 2, 12, GOLD)
			_rect(img, 19, 23, 10, 2, GOLD)
			_line(img, Vector2(38, 43), Vector2(38, 9), WOOD, 2.4)
			_ring(img, 38, 9, 4.5, 2.0, GOLD)
			_rect(img, 10, 41, 28, 3, PURPLE.darkened(0.25))
		"unit.dawnblade":
			_disc(img, 24, 17, 10.0, YELLOW.darkened(0.1))
			_line(img, Vector2(8, 5), Vector2(13, 10), GOLD, 2.0)
			_line(img, Vector2(40, 5), Vector2(35, 10), GOLD, 2.0)
			_line(img, Vector2(4, 19), Vector2(9, 19), GOLD, 2.0)
			_line(img, Vector2(44, 19), Vector2(39, 19), GOLD, 2.0)
			_poly(img, PackedVector2Array([
				Vector2(20, 34), Vector2(20, 14), Vector2(24, 4), Vector2(28, 14), Vector2(28, 34),
			]), GOLD)
			_line(img, Vector2(24, 8), Vector2(24, 31), CREAM, 1.5)
			_rect(img, 13, 34, 22, 4, GOLD.darkened(0.25))
			_rect(img, 22, 38, 4, 7, WOOD)
			_disc(img, 24, 46, 2.2, CREAM)
		"unit.luminarch":
			_ring(img, 24, 9, 7.5, 2.0, GOLD)
			_line(img, Vector2(24, 0), Vector2(24, 3), GOLD, 1.6)
			_line(img, Vector2(11, 4), Vector2(14, 6), GOLD, 1.6)
			_line(img, Vector2(37, 4), Vector2(34, 6), GOLD, 1.6)
			_poly(img, PackedVector2Array([
				Vector2(16, 20), Vector2(32, 20), Vector2(38, 43), Vector2(10, 43),
			]), PURPLE)
			_disc(img, 24, 15, 5.0, CREAM)
			_rect(img, 19, 11, 10, 2, GOLD)
			_poly(img, PackedVector2Array([
				Vector2(24, 23), Vector2(30, 29), Vector2(24, 36), Vector2(18, 29),
			]), CREAM)
			_disc(img, 24, 29, 2.6, YELLOW)
			_line(img, Vector2(40, 43), Vector2(40, 12), WOOD, 2.2)
			_disc(img, 40, 9, 4.2, YELLOW)
			_ring(img, 40, 9, 4.2, 1.6, ORANGE)
		"unit.ironbreaker":
			_poly(img, PackedVector2Array([
				Vector2(8, 12), Vector2(28, 12), Vector2(28, 36), Vector2(18, 44), Vector2(8, 36),
			]), STEEL.darkened(0.22))
			_frame(img, 8, 12, 20, 25, DARK, 2)
			_rect(img, 17, 17, 2, 20, GOLD)
			_rect(img, 12, 23, 12, 2, GOLD)
			_disc(img, 11, 15, 1.6, CREAM)
			_disc(img, 25, 15, 1.6, CREAM)
			_line(img, Vector2(36, 42), Vector2(38, 16), WOOD, 3.2)
			_rect(img, 29, 5, 18, 10, STEEL)
			_rect(img, 35, 5, 4, 10, GOLD)
			_rect(img, 43, 7, 4, 6, DARK)
		"unit.runebreaker":
			_line(img, Vector2(13, 43), Vector2(33, 11), WOOD, 3.6)
			_disc(img, 12, 44, 2.8, GOLD)
			_poly(img, PackedVector2Array([
				Vector2(25, 4), Vector2(45, 9), Vector2(42, 21), Vector2(22, 15),
			]), DARK)
			_frame(img, 25, 6, 16, 12, STEEL, 1)
			_line(img, Vector2(34, 8), Vector2(34, 17), TEAL, 2.0)
			_line(img, Vector2(34, 8), Vector2(40, 11), TEAL, 2.0)
			_line(img, Vector2(34, 12), Vector2(39, 16), TEAL, 2.0)
			_disc(img, 9, 12, 2.6, TEAL)
			_ring(img, 9, 12, 4.0, 1.4, CREAM)
			_disc(img, 16, 25, 2.0, TEAL)
		"unit.thornstalker":
			_bow_arc(img, Vector2(16, 24), 17.0, -1.15, 1.15, FOREST.darkened(0.2), 3.6)
			_line(img, Vector2(23, 8), Vector2(23, 40), CREAM, 1.6)
			_line(img, Vector2(8, 24), Vector2(42, 24), GOLD, 2.0)
			_poly(img, PackedVector2Array([Vector2(47, 24), Vector2(38, 19), Vector2(38, 29)]), STEEL)
			_disc(img, 18, 17, 7.0, FOREST.darkened(0.35))
			_rect(img, 15, 15, 6, 4, DARK)
			_tri(img, Vector2(13, 12), Vector2(17, 4), Vector2(22, 12), FOREST)
			_line(img, Vector2(30, 19), Vector2(35, 14), FOREST, 2.2)
			_line(img, Vector2(30, 19), Vector2(37, 21), FOREST, 2.2)
			_line(img, Vector2(30, 29), Vector2(36, 33), FOREST, 2.2)
			_disc(img, 36, 14, 1.8, GOLD)
			_disc(img, 37, 33, 1.8, GOLD)
		"unit.stagrider":
			_poly(img, PackedVector2Array([
				Vector2(13, 43), Vector2(25, 43), Vector2(35, 25), Vector2(31, 13),
				Vector2(23, 15), Vector2(21, 24), Vector2(13, 28),
			]), CREAM.darkened(0.08))
			_poly(img, PackedVector2Array([
				Vector2(30, 22), Vector2(42, 20), Vector2(43, 27), Vector2(34, 31),
			]), CREAM.darkened(0.08))
			_disc(img, 37, 22, 1.8, DARK)
			_rect(img, 13, 29, 13, 4, FOREST)
			_disc(img, 19, 35, 2.4, GOLD)
			_line(img, Vector2(30, 7), Vector2(23, 2), CREAM, 2.2)
			_line(img, Vector2(23, 2), Vector2(16, 5), CREAM, 2.0)
			_line(img, Vector2(26, 4), Vector2(26, 0), CREAM, 2.0)
			_line(img, Vector2(34, 7), Vector2(39, 2), CREAM, 2.2)
			_line(img, Vector2(39, 2), Vector2(45, 5), CREAM, 2.0)
			_disc(img, 24, 11, 2.2, FOREST)
			_rect(img, 40, 15, 4, 4, GOLD)
		"unit.dune_lancer":
			_poly(img, PackedVector2Array([
				Vector2(12, 43), Vector2(24, 43), Vector2(34, 25), Vector2(30, 12),
				Vector2(22, 14), Vector2(20, 24), Vector2(12, 28),
			]), WOOD.lightened(0.28))
			_poly(img, PackedVector2Array([
				Vector2(29, 21), Vector2(41, 19), Vector2(42, 26), Vector2(33, 30),
			]), WOOD.lightened(0.28))
			_disc(img, 36, 21, 1.8, DARK)
			_rect(img, 12, 29, 12, 4, ORANGE)
			_poly(img, PackedVector2Array([
				Vector2(21, 15), Vector2(25, 5), Vector2(28, 13),
			]), GOLD)
			_line(img, Vector2(6, 44), Vector2(40, 7), WOOD, 3.0)
			_poly(img, PackedVector2Array([Vector2(46, 2), Vector2(36, 7), Vector2(41, 13)]), STEEL)
			_poly(img, PackedVector2Array([Vector2(30, 12), Vector2(21, 15), Vector2(28, 19)]), RED)
			_disc(img, 9, 9, 4.5, YELLOW)
		"unit.sandcaller":
			_bow_arc(img, Vector2(24, 26), 14.5, -2.7, -0.4, ORANGE, 3.2)
			_bow_arc(img, Vector2(24, 26), 9.0, -1.9, 0.6, YELLOW, 3.0)
			_bow_arc(img, Vector2(24, 26), 4.6, -0.9, 2.1, ORANGE, 2.4)
			_disc(img, 24, 26, 2.2, GOLD)
			_bow_arc(img, Vector2(24, 16), 28.0, 0.9, 2.25, GOLD.darkened(0.15), 2.4)
			_line(img, Vector2(39, 42), Vector2(39, 12), WOOD, 2.4)
			_disc(img, 39, 9, 3.8, ORANGE)
			_ring(img, 39, 9, 3.8, 1.6, GOLD)
		_:
			return false
	return true


static func _draw_expansion_building(img: Image, key: String) -> bool:
	match key:
		"building.farm":
			_rect(img, 6, 30, 36, 12, WOOD.darkened(0.18))
			for row: int in range(3):
				var rx: int = 10 + row * 11
				_line(img, Vector2(rx, 40), Vector2(rx + 4, 32), GOLD, 2.2)
				_line(img, Vector2(rx + 5, 40), Vector2(rx + 9, 32), GOLD, 2.2)
			_poly(img, PackedVector2Array([Vector2(6, 30), Vector2(24, 14), Vector2(42, 30)]), RED)
			_rect(img, 9, 28, 30, 3, CREAM)
			_rect(img, 21, 2, 6, 13, GOLD)
		"building.mill":
			_poly(img, PackedVector2Array([Vector2(17, 43), Vector2(20, 20), Vector2(28, 20), Vector2(31, 43)]), CREAM)
			_poly(img, PackedVector2Array([Vector2(16, 20), Vector2(24, 8), Vector2(32, 20)]), WOOD)
			_line(img, Vector2(24, 20), Vector2(24, 4), WOOD, 2.6)
			_line(img, Vector2(8, 6), Vector2(40, 34), CREAM, 3.2)
			_line(img, Vector2(40, 6), Vector2(8, 34), CREAM, 3.2)
			_disc(img, 24, 20, 3.0, GOLD)
		"building.hunting_lodge":
			_poly(img, PackedVector2Array([Vector2(6, 26), Vector2(24, 10), Vector2(42, 26)]), FOREST.darkened(0.25))
			_rect(img, 10, 26, 28, 17, WOOD)
			_rect(img, 21, 32, 7, 11, DARK)
			_line(img, Vector2(14, 10), Vector2(6, 4), CREAM, 2.4)
			_line(img, Vector2(14, 10), Vector2(22, 4), CREAM, 2.4)
			_line(img, Vector2(34, 10), Vector2(26, 4), CREAM, 2.4)
			_line(img, Vector2(34, 10), Vector2(42, 4), CREAM, 2.4)
			_disc(img, 24, 20, 2.6, GOLD)
		"building.grand_armory":
			_poly(img, PackedVector2Array([Vector2(4, 22), Vector2(24, 6), Vector2(44, 22)]), RED.darkened(0.2))
			_rect(img, 8, 22, 32, 21, STONE)
			_rect(img, 18, 30, 12, 13, DARK)
			_frame(img, 8, 22, 32, 21, GOLD, 2)
			_line(img, Vector2(15, 30), Vector2(33, 16), STEEL, 2.8)
			_line(img, Vector2(33, 30), Vector2(15, 16), STEEL, 2.8)
			_rect(img, 22, 11, 4, 6, GOLD)
		"building.monastery":
			_rect(img, 8, 26, 32, 18, CREAM)
			_poly(img, PackedVector2Array([Vector2(8, 26), Vector2(24, 16), Vector2(40, 26)]), WOOD)
			_rect(img, 20, 6, 8, 20, CREAM)
			_poly(img, PackedVector2Array([Vector2(18, 6), Vector2(24, 0), Vector2(30, 6)]), PURPLE)
			_rect(img, 23, 8, 2, 8, GOLD)
			_rect(img, 20, 11, 8, 2, GOLD)
			_ring(img, 24, 32, 5.0, 2.2, DARK)
			_rect(img, 22, 32, 4, 10, WOOD)
		"building.bazaar":
			_poly(img, PackedVector2Array([Vector2(4, 22), Vector2(44, 22), Vector2(40, 10), Vector2(8, 10)]), BLUE)
			for stripe: int in range(4):
				var sx: int = 10 + stripe * 9
				_rect(img, sx, 10, 4, 12, GOLD)
			_rect(img, 8, 22, 32, 4, WOOD)
			_rect(img, 10, 26, 4, 17, WOOD)
			_rect(img, 34, 26, 4, 17, WOOD)
			_rect(img, 16, 28, 16, 8, CREAM)
			_disc(img, 20, 32, 2.2, RED)
			_disc(img, 28, 32, 2.2, FOREST)
		"building.great_wall":
			_rect(img, 4, 20, 40, 23, STONE)
			for crenel: int in range(5):
				_rect(img, 4 + crenel * 9, 14, 5, 7, STONE)
			_rect(img, 15, 26, 18, 17, DARK)
			_bow_arc(img, Vector2(24, 43), 9.0, 3.3, 6.1, GOLD, 2.2)
			_frame(img, 4, 20, 40, 23, GOLD, 1)
			for line_y: int in range(26, 42, 6):
				_line(img, Vector2(6, line_y), Vector2(42, line_y), DARK.lightened(0.25), 1.0)
		"building.shipyard":
			_rect(img, 8, 34, 34, 4, WOOD)
			_rect(img, 12, 38, 4, 8, WOOD)
			_rect(img, 34, 38, 4, 8, WOOD)
			_poly(img, PackedVector2Array([
				Vector2(8, 26), Vector2(40, 26), Vector2(34, 36), Vector2(14, 36),
			]), WOOD)
			_line(img, Vector2(24, 26), Vector2(24, 6), WOOD, 2.8)
			_poly(img, PackedVector2Array([Vector2(26, 8), Vector2(38, 16), Vector2(26, 20)]), CREAM)
			_line(img, Vector2(6, 14), Vector2(20, 20), STEEL, 2.4)
			_disc(img, 6, 14, 2.4, GOLD)
			_line(img, Vector2(4, 43), Vector2(44, 43), TEAL, 2.2)
		"building.field":
			_rect(img, 5, 25, 38, 18, WOOD.darkened(0.28))
			_line(img, Vector2(4, 24), Vector2(44, 24), WOOD, 2.8)
			_line(img, Vector2(4, 43), Vector2(44, 43), WOOD, 2.8)
			for post: int in range(3):
				_rect(img, 5 + post * 17, 18, 3, 10, WOOD)
			_line(img, Vector2(4, 21), Vector2(44, 21), WOOD, 2.0)
			for row: int in range(3):
				var rx: int = 9 + row * 11
				_line(img, Vector2(rx, 40), Vector2(rx + 4, 28), GOLD, 2.4)
				_line(img, Vector2(rx + 5, 40), Vector2(rx + 9, 28), GOLD, 2.4)
				_disc(img, rx + 4, 27, 2.0, FOREST)
				_disc(img, rx + 9, 27, 2.0, FOREST)
			_disc(img, 39, 10, 4.5, YELLOW)
			_line(img, Vector2(39, 3), Vector2(39, 5), GOLD, 1.6)
			_line(img, Vector2(32, 10), Vector2(34, 10), GOLD, 1.6)
			_line(img, Vector2(44, 10), Vector2(46, 10), GOLD, 1.6)
		"building.dawnspire_sanctum":
			_disc(img, 24, 13, 9.0, YELLOW.darkened(0.08))
			_ring(img, 24, 13, 10.5, 1.8, GOLD)
			_line(img, Vector2(24, 0), Vector2(24, 2), GOLD, 1.8)
			_tri(img, Vector2(8, 35), Vector2(12, 20), Vector2(16, 35), CREAM)
			_tri(img, Vector2(32, 35), Vector2(36, 20), Vector2(40, 35), CREAM)
			_poly(img, PackedVector2Array([
				Vector2(17, 36), Vector2(20, 15), Vector2(24, 4), Vector2(28, 15), Vector2(31, 36),
			]), CREAM)
			_rect(img, 23, 14, 2, 12, GOLD)
			_rect(img, 21, 21, 6, 2, GOLD)
			_rect(img, 9, 35, 30, 8, CREAM.darkened(0.12))
			_frame(img, 9, 35, 30, 8, GOLD, 1)
			_rect(img, 21, 37, 6, 6, DARK)
			_ring(img, 24, 37, 3.0, 1.4, GOLD)
		"building.forgehold":
			_rect(img, 4, 21, 40, 22, STONE.darkened(0.14))
			_frame(img, 4, 21, 40, 22, DARK, 2)
			for crenel: int in range(4):
				_rect(img, 4 + crenel * 11, 14, 6, 8, STONE.darkened(0.14))
			_rect(img, 31, 7, 8, 13, DARK)
			_rect(img, 30, 5, 10, 3, ORANGE)
			_disc(img, 35, 3, 2.2, STONE)
			_poly(img, PackedVector2Array([
				Vector2(8, 42), Vector2(10, 31), Vector2(19, 31), Vector2(21, 42),
			]), DARK)
			_poly(img, PackedVector2Array([
				Vector2(11, 42), Vector2(12, 34), Vector2(17, 34), Vector2(18, 42),
			]), ORANGE)
			_poly(img, PackedVector2Array([
				Vector2(13, 42), Vector2(14, 37), Vector2(16, 37), Vector2(17, 42),
			]), YELLOW)
			_rect(img, 26, 34, 12, 3, STEEL)
			_rect(img, 30, 37, 4, 4, STEEL)
			_rect(img, 27, 41, 10, 2, STEEL)
			_line(img, Vector2(23, 28), Vector2(41, 28), DARK.lightened(0.2), 1.4)
		"building.wardengrove_lodge":
			_disc(img, 13, 19, 9.0, FOREST.darkened(0.12))
			_disc(img, 35, 19, 9.0, FOREST.darkened(0.12))
			_disc(img, 24, 12, 11.0, FOREST)
			_disc(img, 19, 8, 3.4, FOREST.lightened(0.22))
			_disc(img, 30, 12, 3.0, FOREST.lightened(0.16))
			_rect(img, 18, 25, 12, 19, WOOD)
			_frame(img, 18, 25, 12, 19, WOOD.darkened(0.3), 2)
			_poly(img, PackedVector2Array([
				Vector2(21, 44), Vector2(21, 35), Vector2(24, 32), Vector2(27, 35), Vector2(27, 44),
			]), DARK)
			_disc(img, 24, 28, 2.6, GOLD)
			_line(img, Vector2(18, 43), Vector2(12, 46), WOOD.darkened(0.2), 2.4)
			_line(img, Vector2(30, 43), Vector2(36, 46), WOOD.darkened(0.2), 2.4)
		"building.caravanserai":
			_rect(img, 6, 24, 36, 19, CREAM)
			_frame(img, 6, 24, 36, 19, DARK, 2)
			for crenel: int in range(4):
				_rect(img, 6 + crenel * 11, 19, 6, 6, CREAM)
			_disc(img, 24, 20, 8.6, TEAL)
			_rect(img, 15, 19, 18, 5, TEAL)
			_line(img, Vector2(24, 12), Vector2(24, 5), GOLD, 2.2)
			_disc(img, 24, 4, 2.4, GOLD)
			_poly(img, PackedVector2Array([
				Vector2(18, 43), Vector2(18, 33), Vector2(24, 28), Vector2(30, 33), Vector2(30, 43),
			]), DARK)
			_ring(img, 24, 33, 6.0, 1.6, GOLD)
			_rect(img, 10, 28, 4, 4, GOLD)
			_rect(img, 34, 28, 4, 4, GOLD)
			_rect(img, 13, 39, 3, 4, GOLD)
			_rect(img, 32, 39, 3, 4, GOLD)
		_:
			return false
	return true


static func _draw_generic(img: Image) -> void:
	_poly(img, PackedVector2Array([Vector2(24, 5), Vector2(43, 24), Vector2(24, 43), Vector2(5, 24)]), SLATE)
	_frame(img, 10, 10, 28, 28, GOLD, 2)
	_disc(img, 24, 24, 6.0, CREAM)


# --- Roster expansion units (land) -------------------------------------------

static func _draw_roster_unit(img: Image, key: String) -> bool:
	match key:
		"unit.rogue":
			_poly(img, PackedVector2Array([
				Vector2(24, 5), Vector2(34, 14), Vector2(38, 34), Vector2(24, 42),
				Vector2(10, 34), Vector2(14, 14),
			]), PURPLE)
			_disc(img, 24, 21, 7.0, DARK)
			_disc(img, 21, 20, 1.6, CREAM)
			_disc(img, 27, 20, 1.6, CREAM)
			_line(img, Vector2(8, 38), Vector2(38, 12), STEEL, 2.6)
			_line(img, Vector2(40, 38), Vector2(10, 12), STEEL, 2.6)
			_rect(img, 35, 36, 5, 4, GOLD)
			_rect(img, 8, 36, 5, 4, GOLD)
		"unit.mercenary":
			_poly(img, PackedVector2Array([
				Vector2(12, 40), Vector2(20, 20), Vector2(34, 8), Vector2(42, 8),
				Vector2(38, 18), Vector2(24, 30), Vector2(18, 42),
			]), STEEL)
			_line(img, Vector2(14, 39), Vector2(26, 25), CREAM, 1.6)
			_rect(img, 8, 36, 12, 4, GOLD)
			_disc(img, 34, 35, 8.0, GOLD)
			_ring(img, 34, 35, 8.0, 2.0, WOOD)
			_rect(img, 32, 30, 4, 10, WOOD)
		"unit.slinger":
			_bow_arc(img, Vector2(24, 24), 17.0, -2.5, 1.2, WOOD, 3.5)
			_bow_arc(img, Vector2(24, 24), 17.0, 0.1, 3.2, WOOD, 3.5)
			_line(img, Vector2(36, 12), Vector2(30, 28), CREAM, 1.8)
			_disc(img, 12, 14, 5.0, STONE)
			_ring(img, 12, 14, 5.0, 1.6, DARK)
			_line(img, Vector2(6, 21), Vector2(11, 22), CREAM, 1.5)
			_line(img, Vector2(4, 13), Vector2(8, 13), CREAM, 1.5)
		"unit.horse_archer":
			_horse(img, TEAL, 2)
			_bow_arc(img, Vector2(8, 26), 13.0, -1.3, 1.3, GOLD, 3.0)
			_line(img, Vector2(6, 20), Vector2(6, 32), CREAM, 1.5)
			_tri(img, Vector2(45, 26), Vector2(37, 22), Vector2(37, 30), GOLD)
		"unit.pikeman":
			_line(img, Vector2(5, 43), Vector2(40, 7), WOOD, 3.0)
			_poly(img, PackedVector2Array([
				Vector2(46, 2), Vector2(45, 12), Vector2(36, 8),
			]), STEEL)
			_disc(img, 17, 32, 9.0, BLUE)
			_ring(img, 17, 32, 9.0, 2.0, GOLD)
			_disc(img, 17, 32, 3.0, CREAM)
		"unit.marksman":
			_ring(img, 24, 24, 15.0, 3.0, RED)
			_ring(img, 24, 24, 8.0, 2.0, CREAM)
			_rect(img, 22, 4, 4, 12, CREAM)
			_rect(img, 22, 32, 4, 12, CREAM)
			_rect(img, 4, 22, 12, 4, CREAM)
			_rect(img, 32, 22, 12, 4, CREAM)
			_disc(img, 24, 24, 3.5, GOLD)
		"unit.knight":
			_poly(img, PackedVector2Array([
				Vector2(24, 5), Vector2(36, 10), Vector2(38, 28), Vector2(32, 42),
				Vector2(16, 42), Vector2(10, 28), Vector2(12, 10),
			]), STEEL)
			_rect(img, 13, 22, 22, 5, DARK)
			_rect(img, 22, 12, 4, 26, GOLD)
			_rect(img, 14, 16, 20, 4, GOLD)
			_poly(img, PackedVector2Array([
				Vector2(24, 4), Vector2(34, 2), Vector2(42, 10), Vector2(36, 14),
				Vector2(30, 8),
			]), RED)
		"unit.royal_guard":
			_poly(img, PackedVector2Array([
				Vector2(24, 4), Vector2(40, 10), Vector2(38, 30), Vector2(24, 44),
				Vector2(10, 30), Vector2(8, 10),
			]), BLUE)
			_frame(img, 13, 12, 22, 22, GOLD, 2)
			_poly(img, PackedVector2Array([
				Vector2(15, 25), Vector2(15, 16), Vector2(19, 21), Vector2(24, 14),
				Vector2(29, 21), Vector2(33, 16), Vector2(33, 25),
			]), GOLD)
			_rect(img, 15, 25, 18, 4, GOLD)
			_disc(img, 24, 8, 1.8, GOLD)
		"unit.battle_mage":
			_tri(img, Vector2(11, 24), Vector2(37, 24), Vector2(24, 4), PURPLE)
			_rect(img, 7, 24, 26, 4, DARK)
			_line(img, Vector2(39, 44), Vector2(39, 22), WOOD, 3.0)
			_disc(img, 39, 16, 6.0, TEAL)
			_ring(img, 39, 16, 6.0, 1.8, CREAM)
			_disc(img, 24, 13, 2.2, GOLD)
		"unit.alchemist":
			_line(img, Vector2(19, 6), Vector2(29, 6), STEEL, 3.0)
			_rect(img, 22, 6, 4, 9, STEEL)
			_poly(img, PackedVector2Array([
				Vector2(19, 14), Vector2(29, 14), Vector2(40, 34), Vector2(35, 43),
				Vector2(13, 43), Vector2(8, 34),
			]), CREAM)
			_poly(img, PackedVector2Array([
				Vector2(13, 32), Vector2(35, 32), Vector2(38, 36), Vector2(34, 41),
				Vector2(14, 41), Vector2(10, 36),
			]), TEAL)
			_disc(img, 20, 25, 2.4, TEAL)
			_disc(img, 29, 21, 1.8, CREAM)
			_disc(img, 18, 36, 1.6, CREAM)
		"unit.trebuchet":
			_line(img, Vector2(8, 42), Vector2(24, 18), WOOD, 4.0)
			_line(img, Vector2(40, 42), Vector2(24, 18), WOOD, 4.0)
			_rect(img, 6, 38, 36, 5, WOOD)
			_disc(img, 12, 41, 4.0, STONE)
			_disc(img, 36, 41, 4.0, STONE)
			_line(img, Vector2(24, 18), Vector2(10, 4), WOOD, 4.0)
			_line(img, Vector2(10, 4), Vector2(38, 8), CREAM, 1.6)
			_disc(img, 40, 9, 5.5, STONE)
			_rect(img, 26, 24, 11, 10, STEEL)
			_rect(img, 28, 26, 7, 3, GOLD)
		"unit.battering_ram":
			_poly(img, PackedVector2Array([
				Vector2(4, 20), Vector2(44, 20), Vector2(38, 8), Vector2(10, 8),
			]), WOOD)
			_line(img, Vector2(8, 14), Vector2(40, 14), GOLD, 1.8)
			_line(img, Vector2(16, 8), Vector2(16, 20), DARK, 1.4)
			_line(img, Vector2(32, 8), Vector2(32, 20), DARK, 1.4)
			_rect(img, 7, 26, 34, 9, STEEL)
			_poly(img, PackedVector2Array([
				Vector2(41, 30), Vector2(47, 26), Vector2(47, 35),
			]), GOLD)
			_disc(img, 13, 39, 5.0, DARK)
			_disc(img, 35, 39, 5.0, DARK)
			_disc(img, 13, 39, 2.0, WOOD)
			_disc(img, 35, 39, 2.0, WOOD)
			_rect(img, 12, 24, 4, 6, WOOD)
			_rect(img, 32, 24, 4, 6, WOOD)
		"unit.fire_thrower":
			_rect(img, 6, 30, 16, 12, WOOD)
			_rect(img, 8, 26, 12, 5, STEEL)
			_line(img, Vector2(14, 28), Vector2(30, 26), STEEL, 4.0)
			_rect(img, 28, 23, 6, 6, GOLD)
			_poly(img, PackedVector2Array([
				Vector2(33, 26), Vector2(41, 10), Vector2(42, 22), Vector2(47, 24),
				Vector2(42, 30), Vector2(46, 38), Vector2(36, 34), Vector2(34, 40),
			]), ORANGE)
			_poly(img, PackedVector2Array([
				Vector2(35, 26), Vector2(40, 18), Vector2(41, 27), Vector2(42, 32),
				Vector2(37, 32),
			]), YELLOW)
		"unit.paladin":
			_ring(img, 24, 10, 6.0, 2.2, YELLOW)
			_tri(img, Vector2(24, 14), Vector2(29, 22), Vector2(19, 22), GOLD)
			_rect(img, 22, 14, 4, 26, CREAM)
			_rect(img, 14, 26, 20, 4, GOLD)
			_disc(img, 24, 40, 4.0, GOLD)
			_line(img, Vector2(8, 22), Vector2(14, 26), GOLD, 2.0)
			_line(img, Vector2(40, 22), Vector2(34, 26), GOLD, 2.0)
			_line(img, Vector2(7, 34), Vector2(14, 34), GOLD, 2.0)
			_line(img, Vector2(41, 34), Vector2(34, 34), GOLD, 2.0)
		"unit.champion":
			_bow_arc(img, Vector2(24, 24), 17.0, 0.6, 2.5, GOLD, 4.5)
			_bow_arc(img, Vector2(24, 24), 17.0, 3.7, 5.6, GOLD, 4.5)
			_poly(img, PackedVector2Array([
				Vector2(18, 34), Vector2(18, 14), Vector2(24, 5), Vector2(30, 14),
				Vector2(30, 34),
			]), CREAM)
			_rect(img, 14, 34, 20, 4, GOLD)
			_rect(img, 22, 38, 4, 6, RED)
			_rect(img, 20, 12, 8, 4, GOLD)
		_:
			return _draw_naval_unit(img, key)
	return true


# --- Naval units ---------------------------------------------------------------

static func _draw_naval_unit(img: Image, key: String) -> bool:
	match key:
		"unit.fishing_boat":
			_poly(img, PackedVector2Array([
				Vector2(5, 31), Vector2(43, 31), Vector2(36, 41), Vector2(12, 41),
			]), WOOD)
			_rect(img, 9, 33, 30, 2, GOLD)
			_line(img, Vector2(22, 31), Vector2(22, 9), WOOD, 3.0)
			_tri(img, Vector2(23, 10), Vector2(35, 27), Vector2(23, 29), CREAM)
			_line(img, Vector2(23, 9), Vector2(41, 15), CREAM, 1.6)
			_poly(img, PackedVector2Array([
				Vector2(38, 18), Vector2(44, 15), Vector2(44, 21),
			]), TEAL)
			_disc(img, 40, 18, 3.0, TEAL)
			_rect(img, 38, 16, 2, 2, DARK)
			_line(img, Vector2(8, 44), Vector2(18, 44), TEAL, 2.0)
			_line(img, Vector2(24, 44), Vector2(34, 44), TEAL, 2.0)
		"unit.war_galley":
			_poly(img, PackedVector2Array([
				Vector2(4, 29), Vector2(44, 29), Vector2(36, 39), Vector2(12, 39),
			]), WOOD)
			_line(img, Vector2(4, 31), Vector2(1, 33), GOLD, 2.0)
			_line(img, Vector2(13, 31), Vector2(9, 43), CREAM, 1.6)
			_line(img, Vector2(20, 31), Vector2(17, 43), CREAM, 1.6)
			_line(img, Vector2(27, 31), Vector2(25, 43), CREAM, 1.6)
			_line(img, Vector2(34, 31), Vector2(33, 43), CREAM, 1.6)
			_line(img, Vector2(24, 29), Vector2(24, 6), WOOD, 3.0)
			_rect(img, 12, 10, 24, 14, BLUE)
			_frame(img, 12, 10, 24, 14, CREAM, 2)
			_tri(img, Vector2(24, 4), Vector2(35, 8), Vector2(24, 11), GOLD)
		"unit.ram_ship":
			_poly(img, PackedVector2Array([
				Vector2(6, 24), Vector2(40, 24), Vector2(33, 38), Vector2(10, 38),
			]), DARK)
			_poly(img, PackedVector2Array([
				Vector2(6, 24), Vector2(40, 24), Vector2(36, 29), Vector2(8, 29),
			]), STEEL)
			_line(img, Vector2(38, 28), Vector2(45, 22), STEEL, 5.0)
			_poly(img, PackedVector2Array([
				Vector2(47, 17), Vector2(48, 28), Vector2(40, 26),
			]), GOLD)
			_rect(img, 16, 13, 11, 11, WOOD)
			_rect(img, 18, 15, 7, 3, GOLD)
			_line(img, Vector2(42, 23), Vector2(42, 9), WOOD, 2.5)
			_line(img, Vector2(42, 10), Vector2(34, 14), CREAM, 1.5)
			_line(img, Vector2(8, 43), Vector2(18, 43), TEAL, 2.0)
			_line(img, Vector2(26, 43), Vector2(38, 43), TEAL, 2.0)
		"unit.fire_ship":
			_poly(img, PackedVector2Array([
				Vector2(5, 30), Vector2(43, 30), Vector2(36, 41), Vector2(12, 41),
			]), DARK)
			_rect(img, 8, 32, 32, 2, RED)
			_line(img, Vector2(12, 25), Vector2(22, 25), WOOD, 3.0)
			_line(img, Vector2(17, 25), Vector2(17, 18), WOOD, 2.5)
			_disc(img, 31, 25, 6.0, STEEL)
			_ring(img, 31, 25, 6.0, 2.0, DARK)
			_poly(img, PackedVector2Array([
				Vector2(30, 21), Vector2(27, 12), Vector2(33, 14), Vector2(35, 4),
				Vector2(40, 13), Vector2(39, 21), Vector2(35, 24),
			]), ORANGE)
			_poly(img, PackedVector2Array([
				Vector2(32, 20), Vector2(32, 12), Vector2(37, 16), Vector2(36, 22),
			]), YELLOW)
			_line(img, Vector2(8, 44), Vector2(18, 44), TEAL, 2.0)
			_line(img, Vector2(26, 44), Vector2(38, 44), TEAL, 2.0)
		"unit.flagship":
			_poly(img, PackedVector2Array([
				Vector2(3, 31), Vector2(45, 31), Vector2(37, 41), Vector2(11, 41),
			]), WOOD)
			_rect(img, 6, 32, 36, 2, GOLD)
			_line(img, Vector2(24, 31), Vector2(24, 4), WOOD, 3.5)
			_poly(img, PackedVector2Array([
				Vector2(12, 10), Vector2(23, 6), Vector2(23, 27), Vector2(12, 24),
			]), CREAM)
			_poly(img, PackedVector2Array([
				Vector2(25, 6), Vector2(37, 10), Vector2(36, 24), Vector2(25, 27),
			]), CREAM)
			_line(img, Vector2(17, 13), Vector2(17, 22), GOLD, 2.0)
			_line(img, Vector2(31, 13), Vector2(31, 22), GOLD, 2.0)
			_poly(img, PackedVector2Array([
				Vector2(24, 3), Vector2(34, 4), Vector2(29, 7), Vector2(34, 10),
				Vector2(24, 9),
			]), RED)
			_ring(img, 24, 17, 3.5, 1.8, GOLD)
			_line(img, Vector2(11, 36), Vector2(6, 45), CREAM, 1.6)
			_line(img, Vector2(24, 36), Vector2(24, 45), CREAM, 1.6)
			_line(img, Vector2(36, 36), Vector2(42, 45), CREAM, 1.6)
		"unit.scout_skiff":
			_poly(img, PackedVector2Array([
				Vector2(8, 31), Vector2(42, 31), Vector2(36, 40), Vector2(12, 40),
			]), WOOD.lightened(0.12))
			_rect(img, 10, 32, 28, 2, TEAL)
			_line(img, Vector2(25, 31), Vector2(25, 10), WOOD, 2.6)
			_poly(img, PackedVector2Array([Vector2(27, 12), Vector2(38, 25), Vector2(27, 28)]), CREAM)
			_line(img, Vector2(25, 10), Vector2(8, 15), GOLD, 1.8)
			_ring(img, 12, 12, 4.6, 2.0, GOLD)
			_line(img, Vector2(15, 15), Vector2(20, 20), GOLD, 2.4)
			_line(img, Vector2(8, 43), Vector2(20, 43), TEAL, 2.0)
			_line(img, Vector2(26, 43), Vector2(38, 43), TEAL, 2.0)
		"unit.merchant_cog":
			_poly(img, PackedVector2Array([
				Vector2(5, 28), Vector2(43, 28), Vector2(38, 41), Vector2(10, 41),
			]), WOOD)
			_rect(img, 7, 29, 34, 2, GOLD)
			_line(img, Vector2(23, 28), Vector2(23, 8), WOOD, 3.0)
			_rect(img, 12, 10, 22, 13, CREAM)
			_rect(img, 12, 14, 22, 4, RED)
			_rect(img, 11, 22, 4, 2, WOOD)
			_rect(img, 31, 22, 4, 2, WOOD)
			_rect(img, 29, 22, 8, 6, GOLD.darkened(0.15))
			_line(img, Vector2(29, 25), Vector2(37, 25), DARK, 1.2)
			_disc(img, 13, 35, 3.2, GOLD)
			_ring(img, 13, 35, 3.2, 1.2, CREAM)
			_line(img, Vector2(8, 44), Vector2(20, 44), TEAL, 2.0)
			_line(img, Vector2(26, 44), Vector2(38, 44), TEAL, 2.0)
		"unit.ballista_galley":
			_poly(img, PackedVector2Array([
				Vector2(4, 31), Vector2(44, 31), Vector2(36, 41), Vector2(12, 41),
			]), WOOD)
			_line(img, Vector2(12, 33), Vector2(8, 44), CREAM, 1.6)
			_line(img, Vector2(20, 33), Vector2(17, 44), CREAM, 1.6)
			_line(img, Vector2(28, 33), Vector2(26, 44), CREAM, 1.6)
			_rect(img, 13, 25, 20, 6, WOOD.darkened(0.2))
			_rect(img, 15, 23, 4, 4, GOLD)
			_rect(img, 27, 23, 4, 4, GOLD)
			_line(img, Vector2(9, 18), Vector2(37, 18), STEEL, 3.2)
			_line(img, Vector2(11, 18), Vector2(23, 26), CREAM, 1.5)
			_line(img, Vector2(35, 18), Vector2(23, 26), CREAM, 1.5)
			_line(img, Vector2(17, 22), Vector2(42, 8), STEEL, 3.0)
			_poly(img, PackedVector2Array([Vector2(47, 5), Vector2(37, 8), Vector2(42, 14)]), GOLD)
			_line(img, Vector2(4, 44), Vector2(16, 44), TEAL, 2.0)
			_line(img, Vector2(28, 44), Vector2(40, 44), TEAL, 2.0)
		"unit.turtle_ship":
			_poly(img, PackedVector2Array([
				Vector2(6, 30), Vector2(42, 30), Vector2(36, 42), Vector2(12, 42),
			]), DARK)
			_poly(img, PackedVector2Array([
				Vector2(8, 30), Vector2(12, 22), Vector2(20, 16), Vector2(28, 16),
				Vector2(36, 22), Vector2(40, 30),
			]), STEEL)
			_line(img, Vector2(18, 18), Vector2(14, 30), DARK, 2.0)
			_line(img, Vector2(24, 16), Vector2(24, 30), DARK, 2.0)
			_line(img, Vector2(30, 18), Vector2(34, 30), DARK, 2.0)
			_rect(img, 8, 28, 32, 4, GOLD)
			_poly(img, PackedVector2Array([
				Vector2(40, 30), Vector2(46, 24), Vector2(47, 30),
			]), STEEL)
			_disc(img, 44, 26, 1.4, DARK)
			_line(img, Vector2(8, 44), Vector2(20, 44), TEAL, 2.0)
			_line(img, Vector2(26, 44), Vector2(38, 44), TEAL, 2.0)
		"unit.transport_ship":
			_poly(img, PackedVector2Array([
				Vector2(4, 29), Vector2(44, 29), Vector2(37, 41), Vector2(11, 41),
			]), WOOD)
			_rect(img, 6, 30, 36, 2, BLUE)
			_rect(img, 10, 26, 5, 4, CREAM)
			_rect(img, 18, 26, 5, 4, CREAM)
			_rect(img, 26, 26, 5, 4, CREAM)
			_rect(img, 34, 26, 5, 4, CREAM)
			_rect(img, 13, 35, 22, 3, GOLD)
			_line(img, Vector2(24, 29), Vector2(24, 7), WOOD, 3.0)
			_rect(img, 13, 9, 22, 12, CREAM)
			_rect(img, 13, 12, 22, 3, BLUE)
			_line(img, Vector2(19, 21), Vector2(24, 17), BLUE, 2.2)
			_line(img, Vector2(29, 21), Vector2(24, 17), BLUE, 2.2)
			_line(img, Vector2(8, 44), Vector2(20, 44), TEAL, 2.0)
			_line(img, Vector2(26, 44), Vector2(38, 44), TEAL, 2.0)
		"unit.bombard_galleon":
			_poly(img, PackedVector2Array([
				Vector2(5, 30), Vector2(43, 30), Vector2(37, 41), Vector2(11, 41),
			]), WOOD)
			_rect(img, 8, 31, 32, 2, GOLD)
			_rect(img, 29, 22, 13, 9, WOOD.darkened(0.18))
			_frame(img, 29, 22, 13, 9, GOLD, 1)
			_line(img, Vector2(17, 30), Vector2(17, 6), WOOD, 3.0)
			_poly(img, PackedVector2Array([
				Vector2(5, 9), Vector2(17, 7), Vector2(17, 24), Vector2(5, 22),
			]), CREAM)
			_line(img, Vector2(9, 12), Vector2(9, 21), RED, 1.6)
			_rect(img, 16, 23, 14, 6, STEEL.darkened(0.3))
			_rect(img, 28, 24, 14, 4, DARK)
			_disc(img, 42, 26, 3.0, DARK)
			_disc(img, 38, 19, 3.2, CREAM)
			_disc(img, 43, 15, 2.4, CREAM)
			_disc(img, 34, 14, 2.0, ORANGE)
			_line(img, Vector2(8, 44), Vector2(20, 44), TEAL, 2.0)
			_line(img, Vector2(26, 44), Vector2(38, 44), TEAL, 2.0)
		_:
			return false
	return true


# --- Food / animal resource icons ----------------------------------------------

static func _draw_food_resource(img: Image, key: String) -> bool:
	match key:
		"resource.food":
			# Bold red roast drumstick with a big cream bone + green herb sprig.
			var meat_dark := Color("#8f1f2b")
			var meat_red := Color("#cf3a3c")
			var meat_light := Color("#ff7263")
			var bone := Color("#fff3d6")
			var bone_shade := Color("#d9be92")
			# Bone shaft + double knob (top-right).
			_line(img, Vector2(28, 22), Vector2(38, 12), bone_shade, 7.0)
			_line(img, Vector2(28, 22), Vector2(38, 12), bone, 4.8)
			_disc(img, 38, 8, 5.4, bone)
			_disc(img, 43, 13, 5.0, bone)
			_ring(img, 38, 8, 5.4, 1.2, bone_shade)
			_ring(img, 43, 13, 5.0, 1.2, bone_shade)
			# Thick meat body at bottom-left.
			_disc(img, 19, 30, 14.5, meat_red)
			_poly(img, PackedVector2Array([
				Vector2(5, 30), Vector2(10, 19), Vector2(22, 16), Vector2(31, 24),
				Vector2(27, 39), Vector2(15, 43), Vector2(7, 39),
			]), meat_red)
			_poly(img, PackedVector2Array([
				Vector2(8, 38), Vector2(15, 41), Vector2(26, 37), Vector2(30, 31),
				Vector2(27, 40), Vector2(15, 44), Vector2(7, 40),
			]), meat_dark)
			_disc(img, 14, 24, 5.6, meat_light)
			_disc(img, 22, 22, 3.6, Color("#ff9a86"))
			_disc(img, 12, 33, 2.2, Color("#ffb09c"))
			# Herb leaf accent.
			_poly(img, PackedVector2Array([
				Vector2(7, 15), Vector2(12, 7), Vector2(21, 5), Vector2(18, 12), Vector2(11, 17),
			]), Color("#53b84a"))
			_line(img, Vector2(9, 17), Vector2(16, 9), Color("#b8ef8f"), 2.0)
		"resource.berry":
			_disc(img, 17, 30, 7.0, RED)
			_disc(img, 30, 31, 7.0, RED)
			_disc(img, 24, 21, 7.0, PURPLE)
			_disc(img, 15, 28, 1.8, CREAM)
			_disc(img, 23, 19, 1.8, CREAM)
			_poly(img, PackedVector2Array([
				Vector2(24, 13), Vector2(34, 6), Vector2(42, 9), Vector2(33, 15),
			]), FOREST)
			_line(img, Vector2(24, 14), Vector2(24, 8), WOOD, 2.0)
		"resource.sheep":
			for i in range(5):
				_disc(img, 13.0 + i * 5.5, 22.0 + (i % 2) * 3.0, 7.4, CREAM)
			_disc(img, 23, 26, 10.0, CREAM)
			_disc(img, 35, 20, 6.0, DARK)
			_disc(img, 34, 19, 1.6, CREAM)
			_rect(img, 16, 34, 3, 8, DARK)
			_rect(img, 27, 34, 3, 8, DARK)
			_line(img, Vector2(13, 17), Vector2(18, 21), STONE, 1.8)
		"resource.deer":
			_poly(img, PackedVector2Array([
				Vector2(24, 44), Vector2(22, 26), Vector2(16, 22), Vector2(22, 20),
				Vector2(27, 20), Vector2(33, 22), Vector2(27, 26),
			]), Color("#9b6a3e"))
			_line(img, Vector2(21, 20), Vector2(12, 8), CREAM, 2.2)
			_line(img, Vector2(14, 12), Vector2(6, 12), CREAM, 2.0)
			_line(img, Vector2(16, 15), Vector2(10, 4), CREAM, 2.0)
			_line(img, Vector2(27, 20), Vector2(36, 8), CREAM, 2.2)
			_line(img, Vector2(34, 12), Vector2(42, 12), CREAM, 2.0)
			_line(img, Vector2(32, 15), Vector2(38, 4), CREAM, 2.0)
			_disc(img, 20, 27, 1.8, DARK)
			_disc(img, 28, 27, 1.8, DARK)
			_disc(img, 24, 34, 2.2, DARK)
		"resource.boar":
			_poly(img, PackedVector2Array([
				Vector2(8, 14), Vector2(18, 8), Vector2(30, 8), Vector2(40, 14),
				Vector2(38, 30), Vector2(30, 40), Vector2(24, 44), Vector2(18, 40),
				Vector2(10, 30),
			]), Color("#6b4a33"))
			_poly(img, PackedVector2Array([
				Vector2(7, 16), Vector2(18, 10), Vector2(18, 28), Vector2(8, 28),
			]), Color("#5a3c29"))
			_disc(img, 18, 34, 4.0, Color("#c98f86"))
			_disc(img, 18, 34, 1.2, DARK)
			_poly(img, PackedVector2Array([
				Vector2(22, 36), Vector2(28, 39), Vector2(23, 42),
			]), CREAM)
			_disc(img, 28, 20, 2.0, CREAM)
			_poly(img, PackedVector2Array([
				Vector2(28, 10), Vector2(36, 4), Vector2(34, 13),
			]), DARK)
		"resource.fish":
			_poly(img, PackedVector2Array([
				Vector2(6, 24), Vector2(16, 15), Vector2(30, 15), Vector2(37, 20),
				Vector2(37, 28), Vector2(30, 33), Vector2(16, 33),
			]), TEAL)
			_poly(img, PackedVector2Array([
				Vector2(36, 24), Vector2(46, 14), Vector2(44, 24), Vector2(46, 34),
			]), Color("#2f7d80"))
			_rect(img, 10, 21, 3, 6, Color("#2f7d80"))
			_disc(img, 17, 20, 2.0, CREAM)
			_disc(img, 17, 20, 1.0, DARK)
			_line(img, Vector2(22, 17), Vector2(24, 12), CREAM, 2.0)
			_disc(img, 26, 10, 2.6, CREAM)
		_:
			return false
	return true


# --- Roster expansion buildings -------------------------------------------------

static func _draw_roster_building(img: Image, key: String) -> bool:
	match key:
		"building.market":
			_poly(img, PackedVector2Array([
				Vector2(6, 22), Vector2(42, 22), Vector2(38, 10), Vector2(10, 10),
			]), CREAM)
			for index: int in range(3):
				var sx: int = 12 + index * 10
				_poly(img, PackedVector2Array([
					Vector2(sx, 22), Vector2(sx + 5, 22), Vector2(sx + 5, 10),
					Vector2(sx, 10),
				]), RED)
			_rect(img, 8, 22, 32, 4, WOOD)
			_rect(img, 10, 26, 4, 17, WOOD)
			_rect(img, 34, 26, 4, 17, WOOD)
			_rect(img, 14, 32, 20, 11, CREAM)
			_disc(img, 24, 37, 4.5, GOLD)
			_ring(img, 24, 37, 4.5, 1.5, WOOD)
		"building.tavern":
			_poly(img, PackedVector2Array([
				Vector2(4, 22), Vector2(24, 6), Vector2(44, 22),
			]), RED)
			_rect(img, 8, 22, 32, 20, CREAM)
			_frame(img, 8, 22, 32, 20, WOOD, 2)
			_line(img, Vector2(8, 32), Vector2(40, 32), WOOD, 2.0)
			_rect(img, 20, 30, 8, 12, WOOD)
			_rect(img, 29, 11, 9, 12, GOLD)
			_rect(img, 37, 14, 4, 6, GOLD)
			_rect(img, 28, 9, 11, 4, CREAM)
			_line(img, Vector2(33, 4), Vector2(33, 9), DARK, 1.5)
		"building.siege_foundry":
			_ring(img, 21, 22, 12.0, 5.0, STONE)
			for index: int in range(8):
				var angle: float = TAU * float(index) / 8.0
				_disc(img, 21.0 + cos(angle) * 14.0, 22.0 + sin(angle) * 14.0, 2.8, STONE)
			_disc(img, 21, 22, 5.0, ORANGE)
			_disc(img, 21, 22, 2.4, YELLOW)
			_line(img, Vector2(22, 38), Vector2(41, 15), WOOD, 3.5)
			_poly(img, PackedVector2Array([
				Vector2(35, 8), Vector2(46, 12), Vector2(42, 20), Vector2(32, 15),
			]), STEEL)
		"building.command_post":
			_rect(img, 12, 22, 24, 20, STONE)
			_frame(img, 12, 22, 24, 20, DARK, 2)
			_rect(img, 14, 16, 20, 6, STONE)
			_rect(img, 14, 14, 4, 4, DARK)
			_rect(img, 22, 14, 4, 4, DARK)
			_rect(img, 30, 14, 4, 4, DARK)
			_rect(img, 21, 32, 6, 10, WOOD)
			_line(img, Vector2(24, 28), Vector2(24, 4), WOOD, 3.0)
			_poly(img, PackedVector2Array([
				Vector2(26, 5), Vector2(42, 8), Vector2(38, 14), Vector2(26, 16),
			]), BLUE)
			_disc(img, 34, 10, 2.2, GOLD)
		"building.university":
			_poly(img, PackedVector2Array([
				Vector2(24, 6), Vector2(43, 14), Vector2(24, 22), Vector2(5, 14),
			]), SLATE)
			_poly(img, PackedVector2Array([
				Vector2(8, 22), Vector2(16, 22), Vector2(16, 36), Vector2(8, 36),
			]), CREAM)
			_poly(img, PackedVector2Array([
				Vector2(32, 22), Vector2(40, 22), Vector2(40, 36), Vector2(32, 36),
			]), CREAM)
			_rect(img, 6, 36, 36, 4, GOLD)
			_rect(img, 21, 16, 6, 20, CREAM)
			_line(img, Vector2(24, 14), Vector2(38, 30), GOLD, 2.0)
			_disc(img, 38, 31, 2.6, GOLD)
		"building.grand_bastion":
			_rect(img, 4, 20, 12, 24, STONE)
			_rect(img, 32, 20, 12, 24, STONE)
			_rect(img, 14, 28, 20, 16, STONE)
			_frame(img, 4, 20, 12, 24, DARK, 2)
			_frame(img, 32, 20, 12, 24, DARK, 2)
			_rect(img, 5, 14, 4, 6, STONE)
			_rect(img, 11, 14, 4, 6, STONE)
			_rect(img, 33, 14, 4, 6, STONE)
			_rect(img, 39, 14, 4, 6, STONE)
			_poly(img, PackedVector2Array([
				Vector2(24, 30), Vector2(30, 33), Vector2(29, 40), Vector2(24, 44),
				Vector2(19, 40), Vector2(18, 33),
			]), GOLD)
			_rect(img, 23, 33, 2, 8, DARK)
			_rect(img, 20, 21, 8, 6, GOLD)
		"building.wooden_bridge":
			_rect(img, 4, 21, 40, 5, WOOD)
			_rect(img, 4, 27, 40, 3, Color("#b38a5a"))
			for post_x: int in [8, 18, 28, 40]:
				_rect(img, post_x - 2, 16, 4, 27, WOOD)
			_line(img, Vector2(5, 17), Vector2(43, 17), Color("#c2a878"), 2.0)
			_line(img, Vector2(5, 40), Vector2(43, 40), TEAL, 2.0)
		"building.dock":
			_rect(img, 8, 22, 32, 5, WOOD)
			_rect(img, 12, 27, 4, 11, WOOD)
			_rect(img, 32, 27, 4, 11, WOOD)
			_rect(img, 20, 27, 4, 11, WOOD)
			_line(img, Vector2(12, 22), Vector2(12, 8), WOOD, 3.0)
			_poly(img, PackedVector2Array([
				Vector2(14, 9), Vector2(28, 12), Vector2(14, 17),
			]), CREAM)
			_line(img, Vector2(12, 8), Vector2(34, 18), CREAM, 1.4)
			_disc(img, 35, 20, 3.2, GOLD)
			_bow_arc(img, Vector2(24, 38), 8.0, 0.15, 1.45, BLUE, 2.0)
			_bow_arc(img, Vector2(24, 38), 8.0, 1.7, 3.0, BLUE, 2.0)
			_bow_arc(img, Vector2(24, 40), 8.0, 0.15, 1.45, TEAL, 2.0)
			_line(img, Vector2(4, 43), Vector2(42, 43), TEAL, 2.0)
		_:
			return false
	return true
