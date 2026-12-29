class_name HudIconUnits
extends "res://scripts/presentation/skirmish/hud_icon_draw.gd"
## Core land unit glyphs, expansion-roster land units and the shared horse motif.

const NAVAL: Script = preload("res://scripts/presentation/skirmish/hud_icon_naval.gd")
const EXPANSION: Script = preload("res://scripts/presentation/skirmish/hud_icon_units_expansion.gd")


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
			if not _draw_roster_unit(img, key) and not EXPANSION._draw_expansion_unit(img, key):
				_draw_generic(img)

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
			return NAVAL._draw_naval_unit(img, key)
	return true
