# Building Grounding (Part A) — Integration Notes

Presentation-side fix for "kurulan binaların yükseklikleri hatalı": buildings placed on
uneven terrain hovered or sank at their corners because `SkirmishWorld._spawn_building`
anchored the entity at a single centre ground sample and no model had a foundation skirt.

Owner: Agent G. Spec: `docs/BUILDING_GROUNDING_AND_MAP_EDGE_CONTRACT.md` Part A.

## What changed

| File | Role |
|---|---|
| `scripts/presentation/content/building_grounding.gd` (new) | Pure helpers: `model_bounds`, `slab_half_extents`, `build_foundation`, `is_supported`, `margin_for`, `sample_anchor_y`, `foundation_material`. |
| `scripts/entities/skirmish/building_entity.gd` | `_insert_foundation(model)` called from `_ensure_visuals()` and `_rebuild_visuals()`: adds `Foundation` as the **first** child of `VisualRoot`. |
| `tests/unit/test_building_grounding.gd` (new) | Helper math, geometry, skip rules, margin, triangle budget, determinism, `sample_anchor_y`. |
| `tests/integration/test_building_entity_foundation.gd` (new) | Real definitions through `BuildingEntity.setup`, upgrade rebuild, unsupported skips, construction squash, neutral stone material. |

Not touched (owned by other agents): `skirmish_build_placer.gd` (Agent B 2a),
`skirmish_world.gd` (Agent B 2b), HUD/match files, model factories.

## Foundation geometry (`BuildingGrounding.build_foundation`)

All values are in the building's local space (model origin is the ground anchor, Y up).

| Part | Size / position | Colour (vertex colour, sRGB) |
|---|---|---|
| Slab cap band | full slab half extents `(hx, hz)`, Y from `-0.02` to `+0.02` (`SLAB_TOP = 0.02`, `CAP_THICKNESS = 0.04`) | top `#a6a399`, sides `#918e86` |
| Slab body | `(hx - 0.03, hz - 0.03)`, Y from `-0.12` to `-0.02` (total slab thickness `0.14`) | `#807d76` |
| Corner stones (4) | square blocks `clamp(min(hx,hz)*0.28, 0.16, 0.34)` at the four body corners, standing `0.015` proud (still under the cap lip), Y `-0.12..-0.02` | `#99968c` |
| Skirt | inset `SKIRT_INSET = 0.06` from the slab edge: `(hx - 0.06, hz - 0.06)`, Y from `-0.11` down to `-SKIRT_DEPTH = -1.0` | `#5f5c56` (clearly darker than the slab top) |

- `hx = max(max(|model.min.x|, |model.max.x|), footprint.x / 2) + margin`, same for `hz`
  (`slab_half_extents`). Symmetric around the entity origin, so it covers both the real
  model AABB and the gameplay footprint.
- `margin = BuildingGrounding.margin_for(definition)`: `SLAB_MARGIN = 0.12` for regular
  buildings, `WALL_MARGIN = 0.06` for walls (`definition.blocks_movement == true`).
- Output: `Node3D` named `Foundation` with one `MeshInstance3D` child (`StonePlinth`)
  holding a **single merged vertex-coloured `ArrayMesh`**: 7 boxes = **84 triangles**,
  one draw call, deterministic vertex/normal/colour data. `cast_shadow = ON`, shadows
  received by default. No collision shape, no script, no physics.
- Material: shared `StandardMaterial3D` `building_foundation_stone`
  (`vertex_color_use_as_albedo = true`, `vertex_color_is_srgb = true`, roughness 0.95).
  `TeamColorApplier` only recolours materials named `placeholder_team_blue*` or
  `team_tint_*`, so the foundation is never team-tinted.

### Sample dimensions (real definitions, `skirmish_match` models)

| Building | Footprint | Model XZ | Margin | Slab XZ | Skirt XZ | Y range | Tris |
|---|---|---|---|---|---|---|---|
| `barracks` | 2.6 × 2.6 | 3.05 × 2.80 | 0.12 | 3.29 × 3.32 | 3.17 × 3.20 | -1.00 .. +0.02 | 84 |
| `tavern` | 2.8 × 2.8 | 3.17 × 2.69 | 0.12 | 3.50 × 3.04 | 3.38 × 2.92 | -1.00 .. +0.02 | 84 |
| `workshop` | 2.8 × 2.8 | 3.22 × 3.06 | 0.12 | 3.49 × 3.45 | 3.37 × 3.33 | -1.00 .. +0.02 | 84 |
| `grand_bastion` | 2.4 × 2.4 | 2.83 × 2.90 | 0.12 | 3.07 × 3.19 | 2.95 × 3.07 | -1.00 .. +0.02 | 84 |
| `caravanserai` | 2.8 × 2.8 | 2.90 × 2.88 | 0.12 | 3.14 × 3.22 | 3.02 × 3.10 | -1.00 .. +0.02 | 84 |
| `stone_wall` | 2.0 × 2.0 | 1.95 × 1.86 | 0.06 | 2.12 × 2.12 | 2.00 × 2.00 | -1.00 .. +0.02 | 84 |
| `wooden_wall` | 2.0 × 2.0 | 2.05 × 1.46 | 0.06 | 2.17 × 2.12 | 2.05 × 2.00 | -1.00 .. +0.02 | 84 |

### Supported vs skipped (`BuildingGrounding.is_supported`)

| Case | Foundation |
|---|---|
| Regular buildings (barracks, tavern, workshop, grand_bastion, caravanserai, ...) | yes, margin `0.12` |
| Walls (`wooden_wall`, `stone_wall`, `reinforced_wall`, `great_wall`; `blocks_movement`) | yes, margin `0.06` |
| `building.field` (`definition.is_field()`, `field_food_capacity > 0`) | no |
| Water buildings (`definition.requires_water`: `building.dock`, `building.shipyard`) | no |
| `building.campfire` (`SKIP_KEYS`) | no |

### `BuildingEntity` wiring

- `_ensure_visuals()` builds the model, then `_insert_foundation(model)` appends the
  foundation and calls `_visual_root.move_child(foundation, 0)`. `VisualRoot` children
  end up as `[Foundation, Model, TeamBaseDisc, TeamBanner]`.
- `_rebuild_visuals()` (in-place upgrade) removes and frees **all** `VisualRoot` children
  (model, foundation, team marker/banner), builds the new tier model and calls
  `_insert_foundation(model)` again — exactly one `Foundation` exists after an upgrade,
  sized for the new tier's model AABB and footprint.
- Because `Foundation` is a child of `VisualRoot`, `_update_construction_visual()`'s
  vertical squash (`scale.y` 0.35 → 1.0) and the building's yaw apply to it.
- `_apply_team_visuals()` runs after insertion; it appends `TeamBaseDisc` / `TeamBanner`
  and leaves the foundation's neutral material untouched.

## Snippet 1 — `SkirmishWorld._spawn_building` anchor upgrade (for Agent B 2b)

Current code anchors at one centre sample (`_ground_height_at(position.x, position.z)`).
Opt-in upgrade: raise the anchor to the highest of 9 footprint samples, so the uphill
side is never buried under the slab; the 1 m skirt covers the downhill side. The
foundation will look best (and the team ring / selection ring most centred) when the
world uses this anchor. `sample_anchor_y` returns the highest sample (always `>=` centre),
so it never buries the uphill side.

```gdscript
## Ground anchor for a building footprint: highest of 9 footprint samples (centre,
## 4 corners, 4 edge midpoints). The Foundation skirt (1.0 m) covers the rest.
func _building_anchor_y(definition: BuildingDefinition, position: Vector3) -> float:
	var map_definition: MapDefinition = get_map_definition()
	if definition == null or map_definition == null:
		return _ground_height_at(position.x, position.z)
	return BuildingGrounding.sample_anchor_y(map_definition, position, definition.footprint)
```

```gdscript
func _spawn_building(
	player_id: int,
	building_id: StringName,
	position: Vector3,
	constructed: bool
) -> BuildingEntity:
	var definition: BuildingDefinition = get_building_definition(building_id)
	if definition == null or not is_finite(position.x) or not is_finite(position.z):
		return null
	var building := BuildingEntity.new()
	var building_entity_id: int = _next_entity_id
	_next_entity_id += 1
	var stats: Dictionary = _resolve_building_stats_for(player_id, definition)
	building.setup(building_entity_id, definition, player_id, constructed, stats)
	# Was: Vector3(position.x, _ground_height_at(position.x, position.z), position.z)
	building.position = Vector3(position.x, _building_anchor_y(definition, position), position.z)
	if definition.is_field():
		building.ensure_field_state(constructed)
		building.apply_field_visual(building.get_field_state().get_state())
	building.get_state().died.connect(_on_building_died.bind(building))
	_register_entity(building, building_entity_id)
	return building
```

Notes:
- `get_map_definition()` already exists in `SkirmishWorld`; if it is unavailable, pass
  `_map.get_definition()` when `_map != null`.
- If the world adopts `_building_anchor_y`, the build placer preview should use the same
  Y so the ghost does not sit lower than the final building (see Snippet 2, optional part).
- Fields/campfires/docks may use either anchor; they have no foundation and sit flat.

## Snippet 2 — `SkirmishBuildPlacer._create_ghost` foundation preview (for Agent B 2a)

Insert right after the model is added and tinted in `_create_ghost(definition)` (do not
edit `skirmish_build_placer.gd` from Part A). The foundation must be tinted with the same
translucent ghost material and must not cast shadows.

```gdscript
func _create_ghost(definition: Variant) -> void:
	# ... existing _free_ghost(), _ghost_material setup, _ghost_root creation ...
	var model_key: StringName = StringName(str(definition.get("model_key")))
	var model: Node3D = PlaceholderModelFactory.build_model(model_key)
	if model == null:
		model = _build_fallback_box(definition)
	_ghost_root.add_child(model)
	for mesh: MeshInstance3D in _collect_meshes(model):
		mesh.material_override = _ghost_material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# --- Foundation preview (skip fields / water buildings / campfire) --------
	if definition is BuildingDefinition:
		var building_definition: BuildingDefinition = definition as BuildingDefinition
		if BuildingGrounding.is_supported(building_definition.building_id, building_definition):
			var bounds: AABB = BuildingGrounding.model_bounds(model)
			var margin: float = BuildingGrounding.margin_for(building_definition)
			var foundation: Node3D = BuildingGrounding.build_foundation(bounds, building_definition.footprint, margin)
			_ghost_root.add_child(foundation)
			_ghost_root.move_child(foundation, 0)
			for mesh: MeshInstance3D in _collect_meshes(foundation):
				mesh.material_override = _ghost_material
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# ... existing footprint ring, _ghost_root.visible = false ...
```

Optional (only if `SkirmishWorld` adopts `_building_anchor_y` in Snippet 1): in
`update_preview`, after `_ghost_root.position = position`, raise the ghost to the same
anchor so preview and final placement agree on slopes:

```gdscript
	var map_definition: MapDefinition = null
	if _map != null and _map.has_method("get_definition"):
		map_definition = _map.call("get_definition") as MapDefinition
	var footprint: Vector2 = Vector2(2.4, 2.4)
	var footprint_variant: Variant = _active_definition.get("footprint") if _active_definition != null else null
	if footprint_variant is Vector2:
		footprint = footprint_variant as Vector2
	_ghost_root.position = Vector3(
		position.x,
		BuildingGrounding.sample_anchor_y(map_definition, position, footprint),
		position.z
	)
```

(`_active_definition` / `_active_building_id` are illustrative names for whatever the
placer already stores in `begin()`; adapt to the existing fields.)

## Tests

- Unit: `res://tests/unit/test_building_grounding.gd` (6 tests)
- Integration: `res://tests/integration/test_building_entity_foundation.gd` (5 tests)

```bash
timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import
SUITES="res://tests/unit/test_building_grounding.gd,res://tests/integration/test_building_entity_foundation.gd,res://tests/unit/test_content_models.gd,res://tests/unit/test_building_damage_visual.gd,res://tests/integration/test_building_progression.gd,res://tests/integration/test_skirmish_field.gd,res://tests/integration/test_building_prerequisites_world.gd,res://tests/unit/test_code_hygiene.gd" \
  timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd
```

## Screenshots

Harness: `/tmp/opencode/building_grounding/diag_grounding.gd` (`PREFIX=before|after`,
`DISPLAY=:2`, `skirmish_match.tscn`, HUD hidden, `world._spawn_building(1, id, pos, true)`).
Outputs live in `/tmp/opencode/building_grounding/`:

- `before_low_*.png` / `before_mid_*.png` / `before_rts_*.png` — captured before the change.
- `after_low_*.png` (pitch 26°, downhill-facing 3/4 view), `after_mid_*.png` (pitch 36°),
  `after_walls_low.png`, `after_rts_cluster.png` / `after_rts_west.png` (pitch 52° RTS),
  `after_real_rts_*.png` (same RTS views with full map dressing visible).

Spots used (duel match map, seed 317): grand_bastion (4.0, -4.0) gap 0.45 m; caravanserai
(13.0, 13.0) gap 0.35 m / bury 0.32 m; tavern (12.5, 9.0) gap 0.29 m; barracks (17.4, 6.2)
gap 0.13 m / bury 0.29 m; workshop (12.6, -3.0) gap 0.29 m; stone_wall (10.0, 11.0) gap
0.20 m; wooden_wall (8.0, 8.2) gap 0.08 m.

## Known limitations

- Skirt depth 1.0 m covers the worst allowed raise (~0.6 m on the duel map) plus the slab
  thickness; extreme cliffs beyond that would still expose the skirt bottom.
- During early construction the `VisualRoot` vertical squash (0.35×) also squashes the
  foundation: the skirt reaches 0.35 m below the anchor at 0 % progress and grows linearly
  (0.6 m deep at ~39 % progress), so on the steepest duel-map slopes the downhill gap is
  fully covered from roughly 40 % construction progress onward. This follows the contract
  (foundation inside `VisualRoot` so construction squash and yaw apply to it).
- The build ghost and world anchor do not get the foundation/sampling automatically until
  Agent B applies Snippets 1 and 2 (files owned by Agent B).
- Foundation geometry is a merged mesh: slab, skirt and corner stones share one material
  (colours come from vertex colours), so they cannot be recoloured separately at runtime
  without changing `build_foundation`.
- `model_bounds` ignores hidden subtrees and non-`MeshInstance3D` geometry; all current
  building models are `MeshInstance3D` primitives so this is exact today.
