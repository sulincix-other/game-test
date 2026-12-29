class_name SkirmishCommandMenuCostOverlay
extends Control
## Single shared draw layer per command section that renders all visible tile
## cost strips in one canvas item (see SkirmishCommandMenuCostStrip.draw_batch).
## Non-interactive and clipped by the section body, placed above the tile grid.

var _strips: Array[SkirmishCommandMenuCostStrip] = []
var _locks: Array[TextureRect] = []
var _lock_texture: Texture2D = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_strips(
	strips: Array[SkirmishCommandMenuCostStrip],
	locks: Array[TextureRect] = []
) -> void:
	_strips = strips
	_locks = locks
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()


func _draw() -> void:
	var xform: Transform2D = get_global_transform().affine_inverse()
	if not _strips.is_empty():
		SkirmishCommandMenuCostStrip.draw_batch(self, _strips, xform)
	if _locks.is_empty():
		return
	if _lock_texture == null:
		_lock_texture = SkirmishHudIcons.get_icon(&"action.lock")
	if _lock_texture == null:
		return
	for raw_lock: Variant in _locks:
		if raw_lock == null or not is_instance_valid(raw_lock as Object):
			continue
		var lock_icon: TextureRect = raw_lock as TextureRect
		if not lock_icon.is_visible_in_tree():
			continue
		var host: Control = lock_icon.get_parent() as Control
		if host == null or not host.is_visible_in_tree():
			continue
		var grid: Control = host.get_parent() as Control
		var rect: Rect2
		if grid != null:
			var grid_xform: Transform2D = xform * grid.get_global_transform()
			rect = grid_xform * Rect2(host.position + lock_icon.position, lock_icon.size)
		else:
			rect = xform * lock_icon.get_global_rect()
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		draw_texture_rect(_lock_texture, rect, false, host.modulate)
