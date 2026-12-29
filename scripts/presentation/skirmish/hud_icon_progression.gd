class_name HudIconProgression
extends "res://scripts/presentation/skirmish/hud_icon_draw.gd"
## Progression glyphs: worker specializations, stances, worker roles, ages and
## deterministic technology emblems.

const CATALOG: Script = preload("res://scripts/presentation/skirmish/hud_icon_catalog.gd")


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


static func _draw_tech(img: Image, key: String) -> void:
	# Deterministic per-tech emblem. Known techs use their authored index so
	# every technology gets a unique accent/frame/pip/motif combination; future
	# unknown tech ids fall back to a hash-derived combination.
	var variant: int = CATALOG.tech_variant(key)
	var accent: Color = TECH_ACCENTS[variant % TECH_ACCENTS.size()]
	var shape: int = (variant / TECH_ACCENTS.size()) % 4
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
