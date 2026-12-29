class_name HudThemeMotion
extends RefCounted
## Subtle hover/pressed scale transitions for themed HUD buttons and tiles.
## Scaling is a visual transform around the control centre: it never changes
## layout, container sizing or the button's own hit rect at rest, and it is
## skipped whenever GameSettings reduced motion is enabled. Idempotent per
## button via metadata so tile reuse/signature paths stay cheap.

const HOVER_SCALE: float = 1.02
const PRESSED_SCALE: float = 0.98
const HOVER_SECONDS: float = 0.09
const PRESS_SECONDS: float = 0.05


## Attaches the transition handlers to [param button] once. Safe to call on
## rebuilt/reused buttons; existing hooks are preserved.
static func attach(button: BaseButton, hover_scale: float = HOVER_SCALE, pressed_scale: float = PRESSED_SCALE) -> void:
	if button == null or button.has_meta(&"hud_motion"):
		return
	button.set_meta(&"hud_motion", true)
	button.set_meta(&"hud_motion_hover_scale", hover_scale)
	button.set_meta(&"hud_motion_pressed_scale", pressed_scale)
	button.set_meta(&"hud_motion_hovered", false)
	button.pivot_offset = button.size * 0.5
	button.mouse_entered.connect(_on_mouse_entered.bind(button))
	button.mouse_exited.connect(_on_mouse_exited.bind(button))
	button.button_down.connect(_on_button_down.bind(button))
	button.button_up.connect(_on_button_up.bind(button))
	button.resized.connect(_on_resized.bind(button))


## Restores resting scale (used when a reused tile becomes disabled/dim or
## when the pointer leaves while a press animation is still running).
static func reset(button: BaseButton) -> void:
	if button == null or not is_instance_valid(button):
		return
	button.set_meta(&"hud_motion_hovered", false)
	_kill_tween(button)
	if button.scale != Vector2.ONE:
		button.scale = Vector2.ONE


static func _on_mouse_entered(button: BaseButton) -> void:
	if button == null or not is_instance_valid(button):
		return
	button.set_meta(&"hud_motion_hovered", true)
	if button.disabled:
		return
	var hover_scale: float = float(button.get_meta(&"hud_motion_hover_scale", HOVER_SCALE))
	_animate(button, Vector2(hover_scale, hover_scale), HOVER_SECONDS)


static func _on_mouse_exited(button: BaseButton) -> void:
	if button == null or not is_instance_valid(button):
		return
	button.set_meta(&"hud_motion_hovered", false)
	_animate(button, Vector2.ONE, HOVER_SECONDS)


static func _on_button_down(button: BaseButton) -> void:
	if button == null or not is_instance_valid(button) or button.disabled:
		return
	var pressed_scale: float = float(button.get_meta(&"hud_motion_pressed_scale", PRESSED_SCALE))
	_animate(button, Vector2(pressed_scale, pressed_scale), PRESS_SECONDS)


static func _on_button_up(button: BaseButton) -> void:
	if button == null or not is_instance_valid(button):
		return
	if bool(button.get_meta(&"hud_motion_hovered", false)) and not button.disabled:
		var hover_scale: float = float(button.get_meta(&"hud_motion_hover_scale", HOVER_SCALE))
		_animate(button, Vector2(hover_scale, hover_scale), HOVER_SECONDS)
	else:
		_animate(button, Vector2.ONE, HOVER_SECONDS)


static func _on_resized(button: BaseButton) -> void:
	if button == null or not is_instance_valid(button):
		return
	button.pivot_offset = button.size * 0.5


static func _animate(button: BaseButton, target: Vector2, seconds: float) -> void:
	if not button.is_inside_tree():
		button.scale = target
		return
	_kill_tween(button)
	if GameSettings.is_reduced_motion():
		button.scale = Vector2.ONE
		return
	if button.scale.is_equal_approx(target):
		return
	button.pivot_offset = button.size * 0.5
	var tween: Tween = button.create_tween()
	tween.set_ease(Tween.EASE_OUT)
	tween.set_trans(Tween.TRANS_QUAD)
	tween.tween_property(button, "scale", target, seconds)
	button.set_meta(&"hud_motion_tween", tween)


static func _kill_tween(button: BaseButton) -> void:
	if button.has_meta(&"hud_motion_tween"):
		var raw: Variant = button.get_meta(&"hud_motion_tween")
		if raw is Tween:
			var tween: Tween = raw as Tween
			if tween.is_valid():
				tween.kill()
		button.remove_meta(&"hud_motion_tween")
