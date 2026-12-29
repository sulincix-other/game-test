class_name HudIconDraw
extends RefCounted
## Shared 48x48 RGBA8 procedural icon palette, drawing primitives and motif
## helpers. Presentation-only: glyph modules extend this script and paint into
## a fresh [Image] created by [method _canvas].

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
const TECH_ACCENTS: Array[Color] = [GOLD, BLUE, RED, FOREST, PURPLE, TEAL]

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


static func _bow_arc(img: Image, center: Vector2, radius: float, a0: float, a1: float, color: Color, thickness: float) -> void:
	var steps: int = 16
	var previous: Vector2 = center + Vector2(cos(a0), sin(a0)) * radius
	for step: int in range(1, steps + 1):
		var angle: float = lerpf(a0, a1, float(step) / float(steps))
		var point: Vector2 = center + Vector2(cos(angle), sin(angle)) * radius
		_line(img, previous, point, color, thickness)
		previous = point

static func _draw_generic(img: Image) -> void:
	_poly(img, PackedVector2Array([Vector2(24, 5), Vector2(43, 24), Vector2(24, 43), Vector2(5, 24)]), SLATE)
	_frame(img, 10, 10, 28, 28, GOLD, 2)
	_disc(img, 24, 24, 6.0, CREAM)
