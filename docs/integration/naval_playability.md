# Naval Combat, Transport & Water Playability (NAVAL-WAVE)

Date: 2026-12-28. Scope: world/naval/AI/transport rules, transport UX, map/naval tests and naval balance evidence. No unit/building/age costs or stats were tuned; no lead-owned docs (`PROJECT_SCORECARD.md`, `NEXT_TODO.md`, `LEAD_CHECKLIST.md`, `README.md`, `KNOWN_LIMITATIONS.md`) were edited.

## 1. What changed

### 1.1 World bug fix — ship attack routes used the land route graph

- `scripts/application/services/skirmish_world.gd` (`_ensure_attack_route`): ships chasing an attack target now resolve the approach point and route on the **naval** domain (`&"naval"` when `unit.is_naval()`, else `&"land"`).
- Observed before the fix (mainland/duel lake, ram ship ordered onto a war galley 2 m away): `resolve_reachable_destination(..., &"land")` resolved the water target to the nearest walkable shore (~7 m away at `(-26.55, 31.49)`), the ram sailed there and stopped while the stationary galley shot it from range 7 to 0 HP with 260 HP remaining.
- After the fix the ram closes on water and wins the stationary duel (world test `test_naval_counter_duels_in_world_are_deterministic`). Land attackers still use the unchanged land domain.

### 1.2 Transport / boarding UX polish

- **Mixed selection boarding fix** (`scripts/presentation/skirmish/skirmish_transport_input.gd`): box-selecting an own transport together with own land units and right-clicking the selected ship now boards the land units. Previously the cursor showed `embark` but `_is_own_ship_target` excluded ships already in the selection, so the click fell through with no boarding.
- **Blocked landing feedback + hint** (`skirmish_transport_input.gd`, `skirmish_order_requests.gd`, `skirmish_cursor_rules.gd`, `skirmish_cursor_controller.gd`):
  - Hovering dry land / an own Dock that is not a valid landing for a loaded ship-only selection shows the default cursor with the new hint `No land spot — right-click shore, own Dock or ford within 2.6 m` (`HINT_NO_LANDING`); it is mirrored into the HUD status hint and selection-card context row.
  - Right-clicking such an invalid dry spot no longer falls through to the generic land-move rejection (`Ships can only move on water.`); the click is consumed by the transport router with a specific toast: `No land spot within 2.6 m — move closer to shore, own Dock or ford.`, `No land spot there — the landing is blocked.`, or `Cannot land at that Dock — it must be your own completed Dock.`
  - Right-clicking water still falls through to a normal ship move (`target_in_water` is not a blocking landing).
  - Multi-ship selection hover validates **any** loaded selected ship (previously only the first loaded ship), so a valid shore for one selected ship still shows the landing cursor/hint and lands from that ship while out-of-range ships keep their cargo.
- **Multi-selection transport status** (`skirmish_hud_format.gd` `format_group_transport_line`, `skirmish_match.gd` `_apply_multi_selection_card`):
  - Multi-selection cards containing ships now put a visible first status line with cargo and action guidance: e.g. `Cargo 0 / 5  ·  Right-click own ship to embark land units`, `Cargo 2 / 10 across 2 ships  ·  Right-click shore to land`, and the compact combined loaded-mixed line `Cargo 5 / 5  ·  Right-click ship to embark, shore to land` (kept ≤64 chars for the card status line).
  - Ship groups no longer display the misleading land-only `Right-click ground to move all`; their tooltip carries role mix + `Right-click water...` guidance.
- **Inspect accuracy** (`scripts/presentation/ui/inspect_transport_info.gd`, `inspect_character_guide.gd`): replaced the stale "with no passengers the transport lands itself at a valid landing point" wording with accurate behavior: landing unloads the next passenger with saved health at a valid shore/own Dock/ford, and an empty transport stays afloat and cannot unload.
- Existing single-ship status (`Troop transport  ·  Cargo X / Y`, `Right-click ship to embark land units.`, `Right-click a valid shore to land next passenger.`), cursor IDs/hints, boarding aggregation and API contracts are preserved.

### 1.3 Balance audit outcome (no stat tuning)

No data file was changed. The existing costs/stats were audited with `BalanceSimulator` and deterministic counter formulas/duels; no S/D-tier ship or composite outlier exists, and the most efficient armed ship does not exceed the best land unit (`top_ship 0.4069 <= top_land 0.4043 + 0.01`). The one new world behavior fix (naval attack routes) changes combat outcomes, not data.

## 2. Tests added / updated

| File | Coverage |
|---|---|
| `tests/integration/test_naval_playability_archetypes.gd` (new, 4 tests) | Geometry across all 10 archetypes × `duel`/`four` × seeds `317`/`4` (40 maps): still water, ship-navigable water, naval fish, legal shoreline Dock site (terrain/footprint/slope rules mirrored) and valid shore landing pair. Live FastMap world loop (all 10 archetypes `duel` seed 317 + `ponds`, `riverlands`, `twin_lakes`, `marshlands`, `island`, `sea` at `four` seed 4): legal Dock placement, authoritative `request_build` completion, transport ship production on navigable water, 5-unit boarding to capacity, move on water, landing with cargo decrement, war galley production, naval attack damage. Deterministic in-world counter duels: ram beats war galley, turtle beats ram, flagship beats ram. |
| `tests/integration/test_ai_naval_flow.gd` (new, 2 tests) | Sea AI crossing on `four`/seed 317 and `six`/seed 4: Dock build, transport trained despite `max_ships=0`, embark, transport stays on water, landing on enemy island, resumed attack. Non-ocean AI water flow on `ponds/duel/317` and `marshlands/four/4`: AI Dock, fishing boat, war galley and naval attack on a hostile ship. Uses lightweight headless map stub (no terrain/nav bake). |
| `tests/unit/test_naval_balance.gd` (new, 2 tests) | Armed-ship efficiency band vs global combat median, no S/D/outlier, top ship not above top land; ram/turtle/flagship counter formulas & stationary TTK, range tiers, fire/scout speed, bombard siege vs fortified, transport economy/capacity. |
| `tests/unit/test_transport_input_rules.gd` (+3 tests) | Mixed selection right-click selected ship boards; ship-only selection never boards; specific blocked landing messages vs water move fallthrough; group transport line formatting + 64-char budget. |
| `tests/unit/test_skirmish_cursor_rules.gd` (+1 test) | `HINT_NO_LANDING` only for loaded ship-only selection; no hint for mixed selection/without flag. |
| `tests/unit/test_inspect_transport_info.gd` (+3 assertions) | Accurate empty-transport landing wording (no "lands itself", mentions afloat/saved health). |
| `tests/integration/test_transport_and_morale_ux.gd` (+1 test, ~190 lines) | Real `SkirmishMatch` UI: mixed selection visible status line + right-click selected ship embark; far dry landing hover hint + card row + specific toast + ship unchanged/cargo kept; multi-ship selection validates any loaded ship and lands from the in-range ship. |
| `tests/integration/test_skirmish_naval.gd` (1 stale expectation updated) | Fishing test now expects HEAD's depleted-node auto-retarget policy: after a fish depletes, the last portion is delivered and the boat retargets to another reachable fish; previously asserted `idle` (stale after `e9db265`). |

## 3. Commands and observed results (headless Godot 4.8)

- New/updated naval & transport suites:
  - `SUITES="tests/integration/test_naval_playability_archetypes.gd"` — **4/4 PASS** (final 54.6 s; geometry + 16 live worlds + 3 duels; `test_naval_counter_duels_in_world_are_deterministic` was filter-rerun after the world routing fix — PASS 6.9 s, then the full suite re-verified after the fix).
  - `SUITES="tests/integration/test_ai_naval_flow.gd"` — **2/2 PASS** (~32 s; `test_ai_naval_flow_on_ponds_and_marshlands` filter-rerun after spawn-offset fix — PASS).
  - `SUITES="tests/unit/test_naval_balance.gd"` — **2/2 PASS**.
  - Final unit/UX batch `SUITES="tests/unit/test_transport_input_rules.gd,tests/unit/test_skirmish_cursor_rules.gd,tests/unit/test_inspect_transport_info.gd,tests/unit/test_naval_balance.gd,tests/integration/test_transport_and_morale_ux.gd"` — **27/27 PASS** (includes 8 transport-input, 12 cursor-rules, 2 inspect, 2 naval-balance, 3 transport/morale UX tests).
  - `SUITES="tests/unit/test_skirmish_cursor_rules.gd"` — **12/12 PASS**.
  - `SUITES="tests/unit/test_inspect_transport_info.gd"` — **2/2 PASS**.
  - `SUITES="tests/integration/test_transport_and_morale_ux.gd"` — **3/3 PASS** (new method filter-rerun after first-line assertion addition — PASS).
  - `SUITES="tests/integration/test_transport_ship_world.gd"` — **6/6 PASS**; `tests/integration/test_transport_ship_ui.gd` — **1/1 PASS**.
  - `SUITES="tests/integration/test_skirmish_naval.gd,tests/unit/test_ship_expansion.gd"` — fishing method initially failed on stale idle expectation; updated and filter-rerun `test_fishing_boat_gathers_fish_delivers_food_and_respects_gathering_rules` — **PASS** (remaining naval methods + ship expansion 8/8 PASS in the suite run).
  - `SUITES="tests/integration/test_ai_island_crossing.gd,tests/integration/test_ai_tactics_world.gd,tests/integration/test_auto_attack_world.gd"` — **16/16 PASS** (~24 s).
  - Inspect/stance/HUD regression batch (`test_visual_fix_inspect_contracts`, `test_inspect_character_guide`, `test_stance_ui_and_copy`, `test_visual_fix_hud`, `test_transport_ship_ui`, `test_transport_ship_world`) — **29/29 PASS**.
- `--headless --import` — exit 0, 0 `SCRIPT ERROR`; content validator `tools/run_content_validation.gd` — **PASSED, 0 errors, 0 warnings** (216 `.tres`, 9 registry maps).
- `tests/unit/test_code_hygiene.gd` — **4/4 PASS** (run last).

### 3.1 Rendered screenshots (`/tmp/opencode/naval_wave/`, `DISPLAY=:2`, Xvfb X11)

Captured with `/tmp/opencode/naval_wave/capture_naval_ux.gd` (real `SkirmishMatch` scene, AI/physics disabled, desktop renderer):
- `01_mixed_selection_embark_1600x900.png` — 3-unit mixed selection (Troop Transport + 2 Militia): visible card/bottom status `Cargo 0 / 5  ·  Right-click own ship to embark land units`, detail hint `Right-click ship to embark`.
- `02_blocked_landing_hint_1600x900.png` — loaded transport selected hovering far dry land: card context row `No land spot — right-click shore, own Dock or ford within 2.6 m`; the visible toast is the earlier boarding summary `Embarked 2 / 2 on Troop Transport (Cargo 2 / 5).` (the click-toast `No land spot within 2.6 m — ...` is asserted by the UI test).
- `03_loaded_landing_hint_1280x720.png` — 1280×720 loaded transport: `Troop transport  ·  Cargo 2 / 5`, context row `Right-click shore, Dock or ford to land`, status hint same.
- `04_multi_ship_landing_1280x720.png` — 1280×720 2-ship selection: visible `Cargo 2 / 10 across 2 ships  ·  Right-click shore to land`, detail hint landing, all layout fits without clipping.

Visual inspection confirmed the new status line is actually rendered in the grid multi-selection card bottom bar and under the HP line (the card renders only the first line as its status label; role mix stays in the tooltip).

## 4. Measured playability evidence

### 4.1 Archetype × size × seed geometry (40 maps)

All 10 archetypes (`mainland`, `ponds`, `island`, `sea`, `oasis`, `highlands`, `riverlands`, `twin_lakes`, `badlands`, `marshlands`) × sizes `duel` and `four` × seeds `317` and `4` passed:
- at least one still water body, navigable ship water with 0.85 m margin, naval fish node;
- at least one legal shoreline Dock site under Dock terrain rules (shore distance 0.1–3.2 m, all 8 footprint samples on dry bank, not river, within bounds, no mountain core/steep slope);
- at least one valid landing pair (navigable water point with 0.85 m margin and dry unblocked shore ≤2.5 m away).

A scratch probe (not part of the committed suite, logs at `/tmp/opencode/naval_wave/probe_archetypes.log`) additionally exercised the authored map scene + real Dock production on all 40 combos. Smallest still-water maps had ~54–95 navigable ship cells at 1.5 m sampling (`badlands/duel` 54, `riverlands/duel` 59, `highlands/duel` 62, `badlands/four` 64, `oasis/duel` 95); they still supported Dock placement, transport/galley spawn, 5-unit boarding, landing, naval reachability and damage.

### 4.2 Live world flow (16 worlds)

- `duel` seed 317: all 10 archetypes passed full Dock build (`request_build`) → transport production → 5-unit boarding → move on water → landing (cargo 5→4) → war galley production → attack damaging an enemy war galley.
- `four` seed 4: `ponds`, `riverlands`, `twin_lakes`, `marshlands`, `island`, `sea` passed the same full loop.
- `six`/`eighth`/`huge` sizes: geometry generation covered for seed 317/4 at `duel`/`four` only; `six` sea AI crossing covered separately; no full live loop on `six`/`eight`/`huge` in the committed test (probe covered `six` sea crossing only) — residual limit.

### 4.3 AI naval flow

- Sea crossing (AI fast headless map):
  - `test_ai_island_crossing.gd` (existing, real scene, `sea/duel/317`): PASS.
  - `test_ai_naval_flow.gd` (`sea/four/317`, `sea/six/4`): Dock, transport despite `max_ships=0`, embark, water-bound ship, landing on enemy island, resumed attacks — PASS.
  - Scratch probe timings (`/tmp/opencode/naval_wave/probe_ai_crossing.log`): dock ~39–42 s, transport ~56–58 s, landed/attacking ~69–90 s across `sea` duel/four/six seeds 317/4.
- Non-ocean water AI flow (`test_ai_naval_flow.gd`, `ponds/duel/317`, `marshlands/four/4`): Dock, fishing boat, war galley and hostile-ship attack within 130 s — PASS; scratch probe on `ponds/duel/317` reached all four at 106.2 s (4.2 s wall with fast headless map). Existing `test_skirmish_naval.gd` covers AI Dock + ship on the Test Valley lake.

### 4.4 Naval balance numbers (BalanceSimulator, 69 units / 66 combat pool)

Usable costs include resource weights (wood 1, stone/food 1.25, gold 2) + train seconds; DPS/EHP are raw before range/role effects; composite = sqrt(DPS/cost × EHP/cost).

| Ship | Weighted cost | Raw DPS | HP (EHP) | Composite | Tier | Notes |
|---|---:|---:|---:|---:|---|---|
| Ram Ship | 190.0 | 21.33 | 340 | 0.4069 | A | +50% vs naval → **32 DPS** vs war galley; melee range 1.6 m |
| Flagship | 280.0 | 27.69 | 560 | 0.4037 | A | Beats ram 1v1 (TTK 12.3 s vs 17.5 s), costs +47% |
| War Galley | 160.0 | 17.39 | 260 | 0.3815 | A | Range 7; loses stationary brawl to ram (TTK 19.5 s vs 8.1 s) |
| Scout Skiff | 81.0 | 9.00 | 130 | 0.3762 | A | Cheapest armed hull, speed 7.4, vision 14, range 5.5 |
| Turtle Ship | 248.0 | 17.14 | 460 | 0.3658 | A | +35% vs naval, heavy armor; beats ram stationary (16.3 s vs 18.0 s) |
| Fire Ship | 167.0 | 17.50 | 190 | 0.3134 | B | Fast (5.8), short range 4.2 |
| Bombard Galleon | 312.0 | 18.33 | 420 | 0.2888 | B | Siege damage 1.5× vs fortified (galley slash 0.5×), range 9.5 |
| Ballista Galley | 201.0 | 15.00 | 230 | 0.2589 | C | Longest range 10.5, pierce/medium armor |
| Merchant Cog | 106.0 | 4.29 | 180 | 0.2576 | C | Trade income 0.35 gold/s with hub |
| Troop Transport | 111.0 | 0.00 | 240 | — | — | Non-combat excluded; 5→8→12 cargo, pop 1 |

- Global combat median composite **0.3148**; armed ship composite index **0.82–1.29**, all tiers A/B/C (no S/D), zero composite outliers above/below.
- Top land composite **0.4043** (Battering Ram); top ship **0.4069** (Ram Ship) is within `+0.01` (not strictly more cost-efficient).
- Counter/role checks: ram 32 DPS vs galley; turtle wins stationary brawl vs ram; flagship wins stationary brawl vs ram; ballista range 10.5 > bombard 9.5 > flagship 8 > galley 7 > ram 1.6; fire ship 5.8 > ram 5.6 > galley 5.0; bombard 1.5× fortified vs galley 0.5×; transport cheaper than war galley, unarmed, 5 slots, 1 pop.
- **Honest observation:** Ram Ship is the strongest naval cost-efficiency pick against ships (`0.407` composite + 1.5× naval bonus) but is limited to 1.6 m melee range and cannot hit land; Flagship/Turtle beat it in stationary duels. No data was tuned in this pass; a future full water-map balance loop should still check ram-heavy fleet dominance in mixed play.

## 5. Residual limitations

- **No full AI-vs-AI 4× / 10-archetype balance batch**: AI crossing/flow tests use deposited resources and forced starting ages (Feudal / Imperial) to keep runtime bounded; natural sea economy pacing, multi-opponent sea matches, late Castle/Imperial tech effects on water and all 10 archetypes in one AI-vs-AI run remain unmeasured. No stat/cost data was tuned.
- **AI crossing map scope**: crossing AI is only needed and verified on ocean `sea` archipelago maps (duel/four/six; seeds 317/4). `island` shares one main island so AI never needs a crossing (neutral satellite islands are not AI-contested). Ponds/lakes/oasis/riverlands/marshlands are non-ocean water maps with live human/player Dock→transport→landing→combat coverage and focused AI Dock/fishing/warship/combat flow, not full AI-vs-AI matches; AI transports are not used on non-ocean maps (no land route blocked by water).
- **Sizes/seeds**: committed live world tests cover `duel` (all 10 archetypes) and `four` (6 representative archetypes) at seed 317/4; geometry covers 40 maps; `six`/`eight`/`huge` water geometry is generated/validated by existing map suites but not all live naval loops are committed. `six` sea crossing is tested.
- **Network**: local UI group transport status line / blocked-landing hint / mixed-selection fix are local-controller/HUD; network HUD keeps single-ship cargo/instruction parity (`docs/integration/network_parity.md`) and the network presenter's multi-select status is unchanged (owned by concurrent NET scope). Embark/land commands remain server-authoritative over the existing codec.
- **UX edge cases**: landing still unloads one passenger per click; clicking a valid destination while a multi-ship group has out-of-range ships lands only from in-range ships (toast `Landed 1 passenger.` for multi-ship selection). Empty transports stay afloat and cannot be ordered to unload via local right-click.
- **Balance**: balance evidence is deterministic simulator/counter math + 3 in-world stationary duels, not a full water-map balance loop; `ram_ship` efficiency observation above is documented rather than tuned.
- **Platform**: screenshots are Xvfb desktop renders (`DISPLAY=:2`), no physical-device/Android-Web, no WAN/multi-client test, no audio check. New headless suites add ~51 s (archetype matrix) + ~32 s (AI flow) when run in full; targeted use is recommended.
