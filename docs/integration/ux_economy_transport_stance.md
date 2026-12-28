# UX polish — transport hover/boarding, morale & stance UI, depleted-worker UX, live palette refresh

Scope: shared presentation / input / economy polish owned by UI-ECONOMY (no world/AI/network/data edits).

## 1. Transport & naval hover / boarding UX

- **Contextual cursors + hints** (`SkirmishCursorRules`, `SkirmishCursorController`, `assets/ui/cursors/embark.svg`, `land.svg`):
  - New semantic cursors `embark` and `land` (12 cursors total; 48×48 SVG assets + hotspots).
  - Selected own land units hovering an own ship with free slots → `embark` cursor + hint **“Right-click ship to embark”**.
  - Same context with 0 free slots → `invalid` cursor + hint **“Ship is full — no free transport slots”**.
  - Ship-only selection carrying passengers hovering valid shore / own Dock / ford → `land` cursor + hint **“Right-click shore, Dock or ford to land”**.
  - Enemy units still resolve to `attack`; mixed land+ship selections keep normal move semantics; resource hover with ship-only selections never shows gather/land cursors.
  - Hint is fed into the HUD build-hint (`SkirmishMatch._update_build_hint`) **and** mirrored into the visible UI by `SkirmishHud.set_context_hint` / `get_context_hint_text`: multi-unit grid detail panel shows it in the hint line; single-unit card view prepends a gold `context_hint` row (list detail panel is hidden in list mode). Cleared when the context ends or build mode starts.
- **Multi-select boarding aggregation** (`SkirmishTransportInput.try_command_result`, `SkirmishOrderRequests.try_command_transport`):
  - Boards eligible units in selection order until capacity is full; stops re-querying the world for the capacity-full tail.
  - Reports one aggregated toast: `Embarked 3 / 5; 2 left (capacity full).`, `Embarked 3 / 3 on Troop Transport (Cargo 3 / 5).`, `Embarked 2 / 3; 1 left (siege weapons cannot board).`, `Ship is full (5 / 5); no unit embarked.`, `Siege weapons cannot board transports.`, `Heroes cannot board transports.`, `Move selected units within 3.2 m of the <ship> to embark.`, `No selected unit can board that ship.`
  - Reasons classified read-only (`capacity_full`, `siege`, `hero`, `too_far`, `ineligible`, `rejected`) using `TransportRules`/`AmphibiousRules`; every mutation still goes through authoritative `request_embark_unit` / `request_ship_landing` (`validate_ship_landing` pre-check).
  - Landing reports `Landed 1 passenger from <ship> (Cargo X / Y).`; invalid landing/unit/missing ground returns `consumed=false` so normal move orders proceed.
  - `try_command(...) -> bool` kept as compatibility wrapper.
- **Copy**: Help Codex controls note/transport/depletion/HUD rows and Inspect transport landing row updated to document hover cursors/hints and aggregated boarding.

## 2. Morale & stance UX

- **Morale (live, uses existing resolver APIs)**:
  - Selection card shows `Morale 70 / 100 — Steady`, `Morale 35 / 100 — Shaken (−10% damage, −5% speed)`, or `Routed — recovering (Morale 14 / 100)  ·  cannot attack` whenever `world.is_combat_morale_enabled()` and the unit is tracked by `world.get_combat_resolver()`.
  - Multi-selection card appends a summary line (`1 routed — recovering  ·  1 shaken`).
  - `SkirmishMatch` connects `world.unit_morale_changed`: local owner rout/recovery raises feedback toasts (`<unit> routed — falling back to recover!`, `<unit> recovered from rout.`).
  - Pure formatters in `SkirmishHudFormat.format_morale_line` / `format_morale_summary` / `format_stance_line`.
- **Stance UI (gated on authoritative world API; no fake tiles)**:
  - New pure helper `SkirmishStanceUi`: uses real `CombatStance.ALL_STANCES` (Aggressive / Defend / Patrol), real `CombatStanceRules` radii (8 m aggro, 6 m Defend leash, 10 m Patrol leash), tooltips explain auto-attack/leash/auto-retaliation and the live `cycle_stance` key (`V`), tiles `stance:<id>`, active `●` badge/selected state, `V` hotkey badge on inactive tiles.
  - Single own military unit card gets an **Orders** tab with stance tiles; multi-selection Orders tab appends stance tiles after formations. HUD emits `stance_selected(stance)`; `SkirmishMatch._on_hud_stance_selected` calls `request_set_stance` and toasts `Stance: <Name>.`.
  - `SkirmishInputController.handle_cycle_stance()` on `cycle_stance` (V): calls `request_cycle_stance`, falls back to `get_unit_stance` + `CombatStance.cycle` + `request_set_stance`. When the world exposes no stance API it reports `Stances are not available in this match.` and no Orders stance tab is fabricated.
  - Help copy for Cycle stance corrected from stale “aggressive/defensive/hold” to Aggressive/Defend/Patrol with Orders tab explanation.

### Missing world stance API (not edited here — world owned concurrently)

`SkirmishWorld` currently has no `get_unit_stance` / `request_set_stance` / `request_cycle_stance` (only `StanceController` + `CombatStance` + `CombatStanceRules` exist). HUD/input are already wired to these exact read/request APIs (same contract as `docs/STANCE_AND_RALLY_CONTRACT.md` §B):

```gdscript
# Minimal world adapter expected by the HUD/input (adds real behavior via StanceController):
signal unit_stance_changed(unit: SkirmishUnitEntity, stance: StringName)
# fields: _stance_controller: StanceController; register in _spawn_unit_with_definition:
#   _stance_controller.register_unit(unit_entity_id, CombatStance.DEFAULT_STANCE, spawn_spot)
# and unregister on death/conversion/drill consumption; tick decisions in advance().
func get_unit_stance(unit_entity_id: int) -> StringName:
    var s := _stance_controller.get_stance(unit_entity_id) if _stance_controller != null else &""
    return s if s != &"" else CombatStance.DEFAULT_STANCE
func request_set_stance(player_id: int, entity_ids: Array[int], stance: StringName) -> bool
    # validate own living units + CombatStance.is_valid; set anchor=current pos,
    # default patrol loop when PATROL; order_stop(); emit unit_stance_changed + feedback
    # "Stance: %s." % CombatStance.get_display_name(stance)
func request_cycle_stance(player_id: int, entity_ids: Array[int]) -> Dictionary
    # returns {"ok": bool, "stance": StringName} (first affected unit's new stance)
```

Once these exist, the single-unit Orders tab, multi Orders stance tiles, `V` hotkey cycling, selection-card `Stance: <Name>` line and toasts activate automatically (no presentation changes required).

## 3. Core economy worker UX

- **Depleted-node auto-retarget** (`WorkerRetargetRules`, `SkirmishWorkerService`):
  - Remembers each worker's banked resource kind (`wood`, `stone`, `gold`, `food`, …). When the gather target is removed, dead or regrowing (e.g. picked-clean berry bush), the worker switches to the nearest deterministic same-kind node (planar distance, ties lowest `entity_id`).
  - Eligibility respects worker land/naval domain, live animal ownership/team, fog visibility (`world.is_entity_visible_to`), non-carried/living/remaining>0 nodes, and `world.can_naval_reach` for boats (no cross-water-body fish retarget).
  - Retarget happens on the node leg and after delivery (`_retarget_after_delivery`); one search per depletion, never loops.
  - Throttled player feedback through the existing `world.feedback` signal: `Wood node depleted — workers retargeted.` or `Workers idle: Gold node depleted.`; idle-worker button already shows the count (`Idle workers: N`).
- **Gather telemetry** (`WorkerGatherTelemetry`): pure `snapshot(unit, resource_kind, nation_multiplier, trip_seconds)` → effective rate, carry capacity, harvest work multiplier, seconds per load, trip-adjusted deliveries/minute and resources/minute; `is_productive`. Tests cover all authored specializations × 8 resource kinds plus clamping.
- **Help copy**: economy section documents depleted-node automatic retarget + idle notification.

## 4. Accessibility & readability

- **Live colorblind palette refresh for resource nodes / owned sheep** (`ResourceNodeVisualSync` extracted from `ResourceNodeEntity` to keep it at 972 lines; helper 81 lines):
  - `ResourceNodeEntity._process` delegates to `ResourceNodeVisualSync.tick`; on `colorblind_mode` change it re-applies owner team tint + team shape emblem (owned sheep; custom non-team owner colors preserved), selection ring pattern (double ring in cue modes) and visibility (respects carried/selected).
  - `TeamColorApplier.apply_to_model` now receives owner player id for resource owner tint so owned sheep get the non-color shape emblem.
- Existing text-size scaling/focus semantics reused for all new hint rows/tiles (no new controls).

## 5. Files changed / created

Created:
- `scripts/presentation/skirmish/skirmish_stance_ui.gd`
- `scripts/application/services/worker_retarget_rules.gd`
- `scripts/application/services/worker_gather_telemetry.gd`
- `scripts/entities/skirmish/resource_node_visual_sync.gd`
- `assets/ui/cursors/embark.svg`, `assets/ui/cursors/land.svg` (+ `.import`)
- Tests: `tests/unit/test_transport_input_rules.gd`, `tests/unit/test_stance_ui_and_copy.gd`, `tests/unit/test_worker_gather_telemetry.gd`, `tests/integration/test_worker_retarget.gd`, `tests/integration/test_transport_and_morale_ux.gd`
- This doc.

Modified:
- `scripts/presentation/skirmish/skirmish_cursor_rules.gd`, `skirmish_cursor_controller.gd`
- `scripts/presentation/skirmish/skirmish_transport_input.gd`, `skirmish_order_requests.gd`
- `scripts/presentation/skirmish/skirmish_input_controller.gd` (V cycle stance handler)
- `scripts/presentation/skirmish/skirmish_hud.gd`, `skirmish_hud_format.gd`, `skirmish_command_menu.gd` (list-row text signature fix so live card rows like Shaken→Routed re-render)
- `scripts/presentation/skirmish/skirmish_match.gd` (cursor/context hint wiring, morale/stance status + toasts, HUD stance intent)
- `scripts/application/services/skirmish_worker_service.gd`
- `scripts/entities/skirmish/resource_node_entity.gd`
- `scripts/presentation/ui/help_content_builder.gd`, `help_content_sections.gd`, `inspect_transport_info.gd` (copy)
- Tests updated for new depletion behavior (old assertions expected workers to idle on depletion with exact single-node yields): `tests/integration/test_harvest_world.gd` (4 methods; isolate single node via `_remove_other_deposit_kind` / stop after first delivery, invariants kept), `tests/integration/test_skirmish_world.gd` (`test_worker_gathers_stone_gold_depletes_node_and_idles` — stop after first delivery, exact +4 kept), `tests/integration/test_fishing_world.gd` (3 loops — final catch delivered, stop before asserting idle), `tests/unit/test_skirmish_cursor_rules.gd` (catalog 10→12 + transport cursor/hint tests), `tests/unit/test_accessibility_world_cues.gd` (resource/owned-sheep live refresh test).

## 6. Validation (headless Godot 4.8, targeted; failing methods filter-rerun only)

- Import `--import`: exit 0, 0 `SCRIPT ERROR`.
- Unit: `test_skirmish_cursor_rules` (new transport cursor/hint tests), `test_transport_input_rules` 5/5, `test_stance_ui_and_copy` 3/3, `test_worker_gather_telemetry` 2/2, `test_accessibility_world_cues` (incl. new resource/sheep live refresh) all PASS; `test_skirmish_cursor_rules::test_multi_select...` capacity-query assertion fixed + filter-rerun PASS; `test_stance_ui_and_copy` re-run PASS after tooltip dedupe.
- Integration: `test_worker_retarget` 2/2, `test_transport_and_morale_ux` 2/2 (morale rendered-row assertion after list-row signature fix filter-rerun PASS; transport context hint assertions filter-rerun PASS), `test_transport_ship_ui` 1/1, `test_command_layer_ui` 3/3, `test_skirmish_hud_contextual` (2), `test_skirmish_hud_pass3b` (9), `test_skirmish_hud_visibility` (7), `test_visual_fix_hud` (4), `test_help_flow` (4), `test_help_overlay` (9), `test_idle_worker_key` (2), `test_inspect_transport_info`, `test_visual_fix_inspect_contracts` (5), `test_sheep_presentation` (12) all PASS.
- Worker regression suites: `test_harvest_world` 8/8 after fixture updates (4 changed methods filter-rerun PASS), `test_fishing_world` 5/5 (3 changed loops filter-rerun PASS), `test_skirmish_world::test_worker_gathers_stone_gold_depletes_node_and_idles` filter-rerun PASS, `test_worker_specialization` 13/13, `test_worker_specialization_costs` 3/3.
- Content validator `tools/run_content_validation.gd`: **PASSED (0 errors, 0 warnings)** (216 `.tres`).
- Hygiene `tests/unit/test_code_hygiene.gd` LAST: **4/4 PASS** (`resource_node_entity.gd` extracted to `resource_node_visual_sync.gd` → 972 lines; new files ≤ 320 lines).

## 7. Screenshots (`/tmp/opencode/ux_polish/`, one batch, 1600×900 + key 1280×720)

1. `01_transport_hover_1600x900.png` — 6 land units selected hovering own ship: visible detail hint “Right-click ship to embark” (embark cursor active).
2. `02_boarding_feedback_1600x900.png` — toast `Embarked 5 / 6; 1 left (capacity full).`
3. `03_ship_full_hint_1600x900.png` — full ship hover on a selected land unit: selection card row **“Ship is full — no free transport slots”** (invalid cursor).
4. `04_landing_hover_1600x900.png` — loaded ship selection: card row “Right-click shore, Dock or ford to land”.
5. `05_landed_feedback_1600x900.png` — toast `Landed 1 passenger from Troop Transport (Cargo 4 / 5).`
6. `06_morale_shaken_card_1600x900.png` — card `Morale 35 / 100 — Shaken (−10% damage, −5% speed)`.
7. `07_morale_routed_card_1600x900.png` — toast `Militia routed — falling back to recover!` + card `Routed — recovering (Morale 5 / 100) · cannot attack` (re-captured after list-row text signature fix).
8. `08_depleted_idle_toast_1600x900.png` — toast `Workers idle: Gold node depleted.` + `Idle workers: 2`.
9. `09_colorblind_live_sheep_1600x900.png` — live deuteranopia palette: owned sheep tint/emblem + double selection ring on selected sheep.
10. `10_transport_hint_1280x720.png` — 1280×720 landing hint + selection card fit.
11. `11_stance_tiles_component_preview_1600x900.png` — **HUD component preview** (stub selection context, `stance_supported=true`, Defend active): single-unit card Orders tab with 3 stance tiles.
12. `12_multi_orders_stance_preview_1600x900.png` — **HUD component preview** multi Orders tab: formations + 3 stance tiles.

## 8. Known limitations / follow-ups

- **World stance API absent**: live matches do not yet show stance tiles / `V` cycling; presentation is complete, gated, and documented with the expected adapter above. `StanceController` integration remains lead/stance-agent work.
- Network cargo/capacity and network stance/morale parity remain NET-PARITY scope; HUD gating uses the shared world contract.
- Live palette refresh test forces `_process` ticks via physics frames; resource nodes now run a cheap mode check per frame (same pattern as unit/building).
- 1280 physical minimum font size / screen-reader / virtual keyboard remain open (#31/#36 gaps).
- Transport boarding uses one aggregated toast while the world still emits per-unit `embarked (n/m)` feedback during the loop; the aggregated summary is emitted last so it is the visible toast.
- Stance tiles / context hint rows were checked in component previews; no full live-match stance screenshot exists until the world API lands.


## 9. Naval-wave follow-up (2026-12-28)

Targeted superseding/extension notes (full detail in `docs/integration/naval_playability.md`):

- **Mixed selection boarding fix**: selecting an own ship plus own land units and right-clicking the selected ship now boards the land units (`_is_own_ship_target` no longer excludes ships in the selection). Previously the cursor showed `embark` but the click fell through.
- **Blocked landing feedback**: dry land / own Dock that is not a valid landing now shows `No land spot — right-click shore, own Dock or ford within 2.6 m` on hover (`HINT_NO_LANDING`) and a specific rejection toast on click (`No land spot within 2.6 m — ...`, `No land spot there — the landing is blocked.`, or `Cannot land at that Dock — ...`). Water clicks still fall through to ship move. This replaces the earlier blanket "invalid landing returns consumed=false so normal move orders proceed" behavior for blocking dry-land clicks only.
- **Multi-selection transport status**: multi-select cards containing ships show a visible first status line with `Cargo X / Y` and boarding/landing guidance (single-ship card strings unchanged); ship groups no longer show the land-only `Right-click ground to move all`.
- **Multi-ship landing hover**: cursor validation checks every loaded selected ship, so a valid shore for any loaded ship shows the landing cursor/hint.
- **Inspect copy**: transport/guide landing rows now state that an empty transport stays afloat and cannot unload (no "lands itself" wording).
- **World fix**: ship attack chase uses the naval route domain (`_ensure_attack_route`), fixing ships being routed to shore when ordered to attack another ship.
- Tests/screenshots: `tests/integration/test_naval_playability_archetypes.gd`, `tests/integration/test_ai_naval_flow.gd`, `tests/unit/test_naval_balance.gd`, extra methods in `test_transport_input_rules.gd` / `test_skirmish_cursor_rules.gd` / `test_transport_and_morale_ux.gd` / `test_inspect_transport_info.gd`; rendered shots `/tmp/opencode/naval_wave/01..04_*.png` (1600×900 and 1280×720).
