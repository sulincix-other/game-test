class_name HudIconUnitsExpansion
extends "res://scripts/presentation/skirmish/hud_icon_draw.gd"
## Expansion-wave land unit glyphs (roster waves 2 and 3).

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
