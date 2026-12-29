# Ditch UX / Network / HUD Report — DITCH-UX-NET

Repo: `/home/a/test/game` (Godot 4.8, HEAD `a3f9a90` + concurrent WIP, no commit/push).
Scope: presentation placement UX, network placement parity, HUD icon/help/hints for `building.ditch`; core simulation/domain/data owned by DITCH-CORE.

## Contract consumed

- `BuildingDefinition.is_ditch` + `building.ditch` (`data/buildings/ditch.tres`, footprint `2.2 × 2.2`, `blocks_movement = true`, `buildable = true`, model key `building.ditch`).
- `WallLinePlanner.is_chainable(ditch) == true`, `get_segment_spacing(ditch) == 2.2`; `BuildGrid.is_free_placement(ditch) == true`.
- `DitchModel.build()` at `res://scripts/presentation/content/ditch_model.gd` (procedural trench + hidden water plane, local +X = chain axis).
- `SkirmishWorld.request_build_wall_line` accepts ditch ids/free positions/yaws; `building.ditch` unlocked in Outpost age build menu via `SkirmishContentRegistry` / `data/ages/outpost.tres`.

## Implemented

### 1. Local placement + wall-chain ghost

- `scripts/presentation/skirmish/wall_chain_ghost_preview.gd`
  - Added `is_ditch_definition`, `is_ditch_model_key`, `has_ditch_model`, `build_ditch_model` (preloads `DitchModel` script and calls `DitchModel.build()`), `build_preview_model` shared helper, and `placement_hint`.
  - `is_free_placement`, `is_chainable`, `chain_spacing` treat ditches like walls/bridges (ditch chain spacing 2.2 m from planner, fallback long axis).
  - `rebuild(..., ditch := false)` builds chain ghosts from `DitchModel.build()` instead of unknown placeholder/fallback box; no unknown-model warnings. Ghosts/plates/4-bar outlines keep per-segment yaw.
- `scripts/presentation/skirmish/skirmish_build_placer.gd`
  - Single ghost uses `WallChainGhostPreview.build_preview_model` (DitchModel for ditch), collects/tints all meshes correctly, skips stone plinth foundation for ditch (matches `BuildingEntity._insert_foundation`).
  - Single placement rotates with mouse wheel (15°/5° Shift) and confirms via `request_build(..., yaw)`; drag chain uses planner spacing, rotated ghost models/plates/outlines, and confirms via `request_build_wall_line(..., positions, yaws)`.
  - Feedback/hints use shared `placement_hint` (ditch hint: "left-click to place or drag a ditch line; mouse wheel rotates single placement; right-click or Esc to cancel."). Walls/bridges/ordinary buildings unchanged.

### 2. Network placement parity

- `scripts/presentation/match/network_build_ghost.gd`
  - `is_free_placement` and `is_wall_line_definition` include ditches; ghost model built through shared preview helper (DitchModel, fallback box only if null).
  - Full footprint plate (`2.2 × 2.2`) and rotated OBB validation/rotation already shared; ditch chain append uses 2.2 m spacing and per-point yaws.
- `scripts/presentation/match/network_match_input.gd` (string-only changes, line count stays 998)
  - Feedback text updated to "wall/bridge/ditch line"; flow unchanged: click appends rotated points, right-click/Enter sends `build_wall_line` with `building_id`, `positions`, `yaws` (no codec schema change).
- `scripts/presentation/match/network_match_intents.gd`
  - Ditch placement advisory mirrors server shoreline rule: deep static water (`DitchRules.SHORE_DEPTH_LIMIT`) rejected, shoreline/land allowed; worker range matches other chainables. `build_wall_line` intent/codec unchanged.

### 3. HUD / build icon

- `scripts/presentation/skirmish/hud_icon_catalog.gd`: added `&"building.ditch"` to `KNOWN_KEYS`.
- `scripts/presentation/skirmish/hud_icon_buildings.gd`: added vector `building.ditch` glyph (earth banks, dark trench, teal water channel, plank bridge).
- `scripts/presentation/hud/building_thumbnail_cache.gd` + `icon_thumbnail_cache.gd`: minimal special-case resolves `building.ditch` → `DitchModel.build()` (mirrors WoodenBridgeModel special-case) so rendered clients get a 3D tile thumbnail; vector glyph remains fallback when renderer/model unavailable. `building.ditch` is auto-listed by `_resolve_buildable_ids` from world/registry/ages.

### 4. Help + HUD hints

- `scripts/presentation/ui/help_content_sections.gd`: added **Ditches** card row (drag-dig free-angle lines like walls, dry ditch blocks land, started at water edge fills and ships sail through filled connected ditches, Wooden Bridge over ditch lets land units cross); updated Water/fords, Wooden bridges, Wall/gates/building placement rows to include ditches.
- `scripts/presentation/skirmish/match2_hud_sync.gd`: placement hint branch shows ditch-specific guidance (water-edge fill, bridge over it) and drag progress `drag a ditch line: N segments ...`; generic wall hint now mentions wall/bridge/ditch.

## Validation

Godot binary: `/home/a/test/Godot_v4.8-stable_linux.x86_64`

| Check | Command | Result |
|---|---|---|
| Parse owned scripts | `--headless --path . --check-only --script res://<file>` for all 11 modified owned files | **PASS** (all 11) |
| Class cache refresh (new CORE `DitchRules`/`DitchModel`) | `timeout 120 ... --headless --path . --editor --quit` | **PASS** |
| Local UX probe | `... --headless --path . --script /tmp/opencode/ditch_ux/probe_local.gd` | **PASS** 0 failures, 66 assertions (ditch registry/free/chainable/spacing 2.2, DitchModel single + chain ghost, no fallback box, rotation, free position, single confirm request_build yaw, drag line positions/yaws + `request_build_wall_line` capture, diagonal yaw -45°, bridge/wall/house unchanged) |
| Network/UX/HUD probe | `... --headless --path . --script /tmp/opencode/ditch_ux/probe_net.gd` | **PASS** 0 failures, 59 assertions (network ditch free/wall-line, DitchModel ghost + 2.2 plate/translucency, update/free position/rotation, advisory water parity, chain markers/yaws/footprint/cap/duplicate, intent+codec round-trip + forged player_id/owner/NaN/INF/>64 rejects, action count 39 unchanged, catalog/vector icon 48×48, thumbnail spec/DitchModel build, Outpost unlock, `_resolve_buildable_ids`, build-menu tile icon_key/name/action) |
| Help copy probe | `... --headless --path . --script /tmp/opencode/ditch_ux/probe_help.gd` | **PASS** 0 failures (Ditches row, Wooden bridges row, Building placement row) |
| Targeted unit suites | `SUITES="res://tests/unit/test_command_layer_codec.gd,res://tests/unit/test_security_fuzz.gd,res://tests/unit/test_network_protocol.gd,res://tests/unit/test_free_wall_bridge_rules.gd" timeout 240 ... --script res://tests/run_suites.gd` | **22/23 PASS, 1 FAIL** — `test_free_wall_bridge_rules.gd::test_plan_free_segments_spacing_endpoints_and_yaw_alignment` (expected ≤1.1, got 1.79: CORE planner now clamps `plan_free_segments` spacing to `MAX_CHAIN_SPACING = 2.2`, pre-existing test still passes `20.0` expecting 1.1 clamp; non-owned file). Reran filtered single method: same 1 failure only. Codec/security/network protocol all PASS. |
| Content validator | `timeout 120 ... --headless --path . --script res://tools/run_content_validation.gd` | **FAIL (1 error, 0 warnings)** — `[unknown_model_key] res://data/buildings/ditch.tres: model_key 'building.ditch' is unknown to PlaceholderModelFactory` (CORE/registry-owned data vs factory; our HUD/ghost bypass factory via `DitchModel`). Remaining 218 resources/ages/registry coverage pass. |
| Code hygiene | `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 ... --script res://tests/run_suites.gd` | **3/4 PASS, 1 FAIL** — `test_script_size_budget`: `scripts/application/services/world/skirmish_world_navigation.gd: 1119 lines` (CORE/concurrent WIP, non-owned; all owned files ≤1000 lines: build placer 989, network input 998, others smaller). Typing/discoverable/markers PASS. |
| Whitespace | `git diff --check -- <owned paths>` | **PASS** (exit 0) |

Temp probes/logs: `/tmp/opencode/ditch_ux/` (`probe_local.gd/.log`, `probe_net.gd/.log`, `probe_help.gd/.log`, `probe_static.gd`, `targeted_tests.log`, `content_validator*.log`, `hygiene.log`).

## Remaining / risks (non-owned)

- **Content validator blocker**: `data/buildings/ditch.tres` model key `building.ditch` is unknown to `PlaceholderModelFactory` (validator error). DITCH-CORE/integration owner must register/exempt the ditch key or teach the validator about procedural `DitchModel`; do not edit `placeholder_model_factory.gd` from UX scope.
- **Core planner test regression**: `test_free_wall_bridge_rules.gd` still expects `plan_free_segments` clamp ≤1.1 for raw spacing `20.0`, while CORE raised clamp to `MAX_CHAIN_SPACING = 2.2` for bridges/ditches. Core/test owner should reconcile (e.g. clamp per definition or update test expectation).
- **Core hygiene failure**: `skirmish_world_navigation.gd` is 1119 lines (>1000 budget) from concurrent CORE WIP; must be split/reduced by core owner.
- **Network HUD presenter hint** (resolved in follow-up): `scripts/presentation/match/network_hud_presenter.gd::_update_build_hint` was updated text-only from "left-click up to 24 wall points..." to `"left-click to add wall/bridge/ditch line segments, right-click / Enter sends, Esc cancels"`. Verified with `--check-only` PASS, grep shows no remaining "wall points" wording, `git diff --check` clean. Behavior/APIs unchanged.
- `DitchModel` water plane shares `WaterMaterial`; ghost preview overrides its mesh material via ghost tint (works; optional future polish: hide water plane in dry ghost preview to better signal dry vs filled).
