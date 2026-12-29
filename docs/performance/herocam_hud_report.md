# Hero Camera HUD / Skill Dock Report — HEROCAM

Repo: `/home/a/test/game` (Godot 4.8, typed GDScript, HEAD `a3f9a90` + concurrent WIP, no commit/push).
Request: entering hero camera mode hides the bottom RTS HUD and shows compact skill indicators unobtrusively at bottom-right; leaving hero mode restores the previous HUD state exactly.

## Design

- **Hidden in hero mode (bottom band only):** `Minimap`, `CommandMenu` (minimap band command/selection dock), `ResourceColumn` (stockpile card), `IdleWorkersButton`, `OrderQueueStrip`, `ProductionQueueStrip`, plus the first-match onboarding pill. The resource tooltip is closed on entry.
- **Kept readable in hero mode (top band):** `MatchStrip` objective/kicker, `TerritoryPanel`, `TopRightBar` (chat + Menu), `FeedbackToast`, under-attack alert, result overlay, `HudHiddenHint`. Top resources are not duplicated because the stockpile lives in the bottom-left resource column; hiding it follows the user's "alt taraftaki hud gizlensin" request while the hero card keeps hero health/range/crest visible.
- **Hero overlay rearrangement:** the former 800×215 bottom-centre card (which embedded the skill tray) is now a compact bottom-left identity/health card (`400` logical wide, auto height via `grow_vertical = BEGIN`, crest + kicker/name + health + range row + wrapped controls hint) and a separate bottom-right `SkillDock` (`480` logical wide, auto height `58` logical) hosting the compact 4-slot skill tray. The centre view, crosshair, hero model, and bottom-centre fallen-hero recall notice are uncovered/unchanged.
- **Compact slots:** each compact slot is ~`112.5 × 48` logical (vs ~`185 × 56` in the old in-card tray): top row has keycap badge (`16×16`, keys `1`–`4`), procedural ability glyph (`22×22`) and state text (`Ready` / `12.3s` / `No targets` / `Blocked` / `Unavailable`); second row is the full-width skill name (`11` logical strong) so long titles such as "Call Retinue" and "Dawn Benediction" fit without truncation; bottom has the 3 px cooldown-recovery strip. Dock style is translucent dark (`alpha 0.86`) with a thin brass border, `mouse_filter = IGNORE`.
- **Restoration semantics:** entering hero mode snapshots `visible` for all six bottom-band nodes and hides them without changing `_hud_visible` or `_root.visible`. Leaving hero mode restores each snapshotted `visible` value verbatim and re-applies HUD visibility views (so manual HUD toggle, `start_hud_visible=false`, pause/result states, and pre-hidden dynamic panels round-trip). If hero mode is requested before HUD `_ready`, the snapshot is captured during HUD setup. Dynamic queue strips that flip visible while hero mode is active are re-hidden via `visibility_changed` guards while the snapshot retains the true pre-entry state. `hud_menu_state` guards `_command_menu.visible` with `not _hero_mode_hud_active` and includes the flag in the menu signature.

## Layout coordinates (logical canvas; `project.godot` stretch = `canvas_items`, aspect `expand`, base 1600×900)

| Viewport | Hero card rect | Skill dock rect | Physical scale |
|---|---|---|---|
| 1600×900 logical/physical | `x=16..416`, `y=712..884` (h=172 with range row, 153 without), bottom margin 16 | `x=1104..1584`, `y=826..884` (h=58), right/bottom margin 16 | 1.0 |
| 1280×720 logical (SubViewport probe) | `x=16..416`, `y=532..704` | `x=784..1264`, `y=646..704` | — |
| 1280×720 window (stretched) | `x≈12.8..332.8`, `y≈569.6..707.2` physical | `x≈883.2..1267.2`, `y≈660.8..707.2` physical | 0.8 |

Minimum gap between card right edge and dock left edge: `672` logical at 1280 logical width (`≈454` physical px at 1280×720 window). No overlap with card, crosshair, hero model, top bars or recall notice.

## Files / API

- `scripts/presentation/skirmish/hero_mode_overlay.gd` (977 lines, ≤1000): bottom-left hero card, bottom-right `SkillDock` + compact `HeroSkillBar`, public getters `get_hero_card()`, `get_skill_dock()`, `get_skill_bar()`, `get_hero_card_rect()`, `get_skill_dock_rect()`, `is_skill_tray_bottom_right()`; recall text formatting extracted.
- `scripts/presentation/heroes/hero_recall_notice.gd` (new, 107 lines): stateless recall notice/cost/name formatter extracted from the overlay (`HeroRecallNotice.build_text`, `resolve_fallen_hero_name`, `format_recall_cost`).
- `scripts/presentation/heroes/hero_skill_bar.gd` (477 lines): `set_compact_mode(enabled)` / `is_compact_mode()`, two-row compact slot layout, regular layout preserved; existing slot query API unchanged.
- `scripts/presentation/skirmish/hud3_visibility.gd` (195 lines): `set_hero_mode_hud_active(active)`, `is_hero_mode_bottom_hud_hidden()`, `get_hero_mode_bottom_hud_restore_state()`, `apply_hero_mode_bottom_hud_view()`, snapshot/restore + dynamic guards, onboarding pill hidden while active.
- `scripts/presentation/skirmish/skirmish_hud.gd` (1162 lines, grandfathered legacy facade): `_hero_mode_hud_active`, `set_hero_mode_hud_active`, `is_hero_mode_hud_active`, `is_hero_mode_bottom_hud_hidden`, `get_hero_mode_bottom_hud_restore_state`; `_sync_onboarding_hint_view` also checks hero mode.
- `scripts/presentation/skirmish/hud3_setup.gd`: calls `capture_hero_mode_state_if_needed()` before first visibility apply (only hero-mode line added; pre-existing WIP in file untouched).
- `scripts/presentation/skirmish/match2_menu_flow.gd`: `on_hero_mode_changed(active)` calls `_match._hud.set_hero_mode_hud_active(active)`.
- `scripts/presentation/skirmish/hud_menu_state.gd`: guards command-menu visibility while hero-mode bottom HUD suppression is active and includes the flag in the menu signature (2-line visibility guard).

## Screenshots inspected (`/tmp/opencode/herocam_hud/`)

- `1280x720_rts_before.png`: RTS mode with worker selected + Build tab open, full bottom band (stockpile, idle workers, minimap, command menu) and top bars.
- `1280x720_hero_mode.png`: hero camera view; bottom band completely gone (no empty minimap/command frames, no input blockers); compact hero card bottom-left (crest, name, health 650/650, range row, controls); compact skill tray bottom-right with keys `1`–`4`, icons, states (`Ready`, `No targets`), full names (`Warhorse`, `Mend Allies`, `Call Retinue`, `Dawn Benediction`) and cooldown strips; top objective/territory/chat/Menu untouched.
- `1280x720_rts_after.png`: exit hero mode; bottom band restored exactly to pre-entry state (stockpile, idle workers, minimap, command menu with Worker/Build view), overlay/skill tray hidden.
- `1600x900_rts_before.png`, `1600x900_hero_mode.png`, `1600x900_rts_after.png`: same layout verified at 1600×900 physical; card `x=16..416, y=712..884`, dock `x=1104..1584, y=826..884`, readable and unobtrusive.

## Validation

| Check | Command | Result |
|---|---|---|
| Parse owned scripts | `--headless --path . --check-only --script res://<file>` for hero_recall_notice, hero_skill_bar, hero_mode_overlay, hud3_visibility, hud3_setup, skirmish_hud, hud_menu_state | **PASS** (0 parse errors; `match2_menu_flow.gd` standalone check cannot resolve autoload `LoadingScreen`, but compiles/runs inside the match scene probes) |
| Class cache refresh (new `HeroRecallNotice`) | `timeout 120 ... --headless --path . --editor --quit` | **PASS** |
| HUD visibility state probes | `... --headless --path . --script /tmp/opencode/herocam_hud/probe_hud.gd` | **PASS** 49/49 assertions — enter hides all 6 bottom nodes while top bars stay; manual `set_hud_visible(false/true)` during hero mode keeps bottom hidden; `start_hud_visible=false` round-trip; partial pre-hidden/visible snapshot exact restore; dynamic queue-strip guard; pause (`set_input_blocked`) and result overlay keep bottom hidden and restore; idempotent exit; pre-`_ready` activation guard |
| Overlay layout/skill probes | `... --headless --path . --script /tmp/opencode/herocam_hud/probe_overlay.gd` | **PASS** 62/62 assertions — card/dock rects, margins, anchors, no overlap and centre gap at logical 1280×720, 1600×900, subviewport 1280×720, with/without range row; compact/normal toggle; slot keys/states/names/ready flags; card auto height; `HeroRecallNotice.format_recall_cost` |
| X11 integrated match probes | `DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority SHOT_TAG=1280x720 SHOT_SIZE=1280x720 ... --resolution 1280x720 --script /tmp/opencode/herocam_hud/shot_herocam.gd` and same with `1600x900` | **PASS** both `SHOT_PROBE_OK=true`: real `SkirmishMatch` hero enter/exit, bottom nodes hidden/restored (`match_before=true`), `CommandMenu` visible before/after, skill bar visible bottom-right in hero mode; 6 screenshots saved |
| Content validator | `timeout 120 ... --headless --path . --script res://tools/run_content_validation.gd` | **PASS** 218 `.tres`, 0 errors, 0 warnings |
| Code hygiene | `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 ... --script res://tests/run_suites.gd` | **3/4 PASS, 1 FAIL** — `test_script_size_budget` fails only on non-owned concurrent WIP files `network_hud_presenter.gd` (1050) and `match_selection_presenter.gd` (1033); typing, discoverability, markers PASS; all touched/new files ≤1000 except grandfathered `skirmish_hud.gd` (1162) |
| Diff hygiene | `git diff --check -- <owned paths>` | **PASS** (clean) |

## Risks / notes

- `hud_menu_state.gd` received a minimal visibility guard although it was not in the explicit ownership list; no other agent edits it, and it is required so command-menu refreshes cannot re-show the bottom band during hero mode.
- On exit, bottom visibility is restored from the snapshot rather than recomputed. If selection context changed while hero mode was active, the restored command-menu visibility matches pre-entry state; menu content refreshes on the next selection/menu dirty tick.
- The hero card kicker (nation/class/level line) can ellipsize on long nation names at 400 logical width; the crest level medallion and hero name/health remain fully visible.
- `skirmish_hud.gd` grew to 1162 lines (already grandfathered legacy facade); owned new scripts stay well under 1000.
- No commit/push; no maps/settings/models/colors/tests/existing docs modified.
