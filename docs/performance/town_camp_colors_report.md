# Town Center / Resource Camp Recolor Report

**Agent:** TOWN-COLORS (subagent, no commit/push)
**Revision:** HEAD `a3f9a90` + concurrent WIP worktree (other agents concurrently editing maps, settings/start resources, hero overlay/HUD, central model scale map)
**User request:** Town Center and Resource Camp renklerini değiştir; beyaza yakın tonlardan kaçın (recolor Town Center and Resource Camp, avoid near-white tones).

## 1. Files changed / owned

| File | Change |
|---|---|
| `scripts/presentation/content/building_material_palette.gd` (untracked WIP from BUILDING-MATERIALS agent) | Added 21 targeted signature palette ids (`tc_*`, `rc_*`) to `SPECS`; added cached `source_material(id)` and `retint_model(root, id_map)` helpers; refactored `_create_material` to share `_configure_material`. All 91 pre-existing palette ids and rules untouched. Team `team_blue*` ids untouched. |
| `scripts/presentation/content/building_core_hall_factory.gd` | Added `TOWN_CENTER_PALETTE_MAP` / `RESOURCE_CAMP_PALETTE_MAP`; retinted Town Center after `PropBuilder.decorate` and Resource Camp at end of builder. Switched hall gable roof to terracotta source ids (`roof_red` / `roof_rust`), gable prism to `plaster_dark`, RC main tent roof/course to `canvas` / `canvas_dark`, pup tent roof to `moss`. No geometry, scale or footprint changes. |
| `scripts/presentation/content/structure_settlement_builders.gd` | Resource Camp fallback only: added `RESOURCE_CAMP_PALETTE_MAP` and one `BuildingMaterialPalette.retint_model` call at the end of `build_resource_camp()`. Other fallback builders untouched. |
| `scripts/presentation/content/prop_builder.gd` | **Not modified.** Town Center prop materials (`stone_light`, `stone`, `stone_dark`, `wood`, `wood_light`, `wood_dark`) are retinted automatically by the TC pass after `decorate()`; probe confirms `Props` use 9 `building_tc_*` / `placeholder_team_*` buckets and zero bright shared materials. |
| `scripts/presentation/environment/building_ground_patches.gd` | **Inspected, not modified.** Patch tint is derived from biome terrain `earth`/`trail`/`rock`/`dry` tones (e.g. meadow earth `#96794f`, trail `#a68a5c`, rock `#8f8471`), shared by all buildings and not near-white. |

No changes to `placeholder_model_factory.gd`, `structure_model_factory.gd`, `placeholder_palette.gd`, scale maps, walls/gates/fort factory, hero/HUD/settings/menus, maps/forest, tests, tools or existing docs. Probe scripts/screenshots live outside the repo in `/tmp/opencode/town_colors/`.

## 2. Routing & tier findings

- `PlaceholderModelFactory.build_structure_model(key)` → `StructureModelFactory.build(key)`.
- `StructureModelFactory.build()` checks `BuildingCoreHallFactory.handles(key)` **before** its legacy `match`, so both `building.town_center` and `building.resource_camp` use the primary `BuildingCoreHallFactory` builders (`build_town_center`, `build_resource_camp`).
- `StructureSettlementBuilders.build_resource_camp()` is a legacy fallback (unreachable through the normal factory route) and was still retinted to the same `rc_*` palette so direct/fallback use cannot read pale.
- `PlaceholderModelFactory._finish_structure_model()` applies `BuildingMaterialPalette.apply_to_model(model)` to every `building.*` model. Signature palette source materials are named `placeholder_tc_*` / `placeholder_rc_*` and are swapped to cached `building_tc_*` / `building_rc_*` materials, preserving shared caching, thumbnails, ghosts, StaticModelBatcher merging and TeamColorApplier behavior.
- **Tiers/ages:** only `data/buildings/town_center.tres` and `data/buildings/resource_camp.tres` declare `model_key` `building.town_center` / `building.resource_camp`. `skirmish_content_registry.gd` enforces that tier upgrades keep the same `model_key`; ages (`outpost`/`feudal`/`castle`/`imperial`) reference `host_building_id = building.town_center` but have no separate model. All tiers intentionally reuse the recolored model (tier cue is the taller team banner in `BuildingEntity`).

## 3. Palette design (final post-remap albedos)

All new large-surface albedos have `V <= 0.60` and clear saturation; no pale/cream/white large walls, canvas or roofs. Target was max value <= ~0.78 for large surfaces.

### Town Center — warm terracotta/ochre roof, honey/umber timber, weathered sandstone-earth walls, dark warm slate/iron

| Signature id | Albedo | H / S / V | Used for |
|---|---|---|---|
| `tc_plaster_sand` | `#94714c` | 31° / 0.49 / 0.58 | Great hall walls (replaces pale `plaster`) |
| `tc_gable_earth` | `#785a3e` | 29° / 0.48 / 0.47 | Front gable infill |
| `tc_stone_wall` | `#7a6752` | 31° / 0.33 / 0.48 | Keep body, chimneys, plinth tier, tower lantern base |
| `tc_stone_trim` | `#7d6950` | 33° / 0.36 / 0.49 | Tower shaft, belt courses, crenels, steps, lintel, prop slabs |
| `tc_stone_dark` | `#493f36` | 28° / 0.26 / 0.29 | Plinth rim, buttresses, quoins, sills, tower posts |
| `tc_roof_terracotta` | `#9a502e` | 19° / 0.70 / 0.60 | Great hall gable roof (19.7 m², 4.5% area) |
| `tc_roof_tile_dark` | `#733a25` | 16° / 0.68 / 0.45 | Terracotta roof course bands |
| `tc_roof_slate` | `#3d4347` | 204° / 0.14 / 0.28 | Watch tower pyramid roof/cap, dark iron-slate detail |
| `tc_timber_umber` | `#52361f` | 27° / 0.62 / 0.32 | Deep umber frame, braces, door surround, banner poles, logs |
| `tc_timber_warm` | `#744d27` | 30° / 0.66 / 0.45 | Honey/umber door leaf, barrels |
| `tc_timber_light` | `#8a6034` | 31° / 0.62 / 0.54 | Lighter honey door leaf, barrel staves, prop log ends |

Preserved: `team_blue*` banners/shields/flags, brass `gold`/`gold_bright`, dark `iron_dark`, `soot`, warm emissive `window_glow`, chimney `smoke`.

### Resource Camp — weathered olive/dark timber, earthy olive-brown canvas, brown leather, muted moss/rust cloth, copper accents

| Signature id | Albedo | H / S / V | Used for |
|---|---|---|---|
| `rc_canvas` | `#85885c` | 64° / 0.32 / 0.53 | Main ridge tent roof (28.8% area), sack, fallback main tent |
| `rc_canvas_dark` | `#616445` | 66° / 0.31 / 0.39 | Course bands, seams, valance, crates stencil plate, fallback trim |
| `rc_moss_canvas` | `#6e7a4f` | 77° / 0.35 / 0.48 | Pup tent roof (muted moss canvas accent) |
| `rc_linen` | `#8c7a58` | 39° / 0.37 / 0.55 | Bedroll, guy ropes, dark linen (replaces `cloth_cream` V 0.79) |
| `rc_wood` | `#54452f` | 36° / 0.44 / 0.33 | Tent poles, tripod, frames, crate bands |
| `rc_wood_light` | `#6d5638` | 34° / 0.49 / 0.43 | Crates, barrels, cart, lighter poles |
| `rc_leather` | `#5a4230` | 26° / 0.47 / 0.35 | Tent flaps, tie beams (replaces `cloth_brown`) |
| `rc_leather_dark` | `#3d2c20` | 25° / 0.48 / 0.24 | Ridge/eave trim, dark leather seams, shield backs |
| `rc_copper` | `#8f5a32` (M 0.34 / R 0.58) | 26° / 0.65 / 0.56 | Tent finials/knobs, trim bars, shield rims, pennant trims (replaces `gold`) |
| `rc_rust_cloth` | `#7e4631` | 16° / 0.61 / 0.49 | Rust bedroll cloth (replaces `cloth_red`) |

Preserved: `team_blue*` shields/banners/pennants, `gold_bright` emblems/bosses/finials, fire flames `crimson`/`flame_red`, `iron_dark` cook pot/hoops, `soot` tent openings, `bark`/`log_end` firewood, `rock_dark`/`stone_dark` fire ring, `leaf_dark` tufts, warm `window_glow` lanterns.

## 4. Before / after probe results

Headless probe: `godot --headless --path . --script /tmp/opencode/town_colors/probe_materials.gd -- --builder` builds final factory models and direct/fallback builders, computes per-material triangle surface area and HSV/luminance, asserts no near-white surface (albedo `V >= 0.80` & `S <= 0.35`, non-emissive), max `V <= 0.78` for pale surface check, and palette distinctness.

| Metric | Before | After |
|---|---|---|
| Town Center `plaster` (hall walls) | `#c6b594` V 0.78 S 0.25, 6.8% area; X11 sunlit pixel `(252,225,188)` V 0.99 S 0.25 (near-white) | `building_tc_plaster_sand` `#94714c` V 0.58 S 0.49; X11 sunlit pixel `(222,155,84)` H 31° S 0.62 |
| Town Center `stone_light` (tower shaft/steps/crenels) | `#a39b8c` V 0.64 S 0.14, 11.3%; steps pixel `(255,240,214)` V 1.00 S 0.16 | `building_tc_stone_trim` `#7d6950` V 0.49 S 0.36; steps pixel `(241,190,127)` H 33° S 0.47 |
| Town Center roof | `building_roof_slate` `#474b4e` V 0.31 (dark navy slate; no terracotta) | `building_tc_roof_terracotta` `#9a502e` V 0.60 S 0.70 (19.7 m²) + `tc_roof_tile_dark` + `tc_roof_slate` tower |
| Town Center near-white area share | 0.0000 by albedo threshold (but plaster at V 0.78 and stone_light/low-S surfaces rendered 0.99–1.00) | 0.0000; max non-emissive albedo V = 0.60 (roof), wall V = 0.58, steps/trim 0.49 |
| Resource Camp `canvas_dark` (main tent) | `#93846a` V 0.58 S 0.28, 35.8%; shaded X11 pixel `(78,74,80)` neutral grey | `building_rc_canvas` `#85885c` V 0.53 S 0.32 H 64°, 28.8%; shaded X11 pixel `(71,72,63)` H 67° olive |
| Resource Camp `canvas` (roof bands) | `#b9a886` V 0.73 S 0.28 | `building_rc_canvas_dark` `#616445` V 0.39 S 0.31 |
| Resource Camp `cloth_cream` | `#c9bda3` V 0.79 S 0.19 (failed V target) | `building_rc_linen` `#8c7a58` V 0.55 S 0.37 |
| Resource Camp `gold` / `cloth_brown` / `cloth_red` | `#a98c55` / `#78624b` / `#7f463d` | `building_rc_copper` `#8f5a32` / `building_rc_leather` `#5a4230` / `building_rc_rust_cloth` `#7e4631` |
| Fallback Resource Camp (`canvas` 34.7%, `canvas_dark` 16.6%, `cloth_cream`, `gold`) | Shared `canvas` `#d8c9a3` V 0.85 pre-remap / `#b9a886` post-remap | Retinted to `rc_canvas` / `rc_canvas_dark` / `rc_linen` / `rc_wood` / `rc_wood_light` / `rc_copper`; probe 0 failures |
| Dominant hue separation TC vs RC | 2.0° (both warm brown/stone; shared `building_wood_dark` etc.) | 35.7° (`tc` H 28° dark stone vs `rc` H 64° olive canvas); large-surface material ids disjoint |
| `SPECS` count | 91 | 112 (91 original + 21 targeted `tc_*`/`rc_*`; originals unchanged) |

Probe result: `PROBE_RESULT failures=0 spec_count=112`. Team meshes still use `placeholder_team_blue*` (TC 0.7% area + dark/light variants; RC 1.5% + variants).

## 5. X11 screenshots inspected

Display: `DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority`, Godot 4.8, `1280x720`, llvmpipe OpenGL 4.6.

- Before match-lit close-ups (replicated golden-hour Environment/Sun, `PlaceholderModelFactory.build_structure_model` + `TeamColorApplier`, `--team=1`):
  - `/tmp/opencode/town_colors/before/before_town_center.png` — hall walls, gable, steps and tower lantern room read pale cream/near-white; roof near-black slate; castle silhouette clear.
  - `/tmp/opencode/town_colors/before/before_resource_camp.png` — tent roof rendered neutral blue-grey; tan flaps/bedroll; low distinction from generic camp.
- After match-lit close-ups (command `... --script /tmp/opencode/town_colors/capture_town.gd -- --keys=town_center,resource_camp --out=/tmp/opencode/town_colors/after --tag=after --team=1 --mode=single`):
  - `/tmp/opencode/town_colors/after/after_town_center.png` — warm sandstone/earth walls, terracotta hall roof, umber timber frame, dark slate tower roof, preserved team-blue banners/shields and brass trim; no near-white large surfaces. Iteration: first pass had bright ochre walls/steps and dark maroon roof; second pass darkened walls/trim and lifted terracotta.
  - `/tmp/opencode/town_colors/after/after_resource_camp.png` — olive canvas main tent with darker bands, moss pup tent, earthy brown leather flaps (first pass leather rendered bright neon orange on sunlit flap; darkened/desaturated in second pass), dark olive timber poles/crates, copper trim, preserved team-blue banners/shields. Iteration: first pass canvas rendered near-black in shade; second/third pass lifted canvas to readable olive (`#85885c`) with olive-green hue.
- After scene close-ups via real `res://scenes/bootstrap/building_review.tscn` (`/tmp/opencode/town_colors/capture_scene.gd`, 12 frames):
  - `/tmp/opencode/town_colors/after/review_town_center.png` — neutral review lighting confirms warm sandstone + terracotta roof + slate tower, no near-white.
  - `/tmp/opencode/town_colors/after/review_resource_camp.png` — confirms clearly olive/moss canvas tents vs TC terracotta/sandstone at a glance; team blue intact.
- Note: `/tmp/opencode/town_colors/after/after_resource_camp_crop.png` is a crop of the first-pass RC shot (superseded by the final `after_resource_camp.png`).

Honest visual assessment: TC reads as a cohesive warm sandstone/terracotta keep with deep umber timber; RC reads as a darker olive-canvas/leather field camp, clearly distinct from TC at RTS distance and close-up. Sunlit horizontal TC steps and gable still reach high pixel luminance under the warm golden-hour sun (`(241,190,127)` / `(239,167,92)`) but with strong warm saturation and no pale/cream/white look; shaded RC roof reads olive-grey (`H 67°`).

## 6. Validation

| Check | Command | Result |
|---|---|---|
| Syntax check owned scripts | `godot --headless --path . --check-only --script res://scripts/presentation/content/<file>` for `building_material_palette.gd`, `building_core_hall_factory.gd`, `structure_settlement_builders.gd`, `prop_builder.gd` | PASS (exit 0, 0 ERROR/SCRIPT lines each) |
| Content validation | `timeout 120 godot --headless --path . --script res://tools/run_content_validation.gd` | PASSED (0 errors, 0 warnings; 218 .tres scanned) |
| Code hygiene | `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 godot --headless --path . --script res://tests/run_suites.gd` | **2/4 failed**, both in unrelated concurrent WIP files not owned by this task: `lobby_roster_model.gd` (3 untyped public functions) and `skirmish_lobby.gd` (1001 lines budget + 2 untyped public functions). Our 4 touched/inspected scripts are absent from violations and within budget (333 / 772 / 370 / 412 lines <= 1000). |
| Building materials compatibility probe (external temp) | `godot --headless --path . --script /tmp/opencode/building_materials/probe_verify.gd` | `VERIFY failures=0`: 40 buildings, 112 remap ids, team pipeline 18/18 tinted 0 mismatched, props all `building_mats` (`placeholder_mats=0`), static batching merged 24 mats (21 building + 3 team), untouched non-building models still unremapped, shared `wood`/`team_blue` palette unmodified. |
| TC/RC color & distinctness probe | `godot --headless --path . --script /tmp/opencode/town_colors/probe_materials.gd -- --builder` | `PROBE_RESULT failures=0 spec_count=112`; near-white area share 0.0000 for TC, RC, primary and fallback builders; large-surface V <= 0.60; dominant hue delta 35.7°; disjoint large-surface material ids. |
| Whitespace | `git diff --check` (overall and owned tracked files) + trailing-whitespace scan of untracked `building_material_palette.gd` | Clean (exit 0) |

Not run: full test suite, export, heavy gallery/skirmish full-match capture.

## 7. Risks / notes

- `building_material_palette.gd` is an untracked WIP file from another agent at task start; my additions are additive (new `tc_*`/`rc_*` SPECS entries, `source_material`, `retint_model`, `_configure_material` refactor). Existing 91 ids and their values were not edited.
- `retint_model` swaps `material_override` on MeshInstance3D nodes by palette id map; it intentionally does not touch `team_blue*`, emissives or non-mapped ids, and skips `model_exclude` subtrees. Because `PlaceholderModelFactory` also runs `BuildingMaterialPalette.apply_to_model` sequentially on the main thread, preserving `placeholder_<id>` names for `source_material` keeps the swap deterministic.
- TC props are retinted via the TC pass after `PropBuilder.decorate`; PropBuilder's baked mesh cache is unaffected (only per-instance material overrides change). `prop_builder.gd` itself needed no edits.
- Concurrent SCALE-agent WIP changed Resource Camp probe total triangle area during the task (55.57 → 42.78 m²); no geometry/scale was touched by TOWN-COLORS and color area shares/hue checks remain valid.
- Emissive window/lantern panes (`window_glow`) and chimney `smoke` keep existing shared remapped values (intended glow/smoke, not large painted surfaces).
- Hygiene suite cannot be 4/4 until the concurrent menus/settings agent fixes `lobby_roster_model.gd` and `skirmish_lobby.gd`; TOWN-COLORS did not edit those unowned files.
