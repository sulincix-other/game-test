# Game Setup (pre-match rules, map size + seed)

Status: menu/state side **implemented and tested**; `skirmish_match.gd` wiring is
**documented below but not applied** (file owned by the RALLY agent).

## What changed

- **Nation Select** (`scenes/menus/nation_select.tscn`,
  `scripts/presentation/menus/nation_select.gd`,
  `scripts/presentation/menus/match_setup_bar.gd`) header now holds the
  pending match setup instead of the old match-rule chips:
  - `Game Setup` button (`%GameSetupButton`) opens the dedicated page.
  - `MAP SIZE` chips `2P / 4P / 6P / 8P / HUGE` (`MapSizePreset.get_short_label`).
  - `SEED` field (`%SeedInput`, empty = `Random`, placeholder `Random`) +
    `Roll` button (`%SeedRollButton`, draws a concrete positive seed now).
  - Read-only summary line (`%SetupSummaryLabel`) of the three match rules:
    `Fog of War: On  ·  Explored start: Off  ·  Auto-attack: On`.
- **New Game Setup page** (`scenes/menus/game_setup.tscn`,
  `scripts/presentation/menus/game_setup.gd`, `class_name GameSetup`):
  - `MATCH RULES` card: `Fog of War`, `Map starts explored`, `Auto-attack`
    toggles with one-line helpers. Saved immediately to `GameSettings`.
  - `BATTLEFIELD` card: full map size buttons (`MapSizePreset.get_label`),
    description with capacity/resource yield, seed field + `Random` + `Roll`,
    inline validation message.
  - `MATCH SUMMARY` card mirroring the pending setup.
  - Footer `Back to Nation Select` (and `Esc`) returns to nation select.
- **Settings overlay** (`scripts/presentation/ui/settings_overlay.gd`,
  `scenes/ui/settings_overlay.tscn`) no longer exposes the match rules.
  `MATCH RULES` group, helper strings and the three keys were removed from the
  overlay's `TOGGLE_KEYS` / `GAME_GROUPS`; `press_setting(&"fog_of_war_enabled")`
  returns `false` and `get_setting_control(<match key>)` returns `null`.
  `Reset defaults` only resets overlay-managed keys and leaves the three match
  rules untouched (the full `GameSettings.reset_defaults()` still resets them).

## State ownership

| Setting | Owner | Default | Persisted | Applied |
|---|---|---|---|---|
| `fog_of_war_enabled` | `GameSettings` (key #1 of 14) | `true` | `user://settings.cfg` | snapshotted at Start |
| `fog_start_explored` | `GameSettings` | `false` | `user://settings.cfg` | snapshotted at Start |
| `auto_attack_enabled` | `GameSettings` | `true` | `user://settings.cfg` | snapshotted at Start |
| Map size (`duel/four/six/eight/huge`) | `MatchSetupState.map_size_id` | `duel` | process memory | match start |
| Map / match seed (`0` = Random) | `MatchSetupState.random_seed` | `0` | process memory | rolled once at Start |

`GameSettings` still has exactly 14 keys and `get_match_options()` still returns
exactly the three validated booleans (`MATCH_OPTION_KEYS` unchanged).

### Snapshot semantics

1. Nation Select `press_start()` calls
   `MatchSetupState.configure(player_choice, enemy_choice, get_map_seed(), get_map_size_id())`
   (no explicit options -> copies `GameSettings.get_match_options()`) followed by
   `MatchSetupState.resolve_and_store()`.
2. `resolve_and_store()` resolves Random nations, rolls a fresh positive seed
   (1..`MatchRoster.MAX_SEED`) when the seed is `0`, keeps the chosen map size and
   freezes the three rule booleans into `MatchSetupState.match_options_snapshot`.
3. `MatchSetupState.consume()` in the match scene returns
   `{player_nation_id, enemy_nation_id, player_rolled, enemy_rolled, had_setup,
   seed, map_size_id, options}` and clears the pending flag, but **keeps** the
   resolved nations, `seed`, `map_size_id` and the frozen options snapshot.
   Changing rules/map size/seed in the menus after Start therefore does not
   alter the running match, and a `reload_current_scene()` restart re-reads the
   same seed/size/options.
4. Only the next Start (`configure` + `resolve_and_store`) snapshots new rules.
   A standalone match scene (no pending setup) gets `had_setup: false`,
   `seed: 0`, `map_size_id: &"duel"` and freezes the current `GameSettings`
   rules on first `consume()`.

## APIs

### `MatchSetupState` (`scripts/infrastructure/match_setup_state.gd`)

- `configure(p_player_choice, p_enemy_choice, p_seed = 0, p_map_size = &"", p_options = {})`
  - empty `p_map_size` keeps the stored size; `p_options` empty snapshots
    `GameSettings.get_match_options()`; seed `< 0` -> `0`, `> MAX_SEED` clamps.
- `sanitize_seed(p_seed) -> int`, `sanitize_options(p_options) -> Dictionary`
- `resolve_match_plan(p_size_id = &"", p_seed = 0, p_options = {}) -> Dictionary`
  - pure, never mutates state; returns `{size_id, seed, options}` with `seed`
    always a concrete `1..MAX_SEED` (0 draws a fresh seed).
- `resolve_and_store(rng_seed = 0) -> Dictionary` adds `map_size_id`, `options`;
  `consume() -> Dictionary` adds `map_size_id`, `options`.
- `resolve_random_seed() -> int`
- `get_map_size_id() -> StringName`, `set_map_size(size_id) -> bool`
  (unknown id -> `false`, state kept)
- `get_map_seed() -> int`, `set_map_seed(p_seed) -> bool`
  (`0` = Random; out of range -> `false`, state kept)
- `get_match_options_snapshot() -> Dictionary` (defensive copy; falls back to
  current `GameSettings` options without freezing when no snapshot exists).
- `reset()` clears choices/nations/seed/flags/map size/snapshot.

### `GameSetup` page (`scripts/presentation/menus/game_setup.gd`)

Signals: `back_requested()`, `navigation_requested(scene_path)`,
`option_changed(key, value)`, `map_size_changed(size_id)`, `seed_changed(seed)`.
`navigation_enabled: bool = true` — tests set `false` so navigation only emits.

- `get_option_toggle(key) -> Button`, `get_option_keys() -> Array[StringName]`,
  `press_option(key) -> bool` (writes `GameSettings`, saves, emits)
- `get_map_size_button(size_id) -> Button`, `get_map_size_ids()`,
  `press_map_size(size_id) -> bool`
- `get_seed_input() -> LineEdit`, `get_seed_random_button() -> Button`,
  `get_seed_roll_button() -> Button`
- `commit_seed_text(text) -> bool` (empty / `Random` -> 0, else `1..2147483647`;
  invalid leaves state untouched, fills `%SeedErrorLabel` and outlines the field)
- `press_seed_random() -> bool` (seed 0), `press_seed_roll() -> bool` (concrete seed)
- `get_seed_error_text() -> String`, `get_summary_text() -> String`,
  `get_map_size_description_text() -> String`
- `press_back() -> bool`, `refresh_setup() -> void`
- `static compute_canvas_fit(viewport_size) -> Dictionary`
- Built rows: `Row_<key>`, `Toggle_<key>`, `MapSize_<id>`; scene nodes
  `%OptionsColumn`, `%MapSizeRow`, `%MapSizeDescription`, `%SeedInput`,
  `%SeedRandomButton`, `%SeedRollButton`, `%SeedErrorLabel`, `%SummaryLabel`,
  `%BackButton`.

### `MatchSetupBar` (`scripts/presentation/menus/match_setup_bar.gd`)

Controller behind the Nation Select header (`RefCounted`, built in
`_ensure_refs`): `configure(scene_root) -> bool`, `get_game_setup_button()`,
`get_summary_text()`, `get_map_size_button(size_id)`, `get_map_size_ids()`,
`press_map_size(size_id)`, `get_seed_input()`, `get_seed_roll_button()`,
`commit_seed_text(text)`, `press_seed_roll()`, `refresh()`, `refresh_summary()`,
`static parse_seed_text(text) -> Dictionary`. Signals: `game_setup_requested()`,
`map_size_changed(size_id)`, `seed_changed(seed)`.

`NationSelect` re-exports the same methods (`get_game_setup_button`,
`press_game_setup`, `get_map_size_button`, `press_map_size`, `get_seed_input`,
`get_seed_roll_button`, `commit_seed_text`, `press_seed_roll`,
`get_setup_summary_text`, `refresh_setup_summary`) plus signal
`game_setup_requested()` and `const SCENE_GAME_SETUP`. Invalid seed text reverts
the field to the stored seed with an error outline/tooltip.

## Wiring `skirmish_match.gd` (for the RALLY agent — NOT applied here)

`skirmish_match.gd` is owned by another agent; the menu/state side is ready and
the exact minimal wiring is below. Line numbers refer to `skirmish_match.gd` at
the time of writing; anchor on the quoted code, not the numbers.

### 1. Field (near `_enemy_nation_id`, ~line 62)

```gdscript
var _match_options: Dictionary = {}
```

### 2. `_ready()`: after `var nation_setup: Dictionary = MatchSetupState.consume()`
### (~line 139) and before `_hud.set_map_name(...)` (~line 142)

```gdscript
	var match_plan: Dictionary = MatchSetupState.resolve_match_plan(
		nation_setup.get("map_size_id", &"duel") as StringName,
		int(nation_setup.get("seed", 0)),
		nation_setup.get("options", {}) as Dictionary
	)
	_match_options = (match_plan["options"] as Dictionary).duplicate(true)
	var match_size_id: StringName = match_plan["size_id"] as StringName
	var match_seed: int = int(match_plan["seed"])
	# Standalone / direct scene loads (no menu setup) keep the authored
	# TestValley layout; menu-started matches and any non-duel size rebuild.
	if bool(nation_setup.get("had_setup", false)) or match_size_id != &"duel":
		var match_definition: MapDefinition = MapGenerator.generate_for_match(
			match_seed, match_size_id, 2, _map.definition
		)
		_map.rebuild_for_definition(match_definition)
		_camera_rig.configure_bounds(_map.get_playable_bounds())
		_camera_rig.set_focus_immediate(_map.get_spawn_position())
```

Why this works:

- `nation_setup["had_setup"]`, `seed`, `map_size_id`, `options` all come from
  `MatchSetupState.consume()`. A menu Start already rolled `seed` to a concrete
  `1..MAX_SEED`, so a fixed seed reproduces the same terrain and a Random seed
  stays stable across `request_restart()` (`reload_current_scene()` calls
  `consume()` again and gets the stored values back).
- `resolve_match_plan` is pure and idempotent for `seed > 0`; it also normalizes
  an unknown size to `duel` and clamps the seed.
- Rebuilding happens before `_world.configure(...)` / `_hud.configure(...)` and
  before `_setup_providers()` / `_configure_minimap()`, so every consumer sees
  the generated definition. Camera bounds/focus are re-applied because lines
  73-74 ran before the rebuild.
- `_map_title_with_seed()` (~line 753) already reads
  `_map.definition.terrain_seed`, so the HUD map name and pause subtitle
  (~line 477) pick up the generated seed automatically once the map is rebuilt.
- The `or match_size_id != &"duel"` branch lets a direct 4P/6P/8P/HUGE request
  (CLI/Phase 3) generate even without `had_setup`.

### 3. `_ready()`: backend start (~lines 152-158)

```gdscript
	_backend_ready = _world != null and _world.has_method("configure") and _world.has_method("start_match")
	if _backend_ready:
		_connect_world_signals()
		if _world.has_method("set_match_options"):
			# Hero mode stays on; configure() below merges _match_options on top.
			_world.call("set_match_options", {"heroes_enabled": true})
		_world.call("configure", _map, {1: _player_nation_id, 2: _enemy_nation_id}, _match_options)
		_world.call("start_match")
```

`SkirmishWorld.set_match_options()` merges only known bool keys
(`auto_attack_enabled`, `fog_of_war_enabled`, `fog_start_explored`,
`heroes_enabled`), so passing the 3-key `_match_options` to `configure()` keeps
`heroes_enabled: true` set on the line before. Alternatively merge explicitly:
`_match_options.merged({"heroes_enabled": true}, true)`. The world receives the
Start-time snapshot, so toggling rules on Game Setup mid-match (or any later
`GameSettings` write) cannot alter a running battle; in-match code must read
`_match_options` / `world.get_match_options()`, never `GameSettings`, for these
three rules.

### 4. Optional: map size in the HUD title

Per `docs/integration/map_sizes_rosters.md` (Phase 3 hand-off, lines 243-244):

```gdscript
func _map_title_with_seed() -> String:
	var base: String = _map_name()
	if _map != null and _map.definition != null:
		var size_id: StringName = MapSizePreset.normalize(_map.definition.map_size_id)
		if _map.definition.terrain_seed > 0:
			return "%s · %s · Seed %d" % [base, MapSizePreset.get_label(size_id), _map.definition.terrain_seed]
		return "%s · %s" % [base, MapSizePreset.get_label(size_id)]
	return base
```

### 5. Phase 3 roster (when `MatchRoster` lands)

- Pass the authoritative roster as the 4th argument:
  `world.call("configure", _map, nations, _match_options, roster)`.
- Pass `roster.get_player_count()` (instead of `2`) to
  `MapGenerator.generate_for_match(match_seed, roster.size_id, roster.get_player_count(), _map.definition)`
  and use `roster.size_id` / `roster.seed` as the plan; keep `roster` on
  `SkirmishMatch` so restart/seed changes re-configure with the same slots.
- Until then the local skirmish stays 2-player: choosing 4P/6P/8P/HUGE today
  generates a larger map with capacity/spawn data, but only spawn points 0/1
  are used by the 2-player world.

### 6. Other consumers

- `SettingsOverlay` no longer shows or resets the three match-rule keys
  (`press_setting` returns `false` for them; overlay `Reset defaults` skips
  `GameSettings.MATCH_OPTION_KEYS`). `GameSettings.reset_defaults()` (explicit
  full reset API) still restores their defaults.
- `MatchSetupBar` and `GameSetup` share the same `MatchSetupState` fields, so
  edits made on either screen are mirrored on the other. `NationSelect._ready`
  refreshes everything from state, so returning from Game Setup always shows the
  latest values.
- `NationSelect.press_start()` snapshots map size + seed + rules; a match that
  never went through Nation Select gets standalone defaults
  (`duel`, random seed, current `GameSettings` rules frozen on first consume).

## Tests

- `tests/unit/test_match_setup_state.gd`: map size/seed setters and
  sanitization, rule snapshot freeze across `consume()`/restart, snapshot
  isolation, `resolve_match_plan` purity + `MapGenerator.generate_for_match`
  determinism, standalone defaults.
- `tests/unit/test_game_settings.gd`: unchanged contract (14 keys, 3 match
  options).
- `tests/unit/test_settings_menu.gd`: overlay has no match-rule rows/toggles,
  `press_setting` refuses them, Game tab fits without scrolling, overlay Reset
  leaves match rules untouched while resetting its own keys.
- `tests/integration/test_nation_select.gd`: header setup controls (Game Setup
  button, map size chips, seed field + Roll, read-only summary), Start carries
  size/seed/snapshot, layout at 1600x900 and 1280x720.
- `tests/integration/test_game_setup_page.gd`: real clicks on toggles, map size
  and Roll/Random, persistence to disk, seed validation/error clearing, rule
  snapshot isolation, Back/Esc navigation, cross-screen mirroring with Nation
  Select, layout at 1600x900 and 1280x720.
- Rendered screenshots: `/tmp/opencode/game_setup/` (`nation_select_*`,
  `game_setup_*`, `settings_overlay_*` at 1600x900 and 1280x720).

## Known limitations

- `skirmish_match.gd` is not wired yet (see section above): until RALLY applies
  it, starting a match still loads the static TestValley definition and does not
  forward fog / auto-attack rules from the snapshot to `SkirmishWorld`.
- Local skirmish remains 2-player (roster is Phase 3); larger map sizes only
  change the generated map, not the number of active camps.
- Map size and seed are runtime-only (not persisted across app restarts);
  match-rule toggles persist in `GameSettings`.
