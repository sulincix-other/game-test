class_name HeroSkillInput
extends RefCounted
## Presentation-only helper for hero-mode skill slots (keys 1-4).
##
## Maps the four hero-skill input actions to HUD slot order, reads the ordered
## skill entries from the authoritative world (duck-typed) and resolves the
## ground-aim point for ground-targeted skills such as Hawkeye Volley. It never
## mutates gameplay state: the world service validates and applies every cast;
## this helper only turns input into an intent and failure codes into toasts.

## Slot order matches [member HeroSkillRules.UNIVERSAL_SKILL_IDS] plus the
## nation skill (keys 1-4).
const SLOT_COUNT: int = 4
const SLOT_ACTIONS: Array[StringName] = [
	&"hero_skill_mount", &"hero_skill_mend", &"hero_skill_retinue", &"hero_skill_nation",
]
const MIN_GROUND_AIM_DISTANCE: float = 0.5
const GROUND_RAY_MIN_DESCENT: float = 0.02


## Ordered skill entries for the local hero, capped to the four HUD slots.
## Uses `world.get_hero_skills(player_id)`; when that query is missing it falls
## back to [method HeroSkillRules.get_skill_ids_for_hero] from the hero id.
static func get_entries(world: Node, player_id: int, hero: SkirmishUnitEntity) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if world != null and is_instance_valid(world) and world.has_method("get_hero_skills"):
		var raw: Variant = world.call("get_hero_skills", player_id)
		if raw is Array:
			for item: Variant in raw as Array:
				if entries.size() >= SLOT_COUNT:
					break
				if not (item is Dictionary):
					continue
				var entry: Dictionary = item as Dictionary
				var ability_id: StringName = StringName(entry.get("ability_id", &""))
				if ability_id == &"":
					continue
				var normalized: Dictionary = entry.duplicate()
				normalized["ability_id"] = ability_id
				entries.append(normalized)
		if not entries.is_empty():
			return entries
	if hero == null or not is_instance_valid(hero) or hero.definition == null:
		return entries
	var ids: Array[StringName] = HeroSkillRules.get_skill_ids_for_hero(hero.definition.unit_id)
	for ability_id: StringName in ids:
		if entries.size() >= SLOT_COUNT:
			break
		entries.append({
			"ability_id": ability_id,
			"display_name": String(ability_id),
			"kind": HeroSkillRules.SKILL_KIND_TOGGLE if ability_id == HeroSkillRules.ABILITY_WARHORSE else HeroSkillRules.SKILL_KIND_ACTIVE,
			"cooldown_remaining": 0.0,
			"ready": true,
			"reason": HeroSkillRules.REASON_OK,
			"target_type": &"ground" if ability_id == HeroSkillRules.ABILITY_HAWKEYE_VOLLEY else &"self",
			"cast_range": 14.0 if ability_id == HeroSkillRules.ABILITY_HAWKEYE_VOLLEY else 0.0,
		})
	return entries


## Ability ids of the four skill slots in HUD order ([] without a hero).
static func get_ability_ids(world: Node, player_id: int, hero: SkirmishUnitEntity) -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: Dictionary in get_entries(world, player_id, hero):
		ids.append(StringName(entry.get("ability_id", &"")))
	return ids


## HUD slot index (0..3) bound to [param action], or -1 for other actions.
static func slot_for_action(action: StringName) -> int:
	return SLOT_ACTIONS.find(action)


## HUD slot index triggered by [param event] (pressed, non-echo), or -1.
static func slot_for_event(event: InputEvent) -> int:
	if event == null or not event.is_pressed() or event.is_echo():
		return -1
	for slot: int in range(SLOT_ACTIONS.size()):
		if event.is_action_pressed(SLOT_ACTIONS[slot]):
			return slot
	return -1


## Sends one skill request for [param slot] through the world delegate after
## resolving the ground aim for ground-targeted skills. Returns the result
## dictionary ({ok, reason, ...}) or {} when the slot/world cannot be used.
static func request_slot(
	world: Node,
	player_id: int,
	hero: SkirmishUnitEntity,
	camera: Camera3D,
	forward: Vector3,
	slot: int
) -> Dictionary:
	if world == null or not is_instance_valid(world) or not world.has_method("request_hero_skill"):
		return {}
	if hero == null or not is_instance_valid(hero) or slot < 0 or slot >= SLOT_COUNT:
		return {}
	var entries: Array[Dictionary] = get_entries(world, player_id, hero)
	if slot >= entries.size():
		return {}
	var entry: Dictionary = entries[slot]
	var ability_id: StringName = StringName(entry.get("ability_id", &""))
	if ability_id == &"":
		return {}
	var target: Vector3 = Vector3.ZERO
	if StringName(entry.get("target_type", &"")) == &"ground":
		var bounds := Rect2()
		if world.has_method("get_bounds"):
			var raw_bounds: Variant = world.call("get_bounds")
			if raw_bounds is Rect2:
				bounds = raw_bounds as Rect2
		target = resolve_ground_aim(camera, hero, forward, float(entry.get("cast_range", 0.0)), bounds)
	var result_raw: Variant = world.call("request_hero_skill", player_id, ability_id, target, forward)
	if result_raw is Dictionary:
		return result_raw as Dictionary
	return {}


## Ground point for ground-targeted skills: the crosshair ground hit clamped to
## [param cast_range] around the hero and to the map bounds, falling back to
## [param cast_range] metres along the flattened camera forward.
static func resolve_ground_aim(
	camera: Camera3D,
	hero: SkirmishUnitEntity,
	forward: Vector3,
	cast_range: float,
	bounds: Rect2 = Rect2()
) -> Vector3:
	if hero == null or not is_instance_valid(hero):
		return Vector3.ZERO
	var origin: Vector3 = hero.global_position
	var safe_range: float = maxf(cast_range, 0.0) if is_finite(cast_range) else 0.0
	var direction := Vector3(forward.x, 0.0, forward.z)
	if direction.length_squared() < 0.0001:
		direction = Vector3(sin(hero.rotation.y), 0.0, cos(hero.rotation.y))
	direction = direction.normalized()
	var point: Vector3 = origin + direction * safe_range
	if camera != null and is_instance_valid(camera):
		var camera_forward: Vector3 = -camera.global_transform.basis.z
		if camera_forward.y < -GROUND_RAY_MIN_DESCENT:
			var hit_distance: float = (origin.y - camera.global_position.y) / camera_forward.y
			if hit_distance > 0.0 and is_finite(hit_distance):
				var hit: Vector3 = camera.global_position + camera_forward * hit_distance
				var flat := Vector3(hit.x - origin.x, 0.0, hit.z - origin.z)
				var flat_distance: float = flat.length()
				if flat_distance > 0.001 and flat.dot(direction) > 0.0:
					point = origin + flat / flat_distance * clampf(flat_distance, MIN_GROUND_AIM_DISTANCE, safe_range)
	point.y = origin.y
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		point = HeroSkillRules.clamp_position_to_bounds(point, bounds, HeroSkillRules.GROUND_CAST_BOUNDS_INSET)
	return point


## Slot title: Warhorse flips to "Dismount" while the hero is mounted.
static func slot_display_name(entry: Dictionary, mounted: bool) -> String:
	if mounted and StringName(entry.get("kind", &"")) == HeroSkillRules.SKILL_KIND_TOGGLE:
		return "Dismount"
	var display_name: String = String(entry.get("display_name", ""))
	return display_name if not display_name.is_empty() else String(entry.get("ability_id", &""))


## Player-facing toast for a rejected skill request.
static func failure_message(reason: StringName, cooldown_remaining: float = 0.0) -> String:
	match reason:
		HeroSkillRules.REASON_ON_COOLDOWN:
			return "Skill recharging (%.1fs)." % maxf(cooldown_remaining, 0.0)
		HeroSkillRules.REASON_OUT_OF_RANGE:
			return "Target is out of range."
		HeroSkillRules.REASON_NO_TARGETS:
			return "No valid targets in range."
		HeroSkillRules.REASON_HERO_DEAD, HeroSkillRules.REASON_NO_HERO:
			return "Your hero is not available right now."
		HeroSkillRules.REASON_MATCH_INACTIVE:
			return "The match is not active."
		HeroSkillRules.REASON_HEROES_DISABLED:
			return "Heroes are not enabled in this match."
		HeroSkillRules.REASON_ELIMINATED:
			return "Your nation has been eliminated."
		HeroSkillRules.REASON_UNKNOWN_SKILL:
			return "That skill is not available."
		_:
			return "Cannot use that skill right now."
