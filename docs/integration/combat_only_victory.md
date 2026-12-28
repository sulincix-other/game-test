# Combat-only victory, map-capacity capture sites, hero trade-offs & hero-cam view limit

Status: verified in working tree (lead edits; targeted suites pass as listed below).
Godot `4.8.stable`.

## 1. Victory is decided by combat only

User request (TR): "oyun kazanma / kaybetme kuralından puana ulaşmayı kaldır. yalnızca savaşarak kazanılıp kaybedilecek."

- `TerritoryVictoryRules.step()` still advances the elapsed match clock
  (unlimited matches; no time limit), but **never** finishes a match from
  score, a score tie/lead, a completed capture, or elapsed time. There is no
  sudden-death state (`sudden_death` is always false).
- `TerritoryService` still tracks site ownership/capture/contest, pays site
  resource income and maintains score as a match statistic. `victory_decided`
  is only ever fired through `SkirmishWorld._end_match` / `mark_finished`.
- Combat elimination (`SkirmishWorld._refresh_eliminations_and_victory` and
  legacy 2-player Town Center destruction) remains the only way to win or
  lose, including resign/disconnect/forfeit endings.
- `score_target`/`match_time_limit_seconds` remain sanitized in settings and
  wire options for backward compatibility, but they no longer affect match
  outcome. The lobby score-target dropdown was removed; the territory HUD
  shows only elapsed time, score and sites ("No time limit · Last team
  standing wins"), never a score target or sudden death.
- Help Codex, Guided Tutorial victory copy and loading tips now state that
  sites grant resources/score but victory comes only from defeating the
  enemy. Legacy result reason strings (`score_target`, `sudden_death`) stay
  parseable for old result snapshots only.

Files: `scripts/domain/territory/territory_victory_rules.gd`,
`scripts/presentation/skirmish/territory_hud_model.gd`,
`territory_hud_panel.gd`, `scripts/presentation/menus/lobby_widgets.gd`,
`skirmish_lobby.gd`, `lobby_roster_model.gd`,
`scripts/presentation/ui/help_content_sections.gd`,
`scripts/domain/onboarding/guided_tutorial_model.gd`,
`scripts/presentation/ui/loading_screen.gd`.

## 2. Capture-site count scales with map player capacity

User request (TR): "ele geçiliren bölge sayısı harita kişi sayısının yarısı
kadar olacak 2 kişilik haritada 1 tane 4te 2 8de 4 gibi"

- `TerritoryPlacement.site_count_for_player_capacity(capacity)` returns
  `max(1, floor(capacity / 2))`: 2 → 1, 4 → 2, 6 → 3, 8 → 4.
- `SkirmishWorld._setup_territory()` reads the active map's
  `get_player_capacity()` (the map layout capacity, not transient lobby seat
  count) and places the first N authored site definitions in order:
  Crossroads → River Ford → Old Watch → Gold Pass.
- Added fourth authored site `data/territory/gold_pass.tres` (5.0 m radius,
  11 s capture, hold policy, 1.5 score/s, 20 gold / 10 s, order 3) so
  8-player/huge maps can place four distinct sites.
- Legacy authored Test Valley/duel (capacity 2) now places only Crossroads;
  generated 4-player maps place Crossroads + River Ford; 8-player maps place
  all four sites. Placement fairness/spacing/dry-land checks remain
  `TerritoryPlacement`'s deterministic contract.

## 3. Hero mount disadvantage and ranged damage buff

User request (TR): "hero ata bindiği zaman dezavantajı olsun. hero ranged
saldırı saldırı hasarını arttır."

- **Mount disadvantage:** Warhorse (`data/abilities/warhorse.tres`) now sets
  `damage_taken_multiplier = 1.25`. While mounted the hero keeps the +45%
  movement speed but takes **+25% incoming damage**. `HeroSkillRules`
  exposes `MOUNTED_DAMAGE_TAKEN_MULTIPLIER = 1.25` and
  `resolve_mount_damage_taken_multiplier()` (falls back to 1.25 if data is
  neutral/invalid; values below 1.0 are never accepted as a defensive bonus).
  `HeroSkillService` applies the multiplier on mount/dismount/reset/death
  through new `SkirmishUnitEntity.set_mount_damage_taken_multiplier()` /
  `get_mount_damage_taken_multiplier()`, and
  `SkirmishWorld._apply_damage_to_entity()` applies it after armor/relic
  reductions to all incoming damage (melee, ranged, abilities). Ability copy
  and the Inspect Mount row document the downside.
- **Ranged damage buff:** all seven authored hero definitions received a
  +30% `ranged_damage` buff (rounded to nearest whole): Knight 26→34,
  Crimson Knight 28→36, Ironvale Warden 16→21, Thornwood Huntmaster 24→31,
  Dunescar Sandblade 18→23, Aurelith Dawnmarshal 19→25, Vanguard 12→16.
  Projectile speed/range/interval/kind and melee damage are unchanged.

## 4. Hero-cam bounded view distance

User request (TR): "herocam modunda yalnızca belli bir uzaklığa kadar alan
gözüksün."

- `HeroThirdPersonController.HERO_VIEW_DISTANCE = 58.0` (`get_view_distance()`)
  and hero camera `far` plane reduced from 400 m to `CAMERA_FAR = 64.0`.
- `VisibilityCullingController` now uses `VIEW_MODE_HERO` bounded visibility:
  entities, forest volumes and `is_position_visible()` hooks beyond
  `HERO_VIEW_DISTANCE` (58 m + sphere radius) from the active hero camera are
  hidden. In hero mode the WorldEnvironment switches to depth fog
  (`FOG_MODE_DEPTH`, begin 30 m, end 54 m, density 1.0, curve 0.85, warm
  horizon haze) so the clipped far edge fades softly; original fog mode,
  density, depth range and color are restored on returning to RTS and the
  authored sun shadow reach restoration is preserved.

## Verification (lead-run, targeted)

- `tests/unit/test_territory_rules.gd` 18/18 PASS (includes
  `site_count_is_half_map_player_capacity`, no-score-victory rules).
- `tests/unit/test_unlimited_match_rules.gd` 4/4 PASS.
- `tests/unit/test_territory_hud_model.gd` 3/3 PASS.
- `tests/unit/test_help_overlay.gd` 9/9 PASS.
- `tests/integration/test_territory_world.gd` 12/12 PASS (2→1 site,
  4→2, 8→4, score never ends match, combat Town-Center finish).
- `tests/integration/test_match_flow_hud.gd` 5/5 PASS (real match live past
  legacy target, combat result text/rematch).
- `tests/unit/test_skirmish_lobby_model.gd` + `tests/integration/test_skirmish_lobby_ui.gd` 10/10 PASS.
- `tests/unit/test_hero_skill_rules.gd` 9/9 PASS.
- `tests/unit/test_hero_ranged_rules.gd` 9/9 PASS.
- `tests/integration/test_hero_skill_hooks_world.gd` 6/6 PASS (mounted damage
  +25% and dismount restore).
- `tests/integration/test_hero_camera.gd` 9/9 PASS (bounded view distance,
  depth fog, far plane, restore).
- `tests/unit/test_inspect_content_builder.gd` 10/10 PASS.
