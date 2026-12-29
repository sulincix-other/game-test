class_name HudIconNaval
extends "res://scripts/presentation/skirmish/hud_icon_draw.gd"
## Naval unit glyphs (fishing boat through flagship, incl. nation ships).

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
