# Hero skills on the RTS HUD (Hero tab)

User request: "heroy daha fazla ozellik ekle ... ata binebilsin, cevre
birimlere can bassin, askerleri yaninda getirsin, ulusa ozel skiller."
World authority lives in `HeroSkillService` + `SkirmishWorld` delegates
(`get_hero_skills`, `can_use_hero_skill`, `request_hero_skill`,
`is_hero_mounted`, `request_hero_toggle_mount`, signals `hero_skill_used`,
`hero_mount_changed`). This document covers the RTS HUD command-menu Hero tab,
icons, match routing and tests.

## Selection and context

- `SkirmishMatch._build_selection_context` now includes `"entity_id"` for the
  selected primary entity.
- `SkirmishHud._selection_hero_entity_id()` returns the selected id only when
  the world exposes `get_hero_skills`, the context is a single own `unit`
  (not a worker, not multi/enemy), and `get_hero_unit(1).entity_id` matches.
- `_resolve_context()` returns the new `&"hero"` context only when that check
  passes AND `get_hero_skills(1)` returns at least one entry; otherwise the
  selection falls back to the existing `card` (or `worker`) views, so legacy
  worlds, enemy units, non-hero soldiers and empty skill lists keep their old
  behaviour.

## Tabs, tiles and icons

- Tab: `id = &"hero"`, icon `&"action.hero"`, label/tooltip `"Hero"`. It is
  the only tab on the hero context (plus `controls` when help is visible) and
  is active by default.
- Tiles: one per world entry in world order, id
  `"hero_skill:<ability_id>"` (e.g. `hero_skill:ability.warhorse`,
  `hero_skill:ability.mend_allies`, `hero_skill:ability.call_retinue`,
  `hero_skill:ability.dawn_benediction`), `action = &"hero_skill"`,
  `name = display_name` (or `"Dismount"` while mounted for Warhorse),
  `icon_key = entry.icon_key` (fallback `ability_id`), `cost = {}`,
  `meta = {ability_id, tile_id}`, tooltip = display name, description,
  `"Cooldown: Ns"` and state text.
- Detail/status: detail `"Hero Skills"` with summary `"<ready>/<total> skills
  ready"` (+ `" · Mounted"` while mounted); status strip shows the same
  summary with `action.hero`.
- New icons registered in `SkirmishHudIcons.KNOWN_KEYS` with dedicated
  procedural glyphs (routed through `_draw_action`):
  `action.hero` (helm), `ability.warhorse` (horse head), `ability.mend_allies`
  (green heal cross), `ability.call_retinue` (banner + soldiers),
  `ability.dawn_benediction` (sun halo), `ability.sandstorm` (dust vortex),
  `ability.iron_oath` (iron shield), `ability.hawkeye_volley` (bow + arrows).
  `docs/integration/all_3d_icons.md` updated.

## State matrix

| World entry state | Tile | Badge | `state_text` |
|---|---|---|---|
| `ready = true`, active skill | normal, enabled | `""` | `Ready` |
| `ready = true`, Warhorse, not mounted | normal, enabled, name `Warhorse` | `""` | `Click to ride` |
| `ready = true`, Warhorse, mounted | normal, enabled, name `Dismount` | `""` | `Mounted — click to dismount` |
| `cooldown_remaining > 0` | dim, disabled | `Ns` (rounded up, min 1) | `On cooldown — Ns` |
| `ready = false`, no cooldown, reason e.g. `no_targets` | dim, disabled | `""` | `describe_reason(reason)` trimmed of trailing period (e.g. `No targets in range`) |

Cooldowns take precedence over reasons; Warhorse name stays `Dismount` while
mounted even during its post-toggle cooldown. Tile tooltips always repeat the
state text. Ready toggles remain clickable.

## Live refresh

- `SkirmishHud._refresh_hero_skill_tiles_if_changed()` runs from
  `refresh_resource_insights()` (already called every 0.5 s by `_process`).
  It computes a compact signature (ability ids, ready flag, rounded-up
  cooldown seconds, reason, display name, mounted flag) and rebuilds the
  command menu only when it changes, so cooldown seconds tick, tiles
  re-enable when a cooldown ends or targets appear, and no per-frame rebuild
  happens. It also refreshes once when the skill list becomes empty so the
  view falls back to the card.

## HUD API and signals

- `signal hero_skill_requested(ability_id: StringName)`: emitted on tile press.
- `get_hero_skill_active_tab_id() -> StringName`: `&"hero"` while the hero
  context is active and the Hero tab is present, else `&""`.
- `get_hero_skill_tile_ids() -> Array[String]`: tile ids of the current
  `hero_skill` tiles in order (empty outside the Hero tab).
- `get_hero_skill_tile_ability_id(tile_id: String) -> StringName`: ability id
  from tile data or the `hero_skill:` prefix.
- Existing `get_tile_button`, `get_tile_tooltip`, `get_tile_data` work for
  skill tiles.

## Match routing (`scripts/presentation/skirmish/skirmish_match.gd`)

- `_hud.hero_skill_requested` -> `_on_hero_skill_requested(ability_id)`:
  `_world_call(&"request_hero_skill", [LOCAL_PLAYER_ID, ability_id,
  Vector3.ZERO, Vector3.ZERO])`. Zero target/direction lets the world aim
  Hawkeye Volley 8 m ahead of the hero; all other skills are self-centred.
  Success feedback (e.g. `"Warhorse mounted."`, `"Dismounted."`,
  `"Mend Allies restored 35 health to 1 units."`) comes from the world
  `feedback` signal; failures show `SkirmishHudFormat.describe_reason(reason)`
  as error feedback. Every request triggers `_refresh_hud(true)`.
- World signals `hero_skill_used` (local player payload) and
  `hero_mount_changed` (local player) are connected to refresh the HUD; the
  existing `hero_died` / `hero_spawned` handlers do the same for recall.
- `skirmish_hud_format.gd::describe_reason` covers `no_targets`,
  `hero_dead`, `no_hero`, `unknown_skill`, `on_cooldown`, `out_of_range`,
  `match_inactive`, `heroes_disabled`, `eliminated`.

## Tests (exact results)

- `tests/unit/test_hud_hero_skills.gd`: 4 tests, 0 failed.
  - Hero selection -> `&"hero"` context, `[&"hero"]` tabs, four tiles in world
    order, names/actions/icon keys, ready state, tooltips with description +
    cooldown + state, icon keys registered with textures, ability ids decoded,
    pressing each button emits `hero_skill_requested` in order, `action.hero`
    icon registered.
  - Cooldown (7.2 s -> `8s` badge, dim/disabled, state/tooltip) and
    `no_targets` reason; `refresh_resource_insights()` tick refreshes `8s` ->
    `3s` -> ready/enabled with badge cleared and `Ready` text.
  - Warhorse unmounted `Warhorse` / `Click to ride`; mounted -> `Dismount` /
    `Mounted — click to dismount`, tooltip, status `"Mounted"`, toggle stays
    enabled and still emits `ability.warhorse`.
  - Legacy world without API keeps card context/no tabs; enemy hero and
    non-hero own soldier keep card; own worker keeps worker tabs; empty world
    skill list falls back to card with no hero tab id.
- `tests/integration/test_hero_skills_hud.gd` (real `SkirmishMatch` +
  `SkirmishWorld`): 1 test, 0 failed. Selecting the Aurelith Dawnmarshal shows
  the Hero tab with four real world skills (Warhorse, Mend Allies, Call
  Retinue, Dawn Benediction); pressing Warhorse mounts the hero, shows
  `"Warhorse mounted."` toast + combat log line, tile becomes `Dismount` with
  a seconds cooldown badge; advancing the world 11 s and refreshing re-enables
  the tile as `Dismount` / `Mounted — click to dismount`; pressing dismounts
  with `"Dismounted."`; wounding the hero and pressing Mend Allies heals the
  hero, shows success feedback, enters `on_cooldown` in the world and dims the
  tile with an `Ns` badge.
- `tests/unit/test_skirmish_hud_icons.gd`: 7 tests, 0 failed (all known keys
  produce 48x48 textures, action glyphs distinct).
- Unit batch with recall + combat log + HUD suites: 46 tests, 0 failed.
- Integration batch: `test_hero_skills_hud`, `test_hero_recall_hud`,
  `test_enemy_log_filtering`, `test_skirmish_hud_contextual`,
  `test_skirmish_hud_resource_panel`, `test_qa_hud_real_clicks` pass fully;
  `test_integrated_command_menu` (2) and `test_skirmish_hud_pass3b` (3) fail
  only on parallel content drift (age/research/upgrade costs).

## Screenshots (1600x900, `/tmp/opencode/ui_polish/`)

- `hero_skills_hud.png`: hero selected, Hero tab active, four skill tiles
  (Warhorse, Mend Allies with no-targets padlock, Call Retinue, Dawn
  Benediction), detail `"Hero Skills"` / `"3/4 skills ready"`.
- `hero_skills_hud_mounted_cooldown.png`: after Warhorse + wounded-hero Mend
  Allies -> `Dismount` with `2s` badge, `Mend Allies` with `18s` badge, status
  `"2/4 skills ready · Mounted"`, toast `"Mend Allies restored 35 health to 1
  units."`.
- Icon crop checked: dedicated glyphs render (not generic fallback) after
  routing `ability.*` keys through `_draw_action`.
- Harness: `/tmp/opencode/hero_skill_shot.gd` (the earlier combined
  `/tmp/opencode/hero_ui_shots.gd` captured recall shots and a ready-state
  skills shot before stalling on repeated match spawn/free).

## Pending / limitations

- Tile clicks send zero target position/direction; aimed skills rely on the
  world's default aim (Hawkeye Volley 8 m ahead of the hero). Ground-aim UI
  for aimed skills is not part of this slice.
- Hero-mode (third-person) HUD is owned by HERO-CAM; this tab is for the RTS
  command menu.
- Cooldown tiles refresh on the existing 0.5 s HUD tick, so the badge updates
  in ~0.5 s steps rather than every frame.
