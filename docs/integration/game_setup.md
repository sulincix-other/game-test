# Game Setup (pre-match rules, map size + seed + map type)

Status: menu/state side **implemented and tested**; `skirmish_match.gd` wiring is
**documented below but not applied** (file owned by the RALLY agent).

## What changed

- **Map type / archetype selection** (added after the initial setup work):
  - `MatchSetupState.map_type_id` (default `&"mainland"`, sanitized through
    the registry) is the single pending map-generation type; `GameSetup`,
    `NationSelect`, `MapSelect` and `resolve_match_plan()` all read/write it.
  - New full-screen **Map Select** page (`scenes/menus/map_select.tscn`,
    `scripts/presentation/menus/map_select.gd`, `class_name MapSelect`) lists
    every `MapArchetypeRegistry` id as a rich card with procedural
    `MapPreview` schematic, Turkish type name, description and tag chips.
    Click / Enter selects and returns to Game Setup; Back / Esc cancels.
  - `GameSetup` gained a `HARİTA TÜRÜ` card (`Body/LeftColumn/MapTypeCard`):
    mini preview, name, tags, description and `Harita Seç` button opening
    `map_select`. `MATCH SUMMARY` and the Nation Select header summary now
    include `Harita Türü: <label>`; the Nation Select start status line also
    names the chosen type.
  - `scripts/infrastructure/map_type_catalog.gd` (`class_name MapTypeCatalog`)
    is a lazy adapter over `MapArchetypeRegistry` that keeps the menus and
    `MatchSetupState` parsing/falling back to `mainland` if the domain registry
    is unavailable.
  - `scripts/presentation/menus/map_preview.gd` (`class_name MapPreview`)
    draws the schematic from the registry preview dictionary with defensive
    validation (missing/malformed keys fall back to one generic landmass).
- **Nation Select** (`scenes/menus/nation_select.tscn`,
  `scripts/presentation/menus/nation_select.gd`,
  `scripts/presentation/menus/match_setup_bar.gd`) header now holds the
  pending match setup instead of the old match-rule chips:
  - `Game Setup` button (`%GameSetupButton`) opens the dedicated page.
  - `MAP SIZE` chips `2P / 4P / 6P / 8P / HUGE` (`MapSizePreset.get_short_label`).
  - `SEED` field (`%SeedInput`, empty = `Random`, placeholder `Random`) +
    `Roll` button (`%SeedRollButton`, draws a concrete positive seed now).
  - Read-only summary line (`%SetupSummaryLabel`): `Harita Türü: <label>  ·
    Fog of War: On  ·  Explored start: Off  ·  Auto-attack: On`.
- **New Game Setup page** (`scenes/menus/game_setup.tscn`,
  `scripts/presentation/menus/game_setup.gd`, `class_name GameSetup`):
  - `MATCH RULES` card: `Fog of War`, `Map starts explored`, `Auto-attack`
    toggles with one-line helpers. Saved immediately to `GameSettings`.
  - `BATTLEFIELD` card: full map size buttons (`MapSizePreset.get_label`),
    description with capacity/resource yield, seed field + `Random` + `Roll`,
    inline validation message.
  - `HARİTA TÜRÜ` card (left column, under `MATCH RULES`): mini
    `MapPreview`, `%MapTypeName`, `%MapTypeTagsRow`, `%MapTypeDescription` and
    `%MapTypeButton` (`Harita Seç`) opening `map_select.tscn`.
  - `MATCH SUMMARY` card mirroring the pending setup (size, map type, seed,
    rules).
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
| Map archetype (`mainland/ponds/island/sea/oasis`) | `MatchSetupState.map_type_id` (via `MapTypeCatalog`) | `mainland` (`MapArchetypeRegistry.DEFAULT_ID`) | process memory | match start |
| Map / match seed (`0` = Random) | `MatchSetupState.random_seed` | `0` | process memory | rolled once at Start |

`GameSettings` still has exactly 14 keys and `get_match_options()` still returns
exactly the three validated booleans (`MATCH_OPTION_KEYS` unchanged).

### Snapshot semantics

1. Nation Select `press_start()` calls
   `MatchSetupState.configure(player_choice, enemy_choice, get_map_seed(), get_map_size_id(), {}, get_map_type_id())`
   (empty options -> copies `GameSettings.get_match_options()`) followed by
   `MatchSetupState.resolve_and_store()`.
2. `resolve_and_store()` resolves Random nations, rolls a fresh positive seed
   (1..`MatchRoster.MAX_SEED`) when the seed is `0`, keeps the chosen map size and
   freezes the three rule booleans into `MatchSetupState.match_options_snapshot`.
3. `MatchSetupState.consume()` in the match scene returns
   `{player_nation_id, enemy_nation_id, player_rolled, enemy_rolled, had_setup,
   seed, map_size_id, map_type_id, options}` and clears the pending flag, but
   **keeps** the resolved nations, `seed`, `map_size_id`, `map_type_id` and the
   frozen options snapshot.
   Changing rules/map size/seed in the menus after Start therefore does not
   alter the running match, and a `reload_current_scene()` restart re-reads the
   same seed/size/options.
4. Only the next Start (`configure` + `resolve_and_store`) snapshots new rules.
   A standalone match scene (no pending setup) gets `had_setup: false`,
   `seed: 0`, `map_size_id: &"duel"`, `map_type_id: &"mainland"` and freezes the current `GameSettings`
   rules on first `consume()`.

## APIs

### `MatchSetupState` (`scripts/infrastructure/match_setup_state.gd`)

- `configure(p_player_choice, p_enemy_choice, p_seed = 0, p_map_size = &"", p_options = {}, p_map_type = &"")`
  - empty `p_map_size` / `p_map_type` keep the stored values; `p_options`
    empty snapshots `GameSettings.get_match_options()`; seed `< 0` -> `0`,
    `> MAX_SEED` clamps. 4/5-argument callers stay compatible (map type keeps
    its stored value).
- `sanitize_seed(p_seed) -> int`, `sanitize_options(p_options) -> Dictionary`,
  `sanitize_map_type(p_map_type) -> StringName` (delegates to
  `MapTypeCatalog.normalize`, i.e. `MapArchetypeRegistry.normalize`).
- `resolve_match_plan(p_size_id = &"", p_seed = 0, p_options = {}, p_map_type_id = &"") -> Dictionary`
  - pure, never mutates state; returns `{size_id, seed, options, map_type_id}`
    with `seed` always a concrete `1..MAX_SEED` (0 draws a fresh seed) and
    `map_type_id` normalized. The 3-argument form returns the registry default
    map type (`mainland`).
- `resolve_and_store(rng_seed = 0) -> Dictionary` and `consume() -> Dictionary`
  carry `map_size_id`, `map_type_id`, `options` (snapshot survives `consume()`
  and restart).
- `get_map_type_id() -> StringName`, `get_map_type_label() -> String`,
  `set_map_type(map_type_id) -> bool` (unknown id -> `false`, state kept).
- `DEFAULT_MAP_TYPE: StringName = &"mainland"`.
- `resolve_random_seed() -> int`
- `get_map_size_id() -> StringName`, `set_map_size(size_id) -> bool`
  (unknown id -> `false`, state kept)
- `get_map_seed() -> int`, `set_map_seed(p_seed) -> bool`
  (`0` = Random; out of range -> `false`, state kept)
- `get_match_options_snapshot() -> Dictionary` (defensive copy; falls back to
  current `GameSettings` options without freezing when no snapshot exists).
- `reset()` clears choices/nations/seed/flags/map size/map type/snapshot.

### `GameSetup` page (`scripts/presentation/menus/game_setup.gd`)

Signals: `back_requested()`, `map_select_requested()`,
`navigation_requested(scene_path)`, `option_changed(key, value)`,
`map_size_changed(size_id)`, `seed_changed(seed)`. `get_summary_text()` starts
with `Harita Türü: <label>` followed by the three rule flags.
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
- `get_map_type_button() -> Button`, `get_map_type_preview() -> MapPreview`,
  `get_map_type_name_text() -> String`, `press_map_type_select() -> bool`
  (emits `map_select_requested` + navigates to `res://scenes/menus/map_select.tscn`)
- `press_back() -> bool`, `refresh_setup() -> void` (also redraws the map type
  card from `MatchSetupState.get_map_type_id()`)
- `static compute_canvas_fit(viewport_size) -> Dictionary`
- Built rows: `Row_<key>`, `Toggle_<key>`, `MapSize_<id>`; scene nodes
  `%OptionsColumn`, `%MapSizeRow`, `%MapSizeDescription`, `%SeedInput`,
  `%SeedRandomButton`, `%SeedRollButton`, `%SeedErrorLabel`, `%SummaryLabel`,
  `%MapTypePreview`, `%MapTypeName`, `%MapTypeTagsRow`, `%MapTypeDescription`,
  `%MapTypeButton`, `%BackButton`; cards under
  `Body/LeftColumn/{RulesCard,MapTypeCard}` and
  `Body/RightColumn/{BattlefieldCard,SummaryCard}`.

### `MapSelect` page (`scripts/presentation/menus/map_select.gd`)

Full-screen picker reachable from Game Setup (`SCENE_GAME_SETUP`). Signals:
`back_requested()`, `selection_made(map_type_id)`,
`navigation_requested(scene_path)`; `navigation_enabled: bool = true`.

- `get_card_ids() -> Array[StringName]` (registry order),
  `get_card_count() -> int`, `get_card(map_type_id) -> Button`,
  `get_card_preview(map_type_id) -> MapPreview`
- `get_selected_type_id() -> StringName`, `get_back_button() -> Button`,
  `get_title_text() / get_subtitle_text() / get_footer_hint_text() -> String`
- `select_type(map_type_id) -> bool` / `press_card(map_type_id) -> bool`:
  writes `MatchSetupState.set_map_type`, emits `selection_made`, navigates back
  to Game Setup; unknown ids return `false` without emitting.
- `press_back() -> bool`: emits `back_requested` and navigates to Game Setup
  without touching `MatchSetupState`.
- `refresh_cards() -> void`, `static compute_canvas_fit(viewport_size) -> Dictionary`.
- Cards: `Card_<id>` buttons (toggle mode, Enter/Space activates) containing a
  `MapPreview`, `Title`, `SelectedBadge` (`SEÇİLİ`), optional `Tags` chips and
  `Description`; grid columns adapt to the archetype count (1-3 -> N, 4 -> 2,
  5-6 -> 3, 7+ -> 4) and scroll if rows exceed the body.

### `MapPreview` (`scripts/presentation/menus/map_preview.gd`)

`extends Control`; custom `_draw()` schematic (no 3D/textures, headless-safe):
deep-water background, water bodies, land islands/mainland, river polyline,
ponds and accent frame/compass. `set_preview(preview: Dictionary)`,
`set_preview_for_type(map_type_id)`, `get_model() -> Dictionary`,
`static build_draw_model(preview) -> Dictionary`. Small water circles
(`radius <= 0.42`) render as ponds on top of land; larger ones render behind
land. Missing/malformed keys (wrong types, centers/radii out of range, river
with <2 points) are ignored or clamped; an empty preview falls back to a single
generic landmass (`has_data = false`).

### `MapTypeCatalog` (`scripts/infrastructure/map_type_catalog.gd`)

Lazy adapter that loads `res://scripts/domain/maps/map_archetype_registry.gd`
on first use and delegates `get_ids`, `normalize`, `get_label`,
`get_description`, `get_tags`, `get_preview`, `has_registry`. If the registry
is missing or does not compile it falls back to a single `mainland` entry
(`MapTypeCatalog.FALLBACK_ID`) so the menus and `MatchSetupState` never fail.
The domain registry remains the single source of truth for archetype content.

### `MatchSetupBar` (`scripts/presentation/menus/match_setup_bar.gd`)

Controller behind the Nation Select header (`RefCounted`, built in
`_ensure_refs`): `configure(scene_root) -> bool`, `get_game_setup_button()`,
`get_summary_text()`, `get_map_type_label()`, `get_map_size_button(size_id)`, `get_map_size_ids()`,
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
		nation_setup.get("options", {}) as Dictionary,
		nation_setup.get("map_type_id", &"") as StringName
	)
	_match_options = (match_plan["options"] as Dictionary).duplicate(true)
	var match_size_id: StringName = match_plan["size_id"] as StringName
	var match_type_id: StringName = match_plan["map_type_id"] as StringName
	var match_seed: int = int(match_plan["seed"])
	# Standalone / direct scene loads (no menu setup) keep the authored
	# TestValley layout; menu-started matches, non-duel sizes or a non-default
	# map type rebuild the map from the plan.
	if (
		bool(nation_setup.get("had_setup", false))
		or match_size_id != &"duel"
		or match_type_id != MapArchetypeRegistry.DEFAULT_ID
	):
		var match_definition: MapDefinition = MapGenerator.generate_for_match(
			match_seed, match_size_id, 2, _map.definition, match_type_id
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
  an unknown size to `duel`, an unknown map type to `mainland` and clamps the
  seed. Passing `nation_setup["map_type_id"]` as the 4th argument is what
  forwards the Map Select choice; omitting it keeps backward-compatible
  `mainland` behavior.
- `MapGenerator.generate_for_match(seed, size_id, player_count, base, map_type_id)`
  (5th argument added by the OPEN-MAP agent; default `&""` -> `mainland`) builds
  the island/ponds/sea/etc. layout. The rebuilt `MapDefinition` carries
  `map_type_id`.
- Rebuilding happens before `_world.configure(...)` / `_hud.configure(...)` and
  before `_setup_providers()` / `_configure_minimap()`, so every consumer sees
  the generated definition. Camera bounds/focus are re-applied because lines
  73-74 ran before the rebuild.
- `_map_title_with_seed()` (~line 753) already reads
  `_map.definition.terrain_seed`, so the HUD map name and pause subtitle
  (~line 477) pick up the generated seed automatically once the map is rebuilt.
- The extra `or` branches let a direct 4P/6P/8P/HUGE or non-default map-type
  request (CLI/Phase 3) generate even without `had_setup`. Note: an authored
  `duel` + `mainland` + no-setup load still keeps TestValley exactly as before.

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
  `MapGenerator.generate_for_match(match_seed, roster.size_id, roster.get_player_count(), _map.definition, match_type_id)`
  and use `roster.size_id` / `roster.seed` plus the plan's `map_type_id`; keep
  `roster` on `SkirmishMatch` so restart/seed changes re-configure with the same
  slots.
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
- `NationSelect.press_start()` snapshots map size + map type + seed + rules; a
  match that never went through Nation Select gets standalone defaults
  (`duel`, `mainland`, random seed, current `GameSettings` rules frozen on first
  consume).
- `MapSelect` writes `MatchSetupState.map_type_id`; reopening `GameSetup` or
  `NationSelect` rebuilds from state (`refresh_setup()` / `_ensure_refs`), so
  the new type label, preview, tags, description, summary and start status all
  match. Adding a new archetype only requires registering it in
  `MapArchetypeRegistry` — no menu code changes.

## Tests

- `tests/unit/test_match_setup_state.gd`: map size/seed setters and
  sanitization, rule snapshot freeze across `consume()`/restart, snapshot
  isolation, `resolve_match_plan` purity + `MapGenerator.generate_for_match`
  determinism, standalone defaults; map type defaults/validation, 4/5/6-arg
  `configure` compatibility, `resolve_match_plan` 3-arg backward compatibility
  + `map_type_id`, `consume()`/restart/reset map type semantics (all ids are
  read from `MapTypeCatalog`, never hard-coded).
- `tests/unit/test_game_settings.gd`: unchanged contract (14 keys, 3 match
  options).
- `tests/unit/test_settings_menu.gd`: overlay has no match-rule rows/toggles,
  `press_setting` refuses them, Game tab fits without scrolling, overlay Reset
  leaves match rules untouched while resetting its own keys.
- `tests/integration/test_nation_select.gd`: header setup controls (Game Setup
  button, map size chips, seed field + Roll, read-only summary leading with
  `Harita Türü`), Start carries size/map type/seed/snapshot and names the type in
  the status line, layout at 1600x900 and 1280x720.
- `tests/integration/test_game_setup_page.gd`: real clicks on toggles, map size
  and Roll/Random, persistence to disk, seed validation/error clearing, rule
  snapshot isolation, Back/Esc navigation, cross-screen mirroring with Nation
  Select, map type card/summary, layout at 1600x900 and 1280x720 (including
  `LeftColumn/MapTypeCard` inside the body, above the footer, no clipping).
- `tests/integration/test_map_select.gd` (NEW): registry-driven card count and
  order, titles/tags/descriptions/selected badge, `MapPreview` draw pipeline
  with valid, empty and malformed payloads (real `_draw()` frames + model
  fallback/clamping), real-click and Enter selection writing
  `MatchSetupState`, unknown-id rejection, Back button/Esc cancel without
  state change, Game Setup `Harita Seç` opening `map_select` + reflecting the
  choice in mini preview/name/description/summary, Nation Select summary/status
  mirroring and Start carrying `map_type_id`, layouts at 1600x900 and 1280x720.
- Rendered screenshots: `/tmp/opencode/map_select/` (`map_select_*`,
  `map_select_island_*`, `game_setup_*`, `nation_select_*` at 1600x900 and
  1280x720); earlier setup-only shots remain in `/tmp/opencode/game_setup/`.

### Test isolation note (for the lead)

`test_integrated_command_menu.gd` (non-owned) leaves `root.content_scale_size`
at `Vector2i(0, 0)` (it restores `root.size = 1600x900` only), so a later
layout test in the same process sees a `1.0` stretch instead of `0.8` at
1280x720. `test_nation_select.gd`, `test_game_setup_page.gd` and
`test_map_select.gd` now defensively save, reset to the project base
(1600x900 `canvas_items` / `expand` / `fractional`) in `before_each` and
`_spawn_*`, and restore in `after_each`. Suggested cleanup in the non-owned
test (after its `root.size = Vector2i(1600, 900)` reset, ~line 247):

```gdscript
	root.content_scale_size = Vector2i(1600, 900)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
```

## Known limitations

- `skirmish_match.gd` is not wired yet (see section above): until RALLY applies
  it, starting a match still loads the static TestValley definition, does not
  generate the chosen map archetype and does not forward fog / auto-attack
  rules from the snapshot to `SkirmishWorld`. The map type label/summary does
  update everywhere in the menus and in the start status line today.
- `MapPreview` is an approximate schematic (circles/polyline from the registry
  preview dictionary), not a tile-accurate render of the generated terrain; it
  updates automatically when archetype preview data changes.
- Larger archetype lists scroll inside the Map Select body; no pagination.
- Local skirmish remains 2-player (roster is Phase 3); larger map sizes only
  change the generated map, not the number of active camps.
- Map size, map type and seed are runtime-only (not persisted across app
  restarts); match-rule toggles persist in `GameSettings`.
- `MapTypeCatalog` caches the registry lookup for the process lifetime; it is
  an adapter for menus/state only and does not replace `MapArchetypeRegistry`
  as the domain source of truth.
