class_name HudIconResources
extends "res://scripts/presentation/skirmish/hud_icon_draw.gd"
## Resource glyphs: stockpiles, food/animal icons. Hex colors are hoisted to
## constants so drawing never re-parses color strings per icon.

const WOOD_BARK_LIGHT: Color = Color("#f0a041")
const WOOD_BARK_MID: Color = Color("#d07625")
const WOOD_BARK_DARK: Color = Color("#8c431a")
const WOOD_CUT_FACE: Color = Color("#ffe7b4")
const WOOD_CUT_RING: Color = Color("#b56a26")
const WOOD_BARK_HIGHLIGHT: Color = Color("#ffc45f")
const LEAF_GREEN: Color = Color("#53b84a")
const LEAF_LIGHT: Color = Color("#b8ef8f")
const ROCK_MID: Color = Color("#7d95ab")
const ROCK_LIGHT: Color = Color("#c6dcec")
const ROCK_BRIGHT: Color = Color("#eef7ff")
const ROCK_DARK: Color = Color("#42586b")
const ROCK_SHADE: Color = Color("#60798f")
const ROCK_SMALL: Color = Color("#93adc3")
const COIN_BRIGHT: Color = Color("#ffe45c")
const COIN_MID: Color = Color("#ffc82e")
const COIN_DEEP: Color = Color("#b97812")
const COIN_SHINE: Color = Color("#fff6b8")
const COIN_SPARK: Color = Color("#fffdf0")
const MEAT_DARK: Color = Color("#8f1f2b")
const MEAT_RED: Color = Color("#cf3a3c")
const MEAT_LIGHT: Color = Color("#ff7263")
const MEAT_HIGHLIGHT: Color = Color("#ff9a86")
const MEAT_HIGHLIGHT_SOFT: Color = Color("#ffb09c")
const BONE_CREAM: Color = Color("#fff3d6")
const BONE_SHADE: Color = Color("#d9be92")
const DEER_HIDE: Color = Color("#9b6a3e")
const BOAR_HIDE: Color = Color("#6b4a33")
const BOAR_SHADE: Color = Color("#5a3c29")
const BOAR_SNOUT: Color = Color("#c98f86")
const FISH_SCALE: Color = Color("#2f7d80")


static func _draw_resource(img: Image, key: String) -> void:
	match key:
		"resource.wood":
			# Bright crossed logs + green sprout: unmistakable warm-orange wood.
			# Back log (top-left to right), large pale end face on the left.
			_rect(img, 10, 10, 29, 13, WOOD_BARK_MID)
			_rect(img, 12, 11, 25, 4, WOOD_BARK_LIGHT)
			_rect(img, 12, 19, 25, 3, WOOD_BARK_DARK)
			_disc(img, 10, 16, 8.0, WOOD_CUT_FACE)
			_ring(img, 10, 16, 8.0, 2.2, WOOD_BARK_DARK)
			_ring(img, 10, 16, 4.4, 1.6, WOOD_CUT_RING)
			_disc(img, 10, 16, 1.8, WOOD_BARK_DARK)
			# Front log offset lower-right, end face on the right.
			_rect(img, 8, 27, 29, 13, WOOD_BARK_LIGHT)
			_rect(img, 10, 28, 25, 4, WOOD_BARK_HIGHLIGHT)
			_rect(img, 10, 36, 25, 3, WOOD_BARK_MID)
			_disc(img, 37, 33, 8.0, WOOD_CUT_FACE)
			_ring(img, 37, 33, 8.0, 2.2, WOOD_BARK_DARK)
			_ring(img, 37, 33, 4.4, 1.6, WOOD_CUT_RING)
			_disc(img, 37, 33, 1.8, WOOD_BARK_DARK)
			# Fresh green leaf sprout on top: colour + shape cue.
			_poly(img, PackedVector2Array([
				Vector2(31, 12), Vector2(35, 3), Vector2(45, 4), Vector2(42, 13), Vector2(35, 16),
			]), LEAF_GREEN)
			_line(img, Vector2(34, 15), Vector2(40, 8), LEAF_LIGHT, 2.0)
		"resource.stone":
			# Cool blue-grey faceted boulders with sharp angular silhouettes.
			_poly(img, PackedVector2Array([
				Vector2(4, 40), Vector2(9, 25), Vector2(20, 11), Vector2(31, 16),
				Vector2(41, 29), Vector2(36, 42), Vector2(10, 42),
			]), ROCK_MID)
			_poly(img, PackedVector2Array([
				Vector2(20, 11), Vector2(31, 16), Vector2(25, 25), Vector2(12, 24), Vector2(17, 16),
			]), ROCK_LIGHT)
			_poly(img, PackedVector2Array([
				Vector2(25, 25), Vector2(31, 16), Vector2(41, 29), Vector2(36, 42), Vector2(27, 36),
			]), ROCK_DARK)
			_poly(img, PackedVector2Array([
				Vector2(12, 24), Vector2(25, 25), Vector2(27, 36), Vector2(10, 42), Vector2(4, 40), Vector2(9, 25),
			]), ROCK_SHADE)
			_poly(img, PackedVector2Array([
				Vector2(20, 11), Vector2(24, 14), Vector2(18, 20), Vector2(15, 17),
			]), ROCK_BRIGHT)
			# Small secondary rock on the right.
			_poly(img, PackedVector2Array([
				Vector2(31, 42), Vector2(35, 32), Vector2(44, 34), Vector2(46, 42),
			]), ROCK_SMALL)
			_poly(img, PackedVector2Array([
				Vector2(35, 32), Vector2(44, 34), Vector2(40, 37), Vector2(36, 36),
			]), ROCK_LIGHT)
			_line(img, Vector2(25, 25), Vector2(27, 36), ROCK_DARK, 2.0)
			_line(img, Vector2(12, 24), Vector2(10, 42), ROCK_DARK, 2.0)
		"resource.gold":
			# Bright double coin stack with bold shine and white-gold sparkle.
			_disc(img, 31, 17, 12.5, COIN_MID)
			_ring(img, 31, 17, 12.5, 2.6, COIN_DEEP)
			_ring(img, 31, 17, 7.5, 1.6, COIN_BRIGHT)
			_disc(img, 21, 29, 15.5, COIN_DEEP)
			_disc(img, 21, 29, 13.0, COIN_MID)
			_ring(img, 21, 29, 13.0, 2.2, COIN_BRIGHT)
			_poly(img, PackedVector2Array([
				Vector2(21, 18), Vector2(24.5, 25), Vector2(32, 25.5), Vector2(26, 30),
				Vector2(28, 37.5), Vector2(21, 33.5), Vector2(14, 37.5), Vector2(16, 30),
				Vector2(10, 25.5), Vector2(17.5, 25),
			]), COIN_SHINE)
			_disc(img, 21, 28.5, 2.2, COIN_SPARK)
			_line(img, Vector2(33, 11), Vector2(37, 8), COIN_SHINE, 2.6)
			_line(img, Vector2(35, 15), Vector2(40, 14), COIN_SHINE, 2.0)
		"resource.population":
			_disc(img, 24, 15, 8.0, CREAM)
			_poly(img, PackedVector2Array([
				Vector2(9, 42), Vector2(12, 30), Vector2(24, 25), Vector2(36, 30), Vector2(39, 42),
			]), BLUE)
			_rect(img, 21, 26, 6, 16, GOLD)
		_:
			if not _draw_food_resource(img, key):
				_draw_generic(img)

static func _draw_food_resource(img: Image, key: String) -> bool:
	match key:
		"resource.food":
			# Bold red roast drumstick with a big cream bone + green herb sprig.
			# Bone shaft + double knob (top-right).
			_line(img, Vector2(28, 22), Vector2(38, 12), BONE_SHADE, 7.0)
			_line(img, Vector2(28, 22), Vector2(38, 12), BONE_CREAM, 4.8)
			_disc(img, 38, 8, 5.4, BONE_CREAM)
			_disc(img, 43, 13, 5.0, BONE_CREAM)
			_ring(img, 38, 8, 5.4, 1.2, BONE_SHADE)
			_ring(img, 43, 13, 5.0, 1.2, BONE_SHADE)
			# Thick meat body at bottom-left.
			_disc(img, 19, 30, 14.5, MEAT_RED)
			_poly(img, PackedVector2Array([
				Vector2(5, 30), Vector2(10, 19), Vector2(22, 16), Vector2(31, 24),
				Vector2(27, 39), Vector2(15, 43), Vector2(7, 39),
			]), MEAT_RED)
			_poly(img, PackedVector2Array([
				Vector2(8, 38), Vector2(15, 41), Vector2(26, 37), Vector2(30, 31),
				Vector2(27, 40), Vector2(15, 44), Vector2(7, 40),
			]), MEAT_DARK)
			_disc(img, 14, 24, 5.6, MEAT_LIGHT)
			_disc(img, 22, 22, 3.6, MEAT_HIGHLIGHT)
			_disc(img, 12, 33, 2.2, MEAT_HIGHLIGHT_SOFT)
			# Herb leaf accent.
			_poly(img, PackedVector2Array([
				Vector2(7, 15), Vector2(12, 7), Vector2(21, 5), Vector2(18, 12), Vector2(11, 17),
			]), LEAF_GREEN)
			_line(img, Vector2(9, 17), Vector2(16, 9), LEAF_LIGHT, 2.0)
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
			]), DEER_HIDE)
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
			]), BOAR_HIDE)
			_poly(img, PackedVector2Array([
				Vector2(7, 16), Vector2(18, 10), Vector2(18, 28), Vector2(8, 28),
			]), BOAR_SHADE)
			_disc(img, 18, 34, 4.0, BOAR_SNOUT)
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
			]), FISH_SCALE)
			_rect(img, 10, 21, 3, 6, FISH_SCALE)
			_disc(img, 17, 20, 2.0, CREAM)
			_disc(img, 17, 20, 1.0, DARK)
			_line(img, Vector2(22, 17), Vector2(24, 12), CREAM, 2.0)
			_disc(img, 26, 10, 2.6, CREAM)
		_:
			return false
	return true
