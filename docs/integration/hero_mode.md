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
- When a hero dies it is removed and `hero_died(player_id, hero_id)` fires; it stays fallen until
  it is recalled at the player's Town Center for a fee (`can_recall_hero` / `get_hero_recall_cost`
  / `request_recall_hero` in `skirmish_world.gd`; the TC "Hero" recall tile is the UI path). The
  recall is paid from the player's wallet (e.g. gold + food), spawns a fresh entity at the Town
  Center with full health and emits `hero_spawned(player_id, hero)` again. The old free automatic
  20 s respawn is gone; `get_hero_respawn_remaining` remains only as a deprecated `0.0` query.
- Hero mode (default key **T**, `toggle_hero_mode`):
  - Camera swaps from the RTS rig to an over-the-shoulder `HeroCamera`; edge pan and RTS
    selection input are suspended while active and restored (with selection refocus) on exit.
  - `WASD`/arrows move the hero relative to the camera yaw (`camera_pan_*`), `Shift` sprints
    (`hero_sprint`, ×1.35), mouse look rotates yaw/pitch, wheel zooms, hold `RMB` to aim and
    press `LMB` to shoot (ranged heroes) or strike (`hero_attack`, melee cone; a miss shows the
    toast `"No enemy in reach."`), `T` exits, `Esc` exits the mode without opening the pause
    menu. The follow-up camera/ranged UI pass uses an elevated rear camera with foliage
    cut-out and an amber aim reticle (see `docs/integration/hero_ranged_ui.md`).
  - The hero HUD card shows hero name, health bar + `"hp / max"`, and controls
    `"WASD Move  ·  Mouse Look  ·  RMB Aim  ·  LMB Shoot / Strike  ·  Shift Sprint  ·  T Back to RTS"`,
    plus a crosshair and aim/status line. The old bottom-center `HeroModeHint` chip was removed;
    RTS view shows only the paid Town Center recall notice while the hero is dead
    (`RespawnNotice`: `"<hero> has fallen — recall at the Town Center (150 gold, 100 food)"`,
    `"<hero> has fallen — recall at the Town Center (…) — need 50 gold"` when short,
    `"<hero> has fallen — build a Town Center to recall"` without a Town Center, and the plain
    `"<hero> has fallen — recall at the Town Center"` when cost/recall API is unavailable).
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
| `scripts/application/services/skirmish_world.gd` | spawn/paid Town Center recall (`has_fallen_hero`, `get_fallen_hero_id`, `get_hero_recall_cost`, `can_recall_hero`, `request_recall_hero`), `hero_spawned`/`hero_died`, `is_heroes_enabled`, `get_hero_unit`, `request_hero_move_input`, `find_hero_attack_target`, `request_hero_attack`, `get_player_hero_definition` (`get_hero_respawn_remaining` deprecated -> `0.0`) |
| `scripts/presentation/skirmish/hero_third_person_controller.gd` | hero camera, input capture, mode toggle, attack request |
| `scripts/presentation/skirmish/hero_mode_overlay.gd` | hero HUD card, crosshair, aim/status line, paid Town Center recall notice (`RespawnNotice`), toast |
| `scripts/presentation/skirmish/skirmish_match.gd` | creates controller + overlay, wires mode lockdown, pause/Esc/match-end exits, visibility culling uses hero camera while active |
| `scripts/presentation/menus/nation_select.gd` | detail panel notes the starting hero + help bullet |
| `project.godot` | actions `toggle_hero_mode` (T), `hero_sprint` (Shift), `hero_attack` (LMB) |
| `tools/content_validator.gd` | validates `hero_id` on nations and hero definitions |

Simulation stays server-authoritative: the controller only sends inputs
(`request_hero_move_input`, `request_hero_attack`); clamping, facing, target selection,
cooldowns, damage, recall cost/eligibility and Town Center recall are resolved inside `SkirmishWorld`.

## Tests

- `tests/unit/test_nation_heroes.gd`, `tests/integration/test_nation_select.gd` (nation info).
- `tests/integration/test_nation_hero_world.gd` (8 tests): opt-in default, per-nation hero spawn +
  spawn events, zero pop/nation bonus, move input clamping/sprint/look facing, aim-cone attack
  through damage pipeline, fog vision (15 m Huntmaster, hidden enemies not targetable), death →
  paid Town Center recall, RTS orders still work.
- `tests/integration/test_hero_mode.gd` (10 tests, real `skirmish_match.tscn`): nation heroes
  without the removed `HeroModeHint` chip, T toggle camera/input lockdown/overlay text/Esc, WASD
  relative to camera + mouselook + sprint, ranged aim + LMB fire/strike/toast, death auto-exit +
  `RespawnNotice` recall notice (no countdown / no auto-respawn) + paid TC recall hides notice +
  re-enter and controls, recall notice cost / missing-resource / missing-Town-Center variants via
  stub worlds, fallback without the recall API, pause menu exits hero mode and restores.
- `tests/integration/test_hero_camera.gd` (8) + `tests/unit/test_hero_ranged_rules.gd` (11).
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
