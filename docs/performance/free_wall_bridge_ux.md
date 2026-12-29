# Free Wall / Bridge Placement UX — Report

## Scope

BUILD-UX-NET presentation and command-transport slice for free-placed walls,
gates and wooden bridges (water + land, free position, free full-angle yaw),
free-angle gap-free wall drag lines, mouse-wheel rotation, network parity,
codec/executor yaw transport and help text.

Owned files changed:

- `scripts/presentation/skirmish/skirmish_build_placer.gd`
- `scripts/presentation/skirmish/wall_chain_ghost_preview.gd`
- `scripts/presentation/skirmish/skirmish_input_controller.gd`
- `scripts/presentation/match/network_build_ghost.gd`
- `scripts/presentation/match/network_match_input.gd`
- `scripts/presentation/match/network_match_intents.gd`
- `scripts/networking/skirmish/skirmish_command_codec.gd`
- `scripts/networking/skirmish/skirmish_command_executor.gd`
- `scripts/networking/skirmish/skirmish_room_client.gd`
- `scripts/presentation/ui/help_content_sections.gd`

No commits, staging, or changes outside ownership were made.

## UX behavior

### Local placement (`SkirmishBuildPlacer`)

- Walls/gates (`blocks_movement`) and wooden bridges (`is_bridge`) use free
  placement: exact picked XZ position (no tile snap), no tile-grid overlay, and
  rotated square footprint plate + footprint-anchored height sampling.
- Ordinary buildings keep the 1.1 m grid snap and tile overlay.
- Added `_preview_yaw` plus public `rotate_preview(steps, fine = false)`
  (15 degrees per step, 5 with Shift), `set_preview_yaw(yaw)`,
  `get_preview_yaw()` and `is_free_placement()`. Rotation wraps to `[-PI, PI)`.
- `update_preview` and `confirm` pass yaw to `can_place_building` /
  `request_build`; preview returns `{ok, reason, position, yaw}`. The ghost
  rotates, re-anchors and re-validates immediately on rotation.
- Wall/gate/bridge drag preview uses the free planner
  (`WallLinePlanner.plan_free_segments` via
  `WallChainGhostPreview.plan_free_segments` with a local fallback), spacing
  from the definition chain spacing (2.2 m for bridges, 1.1 m for walls) and
  full-direction yaw aligning local +X with the drag. Each chain ghost uses its
  definition model/footprint (2.2x1.1 bridge plates/outlines) and rotates by
  its yaw. `confirm_wall_chain` sends free positions + yaws with the active
  building id (bridge or wall/gate).
- `get_chain_cells()` remains for compatibility and returns legacy tile
  coordinates derived from the free positions; positions/yaws are authoritative.
- Placement feedback now reads "left-click to place or drag a wall line; mouse
  wheel rotates single placement; right-click or Esc to cancel." for walls and
  "left-click to place or drag a bridge line end-to-end like walls; ..." for
  bridges (no 1.1 m/tile wording).

### Input (`SkirmishInputController`)

- While in build placement mode for a free/rotatable definition, mouse wheel
  up/down rotates the preview (Shift = fine 5 degree steps) and consumes the
  event so camera zoom does not run. Ordinary building placement, command modes
  and non-build mode leave wheel events unhandled for the camera.
- Existing left-press/release wall drag flow is unchanged; a single click on a
  rotated wall/gate or bridge confirms with the current preview yaw.
- Added public `rotate_build_preview(steps, fine = false)`.

### Network parity

- `NetworkBuildGhost`: no snap for free definitions (ordinary buildings still
  snap); ghost rotates by `_placement_yaw`; free/wall ghosts show a
  `FootprintPlate` sized to definition footprint (old `WallTilePlate` removed);
  free placement also passes the water advisory exception for bridges.
- `NetworkMatchInput`: added `_placement_yaw`, `_wall_yaws`,
  `get_placement_yaw()`, `get_wall_yaws()`, `rotate_placement(steps, fine)`,
  `set_placement_yaw(yaw)`; wheel rotation for free definitions with event
  consumption; `issue_build(..., yaw = 0.0)` and
  `issue_build_wall_line(..., yaws = [])`; wall line appends free planned
  segments (first click uses single-placement yaw), stores/sends positions and
  yaws, and creates rotated markers.
- `NetworkMatchIntents.build_build(..., yaw: float = 0.0)` emits `yaw`;
  `build_wall_line(..., yaws: Array = [])` emits `yaws`; placement advisory
  allows water for `is_bridge` definitions.
- `SkirmishRoomClient.request_build(..., yaw: float = 0.0)`.
- `SkirmishCommandCodec`: `build` accepts optional numeric `yaw` (finite,
  `abs <= 360`, missing defaults to `0.0`, malformed/non-finite/out-of-range
  rejected); `build_wall_line` keeps optional `yaws` with the same finite
  `abs <= 360` validation, accepting normalized full angles (`±PI`, `±6.283`,
  integers as floats) and defaulting missing yaws to an empty array.
- `SkirmishCommandExecutor`: passes `yaw` to `world.request_build` and
  `yaws` to `world.request_build_wall_line` (missing yaws safe for old
  payloads).

### Help text

- `help_content_sections.gd` terrain rows updated:
  - Walls & gates: free placement/rotation, gap-free free-angle drag line,
    alignment/sealing against trees and natural obstacles.
  - Wooden bridges: buildable on water or land, free placement/rotation,
    drag-chainable end-to-end like walls, walkable by land units.
  - Water & fords and Building placement: bridges/water crossing wording,
    bridge drag-chaining and ordinary buildings still grid-snapped.

## Validation

Environment: Godot `4.8.stable.official.6b1d9928d` headless, project root
`/home/a/test/game`. Class cache refreshed once with `--editor --quit` after
other agents added map classes.

- Parser check (`--check-only`) on all 10 owned scripts: PASS (rc=0 each).
- `SUITES="res://tests/unit/test_command_layer_codec.gd,res://tests/unit/test_security_fuzz.gd" ... run_suites.gd`:
  PASS, 12 tests, 0 failed.
- `SUITES="res://tests/unit/test_command_layer_codec.gd,res://tests/unit/test_security_fuzz.gd,res://tests/unit/test_network_protocol.gd"`:
  PASS, 15 tests, 0 failed.
- Temporary probe `/tmp/probe_build_ux.gd` (not committed): PASS — codec yaw
  accepted/rejected cases, intent canonical round-trips, free definition
  classification, diagonal free planner spacing/yaw alignment, local placer
  free bridge/wall rotation + validation yaw + confirm yaw + wall chain
  positions/yaws/rotated ghosts/legacy cells, ordinary house snap/overlay/yaw 0,
  network ghost free/snap/plate/rotation, wall append yaws/markers/duplicate,
  wheel rotation/consumption for local controller and network input.
- Temporary probe `/tmp/probe_executor.gd` (not committed): executor build and
  wall-line (typed yaws and empty yaws) calls execute without type errors.
- `tools/run_content_validation.gd`: PASS (218 resources, 0 errors, 0 warnings).
- `git diff --check` on owned files: clean (exit 0).
- Script line counts (all owned under 1000): build placer 992, chain preview
  379, input controller 998, network ghost 236, network input 993, intents
  479, codec 508, executor 190, room client 999, help sections 526.
- `SUITES="res://tests/unit/test_code_hygiene.gd"`: 3 of 4 pass; our files pass
  typing/no-debug/line-budget, but the suite still reports one unrelated
  out-of-ownership failure: `scripts/application/services/world/skirmish_world_navigation.gd:
  1030 lines (budget 1000)` (concurrent world agent file). No owned file is
  listed.

## Risks / notes

- Server/domain contract (`BuildGrid.is_free_placement`,
  `WallLinePlanner.plan_free_segments/normalize_free_yaw`,
  `SkirmishWorld._normalize_building_yaw` free full-angle, placement service,
  wall-line executor target) was landed concurrently during this task and the
  probe ran against it; helper wrappers still fall back if the contract is
  absent so older checkouts parse.
- `match2_hud_sync.gd` HUD hint was updated in follow-ups to wall/bridge line
  wording (bridges chain end-to-end like walls, segments count).
- Network ghost validity remains advisory (bounds/water/worker distance);
  rotated overlap, obstacle sealing, cost and final yaw are authoritative on
  the server. Bridge rotation depends on server free-yaw preservation.
- Not run: X11/visual screenshot inspection, export presets, full test suite,
  live multiplayer lobby smoke test (parent/visual agent scope).

## Follow-up: HUD wall hint text

- Follow-up ownership extended to `scripts/presentation/skirmish/match2_hud_sync.gd`
  for text only (no behavior change):
  - line 158: wall placement instruction now reads "left-click to place or drag
    a free wall line; mouse wheel rotates single placement; right-click / Esc
    cancels".
  - line 170: chain hint now reads "drag a wall line: %d segments (%d valid ·
    %d wood) · LMB place · RMB/Esc cancels" (no tile wording).
- Verified with `--check-only` on `match2_hud_sync.gd` (rc=0) and grep confirming
  no remaining `tile`/`drag a line` wording in that file.

## Follow-up: bridges drag-chain end-to-end like walls

- Local `SkirmishBuildPlacer`: `is_wall_placement()` now follows
  `WallChainGhostPreview.is_chainable` (wraps `WallLinePlanner.is_chainable`,
  true walls/gates + bridge), so the existing press/drag/release input flow
  activates for bridges automatically. `preview_wall_chain` uses
  `WallChainGhostPreview.chain_spacing` (2.2 m for wooden bridge, 1.1 m walls,
  no 1.1 clamp for bridges) and chain ghosts render the rotated bridge model
  with 2.2x1.1 plate/outline bars end-to-end. `confirm_wall_chain` sends the
  bridge building id + free positions + yaws to `request_build_wall_line`.
  Single-click bridge still places one rotated bridge via `request_build` with
  wheel yaw. `rotate_preview` is ignored while `_wall_drag_active` so wheel
  input cannot disturb an active chain drag (event is still consumed).
- `WallChainGhostPreview`: added `is_chainable` and `chain_spacing` helpers
  (prefer `WallLinePlanner.is_chainable`/`get_segment_spacing`, with
  definition-field fallback); `plan_free_segments` prefers the contract planner
  when updated (`is_chainable` present) and its fallback honors arbitrary
  spacing (2.2 m) rather than assuming 1.1 m.
- Network: `NetworkBuildGhost.is_wall_line_definition` uses `is_chainable`
  (bridge true); `plan_wall_segments` uses `chain_spacing` (2.2 m bridge);
  markers are sized to the definition footprint (2.2x1.1 bridge) and rotated
  by yaw; `NetworkMatchInput.confirm_placement` appends free bridge segments,
  first click uses wheel-rotated `_placement_yaw`, later clicks plan 2.2 m
  segments, and `finish_wall_line` sends `build_wall_line` with bridge id +
  positions + yaws. Feedback now says "wall/bridge line" and
  "Wall/bridge line order sent".
- Help/HUD: `help_content_sections.gd` Wooden bridges and Building placement
  rows mention drag-chaining bridges end-to-end like walls;
  `match2_hud_sync.gd` instruction/hint now say wall/bridge line, bridges chain
  end-to-end like walls, and segments count.
- Validation for this follow-up:
  - `--check-only` on owned scripts: PASS (build placer, chain preview, input
    controller, network ghost, network input, intents, codec, executor, room
    client, help sections, match2_hud_sync).
  - `SUITES="res://tests/unit/test_command_layer_codec.gd,res://tests/unit/test_security_fuzz.gd,res://tests/unit/test_network_protocol.gd"`:
    PASS (15 tests, 0 failed).
  - Temporary probe `/tmp/probe_bridge_chain.gd`: **BRIDGE CHAIN PROBE PASS** —
    chainable/spacing classification (bridge 2.2, wall 1.1), diagonal bridge
    line count/spacing <= 2.2/yaw alignment, local bridge chain ghosts (rotated,
    2.2x1.1 plate, 4 edge bars), local `confirm_wall_chain` sends
    `request_build_wall_line` with bridge id + positions + yaws, single rotated
    bridge click sends `request_build` with wheel yaw, network input chain
    first-click rotated yaw + 2.2 m segments + rotated 2.2x1.1 markers +
    intent/codec round-trip, controller press/drag bridge chain and wheel
    ignored during active drag.
  - `tools/run_content_validation.gd`: PASS (0 errors, 0 warnings).
  - `git diff --check` on owned files: clean; owned scripts remain <1000 lines
    (build placer 994, chain preview 428, input controller 998, HUD sync 252,
    network ghost 242, network input 993, intents 479, codec 508, executor 190,
    room client 999, help sections 526).
  - `test_code_hygiene.gd`: owned scripts pass typing, no-debug and line budget;
    suite still reports 3 `print()` calls in non-owned concurrent
    `scripts/application/services/world/skirmish_wall_passage_rules.gd`
    (lines 55/59/63).
- Risks: bridge chain placement depends on the concurrent server contract
  (`WallLinePlanner.is_chainable`, bridge 2.2 spacing, `SkirmishWorld`
  request_build_wall_line accepting bridge); wrappers fall back safely if the
  contract is absent, and the probe ran against the landed contract. Network
  bridge line still uses the two-step network line flow (left-click appends
  segments, right-click/Enter sends); single click on a bridge appends one
  rotated segment which is sent as a one-segment bridge line rather than a
  separate `build` action.
