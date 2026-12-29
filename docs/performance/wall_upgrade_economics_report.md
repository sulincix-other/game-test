# Wall Upgrade Economics Report (WALL-ECON)

Scope: source-aware upgrade pricing/duration for walls converting into gates or
towers, centralised in `BuildingUpgradeRules` and used by authoritative
simulation, query/preview APIs, cancel/refund paths and HUD/network mirrors.

## Rules and data

- `BuildingDefinition` adds optional `upgrade_cost_overrides: Dictionary`
  (offered target id -> cost Dictionary) and
  `upgrade_time_overrides: Dictionary` (offered target id -> seconds).
- Validation (both `BuildingDefinition.validate()` and
  `SkirmishContentRegistry.get_building_upgrade_errors()`) requires override
  keys to be offered upgrade targets, cost values to be a non-empty Dictionary
  of wood/stone/gold/food/iron/mana non-negative integers, and time values to
  be finite numbers greater than zero.
- `BuildingUpgradeRules.get_upgrade_cost(source_def, target_def, target_id)`
  returns the source override when valid, otherwise the target's standalone
  `get_cost()`, canonicalised with legacy `wood`/`stone`/`gold` keys always
  present and extra positive kinds only.
  `get_upgrade_time(...)` uses the source time override when valid, otherwise
  `target_def.build_time_seconds`.
- Defaults for every other upgrade (Barracks Veteran/Elite, Archery Range,
  towers, etc.) are unchanged.

### Authored wall overrides

| Source wall | Target | Override cost | Override time | Two-wall / chain total |
|---|---|---|---:|---|
| Stone Wall | Stone Gate | 8w 2s | 3.0 s | 8w 8s (selected + neighbor + upgrade) |
| Reinforced Wall | Reinforced Gate | 9w 5s 3g | 4.0 s | 9w 13s 3g (selected + neighbor + upgrade) |
| Great Wall | Great Gate | 10w 6s 1g | 4.5 s | 10w 16s 7g (selected + neighbor + upgrade) |
| Stone Wall | Watchtower | 20w 80s | 14.0 s | wall + upgrade 20w 83s / 16.5 s < fresh 25w 100s / 18 s |
| Reinforced Wall | Guard Tower | 45w 180s | 30.0 s | wall->watchtower 20w80s/14s + guard 25w100s/16s; incl wall 45w184s/33.5s < fresh 50w200s/34s |
| Great Wall | Grand Bastion | 130w 450s 17g | 68.0 s | wall->watchtower->guard->ballista->bastion chain 130w450s20g/68s, crediting wall's 3g; incl wall 130w455s20g/72s < fresh 135w470s20g/72s |

Gate pair credit check: each gate override equals the gate's standalone cost
minus one absorbed neighbor wall's cost (e.g. Stone Gate 8w5s - Stone Wall 0w3s
= 8w2s), so the two-wall total equals the old single-wall total (selected wall
+ gate target cost). Note: the task note for Reinforced Gate wrote "9w+8s+3g"
after two walls, but the explicit override 9w/5s/3g plus two Reinforced Walls
(2 x 4s) arithmetically sums to 9w/13s/3g, which exactly preserves the old
single-wall total (0w4s + 9w9s3g = 9w13s3g). The explicit override values and
the old-single-wall invariant are implemented.

## Usage sites updated

Authoritative:
- `world3_build_production_service.gd`: `can_upgrade_building_to` affordability,
  `get_upgrade_options` cost/time, `request_upgrade_building` charged spend.
- `world3_query_service.gd`: `get_upgrade_cost` / `get_upgrade_time`.
- `world3_tick_service.gd`: upgrade duration denominator computed from the
  still-source `building.definition` before completion; paired-neighbor-lost
  refund fallback uses the source-aware helper.
- `world3_lifecycle_service.gd`: `_upgrade_refund_for` fallback uses the
  source-aware helper; cancel preview/refund remain exact from stored paid cost.
- `wall_gate_upgrade_service.gd`: gate preview cost/time and removal fallback
  refund use the helper.

Mirrors / presentation:
- `network_hud_world_rules.gd`: upgrade cost/time/options, affordability and
  cancel-preview path.
- `network_hud_world.gd`: `get_upgrade_cancel_preview` refund cost source-aware.
- `wall_chain_ghost_preview.gd`: `mirror_wall_gate_upgrade_preview` gate preview
  cost/time.
- `inspect_building_tier_info.gd`: next-tier inspect cost/time display.

## Validation evidence

- `--check-only --script` on all 12 modified/added scripts: exit 0, no errors.
- Content validator (`tools/run_content_validation.gd`): `RESULT: PASSED
  (0 error(s), 0 warning(s))` (218 resources loaded).
- `tests/unit/test_wall_upgrade_economics.gd`: 5 tests, 0 failed (helper
  defaults/canonicalisation, override validation, loaded wall/gate/tower table,
  gate neighbor credit, chain sums, strict savings/no standalone equality,
  unchanged non-wall upgrades, registry clean).
- `tests/unit/test_free_wall_bridge_rules.gd`: 11 tests, 0 failed (unchanged
  file; no cost assertions).
- `tests/unit/test_code_hygiene.gd`: 4 tests, 0 failed (touched/new scripts all
  <=1000 lines; `network_hud_world_rules.gd` 999 newline-terminated lines /
  1000 split entries).
- Probe `/tmp/opencode/wall_econ/probe_world.gd`: 67 checks PASS, 0 failures —
  actual world query/options/preview parity, exact 8w/2s and override
  affordability, exact spend, cancel/refund (stored paid snapshot, lifecycle
  fallback, tick paired-neighbor fallback), gate completion duration 3.000 s,
  watchtower completion duration 14.000 s, guard/bastion progress denominators
  (30 s/68 s), reinforced/great gate pair preview/charge/refund parity.
- Probe `/tmp/opencode/wall_econ/probe_network.gd`: 26 checks PASS, 0 failures —
  NetworkHudWorld mirror cost/time/options/preview/affordability parity for all
  wall overrides, default Barracks Veteran unchanged, cancel preview exact
  override refund.
- `git diff --check`: clean.

## Risks / not run

- AI construction planner (`ai_construction_planner.gd`) was out of ownership
  and still reads target `get_cost()` for its own upgrade affordability checks;
  authoritative world validation/charge is correct, but AI may value wall
  upgrades using standalone target prices until its owner switches it to
  `BuildingUpgradeRules`.
- `inspect_content_builder.gd` generic inspect "Upgrade cost" row was out of
  scope/ownership; next-tier tier inspection display was updated as requested.
- Full test suite / export / visual screenshot not run by WALL-ECON.

## Parent validation (Rev 85, 2026-12-29)

- Editor class-cache refresh exit 0; content validator PASS **220 `.tres`, 0 errors/0 warnings** (49 buildings, 69 units, 9 registries/176 entries, 17 info) incl. registry override validation; full `tests/run_tests.gd` PASS **20 suites / 127 tests / 0 failed / 8,173 assertions** (incl. `tests/unit/test_wall_upgrade_economics.gd` 5 tests); `bash tools/run_fast_checks.sh` PASS 4/4 (24 s); hygiene 4/4; `git diff --check` clean.
- Authoritative world/network parity probes (67 + 26 checks) remained PASS; X11 final `skirmish_match` smoke PASS (1280×720, err=0, units_p1=4, world=true); Web export exit 0 + WebGL SwiftShader 0 errors.
- Follow-up landed in the Rev 85 AI strength wave: AI construction/economy cost planning now routes upgrade costs through `BuildingUpgradeRules` (`ai2_cost_rules.gd`/`ai_construction_planner.gd`), closing the earlier "AI reads target get_cost()" note. Manual gate controls/unit repair residuals unchanged.
