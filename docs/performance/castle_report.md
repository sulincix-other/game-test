# Castle & Grand Castle — Implementation Report

**Agent:** CASTLE (subagent, no commit/push)
**Revision:** HEAD `a3f9a90` + concurrent WIP worktree (PLACE / AI-STRENGTH / HUD-ANCHORS edits left untouched)
**Goal:** genuine buildable Castle that trains every land soldier any nation can field, is expensive with high HP, fires defensively and upgrades in place (Grand Castle).

---

## 1. Content and rules (data-driven, no world edits)

New files:
- `data/buildings/castle.tres` — `building.castle` "Castle", `model_key = building.castle`, footprint `4.4 × 4.4` (4 tiles, whole 1.1 m multiple), HP `2900`, cost `320w / 320s / 120g`, build time `90s`, population bonus `10`, vision `18 m`, `attack_damage 32`, `attack_range 11.5`, `attack_interval 1.0`, armor `fortified`, damage type default `slash`, `buildable = true`, `tier_level = 1` (default), `blocks_movement = false`, prerequisites `[building.town_center, building.blacksmith]`, tags `[building, castle, fortification]`, `upgrades_to = building.grand_castle`.
- `data/buildings/grand_castle.tres` — `building.grand_castle` "Grand Castle", upgrade-only (`buildable = false`), prerequisites `[]`, same `model_key = building.castle` and `4.4 × 4.4` footprint, HP `3800`, upgrade cost `200w / 250s / 150g`, time `75s`, population bonus `12`, vision `20 m`, `attack_damage 46`, `attack_range 13.0`, `attack_interval 0.85`, `tier_level = 1`, `upgrades_to = ""`, same tags, distinct `role_summary`.

Roster:
- Both definitions list **57 land military unit ids** in deterministic `SkirmishContentRegistry.UNIT_FILES` order: 49 shared land units + all 8 nation-unique land units (2 per nation). Excluded: role `worker` (`unit.worker`, `unit.fishing_boat`) and every naval vessel (10 role-`naval` ships; 11 total water vessels incl. fishing boat).
- Because the list is static, existing world/HUD rules gate it without code edits:
  - `request_train` requires `trains.has(unit_id)` then `is_unit_unlocked` (age cumulative unlocks + own nation only) and `_nation_lock_reason` (`nation_locked` for other nations' uniques).
  - HUD train panels filter by `NationRegistry.get_item_owner_nation` (single + multi-building merge); age-locked tiles are dimmed via `is_unit_unlocked`.
  - World `get_trainable_unit_ids_for_player` returns 45 at Castle Age (43 shared + 2 own) and 51 at Imperial Age (49 shared + 2 own) per nation.

Ages / registry:
- `data/ages/castle.tres`: appended `building.castle` to `unlocked_buildings`.
- `data/ages/imperial.tres`: appended `building.grand_castle` to `unlocked_buildings` (required for upgrade gating + each id unlocked exactly once; `get_buildable_building_ids` still excludes it because `buildable = false`).
- `scripts/application/services/skirmish_content_registry.gd`: `BUILDING_FILES` entries for both ids (after `building.grand_bastion`).
- No placement/build_grid/snap/wall data, `building_definition.gd`, world/application services, AI scripts, HUD menu/multi presenters, maps, existing docs/tools were edited.

## 2. 3D model, HUD icons and wiring

New file:
- `scripts/presentation/content/castle_model_factory.gd` (212 lines, `class_name CastleModelFactory`) — primitive-only low-poly castle, 293 meshes, authored inside the 4.4 m footprint (measured bounds `4.30 × 8.15 × 4.34 m` W×H×D, min y = 0.0, front gate +Z). Parts: raised plinth/paved yard and front step, dark stone crenellated curtain walls with stone walk trims/merlons and arrow slits, four round corner towers (taller front pair) with slate cone roofs, gold finials and team pennants, gatehouse with dark arch portal, oak doors, iron portcullis bars/teeth/crossbars, gold band, blue/gold crest, twin gate turrets with terracotta cone roofs, central square keep with base/buttresses/string course/hanging `BuildingVisualKit.banner` team_blue cross banner, upper belfry with glowing arched windows on all faces, crenellated parapet, slate hip roof with terracotta rib, gold finial/pole/team pennant, stone chimney with smoke, two flanking braziers, courtyard crates/barrel/sack and a terracotta side awning. Uses only existing `BuildingMaterialPalette` ids (`stone`, `stone_dark`, `stone_light`, `roof_slate`, `roof_red`, `wood_dark`, `wood`, `iron_dark`, `gold`, `gold_bright`, `window_glow`, `soot`, `smoke`, `flame_*`, `ember_*`, `roof_red`) plus `team_blue*` (untouched by the muted remap). No new palette entries; no large pale `plaster/ivory` surfaces.

Shared presentation edits (targeted):
- `scripts/presentation/content/structure_model_factory.gd`: routes `building.castle` and `building.grand_castle` to `CastleModelFactory.build()`.
- `scripts/presentation/content/placeholder_model_factory.gd`: `STRUCTURE_KEYS` + `DISPLAY_NAMES` entries for both keys ("Castle", "Grand Castle"). `building.grand_castle` is an alias handled by the same model so review/thumbnail lookups by building id work.
- `scripts/presentation/content/model_scale_policy.gd`: `BUILDING_SCALES` entries `1.00` for both keys (stays inside the 4.4 m footprint).
- `scripts/presentation/skirmish/hud_icon_catalog.gd`: `KNOWN_KEYS` entries both keys (feeds `SkirmishHudIcons.KNOWN_KEYS` and dynamic prewarm).
- `scripts/presentation/skirmish/hud_icon_buildings.gd`: vector 48×48 glyphs — `building.castle` (two slate-roofed round towers, crenellated keep, dark gate/portcullis, red roof, blue pennant, lit windows) and `building.grand_castle` (castle glyph + gold crown, side pilasters and gold base trim).
- `scripts/presentation/skirmish/skirmish_hud_format.gd`: `BUILDING_ORDER` fallback includes `building.castle` (never `grand_castle`); `BUILDING_DISPLAY_NAMES` adds both.
- `scripts/presentation/content/content_gallery.gd`: `BUILDING_ORDER` adds `building.castle`, `ROW_BUILDINGS_1` adds it (row heading range 0..11), exhibit count comments updated 130 → 131.
- `scripts/presentation/content/building_review.gd`: `BUILDING_KEYS` adds `building.castle` and `building.grand_castle`.
- Help content was not edited: age help rows already enumerate `unlocked_buildings` dynamically, so Castle / Grand Castle appear under Castle Age / Imperial Age unlocks automatically.

## 3. Tests

New file: `tests/unit/test_castle_rules.gd` (332 lines, 5 tests) — all pure/headless-safe:
1. `test_castle_definitions_and_stats` — validation, ids/names/model key/footprint/tags/armor, buildable vs upgrade-only, prerequisites, tier metadata, costs (320/320/120; upgrade 200/250/150), build times (90/75), HP ranges (2900 / 3800), pop (10 / 12), vision (18 / 20), attack (32 / 46), range (11.5 / 13), interval (1.0 / 0.85), monotonic upgrades, unique role summaries across all buildings.
2. `test_castle_trains_every_land_military_unit` — computes expected list from registry order (57), exact equality for both tiers, no duplicates, excludes worker/fishing boat/11 naval vessels, includes 49 shared + all 8 nation uniques.
3. `test_castle_age_nation_gating_helper` — registry-driven gating helper across all 4 nations and 3 ages: at Imperial each nation gets 51 (49 shared + 2 own), at Castle 45 (43 shared + 2 own; 6 imperial shared locked), rival uniques rejected at every age, own uniques locked at Outpost and unlocked by Castle, worker/naval rejected.
4. `test_castle_registry_age_and_ui_wiring` — `validate_building_tree()` and `validate_ages()` empty; unlocking ages (Castle Age order 3 / Imperial Age order 4), each id unlocked exactly once; buildable list includes castle, excludes grand castle; display names match `SkirmishHudFormat` / `PlaceholderModelFactory`; icon keys known and draw >150 opaque pixels; gallery/build-bar order excludes grand castle.
5. `test_castle_model_grounded_footprint_and_materials` — model keys known, scale 1.0, measured bounds ≤ 4.41 m in X/Z, min y ≥ -0.02, height > 6.5 m, ≥90 meshes, materials are remapped `building_*` or `placeholder_team_blue*` and team material present.

Commands (exact):
- `SUITES="res://tests/unit/test_castle_rules.gd" timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd` → **5 tests, 0 failed**.
- `SUITES="res://tests/unit/test_castle_rules.gd,res://tests/unit/test_wall_upgrade_economics.gd" ...` → **10 tests, 0 failed** (wall upgrade economics unaffected).
- `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd` → **PASSED (0 errors, 0 warnings, 17 info; 220 .tres scanned; buildings=49)**.
- `SUITES="res://tests/unit/test_code_hygiene.gd" ...` → **4 tests, 0 failed**.
- `--headless --check-only --script res://...` on all 11 new/changed `.gd` files → exit 0 each.
- `git diff --check` → exit 0.
- Editor class cache refresh (`--headless --editor --quit`) → exit 0.

Temp world probe (`/tmp/opencode/castle/probe_world.gd`, log `probe_world.log`): **107 PASS / 0 FAIL**
- World configured with nations `{1: nation.aurelith, 2: nation.ironvale}`, starting age `age.castle`, fog off, auto-attack off, heroes off, AI disabled.
- Castle unlock/buildable list/prereq checks: unlocked in Castle Age; Grand Castle locked; buildable list offers Castle and hides Grand Castle; `can_build_building` rejects with `missing_prerequisite` (`building.blacksmith`) until Blacksmith exists; after TC + Blacksmith `can_build_building` ok.
- Genuine worker construction: `request_build` charged exactly 320w/320s/120g; worker-built site completed in **181.23 s** (definition `build_time_seconds = 90`; default worker effective build power is 0.5× so wall-clock is ~2× — same as other buildings). Resolved Castle stats in Castle Age for Aurelith: max HP **2871.0** (2900 × age 1.1 × nation 0.9), attack **32.0**.
- Training: `get_trainable_unit_ids_for_player(1, castle)` = 45 (43 shared + `dawnblade` + `luminarch`); rival uniques (`ironbreaker`, `runebreaker`, `thornstalker`, `stagrider`, `dune_lancer`, `sandcaller`), worker-role (`worker`, `fishing_boat`), naval (`war_galley`, `transport_ship`) not offered; imperial shared `paladin` age-locked. `request_train` accepted `militia`, `knight`, `dawnblade`, `luminarch`; rejected `ironbreaker`/`runebreaker` → `nation_locked`, `war_galley`/`fishing_boat`/`worker` → `cannot_train`, `paladin` → `age_locked`. Ironvale player 2: trainable list 45 with own `ironbreaker`/`runebreaker`, no Aurelith uniques; accepted own + militia, rejected rival uniques with `nation_locked`.
- Auto-fire (Castle Age): first tick after spawning hostile target in range dealt **32.00** damage (= resolved attack), started **1.000 s** cooldown; no second hit during 0.5 s interim, second hit after 1.0 s dealt **32.00**; no damage before interval.
- Upgrade gate: in Castle Age `can_upgrade_building_to(..., building.grand_castle)` → `age_locked`; upgrade request rejected `age_locked`. Advanced to Imperial Age through standard flow (completed TC + Blacksmith + Barracks + Workshop, `request_advance_age`, 25 s base timer → **21.77 s** measured with Aurelith's +15% research speed) — Grand Castle unlocked and still not directly buildable (`not_buildable`).
- Upgrade: world cost `{wood:200, stone:250, gold:150}`, time `75.0 s`, single option available; 199 wood rejected `not_enough_resources`; exact cost charged to zero; progress after one 1/30 s tick = `0.000444` (= (1/30)/75); auto-fire paused while upgrading; upgrade completed in **74.97 s** (matches 75 s).
- Post-upgrade: definition `building.grand_castle` "Grand Castle", same `model_key = building.castle`, same footprint and 57-entry train list, no further upgrade options. Resolved Imperial stats for Aurelith: max HP **3933.0** (3800 × 1.15 × 0.9; health restored to full 3933.0, up from 2871.0), attack **50.60** (46 × 1.10 Imperial tower damage; up from 32.0). `get_trainable_unit_ids_for_player` at Imperial = 51; `request_train(unit.paladin)` accepted at Imperial (was `age_locked` at Castle), rival unique still `nation_locked`.
- Upgraded auto-fire: hit **50.60** (= resolved attack, > 32.0), cooldown started at **0.850 s**, no second hit before 0.85 s, second hit after 0.85 s matched 50.60; fired at a target at **12.31 m** (outside old 11.5 m range, inside new 13.0 m range).

Temp network/mirror probe (`/tmp/opencode/castle/probe_network.gd`, log `probe_network.log`): **34 PASS / 0 FAIL**
- `NetworkMatchMirror` + `NetworkHudWorld` with roster slot nations Aurelith (p1) / Ironvale (p2), snapshot with `building.castle` entities for both and `age.castle`.
- Mirror unlocks Castle in Castle Age, locks Grand Castle, buildable list offers Castle only; own nation uniques unlocked, rival uniques locked for each player; imperial shared units age-locked; HUD nation filter over the 57-entry static list yields 51 tiles (49 shared + 2 own) and HUD unlock gate yields 45 active tiles at Castle Age / 51 at Imperial Age; rival uniques and worker/naval never offered.
- Mirror upgrade option for Grand Castle at Castle Age: unavailable `age_locked`, cost 200/250/150, time 75 s; at Imperial Age available; mirror query cost/time match; 199 wood snapshot rejects affordability with `not_enough_resources`. Mirror Castle entity renders "Castle".

## 4. Visual evidence (X11, inspected)

`DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority`, `building_review.tscn` via `/tmp/opencode/castle/capture_review.gd` (1280×720), plus icon sheet and dynamic prewarm probe.

| File | Inspected | Notes |
|---|---|---|
| `/tmp/opencode/castle/castle_review_3q.png` | yes | Castle 3/4: keep, 4 corner towers, twin terracotta gate turrets, hanging blue banner, gate/portcullis, team pennants, braziers; header `footprint 4.4 × 4.4 · 293 meshes · bounds 4.30 × 8.15 × 4.34 m · 38 building keys`. |
| `/tmp/opencode/castle/castle_review_front.png` | yes | Front: gatehouse arch, portcullis, crest, keep banner, belfry arch window, slate roof + gold finial/pennant, symmetric towers. |
| `/tmp/opencode/castle/castle_review_top.png` | yes | Top: crenellated curtain wall ring, courtyard, keep roof, four corner towers + gate turrets, chimney, awning, props all inside footprint. |
| `/tmp/opencode/castle/castle_review_back.png` | yes (captured) | Rear 3/4 (az 215°) checks back wall, chimney, crates/barrel. |
| `/tmp/opencode/castle/grand_castle_review_3q.png` | yes | Grand Castle key loads through the shared `building.castle` model + building_review subtitle "Grand Castle — building.grand_castle", stats from `grand_castle.tres`. |
| `/tmp/opencode/castle/castle_icons.png` | yes | 4× nearest-neighbour sheet: Castle icon (1534 opaque px) and Grand Castle icon (1582 opaque px, gold crown/pilasters/base trim). |

Dynamic prewarm probe (`/tmp/opencode/castle/probe_icons_x11.gd`, log `probe_icons_x11.log`): **0 failures** — `opengl3` renderer; both keys in `IconThumbnailCache.collect_icon_keys()`; `has_3d_source = true`; `IconThumbnailCache.preload_many([castle, grand_castle])` completed `pending=0 cached=2 failed=0`; icon sprites `139×139` for both; `BuildingThumbnailCache` 3D thumbnails `109×109` for both. (Grand Castle resolves its icon spec to model key `building.castle` with its own `source_key`, so both tiles cache independently.)

Honest assessment: silhouette reads clearly as a fortified medieval castle (tall central keep + belfry, 4 round towers with conical roofs, gatehouse, banners); muted stone/grey-slate/terracotta/team-blue palette holds. Under `building_review`'s cool high-exposure rig the `stone` towers/keep still read light cream, similar to other stone buildings in that scene (e.g. Grand Bastion); skirmish golden-hour lighting and the muted `building_*` materials keep it warm grey-brown (dark curtain walls vs lighter keep in the latest capture). No clipping/overlap seen; model stays inside 4.4 m footprint and grounds at y=0.

## 5. Known limits / notes

- **Grand Castle visual differentiation**: both tiers share `model_key = building.castle` and keep default `tier_level = 1` per the design constraint (avoids tier validator requiring a new unit beyond Tier I). Consequently `BuildingEntity.get_tier_banner_height()` stays at tier-1 height for Grand Castle (banner height derives from `definition.tier_level`); the upgrade is identified by HUD name, gold-trimmed vector icon, inspect subtitle and stronger combat stats, not a taller banner or separate mesh.
- **NationRegistry.validate_registry unused rule**: the shared Castle lists all four nations' unique land units, so the currently *uncalled* `NationRegistry.validate_registry()` helper would flag "shared building trains nation-unique unit" if someone later wires it into validation. The live `ContentValidator` / `run_content_validation.gd` reports 0 errors/warnings because it uses `tools/validators/reachability.gd`, and runtime/HUD gating (`_nation_lock_reason`, `is_unit_unlocked`, train-panel nation filter) prevents cross-nation training/offering. Left `nation_registry.gd` untouched (out of ownership / not required); flag for a follow-up if that helper is ever enabled (e.g. allow shared full-roster trainers or scope the rule to nation-unique buildings).
- **AI**: AI scripts were not modified (out of ownership); AI construction/production planners do not plan or upgrade Castles automatically yet. A follow-up could add `building.castle` to AI build plans and use it as a late-game production/defense building.
- **Castle Age UI**: build bar offers Castle through `get_buildable_building_ids_for_player` (world returns all shared buildables; HUD dims age/prereq-blocked entries with "Unlocks in Castle Age" / "Requires Blacksmith"); no HUD menu presenter edits were needed. Help rows update automatically via age unlock lists; no manual castle help row added (avoids conflict with PLACE agent's placement help edits).
- **Construction wall-clock**: definition build time is 90 s; a single default worker completes it in ~181 s measured (0.5× effective build power), consistent with other buildings of this cost class; more workers or build-speed bonuses shorten it.
- New `.gd.uid` files were generated for the two new scripts by the editor refresh; left untracked (no commit per instruction). Temporary probes/screenshots/logs live outside the repo under `/tmp/opencode/castle/`.

## Parent validation (Rev 85, 2026-12-29)

- Editor class-cache refresh exit 0; content validator PASS **220 `.tres`, 0 errors/0 warnings** (49 buildings, 69 units, 9 registries/176 entries, 17 info); full `tests/run_tests.gd` PASS **20 suites / 127 tests / 0 failed / 8,173 assertions** (incl. `tests/unit/test_castle_rules.gd` 5 tests); `bash tools/run_fast_checks.sh` PASS 4/4 (24 s); hygiene 4/4; `git diff --check` clean.
- X11 final `skirmish_match` smoke PASS (1280×720, err=0, units_p1=4, world=true); parent inspected `/tmp/opencode/castle/castle_review_3q.png`; Web export exit 0 (wasm 32,012,415 B / pck 11,193,316 B / total 41.54 MiB) + WebGL SwiftShader 0 errors.
- Known limit retained: Castle/Grand Castle share `model_key = building.castle` and `tier_level = 1` (same mesh/banner); AI planners still do not plan/upgrade Castles.
