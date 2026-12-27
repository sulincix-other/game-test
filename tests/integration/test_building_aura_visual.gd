extends "res://tests/framework/test_case.gd"
## Verifies the presentation-only building aura visual: aura buildings show a
## pulsing ground ring matching the AbilityDefinition radius plus a rising glow
## pillar/motes, only while constructed + alive + not field-depleted, with no
## simulation impact.

const HEALING_AURA_ID: StringName = &"ability.healing_aura"
const COMMAND_AURA_ID: StringName = &"ability.command_aura"
const AURA_BUILDING_IDS: Array[StringName] = [
	&"building.healing_shrine",
	&"building.dawnspire_sanctum",
]


func _make_definition(
	building_id: StringName,
	model_key: StringName,
	aura_id: StringName,
	field_capacity: int = 0
) -> BuildingDefinition:
	var definition := BuildingDefinition.new()
	definition.building_id = building_id
	definition.display_name = "Aura Test Building"
	definition.model_key = model_key
	definition.max_health = 400.0
	definition.footprint = Vector2(2.4, 2.4)
	definition.build_time_seconds = 10.0
	definition.role_summary = "Synthetic definition for aura visual tests."
	definition.aura_ability_id = aura_id
	if field_capacity > 0:
		definition.field_food_capacity = field_capacity
		definition.field_renew_wood_cost = 20
		definition.field_renew_seconds = 8.0
	return definition


func _make_building(entity_id: int, definition: BuildingDefinition, constructed: bool) -> BuildingEntity:
	var building := BuildingEntity.new()
	building.setup(entity_id, definition, TeamColors.PLAYER_ID, constructed)
	return building


func _count_named(root: Node, target_name: String) -> int:
	var total: int = 0
	if String(root.name) == target_name:
		total += 1
	for child: Node in root.get_children():
		total += _count_named(child, target_name)
	return total


func test_aura_definitions_and_ability_radii_resolve_from_data() -> void:
	for building_id: StringName in AURA_BUILDING_IDS:
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		assert_not_null(definition, "%s definition loads" % String(building_id))
		if definition == null:
			continue
		assert_true(definition.has_aura(), "%s declares an aura ability" % String(building_id))
		assert_eq(definition.aura_ability_id, HEALING_AURA_ID, "%s uses ability.healing_aura" % String(building_id))
		assert_eq(definition.validate().size(), 0, "%s definition stays valid" % String(building_id))
	var healing: AbilityDefinition = BuildingAuraVisual.resolve_ability(HEALING_AURA_ID)
	var command: AbilityDefinition = BuildingAuraVisual.resolve_ability(COMMAND_AURA_ID)
	assert_not_null(healing, "ability.healing_aura resolves")
	assert_not_null(command, "ability.command_aura resolves")
	if healing != null:
		assert_true(healing.is_aura(), "healing aura ability kind is aura")
		assert_almost_eq(healing.radius, 5.0, 0.001, "healing aura radius is 5 m")
		assert_almost_eq(BuildingAuraVisual.resolve_radius(HEALING_AURA_ID), healing.radius, 0.001, "visual radius follows data")
	if command != null:
		assert_almost_eq(command.radius, 6.0, 0.001, "command aura radius is 6 m")
		assert_almost_eq(BuildingAuraVisual.resolve_radius(COMMAND_AURA_ID), command.radius, 0.001, "command visual radius follows data")
	assert_almost_eq(BuildingAuraVisual.resolve_radius(&""), BuildingAuraVisual.DEFAULT_RADIUS, 0.001, "empty id uses fallback radius")
	assert_almost_eq(BuildingAuraVisual.resolve_radius(&"ability.unknown_aura"), BuildingAuraVisual.DEFAULT_RADIUS, 0.001, "unknown id uses fallback radius")


func test_aura_ring_matches_ability_radius_and_stays_cheap() -> void:
	for index: int in range(AURA_BUILDING_IDS.size()):
		var building_id: StringName = AURA_BUILDING_IDS[index]
		var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(building_id)
		if definition == null:
			fail("%s definition missing" % String(building_id))
			continue
		var building: BuildingEntity = _make_building(1100 + index, definition, true)
		add_root_node(building)
		var aura: BuildingAuraVisual = building.get_aura_visual()
		assert_not_null(aura, "%s has an aura visual" % String(building_id))
		if aura == null:
			continue
		assert_eq(_count_named(building, BuildingAuraVisual.NODE_NAME), 1, "%s has exactly one aura visual" % String(building_id))
		assert_true(aura.get_parent() == building, "%s aura hangs off the entity root (not squashed/rescaled)" % String(building_id))
		assert_eq(aura.position, Vector3.ZERO, "%s aura sits on the building anchor" % String(building_id))
		assert_true(aura.visible, "%s aura visible once constructed" % String(building_id))
		assert_true(aura.is_aura_active(), "%s aura active once constructed" % String(building_id))
		assert_true(aura.is_processing(), "%s aura pulses while visible" % String(building_id))
		assert_eq(aura.get_aura_ability_id(), HEALING_AURA_ID, "%s aura ability id" % String(building_id))
		assert_almost_eq(aura.get_effect_radius(), 5.0, 0.001, "%s aura radius matches AbilityDefinition" % String(building_id))
		var ring: MeshInstance3D = aura.get_ring_node()
		assert_not_null(ring, "%s aura ring exists" % String(building_id))
		if ring != null:
			var ring_mesh: TorusMesh = ring.mesh as TorusMesh
			assert_not_null(ring_mesh, "%s aura ring is a TorusMesh" % String(building_id))
			if ring_mesh != null:
				assert_almost_eq(ring_mesh.outer_radius, 5.0, 0.001, "%s ring outer edge equals ability radius" % String(building_id))
				assert_almost_eq(ring_mesh.inner_radius, 5.0 - BuildingAuraVisual.RING_THICKNESS, 0.01, "%s ring thickness is readable" % String(building_id))
		var disc: MeshInstance3D = aura.get_disc_node()
		assert_not_null(disc, "%s aura ground disc exists" % String(building_id))
		if disc != null and disc.mesh is CylinderMesh:
			var disc_mesh: CylinderMesh = disc.mesh as CylinderMesh
			assert_true(disc_mesh.top_radius > 4.5 and disc_mesh.top_radius <= 5.0, "%s disc fills the aura radius" % String(building_id))
		var model: Node3D = building.get_primary_model()
		var model_height: float = BuildingGrounding.model_bounds(model).end.y if model != null else 0.0
		assert_greater(aura.get_pillar_height(), model_height, "%s glow pillar rises above the roof" % String(building_id))
		assert_true(aura.get_mote_count() >= 4, "%s aura has rising motes" % String(building_id))
		assert_true(aura.get_mesh_count() > 0 and aura.get_mesh_count() <= 16, "%s aura stays within a small mesh budget (got %d)" % [String(building_id), aura.get_mesh_count()])
		var material: StandardMaterial3D = aura.get_ring_material()
		assert_not_null(material, "%s ring material exists" % String(building_id))
		if material != null:
			assert_eq(material.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA, "%s ring is translucent" % String(building_id))
			assert_eq(material.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "%s ring glows unshaded" % String(building_id))
			assert_greater(material.albedo_color.a, 0.4, "%s ring is clearly visible" % String(building_id))
		assert_eq(aura.find_children("*", "CollisionObject3D", true, false).size(), 0, "%s aura adds no physics bodies" % String(building_id))
		assert_true(aura.get_aura_color().is_equal_approx(BuildingAuraVisual.HEAL_COLOR), "%s healing aura uses heal-green colour" % String(building_id))


func test_aura_hidden_while_under_construction_then_shown_on_completion() -> void:
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.healing_shrine")
	assert_not_null(definition, "healing shrine definition loads")
	if definition == null:
		return
	var building: BuildingEntity = _make_building(1201, definition, false)
	add_root_node(building)
	var aura: BuildingAuraVisual = building.get_aura_visual()
	assert_not_null(aura, "under-construction aura building owns an aura visual")
	if aura == null:
		return
	assert_false(building.is_constructed(), "fresh site is unfinished")
	var visual_root: Node3D = building.get_visual_root()
	assert_false(aura.visible, "aura hidden at 0% construction")
	assert_false(aura.is_aura_active(), "aura inactive at 0% construction")
	assert_false(aura.is_processing(), "hidden aura does not tick")
	assert_eq(visual_root.scale, Vector3.ONE, "under-construction VisualRoot is already full scale ONE at 0%")
	var health_before: float = building.get_health()
	assert_false(building.advance_construction(0.4), "still building at 40%")
	assert_false(aura.visible, "aura hidden at 40% construction")
	assert_eq(visual_root.scale, Vector3.ONE, "under-construction VisualRoot stays full scale ONE at 40%")
	assert_false(building.advance_construction(0.45), "still building at 85%")
	assert_false(aura.visible, "aura hidden at 85% construction")
	assert_eq(visual_root.scale, Vector3.ONE, "under-construction VisualRoot stays full scale ONE at 85%")
	assert_true(building.advance_construction(0.2), "construction completes")
	assert_true(aura.visible, "aura appears once constructed")
	assert_true(aura.is_aura_active(), "aura active once constructed")
	assert_true(aura.is_processing(), "visible aura resumes pulsing")
	assert_almost_eq(aura.get_effect_radius(), 5.0, 0.001, "aura radius still matches ability")
	assert_almost_eq(building.get_health(), health_before, 0.001, "aura never changes health")
	assert_eq(visual_root.scale, Vector3.ONE, "completed building VisualRoot is full scale ONE (no pop)")


func test_aura_hidden_on_death_and_absent_for_non_aura_buildings() -> void:
	var shrine_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.healing_shrine")
	if shrine_def == null:
		fail("healing shrine definition missing")
		return
	var shrine: BuildingEntity = _make_building(1301, shrine_def, true)
	add_root_node(shrine)
	var aura: BuildingAuraVisual = shrine.get_aura_visual()
	assert_not_null(aura, "shrine has aura")
	if aura != null:
		assert_true(aura.visible, "shrine aura visible before death")
		shrine.get_state().apply_damage(100000.0)
		assert_false(shrine.is_alive(), "shrine died")
		assert_false(aura.visible, "aura hidden immediately when destroyed")
		assert_false(aura.is_aura_active(), "destroyed aura is inactive")
		assert_false(aura.is_processing(), "destroyed aura stops ticking")
	var barracks_def: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.barracks")
	assert_not_null(barracks_def, "barracks definition loads")
	if barracks_def == null:
		return
	var barracks: BuildingEntity = _make_building(1302, barracks_def, true)
	add_root_node(barracks)
	assert_false(barracks_def.has_aura(), "barracks has no aura")
	assert_null(barracks.get_aura_visual(), "non-aura building has no aura visual")
	assert_null(barracks.get_node_or_null(BuildingAuraVisual.NODE_NAME), "non-aura building adds no aura node")


func test_field_depleted_hides_aura_until_refilled() -> void:
	var field_def: BuildingDefinition = _make_definition(&"building.test_aura_field", &"building.field", HEALING_AURA_ID, 100)
	var building: BuildingEntity = _make_building(1401, field_def, false)
	building.ensure_field_state(false)
	add_root_node(building)
	var aura: BuildingAuraVisual = building.get_aura_visual()
	assert_not_null(aura, "aura field owns an aura visual")
	if aura == null:
		return
	assert_false(aura.visible, "unfinished depleted field shows no aura")
	assert_true(building.advance_construction(1.0), "field construction completes")
	assert_true(building.is_constructed(), "field constructed")
	assert_false(aura.visible, "depleted field keeps aura hidden after completion")
	building.ensure_field_state(true)
	assert_true(aura.visible, "ready field shows its aura")
	var field_state: FieldState = building.get_field_state()
	assert_not_null(field_state, "field state exists")
	if field_state == null:
		return
	assert_eq(field_state.take(100), 100, "field depletes")
	assert_eq(field_state.get_state(), FieldState.STATE_DEPLETED, "field state is depleted")
	building.apply_field_visual(field_state.get_state())
	assert_false(aura.visible, "field-depleted hides aura")
	field_state.begin_renew()
	building.apply_field_visual(field_state.get_state())
	assert_false(aura.visible, "renewing field keeps aura hidden")
	building.ensure_field_state(true)
	assert_true(aura.visible, "refilled field shows aura again")


func test_command_aura_building_uses_command_radius_and_colour() -> void:
	var definition: BuildingDefinition = _make_definition(&"building.test_command_aura", &"building.barracks", COMMAND_AURA_ID)
	var building: BuildingEntity = _make_building(1501, definition, true)
	add_root_node(building)
	var aura: BuildingAuraVisual = building.get_aura_visual()
	assert_not_null(aura, "command aura building has aura visual")
	if aura == null:
		return
	assert_almost_eq(aura.get_effect_radius(), 6.0, 0.001, "command aura visual radius is 6 m")
	var ring: MeshInstance3D = aura.get_ring_node()
	if ring != null and ring.mesh is TorusMesh:
		assert_almost_eq((ring.mesh as TorusMesh).outer_radius, 6.0, 0.001, "command ring outer edge equals 6 m")
	assert_true(aura.get_aura_color().is_equal_approx(BuildingAuraVisual.COMMAND_COLOR), "command aura uses gold colour")
	assert_false(aura.get_aura_color().is_equal_approx(BuildingAuraVisual.HEAL_COLOR), "command colour differs from heal")
	var model: Node3D = building.get_primary_model()
	var model_height: float = BuildingGrounding.model_bounds(model).end.y if model != null else 0.0
	assert_greater(aura.get_pillar_height(), model_height, "command glow pillar rises above its building")


func test_aura_pulse_and_motes_advance_without_new_nodes_or_state_changes() -> void:
	var definition: BuildingDefinition = SkirmishContentRegistry.get_building_definition(&"building.healing_shrine")
	if definition == null:
		fail("healing shrine definition missing")
		return
	var building: BuildingEntity = _make_building(1601, definition, true)
	add_root_node(building)
	var aura: BuildingAuraVisual = building.get_aura_visual()
	if aura == null:
		fail("shrine aura missing")
		return
	aura.set_auto_process(false)
	var children_before: int = aura.get_child_count()
	var meshes_before: int = aura.get_mesh_count()
	var alpha_before: float = aura.get_ring_material().albedo_color.a
	var pulse_before: float = aura.get_pulse_value()
	var mote: MeshInstance3D = aura.get_mote_node(0)
	assert_not_null(mote, "first rising mote exists")
	var mote_y_before: float = mote.position.y if mote != null else 0.0
	var health_before: float = building.get_health()
	var building_scale_before: Vector3 = building.scale
	aura.advance(0.45)
	assert_true(aura.get_pulse_phase() > 0.0, "advance moves pulse phase")
	assert_almost_eq(aura.get_pulse_phase(), 0.45 * BuildingAuraVisual.PULSE_SPEED, 0.001, "pulse phase is deterministic")
	assert_true(absf(aura.get_pulse_value() - pulse_before) > 0.05, "pulse value changes")
	assert_true(absf(aura.get_ring_material().albedo_color.a - alpha_before) > 0.01, "ring alpha pulses")
	if mote != null:
		assert_true(absf(mote.position.y - mote_y_before) > 0.01, "mote rises")
	var phase_one: float = aura.get_pulse_phase()
	aura.advance(0.45)
	assert_almost_eq(aura.get_pulse_phase(), phase_one + 0.45 * BuildingAuraVisual.PULSE_SPEED, 0.001, "repeated advance stays deterministic")
	assert_eq(aura.get_child_count(), children_before, "advance allocates no new nodes")
	assert_eq(aura.get_mesh_count(), meshes_before, "mesh count is stable")
	assert_true(meshes_before <= 16, "aura stays cheap (%d meshes)" % meshes_before)
	assert_almost_eq(building.get_health(), health_before, 0.001, "aura never changes health")
	assert_eq(building.scale, building_scale_before, "aura never moves or scales the building")


func test_upgrade_rebuild_swaps_aura_to_new_ability_radius() -> void:
	var start_def: BuildingDefinition = _make_definition(&"building.test_aura_tier1", &"building.barracks", HEALING_AURA_ID)
	var target_def: BuildingDefinition = _make_definition(&"building.test_aura_tier2", &"building.watchtower", COMMAND_AURA_ID)
	var building: BuildingEntity = _make_building(1701, start_def, true)
	add_root_node(building)
	var aura: BuildingAuraVisual = building.get_aura_visual()
	assert_not_null(aura, "tier 1 has aura visual")
	if aura == null:
		return
	assert_almost_eq(aura.get_effect_radius(), 5.0, 0.001, "tier 1 radius is healing aura radius")
	assert_true(building.begin_upgrade(target_def), "upgrade begins")
	assert_true(building.advance_upgrade(1.0), "upgrade work completes")
	assert_true(building.complete_upgrade(), "upgrade swaps definition")
	await wait_physics_frames(1)
	var upgraded_aura: BuildingAuraVisual = building.get_aura_visual()
	assert_not_null(upgraded_aura, "tier 2 keeps an aura visual")
	assert_eq(_count_named(building, BuildingAuraVisual.NODE_NAME), 1, "upgrade never duplicates the aura node")
	if upgraded_aura == null:
		return
	assert_true(upgraded_aura == aura, "aura node is reused across the upgrade")
	assert_eq(upgraded_aura.get_aura_ability_id(), COMMAND_AURA_ID, "aura switches to the new ability")
	assert_almost_eq(upgraded_aura.get_effect_radius(), 6.0, 0.001, "upgraded aura radius follows new ability")
	assert_true(upgraded_aura.visible, "upgraded aura is visible")
	var ring: MeshInstance3D = upgraded_aura.get_ring_node()
	if ring != null and ring.mesh is TorusMesh:
		assert_almost_eq((ring.mesh as TorusMesh).outer_radius, 6.0, 0.001, "upgraded ring mesh uses new radius")
	assert_true(upgraded_aura.get_aura_color().is_equal_approx(BuildingAuraVisual.COMMAND_COLOR), "upgraded aura uses new colour")
	var construction_visual: BuildingConstructionVisual = building.get_construction_visual()
	assert_not_null(construction_visual, "upgraded building keeps a construction visual node")
	if construction_visual != null:
		assert_eq(construction_visual.get_stage_index(), BuildingConstructionVisual.STAGE_COMPLETE, "upgraded building shows the finished model")
		assert_false(construction_visual.has_built_geometry(), "upgraded building builds no stage geometry")
