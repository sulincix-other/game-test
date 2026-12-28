> **Superseded partially (current contract: `combat_only_victory.md`):** unlimited
> matches remain (no time limit), but score-target/sudden-death victory was removed;
> victory is combat-only. `score_target` is kept only as an inert compatibility option.

# Unlimited Matches (no time limit)

Status: implemented. Matches are indefinite: elapsed time never ends a match
and there is no match clock countdown in the HUD, lobby, settings or help copy.

## Semantics

- **Victory is unchanged otherwise:** Town Center destruction / elimination wins
  first (`town_center_destroyed`), then the first living team to strictly reach
  `score_target` wins (`score_target`). If the top score is tied at the target,
  sudden death begins: the first completed site capture or strict score lead
  wins (`sudden_death`).
- **Elapsed time is kept for duration/statistics only:** `TerritoryService`
  accumulates elapsed seconds while territory is enabled and `SkirmishWorld`
  tracks elapsed seconds for every live match (territory on or off). Result
  `elapsed_seconds` / overlay Duration use this value.
- **No timer warning:** `TerritoryVictoryRules.step()` no longer has a time
  limit or warning branch. The `time_warning` / `match_time_warning` signals
  and `time_warning`/`time_warning_seconds` state keys stay for compatibility
  but are always false/`0.0` and never emitted.
- **Legacy reason:** `REASON_TIME_LIMIT` remains in `REASONS` and
  `MatchResultModel` still maps it (`Time limit reached`) so old results can be
  parsed; no live match emits it.

## API contract (0.0 = unlimited sentinel)

- `TerritoryVictoryRules.UNLIMITED_TIME_LIMIT = 0.0`,
  `DEFAULT_TIME_LIMIT_SECONDS = 0.0`,
  `sanitize_time_limit(anything) -> 0.0`, `time_remaining(state) -> 0.0`.
  `make_state()` always stores `time_limit_seconds = 0.0`.
- `TerritoryService`: `get_time_remaining() -> 0.0`,
  `get_time_limit_seconds() -> 0.0`, result includes `time_limit_seconds: 0.0`.
- `SkirmishWorld`: `set_match_options()` coerces numeric
  `match_time_limit_seconds` and legacy alias `territory_time_limit` to `0.0`;
  `get_territory_options()` / `get_match_time_remaining()` report `0.0`;
  `get_match_elapsed_seconds()` returns live elapsed time; non-territory match
  results now include tracked `elapsed_seconds`.
- `GameSettings.TERRITORY_MATCH_OPTIONS` keeps the non-persisted compatibility
  key with value `0` (`{"territory_enabled": true,
  "match_time_limit_seconds": 0, "score_target": 600}`); persisted `KEYS` are
  untouched.
- `NetworkHudWorldRules.get_territory_options()` / `get_match_time_remaining()`
  report `0.0`.
- `RoomRosterSupport`: `OPTION_DEFAULTS["match_time_limit_seconds"] = 0.0`;
  `sanitize_option_patch` still accepts finite numeric
  `match_time_limit_seconds` / `territory_time_limit` but stores `0.0`;
  `public_match_options` always reports `0.0`.
- `SkirmishBridgeSanitizer.sanitize_settings` and
  `RoomRosterSupport.sanitize_option_patch`: time-limit compatibility keys
  accept finite numerics >= 0 (0 or legacy positive) and store `0.0`; negative
  and non-numeric values are rejected; score target still requires a finite
  value `> 0`.
- `SkirmishClientContext.is_valid_match_options`: accepts any finite numeric >= 0
  `match_time_limit_seconds` (0 or legacy positive), still rejects negative,
  non-numeric or non-finite values; unknown keys (including
  `territory_time_limit`) are ignored as before.

## Presentation

- **HUD (`TerritoryHudModel` / `TerritoryHudPanel`):** primary text is
  `Elapsed mm:ss` with secondary `No time limit` (or `SUDDEN DEATH` /
  `Tiebreak · mm:ss elapsed` on a score-tie sudden death). `remaining_seconds`
  stays `0.0` and `remaining_text` is `No time limit`; there is no `00:00`
  countdown fallback. Elapsed time is primary and never styled as an alert.
- **Lobby (`LobbyRosterModel`, `lobby_widgets.gd`, `skirmish_lobby.gd`):** the
  "Match clock" dropdown is gone (`get_widget(&"territory_clock_option")`
  returns `null`); only the score-target selector remains. Territory summary is
  `Capture sites, score target N. No match time limit.`
  `EXTENDED_SETTINGS_KEYS` and `territory_config` requests no longer include
  `match_time_limit_seconds`; helper/tooltip copy mentions the score target.
- **Help Codex:** the victory section row now reads "Unlimited matches and
  sudden death / No match clock" and explains that matches never end on a
  clock and only a tie at the score target triggers sudden death.
- **Result overlay:** still shows Duration from `elapsed_seconds`; legacy
  `time_limit` results keep their historical reason text.

## Files

- `scripts/domain/territory/territory_victory_rules.gd`
- `scripts/application/services/territory_service.gd`
- `scripts/application/services/skirmish_world.gd`
- `scripts/infrastructure/game_settings.gd`
- `scripts/presentation/skirmish/territory_hud_model.gd`
- `scripts/presentation/skirmish/territory_hud_panel.gd`
- `scripts/presentation/skirmish/skirmish_match.gd`
- `scripts/presentation/match/network_hud_world_rules.gd`
- `scripts/networking/skirmish/skirmish_client_context.gd`
- `scripts/networking/dedicated/room_roster_support.gd`
- `scripts/networking/dedicated/skirmish_bridge_sanitizer.gd`
- `scripts/presentation/menus/lobby_roster_model.gd`
- `scripts/presentation/menus/lobby_widgets.gd`
- `scripts/presentation/menus/skirmish_lobby.gd`
- `scripts/presentation/ui/help_content_sections.gd`
- Tests: `tests/unit/test_unlimited_match_rules.gd` plus updated
  territory rules/HUD, territory world, lobby model/UI, room roster settings,
  network sync, HUD flow and help overlay suites.

## Notes / limitations

- Old saved rooms or clients that still send a positive time limit remain
  compatible: the value is accepted and silently coerced to unlimited.
- `match_time_warning` and `time_warning` remain declared so external callers
  do not break, but they never fire.
- Screenshots/docs recorded before this change may still show the old
  countdown; they are historical captures.
