# Free Build + Wall/Watchtower Snap Report (PLACE-FREE-SNAP)

## Summary

- Removed tile-grid snapping from building placement: every building keeps the
  exact cursor XZ position and full normalized `rotation.y`; `BuildGrid`
  constants/legacy helpers remain for validator/AI compatibility.
- Extended fortification auto-snap bidirectionally across walls, gates and the
  defensive tower family (`building.watchtower`, `building.guard_tower`,
  `building.ballista_tower`, `building.grand_bastion`; explicit ids or `tower`
  tag). Walls/gates snap flush to tower ends and perpendicular faces; towers
  snap flush to wall/gate ends and perpendicular faces; all descriptors remain
  `{position, yaw, footprint}`.
- Authoritative placement (`SkirmishPlacementService.can_place_building` /
  `request_build`) snaps wall/gate/tower definitions after collecting alive
  wall/gate/tower descriptors (construction sites included; bridges/ditches/
  ordinary buildings excluded). Flush fortification adjacency uses
  `-WALL_JOIN_TOLERANCE` so touching is allowed without the ordinary 0.4 m
  clearance gap, while stacked/overlapping towers or wall/tower pairs are still
  rejected. Terrain/bounds/resource/other-building rules still run after snap.
- Wall-line batches snapshot pre-batch descriptors (walls/gates/towers), so
  endpoints/segments snap flush to existing towers while sibling segments stay
  gap-free.
- Added hold-right-mouse + drag horizontal yaw rotation for any active
  placement (`PlacementHoldRotate`), wired into local Skirmish and network
  match input. A right-button tap without drag still cancels (or finishes a
  network wall line as before); wheel rotation stays 15 deg / Shift 5 deg.
- Removed local ghost `TileGridOverlay` cells; every ghost shows its rotated
  model + footprint plate. Network ghost mirrors the same free position, yaw,
  snap advisory and rotated terrain validation.
- Updated placement hints and Help Codex rows with
  `free placement · hold right mouse + drag or wheel to rotate · tap
  right-click cancels` and wall/gate/tower auto-snap notes.

## Key APIs / Files

- `scripts/domain/construction/build_grid.gd`:
  `snap_for_definition()` now returns the exact position for all definitions;
  legacy `TILE_SIZE`, `snap_position`, `is_free_placement`, `is_exempt`,
  footprint tile helpers retained.
- `scripts/domain/construction/wall_line_planner.gd`:
  `DEFENSIVE_TOWER_IDS`, `is_defensive_tower()`, `is_snap_anchor()`;
  `find_wall_snap()` accepts walls, gates and defensive towers with existing
  signature and descriptor schema.
- `scripts/presentation/skirmish/placement_hold_rotate.gd` (new):
  pure hold-drag gesture state machine + `yaw_delta_for_dx()`.
- `scripts/presentation/skirmish/skirmish_build_rotate_input.gd` (new):
  typed input glue routing hold-rotate events to `SkirmishBuildPlacer`.
- `scripts/application/services/world/skirmish_placement_service.gd`:
  snap for `is_snap_anchor` definitions, tower descriptors in
  `collect_wall_snap_descriptors()`, fortification join-tolerance overlap rule.
- `scripts/application/services/skirmish_world.gd`:
  `_normalize_building_yaw()` normalizes full yaw for every definition;
  placement/snap doc comments updated; spawn OBB/nav/foundation paths already
  consume stored yaw.
- `scripts/application/services/world/world3_build_production_service.gd`:
  placement/wall-line batch comment/snap descriptor path (upgrade cost sections
  untouched).
- `scripts/presentation/skirmish/skirmish_build_placer.gd`: free yaw for all
  definitions, `set_preview_yaw`/`rotate_preview` for all, grid overlay removed.
- `scripts/presentation/skirmish/wall_chain_ghost_preview.gd`: snap gating via
  `is_snap_definition()`, tower descriptors from world/mirror, chain endpoint
  snap to towers, placement hints updated.
- `scripts/presentation/skirmish/skirmish_input_controller.gd`: hold-rotate
  gesture routing, wheel/rotate for all active placements, size 997 lines.
- `scripts/presentation/match/network_build_ghost.gd`: free pos/yaw + snap for
  all ghosts, footprint plate for all, hold-rotate event helpers.
- `scripts/presentation/match/network_match_input.gd`: free yaw send/update,
  hold-rotate routing, tap right-click legacy behavior; 989 lines.
- `scripts/presentation/match/network_match_intents.gd`: mirror snap advisory
  now includes towers; rotated footprint bounds/terrain advisory after snap.
- `scripts/presentation/ui/help_content_sections.gd`: placement/rotation help.
- `tests/unit/test_free_build_snap.gd` (new) and minimal update to the stale
  grid-snap assertion in `tests/unit/test_free_wall_bridge_rules.gd`.

## Validation

- `SUITES="res://tests/unit/test_free_build_snap.gd" ... --script res://tests/run_suites.gd`
  -> 6 tests, 0 failed.
- `SUITES="res://tests/unit/test_free_wall_bridge_rules.gd" ...` -> 11 tests,
  0 failed (old `snap_for_definition` house-grid assertions updated to exact
  free placement).
- Headless world probe `/tmp/opencode/free_build_snap/probe.gd` -> 81 passes,
  0 fails covering wall->tower end/side, tower->wall request_build end/side,
  tower descriptor collection (site included), stacking rejection,
  wall-line batch endpoint snap to tower, rotated Barracks exact pos/yaw/OBB/
  nav/spawn, rotated Town Center/castle OBB/nav/spawn, local ghost no
  TileGridOverlay + rotated house/tower preview, network mirror descriptor/
  snap parity and advisory bounds/too-far.
- `SUITES="res://tests/unit/test_code_hygiene.gd" ...` -> 4 tests, 0 failed
  (all touched/new scripts <= 1000 lines; touched controller 997 lines, network
  input 989 lines; public APIs typed).
- `tools/run_content_validation.gd` -> PASS (220 resources, 0 errors,
  0 warnings).
- `git diff --check` -> clean for touched files.
- Optional X11 screenshots captured with `DISPLAY=:2`:
  - `/tmp/opencode/free_build_snap/wall_tower_snap_ghost.png` (valid green
    watchtower ghost snapped flush to wall side, preview pos `(-57.1, -3.8)`,
    yaw `-1.571`, `ok=true snapped=true`).
  - `/tmp/opencode/free_build_snap/rotated_house_ghost.png` (rotated free
    house ghost + rotated placed house reference, yaw `0.620`, no grid cells).

## Risks / Remaining

- Network ghost terrain parity is advisory only (rotated bounds/water/mountain/
  slope sampling added), while overlap/cost/prerequisites remain server-final.
- Flush wall/tower touching can differ by floating-point epsilon; probe checks
  join tolerance (`-WALL_JOIN_TOLERANCE`) and the server accepts it.
- Wall->gate pair upgrade rules intentionally still ignore towers as gate
  neighbors (WALL-ECON scope untouched).
- HUD presenter strings owned by other agents still say "right-click / Esc
  cancels"; placement hints/Help Codex carry the new hold-drag rotation text.

## Parent validation (Rev 85, 2026-12-29)

- Editor class-cache refresh exit 0; content validator PASS **220 `.tres`, 0 errors/0 warnings** (49 buildings, 69 units, 9 registries/176 entries, 17 info); full `tests/run_tests.gd` PASS **20 suites / 127 tests / 0 failed / 8,173 assertions** (incl. `tests/unit/test_free_build_snap.gd` 6 tests + `tests/unit/test_free_wall_bridge_rules.gd` 11 tests); `bash tools/run_fast_checks.sh` PASS 4/4 (24 s); hygiene 4/4; `git diff --check` clean.
- X11 free-build snap capture PASS (`tower side ok=true snapped=true yaw=-1.571`; house yaw 0.620 no grid; screenshots `/tmp/opencode/free_build_snap/{wall_tower_snap_ghost,rotated_house_ghost}.png` inspected by parent); X11 final `skirmish_match` smoke PASS (1280×720, err=0, units_p1=4, world=true); Web export exit 0 + WebGL SwiftShader 0 errors.
- Network placement hints updated in `network_match_hud_glue.gd` (`on_placement_changed`) and `network_hud_presenter.gd` (build hint) to free placement + hold right mouse + drag or wheel rotate + tap right-click/Esc cancel + wall/gate/tower auto-snap. Residuals retained: network ghost advisory only (overlap/cost/prereqs server-final); wall→gate pair upgrade ignores towers as gate neighbors.
