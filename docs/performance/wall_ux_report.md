# WALL-UX Report — wall width, auto-align snap, wide gate upgrades, wooden gate removal

Date: 2026-12-29 · Subagent: WALL-UX (no commit/push)

## Scope delivered

1. **Local placement snap UX** (`SkirmishBuildPlacer` + `WallChainGhostPreview`)
   - Single-placement walls/gates auto-align flush to nearby existing walls/gates using the shared
     `WallLinePlanner.find_wall_snap(definition, position, yaw, descriptors)` helper and the
     `WallLinePlanner.make_wall_snap_descriptor` schema `{position, yaw, footprint}`.
   - Live world descriptors come from `SkirmishWorld.get_wall_snap_descriptors()` (fallback:
     alive building entities via `get_alive_entities_by_owner`), sorted deterministically.
   - Ghost position + rotation update to the snapped pose; the world's authoritative
     `can_place_building` `position`/`yaw` response is applied when valid; `confirm()` sends the
     snapped position/yaw to `request_build`. Validation failures still show the snapped ghost with
     the rejection reason.
   - Free placement/rotation is preserved when no wall is nearby; wheel rotation (15°, Shift 5°)
     still works via `rotate_preview` / `set_preview_yaw` (the user yaw resumes once away from a wall).
   - Wall-line drag preview snaps both endpoints to nearby existing walls/gates via
     `WallChainGhostPreview.plan_chain_with_snap` and plans segments with the planner's chain spacing
     (stone+ walls/gates 2.2 m, wooden wall 1.1 m). Chain ghosts, footprints, edge bars and confirm
     positions/yaws reflect the snapped/sized definition; `snapped_start`/`snapped_end`/`snapped` are
     returned for HUD feedback.
   - Ghost footprint plates read `definition.footprint` (stone+ 2.2×2.2, gates 4.4×2.2, wooden wall
     1.1×1.1); preview models come from the updated fortification factory fit (2.2 m walls, 4.4 m
     gates; mesh-AABB verified headless).
   - Bridges and ditches never snap; ordinary buildings still use `BuildGrid.snap_for_definition`
     and yaw 0 unchanged.

2. **Network placement parity** (`NetworkBuildGhost`, `NetworkMatchInput`, `NetworkMatchIntents`)
   - Mirror descriptors are built from mirrored building entries (`WallChainGhostPreview.collect_wall_descriptors_from_mirror`,
     bridge/ditch/non-building filtered, deterministic sort) with the same descriptor schema.
   - `NetworkMatchIntents.wall_snap_advisory` and `NetworkBuildGhost.update` compute the same
     advisory snap; effective position/yaw drive the ghost node, `_placement_position` and a new
     `_placement_effective_yaw`; `get_placement_yaw()` returns the effective (snapped) yaw,
     `is_placement_snapped()` exposes state; confirm sends the snapped position/yaw through the
     existing `build`/`build_wall_line` codec (no schema change).
   - Wall-line append snaps the tail target to nearby mirrored walls/gates, plans 2.2 m (stone+) /
     1.1 m (wooden) chains and sizes markers/plates from `definition.footprint`; no codec change.
   - Hints/feedback wording updated to "wall/gate/bridge/ditch line" with nearby-wall auto-align and
     stone+ 2.2 m width notes.

3. **Wide two-wall gate upgrade HUD/help/network parity**
   - Local HUD keeps using the authoritative `SkirmishWorld.get_upgrade_options` /
     `get_wall_gate_upgrade_preview` / `can_upgrade_wall_to_gate` results:
     endpoints (`wall_endpoint`) and invalid pairs (`wall_pair_not_owned`,
     `wall_pair_not_same_tier`, `wall_pair_incomplete`, `wall_pair_busy`,
     `wall_pair_not_collinear`, `wall_neighbor_missing`) show the gate tile dimmed/disabled with the
     concrete reason text; interior wall pairs show an enabled gate tile.
   - `hud_upgrade_state` preserves optional pack-upgrade metadata and resolves all gate-pair reason
     codes; `hud_menu_building_view._build_upgrade_tile` derives the 2-wall gate tooltip
     ("Consumes this interior wall and its adjacent wall into one gate (4.4 m wide, 2 wall segments)")
     and tile hint ("Uses this wall + adjacent wall (2 segments)"), while watchtower options remain
     available at endpoints.
   - Network HUD mirror parity (`NetworkHudWorldRules` + helper logic in
     `WallChainGhostPreview`): `can_upgrade_building_to`, `get_upgrade_options`,
     `get_wall_gate_upgrade_preview` and `can_upgrade_wall_to_gate` evaluate mirrored wall adjacency
     with `WallLinePlanner.find_collinear_wall_neighbor` / `find_wall_gate_pair` (collinear flush
     same-tier own completed neighbor + remaining wall on both outer ends). Endpoint/incomplete
     tiles are disabled with reason; server remains authoritative for terrain/clearance/busy state.
   - `upgrade_building` intent and wire target_id behavior unchanged; server validates the pair on
     request and emits clear endpoint feedback (verified headless).
   - Help "Walls & gates" / "Building placement" rows updated: wooden walls 1.1 m and no gate;
     stone+ walls 2.2 m (Watchtower width); gates 4.4 m (two wall widths) formed from an interior
     wall + adjacent wall, endpoints cannot become gates; nearby walls auto-align.

4. **Wooden gate removal from owned UI references**
   - Removed `building.wooden_gate` from `hud_icon_catalog.gd`, `hud_icon_buildings.gd` vector
     branches, `skirmish_hud_format.BUILDING_DISPLAY_NAMES`, and both `content_gallery.gd` building
     lists/row (gallery count comment adjusted 131→130). Thumbnail caches had no wooden_gate special
     cases (checked; no edit needed). Owned files contain zero `wooden_gate` / "Wooden Gate" strings.

## Files changed (all in owned paths plus explicit follow-up HUD/network HUD files)

- `scripts/presentation/skirmish/skirmish_build_placer.gd` (998 lines)
- `scripts/presentation/skirmish/wall_chain_ghost_preview.gd` (911 lines)
- `scripts/presentation/skirmish/match2_hud_sync.gd`
- `scripts/presentation/match/network_build_ghost.gd`
- `scripts/presentation/match/network_match_input.gd` (999 lines)
- `scripts/presentation/match/network_match_intents.gd`
- `scripts/presentation/ui/help_content_sections.gd`
- `scripts/presentation/skirmish/hud_icon_catalog.gd`
- `scripts/presentation/skirmish/hud_icon_buildings.gd`
- `scripts/presentation/skirmish/skirmish_hud_format.gd`
- `scripts/presentation/content/content_gallery.gd`
- Follow-up gate-upgrade HUD / network HUD parity (explicitly requested in follow-up):
  `scripts/presentation/skirmish/hud_upgrade_state.gd`,
  `scripts/presentation/skirmish/hud_menu_building_view.gd`,
  `scripts/presentation/match/network_hud_world_rules.gd` (trimmed to 997 lines by moving pure
  helpers to `wall_chain_ghost_preview.gd`).
- `docs/performance/wall_ux_report.md` (this file)

## Validation (exact commands and results)

- `--check-only` on all 14 changed GDScript files (headless Godot 4.8): **PASS** (no parse/load output).
- Temp probe `/tmp/opencode/wall_ux/probe_core.gd` (headless, stub world + real `SkirmishWorld` on
  `test_valley.tscn` + real `NetworkMatchMirror`/`NetworkHudWorld`/`SkirmishHud` helpers):
  **`CORE_PROBE pass=200 fail=0`**. Covers:
  - definitions/widths (stone/reinforced/great 2.2, wooden 1.1, gates 4.4×2.2, watchtower parity,
    wooden wall no upgrades, wooden_gate removed), chain spacing (2.2 stone/bridge/ditch, 1.1 wooden);
  - pure `find_wall_snap` end/T/far/mixed-width behavior, bridge/ditch no-snap, gate snap;
  - local `SkirmishBuildPlacer`: snapped ghost position/rotation/plate, T-side snap, free far
    placement + wheel rotation, confirm sends snapped position/yaw, snapped chain start, 2.2 stone
    chain spacing/count/ghost yaw/plate/4 edge bars, confirm sends snapped chain pos/yaws, wooden
    1.1 chain spacing/plate, house grid snap unchanged, bridge/ditch free spacing unchanged;
  - network ghost: mirrored descriptor filtering, snapped ghost pos/rotation/effective yaw/plate,
    far free rotation, build intent codec carries snapped pos/yaw, wall line 2.2 spacing/markers/
    tail snap/5-point intent codec, wooden 1.1 markers, preview model mesh-AABB widths (stone 2.2,
    wooden 1.1, gates 4.4);
  - real world: `can_place_building` returns snapped position/yaw near a wall line, world descriptor
    collection, 4-wall line upgrade options (endpoints `wall_endpoint` unavailable + reason text,
    interior pairs available, watchtower remains available), pair preview neighbor/center, endpoint
    request rejected with endpoint feedback, real HUD upgrade tile state/tooltip/hint (interior
    enabled + "adjacent wall"/"4.4"/"2 segments", endpoint dimmed + endpoint reason, watchtower
    enabled);
  - mirrored HUD world: same endpoint/interior verdicts, neighbor/center parity, HUD tile
    enable/disable + tooltip parity, incomplete-neighbor rejection;
  - UI references/help/hints/gallery/icon/cache checks, no `wooden_gate`/`Wooden Gate` remains in
    owned files, gallery count 130.
- Content validation: `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd`
  → **PASS** (218 resources, 0 errors, 0 warnings, 17 info).
- Code hygiene: `SUITES="res://tests/unit/test_code_hygiene.gd" ... --script res://tests/run_suites.gd`
  → **4/4 PASS** (includes ≤1000-line budget and typed public APIs).
- Targeted codec/security/network suites:
  `SUITES="res://tests/unit/test_command_layer_codec.gd,res://tests/unit/test_security_fuzz.gd,res://tests/unit/test_network_protocol.gd"`
  → **15 tests, 0 failed**.
- Extra wall/gate core suite (CORE-updated): `test_free_wall_bridge_rules.gd` → **11 tests, 0 failed**.
- `git diff --check` on all changed owned files → **clean** (exit 0).
- Not run: full suite, export, hardware-rendered screenshot/perf profiling (per task instructions;
  visual width verified by mesh AABB/headless probe only).

## Risks / limitations

- Network HUD gate-pair preview mirrors adjacency/ownership/tier/completion/upgrading, but not
  server-side terrain/clearance (`validate_gate_pair_footprint`) or the internal `_wall_gate_pairs`
  neighbor reservation map (no snapshot schema change requested). A pair that fails only those
  checks may show enabled in the network HUD and be rejected by the server with feedback.
- `WallChainGhostPreview` now also hosts pure mirror wall-gate validation/preview helpers (to keep
  `network_hud_world_rules.gd` <=1000 lines); they are presentation-only and duck-type the mirror
  and HUD world.
- Geometry snapping/chain spacing uses exact `WallLinePlanner.plan_free_segments` behavior; drag
  distances that land within floating-point epsilon of an exact spacing multiple can produce one
  extra evenly-spaced (≤ spacing) segment, matching server planning.
- Local/network preview snap is advisory; the server still re-snaps/validates every placement and
  wall-line segment. No new codec fields were added.
