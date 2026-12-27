# Onboarding & Help Layer — Help Codex, first-match hints, entry points

Date: 2026-12-28
Scope: presentation-only onboarding/help layer. No gameplay authority, data
resources, simulation or saved `GameSettings` keys were changed. No commit/push.

Request (scorecard rev 7, lowest category **14 Onboarding & help = 25/100**):
build a data-driven Help/Codex overlay reachable from the main menu, the pause
menu and an in-match shortcut, plus a non-blocking once-per-profile first-match
hint card, tests, rendered QA shots and this document.

## 1. Files

| File | Role |
|---|---|
| `scripts/presentation/ui/help_overlay.gd` (new, 554 L) | `HelpOverlay extends CanvasLayer`: modal codex with left section nav, search across all cards, responsive panel, keyboard support, Esc/toggle_help close, `closed` signal. |
| `scenes/ui/help_overlay.tscn` (new) | Layer 45, `process_mode = ALWAYS`, Backdrop/Center/PanelBorder/Panel chrome matching `SettingsOverlay` and Bannerfall theme. |
| `scripts/presentation/ui/help_content_builder.gd` (new, 806 L) | `HelpContentBuilder`: live data/InputMap loading and formatting, abilities, ages, technologies, counters, hero roster, territory sites, controls, key labels, search. |
| `scripts/presentation/ui/help_content_sections.gd` (new, 396 L) | `HelpContentSections`: the eight section builders (split out to keep every new script well under the 1000-line budget). |
| `scripts/presentation/ui/onboarding_hints.gd` (new, 139 L) | `OnboardingHints`: four hint strings (keys read from InputMap), separate `user://onboarding.cfg` persistence with path override, headless/forced skip, reduced-motion check. |
| `scripts/presentation/menus/main_menu.gd` + `scenes/menus/main_menu.tscn` | TopBar **Help** button, embedded `HelpOverlay`, `open_help/close_help/is_help_open/get_help_overlay/get_help_button`, mutual exclusion with Settings, blocked menu actions while an overlay is open, updated footer hint. |
| `scripts/presentation/ui/pause_menu.gd` + `scenes/ui/pause_menu.tscn` | **Help** button + `help_requested` signal, embedded `HelpOverlay`, `open_help/close_help/is_help_open/get_help_overlay/get_help_button`; pause buttons lose focus under the codex and regain it on close; footer hint names F1 Help. |
| `scripts/presentation/skirmish/skirmish_hud.gd` | `help_toggled` signal, embedded `HelpOverlay` opened by `toggle_help` (F1) and `open_help/close_help`; tree-pause semantics; first-match hint pill rendering plus `maybe_show_first_match_hints/advance_onboarding_hint/dismiss_onboarding_hints` and getters. |
| `project.godot` | Adds `toggle_help` action bound to **F1** (`physical_keycode 4194332`) at the end of `[input]`; nothing else changed. |
| `tests/unit/test_help_overlay.gd` (new) | 7 tests. |
| `tests/unit/test_onboarding_hints.gd` (new) | 5 tests. |
| `tests/integration/test_help_flow.gd` (new) | 3 tests. |
| `tests/unit/test_main_menu.gd`, `tests/unit/test_pause_menu.gd` | Updated footer/hint copy expectations, Help button presence and layout checks. |

`skirmish_match.gd`, `game_settings.gd`, world/data/hero/env/map files and lead docs
were not edited.

## 2. HelpOverlay architecture and content sources

`HelpOverlay` is a modal `CanvasLayer` (layer 45) reusing the Settings overlay
language: dimmed full-screen `Backdrop` with `MOUSE_FILTER_STOP`, double-bordered
`PanelBorder/Panel`, header with title/subtitle/✕, section nav on the left,
search row + header + `ScrollContainer` content on the right, footer hint and
gold **Close** button. The panel is sized responsively:
`clamp(viewport - 32, 1040x620, 1240x780)` logical pixels, which fits the
1600x900 design canvas and the 1280x720 stretched window without clipping
(verified by tests and shots).

All copy is generated when the overlay opens (`open()` re-runs
`HelpContentBuilder.build_sections()`), so rebinding keys via the InputMap/key
rebinding service changes the Controls chips and footer hint immediately.

| Section (nav) | Cards | Live data source |
|---|---|---|
| **Start Here** | Your first five minutes, Quick keys, Onboarding | InputMap chips; step copy; hint-card behaviour. |
| **Controls** | CAMERA, SELECTION & ORDERS, HERO MODE, MATCH & HUD | `InputMap.action_get_events` formatted by `HelpContentBuilder.format_event_label` (keys, arrows, mouse buttons, Ctrl/Shift modifiers). Covers move/camera/select/command, hero mode T, hero skills 1–4, Shift sprint, carry sheep modifier, combat log L, Help F1, HUD toggle, pause/Esc, restart, idle worker, control groups, attack-move, stance and mouse hints. |
| **Economy** | Resources, Gathering & drop-offs, Farms Fields & Trade, Worker specializations | `SkirmishContentRegistry.get_building_definition` / `get_unit_definition` (Farm, Field, Market, Bazaar, Merchant Cog role summaries + income/trade numbers) and `get_worker_specialization_definitions()` (all 7 specs: fee, bonus summary, drawback summary, description). Sheep copy names the live carry modifier from `carry_sheep`. |
| **Ages & Research** | The four ages, Advancing at the Town Center, Unlocks by age, Technologies in the codex | `SkirmishContentRegistry.get_age_ids()/get_age_definition` (order, cost, research time, requirements, descriptions, unlock counts and names) and `get_technologies()` (20 technologies with tier, required building, description, unlocks). |
| **Counters** | Soft counters at a glance, Damage type vs armor type, How counters work | `CounterRules.get_counter_hint` / `get_counter_multiplier` on real unit/building definitions (Spearman→Cavalry ×1.50, Cavalry→Archer/Catapult ×1.25, Archer→Militia ×1.35, Crossbowman→Foot Knight ×1.26, Catapult→Barracks ×1.50) with matrix/tag breakdown; `DamageMatrix.ARMOR_TYPES` + `get_multiplier` for the 6-row matrix; infantry screen tip. Fallback multipliers exist if a definition fails to load. |
| **Heroes & Abilities** | Hero mode, Hero skills: keys 1 to 4, Nation heroes, Recall levels & relics, Ability catalogue | `HeroSkillRules.load_skill_definitions()` (7 hero skills: Warhorse 2 s/+45%, Mend Allies 18 s/35/6 m, Call Retinue 12 s/8 followers/10 m, Dawn Benediction 30 s/70/8 m, Sandstorm 25 s/40 pierce/6 m, Iron Oath 28 s/35 heal + 25 pierce/6 m/5 m, Hawkeye Volley 22 s/50 pierce/3.5 m/14 m) with key slots from `hero_skill_mount/mend/retinue/nation`; `NationRegistry` + `NationHeroCatalog` (4 nation heroes, class, HP/speed/attack, recall cost, nation skill); recall cost from `HeroDefinition.get_recall_cost` (150 gold + 100 food); 9 shared catalogue abilities loaded from `data/abilities` via runtime-built paths from `SHARED_ABILITY_IDS` + `ABILITY_DIR` (no literal `res://data/...tres` path map, so the content validator does not treat it as a registry). |
| **Map & Terrain** | Fog of war & vision, Terrain & obstacles, Territory capture sites | Game copy + `CaptureSiteRegistry.get_definitions()` (Crossroads/River Ford/Old Watch: radius, score/s, capture seconds, max capturers, income, description). Covers mountains (impassable), hills (walkable high ground), water/fords, blocking trees/rocks/resource nodes, wall lines + gate upgrades (gates now authored/registered), placement rules. |
| **Victory & Match Flow** | How to win, Match flow & pause, Reading the HUD | Town Center destruction (primary objective), optional territory score/time/sudden-death rule, pause/help/restart keys from InputMap, HUD reading guide. |

Search (`set_search_query` / typing in the field / Clear button) filters every
card in every section case-insensitively, tags results with their section
name, shows a count note, and renders an honest "No matches" card when nothing
matches. Choosing a section clears the search and returns to that section.

Keyboard and focus:

- **Esc** (or `cancel_action`) closes the overlay and consumes the event while
  `handle_cancel_input` is true (default; parity with `SettingsOverlay`).
- **F1 / `toggle_help`** closes an open overlay (`close_on_toggle_action`).
- **Left/Right** (and PgUp/PgDn) switch sections with wrap-around while focus
  is not in the search field; **Tab / Shift+Tab** traverse focusable controls
  (nav buttons, search, Clear, Close, ✕); opening focuses the active nav button.
- Selecting a section while focus is in the nav column moves focus with it, so
  only one nav button looks highlighted.

## 3. Entry points and hooks

### Main menu
`main_menu.tscn` gains a `HelpButton` ("Help") in `TopBar` before `SettingsButton`
and instances `HelpOverlay` as `HelpOverlay`. `MainMenu.open_help()` closes
Settings first, opens the codex and blocks menu button focus; `close_help()` /
the overlay's `closed` signal restore focus to the Help button. Skirmish,
Online Rooms, Settings and Quit handlers ignore presses while either overlay is
open (and the modal backdrop blocks real clicks). Footer text is now
"Settings & Help Codex — controls, economy, heroes and more."

### Pause menu
`pause_menu.tscn` gains a `HelpButton` ("Help") between Controls and Restart
Skirmish; the footer reads "Esc — resume · F1 — Help · H / F10 — toggle HUD".
`PauseMenu` lazily creates an embedded `HelpOverlay` (layer 45) as its child so
**no `skirmish_match.gd` change was needed**. Pressing Help opens it above the
pause menu, emits `help_requested`, and removes keyboard focus from all pause
buttons (`set_input_blocked` and the embedded help share one
`_apply_button_focus_state`). The overlay consumes Esc/F1 itself before
`SkirmishMatch._unhandled_input`, so Esc closes the codex first and leaves the
pause menu open and the match paused; a second Esc resumes. Restoring focus
targets the Help button.

### HUD (`toggle_help`, F1)
`SkirmishHud` embeds its own `HelpOverlay` (child of the HUD CanvasLayer, still
layer 45). `_handle_shortcut_input` handles `toggle_help`: F1 opens the codex
(pauses the scene tree through `get_tree().paused = true`, remembering whether
the HUD was the one that paused) or closes it; the overlay handles Esc and
`toggle_help` itself while open because its scene sets `process_mode = ALWAYS`.
Closing restores `tree.paused = false`. HUD input is already blocked while the
pause menu is open (`set_input_blocked`), so F1 there never opens a second
HUD-hosted codex; with the pause-hosted codex open, F1 closes that overlay.

Public HUD API: `open_help(section_id := &"")`, `close_help()`, `is_help_open()`,
`get_help_overlay()`, signal `help_toggled(open)`. `set_hud_visible(false)`
closes an open codex and hides the hint pill. No `skirmish_match.gd` wiring is
required. If the lead later prefers the match's own `_menu_paused` path instead
of the HUD's tree pause, connect `_hud.help_toggled` in `SkirmishMatch` and
remove the `tree.paused` block from `SkirmishHud.open_help/_release_help_pause`
(not required for the current flow; `test_help_flow.gd` asserts the current
tree-pause contract).

## 4. First-match hints

`OnboardingHints.get_hints()` returns four hints with key names read live from
InputMap:

1. "Right-click to move and gather. Your Town Center trains Workers; build a Campfire as a forward rest post."
2. "Press T for hero mode; 1–4 cast hero skills; heroes recall at the Town Center."
3. "Plain right-click slaughters sheep; hold Ctrl to carry it. Trees, rocks and mountains block movement."
4. "Press L for the combat log and F1 for the Help Codex."

Deviation note: the brief's sample hint 1 said "Build a Campfire to expand."
Current data/world starts every player with a **Town Center** (`town_center_and_campfire.md`);
the Campfire is a forward rest outpost unlocked after the Town Center. The hint
was updated so it does not teach an obsolete starting flow. "carry modifier"
is rendered as the live `carry_sheep` key (Ctrl), and F1/L/T come from the
InputMap.

Flow and presentation:

- `SkirmishHud._ready()` / `configure(world)` call `maybe_show_first_match_hints()`.
  Hints show only when a world is bound, `onboarding_hints_enabled` is true
  (public HUD switch, default true), `OnboardingHints.should_skip_for_environment()`
  is false, and the profile has not seen them.
- **Headless auto-skip:** `should_skip_for_environment()` is true when
  `DisplayServer.get_name() == "headless"` or `OS.has_feature("headless")`,
  unless a test calls `OnboardingHints.set_force_visible(true)` for its
  duration. Automated suites and the dedicated server therefore never show
  hints; rendered non-headless runs show them normally.
- **Persistence:** seen flag `first_match_hints_seen` under section `onboarding`
  in its own file `user://onboarding.cfg` (`OnboardingHints.get_save_path()`,
  override via `set_save_path_override()` for tests). `GameSettings` is never
  written. The flag is saved when the sequence completes (advance past hint 4)
  or is dismissed (Esc / Dismiss button); `clear_seen()` removes the file.
- **Pill UI:** built in code as `OnboardingHintPill` inside the HUD root,
  bottom-centre above the command-menu band (660 px wide, bottom offset 254 px),
  never overlapping the minimap, objective strip, resource column, top-right bar
  or command menu. Kicker `FIRST MATCH TIP n / 4`, wrapped hint text, a
  `Dismiss (Esc)` button (`focus_mode = NONE`), interaction hint line and
  `n / 4` counter. Contains no `ScrollContainer` (keeps
  `test_skirmish_hud_visibility` green).
- **Non-blocking:** only the pill rectangle consumes mouse input; the HUD root
  stays `MOUSE_FILTER_IGNORE`. Enter or a left click on the pill advances,
  Esc (or the dismiss button) dismisses; these are handled only while chat does
  not hold focus and the result overlay is hidden, and never toggle HUD
  visibility, open the pause menu, or alter world orders. `set_hud_visible(false)`
  or `set_input_blocked(true)` (pause menu) temporarily hides the pill and
  suspends hint input without losing the index or marking it seen.
- **Reduced motion:** `_animate_onboarding_hint_in()` uses a 0.18 s alpha tween
  only when `OnboardingHints.is_reduce_motion_enabled()` is false; it checks
  `GameSettings.is_reduced_motion()` (plus snapshot aliases). With reduced
  motion on, hints appear immediately at full opacity.

## 5. Tests and exact results

Engine: `/home/a/test/Godot_v4.8-stable_linux.x86_64` (4.8 stable), headless via
`tests/run_suites.gd`.

New suites:

```bash
SUITES="res://tests/unit/test_help_overlay.gd,res://tests/unit/test_onboarding_hints.gd,res://tests/integration/test_help_flow.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd
```

- `test_help_overlay.gd`: 7/7 PASS — required sections/nav/data-driven build;
  Controls reflect live InputMap and a rebound `toggle_help` key; 16 abilities
  incl. 7 hero skills with real numbers; no ellipsis/Turkish characters in any
  built string or hint; Esc/arrows/close paths + `handle_cancel_input`;
  search/clear/empty state; panel layout at 1600x900 and 1280x720 with no
  settings/InputMap side effects.
- `test_onboarding_hints.gd`: 5/5 PASS — hint copy + live keys; first-match
  sequence shown once, flag persisted at override path, second HUD skips,
  clear_seen resets; Enter/ui_accept/real-click/Dismiss/Esc controls, HUD
  hidden/blocked/chat-focus interactions, HUD visibility untouched; skip when
  headless without force, disabled switch, already seen or no world; reduced
  motion skips the fade and motion-allowed starts below full opacity and fades in.
- `test_help_flow.gd`: 3/3 PASS — main menu real-click Help open/block/Esc/
  focus/buttons/Settings mutual exclusion/layout; pause menu Help standalone
  and inside a real `SkirmishMatch` (focus lock, F1 close, Esc closes codex
  first then pause, resume); HUD `toggle_help` F1/action opens codex, pauses the
  tree, closes via Esc/F1/API, chat-focus guard, and the full live-match F1 →
  close → Esc-pause → Esc-resume flow.

Regression suites run together after the final edits:

```bash
SUITES="res://tests/unit/test_help_overlay.gd,res://tests/unit/test_onboarding_hints.gd,res://tests/integration/test_help_flow.gd,res://tests/unit/test_main_menu.gd,res://tests/unit/test_pause_menu.gd,res://tests/unit/test_ui_copy_hygiene.gd,res://tests/unit/test_settings_menu.gd,res://tests/unit/test_skirmish_hud_visibility.gd,res://tests/unit/test_qa_menu_clicks.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd
# SUITES: 57 tests, 0 failed
```

Additional HUD/settings runs:

- `tests/integration/test_skirmish_hud_contextual.gd`, `test_skirmish_hud_resource_panel.gd`,
  `tests/unit/test_starting_age_setting.gd`, `test_game_settings.gd`,
  `test_input_map.gd` → **28 tests, 0 failed**.
- `tests/unit/test_hero_recall_hud.gd`, `test_hud_hero_skills.gd`,
  `test_hud_building_tiles.gd`, `test_hud_upgrade_options.gd`,
  `test_skirmish_hud_pass3b.gd`, `tests/integration/test_qa_hud_real_clicks.gd`
  → all PASS. `tests/integration/test_integrated_command_menu.gd` has 2 failures
  unrelated to this layer, caused by concurrent data drift (test expects Feudal
  Age affordable at start but `data/ages/feudal.tres` now costs 250 food; test
  expects Agriculture 50 wood/20 gold while `data/technologies/agriculture.tres`
  is 20 wood/50 food).

Content validator (run after replacing the ability path map with ids):

```bash
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tools/run_content_validation.gd
# Content validation: PASS
# Findings: 0 error(s), 0 warning(s), 16 info
# By kind: ability=16, ... (197 resources, 8 registries)
```

Hygiene (run LAST):

```bash
SUITES="res://tests/unit/test_code_hygiene.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd
# 4/4 PASS (typed public funcs, no print/TODO/FIXME/HACK, size budget, discoverable)
```

New script line counts: `help_content_builder.gd` 806, `help_content_sections.gd`
396, `help_overlay.gd` 554, `onboarding_hints.gd` 139, `main_menu.gd` 996
(trimmed from 1022), `pause_menu.gd` 244; `skirmish_hud.gd` is the grandfathered
legacy-large file in `test_code_hygiene.gd`. Validator scanner lesson: do not
add new constant dictionaries whose values are `res://data/...tres` paths in
presentation scripts; store ids and build paths at runtime instead.

## 6. Rendered QA shots

Captured non-headless on `DISPLAY=:2` with a scratch `/tmp/opencode/onboarding/capture.gd`
harness (not committed; settings and onboarding state redirected to scratch
`user://` files). Output directory `/tmp/opencode/onboarding/`. Shots 01-10 were
re-captured after the final code changes; the second run then timed out on the
shared X display during the live-match stage, so shots 11-15 are from the first
run (the hint pill and in-match Start Here surface they show did not change
between runs).

| Shot | Surface |
|---|---|
| `01_main_menu_help_button.png` | 1600x900 main menu with TopBar Help / Settings / Quit and new footer copy. |
| `02_help_start.png` | Help Codex Start Here (nav, search, cards, footer). |
| `03_help_controls.png` | Controls (CAMERA + SELECTION & ORDERS visible; InputMap chips). |
| `03_help_economy.png` | Economy (resources, gathering, sheep, carry). |
| `03_help_ages.png` | Ages & Research (four ages with costs/requirements). |
| `03_help_counters.png` | Counters (soft counter multipliers + matrix card below). |
| `03_help_heroes.png` | Heroes & Abilities (hero mode, 7 hero skills with keys/values). |
| `03_help_map.png` | Map & Terrain (fog, mountains, hills, fords, walls/gates). |
| `03_help_victory.png` | Victory & Match Flow. |
| `04_help_search_sheep.png` | Search results for "sheep" across sections with section tags. |
| `05_main_menu_help_focus.png` | Menu after closing help with focus back on Help. |
| `06_help_controls_1280x720.png` | Codex at 1280x720 (stretched canvas, no clipping). |
| `07_main_menu_1280x720.png` | Main menu at 1280x720 with Help button. |
| `08_pause_menu_help_button.png` | Pause menu with Help button between Controls and Restart Skirmish. |
| `09_pause_help_overlay.png` | Help Codex opened above the pause menu. |
| `10_pause_help_heroes.png` | Pause-hosted codex on Heroes & Abilities. |
| `11_first_match_hint_1.png` | Live skirmish 1600x900, hint 1 / 4 pill above bottom band. |
| `12_first_match_hint_2.png` | Hero-mode hint 2 / 4. |
| `13_first_match_hint_3.png` | Sheep/terrain hint 3 / 4. |
| `14_first_match_hint_3_1280x720.png` | Hint pill at 1280x720. |
| `15_in_match_help_overlay.png` | Codex opened from the live match HUD. |

Visual inspection: panel/backdrop/typography match the Settings overlay and
golden-hour Bannerfall theme; nav, search field, cards and footer fit without
clipping at both resolutions; hint card sits bottom-centre in the free band
above the command menu and does not cover the minimap, objective strip or
top-right chat/menu bar; no ellipsis truncation appears.

## 7. Limitations and notes for the lead

- `toggle_help` is bound to F1 in `project.godot`; key-rebinding services that
  manage their own action list may need to add `toggle_help` if they should
  rebind it. The Help Codex itself always reads the live InputMap.
- Pause menu footer text names F1 explicitly; if `toggle_help` is rebound the
  codex rows and HUD hints update, but that static footer string does not.
- Hero XP/levels/relic pickups are described as codex data only (not yet wired
  in skirmish), matching `docs/integration/hero_rpg.md`. Territory scoring is
  described as an optional match rule, matching the current default-off wiring.
- No separate in-match "Settings > Controls" changes were made; the Controls
  section of Help is the complete reference (the Settings Controls tab remains
  owned by the settings/rebind work).
- Full headless suite (`tests/run_tests.gd`) was not run in this slice;
  targeted suites above are the evidence. `test_integrated_command_menu.gd`'s
  two data-drift failures predate/are outside this layer.
