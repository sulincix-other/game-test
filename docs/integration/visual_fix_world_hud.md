# Visual Fix — World / HUD (VISUAL-FIX-WORLD-HUD)

Scope: world/HUD visual feedback from `/tmp/opencode/visual_audit_wave/REPORT.md`
(P0 #4 relic pickups, P0 #2/#11 Farm/Mill aura + live inspect values, P1 #6 HUD
large-text scaling, P1 #8 transport card hints, P1 #9 garrison G badge/status,
P0 #5 wall/gate visuals + chain ghost, P1 #7 tier differentiation, P2 #16
colorblind enemy contrast, P1 #13 HUD result prompt). Presentation-only; no
gameplay/balance/network-authority changes.

## Changes and files

- **Relic pickup presentation (P0 #4)**
  - `scripts/presentation/skirmish/relic_pickup_visual_layer.gd` (new, 507):
    `RelicPickupVisualLayer` reads `world.get_relic_pickups()` (no gameplay
    mutation, no colliders). Low-poly beacon per pickup: relic-coloured ground
    ring + rune disc, octahedron gem (bob/spin), vertical light beam, expanding
    2.5 m proximity fill ring (`HeroRpgRules.PICKUP_RADIUS`) and bright ready
    ring inside pickup range. Fog: neutral pickups show only when explored or
    visible (`is_position_explored_to` / `is_position_visible_to`); fog off
    shows all. Hidden/empty when world lacks the API.
  - `scripts/presentation/skirmish/skirmish_match.gd`: attaches layer, syncs
    on HUD refresh and `hero_relic_picked_up` / `hero_relic_dropped` signals,
    clears on match end. Getters: `get_relic_visual_layer()`.
  - `scripts/presentation/skirmish/minimap_relic_blips.gd` (new, 74) +
    `skirmish_minimap.gd` + `minimap_blip_renderer.gd`: gold pulsing diamond
    with sparkle/outline for active pickups (`kind = &"relic"`,
    `cue_shape = "star"`), fog-filtered like neutral resources. Legacy
    `get_blip_counts()` keys are unchanged (relic blips live in
    `get_last_blips()` only).
- **Farm/Mill 8 m Field aura (P0 #2/#11)**
  - `scripts/presentation/skirmish/income_aura_visual_layer.gd` (new, 572):
    selection-only rings for own living completed Farm/Mill using data-authored
    `income_field_aura_radius` (8 m) + `income_condition_kind == field_aura`.
    Farm = single gold ring; Mill = amber double ring so overlapping auras stay
    distinguishable. Own living completed Fields inside the inclusive radius
    get a gold ring + floating gold check + light shaft; shared Fields draw
    once and record all anchors. Hidden on deselect/incomplete/dead/enemy.
  - `skirmish_match.gd`: attaches layer, syncs on selection/HUD refresh,
    clears on match end. Getter: `get_income_aura_layer()`.
- **Live passive income + effective HP inspect fields (P0 #2)**
  - `scripts/presentation/skirmish/skirmish_inspect_live_fields.gd` (new, 215)
    + `skirmish_hud.gd`: building inspect targets now carry:
    - `passive_income`: `{active, effective_rate, summary, condition_rate,
      base_rate, resource_kind, multiplier, player_multiplier, field_count,
      counted_fields, max_fields, aura_radius, condition_kind, reason, message,
      condition_text, preview}` from `get_passive_income_breakdown(local)`
      rows (`PassiveIncomeRules.find_breakdown_row`); preview fallback when no
      owned entity exists.
    - `health_base_max`, `health_effective_max`, `health_note`
      (`"Base 420 · nation -10% → 378"`) only when effective max differs from
      definition base.
    - Hero selection still resolves `kind = &"hero"` (UI owns Relic row).
- **HUD large-text live scaling (P1 #6)**
  - `skirmish_hud.gd`: `WarsOfZurnaTheme.bind_text_size_refresh(_root)` plus
    `apply_scaled_font` for code-built labels (result cue, under-attack toast,
    onboarding hint pill).
  - `skirmish_command_menu.gd` / `skirmish_command_menu_tiles.gd`:
    `bind_text_size_refresh(self)` and `apply_scaled_font` in `_make_label`;
    grid tiles render `key_text` as a top-left brass `KeyCap`/`KeyLabel` badge.
  - Live scale follows `text_size` (theme `changed` proxy) at 1600×900 and
    1280×720 without breaking shared HUD parity.
- **Transport card (P1 #8)**
  - `skirmish_hud_format.gd`: `format_ship_transport_instruction(passengers)`
    → `"Right-click a valid shore to land next passenger."` (cargo > 0) /
    `"Right-click ship to embark land units."` (empty).
  - `skirmish_match.gd` `_ship_cargo_status_text`: own ships append that line
    to the selection status/card rows; non-own ships unchanged.
- **Garrison G badge + card status (P1 #9)**
  - `skirmish_hud.gd` `_fill_garrison_tab`: tile `"key_text": hotkey` (G),
    rendered as keycap on the grid tile.
  - Building selection header appends a compact garrison line
    (`"Operational · Garrison 2 / 10 · Alarm active"`, drops the calm
    countdown); full status stays in command panel status/detail and tooltip.
- **Wall/gate visuals + build ghost (P0 #5)**
  - `building_entity.gd`: `is_wall_building()` / `is_gate_building()` /
    `get_tier_level()`; wall/gate tiles never get the generic `TeamBanner`;
    gates get a tall twin-post arch + gold caps + single team pennant + gold
    threshold diamond (`GateMarker`).
  - `team_color_applier.gd`: `apply_to_model(..., tier_level = 1)` removes
    `TeamBanner` when `add_banner` is false; `remove_banner`,
    `apply_gate_marker`, `remove_gate_marker`, `get_gate_marker`.
  - `wall_chain_ghost_preview.gd` (new, 325) + `skirmish_build_placer.gd`:
    per-tile chain ghost = soft body tint alpha 0.34 + crisp 4-bar
    `TileEdgeOutline` (alpha 0.92, palette validity colour in cue modes) +
    existing hatch/check-cross glyphs. Wall placement hint shows dragged tile
    count, valid count and wood cost (`8 tiles (6 valid · 12 wood)`).
- **Tier II/III differentiation (P1 #7)**
  - `team_color_applier.gd`: banner keeps the tested pole heights and gains
    tier rank marking: width scale `1.0 / 1.14 / 1.28` and 0 / 1 / 2 bold gold
    rank bands (`TierBand_0/1`, 0.15 m tall) on tier I/II/III; helpers
    `get_banner_tier_mark_count`, `get_banner_tier_level`.
- **Colorblind enemy contrast (P2 #16)**
  - `skirmish_selection_indicator.gd`: cue-mode enemy rings get a dark outer
    contrast torus (`SelectionEnemyOutline`, `has_enemy_contrast_outline`).
  - `team_color_applier.gd`: cue-mode enemy base markers get a dark outer ring
    (`EnemyMarkerOutline`, `get_enemy_marker_outline`); normal mode unchanged.
  - `minimap_blip_renderer.gd`: cue-mode enemy unit blip = dark halo disc +
    larger dark outline triangle (4.8 vs legacy 3.9) + highlight triangle.
- **Result prompt + hero skill wording (cross-owner with VISUAL-FIX-UI)**
  - `skirmish_hud.gd`: HUD `ResultPromptLabel` hides while
    `ControllerHintBar.is_gamepad_last_input()` (checked on apply and per
    frame); hero skill summary `"N/4 usable now"`.
  - `skirmish_hud_format.gd`: progression lines use `next_unlock.headline`
    (`"Next class unlock: ..."`) and add `"Active skill bar: ... (usable from
    level 1)"`; context supplies short `hero_next_unlock_text`
    (`"Healing Aura (level 3)"`), `hero_next_unlock_headline`,
    `hero_next_unlock_category = "class_ability"`, `hero_active_skill_names`.

## Tests

- New suites: `tests/integration/test_visual_fix_world.gd` (3 methods) and
  `tests/integration/test_visual_fix_hud.gd` (5 methods) cover relic layer +
  fog + minimap blips, Farm/Mill aura counts/overlap/styles, inspect contract
  (Market Trader active/inactive, health note, hero kind), HUD/command-menu
  live text scaling, transport card + garrison key/header, match layer hookup,
  hero class vs active skill wording + result prompt, wall/gate/tier banners,
  cue outlines and chain ghost edges.
- Updated `tests/integration/test_hero_rpg_hud.gd` two assertions to the new
  "Next class unlock" wording.
- Targeted existing suites run once each (all PASS): team_colors,
  unit_variation, accessibility_world_cues, fog_of_war_presentation (75/76;
  unrelated pre-existing failure below), skirmish_minimap, wall_line_match,
  wall_gate, garrison_alarm_ui, transport_ship_ui, shared_hud_parity,
  integrated_command_menu, hud_inspect_menu, skirmish_hud_contextual,
  accessibility_text_layout, building_tiers_world, hero_team_visuals,
  building_aura_visual, match_flow_hud, hero_recall_hud, hero_rpg_hud,
  hero_skills_hud, hud_hero_skills.
- Known unrelated failure (not owned here, failing at HEAD files untouched):
  `test_fog_of_war_presentation.gd::
  test_input_unexplored_ground_right_click_moves_even_with_hidden_entities_under_cursor`
  — `FogStubWorld.request_move` accepts 3 args while
  `SkirmishOrderRequests.request_move` calls 5; reran only that method and it
  fails identically.

## Screenshots

`/tmp/opencode/visual_fix_world_hud/` (capture script `capture.gd`, logs
`capture.log`): `relic_world_1600`, `farm_aura_1600`, `mill_aura_1600`,
`walls_gate_1600`, `walls_ghost_1600`, `tiers_1600`, `transport_card_1600`,
`garrison_tile_1600`, `large_text_hud_1600`, `large_text_hud_1280`,
`a11y_enemy_contrast_1600`, `market_inspect_live_1600`, `walls_gate_1280`.

## Limits / remaining cross-owner items

- Network match has no relic pickup snapshot yet; `network_hud_world.gd`
  progression mirror stays owned by lead follow-up (not edited).
- Relic beacons/minimap blips are local-match presentation only; network match
  HUD scene/script parity is unchanged.
- Tier II/III world read is banner width + gold rank bands at RTS zoom; no
  model mesh changes were made (models remain shared by tier family).
- Transport hover-specific cursor hint (land units hovering own ship) was not
  added to avoid new cursor assets; selection card instruction covers it.
- `skirmish_hud.gd` / `skirmish_match.gd` / `skirmish_world.gd` remain
  grandfathered large files; new logic was extracted into new helper scripts.
- No new gamepad focus/keyboard prompt changes inside `match_result_panel.gd`
  (UI-owned); HUD only hides its duplicate keyboard-only prompt.
