# Match-Start Settings (Auto-Attack, Fog of War, Map Starts Explored)

Implements contract §0 of `docs/VISION_FOG_AUTO_ATTACK_CONTRACT.md`. These three
rules are persisted user settings that are chosen **before** a match; changing
them never mutates a match that is already running.

## GameSettings API (`scripts/infrastructure/game_settings.gd`)

New persisted boolean keys (section `[settings]` of `user://settings.cfg`):

| Key | Default | Meaning |
|---|---|---|
| `auto_attack_enabled` | `true` | Idle soldiers engage enemy units within their own vision range. |
| `fog_of_war_enabled` | `true` | Terrain/entities outside vision are hidden; explored ground stays dimmed. |
| `fog_start_explored` | `false` | Whole map starts explored (dimmed) instead of unexplored; enemies still require vision. |

- `KEYS` and `DEFAULT_VALUES` include the three keys; non-bool stored values fall
  back to the defaults above. (Later pass: `KEYS`/`DEFAULT_VALUES` now hold 21
  keys — the original 15 plus six accessibility settings documented in
  `docs/integration/accessibility_settings.md`; `MATCH_OPTION_KEYS` and
  `get_match_options()` remain the four setup-only keys below.)
- `GameSettings.is_toggle_key(key)` returns `true` for all three keys.
- `GameSettings.reset_defaults(path)` restores `true / true / false` and persists.
- `GameSettings.MATCH_OPTION_KEYS` lists the three keys in a stable order.

### `GameSettings.get_match_options() -> Dictionary`

```gdscript
static func get_match_options() -> Dictionary:
	# -> {"auto_attack_enabled": bool, "fog_of_war_enabled": bool, "fog_start_explored": bool}
```

Always returns validated booleans (a fresh dictionary; mutating it does not
change stored settings). It can be called before any explicit load — missing
values fall back to the defaults.

## UI

### Settings overlay (`scripts/presentation/ui/settings_overlay.gd`, `scenes/ui/settings_overlay.tscn`)

- Game tab now uses two columns (`GameColumns` > `GameGroups` + `GameGroupsRight`)
  so all four groups fit 1600×900 (and the scaled 1280×720 window) without
  vertical scrolling or clipping.
- New right-column **MATCH RULES** card with `Toggle_auto_attack_enabled`,
  `Toggle_fog_of_war_enabled`, `Toggle_fog_start_explored`, each with a short
  helper line and a footer note: "Match rules apply when the next match starts."
- Toggles use the existing `press_setting(key)` path: `GameSettings.set_value` →
  `save_settings(GameSettings.get_save_path())` → refresh → `setting_changed`
  emit. Reset defaults and Done/Close behavior are unchanged (reset restores the
  three rules and emits `setting_changed` for changed keys).

### Nation Select (`scripts/presentation/menus/nation_select.gd`, `scenes/menus/nation_select.tscn`)

- Header right side hosts a compact **START SETTINGS · APPLIED NEXT MATCH** box
  with three toggle chips created in code: `StartSetting_auto_attack_enabled`
  ("Auto-attack"), `StartSetting_fog_of_war_enabled` ("Fog of War"),
  `StartSetting_fog_start_explored` ("Map starts explored").
- Chips show `✓` (on, green fill) or `✕` (off, dark fill) plus the short label
  and a helper tooltip. They are loaded from `GameSettings` in `_ready()`.
- Clicking a chip calls `press_start_setting(key)`: flips the stored bool,
  saves to `GameSettings.get_save_path()`, refreshes all chips and emits
  `start_setting_changed(key, value)`.
- Public helpers: `get_start_setting_button(key) -> Button`,
  `get_start_setting_keys() -> Array[StringName]`,
  `press_start_setting(key) -> bool`. Unknown keys return null/false and never
  write settings. Existing nation select signals, selection API and navigation
  are unchanged.

## Wiring note (later pass — NOT done in the settings change)

`SkirmishMatch` must pass the selected rules into the world when it is wired:

```gdscript
var options: Dictionary = GameSettings.get_match_options()
world.configure(_map, nations, options)
# or, if configure only receives map/nations in that pass:
# world.configure(_map, nations)
# world.set_match_options(options)
```

`SkirmishWorld` keeps legacy-neutral defaults (`false / false / false`) when no
options are supplied; `SkirmishMatch` is responsible for supplying
`GameSettings.get_match_options()` so playable skirmishes start with fog ON,
the map unexplored and auto-attack ON. `scripts/presentation/skirmish/skirmish_match.gd`,
HUD files, `skirmish_world.gd` and AI files were intentionally **not** modified
by this settings change (owned by other agents).

## Tests

- `tests/unit/test_game_settings.gd`: keys/defaults, bool sanitization,
  save/load round-trip, invalid file entries, reset defaults,
  `get_match_options()` contract and isolation.
- `tests/unit/test_settings_menu.gd`: MATCH RULES labels/helpers/toggles,
  toggle → GameSettings + emit + persistence, reset refresh, two-column layout
  fits 1600×900 and 1280×720 without scroll/clipping, existing tabs/tests.
- `tests/integration/test_nation_select.gd`: chip defaults/state reflection,
  real click + API toggles update GameSettings, persist to file, emit
  `start_setting_changed`, round-trip reload, unknown keys ignored, chips fit
  header/viewport without overlap/clipping at 1600×900 and 1280×720.
