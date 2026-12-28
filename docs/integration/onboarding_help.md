# Onboarding & Help Layer — Help Codex, first-match hints, entry points

Date: 2026-12-28
Scope: presentation-only onboarding/help layer. No gameplay authority, data
resources, simulation or saved `GameSettings` keys were changed. No commit/push.

Request (scorecard rev 7, lowest category **14 Onboarding & help = 25/100**):
build a data-driven Help/Codex overlay reachable from the main menu, the pause
menu and an in-match shortcut, plus a non-blocking once-per-profile first-match
hint card, tests, rendered QA shots and this document.

**Rev 13 follow-up (category 14 = 55/100, target 65+):** refreshed the codex
copy against current gameplay (1×1 trees/wood stacks, single high-value gold
and stone nodes, fish shoals and Fishing Boats, deer/boar AI, buildings as
solid obstacles, contextual world health bars, explored-fog rules, gate
behaviour, Warhorse mount/dismount + ranged RMB/LMB), added `toggle_help` to
`KeyBindingService` so F1 is rebindable/persisted/resettable, made the pause
footer and Help tooltip read the live bound Help key, and updated tests/docs.

## 1. Files

| File | Role |
|---|---|
| `scripts/presentation/ui/help_overlay.gd` (new, 554 L) | `HelpOverlay extends CanvasLayer`: modal codex with left section nav, search across all cards, responsive panel, keyboard support, Esc/toggle_help close, `closed` signal. |
| `scenes/ui/help_overlay.tscn` (new) | Layer 45, `process_mode = ALWAYS`, Backdrop/Center/PanelBorder/Panel chrome matching `SettingsOverlay` and Wars of Zurna theme. |
| `scripts/presentation/ui/help_content_builder.gd` (new) | `HelpContentBuilder`: live data/InputMap loading and formatting, abilities, ages, technologies, counters, hero roster, territory sites, controls, key labels, search. Rev 13 copy refresh (controls wording, first-key helper, gameplay notes). |
| `scripts/presentation/ui/help_content_sections.gd` (new) | `HelpContentSections`: the eight section builders (split out to keep every new script well under the 1000-line budget). Rev 13 gameplay copy: 1×1 trees/wood stacks, single high-value gold/stone, deer/boar, fish shoals/Fishing Boats, explored fog, solid buildings, walls/gates, contextual health bars, Warhorse/ranged hero controls, dynamic Help key copy. |
| `scripts/presentation/ui/onboarding_hints.gd` (new) | `OnboardingHints`: four hint strings (keys read from InputMap), separate `user://onboarding.cfg` persistence with path override, headless/forced skip, reduced-motion check. Hint 4 tracks a rebound Help key. |
| `scripts/infrastructure/key_binding_service.gd` | **Rev 13:** `toggle_help` added to `ACTION_SPECS` (`"Help Codex"`, `GROUP_MATCH`) → 40 managed actions; defaults from `project.godot` (F1), rebind/conflict/swap/persist/reset work like every other binding. |
| `scripts/presentation/menus/main_menu.gd` + `scenes/menus/main_menu.tscn` | TopBar **Help** button, embedded `HelpOverlay`, `open_help/close_help/is_help_open/get_help_overlay/get_help_button`, mutual exclusion with Settings, blocked menu actions while an overlay is open, updated footer hint. |
| `scripts/presentation/ui/pause_menu.gd` + `scenes/ui/pause_menu.tscn` | **Help** button + `help_requested` signal, embedded `HelpOverlay`, `open_help/close_help/is_help_open/get_help_overlay/get_help_button`; pause buttons lose focus under the codex and regain it on close. **Rev 13:** `FooterHint` is addressable (`%FooterHint`) and rebuilt from live InputMap (`refresh_binding_hints()`, `get_footer_hint_text()`, `_process` while open, Help button tooltip) instead of a static F1 string. |
| `scripts/presentation/skirmish/skirmish_hud.gd` | `help_toggled` signal, embedded `HelpOverlay` opened by `toggle_help` (default F1, rebindable) and `open_help/close_help`; tree-pause semantics; first-match hint pill rendering plus `maybe_show_first_match_hints/advance_onboarding_hint/dismiss_onboarding_hints` and getters. |
| `project.godot` | Adds `toggle_help` action bound to **F1** (`physical_keycode 4194332`) at the end of `[input]`; nothing else changed. |
| `tests/unit/test_help_overlay.gd` | 8 tests (added gameplay-copy verification; rebind via KeyBindingService/F9). |
| `tests/unit/test_onboarding_hints.gd` | 6 tests (added rebound-help-key hint 4 test). |
| `tests/integration/test_help_flow.gd` | 4 tests (added rebound F9 flow across HUD, hints, pause footer and codex). |
| `tests/unit/test_main_menu.gd`, `tests/unit/test_pause_menu.gd` | Updated footer/hint copy expectations, Help button presence and layout checks; pause test added for dynamic footer + codex on rebind (F9/F8). |
| `tests/unit/test_key_binding_service.gd`, `tests/integration/test_key_rebinding_ui.gd`, `tests/unit/test_settings_menu.gd` | Updated managed-action counts (40) and MATCH & HUD group size (4); added toggle_help defaults/rebind/persist/conflict/swap/reset tests and Settings UI capture test. |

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
| **Controls** | CAMERA, SELECTION & ORDERS, HERO MODE, MATCH & HUD | `InputMap.action_get_events` formatted by `HelpContentBuilder.format_event_label` (keys, arrows, mouse buttons, Ctrl/Shift modifiers). Covers move/camera/select/command, hero mode T, hero skills 1–4 (slot names built from live keys, Warhorse mount/dismount), ranged aim RMB / shoot-strike LMB, Shift sprint, carry sheep modifier (`carry_sheep`), combat log L, Help Codex (F1 default, rebindable), HUD toggle, pause/Esc, restart, idle worker, control groups, attack-move, stance and mouse hints. |
| **Economy** | Resources, Gathering & drop-offs, Farms Fields & Trade, Worker specializations | **Rev 13 copy:** wood = 1×1-tile trees and compact 1×1 wood stacks (tile size read from `MapBiomeProfile.TILE_SIZE`); stone/gold = one single high-value home node per player plus contested mid-map nodes, mined by Workers, no clusters; sheep slaughter/carry with live `carry_sheep`; deer graze/bolt/herd startle; boar calm gore, enrage/charge/return and lure/kite; fish shoals in lakes, ponds, oasis pools and open sea/ocean (not rivers) caught only by Dock-trained Fishing Boats with Dock drop-off. Building/unit numbers and all 7 worker specializations remain loaded from `SkirmishContentRegistry` (`data/buildings`, `data/units`, `data/worker_specializations`). |
| **Ages & Research** | The four ages, Advancing at the Town Center, Unlocks by age, Technologies in the codex | `SkirmishContentRegistry.get_age_ids()/get_age_definition` (order, cost, research time, requirements, descriptions, unlock counts and names) and `get_technologies()` (20 technologies with tier, required building, description, unlocks). |
| **Counters** | Soft counters at a glance, Damage type vs armor type, How counters work | `CounterRules.get_counter_hint` / `get_counter_multiplier` on real unit/building definitions (Spearman→Cavalry ×1.50, Cavalry→Archer/Catapult ×1.25, Archer→Militia ×1.35, Crossbowman→Foot Knight ×1.26, Catapult→Barracks ×1.50) with matrix/tag breakdown; `DamageMatrix.ARMOR_TYPES` + `get_multiplier` for the 6-row matrix; infantry screen tip. Fallback multipliers exist if a definition fails to load. |
| **Heroes & Abilities** | Hero mode, Hero skills: keys 1 to 4, Nation heroes, Recall levels & relics, Ability catalogue | **Rev 13 copy:** hero starts beside the Town Center; ranged hero = hold RMB to aim (amber reticle) + LMB to shoot, melee = LMB cone strike; dedicated "Warhorse mount / dismount" row (animated horse gaits, +45% while mounted, computed from `HeroSkillRules.resolve_mount_multiplier`); paid Town Center recall (cost from `HeroDefinition.get_recall_cost`); XP/levels/relics explicitly marked codex data only. Data still from `HeroSkillRules.load_skill_definitions()` (7 hero skills), `NationRegistry` + `NationHeroCatalog` (4 nation heroes), and 9 shared catalogue abilities loaded via `SHARED_ABILITY_IDS` + `ABILITY_DIR` runtime paths (no literal `res://data/...tres` path map). |
| **Map & Terrain** | Fog of war & vision, Terrain & obstacles, Territory capture sites | **Rev 13 copy:** unexplored = pure black, moving vision into it explores; explored dim veil keeps static scenery and neutral static resources (trees, wood stacks, stone, gold, fish shoals) visible and gatherable while live enemies/animals stay hidden (hostile ghosts for seen buildings); 1×1-tile trees and wood stacks (tile size from `MapBiomeProfile.TILE_SIZE`), logs and static nodes block; single stone/gold nodes; mountains impassable, hills walkable and buildable high ground; water/fords and fish waters; completed land buildings are solid obstacles (sites, Fields, Docks, Shipyards do not block); walls/gates (wall lines, matching gate upgrades, friend-triggered opening, siege-only damage for stone+, permanent breach passage); grid snapping + placement rules. Territory sites still from `CaptureSiteRegistry.get_definitions()`. |
| **Victory & Match Flow** | How to win, Match flow & pause, Reading the HUD | Town Center destruction (primary objective), optional territory score/time/sudden-death rule, pause/help/restart keys from InputMap (Help key text interpolated from live bindings, rebindable in Settings > Controls), HUD reading guide including contextual world health bars (buildings under construction/upgrading/damaged/recently completed; selected/fighting/damaged soldiers; never Workers/resources/animals; local hero bar hidden in hero mode). |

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
Skirmish. With default bindings the footer reads
"Esc — resume · F1 — Help · H / F10 — toggle HUD"; **rev 13** made it dynamic:
`PauseMenu.refresh_binding_hints()` builds the line (and the Help button
tooltip "Open the Help Codex (key)") from `HelpContentBuilder.get_action_keys_text`
for `cancel_action`, `toggle_help` and `toggle_hud`. It runs in `_ensure_ready`,
`open`, `open_help`, `_on_help_closed`, and every `_process` tick while the menu
is open, so a rebind in the Settings overlay underneath appears on the next
frame; `get_footer_hint_text()` exposes the rendered string for tests.
`PauseMenu` lazily creates an embedded `HelpOverlay` (layer 45) as its child so
**no `skirmish_match.gd` change was needed**. Pressing Help opens it above the
pause menu, emits `help_requested`, and removes keyboard focus from all pause
buttons (`set_input_blocked` and the embedded help share one
`_apply_button_focus_state`). The overlay consumes Esc/toggle_help itself before
`SkirmishMatch._unhandled_input`, so Esc closes the codex first and leaves the
pause menu open and the match paused; a second Esc resumes. Restoring focus
targets the Help button.

### HUD (`toggle_help`, default F1, rebindable)
`SkirmishHud` embeds its own `HelpOverlay` (child of the HUD CanvasLayer, still
layer 45). `_handle_shortcut_input` handles `toggle_help`: the currently bound
key (F1 by default, or any key rebound through `KeyBindingService`) opens the
codex (pauses the scene tree through `get_tree().paused = true`, remembering
whether the HUD was the one that paused) or closes it; the overlay handles Esc
and `toggle_help` itself while open because its scene sets
`process_mode = ALWAYS`. Closing restores `tree.paused = false`. HUD input is
already blocked while the pause menu is open (`set_input_blocked`), so the Help
key there never opens a second HUD-hosted codex; with the pause-hosted codex
open, the Help key closes that overlay.

### Key rebinding (`toggle_help` in `KeyBindingService`)
**Rev 13:** `toggle_help` is now part of `KeyBindingService.ACTION_SPECS`
(label "Help Codex", group `MATCH & HUD`), making **40** managed actions and
**4** in MATCH & HUD. Default events come from `ProjectSettings.input/toggle_help`
(F1, `physical_keycode 4194332`), so:
- Settings > Controls shows a Rebind row for Help Codex with live F1 chips and a
  Custom tag, capture dialog (`REBIND HELP CODEX`), conflict rejection / swap
  (e.g. H collides with Hide / show HUD and swaps), auto-save to
  `user://keybinds.cfg`, and Reset / Reset all to F1.
- Existing saved keybind files without a `toggle_help` entry fall back to the
  default F1 on load (`load_and_apply` resets in-memory defaults first).
- Help Codex Controls row + footer, the Start/Victory "Help during a match" copy,
  first-match hint 4 and the HUD shortcut all read the live InputMap, and the
  pause footer/tooltip poll it while open. The Help overlay rebuilds its
  sections on every `open()`, so closing and reopening after a rebind (the only
  real path, since it is modal) shows the new key.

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
is rendered as the live `carry_sheep` key (Ctrl), and the Help key (hint 4), L
and T come from the InputMap. Verified against current mechanics in rev 13:
Town Center start, right-click move/gather, T hero mode + 1–4 hero skills,
plain right-click sheep slaughter vs carry modifier, trees/rocks/mountains
blocking, combat log L and Help key (now rebindable — hint 4 shows the bound
key, e.g. F9 after a rebind).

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

- `test_help_overlay.gd`: 8/8 PASS — required sections/nav/data-driven build;
  Controls reflect live InputMap and a `KeyBindingService`-rebound `toggle_help`
  key (F9) across Controls chips, footer, Victory "Help during a match" row and
  reset back to F1; 16 abilities incl. 7 hero skills with real numbers; rev 13
  `test_gameplay_copy_matches_current_mechanics` asserts 1×1 trees/wood stacks,
  single high-value gold/stone with no clusters, deer/boar behavior, fish shoals
  and Dock-trained Fishing Boats, explored/unexplored fog, solid buildings,
  walls/gates, contextual health bars, Warhorse +45% and ranged RMB/LMB copy;
  no ellipsis/Turkish characters in any built string or hint; Esc/arrows/close
  paths + `handle_cancel_input`; search/clear/empty state; panel layout at
  1600x900 and 1280x720 with no settings/InputMap side effects.
- `test_onboarding_hints.gd`: 6/6 PASS — hint copy + live keys; hint 4 tracks a
  rebound Help key via `KeyBindingService` (F9 → reset F1); first-match
  sequence shown once, flag persisted at override path, second HUD skips,
  clear_seen resets; Enter/ui_accept/real-click/Dismiss/Esc controls, HUD
  hidden/blocked/chat-focus interactions, HUD visibility untouched; skip when
  headless without force, disabled switch, already seen or no world; reduced
  motion skips the fade and motion-allowed starts below full opacity and fades in.
- `test_help_flow.gd`: 4/4 PASS — main menu real-click Help open/block/Esc/
  focus/buttons/Settings mutual exclusion/layout; pause menu Help standalone
  and inside a real `SkirmishMatch` (focus lock, F1 close, Esc closes codex
  first then pause, resume); HUD `toggle_help` F1/action opens codex, pauses the
  tree, closes via Esc/F1/API, chat-focus guard, and the full live-match F1 →
  close → Esc-pause → Esc-resume flow; rev 13 rebound-help test (F9 opens/closes
  HUD codex, pauses tree, F1 no longer opens it, hint 4, HUD codex footer/rows,
  pause footer + pause-hosted codex all show F9, reset returns F1).
- `test_key_binding_service.gd`: 5/5 PASS — 40 managed actions (10 HERO &
  ACTIONS, 4 MATCH & HUD), `toggle_help` default F1 / label "Help Codex" /
  group MATCH & HUD, new rebind-to-F9 live InputMap + save/load + conflict with
  `toggle_hud` (H) + swap + per-action reset/all reset test.
- `test_key_rebinding_ui.gd`: 6/6 PASS — captured Settings Controls row for
  Help Codex (title `REBIND HELP CODEX`, F1→F9 chips, Custom tag, status text,
  auto-save + reload, single reset back to F1).
- `test_settings_menu.gd`: 9/9 PASS (40 rebind actions incl. Help Codex label).
- `test_pause_menu.gd`: 7/7 PASS — added `test_pause_footer_and_help_overlay_reflect_rebound_help_key`
  (explicit refresh F9, live F8 update on next frame while open, pause-hosted
  codex Controls row/footer/Victory copy show F8, reset restores default F1
  footer); default footer text expectation unchanged.

Regression suites run together after the final rev 13 edits:

```bash
SUITES="res://tests/unit/test_help_overlay.gd,res://tests/unit/test_onboarding_hints.gd,res://tests/integration/test_help_flow.gd,res://tests/unit/test_main_menu.gd,res://tests/unit/test_pause_menu.gd,res://tests/unit/test_key_binding_service.gd,res://tests/integration/test_key_rebinding_ui.gd,res://tests/unit/test_ui_copy_hygiene.gd,res://tests/unit/test_settings_menu.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game --script res://tests/run_suites.gd
# SUITES: 60 tests, 0 failed
```

(Suites: help_overlay 8, onboarding_hints 6, help_flow 4, main_menu 12,
pause_menu 7, key_binding_service 5, key_rebinding_ui 6, ui_copy_hygiene 3,
settings_menu 9.) `test_ui_copy_hygiene` scanned all scripts/scenes with no
ellipsis or Turkish-character violations.

Rev 7 baseline (still green in rev 13 batches):
`test_skirmish_hud_visibility`, `test_qa_menu_clicks`, `test_starting_age_setting`,
`test_game_settings`, `test_input_map`, HUD suites (`test_hero_recall_hud`,
`test_hud_hero_skills`, `test_hud_building_tiles`, `test_hud_upgrade_options`,
`test_skirmish_hud_pass3b`, `test_skirmish_hud_contextual`,
`test_skirmish_hud_resource_panel`, `test_qa_hud_real_clicks`).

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

Content validator (run after replacing the ability path map with ids; rev 13
re-run has no new `res://data/...tres` constant dictionaries in any script):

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
# typed public funcs PASS, discoverable PASS, no print/TODO/FIXME/HACK PASS
# size budget FAIL — only external res://scripts/presentation/menus/server_browser.gd: 1022 lines
```

Rev 13 final hygiene result: **3/4 PASS**, with the single `test_script_size_budget`
failure coming from `scripts/presentation/menus/server_browser.gd` (1022 lines,
another agent's concurrently edited file, outside this layer). Every file edited
here stays within budget: `help_content_builder.gd` 819,
`help_content_sections.gd` 422, `help_overlay.gd` 554,
`onboarding_hints.gd` 139, `key_binding_service.gd` 546, `main_menu.gd` 999
(lines split 1000, passes `> 1000` check; other agents' BuildInfo changes
included), `pause_menu.gd` 471 (includes the concurrently landed Surrender
confirmation UI; shared focus helper keeps `_all_buttons` aware of it).
`skirmish_hud.gd` is the grandfathered legacy-large file in
`test_code_hygiene.gd`. Validator scanner lesson: do not add new constant
dictionaries whose values are `res://data/...tres` paths in presentation
scripts; store ids and build paths at runtime instead.

Note: during the rev 13 run another agent briefly left
`scripts/domain/maps/multiplayer_map_builder.gd` with a `radii` parse error,
which broke `SkirmishMatch` live-match tests transiently; the file was fixed by
its owner (02:12) and the final clean import (`--import`, 0 script errors) and
60/60 test run were executed afterwards. `--import` now exits 0 with 0 script
errors.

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

Rev 13 updated 1600x900 shots (captured with scratch
`/tmp/opencode/onboarding/capture_r13.gd`, not committed):

| Shot | Surface |
|---|---|
| `r13_help_start.png` | Start Here with updated 1×1 trees / single gold-stone / Dock-fish / Warhorse step copy. |
| `r13_help_controls.png` | Controls with default F1 Help row, ranged RMB/LMB rows and slot-named hero skill description. |
| `r13_help_economy.png` | Economy: 1×1 trees + compact wood stacks, single high-value home/contested gold and stone, new gathering rows (deer, boar, fishing, drop-offs). |
| `r13_help_heroes.png` | Heroes & Abilities: Warhorse mount/dismount (+45%, animated horse), ranged aim/shoot wording, recall card. |
| `r13_help_map.png` | Map & Terrain: unexplored black / explored dim static scenery+resources, enemies only in vision, 1×1 trees/wood stacks, solid buildings, walls/gates, placement. |
| `r13_help_victory.png` | Victory & Match Flow: match-flow Help row with live key and Reading the HUD incl. contextual world health bars. |
| `r13_help_controls_rebound_f9.png` | Controls + footer after `KeyBindingService` rebinds `toggle_help` to F9 (footer reads "Press F9 in a match to open Help"). |

Visual inspection: panel/backdrop/typography match the Settings overlay and
golden-hour Wars of Zurna theme; nav, search field, cards and footer fit without
clipping at both resolutions; new rows wrap cleanly with key chips and right-
aligned values; hint card sits bottom-centre in the free band above the command
menu and does not cover the minimap, objective strip or top-right chat/menu bar;
no ellipsis truncation appears.

## 7. Limitations and notes for the lead

- `toggle_help` is now managed by `KeyBindingService` (default F1 in
  `project.godot`) and can be rebound/persisted/reset in Settings > Controls.
  Existing `user://keybinds.cfg` files saved before rev 13 have no
  `toggle_help` entry and fall back to F1 on load. If any other key-rebinding
  surface keeps its own action list, it should include `toggle_help`.
- `HelpOverlay` caches its generated sections for the time it is open; a key
  rebind made elsewhere while it is open is reflected on the next `open()`
  (in normal play the modal overlay must be closed to reach Settings, so this
  is not reachable through the UI). The pause footer/tooltip and HUD hints read
  the live InputMap continuously and update immediately.
- Hero XP/levels/relic pickups are still described as codex data only (not yet
  wired in skirmish), matching `docs/integration/hero_rpg.md`. Territory
  scoring is described as an optional match rule, matching the current
  default-off wiring.
- Rev 13 copy was verified against working-tree code/data/docs at capture time:
  `aoe2_visual_layout.md` §6 (single-node gold/stone, 1×1 tile trees + wood
  stacks), `fishing.md`, `wild_animals.md`, `fog_presentation.md` (explored
  semantics), `building_collision.md`, `walls.md`, `health_bar_rules.gd` and
  `data/buildings/*gate*.tres`. If those systems change again, update
  `help_content_sections.gd` and the copy assertions in
  `tests/unit/test_help_overlay.gd` together.
- Full headless suite (`tests/run_tests.gd`) was not run in this slice; the
  targeted suites above are the evidence. `test_code_hygiene.gd`'s size-budget
  check currently fails only on the external `server_browser.gd` (1022 lines);
  once its owner trims or grandfathers it, hygiene should be 4/4.
