# Character Inspect Guide (data-driven extra sections)

Status: **implemented and wired** into `InspectContentBuilder` for unit and
hero inspect pages. User request (TR): "karakter inspect sayfasında daha çok
açıklama. yapabildiği kutucuklar ve antilemek için ne gerekli nasıl yükseltilir
gibi bilgileri yaz."

The guide adds explanatory sections to the existing full-screen Inspect overlay:
which command tiles/actions a character can use, where it is trained, how to
counter it and how to upgrade/improve it. Every value is read from live data
definitions, registries and rules; missing definitions never crash.

## Files

New:
- `scripts/presentation/ui/inspect_character_guide.gd` (`InspectCharacterGuide`,
  948 lines) — public API, command/action sections, training section, counter
  ranking and counter-play tips.
- `scripts/presentation/ui/inspect_guide_format.gd` (`InspectGuideFormat`,
  509 lines) — shared formatting, applicability filtering (`SkirmishTechBonuses`
  mirror), upgrade section builders (`build_unit_upgrades_section`,
  `build_hero_upgrades_section`) and defensive lookups.
- `tests/unit/test_inspect_character_guide.gd` — 7 tests (see Validation).
- `docs/integration/inspect_character_guide.md` — this file.
- `docs/integration/inspect_guide_hook.md` — builder hook record.

Modified:
- `scripts/presentation/ui/inspect_content_builder.gd` (986 lines, under the
  1000-line budget) — two append hooks only:
  - end of `_unit_extra_sections(definition, target)`:
    `sections.append_array(InspectCharacterGuide.build_unit_guide_sections(definition.unit_id, definition, target))`
  - in `_build_hero(hero_id, target)` after the recall section:
    `sections.append_array(InspectCharacterGuide.build_hero_guide_sections(hero.hero_id, hero, target))`
  HERO-RPG's `InspectHeroRpgPages` progression/relic sections are preserved and
  remain ahead of the guide sections; headings do not collide.
- `scripts/presentation/ui/inspect_overlay.gd` (715 lines) — optional section
  `chips` rendered as a wrapping `HFlowContainer` of `InspectChip` tiles and
  optional per-row `tone` (`positive`, `warning`, `danger`, `muted`) tinting the
  row label/value/detail. Existing rows/sections without those keys render
  exactly as before.
- `tests/integration/test_hud_inspect_menu.gd` — real-HUD assertions for hero
  guide headings, rendered chips/tip rows at 1600×900 and guide upgrades at
  1280×720.
- `docs/integration/hud_inspect.md` — summary of the wired guide sections.

## Public API

Both functions return `Array[Dictionary]` in the existing section shape
`{id, title, rows: [{label, value, detail, cost}], note}` with optional
`chips: Array[String]` and optional row `tone`. Section ids are `guide_*` so they
never collide with core sections (`training`, `combat`, `worker_stats`,
`progression`, `relics`, ...).

```gdscript
InspectCharacterGuide.build_unit_guide_sections(
    unit_id: StringName, definition: UnitDefinition, target: Dictionary = {}
) -> Array[Dictionary]

InspectCharacterGuide.build_hero_guide_sections(
    hero_id: StringName, definition: HeroDefinition, target: Dictionary = {}
) -> Array[Dictionary]
```

Null definitions fall back to the registry lookup (`SkirmishContentRegistry` /
`NationHeroCatalog`); if still missing they return `[]`.

## Section catalog

Unit pages (5 sections appended):
| Id | Title | Contents |
|---|---|---|
| `guide_actions` | COMMAND TILES & ACTIONS | Worker: Build · Worker tabs, gather wood/stone/gold/food, Work Field, carry sheep (live key label), help build, move/attack/stop, Specialize tile list, Drill tile rules (60% cost / 70% time), and one **Build tile** row per buildable building (cost, age, prerequisites, role, nation lock) plus building-name chips. Military: orders (Move/Attack/Stop; Move/Stop for 0-damage hulls), auto-attack rule (vision and 1.5× leash), preferred formation, bonus targets, attached abilities (if any), Priest convert profile, Merchant Cog trade income, transport ship cargo/landing rules, Fishing Boat gather, or truthful "no special abilities" row. Chips list the actual tile/action names. |
| `guide_training` | HOW TO GET & TRAIN | Effective cost (honours `cost_override` Worker nation mix), train time, population, host buildings, Age & nation (unique nation text), one host row per training building (build cost/time/age or upgrade source, prerequisite names, role summary), Worker cost rule, and Drill route for land soldiers. |
| `guide_counters` | HOW TO COUNTER IT | Armor profile (full incoming multiplier row), vulnerable tags (all matching `bonus_damage_by_tag` attackers with multipliers), top 5 counter units ranked by combined multiplier (damage type × armor matrix × tag bonus × naval bonus), then base DPS; each row shows total multiplier, effective DPS, breakdown, training host, nation lock and cost; light-infantry note names Archer/Longbowman/Marksman and Crossbowman's Armored Infantry bonus. |
| `guide_counter_tips` | COUNTER PLAY & DEFENCE | Armor & damage, Weak to (top 3 counters), Strong against (outgoing damage matrix + bonus tags + hero aimed shot), Range & speed advice, Worker raid tip, Priest conversion threat/immunity, transport threat, hero-specific rows (skills to play around, focus fire, walls & chokepoints, death recall/relic drop), health technologies, fortification rule (siege-only stone walls/gates), defensive tower stats, hero-mode limits. |
| `guide_upgrades` | HOW TO UPGRADE & IMPROVE | Unlock age; later age perk rows filtered to effects the tech resolver actually applies to this unit; technology rows filtered to applicable keys (health, move speed, train time, gather/build for workers, melee/ranged damage+range by role) plus technologies that unlock the unit; host building in-place upgrade targets; Worker specialization rows (7 specs: bonus, drawback, fee, Worker-tab one-time rule); Worker drill note. Transport ships get base capacity 5 (max 20) and the two transport capacity technologies (+3 / +4) with host/prereqs/cost/time. |

Hero pages (4 sections appended after HERO-RPG's `progression` and `relics`):
| Id | Title | Contents |
|---|---|---|
| `guide_actions` | COMMAND TILES & ACTIONS | Selected hero Hero tab skill tiles (universal Warhorse/Mend Allies/Call Retinue + nation skill) with live hotkey labels, cooldown, target type/radius/cast range and description; Warhorse mount speed/cooldown; aimed ranged or melee profile; Hero mode controls (WASD, sprint ×1.35, mouse look, RMB aim, LMB shoot/strike, T exit) with live key labels; RTS orders + auto-attack; command aura; completed Town Center Hero tab Recall tile with cost. Chips list skill names, Mount / Dismount, Aimed Shot, Hero Mode, Recall Hero. |
| `guide_counters` | HOW TO COUNTER IT | Top 5 unit counters against the hero's armor/tags from `SkirmishHeroRules.build_unit_definition` stats (e.g. heavy armor → blunt Runebreaker/Ironbreaker/War Priest/Monk, magic Archmage). |
| `guide_counter_tips` | COUNTER PLAY & DEFENCE | Armor/damage, Weak to, Strong against (melee + aimed shot), range/speed, skills to play around (cooldowns, retinue cap, sprint/mount), focus fire, walls & chokepoints, death recall cost and relic drop count, health techs, fortifications, towers, hero-mode limits. |
| `guide_upgrades` | HOW TO UPGRADE & IMPROVE | Level & skills row pointing at HERO PROGRESSION (XP source values), command aura with Ancient Crown radius bonus, one row per relic definition (effect summary, temple/map source, pickup radius/channel, slots, drop rule, starting-relic highlight), army technologies resolved through the hero unit role, and recall persistence rule. |

## Data sources and logic

- Definitions/registries: `SkirmishContentRegistry` (units, buildings, techs,
  ages, Worker specializations), `NationHeroCatalog`, `NationRegistry`,
  `InspectContentFormat` (formatting/lookups), `AbilityDefinition` via
  `InspectContentFormat.load_ability`.
- Combat rules: `DamageMatrix` (6 damage × 5 armor table),
  `CounterRules.get_counter_multiplier/get_matched_tags/get_target_tags`,
  `SiegeRules.is_siege_attacker`, `ConversionRules.is_convertible_unit`,
  `AutoAttackRules.LEASH_MULTIPLIER`, `TransportRules` base capacity / max 20.
- Upgrades mirror `SkirmishTechBonuses.resolve_unit_stats`:
  - base keys: `unit_health_multiplier`, `move_speed_multiplier`,
    `train_time_multiplier`;
  - worker: `gather_rate_multiplier` (gather_rate > 0), `build_speed_multiplier`
    (build_power > 0);
  - ranged role / naval with range > 3 m: `ranged_damage_multiplier`,
    `ranged_range_bonus`;
  - infantry/cavalry (and short-range naval): `melee_damage_multiplier`;
  - support/siege/worker attack damage is not advertised as tech-scaled because
    the resolver leaves it unchanged.
  - Ages use `AgeDefinition.get_perk_effects()` filtered through the same keys.
  - Technologies also flagged when `unlocked_units` contains the unit;
    transport techs use `transport_capacity_bonus`.
- Worker/Drill constants read from `SkirmishWorld.DRILL_COST_MULTIPLIER` (0.6)
  and `DRILL_TIME_MULTIPLIER` (0.7); queue/structure rules stay server-owned.
- Hero progression/relic values read from `HeroProgression`, `HeroAbilityTree`,
  `HeroRpgRules`, `HeroRelic` definitions loaded through
  `HeroRpgService.load_relic_definitions()`. HERO's own sections remain the
  source for detailed XP table and owned-relic state.
- Input key labels for carry sheep, stop, hero mode, sprint, aim/attack and hero
  skills come from live `InputMap` events with English fallbacks.

## Overlay readability

- `SectionChips` (`HFlowContainer` of `InspectChip` panels) shows short tile
  names at the top of `guide_actions`; chips use `OVERRUN_NO_TRIMMING` and never
  wrap/truncate incorrectly.
- Tone-tinted rows: `positive` (strong counter units, recommendations), `warning`
  (armor vulnerability, conversion threat), `danger`, `muted`.
- Long pages (Worker 40+ action rows plus 24 build tiles/chips) scroll in the
  existing vertical `ScrollContainer`; no horizontal scroll and no overflow at
  1600×900 or 1280×720 (verified by tests and screenshots).

## Validation

Commands run from `/home/a/test/game` with Godot 4.8
(`SUITES=... godot --headless --path . --script res://tests/run_suites.gd`):

- `tests/unit/test_inspect_character_guide.gd` — 7/7 PASS (worker build
  tiles/specializations/gather/counter/upgrade; Spearman cavalry bonus + archer
  counters + upgrade techs with resolved building names; Knight/Catapult/
  Crossbowman/Transport ship; Priest conversion; hero guide for all 7 heroes;
  determinism; all 69 units + 7 heroes valid non-empty rows; builder page merge
  without duplicate ids; overlay chips/tone/scroll/no-overflow at 1280×720).
- `tests/unit/test_inspect_content_builder.gd` — 9/9 PASS.
- `tests/integration/test_hero_rpg_hud.gd` — 2/2 PASS.
- `tests/integration/test_hud_inspect_menu.gd` — 4/4 PASS (first full run had
  one timing flake in `test_right_click_research_specialize_drill_and_upgrade_tiles_open_inspect`;
  rerunning only that method passed 1/1; assertions for guide headings/chips on
  live HUD inspect were added to the same suite).
- `tools/run_content_validation.gd` — PASSED, 0 errors, 0 warnings (16 info;
  200 .tres files, unit=69, building=40).
- `tests/unit/test_ui_copy_hygiene.gd` (3/3) and
  `tests/unit/test_code_hygiene.gd` (4/4) — run last, all PASS.

Screenshots (`/tmp/opencode/inspect_character_guide/`, harness
`capture_inspect_guide.gd`): `worker_1600x900`, `worker_guide_1600x900`,
`spearman_1600x900`, `spearman_counters_1600x900`, `crossbowman_1600x900`,
`knight_1600x900`, `catapult_1600x900`, `hero_1600x900`, `hero_guide_1600x900`,
`transport_ship_1600x900`, plus 1280×720 for worker, spearman, crossbowman,
hero and transport_ship. Visually checked: chips wrap cleanly, toned counter
rows read clearly, hero page merges HERO progression/relic sections with guide
sections without duplicate headings or overflow.

## Limits / notes

- Transport ship world/UI capacity hook (5 base + tech bonuses) is owned by the
  transport task; the guide displays authored data (`transport_capacity = 5`,
  two techs +3/+4, cap 20) and cargo exclusion rules from
  `TransportRules`/`UnitDefinition`. If the live world still uses its legacy
  generic `SHIP_TRANSPORT_CAPACITY = 4` until that patch lands, in-match
  embark uses 4 slots; the inspect copy describes authored transport data.
- Formation data exists (`preferred_formation`) but no formation toggle is
  wired in the HUD; the guide states this explicitly instead of inventing a
  command.
- Unit `ability_ids` are rendered if authored, but current unit data has none;
  Healer/Monk/War Priest have no implemented healing/aura ability and the guide
  says "Special abilities: None" rather than claiming one.
- Class abilities listed in `HeroDefinition.ability_ids` unlock through
  `HeroAbilityTree`; the four Hero-tab tiles are the universal + nation skills.
- Counter ranking is data-derived; it does not account for player economy,
  micro, or fog.
