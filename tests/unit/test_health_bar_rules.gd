extends "res://tests/framework/test_case.gd"
## Pure unit tests for HealthBarRules: contextual visibility decisions, linger
## timers, priority/cap determinism, secondary construction/upgrade progress,
## fade timing and screen/world geometry. No scene tree required.


func _building(id: int = 10) -> HealthBarRules.Observation:
	var obs: HealthBarRules.Observation = HealthBarRules.Observation.new()
	obs.entity_id = id
	obs.kind = HealthBarRules.KIND_BUILDING
	obs.owner_player_id = 1
	obs.health = 400.0
	obs.max_health = 400.0
	obs.health_ratio = 1.0
	obs.constructed = true
	obs.construction_progress = 1.0
	obs.upgrade_progress = 0.0
	return obs


func _soldier(id: int = 20) -> HealthBarRules.Observation:
	var obs: HealthBarRules.Observation = HealthBarRules.Observation.new()
	obs.entity_id = id
	obs.kind = HealthBarRules.KIND_UNIT
	obs.owner_player_id = 1
	obs.health = 100.0
	obs.max_health = 100.0
	obs.health_ratio = 1.0
	obs.selection_radius = 0.55
	return obs


# --- Buildings ----------------------------------------------------------------

func test_construction_site_always_shows_with_progress_strip() -> void:
	var site: HealthBarRules.Observation = _building(1)
	site.constructed = false
	site.construction_progress = 0.0
	assert_true(HealthBarRules.is_bar_needed(site), "fresh site needs a bar")
	assert_true(HealthBarRules.building_bar_needed(site))
	assert_eq(HealthBarRules.secondary_kind(site), &"construction", "construction strip")
	assert_almost_eq(HealthBarRules.secondary_progress(site), 0.0)
	site.construction_progress = 0.42
	assert_almost_eq(HealthBarRules.secondary_progress(site), 0.42, 0.0001, "progress mirrors construction")
	site.health = 200.0
	assert_almost_eq(HealthBarRules.health_fill_ratio(site), 0.5, 0.0001, "health fill mirrors health")
	site.construction_progress = 1.0
	assert_true(HealthBarRules.is_bar_needed(site), "progress below constructed still shows")
	site.constructed = true
	assert_false(HealthBarRules.is_bar_needed(site), "finished full-health building hides")


func test_prebuilt_full_health_building_hidden_even_when_selected() -> void:
	var hall: HealthBarRules.Observation = _building(2)
	hall.selected = true
	assert_false(HealthBarRules.is_bar_needed(hall), "selection card covers full-health buildings")
	assert_eq(HealthBarRules.secondary_kind(hall), &"", "no secondary strip")


func test_recently_completed_building_lingers_then_hides() -> void:
	var hall: HealthBarRules.Observation = _building(3)
	hall.elapsed_since_completed = 0.0
	assert_true(HealthBarRules.is_bar_needed(hall), "newly constructed building shows at full health")
	hall.elapsed_since_completed = HealthBarRules.BUILDING_COMPLETE_LINGER - 0.01
	assert_true(HealthBarRules.is_bar_needed(hall), "still visible inside linger window")
	hall.elapsed_since_completed = HealthBarRules.BUILDING_COMPLETE_LINGER + 0.01
	assert_false(HealthBarRules.is_bar_needed(hall), "hidden after completion linger expires")
	assert_eq(HealthBarRules.priority(hall), -1.0, "hidden observation has no priority")


func test_damaged_building_shows_and_recent_damage_lingers_after_heal() -> void:
	var hall: HealthBarRules.Observation = _building(4)
	hall.health = 396.0
	hall.health_ratio = 396.0 / 400.0
	assert_true(HealthBarRules.is_bar_needed(hall), "1% damage shows")
	hall.health = 399.9
	hall.health_ratio = 399.9 / 400.0
	assert_false(HealthBarRules.is_bar_needed(hall), "sub-epsilon scratch is ignored")
	hall.health = 390.0
	hall.health_ratio = 390.0 / 400.0
	assert_true(HealthBarRules.is_bar_needed(hall), "damaged building shows")
	hall.health = 400.0
	hall.health_ratio = 1.0
	hall.elapsed_since_damage = 0.5
	assert_true(HealthBarRules.is_bar_needed(hall), "healed building lingers briefly")
	hall.elapsed_since_damage = HealthBarRules.BUILDING_DAMAGE_LINGER + 0.01
	assert_false(HealthBarRules.is_bar_needed(hall), "linger expires and bar hides")
	hall.elapsed_since_damage = 1000.0
	hall.health = 1.0
	hall.health_ratio = 1.0 / 400.0
	assert_true(HealthBarRules.is_bar_needed(hall), "damage always shows regardless of timers")


func test_upgrade_in_progress_shows_teal_secondary_strip() -> void:
	var hall: HealthBarRules.Observation = _building(5)
	hall.upgrade_progress = 0.25
	assert_true(HealthBarRules.is_bar_needed(hall), "upgrade shows")
	assert_eq(HealthBarRules.secondary_kind(hall), &"upgrade")
	assert_almost_eq(HealthBarRules.secondary_progress(hall), 0.25)
	hall.upgrade_progress = 0.9
	assert_almost_eq(HealthBarRules.secondary_progress(hall), 0.9)
	hall.upgrade_progress = 0.0
	assert_false(HealthBarRules.is_bar_needed(hall), "upgrade finished full-health hides")
	assert_eq(HealthBarRules.secondary_kind(hall), &"")
	# Damaged + upgrading keeps both health fill and upgrade strip.
	hall.upgrade_progress = 0.5
	hall.health = 200.0
	assert_almost_eq(HealthBarRules.health_fill_ratio(hall), 0.5)
	assert_eq(HealthBarRules.secondary_kind(hall), &"upgrade")


func test_dead_or_fog_hidden_building_never_shows() -> void:
	var site: HealthBarRules.Observation = _building(6)
	site.constructed = false
	site.construction_progress = 0.3
	site.visible_to_local = false
	assert_false(HealthBarRules.is_bar_needed(site), "fog-hidden building leaks no bar")
	site.visible_to_local = true
	site.alive = false
	assert_false(HealthBarRules.is_bar_needed(site), "dead building never shows")


# --- Soldiers -----------------------------------------------------------------

func test_idle_full_health_soldier_hidden() -> void:
	var footman: HealthBarRules.Observation = _soldier(1)
	assert_false(HealthBarRules.is_bar_needed(footman), "clean idle soldier has no bar")
	assert_eq(HealthBarRules.priority(footman), -1.0)


func test_soldier_attack_task_and_recent_cooldown_show() -> void:
	var footman: HealthBarRules.Observation = _soldier(2)
	footman.in_attack_task = true
	assert_true(HealthBarRules.is_bar_needed(footman), "attack task shows")
	footman.in_attack_task = false
	footman.attack_cooldown_active = true
	assert_true(HealthBarRules.is_bar_needed(footman), "recent attack cooldown shows")
	footman.attack_cooldown_active = false
	assert_false(HealthBarRules.is_bar_needed(footman), "no lingering event yet")


func test_soldier_combat_linger_then_hide() -> void:
	var footman: HealthBarRules.Observation = _soldier(3)
	footman.elapsed_since_combat = 0.0
	assert_true(HealthBarRules.is_bar_needed(footman), "just left combat still shows")
	footman.elapsed_since_combat = HealthBarRules.UNIT_COMBAT_LINGER - 0.05
	assert_true(HealthBarRules.is_bar_needed(footman), "inside linger window")
	footman.elapsed_since_combat = HealthBarRules.UNIT_COMBAT_LINGER + 0.05
	assert_false(HealthBarRules.is_bar_needed(footman), "hidden once linger expires")


func test_soldier_damaged_shows_and_recent_damage_lingers_after_heal() -> void:
	var footman: HealthBarRules.Observation = _soldier(4)
	footman.health = 60.0
	footman.health_ratio = 0.6
	assert_true(HealthBarRules.is_bar_needed(footman), "damaged soldier shows even when idle")
	footman.health = 100.0
	footman.health_ratio = 1.0
	footman.elapsed_since_damage = 1.0
	assert_true(HealthBarRules.is_bar_needed(footman), "healed soldier lingers after the hit")
	footman.elapsed_since_damage = HealthBarRules.UNIT_COMBAT_LINGER + 0.1
	footman.elapsed_since_combat = HealthBarRules.UNIT_COMBAT_LINGER + 0.1
	assert_false(HealthBarRules.is_bar_needed(footman), "heal + linger expiry hides")


func test_selected_soldier_shows_but_worker_never_does() -> void:
	var footman: HealthBarRules.Observation = _soldier(5)
	footman.selected = true
	assert_true(HealthBarRules.is_bar_needed(footman), "selected soldier shows")
	var worker: HealthBarRules.Observation = _soldier(6)
	worker.is_worker = true
	worker.selected = true
	worker.health = 10.0
	worker.health_ratio = 0.1
	assert_false(HealthBarRules.is_bar_needed(worker), "workers are excluded even damaged/selected")
	var fishing_boat: HealthBarRules.Observation = _soldier(7)
	fishing_boat.is_worker = true
	fishing_boat.is_naval = true
	fishing_boat.in_attack_task = true
	assert_false(HealthBarRules.is_bar_needed(fishing_boat), "fishing boat is a worker ship")


func test_ships_heroes_and_unknown_kinds() -> void:
	var galley: HealthBarRules.Observation = _soldier(8)
	galley.is_naval = true
	galley.in_attack_task = true
	assert_true(HealthBarRules.is_bar_needed(galley), "warship in combat shows")
	var hero: HealthBarRules.Observation = _soldier(9)
	hero.is_hero = true
	hero.is_local_hero = true
	assert_false(HealthBarRules.is_bar_needed(hero), "calm hero hidden in RTS mode")
	hero.hero_mode_active = true
	hero.selected = true
	assert_false(HealthBarRules.is_bar_needed(hero), "own hero hidden in hero mode (overlay card)")
	hero.is_local_hero = false
	hero.owner_player_id = 2
	hero.hostile = true
	assert_true(HealthBarRules.is_bar_needed(hero), "enemy hero still follows combat rules in hero mode")
	hero.hero_mode_active = false
	hero.is_local_hero = true
	hero.in_attack_task = true
	hero.selected = false
	assert_true(HealthBarRules.is_bar_needed(hero), "own hero bar returns in RTS combat")
	var animal: HealthBarRules.Observation = _soldier(10)
	animal.kind = &"resource"
	animal.health = 5.0
	animal.health_ratio = 0.2
	animal.in_attack_task = true
	assert_false(HealthBarRules.is_bar_needed(animal), "animals/resources never get bars")


func test_visibility_filter_applies_to_soldiers() -> void:
	var enemy: HealthBarRules.Observation = _soldier(11)
	enemy.owner_player_id = 2
	enemy.hostile = true
	enemy.visible_to_local = false
	enemy.in_attack_task = true
	enemy.health = 20.0
	enemy.health_ratio = 0.2
	assert_false(HealthBarRules.is_bar_needed(enemy), "fog-hidden enemy bar rejected")
	enemy.visible_to_local = true
	assert_true(HealthBarRules.is_bar_needed(enemy), "visible enemy in combat shows")


# --- Priority + cap -----------------------------------------------------------

func test_priority_prefers_construction_combat_and_heavy_damage() -> void:
	var site: HealthBarRules.Observation = _building(1)
	site.constructed = false
	site.construction_progress = 0.5
	var damaged_building: HealthBarRules.Observation = _building(2)
	damaged_building.health = 40.0
	damaged_building.health_ratio = 0.1
	var lingers: HealthBarRules.Observation = _building(3)
	lingers.elapsed_since_completed = 2.4
	var fighting: HealthBarRules.Observation = _soldier(4)
	fighting.in_attack_task = true
	var hurt_soldier: HealthBarRules.Observation = _soldier(5)
	hurt_soldier.health = 20.0
	hurt_soldier.health_ratio = 0.2
	var selected_soldier: HealthBarRules.Observation = _soldier(6)
	selected_soldier.selected = true
	assert_greater(HealthBarRules.priority(site), HealthBarRules.priority(lingers), "site > linger")
	assert_greater(HealthBarRules.priority(damaged_building), HealthBarRules.priority(lingers), "damaged > linger")
	assert_greater(HealthBarRules.priority(fighting), HealthBarRules.priority(selected_soldier), "active combat > selected idle")
	assert_greater(HealthBarRules.priority(hurt_soldier), HealthBarRules.priority(selected_soldier), "heavily hurt > selected idle")
	assert_greater(HealthBarRules.priority(selected_soldier), HealthBarRules.priority(lingers), "selected soldier > completion linger")


func test_rank_observations_caps_deterministically() -> void:
	var observations: Array[HealthBarRules.Observation] = []
	for index: int in range(90):
		var footman: HealthBarRules.Observation = _soldier(100 + index)
		footman.selected = true
		footman.health_ratio = 1.0 - float(index % 7) * 0.05
		footman.health = 100.0 * footman.health_ratio
		observations.append(footman)
	var ranked: Array[HealthBarRules.Observation] = HealthBarRules.rank_observations(observations)
	assert_eq(ranked.size(), HealthBarRules.MAX_VISIBLE_BARS, "hard cap honoured")
	for index: int in range(ranked.size() - 1):
		var current: HealthBarRules.Observation = ranked[index]
		var next: HealthBarRules.Observation = ranked[index + 1]
		assert_true(
			HealthBarRules.priority(current) > HealthBarRules.priority(next)
			or (
				is_equal_approx(HealthBarRules.priority(current), HealthBarRules.priority(next))
				and current.entity_id < next.entity_id
			),
			"ranked by priority desc then id asc"
		)
	assert_eq(ranked[0].entity_id, 106, "heaviest low-id selected casualty ranks first")
	var ranked_again: Array[HealthBarRules.Observation] = HealthBarRules.rank_observations(observations)
	var ids_first: Array[int] = []
	var ids_second: Array[int] = []
	for obs: HealthBarRules.Observation in ranked:
		ids_first.append(obs.entity_id)
	for obs: HealthBarRules.Observation in ranked_again:
		ids_second.append(obs.entity_id)
	assert_eq(ids_first, ids_second, "ranking is deterministic across runs")
	assert_false(ids_first.has(100), "undamaged selected soldier is cut by the cap")
	# Lower priorities are dropped before higher ones when capped.
	var mixed: Array[HealthBarRules.Observation] = []
	for index: int in range(3):
		var site: HealthBarRules.Observation = _building(900 + index)
		site.constructed = false
		site.construction_progress = 0.4
		mixed.append(site)
	for index: int in range(5):
		var linger: HealthBarRules.Observation = _soldier(950 + index)
		linger.elapsed_since_combat = 3.8
		mixed.append(linger)
	var capped: Array[HealthBarRules.Observation] = HealthBarRules.rank_observations(mixed, 3)
	assert_eq(capped.size(), 3)
	for obs: HealthBarRules.Observation in capped:
		assert_true(obs.kind == HealthBarRules.KIND_BUILDING, "construction sites survive cap")
	assert_eq(capped[0].entity_id, 900, "tie-break keeps lowest entity id first")
	assert_eq(capped[2].entity_id, 902)


func test_hidden_observations_are_never_ranked() -> void:
	var hidden: Array[HealthBarRules.Observation] = []
	var clean: HealthBarRules.Observation = _soldier(1)
	clean.selected = true
	hidden.append(clean)
	var fogged: HealthBarRules.Observation = _soldier(2)
	fogged.selected = true
	fogged.visible_to_local = false
	hidden.append(fogged)
	var ranked: Array[HealthBarRules.Observation] = HealthBarRules.rank_observations(hidden)
	assert_eq(ranked.size(), 1, "only the visible selected soldier ranked")
	assert_eq(ranked[0].entity_id, 1)


# --- Geometry + fade ----------------------------------------------------------

func test_fade_timings_are_short_and_clamped() -> void:
	assert_almost_eq(HealthBarRules.fade_step(0.0, true, 0.075), 0.5, 0.0001, "half fade-in")
	assert_almost_eq(HealthBarRules.fade_step(0.0, true, 1.0), 1.0, 0.0001, "clamped at 1")
	var out_alpha: float = HealthBarRules.fade_step(1.0, false, 0.11)
	assert_almost_eq(out_alpha, 0.5, 0.0001, "half fade-out")
	assert_almost_eq(HealthBarRules.fade_step(out_alpha, false, 1.0), 0.0, 0.0001, "clamped at 0")
	assert_true(HealthBarRules.FADE_IN_SECONDS >= 0.15 and HealthBarRules.FADE_IN_SECONDS <= 0.25)
	assert_true(HealthBarRules.FADE_OUT_SECONDS >= 0.15 and HealthBarRules.FADE_OUT_SECONDS <= 0.25)


func test_bar_widths_scale_with_zoom_and_kind() -> void:
	assert_almost_eq(HealthBarRules.zoom_scale(12.0), 1.15, 0.0001)
	assert_almost_eq(HealthBarRules.zoom_scale(60.0), 0.85, 0.0001)
	var mid: float = HealthBarRules.zoom_scale(36.0)
	assert_true(mid < 1.15 and mid > 0.85, "monotonic zoom")
	var foot: float = HealthBarRules.unit_bar_width(0.55, false, 1.0)
	var large: float = HealthBarRules.unit_bar_width(0.8, false, 1.0)
	var hero: float = HealthBarRules.unit_bar_width(0.55, true, 1.0)
	assert_true(foot >= 34.0 and foot <= 46.0, "foot soldier bar in 34-46 px")
	assert_true(large > foot and hero > large, "large units and heroes get wider bars")
	assert_true(HealthBarRules.unit_bar_width(0.55, false, 10.0) <= HealthBarRules.UNIT_BAR_MAX_WIDTH)
	var small_house: float = HealthBarRules.building_bar_width(Vector2(2.2, 2.2), 1.0)
	var keep: float = HealthBarRules.building_bar_width(Vector2(3.3, 3.3), 1.0)
	var town_center: float = HealthBarRules.building_bar_width(Vector2(4.4, 4.4), 1.0)
	assert_true(small_house >= 56.0 and town_center <= 84.0, "building widths 56-84 px")
	assert_true(small_house < keep and keep < town_center, "footprint drives width")
	assert_true(HealthBarRules.building_bar_width(Vector2(50.0, 50.0), 10.0) <= 96.0, "clamped")


func test_bar_heights_and_rect_sit_above_anchor() -> void:
	var normal: float = HealthBarRules.bar_height(false, false)
	var emphasized: float = HealthBarRules.bar_height(true, false)
	var secondary: float = HealthBarRules.bar_height(false, true)
	assert_almost_eq(normal, 9.0, 0.0001, "2px border + 5px fill")
	assert_almost_eq(emphasized, 11.0, 0.0001, "2px border + 7px fill")
	assert_almost_eq(secondary, 13.0, 0.0001, "adds 1px gap + 3px strip")
	var rect: Rect2 = HealthBarRules.bar_rect(Vector2(400.0, 300.0), 40.0, normal)
	assert_almost_eq(rect.position.x, 380.0)
	assert_almost_eq(rect.position.y, 300.0 - normal)
	assert_almost_eq(rect.size.x, 40.0)
	assert_true(rect.end.y <= 300.0, "bar never covers the anchor (head/roof)")


func test_point_visibility_uses_screen_margin() -> void:
	var viewport: Vector2 = Vector2(1600.0, 900.0)
	assert_true(HealthBarRules.is_point_visible(Vector2(800.0, 450.0), viewport))
	assert_true(HealthBarRules.is_point_visible(Vector2(-20.0, 450.0), viewport), "within margin")
	assert_false(HealthBarRules.is_point_visible(Vector2(-40.0, 450.0), viewport), "far off-screen left")
	assert_false(HealthBarRules.is_point_visible(Vector2(800.0, 950.0), viewport), "below screen")
	assert_false(HealthBarRules.is_point_visible(Vector2(10.0, 10.0), Vector2.ZERO), "no viewport")
	assert_false(HealthBarRules.is_point_visible(Vector2(INF, 10.0), viewport), "non-finite rejected")


func test_world_anchor_heights() -> void:
	assert_almost_eq(HealthBarRules.unit_anchor_height(0.55, false, false), 2.55)
	assert_almost_eq(HealthBarRules.unit_anchor_height(0.8, false, false), 3.05)
	assert_almost_eq(HealthBarRules.unit_anchor_height(0.55, true, false), 2.9)
	assert_almost_eq(HealthBarRules.unit_anchor_height(0.55, false, true), 3.25)
	var small: float = HealthBarRules.building_fallback_anchor_height(Vector2(2.2, 2.2))
	var large: float = HealthBarRules.building_fallback_anchor_height(Vector2(4.4, 4.4))
	assert_true(small >= HealthBarRules.BUILDING_MIN_ANCHOR_HEIGHT)
	assert_true(large > small and large <= HealthBarRules.BUILDING_MAX_ANCHOR_HEIGHT)
	assert_almost_eq(
		HealthBarRules.clamp_building_anchor_height(100.0),
		HealthBarRules.BUILDING_MAX_ANCHOR_HEIGHT
	)
	assert_almost_eq(
		HealthBarRules.clamp_building_anchor_height(0.5),
		HealthBarRules.BUILDING_MIN_ANCHOR_HEIGHT
	)
