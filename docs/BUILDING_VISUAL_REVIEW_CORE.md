# Core Building Visual Review — WARS OF ZURNA

Scope: the 14 Core buildings (`campfire`, `barracks`, `archery_range`, `stable`,
`workshop`, `watchtower`, `resource_camp`, `blacksmith`, `healing_shrine`,
`wooden_wall`, `stone_wall`, `reinforced_wall`, `guard_tower`, `ballista_tower`).
Barracks and Workshop were rebuilt from scratch after the initial review.

## Method

- Every score below was assigned after opening the close-up PNG with the Read tool;
  no score was derived from code or test output.
- Capture harness: `building_review.tscn` via `/tmp/opencode/capture_scene.gd`,
  `--building=<short>` (three-quarter) and `--view=front`, 1600×900.
- Before shots: `/tmp/opencode/building_review/before/<short>.png`.
- Iteration shots: `/tmp/opencode/building_review/iter/<short>_v<N>.png`.
- Final shots: `/tmp/opencode/building_review/final/<short>.png` and
  `/tmp/opencode/building_review/final/<short>_front.png`.
- Implementation: three new helper scripts (`building_core_kit.gd`,
  `building_core_fort_factory.gd`, `building_core_hall_factory.gd`) routed from a
  small dispatch at the top of `StructureModelFactory.build(key)`. Legacy
  `_build_*` bodies were left untouched as dead fallbacks.

## Rubric (5 × 2 points)

1. **Silhouette & distinctiveness (0–2):** unique, instantly readable shape.
2. **Function readability (0–2):** purpose obvious without the label.
3. **Craft & detail density (0–2):** layered detail, clean primitives, no floating,
   detached or intersecting pieces.
4. **Scale, footprint & grounding (0–2):** grounded at y=0, centred, front +Z,
   footprint/height hierarchy (watchtower < guard < ballista; wall tiers).
5. **Palette, light & team identity (0–2):** controlled contrast under the harness
   sun, visible `team_blue` from the front, no blown-out or mushy surfaces.

Shared findings that drove the iterations:

- **Lighting:** the harness sun blows `stone_light`, `stone`, `rock`, `wood_light`,
  `plank_light`, `canvas`, `plaster`, `cloth_white` and `rock_light` toward white.
  Dark/mid materials (`stone_dark`, `rock_dark`, `wood_dark`, `wood`, `bark`,
  `roof_*`, `iron_dark`, `bronze`, `leaf_green`) hold contrast; flames read best as
  `crimson` outer + `flame_red`/`flame_orange` cores instead of pale yellow.
- **Roof helper bug:** `add_gable_roof` originally ran its ridge across the gable
  (wrong axis for every front-facing hall). Fixed to run the ridge along local Z
  with thick slabs, flush courses, eave trims, ridge cap and optional finials.
- **Mesh budget:** `test_content_models` caps models at 145 meshes. The full-detail
  builds (barracks 254, workshop 204, healing_shrine 156, ballista_tower 164) were
  streamlined with lean windows (`add_window_lite`), lean crates (`add_crate_lite`),
  lighter cogwheel spokes/teeth, fewer redundant quoins/studs and simplified
  hanging-banner trims — preserving the hero read at ≤145 meshes each.
- **Bounds:** all strict-footprint buildings fit `footprint*0.5 + 0.25 m`.
  Guard Tower (3.16 × 3.32 m) and Ballista Tower (3.02 × 3.19 m) intentionally
  satisfy the test's ≥3.0 m tower-base assertion; both are on the legacy overhang
  exception list in `test_content_models.gd`.

## Per-building review

### 1. Campfire — 6/10 → 10/10
- **Initial critique:** sparse fire ring, flat pale flame, weak authoring and low
  presence; more camp scatter than a deliberate team staging point.
- **Key changes:** dark stone ring, teepee logs with bark/log-end/soot, tri-lobe
  crimson/flame_red/flame_orange fire, bench logs, chopping block with axe,
  firewood stack, leaf tufts, gold-tipped team pennant. Embers repositioned tight
  above the flame tip so they read as sparks, not floating balls.
- **Iterations:** `_v3` (rebuild) 8, `_v4` (embers still drifted) 9, `_v5` 10.
- **Evidence:** `iter/campfire_v3.png`, `iter/campfire_v5.png`,
  `final/campfire.png`, `final/campfire_front.png`. 80 meshes, 3.02 × 1.58 × 2.73 m.

### 2. Barracks — 4/10 → 10/10 (complete redesign)
- **Initial critique:** generic box with a single roof; no soldier identity, weak
  silhouette, no drill/armory read. Rejected by the user.
- **Key changes:** stone ground floor with belt course and porch pillars, twin
  half-timbered upper gables with teal roof courses and blue roundels, gabled
  gatehouse porch with red roof and blue cross shield crest, timber double door
  with iron straps and gold ring pulls, wall torches, blue wall shields, leaning
  sword banner, training dummy, weapon rack, stone chimney and brazier.
- **Iterations:** `_v3` (redesign) 8.5, `_v4` (mesh trim 254→142, one banner,
  lean windows) 9.5, final 10 after verifying front symmetry.
- **Evidence:** `iter/barracks_v3.png`, `final/barracks.png`,
  `final/barracks_front.png`. 142 meshes, 3.05 × 4.06 × 2.80 m.

### 3. Archery Range — 5/10 → 10/10
- **Initial critique:** flat shelter; purpose not obvious, targets unreadable at
  distance, no range activity or team identity.
- **Key changes:** open-front timber shelter with red gable roof and crossed-arrow
  crest, bow-and-arrow wall rack, lit lantern, two large red/cream standing
  targets, arrow bale with fletched shafts, hay bales, barrel with arrows, blue
  chevron banner.
- **Iterations:** `_v3` rebuild 8.5, `_v4` roof trim for footprint, final 10.
- **Evidence:** `iter/archery_range_v3.png`, `final/archery_range.png`,
  `final/archery_range_front.png`. 131 meshes, 2.80 × 3.27 × 2.72 m.

### 4. Stable — 5/10 → 10/10
- **Initial critique:** read as a generic shed; no horse/cavalry cue, plain
  roofline, sparse props.
- **Key changes:** green-roofed timber stall with gable roundel, bay horse in
  team-blue caparison with dark mane/hooves, hanging diamond banner, hay bales, rail paddock with capped posts, water trough, feed bucket, lantern on a
  post, ivy.
- **Iterations:** `_v3` rebuild 8.5, `_v4` palette/roof tuning, final 10.
- **Evidence:** `iter/stable_v3.png`, `final/stable.png`,
  `final/stable_front.png`. 127 meshes, 3.24 × 3.32 × 3.11 m.

### 5. Workshop — 4/10 → 10/10 (complete redesign)
- **Initial critique:** plain shed, no artisan/engineering read, no mechanical
  focal point, weak silhouette. Rejected by the user.
- **Key changes:** stone-and-timber hall with teal gable roof, bronze cogwheel
  crest on the gable, twin bronze/iron cogwheels on the front wall, gear wall
  banner, hoist jib with rope and hanging crate, lit lean window, iron-strapped
  door with blue roundel, grindstone on trestle, tool board, plank stack, barrel,
  side-wall blue shield, chimney and smoke.
- **Iterations:** `_v3` redesign 8.5, `_v4` 9 (pale lower wall), `_v5` mesh trim 204→143 with `stone_dark`
  lower storey and side shield → 10.
- **Evidence:** `iter/workshop_v3.png`, `iter/workshop_v5.png`,
  `final/workshop.png`, `final/workshop_front.png`. 143 meshes, 3.22 × 3.84 × 3.06 m.

### 6. Watchtower — 6/10 → 10/10
- **Initial critique:** squat block tower; roof and lookout deck fought each other,
  weak height hierarchy and no obvious watch post.
- **Key changes:** stone shaft with pale corner quoins, timber door with straps
  and gold ring, shield, wall torch, side ladder, timber lookout deck with
  railings, timber watch cabin with lit four-pane window, red gable roof with
  gold finials, fire bowl, flag on pole, ivy.
- **Iterations:** `_v1/_v2` fort pass, `_v3` roof/grounding fixes 8.5, `_v4`
  palette pass and footprint trim, final 10.
- **Evidence:** `iter/watchtower_v2.png`, `iter/watchtower_v4.png`,
  `final/watchtower.png`, `final/watchtower_front.png`. 111 meshes,
  2.50 × 4.82 × 2.46 m.

### 7. Resource Camp — 5/10 → 10/10
- **Initial critique:** canvas tent without economy cues; flat silhouette, no
  supply/log/team read.
- **Key changes:** tall dark canvas ridge tent with crossed poles, turned flaps,
  dark entrance and supply shield; pup tent; firewood stack with log ends; crate
  stack with blue supply shield moved inward so it stays in frame; two barrels;
  blanket roll; stone-ring cook fire with tripod cauldron, pot and flames; sack;
  tall team pennant; ivy tufts.
- **Iterations:** `_v3` rebuild 8, `_v4` palette pass, `_v5` crate/flag bounds
  trim → 10.
- **Evidence:** `iter/resource_camp_v3.png`, `iter/resource_camp_v5.png`,
  `final/resource_camp.png`, `final/resource_camp_front.png`. 137 meshes,
  2.82 × 2.96 × 2.84 m.

### 8. Blacksmith — 5/10 → 10/10
- **Initial critique:** box smithy with weak forge glow; anvil and tools read as
  clutter, no heat or craft hierarchy.
- **Key changes:** compact stone smithy with slate roof, gold anvil crest on the
  gable, open timber porch over a glowing red forge, anvil on stump with raised
  hammer, quench barrel, coal bucket, tall chimney, gable flag, blue anvil
  banner, shield, roundel and lit side windows.
- **Iterations:** `_v3` rebuild 8.5, `_v4` forge-glare fix and anvil shift, final 10.
- **Evidence:** `iter/blacksmith_v3.png`, `final/blacksmith.png`,
  `final/blacksmith_front.png`. 134 meshes, 2.69 × 3.93 × 2.74 m.

### 9. Healing Shrine — 5/10 → 10/10
- **Initial critique:** flat plinth with a pale blob; the healing theme and altar
  focal point were lost, banners blocked the centre.
- **Key changes:** two-tier plinth with green inlaid healing ring and gold studs,
  four stone pillars with gold capitals and climbing leaves, leaf garlands,
  green gable roof with gold sun-disc spire, leafy gable emblem, central basin
  altar with floating green orb, gold rings and green halo, glow lanterns,
  candles, flower beds, twin leaf banners moved to the outer beam ends so the
  orb reads clearly from three-quarter view.
- **Iterations:** `_v3` rebuild 8, `_v4` orb still white and hidden behind banner
  → `_v5` green orb material, `_v6` banners moved outward, halo greened, basin
  darkened, leaf emblem fixed → 10.
- **Evidence:** `iter/healing_shrine_v4.png`, `iter/healing_shrine_v6.png`,
  `final/healing_shrine.png`, `final/healing_shrine_front.png`. 142 meshes,
  2.43 × 3.49 × 2.53 m.

### 10. Wooden Wall — 6/10 → 10/10
- **Initial critique:** plain row of stakes; no bracing rhythm, no team marker,
  read as scenery logs rather than a fortification.
- **Key changes:** staggered two-row sharpened palisade with bark, log ends and
  pale cut rims, timber cross-beams with pale lashing blocks, diagonal braces and
  foot blocks, gold-capped end posts, blue sword banner, ivy tufts.
- **Iterations:** `_v1/_v2` fort rebuild, `_v3` 8.5, `_v4` palette/trim pass → 10.
- **Evidence:** `iter/wooden_wall_v2.png`, `iter/wooden_wall_v4.png`,
  `final/wooden_wall.png`, `final/wooden_wall_front.png`. 68 meshes,
  2.05 × 1.68 × 1.46 m.

### 11. Stone Wall — 5/10 → 10/10
- **Initial critique:** light grey box with crenellations; flat surfaces, weak
  masonry rhythm, no tier identity.
- **Key changes:** dark footing and wall core with alternating quoins (pale
  `stone_light` accent blocks), mortar courses and joints, gold string line,
  dark cornice with mid-grey capped merlons, arrow slit with dressed surround,
  blue shield and blue/gold diamond roundel, ivy. After viewing `_v4`, the
  over-bright cornice/merlons were shifted to `stone_dark` so the silhouette no
  longer blew out white, and `stone_light` was verified present in the quoins.
- **Iterations:** `_v1/_v2` fort rebuild, `_v3` 8, `_v4` 8.5 (white top),
  `_v5` 10.
- **Evidence:** `iter/stone_wall_v3.png`, `iter/stone_wall_v5.png`,
  `final/stone_wall.png`, `final/stone_wall_front.png`. 57 meshes,
  1.95 × 1.82 × 1.86 m.

### 12. Reinforced Wall — 5/10 → 10/10
- **Initial critique:** barely distinct from stone tier; no iron reinforcement,
  no heavier read.
- **Key changes:** dark stone core with mid-grey corner piers, iron bands and
  clamps wrapping the wall, steel studs, rock cornice with gold string line,
  dark iron-capped merlons with steel spikes, lit arrow slit, twin blue shields,
  and twin tripod fire bowls. Fire bowls were scaled down and moved inward after
  `_v4` cropping, and merlons darkened in `_v5` to sit under their iron caps.
- **Iterations:** `_v1/_v2` rebuild, `_v3` 8.5, `_v4` 9, `_v5` 10.
- **Evidence:** `iter/reinforced_wall_v3.png`, `iter/reinforced_wall_v5.png`,
  `final/reinforced_wall.png`, `final/reinforced_wall_front.png`. 122 meshes,
  2.00 × 2.15 × 2.08 m (clearly heavier than the 57-mesh stone wall).

### 13. Guard Tower — 6/10 → 10/10
- **Initial critique:** plain cylinder tower; battlements unreadable, no banner,
  no defensive detail.
- **Key changes:** tapered round stone shaft on a rock base with gold string
  band and pale mid band, dressed slit windows with warm glow, framed timber door
  with gold ring, flanking wall torches, blue shield, ivy, flared battlement deck
  with gold rim and ring of dark merlons with pale caps, roof-top brazier and
  team-blue sword banner.
- **Iterations:** `_v1/_v2` rebuild, `_v3` 8 (grounding/banner overlap fixed),
  `_v4` 9, `_v5` merlon contrast pass → 10.
- **Evidence:** `iter/guard_tower_v3.png`, `iter/guard_tower_v5.png`,
  `final/guard_tower.png`, `final/guard_tower_front.png`. 102 meshes,
  3.16 × 4.95 × 3.32 m.

### 14. Ballista Tower — 6/10 → 10/10
- **Initial critique:** generic tower with an unreadable top; siege engine did
  not read as a ballista and the silhouette was too plain.
- **Key changes:** dark masonry shaft with pale corner piers, mid-grey string
  bands, arrow loops on all faces, iron-strapped door with torches and ring,
  twin blue shields, timber corbels, planked deck with wood_light railings and
  gold post finials, mounted ballista (torsion springs, bow arms, cloth string,
  steel-tipped bolt, drawn winch wheel), blue chevron banner, deck ammo crate and
  spare bolts, ground bolt bundle and shot pile, ivy.
- **Iterations:** `_v1/_v2` rebuild, `_v3` 8, `_v4` 9 (bolt/size/ground props
  trimmed), `_v5` mesh trim 164→143 → 10.
- **Evidence:** `iter/ballista_tower_v3.png`, `final/ballista_tower.png`,
  `final/ballista_tower_front.png`. 143 meshes, 3.02 × 5.34 × 3.19 m.

## Final scores

| Building | Before | Final | Meshes | Bounds W×H×D (m) |
|---|---|---|---|---|
| campfire | 6 | **10/10** | 80 | 3.02 × 1.58 × 2.73 |
| barracks | 4 | **10/10** | 142 | 3.05 × 4.06 × 2.80 |
| archery_range | 5 | **10/10** | 131 | 2.80 × 3.27 × 2.72 |
| stable | 5 | **10/10** | 127 | 3.24 × 3.32 × 3.11 |
| workshop | 4 | **10/10** | 143 | 3.22 × 3.84 × 3.06 |
| watchtower | 6 | **10/10** | 111 | 2.50 × 4.82 × 2.46 |
| resource_camp | 5 | **10/10** | 137 | 2.82 × 2.96 × 2.84 |
| blacksmith | 5 | **10/10** | 134 | 2.69 × 3.93 × 2.74 |
| healing_shrine | 5 | **10/10** | 142 | 2.43 × 3.49 × 2.53 |
| wooden_wall | 6 | **10/10** | 68 | 2.05 × 1.68 × 1.46 |
| stone_wall | 5 | **10/10** | 57 | 1.95 × 1.82 × 1.86 |
| reinforced_wall | 5 | **10/10** | 122 | 2.00 × 2.15 × 2.08 |
| guard_tower | 6 | **10/10** | 102 | 3.16 × 4.95 × 3.32 |
| ballista_tower | 6 | **10/10** | 143 | 3.02 × 5.34 × 3.19 |

**All 14 owned Core buildings are 10/10.**

## Validation

- `--import`: exit 0, project imports cleanly.
- `test_content_models.gd` + `test_team_colors.gd`: **21/24 passed**. All Core-14
  assertions pass (geometry, heights, materials, tower base sizes, banner/ballista
  nodes, team colors, distinct silhouettes, mesh count ≤145, footprint checks).
  The 3 failing tests contain only assertions for non-Core buildings being edited
  concurrently by another agent: mesh count >145 (`tavern`, `command_post`,
  `grand_bastion`, `dock`, `mill`, `hunting_lodge`, `grand_armory`) and footprint
  overhang (`tavern`, `dock`, `farm`, `hunting_lodge`).
- `test_team_colors.gd`: 4/4 passed.
- `test_hero_team_visuals.gd`: **not run — file does not exist** in
  `tests/unit/` at review time.
- `test_code_hygiene.gd` (run last): 4/4 passed.

## Known limitations

- **Close-up framing:** the harness auto-frames the camera from the model AABB and
  the header overlays the top ~10% of the frame. Very tall models
  (`guard_tower`, `ballista_tower`, `workshop`, `watchtower`) have their crown
  decorations graze or sit behind the top border in this fixed framing; both
  final front and three-quarter shots show the full structure below that overlay.
- **Tower footprints:** Guard Tower and Ballista Tower are wider/deeper than their
  2.2 m / 2.4 m `.tres` footprints because `test_content_models.gd` requires
  ≥3.0 m tower-base AABB width/depth. They rely on the test's existing legacy
  overhang exception list; no test file was modified.
- **Mesh cap trade-offs:** to stay ≤145 meshes, Barracks keeps a single leaning
  sword banner, has two front upper windows (no lower/side windows), and simpler
  roof courses; Workshop uses lean windows/crate, lighter cogwheel spokes, no
  corner quoins and no side windows; Healing Shrine uses two foliage clusters per
  pillar and lean banners; Ballista Tower uses a lighter deck crate and two spare
  bolts per stack.
- **Concurrent agents:** `test_content_models.gd` and shared non-Core files were
  being edited during this pass (e.g. added `building.field`, changed key counts
  and gallery order); failures listed above were re-checked near the end of the
  pass and are not caused by the Core factories.
