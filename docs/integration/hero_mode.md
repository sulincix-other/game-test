# Nation heroes and third-person hero mode

Status: **landed** (lead). Offline skirmish matches start each nation with its own hero.
Pressing **T** toggles a third-person action mode for the local player's hero.

## Player-facing behaviour

- Every active player spawns one hero from their nation (`data/nations/*.tres` → `hero_id`):
  | Nation | Hero | Data |
  |---|---|---|
  | Aurelith Compact | Aurelith Dawnmarshal | `data/heroes/aurelith_dawnmarshal.tres` |
  | Ironvale Clans | Ironvale Warden | `data/heroes/ironvale_warden.tres` |
  | Dunescar | Dunescar Sandblade | `data/heroes/dunescar_sandblade.tres` |
  | Thornwood | Thornwood Huntmaster (15 m vision) | `data/heroes/thornwood_huntmaster.tres` |
- Heroes are spawned next to the player's starting camp (`HERO_SPAWN_OFFSET = Vector3(-3, 0, -2.4)`),
  use zero population and receive the nation's combat bonuses through the normal damage pipeline.
- Heroes remain regular selectable units in RTS view (move/attack orders, selection, fog vision).
- When a hero dies it is removed, `hero_died(player_id, hero_id)` fires, and it respawns at the
  player's spawn after `HERO_RESPAWN_SECONDS = 20.0` seconds (fresh entity, full health,
  `hero_spawned(player_id, hero)` fires again, HUD feedback `"<hero> has returned to the fight."`).
- Hero mode (default key **T**, `toggle_hero_mode`):
  - Camera swaps from the RTS rig to an over-the-shoulder `HeroCamera`; edge pan and RTS
    selection input are suspended while active and restored (with selection refocus) on exit.
  - `WASD`/arrows move the hero relative to the camera yaw (`camera_pan_*`), `Shift` sprints
    (`hero_sprint`, ×1.35), mouse look rotates yaw/pitch, wheel zooms, `LMB` attacks
    (`hero_attack`, 3.4 m aim cone; a miss shows the toast `"No enemy in reach."`),
    `T` exits, `Esc` exits the mode without opening the pause menu.
  - Top-right/bottom hero HUD card shows hero name, health bar + `"hp / max"`, and controls
    `"WASD Move  ·  Mouse Look  ·  LMB Attack  ·  Shift Sprint  ·  T Back to RTS"`, plus a
    crosshair; RTS view shows the hint chip `"T — Hero Mode · <hero name>"` (or the respawn
    countdown `"<hero> has fallen — returning in Ns"`).
  - Leaving hero mode for normal reasons shows `"Returned to RTS view."`.
  - Hero death exits hero mode automatically (`reason = &"hero_lost"`); match end exits it
    (`&"match_over"`); pause/disabled controls exit it (`&"paused"`/`&"disabled"`).
- Match option `heroes_enabled` is opt-in on `SkirmishWorld` (default `false`, legacy worlds keep
  the old 2 workers + 1 militia start and emit no heroes); `SkirmishMatch` enables it.

## Architecture / files

| File | Role |
|---|---|
| `scripts/domain/heroes/nation_hero_catalog.gd` | resolves nation → `HeroDefinition` |
| `scripts/domain/heroes/skirmish_hero_rules.gd` | zero-pop `UnitDefinition` adapter, move/facing/aim helpers, respawn/sprint/reach constants |
| `data/heroes/{aurelith_dawnmarshal,dunescar_sandblade,ironvale_warden,thornwood_huntmaster}.tres` | hero data (`model_key`, `vision_range`) |
| `scripts/domain/content/nation_definition.gd`, `hero_definition.gd` | `hero_id`, `model_key`, `vision_range` |
| `scripts/application/services/skirmish_world.gd` | spawn/respawn, `hero_spawned`/`hero_died`, `is_heroes_enabled`, `get_hero_unit`, `request_hero_move_input`, `find_hero_attack_target`, `request_hero_attack`, `get_hero_respawn_remaining`, `get_player_hero_definition` |
| `scripts/presentation/skirmish/hero_third_person_controller.gd` | hero camera, input capture, mode toggle, attack request |
| `scripts/presentation/skirmish/hero_mode_overlay.gd` | hint chip, hero HUD card, crosshair, toast |
| `scripts/presentation/skirmish/skirmish_match.gd` | creates controller + overlay, wires mode lockdown, pause/Esc/match-end exits, visibility culling uses hero camera while active |
| `scripts/presentation/menus/nation_select.gd` | detail panel notes the starting hero + help bullet |
| `project.godot` | actions `toggle_hero_mode` (T), `hero_sprint` (Shift), `hero_attack` (LMB) |
| `tools/content_validator.gd` | validates `hero_id` on nations and hero definitions |

Simulation stays server-authoritative: the controller only sends inputs
(`request_hero_move_input`, `request_hero_attack`); clamping, facing, target selection,
cooldowns, damage and respawn are resolved inside `SkirmishWorld`.

## Tests

- `tests/unit/test_nation_heroes.gd`, `tests/integration/test_nation_select.gd` (nation info).
- `tests/integration/test_nation_hero_world.gd` (8 tests): opt-in default, per-nation hero spawn +
  spawn events, zero pop/nation bonus, move input clamping/sprint/look facing, aim-cone attack
  through damage pipeline, fog vision (15 m Huntmaster, hidden enemies not targetable), death →
  timer → respawn at base, RTS orders still work.
- `tests/integration/test_hero_mode.gd` (6 tests, real `skirmish_match.tscn`): nation heroes + RTS
  hint, T toggle camera/input lockdown/overlay text/Esc, WASD relative to camera + mouselook +
  sprint, LMB strike/toast, death auto-exit + countdown + respawn + re-enter, pause menu exits
  hero mode and restores.
- Lead verification: `test_nation_hero_world` 8/8, `test_hero_mode` + `test_wall_line_match` 9/9,
  `test_skirmish_match` 23/23, `test_pause_menu` + `test_code_hygiene` green; UI probe
  `/tmp/opencode/probe_hero_ui.gd` PASS.

## Screenshots

`/tmp/opencode/hero_mode/` — `nation_select_1600.png` (hero info), `01_rts_hero_hint.png`,
`02_third_person_start.png`, `03_third_person_look.png`, `04_third_person_walk.png`,
`05_back_to_rts.png` (1600×900, `DISPLAY=:2`).

## Known limitations

- Hero mode is local offline skirmish UI; online dedicated skirmish rooms (Agent N Phase 4) do
  not wire third-person input yet.
- No dedicated hero ability hotkeys beyond the basic strike; hero progression/abilities remain
  domain services only.
- `heroes_enabled` is not exposed on the nation select screen yet.
