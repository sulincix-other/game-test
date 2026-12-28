# World / model / controls polish (2026-12-28)

Four user requests landed together with the behind-building markers and
worker-walk planting.

## 1. Q/E camera rotation removed

Request: "Q ve E tuşları ile harita döndürmeyi kaldır."

- Removed `camera_rotate_left`/`camera_rotate_right` input actions from
  `project.godot`; `RtsCameraController._process` no longer polls rotation so
  the RTS yaw stays at its authored `starting_yaw_degrees` (35°) for the whole
  match.
- Retired `camera_rotate_speed` from `GameSettings` defaults/keys/sanitize and
  the Settings CAMERA group ("Rotate speed" slider removed); removed Rotate
  left/right rows from `KeyBindingService` (40 managed actions now) and the
  Help controls list.
- Programmatic `RtsCameraController.rotate_by()` remains for scripted/tests
  only.
- Tests updated: `test_input_map` (asserts actions gone and Q/E do nothing),
  `test_camera_controller` (new `test_q_and_e_do_not_rotate_camera`; focus test
  only pan/zoom), `test_game_settings`, `test_settings_menu`,
  `test_pause_menu`, `test_chat_focus_shortcuts` (yaw stays fixed after chat
  blur).

## 2. AI building spacing

Request: "AI binaları fazla yan yana inşa ediyor. bina inşa konumunu biraz
aralık bırakarak yapsın."

- `SkirmishAiController.AI_BUILDING_SPACING_GAP = 2.2` m (two 1.1 m tiles) of
  clear footprint gap between the AI's buildings, versus the bare world
  `PLACEMENT_GAP = 0.4` m. `_ai_placement_has_spacing()` checks the snapped
  candidate OBB against every live own building (including sites and Town
  Center) using rotated OBBs; called from main ring search,
  Field/Farm aura search and Dock shore search.
- Placement rings extended to 21/26 m so spaced bases still find valid spots.
- Test: `tests/unit/test_ai_building_spacing.gd` — places three AI Barracks
  around the Town Center via `_find_placement` and asserts each clears the
  Town Center and earlier buildings by ≥2.15 m while passing server placement.

## 3. Fish model simplified to fish only

Request: "balık modelinin base kısmı olmasın. sadece balıklar olsun. sazlık
gibi detaylar olmasın."

- `FishShoalModel.build()` now creates only the five tapered fish (`Fish0`..
  `Fish4`, each with `Tail`, dorsal/pectoral fins, eyes, mouth, varied
  blue/silver/navy/gold/cream palettes) positioned near the water surface;
  removed water/sand disc, ripples, splashes, lilies, reeds, pebbles, moss and
  team-blue claim marker. `FishShoalAnimator`/tracker still drive the fish and
  tails (ripple/splash channels remain harmless optional arrays).
- Model/gallery tests updated: fish-only assertions (no `Ripple0`/`Splash0`/
  `Reeds`/`Lilies`/`Pebbles`, no water/foam or team-blue materials), compact
  height allowance. Also repaired stale 126-model gallery/sapling fixtures
  (131 models, 5 sapling exhibits, generic sapling distinct model, gallery
  fit verified at 1600×900).

## 4. Single sheep, no lamb

Request: "koyun modelinde tek koyun olsun yavrusu olmasın."

- `SheepModelBuilder.build_sheep()` builds only the ewe (centered at x=0);
  removed lamb constants and `_build_lamb()` (no `Lamb`/`LambBody` nodes).
- `SheepAnimator.REQUIRED_PIVOTS` reduced to the 8 ewe pivots; optional legacy
  lamb rig binding only when all 7 lamb pivots exist; lamb pose channels stay
  zero when absent; `get_pivot_snapshot()["lamb_visible"]` is false.
- Tests updated (`test_sheep_animator`, `test_content_models`,
  `test_sheep_presentation` wording): single-sheep bounds/mesh count, no lamb
  assertions while grazing/walking/carried/fleeing/carcass.

## Verification

- `test_behind_building_marker.gd` 3/3 PASS; `test_ai_building_spacing.gd` 1/1
  PASS; `test_input_map.gd` 5/5; `test_camera_controller.gd` 13/13;
  `test_game_settings.gd` 9/9; `test_settings_menu.gd` 9/9;
  `test_key_binding_service.gd` 6/6; `test_pause_menu.gd` 8/8;
  `test_chat_focus_shortcuts.gd` 2/2; `test_content_models.gd` 20/20; `test_sheep_animator.gd` 13/13;
  `test_sheep_presentation.gd` 11/11; `test_fish_shoal_animation.gd` 6/6;
  `test_skirmish_hud_pass3b.gd` 7/7; `test_skirmish_net_sync.gd` 14/14;
  `test_building_construction_stages.gd` failing method 1/1; fog culler method
  1/1; visibility culling 18/18; hero camera rerun 2/2; loading/help/icons
  21/21; validator PASSED; hygiene 4/4 LAST (hero scene profile + network
  marker bridge extracted; over-budget scripts trimmed).

## Hygiene budget splits

- `hero_view_scene_profile.gd` extracted hero depth-fog/shadow profile from
  `visibility_culling_controller.gd` (997 lines).
- `network_behind_marker_bridge.gd` owns network marker layer lifecycle
  (`network_skirmish_match.gd` 992 lines); compacted verbose blocks in
  `hero_skill_service.gd` (999), `hero_third_person_controller.gd` (999),
  `test_valley_map.gd` (996).
