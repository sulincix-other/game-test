class_name HudIconWorkerActions
extends "res://scripts/presentation/skirmish/hud_icon_draw.gd"
## Worker command-menu pictograms: field actions (plant, carry sheep, dismantle,
## repair, drill), the merged Worker tab glyph and one distinct tool glyph per
## worker specialization. Each reads as a single recognisable object at tile
## size; these keys are glyph-only (never swapped for a 3D prop thumbnail).

const LEAF := Color("#6cc24a")
const SOIL := Color("#6b4a2e")
const SKIN := Color("#e0b48c")
const WOOL := Color("#f2ede0")
const BRICK := Color("#b5533c")


## Paints [param key] when it is a worker action glyph; false otherwise.
static func draw_action(img: Image, key: String) -> bool:
	match key:
		"action.plant":
			_draw_plant(img)
		"action.carry_sheep":
			_draw_carry_sheep(img)
		"action.demolish":
			_draw_demolish(img)
		"action.repair":
			_draw_repair(img)
		"action.worker_menu":
			_draw_worker_menu(img)
		"action.drill":
			_draw_drill(img)
		_:
			return false
	return true


## Paints the specialization tool for `specialization.<spec_id>`; unknown ids
## fall back to the generic glyph.
static func draw_specialization(img: Image, key: String) -> void:
	match key.trim_prefix("specialization."):
		"worker.miner":
			_draw_pickaxe(img)
		"worker.farmer":
			_draw_sickle_wheat(img)
		"worker.builder":
			_draw_hammer_bricks(img)
		"worker.lumberjack":
			_draw_axe_log(img)
		"worker.fisherman":
			_draw_rod_fish(img)
		"worker.trader":
			_draw_coin_bag(img)
		"worker.scholar":
			_draw_book_quill(img)
		_:
			_draw_generic(img)


# --- Field actions -------------------------------------------------------------

static func _draw_plant(img: Image) -> void:
	# Green sprout with two broad leaves rising from a soil mound.
	_poly(img, PackedVector2Array([Vector2(6, 44), Vector2(12, 36), Vector2(36, 36), Vector2(42, 44)]), SOIL)
	_line(img, Vector2(24, 37), Vector2(24, 18), FOREST, 3.5)
	_poly(img, PackedVector2Array([Vector2(23, 28), Vector2(13, 27), Vector2(6, 19), Vector2(15, 16), Vector2(23, 22)]), LEAF)
	_poly(img, PackedVector2Array([Vector2(25, 23), Vector2(31, 13), Vector2(42, 9), Vector2(40, 19), Vector2(26, 26)]), LEAF)
	_line(img, Vector2(22, 25), Vector2(11, 20), FOREST, 1.5)
	_line(img, Vector2(26, 23), Vector2(38, 13), FOREST, 1.5)
	_poly(img, PackedVector2Array([Vector2(24, 19), Vector2(20, 11), Vector2(24, 5), Vector2(28, 11)]), LEAF)


static func _draw_carry_sheep(img: Image) -> void:
	# Worker (head + blue tunic) with a woolly sheep slung across the shoulders.
	_poly(img, PackedVector2Array([Vector2(12, 46), Vector2(15, 33), Vector2(33, 33), Vector2(36, 46)]), BLUE)
	_disc(img, 24, 29, 5.5, SKIN)
	for wool: Vector3 in [
		Vector3(10, 18, 6.0), Vector3(17, 14, 6.5), Vector3(25, 13, 6.5), Vector3(32, 16, 6.0),
		Vector3(21, 20, 6.0), Vector3(14, 21, 5.0),
	]:
		_disc(img, wool.x, wool.y, wool.z, WOOL)
	_disc(img, 40, 15, 4.5, SLATE)
	_tri(img, Vector2(37, 10), Vector2(42, 8), Vector2(40, 13), SLATE)
	_disc(img, 41.5, 14.0, 1.0, CREAM)
	_rect(img, 7, 22, 3, 7, SLATE)
	_rect(img, 33, 21, 3, 7, SLATE)
	_line(img, Vector2(15, 32), Vector2(9, 26), SKIN, 3.0)
	_line(img, Vector2(33, 32), Vector2(36, 25), SKIN, 3.0)


static func _draw_demolish(img: Image) -> void:
	# Hammer striking a plank that breaks in two (bridge/ditch dismantle).
	_poly(img, PackedVector2Array([Vector2(3, 36), Vector2(21, 33), Vector2(22, 38), Vector2(4, 42)]), WOOD)
	_poly(img, PackedVector2Array([Vector2(26, 33), Vector2(44, 36), Vector2(43, 42), Vector2(25, 38)]), WOOD)
	_line(img, Vector2(21, 33), Vector2(24, 37), DARK, 1.5)
	_line(img, Vector2(26, 33), Vector2(23, 38), DARK, 1.5)
	_line(img, Vector2(23, 29), Vector2(17, 24), YELLOW, 2.0)
	_line(img, Vector2(25, 29), Vector2(31, 24), YELLOW, 2.0)
	_line(img, Vector2(24, 28), Vector2(24, 22), YELLOW, 2.0)
	_line(img, Vector2(30, 21), Vector2(42, 5), WOOD, 4.0)
	_poly(img, PackedVector2Array([Vector2(16, 12), Vector2(26, 4), Vector2(36, 17), Vector2(26, 24)]), STEEL)


static func _draw_repair(img: Image) -> void:
	# Crossed wrench and hammer.
	_line(img, Vector2(10, 40), Vector2(30, 18), STEEL, 5.0)
	_ring(img, 33, 14, 8.5, 4.5, STEEL)
	_poly(img, PackedVector2Array([Vector2(33, 13), Vector2(40, 4), Vector2(44, 9), Vector2(36, 16)]), CLEAR)
	_disc(img, 10, 40, 3.5, STEEL)
	_line(img, Vector2(38, 40), Vector2(19, 19), WOOD, 4.0)
	_poly(img, PackedVector2Array([Vector2(8, 16), Vector2(18, 6), Vector2(26, 14), Vector2(16, 24)]), GOLD)
	_disc(img, 40, 40, 6.0, FOREST)
	_rect(img, 38, 36, 4, 8, CREAM)
	_rect(img, 36, 38, 8, 4, CREAM)


static func _draw_worker_menu(img: Image) -> void:
	# Worker head in a straw hat with a hammer: the merged Worker actions tab.
	_poly(img, PackedVector2Array([Vector2(8, 46), Vector2(11, 34), Vector2(29, 34), Vector2(32, 46)]), BLUE)
	_disc(img, 20, 26, 7.0, SKIN)
	_rect(img, 6, 17, 28, 4, YELLOW)
	_poly(img, PackedVector2Array([Vector2(12, 17), Vector2(14, 8), Vector2(26, 8), Vector2(28, 17)]), GOLD)
	_rect(img, 13, 14, 14, 2, WOOD)
	_line(img, Vector2(34, 44), Vector2(38, 18), WOOD, 3.5)
	_poly(img, PackedVector2Array([Vector2(30, 14), Vector2(44, 15), Vector2(44, 22), Vector2(30, 21)]), STEEL)


static func _draw_drill(img: Image) -> void:
	# Worker -> arrow -> sword: drill the Worker into a soldier.
	_disc(img, 10, 17, 4.5, SKIN)
	_poly(img, PackedVector2Array([Vector2(4, 36), Vector2(6, 23), Vector2(14, 23), Vector2(16, 36)]), BLUE)
	_line(img, Vector2(18, 27), Vector2(27, 27), GOLD, 3.5)
	_tri(img, Vector2(32, 27), Vector2(25, 21), Vector2(25, 33), GOLD)
	_line(img, Vector2(39, 5), Vector2(39, 32), STEEL, 4.0)
	_tri(img, Vector2(39, 2), Vector2(37, 6), Vector2(41, 6), STEEL)
	_rect(img, 33, 32, 12, 3, GOLD)
	_rect(img, 38, 35, 3, 7, WOOD)
	_disc(img, 39.5, 43.5, 2.2, GOLD)


# --- Specialization tools ------------------------------------------------------

static func _draw_pickaxe(img: Image) -> void:
	_line(img, Vector2(10, 42), Vector2(30, 14), WOOD, 4.0)
	_bow_arc(img, Vector2(28, 28), 17.0, -2.55, -0.55, STEEL, 4.5)
	_disc(img, 37, 40, 4.5, GOLD)
	_poly(img, PackedVector2Array([Vector2(28, 44), Vector2(32, 37), Vector2(38, 35), Vector2(44, 40), Vector2(42, 46)]), STONE)
	_disc(img, 37, 41, 3.0, GOLD)


static func _draw_sickle_wheat(img: Image) -> void:
	_line(img, Vector2(12, 44), Vector2(12, 8), GOLD, 2.5)
	for index: int in range(4):
		var y: float = 10.0 + float(index) * 5.0
		_disc(img, 9.5, y, 2.6, YELLOW)
		_disc(img, 14.5, y + 2.0, 2.6, YELLOW)
	_bow_arc(img, Vector2(30, 22), 12.0, -2.9, 0.9, STEEL, 3.5)
	_line(img, Vector2(37, 31), Vector2(42, 43), WOOD, 4.0)


static func _draw_hammer_bricks(img: Image) -> void:
	for row: int in range(2):
		var y: int = 34 + row * 6
		var offset: int = 0 if row == 0 else 6
		for col: int in range(4):
			_rect(img, 4 + offset + col * 11, y, 9, 4, BRICK)
	_line(img, Vector2(14, 30), Vector2(32, 10), WOOD, 4.0)
	_poly(img, PackedVector2Array([Vector2(24, 4), Vector2(40, 10), Vector2(36, 19), Vector2(20, 13)]), STEEL)


static func _draw_axe_log(img: Image) -> void:
	_rect(img, 6, 34, 34, 10, WOOD)
	_disc(img, 40, 39, 5.0, CREAM)
	_ring(img, 40, 39, 3.0, 1.2, WOOD)
	_line(img, Vector2(12, 30), Vector2(30, 6), WOOD, 4.0)
	_poly(img, PackedVector2Array([Vector2(24, 6), Vector2(36, 3), Vector2(44, 12), Vector2(38, 22), Vector2(28, 15)]), STEEL)


static func _draw_rod_fish(img: Image) -> void:
	_line(img, Vector2(4, 44), Vector2(30, 6), WOOD, 3.0)
	_line(img, Vector2(30, 6), Vector2(36, 24), CREAM, 1.2)
	_poly(img, PackedVector2Array([Vector2(22, 34), Vector2(32, 26), Vector2(42, 34), Vector2(32, 42)]), TEAL)
	_tri(img, Vector2(46, 28), Vector2(41, 34), Vector2(46, 40), TEAL)
	_disc(img, 28, 33, 1.8, DARK)
	_line(img, Vector2(4, 46), Vector2(20, 46), BLUE, 2.0)


static func _draw_coin_bag(img: Image) -> void:
	_poly(img, PackedVector2Array([
		Vector2(14, 18), Vector2(28, 18), Vector2(36, 30), Vector2(34, 42), Vector2(8, 42), Vector2(6, 30),
	]), WOOD)
	_poly(img, PackedVector2Array([Vector2(15, 18), Vector2(11, 9), Vector2(31, 9), Vector2(27, 18)]), WOOD)
	_rect(img, 13, 16, 16, 3, GOLD)
	for index: int in range(3):
		_disc(img, 36, 42 - index * 5, 7.0, GOLD)
		_ring(img, 36, 42 - index * 5, 7.0, 1.2, ORANGE)


static func _draw_book_quill(img: Image) -> void:
	_poly(img, PackedVector2Array([Vector2(4, 16), Vector2(24, 20), Vector2(24, 44), Vector2(4, 40)]), CREAM)
	_poly(img, PackedVector2Array([Vector2(24, 20), Vector2(44, 16), Vector2(44, 40), Vector2(24, 44)]), WOOL)
	_line(img, Vector2(24, 20), Vector2(24, 44), PURPLE, 2.5)
	for y: int in [26, 32, 38]:
		_line(img, Vector2(8, y - 4), Vector2(20, y - 2), SLATE, 1.5)
		_line(img, Vector2(28, y - 2), Vector2(40, y - 4), SLATE, 1.5)
	_line(img, Vector2(30, 24), Vector2(44, 2), WOOL, 3.0)
	_line(img, Vector2(36, 14), Vector2(42, 6), PURPLE, 2.0)
