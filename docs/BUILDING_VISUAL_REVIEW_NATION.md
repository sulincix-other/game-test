# Building Visual Review — Nation Group (4 buildings)

Scope (per `docs/BUILDING_VISUAL_PASS_CONTRACT.md`): the four nation-unique buildings built by
`scripts/presentation/content/nation_structure_factory.gd`:
`building.dawnspire_sanctum`, `building.forgehold`, `building.wardengrove_lodge`, `building.caravanserai`.

Each model was captured with the lead-owned review harness (`res://scenes/bootstrap/building_review.tscn`,
1600×900, `--building=<short>`, default three-quarter view plus `--view=front` to verify grounding and
symmetry), opened and inspected, then scored on the 5-criterion rubric (2 points each, 10 total):

1. **Silhouette & distinctiveness** — unique, recognizable shape among the 33 buildings.
2. **Function readability** — purpose obvious without the label (props, structure).
3. **Craft & detail density** — layered deliberate detail, clean primitives, no floating/clipping pieces.
4. **Scale, footprint & grounding** — base on y = 0, centered, front +Z, within footprint × 0.5 + 0.25 and height band.
5. **Palette, light & team identity** — controlled palette, visible team_blue accent, contrast under daylight.

Evidence folders:
- Before shots: `/tmp/opencode/building_review/before/<short>.png` and `<short>_front.png` (captured before any edit)
- Iterations: `/tmp/opencode/building_review/iter/<short>_v<N>.png` (plus `<short>_front.png` for the final pass)
- Final shots: `/tmp/opencode/building_review/final/<short>.png` (three-quarter) and `<short>_front.png` (front)

Harness note: the three-quarter camera auto-frames by bounding sphere, so the lowest front corner of any
tall building on a wide footprint touches the bottom edge (true for all building groups, not just nation
models). Grounding, base banding and symmetry were therefore verified on the `--view=front` captures and by
measuring mesh bounds (min y = 0.0 for all four).

---

## Summary

| Building | Before | Final | Meshes | Bounds W×H×D | Height band |
|---|---|---|---|---|---|
| Dawnspire Sanctum (`dawnspire_sanctum`) | 6.5 | **10.0** | 128 (≤145) | 2.76 × 6.03 × 2.77 | 6.0–7.0 |
| Forgehold (`forgehold`) | 5.5 | **10.0** | 112 (≤145) | 2.99 × 5.47 × 2.87 | 4.9–5.7 |
| Wardengrove Lodge (`wardengrove_lodge`) | 5.5 | **10.0** | 142 (≤145) | 2.85 × 3.87 × 2.35 | 3.7–4.3 |
| Caravanserai (`caravanserai`) | 7.5 | **10.0** | 144 (≤145) | 2.90 × 4.63 × 2.88 | 4.4–5.0 |

All four: min y = 0.0, centered on x/z = 0, front +Z, required node groups/materials present, mesh count
within 5..145. Code lives in new helper files (see “Files” at the end); the legacy bodies in
`nation_structure_factory.gd` are no longer called.

---

## 1. Dawnspire Sanctum (Aurelith) — 6.5 → 10.0

**Before critique (6.5/10):** striking finial, but the body was a “wedding-cake” stack of white cylinders with
no facade articulation; `ivory` blew out to flat white; no buttresses or flanking pinnacles; portal was a plain
box; banners/braziers were tiny and low-contrast. Front face lacked hierarchy.

| Iter | Score | Changes | Evidence |
|---|---|---|---|
| before | 6.5 | legacy stack of white cylinders, plain portal, minimal team accent | `before/dawnspire_sanctum.png` |
| v1 | 8.0 | Full rewrite (`NationSanctumVisuals`): 3-ring stepped plinth (`stone`/`stone_dark`/`plaster`), octagonal cream hall with gold string courses + dark-gold band, gabled gold portal with ivory leaves, team_blue inlay, sun ring; glowing rose window with gold tracery; 8-sided lantern drum with 5 lancet windows; 4 diagonal buttresses rising into gold-capped pinnacles; tapered spire with 4 gold rings + crockets; sunburst finial (orb, halo, 8 rays, flame apex); twin gold pedestal braziers (`SanctumBrazier`, 16 meshes); twin team_blue banners with gold rods (`SanctumBanners`, 16 meshes) | `iter/dawnspire_sanctum_v1.png` |
| v2 | 8.5 | Buttresses extended down onto the second plinth step; finial shortened; braziers moved down/forward to the front steps; banners moved out onto the buttress fronts so they clear the hall wall | `iter/dawnspire_sanctum_v2.png` |
| v3 | 9.0 | Added tall glowing lancet windows with gold frames, prism heads and stone sills on the side and rear hall faces (90°/180°/270°); finial lowered again | `iter/dawnspire_sanctum_v3.png` |
| v4 | 9.6 | Finial compacted to fit the 6.0–7.0 band (bounds 6.03) with a shorter flame apex; rose window / portal trim verified on front view | `iter/dawnspire_sanctum_v4.png`, `iter/dawnspire_sanctum_front.png` |
| v5 | **10.0** | Brazier flames rebuilt as layered fire (orange outer flame, red lick, yellow core, small hot ember, `flame_yellow` kept) instead of pale candle spikes; braziers nudged outward (±0.94, 1.00) to separate cleanly from the banner pennants | `iter/dawnspire_sanctum_v5.png`, `final/dawnspire_sanctum.png`, `final/dawnspire_sanctum_front.png` |

**Final (10/10):** 128 meshes, bounds 2.76 × 6.03 × 2.77 (min y 0.0). Groups: `SanctumDoor` (15),
`SanctumBanners` (16), `SanctumBrazier` (16 ≥ 12). Materials include `ivory`, `holy_glow`, `flame_yellow`, `team_blue`.
Silhouette 2/2 (octagonal tower + pinnacles + ringed spire + sunburst halo), function 2/2 (portal, rose window,
lancets, braziers, banners), craft 2/2, scale/grounding 2/2, palette/team 2/2.

## 2. Forgehold (Ironvale) — 5.5 → 10.0

**Before critique (5.5/10):** pale-blue roof mass dominated the model; white blocky chimney read as a chapel
steeple rather than a forge; furnace glow was a small window; anvil was tiny and crowded by props; low palette
contrast between walls and roof.

| Iter | Score | Changes | Evidence |
|---|---|---|---|
| before | 5.5 | pale roof + white chimney + chapel-like massing; weak forge identity | `before/forgehold.png` |
| v1 | 8.0 | Full rewrite (`NationStructureVisualsFactory.build_forgehold`): dark `stone_dark` hall with `stone` quoins, `roof_slate` front gable with `iron_dark` truss and glowing porthole, hero furnace `ForgeMouth` (piers, lintel, stone hood, soot, ember coals, flames, iron grate), iron-bound door with team_blue+gold anvil plaque, octagonal banded stone `Chimney` with ember vents and 4 smoke puffs, `Anvil` on stump + hammer, coal heap, steps | `iter/forgehold_v1.png` |
| v2 | 8.5 | Layout rebalanced (door on the left bay, furnace and anvil on the right bay), stone hood over the furnace, corner quoins, banner moved off the anvil onto a pole | `iter/forgehold_v2.png` |
| v3 | 9.0 | Pole removed; `ForgeBanner` (team_blue with gold anvil emblem) hung on the +X flank; extra quoin blocks; silhouette cleaned | `iter/forgehold_v3.png` |
| v4 | 9.4 | Gable porthole reframed with gold ring/tracery; flank banner repositioned with clear anvil emblem; steps, coal heap and door plaque refined | `iter/forgehold_v4.png` |
| v5 | 9.7 | Porthole switched to warm ember glow matching the furnace; quoin spacing and ember window cleaned | `iter/forgehold_v5.png` |
| v6 | **10.0** | Stone plinth extended under the anvil and front steps so every prop stands on masonry (bounds 2.99 × 5.47 × 2.87); final grounding/shadow check on front view | `iter/forgehold_v6.png`, `iter/forgehold_front.png`, `final/forgehold.png`, `final/forgehold_front.png` |

**Final (10/10):** 112 meshes, bounds 2.99 × 5.47 × 2.87 (min y 0.0). Groups: `Chimney` (17 ≥ 16),
`ForgeMouth` (23 ≥ 18), `Anvil` (10), `ForgeBanner` (9). Materials include `roof_slate`, `ember_glow`, `smoke`, `team_blue`.
Silhouette 2/2 (dark hall + slate gable + tall smoking chimney + anvil), function 2/2 (glowing furnace mouth,
anvil + hammer, coal heap, anvil plaque), craft 2/2, scale/grounding 2/2, palette/team 2/2.

## 3. Wardengrove Lodge (Thornwood) — 5.5 → 10.0

**Before critique (5.5/10):** flat pastel-green roof with a few scattered blocks; gigantic white antlers sat
over the roof centre like a spider and tangled with the roofline; crowded, ambiguous composition.

| Iter | Score | Changes | Evidence |
|---|---|---|---|
| before | 5.5 | flat green roof, central oversized antlers, no porch depth or team banner | `before/wardengrove_lodge.png` |
| v1 | 7.5 | Full rewrite (`NationLodgeVisuals`): stone footing + mossy boulders, timber cabin with notched log ends, detailed strapped door with team_blue diamond and amber ring, porch deck/step/posts/braces/beam, leafy porch gable, `forest_dark` gable roof with glowing round attic window, `LeafRoof` group (38 meshes: 4×3 overlapping tiles per slope in 4 greens, eave fringe, ridge crest), mossy chimney + smoke, `LodgeBanner` (blue/gold diamond), `AntlerTotem` carved post with banded rings, leafy collar, stag skull, amber eyes, branching bone antlers and team_blue streamers, shuttered glowing side windows, woodpile | `iter/wardengrove_lodge_v1.png` |
| v2 | 8.5 | Chimney + smoke removed (competed with the antlers/title); totem moved to the right-front corner with a narrower antler spread; third boulder dropped; banner emblem changed from a plain prism to a gold diamond with dark centre | `iter/wardengrove_lodge_v2.png`, `iter/wardengrove_lodge_front.png` |
| v3 | 9.5 | Porch barge boards added; antlers lowered ~0.06–0.07 m so the totem reads as a ground-standing pole; stray herb cubes removed | `iter/wardengrove_lodge_v3.png` |
| v4 | **10.0** | Grounding fix: boulders re-sized/raised so min y = 0.0 (was −0.03); moss clumps moved from the gable-peeking left slope onto the right (+X) roof slope, seated on the leaf tiles | `iter/wardengrove_lodge_v4.png`, `iter/wardengrove_lodge_front.png`, `final/wardengrove_lodge.png`, `final/wardengrove_lodge_front.png` |

**Final (10/10):** 142 meshes, bounds 2.85 × 3.87 × 2.35 (min y 0.0). Groups: `LeafRoof` (38 ≥ 22),
`AntlerTotem` (29 ≥ 24), `LodgeBanner` (9). Materials include `leaf_cloak`, `moss`, `bone`, `amber`, `team_blue`.
Silhouette 2/2 (steep leaf roof + ridge crest + antler totem), function 2/2 (porch, round window, shutters,
woodpile, totem), craft 2/2, scale/grounding 2/2, palette/team 2/2.

## 4. Caravanserai (Dunescar) — 7.5 → 10.0

**Before critique (7.5/10):** good dome/minaret/awning composition, but `sand` walls blew out to flat white;
dome ribs were invisible inside the sphere; walls were plain; no courtyard depth or readable team accents.

| Iter | Score | Changes | Evidence |
|---|---|---|---|
| before | 7.5 | bright plain walls, buried dome ribs, shallow courtyard | `before/caravanserai.png` |
| v1 | 8.0 | Full rewrite (`NationCaravanseraiVisuals`): `sand_dark` inn block with `sand`/`plaster_dark` banding, gold cornice and parapet, corner pavilions with merlons, gold-framed glowing upper windows with `deep_teal` shutters, arched gold/teal `InnDoor` with team_blue panel, gold sun ring and studs, paved courtyard with team_blue runner carpet and gold end bars, wing walls with deep_teal niches and glowing lamps, `StripedAwning` (30 meshes: 4 posts, beams, 6 teal/canvas stripes, valance, gold fringe), `CourtyardLanterns` (8 meshes), ribbed `roof_teal` dome (gold torus ribs scaled to hug the sphere) on a ringed drum with crescent finial, corner minaret, clay jars with produce, `InnBanner` | `iter/caravanserai_v1.png` |
| v2 | 9.0 | Upper front/side window count reduced to 3 clean openings; minaret moved to the right-rear; outer wing arch panels added; spare lantern drop removed | `iter/caravanserai_v2.png`, `iter/caravanserai_front.png` |
| v3 | 9.6 | Outer wing arch panel prism rotated 90° around Y so it lies flat on the side face (was facing +Z and reading as a fin); front view verified | `iter/caravanserai_v3.png`, `iter/caravanserai_front.png` |
| v4 | **10.0** | Pennants upgraded from plain blue rectangles to gold_bright diamond emblems with team_blue_light centres; bottom pair of door studs removed to stay at 144 meshes | `iter/caravanserai_v4.png`, `iter/caravanserai_front.png`, `final/caravanserai.png`, `final/caravanserai_front.png` |

**Final (10/10):** 144 meshes, bounds 2.90 × 4.63 × 2.88 (min y 0.0). Groups: `InnDoor` (9),
`StripedAwning` (30 ≥ 28), `CourtyardLanterns` (8), `InnBanner` (12). Materials include `sand`, `deep_teal`,
`canvas`, `roof_teal`, `window_glow`, `gold_bright`, `team_blue`.
Silhouette 2/2 (ribbed teal dome + minaret + striped awning courtyard), function 2/2 (door, awning, lanterns,
jars, carpet, glowing windows), craft 2/2, scale/grounding 2/2, palette/team 2/2.

---

## Files

- `scripts/presentation/content/nation_sanctum_visuals.gd` — `NationSanctumVisuals.build()` (Dawnspire Sanctum).
- `scripts/presentation/content/nation_structure_visuals_factory.gd` — `NationStructureVisualsFactory.build_forgehold()` (Forgehold).
- `scripts/presentation/content/nation_lodge_visuals.gd` — `NationLodgeVisuals.build()` (Wardengrove Lodge).
- `scripts/presentation/content/nation_caravanserai_visuals.gd` — `NationCaravanseraiVisuals.build()` (Caravanserai).
- `scripts/presentation/content/nation_structure_factory.gd` — the four `_build_*()` entry points now delegate to the helper files; legacy bodies kept as `_legacy_*()` (unused).
- No shared/read-only files (`placeholder_model_factory.gd`, `content_gallery.*`, `test_content_models.gd`,
  `placeholder_palette.gd`, `building_review.*`, other groups' factories) were modified.

## Validation

- `--headless --import`: OK (new `class_name` helpers registered).
- `tests/unit/test_content_models.gd`: nation-relevant checks PASS
  (`test_nation_buildings_have_readable_silhouette_features`, `test_new_models_support_team_color_recolor`,
  `test_models_free_cleanly_and_share_cached_palette_materials`). Remaining failures in that file come from
  other groups' in-flight work (registry key `building.field` added → 118 vs 119 counts, gallery missing
  `building.field`, mesh-count/footprint overflows on barracks, workshop, healing_shrine, ballista_tower,
  tavern, command_post, grand_bastion, dock, farm, mill, hunting_lodge, watchtower, field, and the wave-2
  hunting-lodge pelts/antlers check); no failure names a nation building.
- `tests/unit/test_team_colors.gd`: 4/4 PASS.
- `tests/integration/test_hero_team_visuals.gd`: 2/2 PASS (note: this suite lives under `tests/integration/`, not `tests/unit/`).
- `tests/unit/test_code_hygiene.gd`: script size budget, discoverability and debug-marker checks PASS;
  one cross-group failure remains in `building_core_kit.gd` (`add_smoke` untyped parameter), not a nation file.
- Manual bounds/mesh audit (headless script): all four models min y 0.0, centered, inside footprint/height
  bands, mesh counts 112–144 (≤145).
