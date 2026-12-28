# Hero-camera HUD visual polish (HeroModeOverlay)

## Scope

Presentation-only redesign of the third-person hero HUD (`HeroModeOverlay` + `HeroSkillBar`). No gameplay rules, server authority, cooldowns, hero stats or input semantics changed; all existing overlay getters/signals remain compatible.

## Visual changes

- **Unified hero command card** (bottom centre, 800 px wide, compact when the hero has no ranged attack) replacing the previous two detached slabs:
  - **Heraldic crest** (`HeroCrestControl`): nation-coloured heater shield with gold trim, dark medallion + procedural `action.hero` glyph and a level medallion.
  - **Identity header**: tracked uppercase nation · class · level · XP kicker (from `get_player_nation`, `get_player_hero_definition`, `get_hero_progression`; degrades to `HERO` when stub worlds lack the APIs), hero name in heading face, and a mounted chip (`Mounted · +45% speed` with Warhorse glyph) that fits inline without shifting the card height.
  - **Health row** (`HeroHealthBarControl`): rounded frame, two-tone fill, quarter ticks, green → amber (>28%) → crimson colour states, right-aligned `650 / 650` value.
  - **Ranged status** line under the health bar (`Range 17 m · javelin · Ready` / reloading).
  - **Gold diamond divider** (`HeroCardDivider`) and **skill tray** (`HeroSkillBar`) embedded inside the card.
  - **Controls legend** as a subtle muted footer.
- **Skill tray**: 4 equal slots with keycap badge, procedural `SkirmishHudIcons` ability glyph (Warhorse, Mend Allies, Call Retinue, Dawn Benediction/Sandstorm/Iron Oath/Hawkeye Volley, Dismount), full non-truncated skill names, state text (`Ready` / `12.3s` / `No targets` / `Blocked` / `Unavailable`), three frame states (ready = bright brass, cooldown = dim brass, blocked = slate) and a 3 px cooldown-recovery strip.
- **Reticle** (`HeroCrosshairControl`): stronger dark halo + glow for bright terrain, target-in-reach lock arcs/corner brackets (shape + colour), ranged-aim amber diagonal ticks, hit/miss pulse ring + diagonal hit pips.
- **Aim chip / readout, toast and recall notice**: pill-styled aim chip, outlined aim readout, gold-accented toast panel and crimson/gold recall notice; all exact text formats preserved (`Aim: RMB  ·  Shoot: LMB`, `Mounted · +45% speed`, recall cost/missing-resource wording).
- **Theme consistency**: uses `WarsOfZurnaTheme` palette/fonts (`font(&"heading")`, `&"kicker"`, `&"strong"`, `&"body"`) and `WarsOfZurnaTheme.scale_font_size` so the HUD matches menus/RTS HUD.

## Files

- `scripts/presentation/skirmish/hero_mode_overlay.gd` — rebuilt layout/meta/style wiring, still under the 1000-line hygiene budget (987 lines).
- `scripts/presentation/heroes/hero_skill_bar.gd` — icon/keycap/strip tray rewrite (349 lines).
- New widgets: `scripts/presentation/heroes/hero_crest_control.gd`, `hero_health_bar_control.gd`, `hero_crosshair_control.gd`, `hero_card_divider.gd`.
- New test: `tests/integration/test_hero_hud_visual.gd` (3 tests).
- README image: `docs/images/readme/hero_camera_hud.webp`.

## Verification (2026-12-28)

- `test_hero_hud_visual.gd`: card/viewport bounds, unified skill tray geometry, icon textures, label fit (full `Dawn Benediction`), nation/class/level kicker + crest level medallion, Ironvale nation skill icon, mounted chip bounds/card stability, recall notice bounds. First run 1 failure (`card keeps its bottom margin`, expected 14 ±1.5 got 11 — card min height 215 vs 212); fixed `CARD_HEIGHT_FULL = 215`; failing method rerun alone PASS.
- Regression subsets: `test_hero_mode.gd` + `test_hero_skills_presentation.gd` 15/15 PASS; `test_hero_crosshair_shot.gd` + `test_hero_mount_animation.gd` + `test_context_cursor.gd` + `test_hero_camera.gd` 21/21 PASS.
- Layout/hygiene: validator PASSED (0 errors/warnings), `test_code_hygiene.gd` 4/4 PASS (final run after all edits).
- Screenshot verification (fresh main-worktree captures, software OpenGL):
  - `/tmp/opencode/herocam_capture/final/hero_base_1600.png` — Aurelith hero, card, crest, full skill names.
  - `/tmp/opencode/herocam_capture/final/hero_aim_1600.png` — ranged aim chip/readout + amber reticle.
  - `/tmp/opencode/herocam_capture/final/hero_feedback_1600.png` — report toast.
  - `/tmp/opencode/herocam_capture/final/hero_mounted_1600.png` — mounted chip + Dismount cooldown slot.
  - `/tmp/opencode/herocam_capture/final/hero_base_1280.png` / `hero_aim_1280.png` — 1280×720 fit.
  - `/tmp/opencode/herocam_capture/final/ironvale_base_1600.png`, `ironvale_target_lowhp_1600.png`, `recall_notice_1600.png` — Ironvale crest/kicker/Iron Oath icon, target lock + crimson low-health bar, fallback recall notice.
  - Before shots kept in `/tmp/opencode/herocam_capture/baseline/` for comparison.

## Known limitations

- RTS HUD panels (territory, stockpile, minimap, chat, objective) remain visible while hero mode is active; only the hero HUD itself was redesigned.
- Font sizes are fixed at build time from `WarsOfZurnaTheme.scale_font_size`; changing text size mid-hero-mode requires re-entering hero mode for the overlay to rebuild. Large text can grow the card beyond the default width/height constants.
- Targeted screenshots/headless layout checks only — no pixel-diff automation. Hero HUD does not exist in the dedicated network match scene (local skirmish hero mode only).
