class_name HeroModeOverlay
extends CanvasLayer
## Presentation-only overlay for the nation hero: a third-person HUD
## (crosshair, hero name, health bar, controls line, ranged status/aim chip,
## transient toast) plus a bottom-centre Town Center recall notice shown only
## while the hero is dead and awaiting a paid recall. No RTS-mode "Hero Mode"
## hint chip is drawn.
##
## Signal-driven and polled at [constant POLL_INTERVAL] instead of rebuilding
## every frame: mode toggles, hero spawn/death and aim/attack events refresh
## immediately; health and recall notice refresh at 10 Hz. Reads hero state
## and the recall cost/eligibility from the authoritative world (duck-typed,
## degrades to a plain notice when the recall API is absent) and never mutates
## gameplay or requests a recall itself.

const BG_COLOR := Color(0.0706, 0.0863, 0.1098, 0.93)
const BORDER_COLOR := Color(0.78, 0.635, 0.353, 0.55)
const GOLD_COLOR := Color(0.92, 0.80, 0.52, 1.0)
const TEXT_COLOR := Color(0.94, 0.94, 0.92, 1.0)
const MUTED_COLOR := Color(0.72, 0.76, 0.80, 0.95)
const HP_FILL_COLOR := Color(0.44, 0.76, 0.42, 1.0)
const HP_LOW_COLOR := Color(0.86, 0.36, 0.28, 1.0)
const HP_BACK_COLOR := Color(0.16, 0.18, 0.21, 0.95)
const TOAST_SECONDS: float = 1.5
const POLL_INTERVAL: float = 0.1
const ATTACK_FLASH_SECONDS: float = 0.22
const RECALL_TEXT_FORMAT: String = "%s has fallen — recall at the Town Center"
const RECALL_NO_TC_TEXT_FORMAT: String = "%s has fallen — build a Town Center to recall"
const RECALL_COST_ORDER: Array[StringName] = [&"gold", &"food", &"wood", &"stone"]
const CONTROLS_TEXT: String = "WASD Move  ·  Mouse Look  ·  RMB Aim  ·  LMB Shoot / Strike  ·  Shift Sprint  ·  T Back to RTS"
const AIM_CHIP_TEXT: String = "Aim: RMB  ·  Shoot: LMB"
const RANGED_MISS_TOAST_INTERVAL_SECONDS: float = 0.6
const COOLDOWN_READY_EPSILON: float = 0.05
const MOUNTED_CHIP_TEXT_FORMAT: String = "Mounted · +%d%% speed"

var _world: Node = null
var _controller: HeroThirdPersonController = null
var _local_player_id: int = 1
var _built: bool = false
var _respawn_panel: PanelContainer = null
var _respawn_label: Label = null
var _hero_root: Control = null
var _hero_card: PanelContainer = null
var _crosshair: Control = null
var _hero_name_label: Label = null
var _health_bar: Control = null
var _health_text_label: Label = null
var _controls_label: Label = null
var _ranged_status_label: Label = null
var _aim_chip_panel: PanelContainer = null
var _aim_chip_label: Label = null
var _skill_bar: HeroSkillBar = null
var _mounted_chip_panel: PanelContainer = null
var _mounted_chip_label: Label = null
var _ranged_aiming: bool = false
var _aim_marker: HeroAimMarker = null
var _aim_readout_label: Label = null
var _aim_readout_cache: String = ""
var _aim_marker_state: StringName = &"neutral"
var _ranged_status_cache: String = ""
var _miss_feedback_cooldown: float = 0.0
var _ignore_next_attack_flash: bool = false
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_remaining: float = 0.0
var _respawn_text_cache: String = ""
var _last_hero_name: String = ""
var _name_text_cache: String = ""
var _health_text_cache: String = ""
var _health_ratio: float = 1.0
var _last_health_bar_ratio: float = -1.0
var _poll_elapsed: float = 0.0
var _crosshair_flash: float = 0.0
var _crosshair_flash_hit: bool = false
var _world_connections: Array = []


func _ready() -> void:
	layer = 12
	_ensure_built()


## Binds the overlay to the live world and the hero controller.
func configure(world: Node, controller: HeroThirdPersonController, local_player_id: int = 1) -> void:
	_world = world
	_local_player_id = local_player_id
	_disconnect_world_signals()
	if _world != null and is_instance_valid(_world):
		_connect_world_signal(&"hero_spawned", _on_world_roster_changed)
		_connect_world_signal(&"hero_died", _on_world_roster_changed)
		_connect_world_signal(&"hero_mount_changed", _on_world_roster_changed)
	if _controller != controller:
		_disconnect_controller_signals()
		_controller = controller
		if _controller != null and is_instance_valid(_controller):
			_controller.feedback.connect(_on_feedback)
			_controller.hero_mode_changed.connect(_on_hero_mode_changed)
			_controller.aim_target_changed.connect(_on_aim_target_changed)
			_controller.attack_performed.connect(_on_attack_performed)
			_controller.ranged_aim_changed.connect(_on_ranged_aim_changed)
			_controller.ranged_shot_fired.connect(_on_ranged_shot_fired)
			_controller.ranged_shot_resolved.connect(_on_ranged_shot_resolved)
			_ignore_next_attack_flash = false
			_crosshair_flash = 0.0
			_miss_feedback_cooldown = 0.0
			_apply_crosshair_flash()
			if _crosshair != null and _crosshair.has_method("set_target_in_reach"):
				_crosshair.call("set_target_in_reach", _controller.get_aim_target() > 0)
			_ranged_aiming = false
			_aim_marker_state = &"neutral"
			_apply_ranged_aim_visuals()
	_ensure_built()
	_refresh()


## True only while the fallen-hero Town Center recall notice is on screen.
func is_respawn_notice_visible() -> bool:
	_ensure_built()
	return _respawn_panel != null and _respawn_panel.visible


func is_hero_hud_visible() -> bool:
	_ensure_built()
	return _hero_root != null and _hero_root.visible


func is_toast_visible() -> bool:
	_ensure_built()
	return _toast_panel != null and _toast_panel.visible


func get_respawn_notice_text() -> String:
	return _respawn_label.text if _respawn_label != null else ""


func get_hero_name_text() -> String:
	return _hero_name_label.text if _hero_name_label != null else ""


func get_health_text() -> String:
	return _health_text_label.text if _health_text_label != null else ""


func get_controls_text() -> String:
	return _controls_label.text if _controls_label != null else ""


func get_toast_text() -> String:
	return _toast_label.text if _toast_label != null else ""


## True while the crosshair is highlighting a hostile inside the aim reach.
func is_crosshair_target_locked() -> bool:
	_ensure_built()
	if _crosshair != null and _crosshair.has_method("is_target_in_reach"):
		return bool(_crosshair.call("is_target_in_reach"))
	return false


## True briefly after a strike while the crosshair pulse ring is fading out.
func is_attack_flash_active() -> bool:
	return _crosshair_flash > 0.0


## True while ranged aiming (RMB hold) is shown on the crosshair.
func is_ranged_aim_active() -> bool:
	return _ranged_aiming


## Range / reload line under the hero card ("" when the hero has no ranged attack).
func get_ranged_status_text() -> String:
	if _hero_root == null or not _hero_root.visible or _ranged_status_label == null or not _ranged_status_label.visible:
		return ""
	return _ranged_status_label.text


func is_aim_chip_visible() -> bool:
	return _aim_chip_panel != null and _aim_chip_panel.visible


func get_aim_chip_text() -> String:
	return _aim_chip_label.text if _aim_chip_label != null else ""

func get_ranged_aim_readout_text() -> String:
	return _aim_readout_label.text if _aim_readout_label != null and _aim_readout_label.visible else ""
func is_ranged_aim_marker_visible() -> bool:
	return _aim_marker != null and _aim_marker.visible and _hero_root != null and _hero_root.visible
func get_ranged_aim_marker_state() -> StringName:
	return _aim_marker_state
func get_ranged_aim_marker_screen_position() -> Vector2:
	return _aim_marker.size * 0.5 + _aim_marker.position if _aim_marker != null else Vector2.ZERO


## True while the hero-mode skill bar (keys 1-4) is on screen with slots.
func is_skill_bar_visible() -> bool:
	_ensure_built()
	return _hero_root != null and _hero_root.visible and _skill_bar != null and _skill_bar.is_bar_visible()


## Ability ids shown in the skill bar slots, in HUD order (keys 1..4).
func get_skill_slot_ability_ids() -> Array[StringName]:
	if not is_skill_bar_visible():
		return []
	return _skill_bar.get_ability_ids()


## Key hint shown in [param slot] ("1".."4"), or "" when the slot is hidden.
func get_skill_slot_key_text(slot: int) -> String:
	if not is_skill_bar_visible():
		return ""
	return _skill_bar.get_slot_key_text(slot)


## Skill title of [param slot] ("" when the slot is hidden).
func get_skill_slot_name(slot: int) -> String:
	if not is_skill_bar_visible():
		return ""
	return _skill_bar.get_slot_name(slot)


## Cooldown / state text of [param slot] ("Ready", "12.3s", "No targets").
func get_skill_slot_cooldown_text(slot: int) -> String:
	if not is_skill_bar_visible():
		return ""
	return _skill_bar.get_slot_state_text(slot)


## True when [param slot] is shown and currently usable.
func is_skill_slot_ready(slot: int) -> bool:
	if not is_skill_bar_visible():
		return false
	return _skill_bar.is_slot_ready(slot)


## True while the mounted indicator chip is shown in the hero card.
func is_mounted_chip_visible() -> bool:
	_ensure_built()
	return _mounted_chip_panel != null and _mounted_chip_panel.visible and _hero_root != null and _hero_root.visible


func get_mounted_chip_text() -> String:
	return _mounted_chip_label.text if _mounted_chip_label != null else ""


## Updates the ranged-aim reticle look and the aim chip.
func set_ranged_aim(active: bool) -> void:
	if _ranged_aiming == active:
		_apply_ranged_aim_visuals()
		return
	_ranged_aiming = active
	_apply_ranged_aim_visuals()
	_refresh()


## Forces an immediate refresh (tests / tools); the regular poll is 10 Hz.
func refresh_now() -> void:
	_poll_elapsed = 0.0
	_refresh()


func _process(delta: float) -> void:
	if _toast_remaining > 0.0:
		_toast_remaining = maxf(_toast_remaining - delta, 0.0)
		if _toast_remaining <= 0.0 and _toast_panel != null and _toast_panel.visible:
			_toast_panel.visible = false
	if _crosshair_flash > 0.0:
		_crosshair_flash = maxf(_crosshair_flash - delta, 0.0)
		_apply_crosshair_flash()
	if _miss_feedback_cooldown > 0.0:
		_miss_feedback_cooldown = maxf(_miss_feedback_cooldown - delta, 0.0)
	if _ranged_aiming:
		_update_ranged_aim_marker()
	_poll_elapsed += maxf(delta, 0.0)
	if _poll_elapsed >= POLL_INTERVAL:
		_poll_elapsed = 0.0
		_refresh()


func _on_feedback(message: String, is_error: bool) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	_toast_label.text = message
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.62, 1.0) if is_error else TEXT_COLOR)
	_toast_panel.visible = true
	_toast_remaining = TOAST_SECONDS


func _on_hero_mode_changed(_active: bool) -> void:
	_refresh()


func _on_world_roster_changed(_player_id: int = 0, _second: Variant = null) -> void:
	_refresh()


func _on_aim_target_changed(target_id: int) -> void:
	if _crosshair != null and _crosshair.has_method("set_target_in_reach"):
		_crosshair.call("set_target_in_reach", target_id > 0)


func _on_attack_performed(target_id: int) -> void:
	if _ignore_next_attack_flash:
		# Ranged fire also reports attack_performed; its flash waits for shot_resolved.
		_ignore_next_attack_flash = false
		return
	_crosshair_flash = ATTACK_FLASH_SECONDS
	_crosshair_flash_hit = target_id > 0
	_apply_crosshair_flash()


func _on_ranged_shot_fired(_result: Dictionary) -> void:
	_ignore_next_attack_flash = true


func _on_ranged_aim_changed(active: bool) -> void:
	set_ranged_aim(active)


func _on_ranged_shot_resolved(shot: Dictionary) -> void:
	if int(shot.get("owner_player_id", _local_player_id)) != _local_player_id:
		return
	var hit: bool = bool(shot.get("hit", false))
	if hit:
		_crosshair_flash = ATTACK_FLASH_SECONDS
		_crosshair_flash_hit = true
		_apply_crosshair_flash()
		var dealt: int = roundi(maxf(float(shot.get("applied_damage", 0.0)), 0.0))
		_on_feedback("Hit for %d" % dealt, false)
		return
	# Muted flash + toast, throttled so a stream of misses cannot spam.
	if _miss_feedback_cooldown > 0.0:
		return
	_miss_feedback_cooldown = RANGED_MISS_TOAST_INTERVAL_SECONDS
	_crosshair_flash = ATTACK_FLASH_SECONDS
	_crosshair_flash_hit = false
	_apply_crosshair_flash()
	_on_feedback("Missed.", false)


func _apply_ranged_aim_visuals() -> void:
	if _crosshair != null and _crosshair.has_method("set_ranged_aim"):
		_crosshair.call("set_ranged_aim", _ranged_aiming)
	if _aim_chip_panel != null:
		_aim_chip_panel.visible = _ranged_aiming
	_update_ranged_aim_marker()

func _update_ranged_aim_marker() -> void:
	if _aim_marker == null or _aim_readout_label == null:
		return
	var aiming: bool = _ranged_aiming and _controller != null and is_instance_valid(_controller) and _controller.is_hero_mode_active() and _hero_root != null and _hero_root.visible
	if not aiming:
		_aim_marker.visible = false
		_aim_readout_label.visible = false
		return
	var info: Dictionary = _controller.get_ranged_aim_info()
	var readout: String = HeroAimMarker.format_readout(info)
	if _aim_readout_cache != readout:
		_aim_readout_cache = readout
		_aim_readout_label.text = readout
	_aim_readout_label.visible = not readout.is_empty()
	var camera: Camera3D = _controller.get_camera()
	var point: Vector3 = info.get("aim_point", Vector3.ZERO) as Vector3
	var marker_visible: bool = bool(info.get("valid", false)) and camera != null and not camera.is_position_behind(point)
	_aim_marker_state = StringName(info.get("state", &"neutral")) if bool(info.get("valid", false)) else &"neutral"
	_aim_marker.set_state(_aim_marker_state)
	if marker_visible:
		var screen: Vector2 = camera.unproject_position(point)
		_aim_marker.position = screen - _aim_marker.size * 0.5
	_aim_marker.visible = marker_visible


func _apply_crosshair_flash() -> void:
	if _crosshair != null and _crosshair.has_method("set_flash"):
		_crosshair.call("set_flash", _crosshair_flash / ATTACK_FLASH_SECONDS, _crosshair_flash_hit)


func _refresh() -> void:
	if not _built:
		return
	var heroes_enabled: bool = _is_heroes_enabled()
	var active: bool = _controller != null and is_instance_valid(_controller) and _controller.is_hero_mode_active()
	var hero: SkirmishUnitEntity = _get_hero_unit() if heroes_enabled else null
	var hud_visible: bool = heroes_enabled and active and hero != null
	_set_visible_if_changed(_hero_root, hud_visible)
	if not hud_visible:
		_update_ranged_aim_marker()
	if hero != null:
		_last_hero_name = hero.get_display_name()
	# Only the fallen-hero Town Center recall notice uses the bottom-centre
	# panel; living heroes in RTS view show no hint chip at all.
	var notice_text: String = ""
	if heroes_enabled and not active and hero == null and _is_local_hero_fallen():
		notice_text = _build_recall_notice_text()
	_set_respawn_text(notice_text)
	_set_visible_if_changed(_respawn_panel, not notice_text.is_empty())
	if not hud_visible or hero == null:
		return
	var health: float = hero.get_health()
	var max_health: float = maxf(hero.get_max_health(), 1.0)
	_set_label_text(_hero_name_label, hero.get_display_name(), "_name_text_cache")
	_health_ratio = clampf(health / max_health, 0.0, 1.0)
	_set_label_text(_health_text_label, "%d / %d" % [int(ceil(health)), int(round(max_health))], "_health_text_cache")
	if not is_equal_approx(_health_ratio, _last_health_bar_ratio):
		_last_health_bar_ratio = _health_ratio
		if _health_bar != null and _health_bar.has_method("set_ratio"):
			_health_bar.call("set_ratio", _health_ratio)
	_update_ranged_status(hero)
	_update_skill_bar(hero)
	_update_mounted_chip()


func _is_mounted() -> bool:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("is_hero_mounted"):
		return false
	return bool(_world.call("is_hero_mounted", _local_player_id))


func _update_skill_bar(hero: SkirmishUnitEntity) -> void:
	if _skill_bar == null:
		return
	var entries: Array[Dictionary] = []
	if hero != null and _world != null and is_instance_valid(_world) and _world.has_method("get_hero_skills"):
		var raw: Variant = _world.call("get_hero_skills", _local_player_id)
		if raw is Array:
			for item: Variant in raw as Array:
				if item is Dictionary and entries.size() < HeroSkillBar.SLOT_COUNT:
					entries.append(item as Dictionary)
	_skill_bar.update_entries(entries, _is_mounted())


func _update_mounted_chip() -> void:
	_set_visible_if_changed(_mounted_chip_panel, _is_mounted())


func _update_ranged_status(hero: SkirmishUnitEntity) -> void:
	var text: String = ""
	if hero != null and _world != null and is_instance_valid(_world) and _world.has_method("get_hero_ranged_service"):
		var raw: Variant = _world.call("get_hero_ranged_service")
		if raw is HeroRangedAttackService:
			var service: HeroRangedAttackService = raw as HeroRangedAttackService
			var definition: HeroDefinition = service.get_ranged_definition(_local_player_id, hero.entity_id)
			if definition != null and definition.has_ranged_attack():
				var kind: StringName = SkirmishHeroRangedRules.resolve_projectile_kind(definition)
				var remaining: float = service.get_cooldown_remaining(hero.entity_id)
				var cooldown_text: String = "Reloading %.1fs" % remaining if remaining > COOLDOWN_READY_EPSILON else "Ready"
				text = "Range %d m · %s · %s" % [roundi(definition.ranged_range), String(kind), cooldown_text]
	_set_ranged_status_text(text)


func _set_ranged_status_text(text: String) -> void:
	if _ranged_status_label == null:
		return
	if _ranged_status_cache != text:
		_ranged_status_cache = text
		_ranged_status_label.text = text
		_ranged_status_label.visible = not text.is_empty()


func _set_visible_if_changed(node: CanvasItem, visible_now: bool) -> void:
	if node != null and node.visible != visible_now:
		node.visible = visible_now


func _set_respawn_text(text: String) -> void:
	if text == _respawn_text_cache or _respawn_label == null:
		return
	_respawn_text_cache = text
	_respawn_label.text = text


func _set_label_text(label: Label, text: String, cache_key: String) -> void:
	if label == null:
		return
	var current: String = String(get(cache_key))
	if current == text:
		return
	set(cache_key, text)
	label.text = text


func _connect_world_signal(signal_name: StringName, callback: Callable) -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_signal(signal_name):
		return
	var sig: Signal = Signal(_world, signal_name)
	if not sig.is_connected(callback):
		sig.connect(callback)
		_world_connections.append([sig, callback])


func _disconnect_world_signals() -> void:
	for entry: Variant in _world_connections:
		if not (entry is Array) or (entry as Array).size() != 2:
			continue
		var sig: Signal = (entry as Array)[0] as Signal
		var callback: Callable = (entry as Array)[1] as Callable
		var target: Object = sig.get_object()
		if target != null and is_instance_valid(target) and sig.is_connected(callback):
			sig.disconnect(callback)
	_world_connections.clear()


func _disconnect_controller_signals() -> void:
	if _controller == null or not is_instance_valid(_controller):
		return
	if _controller.feedback.is_connected(_on_feedback):
		_controller.feedback.disconnect(_on_feedback)
	if _controller.hero_mode_changed.is_connected(_on_hero_mode_changed):
		_controller.hero_mode_changed.disconnect(_on_hero_mode_changed)
	if _controller.aim_target_changed.is_connected(_on_aim_target_changed):
		_controller.aim_target_changed.disconnect(_on_aim_target_changed)
	if _controller.attack_performed.is_connected(_on_attack_performed):
		_controller.attack_performed.disconnect(_on_attack_performed)
	if _controller.ranged_aim_changed.is_connected(_on_ranged_aim_changed):
		_controller.ranged_aim_changed.disconnect(_on_ranged_aim_changed)
	if _controller.ranged_shot_fired.is_connected(_on_ranged_shot_fired):
		_controller.ranged_shot_fired.disconnect(_on_ranged_shot_fired)
	if _controller.ranged_shot_resolved.is_connected(_on_ranged_shot_resolved):
		_controller.ranged_shot_resolved.disconnect(_on_ranged_shot_resolved)
	_ignore_next_attack_flash = false


func _is_heroes_enabled() -> bool:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("is_heroes_enabled"):
		return false
	return bool(_world.call("is_heroes_enabled"))


func _get_hero_unit() -> SkirmishUnitEntity:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_hero_unit"):
		return null
	return _world.call("get_hero_unit", _local_player_id) as SkirmishUnitEntity


## True while the local hero is dead and awaiting a Town Center recall.
## Uses the recall API when present; old worlds fall back to the deprecated
## timer (which is only > 0 while a dead hero is waiting to respawn).
func _is_local_hero_fallen() -> bool:
	if _world == null or not is_instance_valid(_world):
		return false
	if _world.has_method("has_fallen_hero"):
		return bool(_world.call("has_fallen_hero", _local_player_id))
	if _world.has_method("get_hero_respawn_remaining"):
		return float(_world.call("get_hero_respawn_remaining", _local_player_id)) > 0.0
	return false


func _build_recall_notice_text() -> String:
	var recall: Dictionary = _get_can_recall_hero()
	var reason: StringName = _get_recall_reason(recall)
	if reason == &"hero_alive" or reason == &"no_fallen_hero" or reason == &"heroes_disabled" \
			or reason == &"match_over" or reason == &"eliminated":
		return ""
	var hero_name: String = _get_fallen_hero_name(recall)
	if reason == &"town_center_required":
		return RECALL_NO_TC_TEXT_FORMAT % hero_name
	var text: String = RECALL_TEXT_FORMAT % hero_name
	var cost_text: String = _format_recall_cost(_get_recall_cost(recall))
	if not cost_text.is_empty():
		text += " (%s)" % cost_text
	if reason == &"not_enough_resources":
		var missing_text: String = _format_recall_cost(_get_recall_missing(recall))
		if missing_text.is_empty():
			text += " — not enough resources"
		else:
			text += " — need %s" % missing_text
	return text


func _get_can_recall_hero() -> Dictionary:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("can_recall_hero"):
		return {}
	var raw: Variant = _world.call("can_recall_hero", _local_player_id)
	if raw is Dictionary:
		return raw as Dictionary
	return {}


func _get_recall_reason(recall: Dictionary) -> StringName:
	var raw: Variant = recall.get("reason", &"")
	if raw is StringName:
		return raw as StringName
	if raw is String:
		return StringName(raw as String)
	return &""


func _get_recall_cost(recall: Dictionary) -> Dictionary:
	var raw: Variant = recall.get("cost", null)
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return raw as Dictionary
	if _world != null and is_instance_valid(_world) and _world.has_method("get_hero_recall_cost"):
		var world_cost: Variant = _world.call("get_hero_recall_cost", _local_player_id)
		if world_cost is Dictionary:
			return world_cost as Dictionary
	return {}


func _get_recall_missing(recall: Dictionary) -> Dictionary:
	var raw: Variant = recall.get("missing", null)
	if raw is Dictionary:
		return raw as Dictionary
	return {}


## Compact cost text in a fixed order, omitting zero/negative amounts.
func _format_recall_cost(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for key: StringName in RECALL_COST_ORDER:
		var raw: Variant = cost.get(key, null)
		if raw == null:
			raw = cost.get(String(key), null)
		if raw == null:
			continue
		var amount: int = roundi(float(raw))
		if amount > 0:
			parts.append("%d %s" % [amount, String(key)])
	return ", ".join(parts)


func _get_fallen_hero_name(recall: Dictionary) -> String:
	var recall_name: String = String(recall.get("hero_name", ""))
	if not recall_name.is_empty():
		_last_hero_name = recall_name
		return recall_name
	var definition_name: String = _get_hero_definition_name()
	if not definition_name.is_empty():
		_last_hero_name = definition_name
		return definition_name
	return _last_hero_name if not _last_hero_name.is_empty() else "Hero"


func _get_hero_definition_name() -> String:
	if _world != null and is_instance_valid(_world) and _world.has_method("get_player_hero_definition"):
		var definition: HeroDefinition = _world.call("get_player_hero_definition", _local_player_id) as HeroDefinition
		if definition != null:
			return definition.display_name
	return ""

func _build_styles() -> Dictionary:
	var panel := StyleBoxFlat.new()
	panel.bg_color = BG_COLOR
	panel.border_color = BORDER_COLOR
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(6)
	panel.content_margin_left = 16.0
	panel.content_margin_right = 16.0
	panel.content_margin_top = 8.0
	panel.content_margin_bottom = 8.0
	panel.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	panel.shadow_size = 6
	panel.shadow_offset = Vector2(0.0, 2.0)
	return {"panel": panel}


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	layer = 12
	var styles: Dictionary = _build_styles()
	var panel_style: StyleBoxFlat = styles["panel"] as StyleBoxFlat
	_build_respawn_notice(panel_style)
	_build_hero_hud(panel_style)


func _build_respawn_notice(panel_style: StyleBoxFlat) -> void:
	_respawn_panel = PanelContainer.new()
	_respawn_panel.name = "RespawnNotice"
	_respawn_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_respawn_panel.add_theme_stylebox_override("panel", panel_style)
	_respawn_panel.anchor_left = 0.5
	_respawn_panel.anchor_right = 0.5
	_respawn_panel.anchor_top = 1.0
	_respawn_panel.anchor_bottom = 1.0
	# Wide enough for "<hero> has fallen — recall at the Town Center (...)".
	_respawn_panel.offset_left = -430.0
	_respawn_panel.offset_right = 430.0
	_respawn_panel.offset_top = -50.0
	_respawn_panel.offset_bottom = -12.0
	_respawn_panel.visible = false
	add_child(_respawn_panel)
	_respawn_label = Label.new()
	_respawn_label.name = "RespawnLabel"
	_respawn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_respawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_respawn_label.add_theme_font_size_override("font_size", 14)
	_respawn_label.add_theme_color_override("font_color", GOLD_COLOR)
	_respawn_panel.add_child(_respawn_label)


func _build_hero_hud(panel_style: StyleBoxFlat) -> void:
	_hero_root = Control.new()
	_hero_root.name = "HeroHudRoot"
	_hero_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hero_root.visible = false
	add_child(_hero_root)

	_crosshair = CrosshairControl.new()
	_crosshair.name = "Crosshair"
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.offset_left = -18.0
	_crosshair.offset_right = 18.0
	_crosshair.offset_top = -18.0
	_crosshair.offset_bottom = 18.0
	_hero_root.add_child(_crosshair)

	_aim_chip_panel = PanelContainer.new()
	_aim_chip_panel.name = "AimChip"
	_aim_chip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chip_style := StyleBoxFlat.new()
	chip_style.bg_color = BG_COLOR
	chip_style.border_color = BORDER_COLOR
	chip_style.set_border_width_all(1)
	chip_style.set_corner_radius_all(5)
	chip_style.content_margin_left = 12.0
	chip_style.content_margin_right = 12.0
	chip_style.content_margin_top = 3.0
	chip_style.content_margin_bottom = 3.0
	_aim_chip_panel.add_theme_stylebox_override("panel", chip_style)
	_aim_chip_panel.anchor_left = 0.5
	_aim_chip_panel.anchor_right = 0.5
	_aim_chip_panel.anchor_top = 0.5
	_aim_chip_panel.anchor_bottom = 0.5
	_aim_chip_panel.offset_left = 58.0
	_aim_chip_panel.offset_right = 282.0
	_aim_chip_panel.offset_top = -14.0
	_aim_chip_panel.offset_bottom = 14.0
	_aim_chip_panel.visible = false
	_hero_root.add_child(_aim_chip_panel)
	_aim_chip_label = Label.new()
	_aim_chip_label.name = "AimChipLabel"
	_aim_chip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aim_chip_label.text = AIM_CHIP_TEXT
	_aim_chip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aim_chip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_aim_chip_label.add_theme_font_size_override("font_size", 13)
	_aim_chip_label.add_theme_color_override("font_color", GOLD_COLOR)
	_aim_chip_panel.add_child(_aim_chip_label)

	_aim_readout_label = Label.new()
	_aim_readout_label.name = "AimReadout"
	_aim_readout_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aim_readout_label.anchor_left = 0.5
	_aim_readout_label.anchor_right = 0.5
	_aim_readout_label.anchor_top = 0.5
	_aim_readout_label.anchor_bottom = 0.5
	_aim_readout_label.offset_left = 48.0
	_aim_readout_label.offset_right = 448.0
	_aim_readout_label.offset_top = 17.0
	_aim_readout_label.offset_bottom = 39.0
	_aim_readout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_aim_readout_label.add_theme_font_size_override("font_size", 13)
	_aim_readout_label.add_theme_color_override("font_color", GOLD_COLOR)
	_aim_readout_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	_aim_readout_label.add_theme_constant_override("outline_size", 4)
	_aim_readout_label.visible = false
	_hero_root.add_child(_aim_readout_label)
	_aim_marker = HeroAimMarker.new()
	_aim_marker.name = "AimMarker"
	_hero_root.add_child(_aim_marker)

	_skill_bar = HeroSkillBar.new()
	_skill_bar.name = "SkillBar"
	_skill_bar.anchor_left = 0.5
	_skill_bar.anchor_right = 0.5
	_skill_bar.anchor_top = 1.0
	_skill_bar.anchor_bottom = 1.0
	_skill_bar.offset_left = -250.0
	_skill_bar.offset_right = 250.0
	_skill_bar.offset_top = -256.0
	_skill_bar.offset_bottom = -188.0
	_hero_root.add_child(_skill_bar)

	_hero_card = PanelContainer.new()
	_hero_card.name = "HeroCard"
	_hero_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_card.add_theme_stylebox_override("panel", panel_style)
	_hero_card.anchor_left = 0.5
	_hero_card.anchor_right = 0.5
	_hero_card.anchor_top = 1.0
	_hero_card.anchor_bottom = 1.0
	_hero_card.offset_left = -330.0
	_hero_card.offset_right = 330.0
	_hero_card.offset_top = -176.0
	_hero_card.offset_bottom = -16.0
	_hero_root.add_child(_hero_card)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	_hero_card.add_child(column)

	_hero_name_label = Label.new()
	_hero_name_label.name = "HeroName"
	_hero_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_name_label.add_theme_font_size_override("font_size", 20)
	_hero_name_label.add_theme_color_override("font_color", GOLD_COLOR)
	column.add_child(_hero_name_label)

	var health_row := HBoxContainer.new()
	health_row.name = "HealthRow"
	health_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_row.alignment = BoxContainer.ALIGNMENT_CENTER
	health_row.add_theme_constant_override("separation", 10)
	column.add_child(health_row)
	_health_bar = HealthBarControl.new()
	_health_bar.name = "HealthBar"
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_bar.custom_minimum_size = Vector2(420.0, 16.0)
	_health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	health_row.add_child(_health_bar)
	_health_text_label = Label.new()
	_health_text_label.name = "HealthText"
	_health_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_text_label.custom_minimum_size = Vector2(110.0, 0.0)
	_health_text_label.add_theme_font_size_override("font_size", 15)
	_health_text_label.add_theme_color_override("font_color", TEXT_COLOR)
	health_row.add_child(_health_text_label)

	_mounted_chip_panel = PanelContainer.new()
	_mounted_chip_panel.name = "MountedChip"
	_mounted_chip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mounted_chip_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var mounted_style := StyleBoxFlat.new()
	mounted_style.bg_color = Color(0.20, 0.16, 0.07, 0.92)
	mounted_style.border_color = Color(GOLD_COLOR.r, GOLD_COLOR.g, GOLD_COLOR.b, 0.75)
	mounted_style.set_border_width_all(1)
	mounted_style.set_corner_radius_all(5)
	mounted_style.content_margin_left = 10.0
	mounted_style.content_margin_right = 10.0
	mounted_style.content_margin_top = 2.0
	mounted_style.content_margin_bottom = 2.0
	_mounted_chip_panel.add_theme_stylebox_override("panel", mounted_style)
	_mounted_chip_panel.visible = false
	column.add_child(_mounted_chip_panel)
	_mounted_chip_label = Label.new()
	_mounted_chip_label.name = "MountedChipLabel"
	_mounted_chip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mounted_chip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mounted_chip_label.add_theme_font_size_override("font_size", 13)
	_mounted_chip_label.add_theme_color_override("font_color", GOLD_COLOR)
	_mounted_chip_label.text = MOUNTED_CHIP_TEXT_FORMAT % roundi((HeroSkillRules.MOUNTED_MOVE_SPEED_MULTIPLIER - 1.0) * 100.0)
	_mounted_chip_panel.add_child(_mounted_chip_label)

	_controls_label = Label.new()
	_controls_label.name = "Controls"
	_controls_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls_label.text = CONTROLS_TEXT
	_controls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls_label.add_theme_font_size_override("font_size", 13)
	_controls_label.add_theme_color_override("font_color", MUTED_COLOR)
	column.add_child(_controls_label)

	_ranged_status_label = Label.new()
	_ranged_status_label.name = "RangedStatus"
	_ranged_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ranged_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ranged_status_label.add_theme_font_size_override("font_size", 13)
	_ranged_status_label.add_theme_color_override("font_color", GOLD_COLOR)
	_ranged_status_label.visible = false
	column.add_child(_ranged_status_label)

	_toast_panel = PanelContainer.new()
	_toast_panel.name = "HeroToast"
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", panel_style)
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_top = 0.16
	_toast_panel.anchor_bottom = 0.16
	_toast_panel.offset_left = -220.0
	_toast_panel.offset_right = 220.0
	_toast_panel.offset_top = -18.0
	_toast_panel.offset_bottom = 18.0
	_toast_panel.visible = false
	add_child(_toast_panel)
	_toast_label = Label.new()
	_toast_label.name = "ToastLabel"
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 15)
	_toast_label.add_theme_color_override("font_color", TEXT_COLOR)
	_toast_panel.add_child(_toast_label)


class CrosshairControl:
	extends Control
	## Reticle whose ring + corner brackets light up when a hostile is in reach
	## and pulse briefly after a strike (gold = hit, grey = miss).

	const IDLE_COLOR := Color(0.97, 0.95, 0.88, 0.95)
	const TARGET_COLOR := Color(1.0, 0.46, 0.32, 1.0)
	const AIM_COLOR := Color(1.0, 0.78, 0.30, 1.0)
	const HIT_COLOR := Color(1.0, 0.86, 0.42, 1.0)
	const MISS_COLOR := Color(0.72, 0.74, 0.78, 0.75)
	const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.55)
	const AIM_RADIUS := 7.5

	var _target_in_reach: bool = false
	var _ranged_aim: bool = false
	var _flash: float = 0.0
	var _flash_hit: bool = false

	func set_target_in_reach(value: bool) -> void:
		if _target_in_reach == value:
			return
		_target_in_reach = value
		queue_redraw()

	func is_target_in_reach() -> bool:
		return _target_in_reach

	func set_ranged_aim(value: bool) -> void:
		if _ranged_aim == value:
			return
		_ranged_aim = value
		queue_redraw()

	func is_ranged_aim() -> bool:
		return _ranged_aim

	func set_flash(amount: float, hit: bool) -> void:
		var clamped: float = clampf(amount, 0.0, 1.0)
		if is_equal_approx(clamped, _flash) and (clamped <= 0.0 or hit == _flash_hit):
			return
		_flash = clamped
		_flash_hit = hit
		queue_redraw()

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var base_color: Color = IDLE_COLOR
		if _ranged_aim:
			base_color = AIM_COLOR
		elif _target_in_reach:
			base_color = TARGET_COLOR
		var radius: float = AIM_RADIUS if _ranged_aim else (10.0 if _target_in_reach else 9.0)
		var gap: float = 9.5 if _ranged_aim else (12.5 if _target_in_reach else 11.0)
		var highlighted: bool = _ranged_aim or _target_in_reach
		draw_arc(center, radius, 0.0, TAU, 28, SHADOW_COLOR, 3.8, true)
		draw_arc(center, radius, 0.0, TAU, 28, base_color, 2.2 if highlighted else 1.6, true)
		draw_circle(center, 2.8, SHADOW_COLOR)
		draw_circle(center, 1.6, base_color)
		for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(center + direction * gap, center + direction * (gap + 4.0), SHADOW_COLOR, 3.2, true)
			draw_line(center + direction * gap, center + direction * (gap + 4.0), base_color, 1.8, true)
		if _ranged_aim:
			# Tighter amber reticle with 4 diagonal range ticks: distinct from melee lock.
			for diagonal: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				var aim_dir: Vector2 = diagonal.normalized()
				draw_line(center + aim_dir * (radius + 5.0), center + aim_dir * (radius + 8.5), SHADOW_COLOR, 3.4, true)
				draw_line(center + aim_dir * (radius + 5.0), center + aim_dir * (radius + 8.5), AIM_COLOR, 2.2, true)
		elif _target_in_reach:
			# Corner brackets keep "in reach" readable without relying on colour alone.
			for diagonal: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				var dir_n: Vector2 = diagonal.normalized()
				draw_line(center + dir_n * (radius + 1.5), center + dir_n * (radius + 5.5), SHADOW_COLOR, 3.4, true)
				draw_line(center + dir_n * (radius + 1.5), center + dir_n * (radius + 5.5), TARGET_COLOR, 2.0, true)
		if _flash > 0.0:
			var flash_color: Color = HIT_COLOR if _flash_hit else MISS_COLOR
			flash_color.a *= _flash
			draw_arc(center, radius + 5.0 + (1.0 - _flash) * 12.0, 0.0, TAU, 32, flash_color, 2.6, true)


class HealthBarControl:
	extends Control
	## Rounded-looking bar drawn with flat rects; green above 35% else red.

	var _ratio: float = 1.0

	func set_ratio(ratio: float) -> void:
		var clamped: float = clampf(ratio, 0.0, 1.0)
		if is_equal_approx(clamped, _ratio):
			return
		_ratio = clamped
		queue_redraw()

	func get_ratio() -> float:
		return _ratio

	func _draw() -> void:
		var full := Rect2(Vector2.ZERO, size)
		draw_rect(full, Color(0.0, 0.0, 0.0, 0.55))
		var inner := Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0))
		draw_rect(inner, Color(0.16, 0.18, 0.21, 0.95))
		var fill_width: float = maxf(inner.size.x * _ratio, 0.0)
		if fill_width > 0.0:
			var fill_color: Color = Color(0.44, 0.76, 0.42, 1.0) if _ratio > 0.35 else Color(0.86, 0.36, 0.28, 1.0)
			draw_rect(Rect2(inner.position, Vector2(fill_width, inner.size.y)), fill_color)
		draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2(1.0, 1.0)), Color(0.92, 0.80, 0.52, 0.75), false, 1.0)
