> **Superseded partially (current contract: `combat_only_victory.md`):** territory
> wins/sudden death were removed — matches are won/lost only by combat
> elimination/Town Center destruction; capture-site count = map player capacity / 2
> (2→1, 4→2, 6→3, 8→4; 4 authored sites incl. Gold Pass) instead of always 3.

# Territory Capture, Elapsed Clock, Score and Sudden-Death Victory (P0-04)

> **Update (unlimited matches):** matches no longer have a time limit. The
> elapsed clock is kept for duration/statistics only; `match_time_limit_seconds`
> is always coerced to `0.0` (unlimited sentinel), `time_remaining()` always
> returns `0.0`, and timer warnings never fire. See `docs/integration/unlimited_matches.md`.
> Sections below describing a time limit/timer warning are historical.

Status: implemented server-side core + data + tests (2026-12-27). Presentation wiring
(HUD panel, result overlay text, AI site contest) is documented below as pending snippets
for the owning agents/lead; none of those files were edited here.

## Files

- `scripts/domain/content/capture_site_definition.gd` — `CaptureSiteDefinition` (BaseResource).
- `scripts/domain/territory/territory_rules.gd` — pure capture/contest/decay/score rules.
- `scripts/domain/territory/territory_victory_rules.gd` — pure elapsed-clock/score-target/sudden-death rules (no time limit).
- `scripts/domain/territory/territory_placement.gd` — deterministic site placement from bounds/spawns.
- `scripts/domain/territory/capture_site_registry.gd` — trusted site registry (`CAPTURE_SITE_FILES`).
- `scripts/application/services/territory_service.gd` — `TerritoryService` (world tick, signals, income/score).
- `data/territory/*.tres` — 3 authored sites.
- `scripts/application/services/skirmish_world.gd` — integrated tick, getters, signals, result dict, legacy-safe options.
- `scripts/infrastructure/game_settings.gd` — non-persisted territory option defaults only.
- `tests/unit/test_territory_rules.gd`, `tests/integration/test_territory_world.gd`.
- Unrelated small fix in `skirmish_world.gd` (see "Animal spawn clearance"): hero worlds push sheep/wild animals clear of spawns.

## Data table (`data/territory`)

| Site id | File | Name | Radius | Capture s | Policy | Score/s | Income / interval | Order |
|---|---|---|---|---|---|---|---|---|
| `site.crossroads` | `crossroads.tres` | Crossroads | 5.0 m | 8.0 | hold (decay 0) | 1.5 | 15 gold / 10 s | 0 (centre) |
| `site.river_ford` | `river_ford.tres` | River Ford | 4.5 m | 9.0 | decay 0.12/s | 1.0 | 15 food / 10 s | 1 (+perp flank) |
| `site.old_watch` | `old_watch.tres` | Old Watch | 4.5 m | 10.0 | hold (decay 0) | 1.0 | 20 wood / 10 s | 2 (-perp flank) |

All definitions have `progress_decay_per_second = 0.15–0.20`, `max_capturers = 4` (Old Watch 3).
Every definition validates via `CaptureSiteDefinition.validate()`; `CaptureSiteRegistry.validate_all()` is empty.

## Rules (authoritative, pure domain)

**Eligibility & team buckets**
- A capturer is any living land unit (`SkirmishUnitEntity`, naval ships excluded) owned by a non-eliminated active player inside the site cylinder (`planar_distance <= capture_radius`, Y ignored).
- Workers and heroes count like any other land unit (no worker penalty).
- Presence is grouped by **team** (`world.get_player_team`): allies share progress, allies never contest each other; two or more hostile teams inside are a contest.

**Capture progress**
- Per site state: `owner_team`, `capturing_team`, `progress` (0..1), `contested`.
- A team's effective presence is `min(unit_count, max_capturers)`. One unit captures a neutral site in `capture_seconds`; each extra counted unit adds the same rate linearly (2 units = half time, capped at `max_capturers`).
- Exactly one team inside:
  - If it is the current owner: ownership never flips; any unfinished hostile progress decays at `progress_decay_per_second` and the capturing team clears at 0.
  - If it is not the owner: `capturing_team` claims the bar (rival progress resets to 0), progress advances; at `progress >= 1` the site owner becomes that team, progress/capturing reset to 0, and `capture_site_owner_changed(site_id, new_owner, new_owner)` fires.
- Nobody inside: unfinished progress decays at `progress_decay_per_second`; capturing team clears at 0.
- **Contested** (>= 2 hostile teams inside): no team gains progress. Policy `hold` freezes progress; policy `decay` loses `contested_decay_per_second` per second toward 0 (capturing team clears at 0). Owner never changes while contested.
- Ownership only ever changes through a completed capture (`TerritoryRules.step_site`).

**Score and income**
- Each site owned by a living team accrues `score_per_second * delta` into the team total (shared by all players on the team). Scores are floats; `match_score_changed(team_id, score)` fires when a team's floored score changes.
- Each owned site with income pays `wood/gold/food_per_interval` every `income_interval` seconds to **every** non-eliminated active player of the owning team (fractional time accumulates per site; multiple intervals caught up on large deltas). Paid via `ResourceInventory.add` so existing `resources_changed`/`gold_changed`/`food_changed` signals fire. Eliminated owners stop scoring/earning but keep ownership until captured.

**Match clock and victory precedence (unlimited matches)**
- Matches have **no time limit** and never end on elapsed time. `TerritoryService.tick(delta)` (called from `SkirmishWorld.advance(delta)` after unit movement and before towers/AI) accumulates elapsed seconds for duration/statistics only. `SkirmishWorld.get_match_elapsed_seconds()` also tracks elapsed time when territory is disabled.
- Elimination / Town Center destruction (existing checks) runs first and ends the match with reason `&"town_center_destroyed"` (legacy no-roster TC kill; roster last-team-standing elimination).
- Otherwise, per tick:
  1. **Score target**: if a single living team has the strictly highest score and `score >= score_target` → wins, reason `&"score_target"`. If the top score is tied at/above target → enter sudden death.
  2. **Sudden death**: the first team to (a) complete a site capture or (b) reach a strict score lead on a later tick wins with reason `&"sudden_death"`. Town-center destruction / elimination still wins first with reason `&"town_center_destroyed"`.
- Eliminated teams (no living player) are ignored as winners.
- Compatibility: `match_time_limit_seconds` / `time_limit_seconds` are always sanitized to `0.0` (`UNLIMITED_TIME_LIMIT`), `get_match_time_remaining()` / `time_remaining()` return `0.0` (unlimited sentinel — never "expired"), `step()` still returns `time_warning=false`/`time_warning_seconds=0.0`, and `time_warning`/`match_time_warning` signals are never emitted. `REASON_TIME_LIMIT` stays listed only so legacy results can still be parsed.
- `_end_match` is guarded by `_match_over`: `match_ended(winner_player_id)` and the territory victory resolution can only happen once. Legacy worlds (territory off) have no sites/scores; their result now carries the tracked `elapsed_seconds`.

**Placement (deterministic, no map edits)**
- Anchors: site 0 = playable-bounds centre; flank sites alternate along the perpendicular of the farthest spawn pair at `0.22 * min(bounds.width, bounds.height)`.
- Each anchor resolves via a fixed radial search (`TerritoryPlacement.SEARCH_RADII` × 12 angles, deterministic order) for the first spot inside bounds (`max(2, radius*0.6)` inset), dry at centre and 4 cardinal samples (`radius*0.5`, world `is_water_position`), >= 9 m from every spawn, >= 2.5 m from resource nodes/buildings and >= 8 m from already placed sites. If no spot exists the site is skipped (never placed on water).
- World calls this in `start_match()` after starting forces/heroes; ground Y comes from the map.

## World API (`SkirmishWorld`, read-only)

Getters:
- `get_capture_sites() -> Array[Dictionary]` — ordered rows `{site_id, definition, position, owner_team, capturing_team, progress, contested}`; empty when territory disabled.
- `get_capture_site(site_id: StringName) -> Dictionary` — one row or `{}`.
- `get_site_owner_team(site_id) -> int` (team id, 0 neutral), `get_site_capture_progress(site_id) -> float` (0..1), `get_site_contested(site_id) -> bool`.
- `get_match_elapsed_seconds() -> float` (live elapsed time, territory on or off), `get_match_time_remaining() -> float` (always `0.0` = unlimited sentinel).
- `get_team_score(team_id: int) -> float`.
- `get_match_result() -> Dictionary` — `{winner_player_id, winner_team_id, reason, elapsed_seconds, team_scores, sudden_death, score_target, time_limit_seconds}`; while running winner 0 / reason `&""`; live reasons are `&"town_center_destroyed"`, `&"score_target"`, `&"sudden_death"` (`&"time_limit"` only appears in legacy results; `time_limit_seconds` is always `0.0`).
- `is_territory_enabled() -> bool`, `is_sudden_death() -> bool`, `get_territory_options() -> Dictionary`.
- `get_match_options()` still returns the exact legacy 4-key bool dict; `get_team_score` takes a **team id** (use `get_player_team(player_id)` for a player).

Signals (world re-emits service signals):
- `capture_site_owner_changed(site_id: StringName, owner_team: int, capturing_team: int)`
- `capture_site_contested_changed(site_id: StringName, contested: bool)`
- `match_score_changed(team_id: int, score: float)`
- `match_time_warning(seconds_remaining: float)` — legacy signal kept for compatibility, never emitted.
- existing `match_ended(winner_player_id: int)` unchanged, emitted exactly once.

## Activation

- World options: `configure(map, nations, options, roster)` / `set_match_options(options)` accept:
  - `"territory_enabled": bool` (default **false** — legacy worlds stay byte-for-byte compatible)
  - `"match_time_limit_seconds": int|float` (compatibility key; any numeric value or legacy alias `"territory_time_limit"` is coerced to `0.0` unlimited)
  - `"score_target": int|float` (sanitized 1..100000, default 600)
  - Invalid types are ignored; out-of-range numbers fall back/clamp via `TerritoryVictoryRules.sanitize_*`.
- `GameSettings` (no new persisted keys; `KEYS`/`DEFAULT_VALUES`/`get_snapshot()` stay at 14):
  - `GameSettings.get_territory_match_options()` → `{"territory_enabled": true, "match_time_limit_seconds": 0, "score_target": 600}` (fresh copy, `const TERRITORY_MATCH_OPTIONS`).
  - `GameSettings.get_match_options(include_territory = false)`: default stays the exact three-key bool dict (existing `test_game_settings`, `test_game_setup_page`, `test_match_setup_state` exact-equality assertions stay green); pass `true` to append the three territory keys.
- **Why default-off + opt-in flag**: `test_game_setup_page.gd` and `test_match_setup_state.gd` assert exact dict equality on the legacy 3-key options, and `MatchSetupState.sanitize_options()` currently drops unknown keys, so the normal skirmish flow needs one small forwarding patch (below) before territory turns on in-game.

## Pending wiring snippets (for lead / owning agents — not applied here)

### (a) HUD territory / timer / score panel — UI-POLISH owns `scripts/presentation/skirmish/skirmish_hud.gd` (+ scene)

Add a small panel (e.g. under the top resource strip) and refresh it from the world API; all values are read-only replicated state.

```gdscript
# skirmish_hud.gd — new members
var _territory_label: Label = null   # add to HUD scene, or reuse existing top-bar label

func _refresh_territory_panel() -> void:
	if _territory_label == null or _world == null or not is_instance_valid(_world):
		return
	if not _world.has_method("is_territory_enabled") or not bool(_world.call("is_territory_enabled")):
		_territory_label.visible = false
		return
	_territory_label.visible = true
	var remaining: float = float(_world.call("get_match_time_remaining"))
	var elapsed: float = float(_world.call("get_match_elapsed_seconds"))
	var clock: String = "SUDDEN DEATH" if bool(_world.call("is_sudden_death")) else "%d:%02d" % [
		int(remaining) / 60, int(remaining) % 60,
	]
	var team_id: int = int(_world.call("get_player_team", local_player_id))
	var score: float = float(_world.call("get_team_score", team_id))
	var target: float = float(_world.call("get_territory_options").get("score_target", 600.0))
	var rows: PackedStringArray = PackedStringArray()
	rows.append("%s  |  Score %d / %d  |  %s" % [
		clock, int(score), int(target), _format_elapsed(elapsed),
	])
	for site: Dictionary in _world.call("get_capture_sites"):
		var definition: CaptureSiteDefinition = site.get("definition") as CaptureSiteDefinition
		var owner_team: int = int(site.get("owner_team", 0))
		var state: String = "Neutral"
		if owner_team > 0:
			state = "Mine" if owner_team == team_id else "Enemy"
		var progress: float = float(site.get("progress", 0.0))
		if bool(site.get("contested", false)):
			state += " (Contested)"
		elif progress > 0.0:
			state += " %d%%" % int(round(progress * 100.0))
		rows.append("%s: %s" % [definition.display_name if definition != null else String(site.get("site_id", "")), state])
	_territory_label.text = "\n".join(rows)
```

Call `_refresh_territory_panel()` from `_process` (throttled to ~4 Hz) and connect once in `configure(world)`:
`capture_site_owner_changed`, `capture_site_contested_changed`, `match_score_changed`, `match_time_warning` (optional toast: `"60 seconds remaining!"`), and `match_ended` (hide/mark final). Suggested strings for UI-POLISH copy rules: no ellipsis; English labels. `get_capture_sites()` rows include `definition.display_name`, `capture_radius`, `capture_seconds`.

### (b) Result overlay reason text — `skirmish_match.gd`

Anchor (inside `_on_world_match_ended`, after `_hud.set_hud_visible(true)`):

```gdscript
	var title: String = SkirmishHudFormat.get_result_title(winner_player_id, LOCAL_PLAYER_ID)
	var message: String = SkirmishHudFormat.get_result_message(winner_player_id, LOCAL_PLAYER_ID)
	var result: Dictionary = _world.get_match_result()
	match result.get("reason", &"") as StringName:
		&"score_target":
			message = "%s  Victory by score target (%d)." % [message, int(float(result.get("score_target", 0.0)))]
		&"time_limit":
			message = "%s  Victory on time (highest score)." % message
		&"sudden_death":
			message = "%s  Victory in sudden death." % message
		&"town_center_destroyed":
			pass
	_hud.show_result(title, message)
```

Optional activation forwarding in `skirmish_match.gd` (anchor: right after `_match_options = (match_plan["options"] as Dictionary).duplicate(true)` at ~line 167), so the normal skirmish launch activates territory with the non-persisted defaults while menus/standalone keep their exact 3-key snapshot:

```gdscript
	_match_options = (match_plan["options"] as Dictionary).duplicate(true)
	var territory_defaults: Dictionary = GameSettings.get_territory_match_options()
	for key: Variant in territory_defaults.keys():
		if not _match_options.has(key):
			_match_options[key] = territory_defaults[key]
```

(Alternative, if SETUP/lead wants per-match territory setup later: teach `MatchSetupState.OPTION_KEYS`/`sanitize_options` to forward `territory_enabled` bool and numeric `match_time_limit_seconds`/`score_target`, updating `test_match_setup_state`/`test_game_setup_page` exact-dict expectations.)

### (c) AI site contest — BALANCE owns `scripts/ai/skirmish_ai_controller.gd`

Anchor: `_run_attack_step()` (line ~396), before/alongside selecting `_pick_attack_target()`. When territory is enabled and the AI has no urgent base defense/assault target, send idle fighters to the nearest non-owned site centre; capture then continues automatically.

```gdscript
func _pick_territory_site_position() -> Vector3:
	if not _world.has_method("is_territory_enabled") or not bool(_world.call("is_territory_enabled")):
		return Vector3.INF
	var own_team: int = _world.get_player_team(_player_id)
	var fighters: Array[SkirmishUnitEntity] = []
	for unit: SkirmishUnitEntity in _world.get_units(_player_id):
		if unit.is_alive() and not unit.is_worker() and not unit.is_naval():
			fighters.append(unit)
	if fighters.is_empty():
		return Vector3.INF
	var centroid: Vector3 = _fighters_centroid([fighters[0].entity_id] as Array[int])
	if fighters.size() > 1:
		centroid = _fighters_centroid(_all_ids(fighters))
	var best: Vector3 = Vector3.INF
	var best_distance: float = INF
	for site: Dictionary in _world.get_capture_sites():
		if int(site.get("owner_team", 0)) == own_team:
			continue
		var pos: Vector3 = site.get("position", Vector3.ZERO) as Vector3
		var distance: float = _planar_distance(centroid, pos)
		if distance < best_distance:
			best_distance = distance
			best = pos
	return best
```

In `_run_attack_step()`: when `commit_fighters` is true and `_pick_attack_target()` returns null (or no hostile is near), call `var site_position: Vector3 = _pick_territory_site_position()`; if `site_position.is_finite()`, `_world.request_move(_player_id, fighters, site_position)` (re-issued when the squad centroid is > 1.0 m from the last ordered site position so it does not spam orders). AI should keep workers out of capture duty unless explicitly desired (rule allows workers, AI snippet uses fighters only).

## Content validator note

`data/territory/*.tres` is registered through `CaptureSiteRegistry.CAPTURE_SITE_FILES` (`const CAPTURE_SITE_FILES = {id: "res://data/territory/..."}`), which the validator auto-discovers; the files are validated with `CaptureSiteDefinition.validate()` and produce no `uncovered_folder` warning. Current result: `Content validation: PASS — Resources: 186 | files: 186 | loaded: 186 | registries: 8 (149 entries) | 0 errors, 0 warnings`.
Optional validator-agent polish (not required for green): add `"territory": "capture_site"` to `FOLDER_KINDS`, `"site_id": "capture_site"` to `ID_FIELD_TO_KIND`, `"site": "capture_site"` to `PREFIX_KINDS` and `"capture_site_definition": "capture_site"` to `SCRIPT_KINDS` so the report shows a `capture_site` kind instead of `unknown`/`site`.

## Animal spawn clearance (extra lead request, same world file)

`tests/integration/test_nation_hero_world.gd::test_hero_attack_targeting_respects_aim_reach_and_damage_pipeline` failed because a sheep spawned ~2.8 m from the Ironvale hero spawn on the current Test Valley layout. Fix in `skirmish_world.gd`:
- `_animal_spawn_position(kind, map_position)` runs for `sheep`/`deer`/`boar` in hero worlds (`is_heroes_enabled()` true): if the authored point is within `ANIMAL_SPAWN_CLEARANCE = 6.5 m` of any active player's spawn or `spawn + HERO_SPAWN_OFFSET`, it searches deterministic rings (12 angles, radii 0..26 m) for dry land inside bounds, >= 6.5 m from those anchors, >= 1.8 m from existing resource nodes; returns `(INF, INF)` (node skipped) if none.
- Legacy non-hero worlds keep the authored animal layout unchanged, which keeps `test_skirmish_world::test_ai_specialization_sequence_is_deterministic` (relies on the nearby sheep/berry opening) and node-count assertions green.

## Tests and exact results

Commands (from `/home/a/test/game`, Godot 4.8):
- Import: `timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --import` → clean (no parse/script errors).
- Validator: `timeout 90 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd` → `PASSED (0 error(s), 0 warning(s))`, 186 resources.
- Targeted suites via `/tmp/opencode/run_suite.gd`: `test_game_settings`, `test_skirmish_world` (33), `test_multiplayer_world` (7), `test_town_center_world`, `test_building_progression`, `test_fog_of_war_world`, `test_nation_hero_world`, `test_sheep_domestication_world`, `test_hero_ranged_attack`, `test_game_setup_page`, `test_match_setup_state`, `test_territory_rules` (16), `test_territory_world` (10) → **146 tests, 0 failed**.
- New unit suite: `test_territory_rules.gd` 16/16 (data/registry validation, neutral capture time, multi-unit cap, contest hold/decay, abandon/rival reset, owner presence, invalid inputs, score/timeout/sudden-death rules, placement).
- New integration suite: `test_territory_world.gd` 10/10 (legacy default off + options/settings contract, deterministic dry-land placement, worker capture + owner change signal, contest hold/decay, score+gold income trickle, score-target win + single end, timeout win, tie→sudden death→score lead & capture win, TC destruction win + no double end, 2v2 team sharing/contest/shared income).
- Hygiene (run last): `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 200 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script /tmp/opencode/run_suite.gd` → **4 tests, 0 failed**, no `SCRIPT ERROR`.

## Passive income condition — owned AND uncontested (2026-12-28)

`TerritoryService._accrue_site_income` now calls `PassiveIncomeRules.is_site_income_active(owner_team,
alive_teams.has(owner_team), state[contested])` before accruing: a site pays its wood/gold/food trickle only while
owned by the player's team, the owning team is alive, and the site is **not contested**. A contested owned site freezes
its `income_accumulator` (no payout while contested; resumes from the same remainder once uncontested). Unowned sites
and eliminated owning teams never pay. Score accrual (`_accrue_site_score`) is unchanged. See
`docs/integration/economy_conditions.md` and `scripts/domain/economy/passive_income_rules.gd`.
Targeted rerun: `test_territory_world.gd` methods `test_owned_site_grants_score_and_income_trickle` and
`test_two_v_two_team_sharing_contest_and_shared_income` both PASS; pure condition matrix covered in
`tests/unit/test_passive_income_rules.gd`.

## Limitations / remaining work

- No site world visuals/minimap markers/HUD panel/AI contest yet (presentation + AI snippets above are pending owners).
- Territory is off unless options include `territory_enabled: true`; normal skirmish launch needs the small forwarding snippet in (b) (or the SETUP-owned `MatchSetupState` extension).
- Sites are skipped when no dry valid spot exists (e.g. ocean-only spawn islands with no reachable land anchor within 26 m); the clock still runs and ties go to sudden death.
- Sites have no physical blockers/claim visuals; units can stand anywhere inside the radius as pure distance checks (Y ignored).
- No per-site save/serialization yet (P2-04) and no network replication of site rows yet (P0-05 will replicate the getter fields/signals).
- Respawn/hero rules unaffected; heroes count as capturers like any land unit.
- Elapsed time is tracked for every live match (territory on or off); territory still does not place sites or score when disabled.
