# Multi-Building HUD Selection & Merged Command Menu — Report

Scope: HUD selection presentation + merged multi-building command menu parity for
local skirmish and network matches. No game rules, input/selection mechanics,
dispatch callbacks, building models, maps, settings or AI were modified.

## Contract implemented

- `MatchSelectionPresenter.refresh_selection_card` routes a selection where all
  selected entities are owned buildings (`selected.size() > 1` and
  `own_buildings.size() == selected.size()`) to the multi-building card.
  Enemy/resource/mixed selections (e.g. own building + enemy/resource/unit) keep
  the previous single-entity inspect path.
- Multi-building selection context (`kind: "buildings"`, alias `building_multi`
  menu context):
  - `building_ids: Array[int]` (sorted), `building_types: Array[StringName]`
    (parallel to sorted ids), `primary_entity_id`, `primary_building_id`,
    `context_key = "buildings:<sorted ids>:<sorted unique types>"` (stable across
    selection order / affordability refreshes).
  - `kicker: "Your Buildings"`, grouped title e.g.
    `"Barracks ×2 · Archery Range · Farm · Town Center"`, grouped `chips`
    (`building_id/icon_key/label/count`), summed HP (`hp_current/hp_max/health_text`),
    status lines with type counts + categories (`Military ×4, Economy ×1`) +
    features, tooltip listing each building with HP/construction state.
- Network parity: `NetworkHudPresenter._refresh_selection_card` detects all-own-
  building selections and calls the same shared builder with mirror wrappers
  (`hud_multi_selection_presenter.gd`), producing identical context/chips/title/
  status. `NetworkHudWorld` queries (`get_entity_by_id`, `get_upgrade_options`,
  `get_technologies_for_building`, `get_production_queue_entries`,
  `get_production_progress`, definitions) drive the merged menu the same way as
  the local world.

## Merged command menu (`building_multi`)

Tabs are hidden when empty and computed from all selected constructed buildings:

- **Train**: union of own-nation trainable unit ids across all selected
  constructed buildings in deterministic order (sorted entity id, definition
  trains order), deduped to one tile per unit. Tile availability checks
  unlock/affordability/population globally and queue space per eligible building
  via `summarize_train_queues`: if any eligible building has room, the tile stays
  trainable even when another matching building's queue is full. Badges/progress
  aggregate across matching buildings. Tile meta carries `unit_id` and
  `building_entity_ids`; press emits existing `train_button_pressed(unit_id)`
  once (MULTI-CORE dispatch applies it to all matching buildings). Detail/hint:
  `Selected buildings: N · Trains on all matching buildings`.
- **Research**: union of technologies hosted by selected constructed buildings,
  deduped to one tile per tech (`host_building_id` shown in tooltip). Press
  emits `research_requested(tech_id)` exactly once; detail hint says
  `One research order — starts at the hosting building`. Active research and
  cancel preview are shared globally as before.
- **Upgrade**: union of world `get_upgrade_options` for each selected constructed
  building, normalized and deduped by target/option key. Each tile carries the
  concrete owner `meta.building_entity_id`, `owner_building_name`,
  `target_id`/`option_id`; duplicate targets collapse to one tile preferring an
  available owner, then the first sorted entity id (never broadcast). Tooltip
  states `Applies to: <building>` / `On <building>: ...`; mixed buildings without
  upgrades simply contribute none. `hud_menu_handlers.gd` routes upgrade tile
  presses using `meta.building_entity_id` (falling back to legacy
  `_upgrade_entity_id` for single-building tiles), emitting
  `upgrade_option_requested(owner_entity_id, target_id)` for ONLY that building.
  Per-owner active/cancel states are preserved (`cancel_upgrade:<entity_id>`).
- **Age**: shown when a selected constructed building is the age host (Town
  Center); one tile emits `age_advance_requested` once.
- **Hero**: shown when a selected constructed Town Center exists and world
  supports recall; tile meta points at the Town Center.
- **Garrison**: shown only when exactly one selected constructed building is a
  garrison host (multiple hosts hide the tab instead of merging ambiguous alarm
  targets); tile meta `host_entity_id` targets that host.
- **Controls**: preserved when controls helper is visible.

World probe/signature for `building_multi` includes sorted context ids/types,
per-building constructed/upgrading/queue/upgrade-options/techs, merged unit
unlock/cost, age/hero/garrison state and cancel previews, so the menu refreshes
on selection or live state changes without collapsing to the first building.

## Files

New:
- `scripts/presentation/skirmish/hud_multi_building_rules.gd` — pure merge/
  selection formatting/queue summary/owner-dedupe rules.
- `scripts/presentation/skirmish/hud_multi_selection_presenter.gd` — shared
  local/network selection descriptor + card builder.
- `scripts/presentation/skirmish/hud_multi_building_view.gd` — merged train/
  research/upgrade/card view builders.
- `tests/unit/test_multi_building_hud.gd` — 7 unit tests.
- `docs/performance/multi_building_hud_report.md` — this report.

Modified (minimal):
- `scripts/presentation/skirmish/match_selection_presenter.gd`
- `scripts/presentation/match/network_hud_presenter.gd`
- `scripts/presentation/skirmish/hud_menu_state.gd`
- `scripts/presentation/skirmish/hud_menu_views.gd`
- `scripts/presentation/skirmish/hud_menu_building_view.gd` (restored to pre-task
  content after extraction; no multi logic kept there)
- `scripts/presentation/skirmish/hud_menu_handlers.gd`

Not modified: `skirmish_hud.gd`, `hud3_state_updates.gd`, `hud3_commands.gd`,
`hud_upgrade_state.gd`, `network_hud_world_rules.gd`, `skirmish_hud_format.gd`,
input/selection mechanics, `match2_ui_intents.gd`, `network_match_hud_glue.gd`,
building entities/rings, maps/settings/models/colors/AI/hero visibility.

## Validation

- `--check-only` on all 10 new/changed scripts + test: PASS.
- Targeted unit suite:
  `SUITES="res://tests/unit/test_multi_building_hud.gd" ... run_suites.gd` →
  7 tests, 0 failed (selection chips/title/key, train union + queue room,
  research dedupe, upgrade owner dedupe/preference, merged tabs for
  Barracks+Archery+Farm+Town Center, research once/upgrade specific owner,
  local/network card parity).
- Pure headless probe `/tmp/opencode/multi_hud/probe_multi_building_hud.gd`:
  PASS (28 checks; merged train/research/upgrade contexts, tile owner entities,
  queue-room rule, mixed tabs visible).
- Real `SkirmishHud` scene headless probe
  `/tmp/opencode/multi_hud/probe_real_hud.gd`: PASS (22 checks; header
  kicker/name, tabs train/research/age/upgrade/hero/garrison/controls, merged
  train tiles, train emits once, research emits once, upgrade tiles deduped and
  target owners 10/20).
- X11 screenshot probe (Xvfb :99, 1280×800):
  `/tmp/opencode/multi_hud/multi_hud_train.png` (train tab + header
  "Your Buildings / Barracks ×2 · Archery Range · Farm · Town Center", grouped
  status, 7 merged unit tiles, research/age/upgrade/hero/garrison/controls) and
  `/tmp/opencode/multi_hud/multi_hud_upgrade.png` (upgrade tab 2 owner-specific
  tiles). Inspected: selection identity and merged tabs/tiles are clearly
  readable; no visual defects observed in the HUD band.
- Content validator: PASSED (218 `.tres`, 0 errors, 0 warnings).
- Hygiene: `SUITES="res://tests/unit/test_code_hygiene.gd"` → 4/4 PASS.
  Line counts: network_hud_presenter 978, match_selection_presenter 946,
  hud_menu_state 743, hud_menu_views 738, hud_menu_building_view 776,
  hud_menu_handlers 184, rules 468, selection presenter 165, multi view 483.
- `git diff --check` on touched/new files: clean.

## Risks / notes

- Multi-building train/research/upgrade tile presses rely on MULTI-CORE's
  dispatch in `match2_ui_intents.gd` / `network_match_hud_glue.gd` applying the
  emitted single intent to all matching selected buildings; this task only emits
  the agreed single signals (`train_button_pressed` once, `research_requested`
  once, `upgrade_option_requested` for the tile's owner entity).
- Multi-building selection hides the single-building production queue strip
  (existing local/network train-panel sync only tracks one primary building);
  merged tile badges/progress/status show per-building queue state instead.
- Garrison tab intentionally hidden when more than one selected building is a
  garrison host to avoid ambiguous alarm targets.
- Shared WIP compile failure observed outside ownership:
  `scripts/presentation/skirmish/skirmish_match.gd` references unresolved
  `LoadingScreen` (pre-existing from another agent's WIP); my scripts and
  SkirmishHud scene load/check cleanly.
