# Building Visual Review & Polish Contract

User request (TR): "barrack ve workshop binalarının modellerini beğenmedim. Tüm binaların görsellerinin ekran görüntülerini al ve puanla. 10/10 olarak puanlamadığın sürece düzenle."
→ Capture close-up screenshots of **all 33 buildings**, score every one on a 10-point rubric, and keep redesigning/refining any building below **10/10** until all 33 are 10/10. **Barracks and Workshop must get complete redesigns** (user explicitly disliked them).

## Review harness (lead-owned, read-only for agents)
`res://scenes/bootstrap/building_review.tscn` + `scripts/presentation/content/building_review.gd` renders one building close-up with consistent lighting/shadows on a slate ground with footprint slab, auto-framed camera, title ("Name — building.id"), subtitle (footprint, mesh count, bounds W×H×D). Capture command (1600×900):
```
DISPLAY=:2 timeout 40 /home/a/test/Godot_v4.8-stable_linux.x86_64 --path /home/a/test/game --script /tmp/opencode/capture_scene.gd -- res://scenes/bootstrap/building_review.tscn <out.png> 10 --building=<short_id> [--view=front|three_quarter|top]
```
Do NOT edit the harness/scene. If it misbehaves, note it; capture individual PNGs directly. Save evidence:
- before changes: `/tmp/opencode/building_review/before/<short_id>.png`
- each iteration: `/tmp/opencode/building_review/iter/<short_id>_v<N>.png`
- final: `/tmp/opencode/building_review/final/<short_id>.png` (three_quarter) + `/tmp/opencode/building_review/final/<short_id>_front.png` (front) for every owned building.
You MUST open and visually inspect every screenshot with the Read tool (do not score from code). Review phase 1: capture before-shots of ALL owned buildings first, view them, assign an honest initial score + critique per building.

## 10-point rubric (2 points each; a 10/10 requires 2/2 in every criterion and zero visible flaws)
1. **Silhouette & distinctiveness (0–2):** instantly recognizable unique shape among the 33; not a generic box with a roof; strong roofline/tower/frame rhythm.
2. **Function readability (0–2):** building's purpose is obvious without the label (barracks = soldiers/drill/armory; workshop = artisan/engineering/crane/gears; farm = crops; monastery = cloister/bell; shipyard = slipway/hull; etc.) through purpose-built props and structure.
3. **Craft & detail density (0–2):** layered, deliberate detail (trims, beams, braces, banners, props, wear), clean primitives, no floating/detached/z-fighting/intersecting pieces, readable at close-up.
4. **Scale, footprint & grounding (0–2):** base rests on y=0, centered, front faces +Z, width/depth fit data footprint*0.5+0.25 (small deliberate props overhang ≤ 0.35 m max; roof eaves within footprint), height hierarchy sensible (towers > halls > campfire/shrine; no absurd proportions).
5. **Palette, light & team identity (0–2):** harmonious controlled palette, clear team_blue accent visible from front, good material/contrast mix, reads under the game's daylight (never mushy grey or blown out).
Flaw examples that block 10/10: cropped/oversized roof relative to footprint, objects floating above ground, props clipping through walls, missing team-color accent, plain single-box look, ambiguous function, unreadable detail mush, duplicate silhouette of another building.

## Iteration loop
For every building scored < 10/10: critique → redesign/refine code → capture → view → rescore. Repeat until 10/10. Tweaking tiny details on a 6/10 building is not enough; rethink silhouette/function. Keep iterating even if it takes many rounds. Record every iteration honestly (score, critique, change) in your review doc.

## Ownership split (3 agents in parallel; do not touch other groups' files)
- **Core (14):** `structure_model_factory.gd` keys: campfire, **barracks**, archery_range, stable, **workshop**, watchtower, resource_camp, blacksmith, healing_shrine, wooden_wall, stone_wall, reinforced_wall, guard_tower, ballista_tower. Review doc `docs/BUILDING_VISUAL_REVIEW_CORE.md`. `barracks` and `workshop` are complete redesigns (before-shots mandatory).
- **Frontier + Wave 2 (15):** `frontier_structure_factory.gd` buildings: market, tavern, siege_foundry, command_post, university, grand_bastion, dock; `wave2_structure_factory.gd`: farm, mill, hunting_lodge, grand_armory, monastery, bazaar, great_wall, shipyard. Do not break resources built in `frontier_structure_factory.gd` (`resource.berry/sheep/deer/boar/fish`). Review doc `docs/BUILDING_VISUAL_REVIEW_FRONTIER.md`.
- **Nation (4):** `nation_structure_factory.gd`: dawnspire_sanctum, forgehold, wardengrove_lodge, caravanserai. Review doc `docs/BUILDING_VISUAL_REVIEW_NATION.md`.

## Rules & constraints
- Models stay primitive-only (`Node3D`/`MeshInstance3D`, no scripts/collision/physics, no external assets), same 33 keys (`PlaceholderModelFactory.build_structure_model(&"building.<short>")` unchanged, no new keys). Palette materials from `placeholder_palette.gd` (shared read-only usually; if a genuinely missing material is needed, add via a new local material helper in your own file or check palette mtime ≥ 8 min and append only; never rename existing palette entries).
- Prefer new helper files (≤ 1000 lines per hygiene `MAX_SCRIPT_LINES`; legacy allowlist only covers `structure_model_factory.gd` > 1000 lines; `wave2_structure_factory.gd` 909L and `frontier_structure_factory.gd` 863L are close to the cap — split new builders into new files e.g. `scripts/presentation/content/building_core_*_factory.gd` and have the existing `_build_x()` delegate in a single line). Keep each shell edit < 6k chars; no `print(`/TODO/FIXME/HACK in `res://scripts` or `res://tests`; typed public functions.
- Respect `tests/unit/test_content_models.gd` geometric assertions (tower x-size 3.0–4.2, great wall depth 1.6–2.4, building footprints, distinct signatures) and gallery layout expectations: read the test before changing sizes; do not edit the test unless a rule genuinely must change (models follow-up agent owns it while active — check `ls -lt --time-style=+%H:%M:%S` vs `date +%H:%M:%S`; if stale ≥ 8 min, re-read, then edit carefully; never overwrite active edits).
- Conflicts: `placeholder_model_factory.gd` / `content_gallery.*` / `test_content_models.gd` / `character_model_factory.gd` are being edited by the models follow-up agent (`unit.priest`) right now. Do NOT edit those. Shared `placeholder_palette.gd` should be avoided (if absolute necessary, append-only when stale ≥ 8 min; otherwise define materials locally in your own helper file). Other building agents own different factory files.
- Validation: run `--import`; `test_content_models`; `test_team_colors`; `test_hero_team_visuals`; `test_code_hygiene` last. If `test_content_models` fails only due to another agent's in-flight key counts, report it separately (re-run near the end). Optionally check the 112/113-key gallery screenshot after models follow-up lands.
- Review doc per group: short intro + rubric + table for every owned building: initial score + critique, iterations (score, change, evidence path), final score, key changes. Must end with **all owned buildings 10/10** and final screenshots in `/tmp/opencode/building_review/final/`. Be honest: if any building is not yet 10/10 when blocked/time runs out, say so explicitly instead of inflating scores.
- Report ≤ 18 lines: files created/changed, before→final score table (compact, one line), screenshots dirs, exact commands/tests + results, notes/limitations.
