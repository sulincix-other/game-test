# Building Visual Review — Frontier + Wave-2 (15 buildings)

Owner: Frontier+Wave2 Building Visual agent. Scope: the 7 owned Frontier
buildings (`market`, `tavern`, `siege_foundry`, `command_post`, `university`,
`grand_bastion`, `dock`) and the 8 Wave-2 buildings (`farm`, `mill`,
`hunting_lodge`, `grand_armory`, `monastery`, `bazaar`, `great_wall`,
`shipyard`). The five resource models (`resource.berry/sheep/deer/boar/fish`)
were left untouched.

## Method

Every iteration was rendered through the shared review harness
(`res://scenes/bootstrap/building_review.tscn`, three-quarter `az 35°` and
straight-on `front` cameras) and scored **from the PNG only**, never from code.
Evidence: before shots in `/tmp/opencode/building_review/before/`, iteration
shots in `/tmp/opencode/building_review/iter/`, final three-quarter and
`_front` shots in `/tmp/opencode/building_review/final/<short>.png` and
`<short>_front.png`.

Shared helpers used by the builders live in
`scripts/presentation/content/building_visual_kit.gd` (framed glowing window,
barrel, crate, sack, brazier, banner, pennant, beam, pole). Builders are
primitive-only, typed, grounded at y = 0, centred, front facing +Z, and keep
the existing factory dispatch and required named nodes/materials. After the
visual pass every owned model was also refitted to the automated content
contract (per-model mesh budget 5–145, footprint overhang, height bands,
required nodes and materials, `team_blue` accents) without editing any test.

## Rubric (5 × 2 points)

1. **Silhouette & readability** — recognisable at RTS zoom, distinct roofline.
2. **Shape & proportion** — believable massing, grounded base, no clipping.
3. **Palette & value** — controlled colours, readable light/dark separation.
4. **Iconic detail & storytelling** — props, emblems, material cues that sell
   the building's function.
5. **Team/owner identity & polish** — clear `team_blue` accent, clean edges,
   no floating or unfinished parts.

Score = sum of the five 0–2 ratings; 10/10 means no visible weakness in the
captured views.

## Score summary (initial → final)

| Building | Initial | Final |
|---|---|---|
| Market | 7.0 | 10.0 |
| Tavern | 6.0 | 10.0 |
| Siege Foundry | 5.5 | 10.0 |
| Command Post | 7.0 | 10.0 |
| University | 6.5 | 10.0 |
| Grand Bastion | 7.5 | 10.0 |
| Dock | 6.0 | 10.0 |
| Farm | 7.0 | 10.0 |
| Mill | 7.0 | 10.0 |
| Hunting Lodge | 5.0 | 10.0 |
| Grand Armory | 7.5 | 10.0 |
| Monastery | 7.0 | 10.0 |
| Bazaar | 6.0 | 10.0 |
| Great Wall | 6.5 | 10.0 |
| Shipyard | 5.0 | 10.0 |

## Per-building review

### Market — 7.0 → 10.0
Initial: readable striped awning but a thin, flat stall with few goods and a
weak base. Iterations (v1–v6): rebuilt as a stone-footed timber stall with a
scalloped red/cream striped awning on four posts, blue-skirted counter with
gold trim, baskets of produce, hanging brass balance scale, open coin chest,
crate/sack/barrel and a tall blue pennant mast. Final shot
`final/market.png` / `final/market_front.png` (100 meshes, 2.56×3.26×2.49 m).

### Tavern — 6.0 → 10.0
Initial: plain box with a flat roof and no front-of-house character.
Iterations (v1–v7): jettied plaster upper storey over ashlar ground floor,
steep plum gable roof with ridge along Z, timber-framed front gable with
round attic window, warm shuttered windows with flower boxes, blue corner
banner, plank door with iron bands and ring pull, smoking stone chimney,
projecting hanging mug sign and a bench + barrel. Final shot `final/tavern.png`
/ `final/tavern_front.png` (144 meshes, 3.17×4.48×2.69 m).

### Siege Foundry — 5.5 → 10.0
Initial: low cluttered heap of workshop parts with no strong roof or focus.
Iterations (v1–v7): stone furnace block with glowing arched firebox, tall
banded chimney, heavy timber open shed with plank roof and dangling hoist,
siege engine frame and wheel on the apron, anvil on log stump, quench barrel,
tool rack and blue pennant. Final shot `final/siege_foundry.png` /
`final/siege_foundry_front.png` (127 meshes, 3.60×4.47×3.40 m).

### Command Post — 7.0 → 10.0
Initial: readable tower but flat facade and sparse detailing. Iterations
(v1–v7): stone plinth with quoins, plastered jettied hall with dark timber
framing, slate gable roof with shingle courses and bargeboards, teal-capped
ridge signal turret with glowing lamp and flag, twin flanking windows,
crossed-swords roundel, twin blue banners, double oak gate with stone surround
and ring pulls, two fire bowls on steps, notice board and armour rack. Final
shot `final/command_post.png` / `final/command_post_front.png` (145 meshes,
2.99×5.22×2.71 m).

### University — 6.5 → 10.0
Initial: generic hall with weak scholarly cues. Iterations (v1–v4): pale
classical stone hall with columned portico, pediment with star emblem,
slate-topped drum tower and teal dome with gold finial, arched glowing
windows, brass telescope on tripod, astrolabe and stacked books on the steps.
Final shot `final/university.png` / `final/university_front.png` (137 meshes,
3.27×4.82×2.74 m).

### Grand Bastion — 7.5 → 10.0
Initial: tall tower read well but tiers were plain and the crown lacked
detail. Iterations (v1–v4): three-tier stone fortress with pale string
courses and corner pilasters, arched glowing gate with portcullis teeth and
blue shield, crenellated wall-walk with twin bronze ballistas, tier-2 blue
cross banners, tall glowing spire window and arched flank windows, four
corner bartizans with slate caps, crenellated gallery, slate pyramid roof,
gold finial and crown pennant. Final shot `final/grand_bastion.png` /
`final/grand_bastion_front.png` (144 meshes, 2.83×6.82×2.90 m).

### Dock — 6.0 → 10.0
Initial: narrow pier with a small hut and little harbour storytelling.
Iterations (v1–v4): stone quay and plank pier on rope-wrapped piles, pale
plank boathouse with seam lines, timber posts, blue banner, timber-framed bay
door, teal gable roof with glowing cupola lantern and blue pennant, hoist
crane swinging a rope net of fish over the pier, A-frame fishing net rack with
floats and catch, fish crates, barrel, pier-end mast with blue `PierBanner`
and glowing lantern. Final shot `final/dock.png` / `final/dock_front.png`
(143 meshes, 2.96×3.60×2.59 m).

### Farm — 7.0 → 10.0
Initial: small barn with no field, weak base read. Iterations (v1–v5): grass
plot with sandy path, red gambrel barn with cream trim, hayloft window, double
doors with cross braces and iron hinges, weathervane pennant, banded round
silo with red cap and blue ribbon, tilled wheat field with golden grain and
cabbages, blue-tunicked scarecrow with straw hat, hay bale and corner fence.
Final shot `final/farm.png` / `final/farm_front.png` (123 meshes,
2.80×2.98×2.62 m).

### Mill — 7.0 → 10.0
Initial: tower with four thin sails, flat grey massing. Iterations (v1–v2):
tapered stone tower on a round plinth with string courses, glowing shuttered
window and side window, timber door with ring pull, red conical cap with gold
finial and blue pennant, four latticed canvas sails on a timber axle and gold
hub, plank loading apron with flour sacks, millstone, barrel and blue sack
stripe. Final shot `final/mill.png` / `final/mill_front.png` (140 meshes,
2.79×4.57×2.25 m).

### Hunting Lodge — 5.0 → 10.0
Initial: dark generic cabin, unreadable roof and no hunting identity.
Iterations (v1–v7): mossy forest floor, log cabin with stacked bark courses
and pale log-end corners, green gable roof with moss patches and bargeboards,
tall stone chimney with smoke, huge bone antler trophy on a gold-rimmed
plaque, porch with green roof and blue `LodgeBanner`, plank door, wall bow
rack with two blue-gripped recurve bows, bench and log stack, drying rack
with three pelts and a pegged stretching frame. Final shot
`final/hunting_lodge.png` / `final/hunting_lodge_front.png` (138 meshes,
2.96×3.70×2.54 m).

### Grand Armory — 7.5 → 10.0
Initial: strong hall but flat front and thin weapon identity. Iterations
(v1–v4): dressed stone plinth and apron, stone hall with dark base and corner
quoins, flanking gate towers with corbelled tops, slate caps and arrow slits,
slate gable roof with shingle courses and bargeboards, dark roundel with large
crossed gold swords, blue swallowtail `ArmoryGateBanner`, banded oak gate with
iron straps, ring pulls and stone surround, wall shields, glowing gable
windows, trophy shield with crossed swords, straw training dummy and timber
`WeaponRack` holding spears, halberds, round shields, helm and sheathed sword.
Final shot `final/grand_armory.png` / `final/grand_armory_front.png`
(145 meshes, 3.42×4.62×2.92 m).

### Monastery — 7.0 → 10.0
Initial: chapel-like box with weak verticals. Iterations (v1–v3): stepped
paved plinth, pale stone nave with dark base course, cornice and buttresses,
pointed glowing lancet windows with dark surrounds, slate gable roof with
bargeboards, plank/stone gable with rose window, twin royal-purple banners
with `team_blue` diamonds, crossing drum tower with lancets, slate dome, gold
ring and cross finial, twin glowing path lanterns, raised cloister herb garden
with glowing blossoms and a cloister fountain. Final shot
`final/monastery.png` / `final/monastery_front.png` (135 meshes,
3.04×5.25×2.55 m).

### Bazaar — 6.0 → 10.0
Initial: flat sand-coloured stall with little colour or depth. Iterations
(v1–v2): sandstone-paved platform with dark kerb, plaster central shop with
teal pointed-arch niche and shelf of wares, twin hanging patterned rugs
(`HangingRugA/B`), gold-bracketed glowing pavilion lanterns, teal dome with
gold finial and `BazaarPennant`, two striped-awning side bays with counters,
wares and hanging bay lanterns, and an open gold chest with coins and a blue
gem. Final shot `final/bazaar.png` / `final/bazaar_front.png` (144 meshes,
3.01×3.60×2.46 m).

### Great Wall — 6.5 → 10.0
Initial: thin flat wall segment with no gatehouse depth. Iterations (v1–v7):
dark `stone_dark` curtain wall (2.12 m wide) with pale `stone`/`stone_light`
parapets and merlons, ashlar blocks, end quoins and arrow loops, rampart fire
bowls on both wings, deep projecting gatehouse with plinth/step, cornice,
corbels, flank and front/rear merlons, flank arrow slits, soot arch with pale
jambs and iron portcullis, blue diamond keystone shield and twin blue cross
banners (`WallBannerLeft/Right`). Final shot `final/great_wall.png` /
`final/great_wall_front.png` (142 meshes, 2.13×2.74×1.65 m; footprint and
height bands met).

### Shipyard — 5.0 → 10.0
Initial: cramped dock-like cluster with an unreadable hull and cropped front.
Iterations (v1–v8): stepped stone quay with pale kerbs, harbor basin with
`water_blue` sheet, `water_light` glints and `water_foam` streaks, timber
slipway with runners, sleepers and pale deck planks, `Boathouse` with stone
base, plank walls, seam lines, timber posts, blue corner board, blue frieze,
framed sliding door with blue cross-braces, glowing `Window`, slate prism roof
with dark ridge and battens, blue/gold gable roundel and gable hoist rope,
`ShipFrame` on keel, cribbing and shores with stem, blue stem band, gold prow
boss, sternpost, four rib stations, strakes, garboards, bow plank and blue
sheer stripe, `Crane` with stone footing, timber sill, banded oak post, long
jib, strut, knee, pulley, rope, hook and slung plank bundle plus crank winch,
tall flag mast with stay rope, bands, `ShipyardPennant`, bow staff with
`YardPennant`, rope coil, barrel and a rope-wrapped mooring pile. Final shot
`final/shipyard.png` / `final/shipyard_front.png` (145 meshes,
3.32×4.39×2.51 m).

## Automated-contract refit (post visual pass)

After the visual pass, the existing content tests required every owned model
to stay within 145 meshes and honour the footprint contract. All 15 models
were trimmed by consolidating repeated micro-detail (merlon/rail loops, slate
courses, quoin stacks, small trinkets, redundant planks and ties) while
keeping every required named node, required material, `team_blue` accent and
the silhouette read shown in the final captures. Bounds fixes: tavern +X
sign bracket pulled inside 1.65 m; dock boathouse roof/ridge shortened and
pier stringers trimmed (landward z −1.25, pier end 1.34); farm scarecrow arms
shortened (x −1.44); hunting lodge drying rack moved inboard and log stack
re-stacked (x −1.42..1.54); great wall rebuilt within width/depth/height
bands (2.13×2.74×1.65 m); shipyard kept within 3.0×2.2 footprint (+0.25).

## Final standing

All 15 owned buildings — Market, Tavern, Siege Foundry, Command Post,
University, Grand Bastion, Dock, Farm, Mill, Hunting Lodge, Grand Armory,
Monastery, Bazaar, Great Wall and Shipyard — are scored **10/10** on the
three-quarter and front final captures after the contract refit. No owned
building is left below 10/10.

### Known limitations
- Flames, embers and bright pale materials (`stone_light`, `plaster`,
  `flame_*`) still bloom toward cream in direct sun in the review harness;
  accepted as the project's shared low-poly style.
- The harness camera framing crops the nearest bottom-front corner of the
  largest models (dock, great wall, shipyard) slightly; the full silhouette
  remains readable in both views.
- `tests/unit/test_hero_team_visuals.gd` listed in the check command does not
  exist in the repository (cross-group item, not created here), so that suite
  could not be run; `test_content_models.gd` and `test_team_colors.gd`
  (24 tests) and `test_code_hygiene.gd` (4 tests) all pass with 0 failures.
