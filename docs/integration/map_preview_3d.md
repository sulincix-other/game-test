# 3D Map Preview, Spread Capture Sites and Claim Spire Landmarks

Integration notes for the non-map-domain parts of the request "increase map count /
use a 3D bird's-eye map model in map selection / configure maps on a base / keep
capture areas far apart and mark them with a building". Map archetype count and
the configurable archetype base are owned by the concurrent MAP-ISLAND-EXPAND
workstream (`scripts/domain/maps/**`, `data/maps/**`); everything here works from
`MapArchetypeRegistry.get_preview(id)` / `MapTypeCatalog` / `MapPreviewModel` and
therefore picks up new archetypes automatically without UI edits.

## A. 3D bird's-eye map preview (Map Select / Game Setup / Lobby)

### Architecture

| File | Responsibility |
|---|---|
| `scripts/presentation/menus/map_preview_3d_model.gd` (`MapPreview3DModel`) | Pure deterministic spec builder. Consumes the same preview dictionary as `MapPreview` (via `MapPreviewModel.build_draw_model`) or a definition-backed preview (`MapPreviewModel.preview_from_definition(definition, site_count)`), emits diorama geometry in world units (y up, +Z front): `land`, `water`, `ponds`, `rivers`, `paths`, `hills`, `mountains`, `patches`, `trees`, `starts`, `sites`, palette + framing. `site` positions come from `TerritoryPlacement.compute_anchors` (in a synthetic 100×100 space so the 0.40×short-edge fraction/anchor ring apply) and are projected onto land when needed; sparse schematic previews receive deterministic extra wood clusters; `MAX_TREES=72`. Specs are cached (≤32, defensive copies). |
| `scripts/presentation/menus/map_preview_3d.gd` (`MapPreview3D extends SubViewportContainer`) | Owns a `SubViewport` with `own_world_3d = true`, `gui_disable_input = true`, MSAA 2×, `UPDATE_ONCE` for static cards (only the hero preview switches to `UPDATE_ALWAYS` while swaying). Scene: golden-hour `ProceduralSky` + warm key `DirectionalLight3D` with shadows + cool fill light + angled perspective `Camera3D` (fov 32°, elevation 50°, yaw 26°) + diorama root. Geometry: framed plinth + brass rim, ocean slab or land slabs with sand shore + top disc + surface tone patches, lakes/ponds/river/road strips, low-poly hills/snow-capped mountains, MultiMesh trees (3 tone groups + trunks), spawn camps (pad, team tent, banner pole/flag), and per capture site the `TerritorySiteModelFactory` Claim Spire + gold capture ring. Shared static mesh/material caches keep 12 cards cheap (≈1.5 ms build, ≈180 nodes per card diorama). `clear()` / `set_diorama()` remove+frees old geometry; no physics nodes and `mouse_filter = IGNORE`. |
| `scripts/presentation/menus/map_preview.gd` (`MapPreview`) | Keeps its existing public API and 2D procedural fallback. Embeds a `MapPreview3D` child (`show_behind_parent = true`, full-rect anchors) and, when active, draws only the frame/corner masks/vignette/hover/focus highlights over the 3D viewport. `set_preview`, `set_preview_for_type`, `set_preview_definition` rebuild the diorama; `ambient_motion` drives the slow ±9° camera sway (16 s period) and is suppressed when `MapPreview.prefers_reduced_motion()` is true. New getters: `get_3d_preview()`, `is_3d_active()`, `get_diorama_spec()`. |
| `scripts/presentation/menus/map_preview_model.gd` | `build_draw_model` now also reads optional `sites` / `site_radius` preview metadata; `preview_from_definition(definition, site_count = 3)` exports normalized `forests`, `sites` (from `TerritoryPlacement.compute_anchors`) and `site_radius`. Existing keys/markers remain backwards compatible. |

Game Setup (`%MapTypePreview`) and the lobby (`LobbyWidgets._map_preview`) already use
`MapPreview`, so they receive the 3D diorama without extra placement edits. Future
archetypes only need to register in `MapArchetypeRegistry` / return a preview dict;
cards and hero panel are generated from `MapTypeCatalog.get_ids()`.

Caching / performance:
- Diorama specs cached by `(kind, preview.hash(), site_count)` (`MapPreview3DModel.cache_size()`, `clear_cache()`).
- Shared primitive meshes/materials cached in `MapPreview3D` (`shared_cache_size()`, `clear_shared_caches()`), asserted bounded (<160 entries) in tests.
- Cards render once (`UPDATE_ONCE`); rebuilding replaces diorama groups (constant root child count, no leaked viewports/nodes; verified by `WeakRef` test).
- Headless tests never read pixels; `is_3d_active()`, SubViewport/camera/world flags, diorama node counts and specs are validated logically.

### Screenshots (`/tmp/opencode/map_preview_3d/`)

| File | State |
|---|---|
| `01_map_select_1600x900_selected_mainland.png` | 1600×900 Map Select, selected Mainland hero diorama + cards |
| `02_map_select_1600x900_hover_island.png` | 1600×900, hovered Island card previewed in hero |
| `03_map_select_1600x900_selected_again_mainland.png` | 1600×900, hero returns to Mainland |
| `04_map_select_1280x720_hero_sea.png` | 1280×720, Sea Archipelago hero diorama + cards |
| `05_territory_site_landmark_in_match.png` | In-match claim spire landmark (world terrain frame was black in that capture because a concurrent agent's in-progress `placeholder_model_factory.gd` edit broke terrain model compilation at capture time; landmark node itself rendered correctly and headless integration tests passed) |

Earlier shots (`map_select_1600x900_hero_{mainland,ponds,island,sea,oasis}.png`, `map_select_1280x720_hero*.png`) are also in the folder from the tuning pass.

## B. Capture sites far apart (`TerritoryPlacement`)

`scripts/domain/territory/territory_placement.gd` contract:
- `min_site_spacing(bounds) = max(0.40 × min(bounds.x, bounds.y), 28 m)` (`SITE_SPACING_FRACTION = 0.40`, `MIN_SITE_SPACING = 28.0`, legacy alias `SITE_SPACING`).
- Anchors: 1 site at centre; 2 sites opposite on the spawn-axis perpendicular at ±radius; 3+ sites on an evenly spaced ring oriented from the perpendicular of the main spawn axis. Ring radius = `max(0.30 × short edge, chord_required_radius)` capped at `0.42 × short edge` (`FLANK_OFFSET_FRACTION = 0.30`, `ANCHOR_RADIUS_CAP = 0.42`); anchors clamped to a 6 % safe inset.
- Search rings scale with bounds: `SEARCH_RADIUS_FRACTIONS = [0, 0.025, 0.05, 0.08, 0.12, 0.17, 0.23, 0.30]` × short edge (minimum 1.5 m), 16 angles; legacy `SEARCH_RADII` kept for API compatibility.
- Candidate validation: inside bounds inset `max(2, 0.6×radius)`, walkable per world callable, ≥ `max(9, capture_radius + 4)` from every spawn (`SPAWN_CLEARANCE`, `SPAWN_RADIUS_MARGIN`), ≥ 2.5 m from occupied nodes/buildings, ≥ `min_site_spacing` from already placed sites. If no spot satisfies everything the site is skipped (never clustered, never on water). Capture radius/ownership rules are unchanged; the landmark adds no colliders.

### Measured pairwise site distances (seed 317, mainland; old algorithm vs new)

| Map | Bounds | Min spacing contract | Old algorithm pairwise (m) | New pairwise (m) |
|---|---|---|---|---|
| OLD duel | 72×66 | 28.0 | 14.5, 14.5, 29.0 | 34.3, 34.3, 34.3 |
| OLD four | 90×82 | 32.8 | 18.0, 18.0, 36.1 | 42.6, 42.6, 42.6 |
| OLD six | 110×100 | 40.0 | 22.0, 22.0, 44.0 | 52.0, 52.0, 52.1 |
| OLD eight | 136×124 | 49.6 | 27.3, 27.3, 54.6 | 64.4, 64.4, 64.4 |
| OLD huge | 176×162 | 64.8 | 35.6, 35.6, 71.3 | 84.2, 84.2, 84.2 |
| Current duel (2p) | 144×132 | 52.8 | 27.9, 29.0, 56.9 | 67.5, 68.6, 70.7 |
| Current four (4p) | 180×164 | 65.6 | 36.1, 36.1, 72.2 | 81.8, 85.2, 85.6 |
| Current six (6p) | 220×200 | 80.0 | 44.0, 44.0, 88.0 | 103.9, 103.9, 103.9 |
| Current eight (8p) | 272×248 | 99.2 | 54.6, 54.6, 109.1 | 123.8, 128.9, 129.5 |
| Current huge (8p) | 352×324 | 129.6 | 71.3, 71.3, 142.6 | 168.4, 168.4, 168.4 |

(Old-size rows are equivalent spawn/clear-land layouts for the pre-expansion presets; current rows use real `MapGenerator.generate_for_match` definitions with dry-land validation. Old algorithm computed with its 0.22 flank offset, 8 m spacing and 26 m max search rings.)

## C. Capture-area landmark building ("Claim Spire")

`scripts/presentation/content/territory_site_model_factory.gd` (`TerritorySiteModelFactory`):
- Primitive-only self-authored low-poly model: stepped octagonal stone plinth (`MODEL_RADIUS` ≈ 1.5 m footprint), diamond obelisk spire (~3.5 m total, `MODEL_HEIGHT = 3.5`), gold collar/finial, 4 buttresses, 4 brazier pillars with emissive flames, front banner + trim + round shield emblem and two side pennants sharing one dynamic team material, glowing octahedral spire gem. Grounded at y=0, centred, front +Z, 34 meshes, **no collision shapes / physics bodies**.
- API: `build_landmark() -> Node3D`, `apply_team_tint(landmark, color, glow)`, `team_color(team_id)` / `team_glow(team_id)` (neutral bronze/gold for team ≤ 0, `AccessibilityPalette.team_color` otherwise), `build_capture_ring(radius) -> MeshInstance3D` + `set_ring_color(ring, color, alpha)`, `build_progress_ring(radius) -> MeshInstance3D` + `update_progress_ring(ring, radius, progress, color)` (flat ImmediateMesh annulus sector, deduped by progress), `CONTESTED_COLOR`.

`scripts/presentation/skirmish/territory_site_visual.gd` (`TerritorySiteVisual extends Node3D`):
- `configure(site_id, capture_radius, world_x, ground_y, world_z)` builds `Landmark`, `CaptureRing` (capture radius, y 0.06) and `ProgressRing` (y 0.08).
- `apply_state(owner_team, capturing_team, progress, contested)`: owner team (else capturing team, else neutral) tints banners + emissive glow; contested switches ring/progress to orange alert and speeds pulse; captures show progress arc.
- `advance(delta, elapsed)`: subtle flame flicker + ring/progress pulse (faster when contested).
- Getters: `get_site_id`, `get_capture_radius`, `get_owner_team`, `get_capturing_team`, `get_progress`, `is_contested`, `get_team_color`, `get_glow_color`, `get_landmark`, `get_capture_ring`, `get_progress_ring`, `get_flame_count`.

`scripts/presentation/skirmish/territory_site_visual_layer.gd` (`TerritorySiteVisualLayer extends Node3D`):
- `sync_sites(rows, ground_provider = Callable())`, `sync_from_world(world)` (uses `world.get_capture_sites()`), `sync_from_mirror(mirror, ground_provider)` (uses `mirror.get_sites()` flat rows; ground projected via callable; radius from row `capture_radius` → definition → `CaptureSiteRegistry` → 4.5 default), `clear()`, `advance(delta)`.
- Reuses visuals on state-only updates, rebuilds on radius change, frees stale site nodes on every sync. Getters: `get_site_visual(site_id)`, `get_site_visual_by_key`, `get_site_visual_count`, `get_site_ids`, `has_site`, `get_positions`, `get_elapsed_seconds`, `get_sync_count`, `get_build_count`, `get_removed_count`, `set_pulse_enabled`, `is_pulse_enabled`.

### Integration hooks applied

Local skirmish (`scripts/presentation/skirmish/skirmish_match.gd`, re-read before edit; HERO's edits were in unrelated selection-context functions):
- new field `var _territory_visuals: TerritorySiteVisualLayer = null`, getter `get_territory_visuals()`.
- `_refresh_territory_views()` calls `_configure_territory_visuals()` which lazily creates `TerritorySiteVisuals` and calls `sync_from_world(_world)`.
- `_sync_initial_state()` calls `_configure_territory_visuals()` before `_refresh_minimap()`.
- `_process(delta)` advances the layer pulse each frame and re-syncs it every `HUD_REFRESH_INTERVAL` (0.1 s) so capture progress arcs stay live.

Network match (`scripts/presentation/match/network_match_presenter.gd`, was unmodified before this task):
- replaced the old single-torus `_site_views` marker with a lazily created `TerritorySiteVisualLayer` under `_site_root` (`NetSites`); `_sync_sites()` calls `sync_from_mirror(_mirror, Callable(self, "_site_ground_y"))`; `advance(delta)` advances it; `clear_views()` clears it; `get_site_view_count()` delegates to the layer; getter `get_territory_visuals()`. `SITE_RING_RADIUS/THICKNESS/HEIGHT` constants and `_make_site_marker()` removed.

Fallback hook snippets (if a concurrent edit reverts the local match hook): in `_ready()` after `_configure_map_edge_void()` add
```gdscript
_configure_territory_visuals()
```
and paste the `_configure_territory_visuals()` helper from `skirmish_match.gd`; in `_process(delta)` add
```gdscript
if _territory_visuals != null and is_instance_valid(_territory_visuals):
    _territory_visuals.advance(delta)
```
and re-sync in the 0.1 s refresh tick with `_territory_visuals.sync_from_world(_world)`.

## D. Tests run and results

Targeted suites (headless Godot 4.8, `SUITES=... tests/run_suites.gd`):
- `tests/unit/test_territory_rules.gd` — 17/17 PASS (updated placement test + new spacing contract across 44×40…352×324, narrow-pocket skip).
- `tests/unit/test_map_preview_3d.gd` — 5/5 PASS (deterministic specs for all archetypes, definition-backed forests/mountains/sites, live SubViewport/camera/lights/diorama + rebuild/no-leak/fallback, reduced motion, bounded caches).
- `tests/unit/test_territory_site_visual.gd` — 5/5 PASS (landmark bounds/meshes/tint/no colliders, ring + progress arc, site state colors/pulse, world-snapshot sync + stale cleanup, flat mirror + ground projection + radius rebuild).
- `tests/unit/test_map_select_visuals.gd` + `tests/unit/test_map_preview_terrain.gd` + `tests/integration/test_map_select.gd` — 20/20 PASS.
- `tests/integration/test_map_select_3d.gd` — 3/3 PASS (1600×900 & 1280×720 cards/hero diorama rects inside panel/cards, focus/preview_card updates, no input blocking).
- `tests/integration/test_territory_site_visuals_match.gd` — 2/2 PASS (local skirmish layer mirrors 3 world sites, real unit capture changes landmark owner/banner/ring; network presenter mirrors flat site rows with ground projection + clear).
- `tests/integration/test_territory_world.gd` — 10/10 PASS.
- `tests/integration/test_network_skirmish_match.gd::test_scene_boots_shared_hud_map_views_resources_and_readouts` — 1/1 PASS.
- `tests/unit/test_ui_copy_hygiene.gd` + `tests/integration/test_game_setup_page.gd` — 11/11 PASS.
- Content validator: 1 unrelated error from a concurrent in-progress unit/model edit (`data/units/transport_ship.tres: model_key 'unit.transport_ship' is unknown to PlaceholderModelFactory`), 0 warnings; no errors in our files.
- `tests/unit/test_code_hygiene.gd` — run last (see final report).

## E. Limitations / deferred

- Map count expansion and configurable archetype base remain with MAP-ISLAND-EXPAND; this work reads registry previews / generated `MapDefinition` automatically.
- 3D preview dioramas for schematic registry previews are stylized: forest clusters/hills are deterministic low-poly interpretations (definition-backed `set_preview_definition` uses real forests/mountains/hills/sites).
- Hero preview definition generation (`MapGenerator.generate_for_match` ≈1.4 s per map) is intentionally not triggered synchronously in the menu; cards are static `UPDATE_ONCE` viewports and only the hero sways while animating.
- Network capture radius falls back to `CaptureSiteRegistry`/4.5 m because snapshots do not carry `capture_radius`; ring radius matches registered definitions (Crossroads 5.0 m, River Ford / Old Watch 4.5 m, fallback 4.5 m).
- Visual tuning (camera framing/lighting) is advisory via screenshots; no pixel-diff tests exist.
