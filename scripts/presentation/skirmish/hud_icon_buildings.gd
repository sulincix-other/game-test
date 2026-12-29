class_name HudIconBuildings
extends "res://scripts/presentation/skirmish/hud_icon_draw.gd"
## Building glyphs: core roster, expansion roster and tier/variant buildings.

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
		"building.castle":
			# Stone keep between two round slate-roofed towers, battlemented, dark gate and blue pennant.
			_rect(img, 4, 21, 11, 23, STONE)
			_rect(img, 33, 21, 11, 23, STONE)
			_frame(img, 4, 21, 11, 23, DARK, 2)
			_frame(img, 33, 21, 11, 23, DARK, 2)
			_poly(img, PackedVector2Array([Vector2(3, 21), Vector2(9, 11), Vector2(16, 21)]), SLATE)
			_poly(img, PackedVector2Array([Vector2(32, 21), Vector2(39, 11), Vector2(45, 21)]), SLATE)
			_rect(img, 14, 18, 20, 26, STONE)
			_frame(img, 14, 18, 20, 26, DARK, 2)
			for merlon_x: int in range(15, 33, 6):
				_rect(img, merlon_x, 13, 4, 6, STONE)
			_poly(img, PackedVector2Array([Vector2(16, 15), Vector2(24, 5), Vector2(32, 15)]), RED.darkened(0.12))
			_rect(img, 23, 2, 2, 5, GOLD)
			_poly(img, PackedVector2Array([Vector2(25, 2), Vector2(35, 5), Vector2(25, 9)]), BLUE)
			_rect(img, 20, 30, 8, 14, DARK)
			_rect(img, 23, 30, 2, 14, STEEL)
			_rect(img, 21, 30, 6, 2, STEEL)
			_rect(img, 7, 26, 3, 5, YELLOW)
			_rect(img, 38, 26, 3, 5, YELLOW)
			_rect(img, 16, 23, 3, 4, GOLD)
			_rect(img, 29, 23, 3, 4, GOLD)
			_rect(img, 13, 44, 22, 2, DARK)
		"building.grand_castle":
			_draw_building(img, "building.castle")
			_rect(img, 16, 2, 5, 3, GOLD)
			_rect(img, 27, 2, 5, 3, GOLD)
			_disc(img, 24, 3, 2.4, GOLD)
			_rect(img, 13, 43, 22, 3, GOLD)
			_line(img, Vector2(14, 19), Vector2(14, 30), GOLD, 1.6)
			_line(img, Vector2(34, 19), Vector2(34, 30), GOLD, 1.6)
		_:
			if not _draw_roster_building(img, key) and not _draw_expansion_building(img, key):
				_draw_generic(img)


# --- Expansion roster buildings -------------------------------------------------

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
		"building.ditch":
			# Earth banks around a dark cut, teal water channel and plank bridge.
			_poly(img, PackedVector2Array([
				Vector2(4, 8), Vector2(14, 8), Vector2(17, 43), Vector2(4, 43),
			]), Color("#6b4f32"))
			_poly(img, PackedVector2Array([
				Vector2(34, 8), Vector2(44, 8), Vector2(44, 43), Vector2(31, 43),
			]), Color("#6b4f32"))
			_rect(img, 14, 10, 20, 32, DARK)
			_poly(img, PackedVector2Array([
				Vector2(15, 14), Vector2(33, 14), Vector2(31, 40), Vector2(17, 40),
			]), TEAL)
			_line(img, Vector2(18, 19), Vector2(30, 17), Color("#7fd4c8"), 2.0)
			_line(img, Vector2(18, 36), Vector2(30, 38), BLUE, 1.8)
			_rect(img, 9, 23, 30, 5, WOOD)
			for plank_x: int in range(12, 39, 5):
				_line(img, Vector2(plank_x, 23), Vector2(plank_x, 28), DARK, 1.0)
			_rect(img, 8, 21, 32, 2, Color("#c2a878"))
			_disc(img, 24, 34, 2.4, YELLOW)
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


# --- Roster expansion buildings -------------------------------------------------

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
