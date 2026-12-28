# Visual Audit Fix — UI / Inspect / Overlay / Menus (UI-FIX)

Status: implemented 2026-12-28 against visual audit Wave `5aa0160` (current HEAD
`34e7fd5` + concurrent worktree changes; owned files only, no commit/push).

## Scope

Owned presentation/inspect/menu/domain-presentation files from the visual
audit UI portion (P0 #1/#2/#3, P1 #10/#12/#13/#14/#15, P2 #17/#18/#19):

- `scripts/presentation/ui/inspect_content_builder.gd` (+ split helpers into
  `inspect_content_format.gd` / `inspect_hero_rpg_pages.gd` to stay under the
  1000-line budget; 992 lines).
- `scripts/presentation/ui/inspect_content_format.gd`,
  `inspect_hero_rpg_pages.gd`, `inspect_transport_info.gd`,
  `inspect_guide_format.gd`, `inspect_character_guide.gd`,
  `inspect_overlay.gd`, `wars_of_zurna_theme.gd`, `controller_hint_bar.gd`.
- `scripts/presentation/hud/resource_hud_rates.gd`.
- `scripts/presentation/skirmish/guided_tutorial_panel.gd`,
  `match_result_panel.gd`.
- `scripts/presentation/menus/map_select.gd` (verified
  `server_browser.gd` live text-size bindings, no change needed).
- `scripts/domain/heroes/hero_skill_rules.gd`, `hero_ability_tree.gd`,
  `scripts/application/services/skirmish_hero_rpg_service.gd` (naming/category
  only; no balance/cooldown/level changes).
- Tests: new `tests/unit/test_visual_fix_inspect_contracts.gd`,
  `tests/unit/test_visual_fix_ui_widgets.gd`; updated stale expectations in
  `test_passive_income_rules.gd`, `test_passive_income_world.gd`,
  `test_hud_inspect_menu.gd`, plus diagnostic message in
  `test_guided_tutorial_match.gd`.

## What changed

### A. Transport inspect (P0 #1)

- Verified HEAD transport fixes remain: accurate "Unarmed non-siege troop
  transport" summary (no warship copy), unarmed combat rows (`Attack: Unarmed`,
  `Siege: Non-siege`; no Attack damage/range/interval/DPS), `combat_rows`
  helper also hides weapon rows for `attack_damage <= 0`.
- `CARGO & EMBARK` section (Cargo & embark + Landing) moved to the top of the
  unit page, directly after CURRENT SELECTION and above TRAINING/COMBAT.
- Capacity chain `5 → 8 → 12` now appears exactly once on the page (cargo row
  value). Summary no longer repeats it; cargo detail lists live upgrade techs
  (`Reinforced Transports +3`, `Armored Transports +4`); guide actions row says
  `5 land units base (up to 12 with upgrades)`; upgrade guide capacity row no
  longer hard-codes "+3 and +4".
- Unarmed naval hulls without transport capacity keep the generic unarmed
  naval summary.

### B. Economy inspect / tooltip / effective HP (P0 #2, P2 #18)

- `ResourceHudRates.format_tooltip`: 3-arg output (no passive lines) is
  unchanged. When passive source lines are present, the first line is labelled
  `Food — Gathering: +0 / min (no workers gathering)` (or
  `Food — Gathering: +90 / min · 1 worker (...)`), so worker gathering never
  reads as contradicting passive income lines below.
- Relic row: `CURRENT SELECTION` shows `Relic: ...` / `Relic: None equipped`
  only for `kind == hero`, `kind == selection`, or when `hero_level > 0` /
  relic fields exist. Building, unit and resource inspect pages never show a
  Relic row.
- Effective HP contract (tolerant, both HUD styles supported):
  - selection/target keys `health_base_max` (float), `health_effective_max`
    (target) or `hp_max` (selection), `health_note` (string).
  - `InspectContentFormat.health_detail_text(base, effective, note)` derives
    `"Base 420; effective 378 in this match (-10%)."`; a HUD note that already
    contains `Base ... → effective` is used verbatim (`SkirmishInspectLiveFields`
    emits `"Base 420 · nation -10% → 378"`).
  - Explains the selection Health row and the definition Health row
    (building CONSTRUCTION, unit/hero COMBAT). Without a note the explanation
    is still derived when `hp_max` / `health_effective_max` differs from the
    authored base.

### C. Live passive income + Farm/Mill aura contract (P0 #2)

HUD target keys `passive_income` (preferred) or `live_passive_income`
(tolerant dictionary; supplied by `SkirmishInspectLiveFields`):

| Key | Meaning |
|---|---|
| `active` / `is_active` | bool — condition currently met |
| `effective_rate` / `rate` / `current_rate` | float per second |
| `summary` / `message` / `status_text` | live status sentence |
| `resource_kind` | optional `"food"`/`"gold"`; applies to matching row only |
| `field_count` | optional int for Farm/Mill aura row |
| `aura_summary` / `field_aura_summary` / `aura.{summary,message,field_count}` | optional aura sentence |

- Static rows when the live dict is absent are byte-for-byte unchanged.
- Live rows show value `+0.61 food /s · Active` or `0 food /s · Inactive`; detail
  renders the live summary (`Live: +0.61 food/s (Active — 3 Fields within 8 m. → ×2.00.).`),
  base rate and authored condition. Field aura row shows live counted Fields
  (`Live: 3 own Fields counted inside the aura.`). HUD preview dictionaries
  (`preview: true`, inactive summary) render honestly as preview/inactive.

### D. Hero RPG naming & unlock consistency (P0 #3)

Single source of truth for presentation, no balance/effect/level changes:

- **Active skill bar** = `HeroSkillRules.get_skill_ids_for_hero(hero_id)`
  (universal Warhorse, Mend Allies, Call Retinue + nation skill; usable from
  level 1). New `HeroSkillRules.get_skill_display_names(hero_id)` and
  `format_class_unlock_text(entry)`.
- **Class abilities** = `HeroDefinition.ability_ids` via `HeroAbilityTree`
  (level-gated). Entries now carry `category = "class_ability"`,
  `is_active_skill = false` (additive keys).
- `SkirmishHeroRpgService.get_hero_progression` keeps all existing keys
  (`unlocked_abilities`, `next_unlock` ids/names/level) and adds:
  - `next_unlock.category = "class_ability"`, `next_unlock.is_active_skill = false`,
    `next_unlock.headline = "Next class unlock: <name> (level N)"`.
  - `class_unlock_entries: Array[{ability_id, display_name, unlock_level,
    category, is_active_skill}]`.
  - `active_skill_ids: Array[StringName]`, `active_skill_names: Array[String]`.
- Inspect hero page: `HERO PROGRESSION` shows `Active skill bar` (names, usable
  from level 1), `Class ability unlocks` (Level N: Name), and
  `Next unlock (class ability)`. `HERO ABILITIES & SKILLS` prefixes active
  skills with "Active hero skill (Hero tab, usable from level 1)" and class
  abilities with "Class ability (unlocks at hero level N)". Selection row label
  is `Next unlock (class ability)` (keeps "Next unlock" substring for existing
  assertions). Verified for all 7 hero definitions.

### E. Inspect overlay UX (P1 #10/#19)

- Scrollbar always visible (`SCROLL_MODE_SHOW_ALWAYS`, already at HEAD), now
  10–12 px wide in `WarsOfZurnaTheme` with a high-contrast brass grabber + bright
  border (also benefits map select/lists).
- Footer `Scroll for more ▾` / `End of page` hint already existed; now also
  refreshes on scroll-range changes and denser footer padding.
- Content bottom padding raised 8 → 16 px so the last row never clips.
- Panel height adapts to content: sparse pages (relic, market, tier pages)
  shrink to content height with `PANEL_MIN_HEIGHT = 420` floor; dense pages cap
  at viewport minus 18 px margin and scroll internally. Grid width reserves
  scrollbar space. Live text-size change re-fits the panel.
- Slightly larger overlay body fonts (row label/detail 13, value 14, section
  title/note 13, chips/footer 12) for 1280 physical legibility.

### F. Focus ring, hint bar, result panel (P1 #12/#13)

- `WarsOfZurnaTheme`: all button focus styles use a 3 px focus ring + glow halo
  + translucent fill (`focus_styles()`), so a focused secondary button reads
  clearly next to a filled gold primary button. `outline_box` keeps backward
  compatible defaults (no fill/glow off by default params).
- `ControllerHintBar`: attachment is now a centered safe-width pill (520 logical
  px, anchors 0.5) instead of a full-width bottom strip, still hidden for
  keyboard/mouse and shown only after gamepad input. Pause/menus attach
  unchanged; no minimap/corner-HUD coverage.
- `MatchResultPanel`: `MetaLabel` wraps (`AUTOWRAP_WORD_SMART`, centered,
  expanding); reason/winner also wrap; meta base font 12, controller hint 12.
  Controller hint row visibility still tracks last input; duplicate HUD
  keyboard prompt needs HUD-side hiding (see cross-owner).

### G. Guided tutorial (P2 #14)

- Hide/Skip header targets `48 × 44` logical px (touch sized), readable
  Ghost-style chrome with 3 px focus ring on focus.
- All tutorial labels use `WarsOfZurnaTheme.apply_scaled_font` +
  `bind_text_size_refresh`, so text-size setting refreshes live. Small font
  uplifts (kicker/caption 11, instruction 14, hint 12, progress 13).
- Keyboard/mouse keeps `focus_mode = NONE` (existing test contract: gameplay
  hotkeys never stolen). Once gamepad input is detected, Hide/Skip/Chip become
  `FOCUS_ALL`; D-pad / `ui_focus_next` focuses Hide, left/right toggle
  Hide↔Skip, `ui_cancel` (B) releases focus back to gameplay; keyboard/mouse
  input restores non-focusable state.
- Informational only; no rewards/rules changed; match adapter untouched (signals
  already wired). Public helpers: `is_gamepad_reachable()`,
  `is_tutorial_control_focused()`.

### H. Map select (P2 #15)

- Cards compacted (`CARD_MIN_HEIGHT 196 → 156`, preview min `100 → 62`,
  padding 8, inner separation 4) so 4 rows / 8 of 10 archetypes are visible at
  1600×900 and scaled 1280×720, with the fifth row peeking above the footer.
- Picker header shows scroll affordance: `"10 available · N more below ▾"`
  (live as the scroll moves; `"10 available"` when all fit). New pure helper
  `MapSelect.format_picker_count(total, more_below)` and
  `get_more_cards_below()`.
- Hover card border brightened (2 px) for clear hover feedback.
- Small 1280 legibility uplift: card description 13, tag chips 11; live
  text-size scaling binding already present.

### I. Server browser text-size (H)

- Verified `server_browser.gd` + `server_browser_filter_bar.gd` /
  `room_row.gd` / `duel_lobby.gd` already use `apply_scaled_font` /
  `apply_button_role` / `apply_line_edit` and `bind_text_size_refresh(self)`.
  Added a focused test (`test_server_browser_code_built_controls_refresh_with_text_size`)
  proving code-built labels/buttons refresh live from normal to large text.

## Cross-owner contracts / remaining HUD & world work

- HUD agent (B) supplies `passive_income` via `SkirmishInspectLiveFields` and
  `health_base_max` / `health_effective_max` / `health_note` on building
  targets — both consumed by inspect (tested with the exact HUD note format).
- HUD wording (not edited here; `skirmish_hud_format.gd` / `skirmish_hud.gd`):
  - `format_hero_progression_lines`: prefer
    `next_unlock.get("headline", "Next unlock: ...")` → renders
    `Next class unlock: Healing Aura (level 3)`, and/or rename the fallback.
  - `build_hero_rpg_context["hero_next_unlock_text"]` can keep
    `HeroSkillRules.format_class_unlock_text(next_unlock)`; add
    `hero_next_unlock_category = "class_ability"` if desired.
  - Hero skills tab summary `"%d/%d skills ready"` → `"%d/%d usable now"` and
    optionally show `active_skill_names` from progression; class unlocks remain
    under "Next class unlock".
  - Result overlay: hide/replace keyboard `ResultPromptLabel`
    (`"Enter — Rematch · Esc — Menu"`) when
    `ControllerHintBar.is_gamepad_last_input()` is true; `MatchResultPanel`
    already shows its gamepad glyph row only for gamepad input. Suggested guard
    in `_refresh_result_prompt` / input handler:
    `_result_prompt_label.visible = not ControllerHintBar.is_gamepad_last_input()`.
- `network_hud_world.gd` builds its own progression dict; mirror
  `category`/`is_active_skill`/`active_skill_names`/`class_unlock_entries` for
  full network HUD parity (not owned here).
- B-owned untouched audit items: relic pickup 3D/minimap visuals, Farm/Mill
  8 m aura ring + counted Field highlights, wall/gate banner & ghost preview,
  tier visuals, HUD text-size hook, cargo/embark cursor hints, garrison key
  badge, colorblind enemy outline.

## Tests run (targeted; exact results observed)

- New suites
  `tests/unit/test_visual_fix_inspect_contracts.gd` (7 tests) and
  `tests/unit/test_visual_fix_ui_widgets.gd` (7 tests): PASS (13-test batch
  earlier, 14-test batch incl. server browser refresh after additions).
- `test_inspect_character_guide`, `test_inspect_content_builder`,
  `test_inspect_transport_info`, `test_resource_hud_rates`,
  `test_passive_income_rules`: PASS (55-test batch after parse fix; final
  19-test inspect re-run after split PASS).
- `test_pause_menu`, `test_match_result_model`, `test_map_select_visuals`,
  `test_server_browser_ux`, `test_ui_copy_hygiene`, `test_hero_skill_rules`,
  `test_hero_rpg_rules`, `test_lobby_ux_helpers`: PASS (39 tests). Note:
  `test_pause_menu` logged script errors because concurrent HUD files were
  mid-save (missing class cache) — methods still passed; refresh via `--import`
  resolved the class cache before integration runs.
- Integration: `test_map_select` (12), `test_gamepad_navigation` (6),
  `test_accessibility_text_layout` (3), `test_hero_rpg_hud` (2): PASS (24
  tests). `test_guided_tutorial_match` (5), `test_passive_income_world` (6),
  `test_skirmish_hud_resource_panel` (7), `test_help_flow` (4): PASS after
  header target width fix (single failing method rerun PASS).
- `test_hud_inspect_menu`: 4 failures only on stale expectation
  `vertical_scroll_mode == SCROLL_MODE_AUTO` (HEAD already uses
  `SHOW_ALWAYS` for the audit's always-visible scrollbar); updated expectation
  and filter-reran the 4 methods: PASS (4 tests).
- `test_guided_tutorial_match::test_collapse_skip_reopen_wiring_and_no_gameplay_mutation`
  failed once (`card width 338 > 332`) after font/target uplift; reduced Hide/Skip
  min width 54 → 48 (still 48×44 target), filter-rerun PASS.
- Content validator (`tools/run_content_validation.gd`, once):
  `RESULT: PASSED (0 error(s), 0 warning(s))` (216 `.tres`).
- `tests/unit/test_code_hygiene.gd`: first run failed
  `test_public_functions_are_fully_typed` on
  `wars_of_zurna_theme.gd outline_box` (default `Color(...)` literal tripped the
  signature parser) → changed default to `Color.TRANSPARENT`, filter-rerun of
  that method PASS; full hygiene re-run LAST PASS (4/4).
- Screenshots: not captured in this pass (lead runs final unified capture
  wave); verified layout programmatically at 1600×900 and 1280×720 through
  overlay/map/tutorial/accessibility suites.
