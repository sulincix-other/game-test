class_name HudIconActions
extends "res://scripts/presentation/skirmish/hud_icon_draw.gd"
## Action and hero-ability glyphs.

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
		"action.demolish":
			# Hammer breaking a bridge/ditch plank: steel head, wood handle, split boards.
			_line(img, Vector2(10, 34), Vector2(30, 14), WOOD, 4.5)
			_poly(img, PackedVector2Array([
				Vector2(26, 6), Vector2(42, 12), Vector2(37, 22), Vector2(22, 16),
			]), STEEL)
			_rect(img, 6, 38, 16, 4, WOOD)
			_rect(img, 26, 38, 16, 4, WOOD)
			_line(img, Vector2(22, 25), Vector2(20, 36), RED, 2.5)
			_line(img, Vector2(27, 27), Vector2(29, 36), RED, 2.5)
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
