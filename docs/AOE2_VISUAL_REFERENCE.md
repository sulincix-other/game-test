# AoE2 Visual & Layout Reference (research only)

Status: reference document for the AoE2-inspired map pass (MAP-FINISH, Part 4 MAP-DOCS).
Research date / access date for every URL below: **2026-12-28** (UTC+3).
Implementation truth for Wars of Zurna's current map pass lives in
[`docs/integration/aoe2_visual_layout.md`](integration/aoe2_visual_layout.md).

> **No AoE2 assets are copied.** Nothing from *Age of Empires II* — no models, sprites,
> textures, terrain art, UI icons, sounds, map scripts, data tables or map files — was
> imported, extracted or reproduced in Wars of Zurna. Age of Empires II is used only as a
> *design and proportion reference*: footprint grids, resource pacing, composition and
> readability principles. Wars of Zurna keeps its own **procedural low-poly medieval-fantasy
> golden-hour identity** (primitive geometry, vertex colours, `PlaceholderPalette`, procedural
> shaders, original UI). Values marked **planned** below are not implemented yet.

---

## 1. Sources (all accessed 2026-12-28)

Age of Empires Series Wiki (Fandom) pages were read through the wiki's MediaWiki API
(`action=query&prop=revisions`, wikitext) because the rendered HTML blocks automated
fetching; the infobox `Size` / `Build time` / `HP` fields are quoted verbatim.

| # | Source | URL | Used for |
|---|---|---|---|
| S1 | Age of Empires Series Wiki — building pages: House, Town Center, Barracks, Archery Range, Stable, Blacksmith, Market, Monastery, Siege Workshop, Watch Tower, Guard Tower, Keep, Outpost, Mill, Lumber Camp, Mining Camp, Farm, Dock, University, Castle, Wonder, Palisade Wall, Stone Wall, Palisade Gate, Gate, Krepost, Feitoria, Fortified Church (all "(Age of Empires II)" where disambiguated) | `https://ageofempires.fandom.com/wiki/<Page>` e.g. `https://ageofempires.fandom.com/wiki/Town_Center_(Age_of_Empires_II)` | Building footprints in tiles, build time, hit points, age unlocked |
| S2 | Age of Empires Series Wiki — Arabia | `https://ageofempires.fandom.com/wiki/Arabia` | Arabia starting resources, herdables/huntables, gold/stone tile counts, relics, map tags |
| S3 | Age of Empires Series Wiki — resource pages: Gold Mine, Stone Mine, Tree, Sheep, Boar, Deer, Berry Bush | `https://ageofempires.fandom.com/wiki/Gold_Mine` etc. | Per-node resource stock, tree wood amounts and HP |
| S4 | Age of Empires Series Wiki — Feudal Age / Castle Age / Imperial Age (Age of Empires II) | `https://ageofempires.fandom.com/wiki/Feudal_Age_(Age_of_Empires_II)` etc. | Age research times (130 s / 160 s / 190 s) |
| S5 | AoE2·Guide — "Arabia" (MonsieurBaggins, 15 June 2021) | `https://aoe2.guide/arabia/` | Corroborating Arabia resource layout (incl. 11-tile sheep radius, neutral 3-tile gold / 2-tile stone, 5 relics in 1v1) |
| S6 | Official Age of Empires — "Controlling Your Empire & Gathering Resources" (AoE2 DE Learn to Play) | `https://www.ageofempires.com/learn-to-play/control-resources-aoe2/` | HUD zones: resource bar top-left (resources, population, idle villagers, age), command menu bottom-left, unit stats bottom-centre, minimap bottom-right with four buttons |
| S7 | Age of Empires Series Wiki — User interface | `https://ageofempires.fandom.com/wiki/User_interface` | Command tab lower-left, minimap lower-right, idle-villager and signal buttons next to the minimap |
| S8 | Age of Empires Forum — "The size of the buildings on new DLC Return Of Rome" | `https://forums.ageofempires.com/t/the-size-of-the-buildings-on-new-dlc-return-of-rome/231606` | Corroborates Houses 2×2, military buildings 3×3, Town Centers 4×4 in AoE2, towers 1×1 in AoE2 (2×2 in AoE1) |
| S9 | Age of Empires Forum — "Unit scale and formations" | `https://forums.ageofempires.com/t/unit-scale-and-formations/26224` | Qualitative reference: AoE2 units read large next to buildings/trees at 1:1 sprite scale |
| S10 | ~~AoE2 DE sprite silhouette proportions 3.1–3.9× / 3.6–4.1× soldier height, 2.4–3.9× canopy width~~ — **withdrawn (wrong)**; superseded by S11–S13 | — | Former tree ratio bands; see §3 correction |
| S11 | Age of Empires Forum — "Tree occupying 4 tiles" (bug report, 21 Apr 2020) | `https://forums.ageofempires.com/t/tree-occupying-4-tiles/79744` | Proof that AoE2 trees are **1×1 tile objects** (an off-grid tree blocking 4 tiles is a placement anomaly like "other 1x1 tile objects") |
| S12 | r/aoe2 — "What exactly is the appeal of small trees/grid view?" (community discussion) | `https://www.reddit.com/r/aoe2/comments/12tw14s/what_exactly_is_the_appeal_of_small_treesgrid_view/` | Qualitative: AoE2 players often use small-tree/grid-view mods because oversized overlays hurt tile readability |
| S13 | Wars of Zurna `tests/unit/test_resource_scarcity.gd` (`test_tree_model_proportions_stay_aoe2_like`, `test_biome_tree_density_and_species_proportions`) + `MapBiomeProfile.TILE_SIZE` | in-repo | Tile-scale guard bands: height 3.0–4.5 m (2.5–4.2 tiles), canopy 1.6–2.6 m (1.4–2.5 tiles), height/soldier 1.2–2.0×, canopy/soldier 0.6–1.2×, one tree per 1×1 tile |

Notes on source quality:

- Fandom pages give a single current value; where the wiki text mentions older values or
  the AoE2·Guide disagrees, both are listed (see §4 and §9).
- Liquipedia pages appeared in search results but blocked automated fetching, so they are
  **not** cited as primary evidence; every footprint below comes from S1/S8.
- The earlier tree ratio bands (S10: 3.1–4.1× soldier height, 8–9 m models) were **wrong
  and are withdrawn**; the corrected reference is 1×1 tile occupancy per tree (§3, S11–S13).

---

## 2. Building footprints (verified AoE2 values)

All `Size` values are quoted from the infobox of the corresponding S1 page. Build time and
HP are the infobox `Build time` / `HP` fields (HP ranges show age-up changes). The
"Wars of Zurna decision" column reflects the **landed** tile-grid pass (COMBAT-TACTICS,
`scripts/domain/construction/build_grid.gd`, `data/buildings/*.tres` normalized 2026-12-28
00:41:49; `TILE_SIZE = 1.1 m`).

| AoE2 building | Footprint (tiles) | Build time | HP (base → later ages) | Wars of Zurna counterpart | Wars of Zurna decision (landed) |
|---|---|---|---|---|---|
| House | **2×2** | 25 s | 550 → 750 → 900 | House | **Adopt** as the unit of the tile grid: House is 2×2 = 2.2×2.2 m and anchors `BuildGrid.TILE_SIZE = 1.1 m` (= 2.2 / 2). |
| Town Center | **4×4** | 150 s | 2,400 | Town Center | **Adopt 4×4** = 4.4×4.4 m (`town_center.tres`), 16 tiles. AoE2 requires level 4×4 terrain; Wars of Zurna's terrain/slope placement checks follow the same spirit. |
| Barracks | **3×3** | 50 s | 1,200 → 2,100 | Barracks | **Smaller than AoE2**: normalized to 2×2 = 2.2 m (was 2.6 m) — Wars of Zurna keeps production buildings compact on its 8–15 min maps. |
| Archery Range | **3×3** | 50 s | 1,500 → 2,100 | Archery Range | **Smaller**: 2×2 = 2.2 m (was 2.4 m). |
| Stable | **3×3** | 50 s | 1,500 → 2,100 | Stable | **Adopt 3×3** = 3.3 m (was 2.8 m). |
| Blacksmith | **3×3** | 40 s | 1,800 → 2,100 | Blacksmith | **Smaller**: 2×2 = 2.2 m (was 2.4 m). |
| Market | **4×4** | 60 s | 1,800 → 2,100 | Market (→ Bazaar) | **Smaller**: 2×2 = 2.2 m (was 2.6 m) vs AoE2 4×4. (The prompt's guess "Market 3×3?" is also wrong per S1: 4×4.) |
| Monastery | **3×3** | 40 s | 2,100 | Monastery | **Adopt 3×3** = 3.3 m (was 2.8 m). |
| Siege Workshop | **4×4** | 40 s | 1,500 → 2,100 | Siege Foundry | **Smaller**: 3×3 = 3.3 m (was 3.2 m) vs AoE2 4×4. (Not 3×3 in AoE2.) |
| University | **4×4** | 60 s | 2,100 | University | **Smaller**: 3×3 = 3.3 m (was 3.0 m) vs AoE2 4×4. |
| Watch Tower / Guard Tower / Keep | **1×1** | 80 s | 850 → 1,020 / 1,500 / 2,250 | Watchtower / Guard Tower / Ballista Tower / Grand Bastion | **Differ deliberately**: Wars of Zurna towers stay 2×2 = 2.2 m for silhouette readability and garrison/attack footprint (AoE2 1×1). |
| Outpost | **1×1** | 15 s (Villager) | 500 | Campfire (outpost support post) | **Differ**: Campfire is 2×2 = 2.2 m (was 2.6 m), 200 HP, 8 s; a support/heal post, not a 1×1 vision pylon. |
| Mill | **2×2** | 35 s | 600 → 1,000 | Mill | **Adopt 2×2** = 2.2 m (was 2.6 m; upgrade of Farm). |
| Lumber Camp | **2×2** | 35 s | 600 → 1,000 | Resource Camp (shared wood/stone/gold drop-off) | **Adapt**: one shared 2×2 = 2.2 m camp (was 2.4 m) instead of three 2×2 camps — Wars of Zurna has a single Resource Camp building. |
| Mining Camp | **2×2** | 35 s | 600 → 1,000 | Resource Camp | Same shared camp as above. |
| Farm | **3×3** | 15 s | 480 | Farm (renewable, upgrades to Mill) + Field | **Adapt**: Wars of Zurna splits "Farm" (2×2 = 2.2 m, renewable food building) and "Field" (3×2 = 3.3×2.2 m); both smaller than AoE2's 3×3 farm. |
| Dock | **3×3** | 35 s | 1,800 | Dock (→ Shipyard) | **Adapt**: rectangular shore buildings — Dock 3×2 = 3.3×2.2 m, Shipyard 3×2 = 3.3×2.2 m, not a square 3×3. |
| Castle | **4×4** | 200 s | 4,800 | Grand Bastion (tower upgrade line) | **Differ**: no castle-building equivalent; fortification is the wall + tower upgrade line (Grand Bastion 2×2 = 2.2 m). |
| Wonder | **5×5** | 3,500 s | 4,800 | — | **Not adopted**: no wonder / wonder-victory building. |
| Palisade Wall | **1×1** per tile ("customizable") | 7 s | 150 → 250 | Wooden Wall / Stone Wall / Reinforced Wall / Great Wall | **Differ**: Wars of Zurna walls are free-form rotated drag lines, not per-tile 1×1 blocks; all wall `.tres` footprints are 2.0×2.0 m and **exempt** from `BuildGrid`. |
| Stone Wall | **1×1** per tile | 10 s | 1,080 → 1,800 | Stone Wall line | Same as above. |
| Palisade Gate / Gate | **4×1** | 30 s / 70 s | 240 / 1,650 → 2,750 | Wooden Gate / Stone Gate / Reinforced Gate / Great Gate (upgrades) | **Differ**: gate buildings now exist in `data/buildings/` as wall upgrades (`*_gate.tres`, 2.0×2.0 m, exempt from `BuildGrid`, free-form placement like walls); not AoE2's 4×1 snapped gates. |
| Krepost (Bulgarians) | **3×3** (4×4 before update 34055) | 150 s | 2,600 | — (nation-unique not mapped) | Context only. |
| Feitoria (Portuguese) | **5×5** | 120 s | 2,700 | — | Context only (AoE2's passive resource generator has no Wars of Zurna equivalent). |
| Fortified Church (Armenians) | **3×3** | 50 s | 2,400 | Healing Shrine / Dawnspire Sanctum | **Differ**: Healing Shrine is 2×2 = 2.2 m, Dawnspire Sanctum 3×3 = 3.3 m; not a fortified 3×3 church. |

Key corrections to earlier assumptions (verified against S1/S8):

- Market is **4×4**, Siege Workshop is **4×4**, University is **4×4**; Blacksmith and
  Monastery are **3×3**; Monks/Siege production buildings are not 2×2.
- Town Center 4×4, House 2×2, Barracks/Archery Range/Stable 3×3, Mill/Lumber/Mining Camp
  2×2, Watch Tower line 1×1, Farm 3×3, walls 1×1, gates **4×1** are all confirmed.
- The smallest non-wall AoE2 building is the 2×2 House — which is exactly the rule the lead
  queued for Wars of Zurna's `BuildGrid` (`TILE_SIZE = House footprint / 2 = 1.1 m`).
- Wars of Zurna's landed tile grid follows the **1.1 m tile lattice** (every non-wall footprint is
  a whole tile multiple), but its per-building sizes are **not a 1:1 copy** of AoE2: only
  Town Center (4×4), Stable, Monastery, Siege Foundry and University (3×3), House/Mill/
  Resource Camp/Farm (2×2) match the AoE2 tile class; Barracks/Archery Range/Blacksmith/
  Market (2×2) and Siege Foundry/University (3×3) are smaller, and towers/campfire (2×2) are
  larger than AoE2's 1×1. That keeps Wars of Zurna's 8–15 min base layout compact while keeping
  the AoE2-grid discipline (whole tiles, 1.1 m base, walls exempt).

### 2.1 Wars of Zurna footprint table — landed tile grid (`data/buildings/*.tres`)

Values read from `data/buildings/*.tres` (`footprint: Vector2`, metres) after the tile-grid
normalization (`data/buildings/*.tres` mtime 2026-12-28 00:41:49). `BuildGrid`
(`scripts/domain/construction/build_grid.gd`, mtime 00:55+): `TILE_SIZE = 1.1 m`;
`is_tile_multiple` / `is_normalized_footprint` / `normalize_footprint` / `get_footprint_tiles`
/ `snap_position` / `snap_for_definition` / `get_tile_rect` / `get_occupied_tiles`;
`is_exempt(definition)` exempts walls/gates (`blocks_movement` true or gate flag). Tests:
`tests/unit/test_build_grid.gd` exists (00:56); `docs/integration/build_grid.md` was not yet
present at 01:10 (COMBAT-TACTICS still finishing its docs — mark **pending**). `MapOpenness`
buildable-space probes use exactly House 2.2 m / production 3.3 m / Town Center 4.4 m.

| Wars of Zurna building (`data/buildings/*.tres`) | Footprint (m) | Tiles (1.1 m) | vs AoE2 counterpart | Notes |
|---|---|---|---|---|
| `town_center` | 4.4 × 4.4 | **4×4** | = Town Center 4×4 | was 4.8; tile-grid anchor |
| `house` | 2.2 × 2.2 | **2×2** | = House 2×2 | tile anchor (TILE = 2.2 / 2) |
| `barracks` | 2.2 × 2.2 | 2×2 | smaller (AoE2 3×3) | was 2.6 |
| `archery_range` | 2.2 × 2.2 | 2×2 | smaller (3×3) | was 2.4 |
| `blacksmith` | 2.2 × 2.2 | 2×2 | smaller (3×3) | was 2.4 |
| `market` | 2.2 × 2.2 | 2×2 | smaller (4×4) | was 2.6 |
| `bazaar` | 2.2 × 2.2 | 2×2 | — | Market upgrade, was 2.6 |
| `mill` | 2.2 × 2.2 | 2×2 | = Mill 2×2 | was 2.6 |
| `farm` | 2.2 × 2.2 | 2×2 | smaller (3×3) | was 2.4 |
| `resource_camp` | 2.2 × 2.2 | 2×2 | = Lumber/Mining Camp 2×2 | was 2.4 |
| `hunting_lodge` | 2.2 × 2.2 | 2×2 | — | was 2.6 |
| `campfire` | 2.2 × 2.2 | 2×2 | larger (Outpost 1×1) | was 2.6; support post |
| `healing_shrine` | 2.2 × 2.2 | 2×2 | — | unchanged |
| `wardengrove_lodge` | 2.2 × 2.2 | 2×2 | — | was 2.6 |
| `watchtower` | 2.2 × 2.2 | 2×2 | larger (1×1) | unchanged |
| `guard_tower` | 2.2 × 2.2 | 2×2 | larger (1×1) | upgrade of Watchtower |
| `ballista_tower` | 2.2 × 2.2 | 2×2 | larger (1×1) | was 2.4 |
| `grand_bastion` | 2.2 × 2.2 | 2×2 | larger (1×1) | was 2.4 |
| `stable` | 3.3 × 3.3 | **3×3** | = Stable 3×3 | was 2.8 |
| `monastery` | 3.3 × 3.3 | **3×3** | = Monastery 3×3 | was 2.8 |
| `siege_foundry` | 3.3 × 3.3 | 3×3 | smaller (Siege Workshop 4×4) | was 3.2 |
| `university` | 3.3 × 3.3 | 3×3 | smaller (4×4) | was 3.0 |
| `workshop` | 3.3 × 3.3 | 3×3 | — | was 2.8 |
| `command_post` | 3.3 × 3.3 | 3×3 | — | was 3.0 |
| `forgehold` | 3.3 × 3.3 | 3×3 | — | was 3.0 |
| `grand_armory` | 3.3 × 3.3 | 3×3 | — | was 3.0 |
| `caravanserai` | 3.3 × 3.3 | 3×3 | — | was 2.8 |
| `dawnspire_sanctum` | 3.3 × 3.3 | 3×3 | — | was 2.8 |
| `tavern` | 3.3 × 3.3 | 3×3 | — | was 2.8 |
| `dock` | 3.3 × 2.2 | 3×2 | rect vs Dock 3×3 | was 2.8×2.0; requires water |
| `shipyard` | 3.3 × 2.2 | 3×2 | rect | was 3.0×2.2; requires water |
| `field` | 3.3 × 2.2 | 3×2 | rect | was 3.0×2.6 |
| `wooden_wall` | 2.0 × 2.0 | exempt (free-form) | differs (AoE2 1×1) | wall line |
| `stone_wall` | 2.0 × 2.0 | exempt | differs (1×1) | wall line |
| `reinforced_wall` | 2.0 × 2.0 | exempt | differs (1×1) | wall line |
| `great_wall` | 2.0 × 2.0 | exempt | differs (1×1) | wall line |
| `wooden_gate` | 2.0 × 2.0 | exempt | differs (AoE2 gate 4×1) | wall-upgrade gate building |
| `stone_gate` | 2.0 × 2.0 | exempt | differs (4×1) | wall-upgrade gate building |
| `reinforced_gate` | 2.0 × 2.0 | exempt | differs (4×1) | wall-upgrade gate building |
| `great_gate` | 2.0 × 2.0 | exempt | differs (4×1) | wall-upgrade gate building |

(40 building `.tres` files at 01:10: the 36 previous buildings + 4 gate variants. Costs, HP and
build times are data-driven in the same `.tres` files and are not copied from AoE2; the AoE2
build times above are pacing context only.)

---

## 3. Tree sizing and 1×1 tile occupancy (corrected; supersedes the earlier 8–9 m values)

> **Correction (lead request, 2026-12-28): "ağaçların boyutları hatalı. aoe2 referans alarak
> ağaçları boyutlandır. her ağaç 1x1 alan kaplamalı."** An earlier revision of this document
> carried "AoE2-referenced" ratios of **3.1–3.9× (pine) / 3.6–4.1× (broadleaf) soldier height**
> and **2.4–3.9× canopy width**, and Wars of Zurna's tree models had been scaled to
> **8.5–9.1 m tall with 6.0–7.0 m crowns**, spaced 2.2 m apart in the layout. **Those
> ratios, model sizes and spacing were wrong and are superseded.** They made a single tree
> roughly 4× a soldier and taller than the 4.4 m Town Center footprint, while AoE2 trees are
> 1×1-tile objects with tile-scale height and canopy.

**AoE2 reference (verified):**

- **Every tree occupies one 1×1 tile.** AoE2 places objects on a square tile grid; a tree is
  a 1×1 tile object (S11, bug report 21 Apr 2020: a campaign tree placed off-grid on a tile
  corner blocked 4 tiles, "causing a confusion as farms can't placed on visually blank
  area. This happens to other 1x1 tile objects sometimes" — occupancy is the tile, not the
  overhanging sprite). Forest placer rates in S3 are per tile (Baobab 50 % of tiles, Acacia
  75 % of tiles), so a dense woodline is about one tree per tile.
- **Size relative to buildings and units**: a 1×1 tree tile is **half the width** of a
  2×2-tile House (four tree tiles fit one House footprint, sixteen fit a 4×4 Town Center,
  S1). The tree sprite is taller than a villager/soldier and its canopy overhangs its
  1×1 tile slightly (S9: units do not look like giants next to trees/buildings at AoE2
  scale), but it stays far smaller than a House roof. AoE2 players widely use
  small-tree / grid-view mods precisely because oversized canopies hide tile occupancy
  (S12, community practice).
- **Wars of Zurna tile**: `TILE_SIZE = 1.1 m` = House footprint 2.2 m ÷ 2 (the queued
  `BuildGrid` rule, landed). Tree occupancy = **1×1 tile = 1.1 × 1.1 m**; House 2.2×2.2 m
  (2×2 tiles); Town Center 4.4×4.4 m (4×4 tiles); soldier reference heights 2.46 m
  (militia), 2.26 m (swordsman), 2.24 m (archer) (`tests/unit/test_content_models.gd`).

**Wars of Zurna corrected targets** (`scripts/presentation/content/forest_model_factory.gd`
00:37:45; tile grid landed 00:43–00:52: `MapBiomeProfile.TILE_SIZE = 1.1 m`, new
`scripts/domain/maps/map_tree_layout.gd` placing every tree on its own 1×1 tile cell):
total height 3.0–4.5 m, crown diameter 1.6–2.6 m, trunk/root/base inside the 1.1 m tile
(half-extent ≤ 0.55 m), root-flare radius ≤ 0.30 m, trunk radius ~0.13–0.22 m.

| Wars of Zurna species | Target height | Canopy width | Height / tile (tiles) | Canopy / tile | Height / soldier (2.24–2.46 m) | Canopy / soldier | Wars of Zurna decision |
|---|---:|---:|---:|---:|---|---|---|
| Pine (`resource.tree_pine`) | **4.4 m** | **2.1 m** | 4.0 tiles | 1.9 tiles | 1.79–1.96× | 0.85–0.94× | Tallest, conical layered silhouette = woodline "wall" species. |
| Oak (`resource.tree_oak`) | **3.6 m** | **2.6 m** | 3.3 tiles | 2.4 tiles | 1.46–1.61× | 1.06–1.16× | Broadest crown, lowest height; canopy overhangs 1×1 tile most. |
| Birch (`resource.tree_birch`) | **4.2 m** | **1.8 m** | 3.8 tiles | 1.6 tiles | 1.71–1.88× | 0.73–0.80× | Slender white-barked accent. |
| Maple (`resource.tree_maple`) | **3.9 m** | **2.3 m** | 3.6 tiles | 2.1 tiles | 1.59–1.74× | 0.93–1.03× | Medium height/canopy, warm autumn accent. |
| Stump (`resource.stump`) | 0.55 m | — | — | — | — | — | Cosmetic remnant (3 growth-ring tori kept), not scaled. |

Guard bands (S13, `test_tree_model_proportions_stay_aoe2_like`): height 3.0–4.5 m
(2.5–4.2 tiles), canopy 1.6–2.6 m (1.4–2.5 tiles), height > canopy, height/soldier
1.2–2.0×, canopy/soldier 0.6–1.2×, one distinct 1×1 tile cell per tree, tree centre
spacing ≥ 1 tile − 0.02 m.

What this fixes vs the superseded values:

| Property | Superseded (wrong) | Corrected (current) |
|---|---|---|
| Tree height | 8.5–9.1 m (3.5–4.1× soldier; taller than Town Center) | **3.6–4.4 m** (1.5–2.0× soldier; ≤ the 4.4 m Town Center footprint width, far below the TC tower model) |
| Canopy width | 6.0–7.0 m (2.4–3.1× soldier) | **1.8–2.6 m** (0.7–1.2× soldier; 1.6–2.4 tiles) |
| Map layout spacing | 2.2 m centre-to-centre polar clusters, no tile rule | **one tree per 1×1 tile cell (1.1 m cells, centres 1.1 m apart), unique tile cell per tree, 8-tree woodline = 4×2 tile block (4.4 × 2.2 m)** |
| Height / width order | broadleaf taller than pine | pine tallest (4.4 m), oak broadest (2.6 m) / lowest (3.6 m) |

Deliberate differences / notes: Wars of Zurna keeps original procedural low-poly species and
its own metric tile (1.1 m); canopy diameters 1.6–2.4 tiles overhang the 1.1 m trunk tile
slightly (like AoE2 sprites overhanging their 1×1 tile) without changing occupancy. Tree
chopping/notch markers scale down with the model and stay at readable trunk height.
`ForestModelFactory._apply_proportions` still wraps raw species in a unit-scale root so
`ValleyForests` can vary instances. Layout placement rules are documented in
`docs/integration/aoe2_visual_layout.md` ("Tree sizing & 1×1 tile occupancy").

---

## 4. Arabia resource pattern (verified numbers vs assumptions)

The AoE2 Arabia layout, from the S2 wiki page and the S5 guide (S2 is current; S5 is 2021):

| Resource | AoE2 Arabia (verified) | Unit stock | Wars of Zurna per player (current pass) | Wars of Zurna decision / difference |
|---|---|---|---|---|
| Sheep (herdable) | **8** sheep (or 7 cows): 4 near the starting Town Center, the rest beyond its line of sight in groups of two; S5: within 11 tiles of the TC | 100 food each = **800** food | **4** sheep: one cluster of 3 near base + 1 far single, 110 food each = **440** food | Deliberately halved: shorter 8–15 min matches need less villager time on herdables; Wars of Zurna has no villager herd/capture micro in the resource layout. |
| Boar (aggressive hunt) | **2** boars (or rhinos/elephants) per player | 300 food (S3) / 340 food (S2 table) = **600–680** | **1** boar, 200 food | Deliberately 1 instead of 2; 200 food keeps an early food spike without requiring luring micro. |
| Deer (wild hunt) | **2–4** deer near (or 6–8 wild chickens) plus a separate **group of 3 deer** farther out; S5: 3 or 4 deer | 150 food (S3) / 140 food (S2 table) | **3** deer in one herd, 150 food each = **450** food | Single 3-deer herd instead of near + far groups. |
| Berry bushes | **6** forage bushes (one patch) | 125 food (S2 table; 750 total) / 150 food (S3; 900 total) | **6** bushes in one patch, **320–380** food each = **1,920–2,280** food | Same 6-bush patch shape; Wars of Zurna bushes hold ~2.5–3× more food each — one reliable home food patch replaces AoE2's many minor sources. |
| Gold (home area) | **1 × 7-tile** gold mine (current S2; S5/older: 8-tile) + **2 × 4-tile** gold mines = **3 nodes, 15–16 tiles** | 800 gold per tile (S3) = **12,000–12,800** gold per player | **1 single home gold node**, 1,500–1,800 gold per player (plus 1 single contested gold node on the mid-map ring for 2p) | Corrected by user request (single high-value nodes, *"taş ve altın kaynaklarının değerini arttırıp grup yerine tekil şekilde çıkmasını sağla"*): AoE2 spreads home gold over 3 nodes / 15–16 tiles; Wars of Zurna uses one landmark node worth ~12–15 % of AoE2's home gold so it still depletes early–mid game. Node counts 3 / 6 / 8 / 11 gold nodes total for 2 / 4 / 6 / 8 players. |
| Gold (contested / neutral) | On 2-player maps **3-tile gold mines** scattered sparsely around the map (S2); S5: neutral 3-tile gold mines around the map | 800 gold per tile = 2,400 per 3-tile node | **1 / 2 / 2 / 3 single contested gold nodes** (2/4/6/8 players), **1,300–1,700** gold each, on the mid-map ring | The prompt's "contested golds 4-tile" is corrected: the 4-tile golds are the two secondary home-area AoE2 mines; the scattered neutral mines are 3-tile. Wars of Zurna uses single contested nodes (no piles) on the ring, sublinear in player count (`1 + (p−1)//3`). |
| Stone (home area) | **1 × 5-tile** stone mine + **1 × 4-tile** stone mine = **2 nodes, 9 tiles** | 350 stone per tile (S3) = **3,150** stone per player | **1 single home stone node**, 950–1,250 stone per player | Single high-value node per player (~30–40 % of AoE2 home stone); still always **less than gold stock** (Wars of Zurna invariant: stone stock < gold stock). |
| Stone (contested / neutral) | **3-tile stone mines** scattered sparsely on 2-player maps (S2) + the 4-tile secondary near each player | 350 stone per tile = 1,050 per 3-tile node | **1 / 1 / 2 / 2 single contested stone nodes** (2/4/6/8 players), **750–1,000** stone each | Single contested stone nodes; clusters never outnumber contested gold clusters (`1 + (p−1)//5`). |
| Relics | **5** relics on 2-player maps, +1 per additional player up to **11** on 8-player maps (S2); S5 agrees on 5 for 1v1 | — (garrison gold generation) | **None** as a map resource node | Wars of Zurna's resource layout has no relic node kind; contested finite gold/stone clusters on the centre ring take the map-control role (generator comment: "Wars of Zurna has no relic kind; contested mines take that role"). |
| Wood (trees) | "Starting wood is typically in medium-sized bunches, occasionally spread far apart" (S2) | Forest tree 100 wood, straggler tree 125 wood, 20 HP (S3) | **3 compact woodline zones × 8 trees + 3 stragglers = 27 trees/player** on mainland meadow (biome-scaled 13 / 27 / 46 / 50 trees/player for desert / meadow / forest / swamp); tree nodes 130–210 wood by species | Same "compact woodline bunch + stragglers" idea; Wars of Zurna scales tree density by biome (see §5) and adds **2 loose wood stack nodes** (110–140 wood each) per player near the woodline so early wood does not require walking into a forest disc. |
| Wood stacks (loose logs) | No AoE2 equivalent; AoE2 uses stragglers / straggler-only trees (1×1 tile trees) | — | **2** wood stack nodes per player, 110–140 wood each = 220–280 wood; **each sits on a unique 1×1 tile cell** (TILE 1.1 m) like a tree, ≥ 1.1 m from trees/stacks, ≥ 2.0 m from other nodes; model fitted to **1.06 × 1.06 × 0.72 m** (≤ 1×1 tile) | Wars of Zurna addition for faster opening pacing, resized to the same 1×1 tile footprint as AoE2-style trees (user request "wood stack tile boyutunu ağaçla aynı yap"); no regen. |
| Fish | Shore fish / deep-sea fish (villagers or fishing ships; S6) | — | **3 / 4 / 5 / 6** fish nodes (duel / four / six / eight), 400 food each; the only count scaled by `resource_multiplier` | Wars of Zurna fish live only in lake / ponds / ocean (never the river); quantity scales modestly with preset size. |
| Regeneration | Mines, trees and forage bushes deplete permanently; farms are the renewable food source (rebuilt farms) | `HarvestState.REGROW_SECONDS = 45 s` applies **only** to berry bushes | **No regrowth** for gold / stone / trees / wood stacks / sheep / boar / deer / fish (`HarvestState.get_regrow_seconds(kind) == 0.0`, tested by `test_resource_scarcity.gd`); **berry bushes alone regrow after 45 s** (a forage-patch exception, not scarcity-breaking); felled trees become logs nodes carrying the species wood yield and never respawn | Same depletion lesson for mines and wood: finite home gold/stone and map control over contested piles; berries are a slow-renewing home food patch. |

Arabia intangibles worth copying (design lessons, not numbers):

- **Open map, few natural walls.** Arabia is tagged "Land" and "Open" (S2); the central plain
  must stay open so early aggression and scouting matter. Wars of Zurna mirrors this with a
  `central_plain_radius = 16 %` of the short playable side kept free of lake, ridges, ponds
  and forest discs, and per-preset openness thresholds in tests.
- **Home resources are a rush target.** S2 notes that limited gold/stone around the Town
  Center makes them a Feudal Age rush target when generated to the front of a base.
  Wars of Zurna places the single home gold/stone nodes with a sideways bias behind the base clearing
  (`inward ± 0.9–1.5 rad`), still within reach but on a readable flank.
- **Neutral contested resources drive map control.** Wars of Zurna puts contested gold/stone
  clusters on a ring at 50 % of the preset `ring_radius` (`CONTESTED_RING_FRACTION = 0.5`).
- **Scouting matters.** Wars of Zurna has 1 far sheep per player (6.6–8.6 m beyond the clearing
  rim) and a 1 boar (5.0–8.6 m) to reward a short scout trip.

---

## 5. Biome, tree density and visual layering

AoE2 evidence (S2, S3, and the ENV-AOE2 sources in
`docs/integration/aoe2_environment.md`):

- Tree species vary by map/region: five tree kinds tied to terrain in AoE (palm, pine,
  beech, oak, forest tree); AoE2 forests are dense clumps of individual trees that block
  movement and buildings; forest trees yield 100 wood, stragglers 125 (S3).
- Density and layering read better than even scatter: broad painted ground washes, clustered
  props around anchors, forest edges as darker walls, and distinct shallow/deep/foam water
  bands (`docs/integration/aoe2_environment.md` §2–3, sources there).
- AoE2 biome identity is mostly cosmetic terrain + species; Wars of Zurna makes it a **data-driven
  gameplay profile** (finite wood per player changes how much wood economy a start can run).

Wars of Zurna biome tree profile (`scripts/domain/maps/map_biome_profile.gd`,
`TREE_PROFILES`; trees per player on mainland for seed 317 matrix, verified by probe
2026-12-28 00:19):

| Biome | Zones/player | Trees/zone | Stragglers | Extra scattered clumps (mainland) | Trees/player (mainland) | Island / sea override | Decision |
|---|---:|---:|---:|---|---:|---|---|
| Desert | 1 | 8 | 3 | `[2]` (near water) | **13** | 13 / 13 | Sparse single "oasis clump" per player — wood is scarce, the archetype (`oasis`) forces this biome. |
| Meadow | 3 | 8 | 3 | `[]` | **27** | 27 / 27 | Default balanced start: main + two side woodlines. |
| Forest | 3 | 8 | 2 | `[5, 5, 5, 5]` | **46** | 30 / 28 | Extra rim groves carve the edge into pockets. |
| Swamp | 3 | 8 | 2 | `[4, 4, 4, 4, 4, 4]` (near water) | **50** | 30 / 28 | Densest cover, clumps biased toward wet margins. |

Ordering holds everywhere: **desert ≪ meadow < forest ≤ swamp** (13 ≪ 27 < 46 ≤ 50 on
mainland; 13 ≪ 27 < 30 = 30 on island/swamp with `ISLAND_CLUMP_SIZE_CAP = 4`; 13 ≪ 27 < 28 = 28
on sea with `SEA_CLUMP_SIZE_CAP = 2` and `ARCHETYPE_MAX_EXTRA_CLUMPS = 1`).

Layering principles adopted in Wars of Zurna (presentation-only, see
`docs/integration/aoe2_environment.md` for exact measured values):

- Broad painterly ground washes per biome (no per-pixel noise), soft soil wear patches
  clustered near camps/trails (counts 8/8/6/7 for meadow/forest/desert/swamp).
- Clustered dressing (pebbles, flowers, bushes, reeds) instead of uniform scatter.
- Lake colour bands (9 concentric rings), foam lace, reeds/rocks/lilies; foam/shallow
  separation at water edges; no grass-tuft layers (removed by user request).
- A dark layered **backdrop forest wall** behind the playable tree belt (hedge row ~10.4 m
  plus 3 staggered conifer/broadleaf rows at 15.0 / 22.5 / 32.0 m; 7–15.5 m tall) frames the
  valley like AoE2's forest-edge walls.
- Resource nodes are clustered landmarks with team-blue claim accents only on resource
  models (wood pile + stump, rock cluster + pickaxe, gold ore + timber brace, berry bush +
  basket); tree trunks carry no ribbon/ring.

Deliberate differences: Wars of Zurna is real-time 3D low-poly with golden-hour lighting and
perspective, not isometric pre-rendered 2D; silhouettes and value separation do the
readability work AoE2 sprites do with pre-baked pixels. No AoE2 textures or sprites exist in
the repository.

---

## 6. Resource depletion and pacing lessons

| Dimension | AoE2 (verified) | Wars of Zurna current | Lesson / decision |
|---|---|---|---|
| Age research time | Feudal **130 s**, Castle **160 s**, Imperial **190 s** (S4) | Age data in run log: Feudal/Castle/Imperial **45 s / 48 s / 65 s** (age costs line of the 2026-12-28 balance run; see layout doc §10) | Wars of Zurna compresses ages ~3× to fit 8–15 min matches (target median ~12 min). |
| Starting Town Center | 4×4 tiles, 2,400 HP, 150 s (S1) | 4.4×4.4 m (4×4 tiles, tile grid landed), 1,500 HP, 60 s, 275 wood, +15 pop (`data/buildings/town_center.tres`) | Same 4×4 tile class as AoE2; faster, smaller numbers. |
| Home gold stock | 12,000–12,800 per player (7–8 tile + 2×4 tile × 800/tile) | **1,500–1,800** per player (1 single node; earlier 3-node 1,200–1,440 pile superseded) | Home gold depletes quickly by design; mid-game gold must come from contested single nodes on the ring. |
| Home stone stock | 3,150 per player (5 tile + 4 tile × 350/tile) | **950–1,250** per player (1 single node; earlier 2-node 520–640 pile superseded) | Stone is scarcer than gold (stone stock < gold stock); contested stone single nodes (750–1,000) matter for fortifications. |
| Contested nodes per player | Neutral 3-tile gold/stone scattered (2-player maps) | **1/2/2/3 single gold nodes + 1/1/2/2 single stone nodes** for 2/4/6/8 players (1,300–1,700 gold / 750–1,000 stone each), sublinear | Keeps contested income meaningful without making big maps resource-flooded. |
| Tree stock | 100 wood/tree (forest) / 125 (straggler), 20 HP | 130–210 wood per tree node by species; 2 wood stacks (110–140 each) per player | Tree nodes are richer and fewer; woodline density is biome-driven. |
| Total map nodes (duel meadow) | — | **98 nodes** on mainland/ponds/island/sea duel meadow (final: single-node gold/stone + 6 fish); **70** on oasis duel (desert, 13 trees/player); 193 / 382 at four / eight | Counts scale with player count and biome; `MapGenerator.NODE_TOTAL = 98` is the meadow duel constant. |
| Match length target | 30–60 min typical | 8–15 min, tune around 12 min (`AGENTS.md` §1.2) | All map numbers above are compressed accordingly. |
| Anti-snowball | Home mines deplete, map control of neutral gold/stone/relics | Home gold/stone single nodes finite + contested ring shared + stone stock < gold stock + `min_spawn_lane_width` / open central plain | The map economy creates a mid-game decision point instead of a passive boom. |

Pacing caveats:

- The latest balance loop run (2026-12-28 00:21–00:26, see layout doc §10) finished only
  1/5 scenarios with Feudal 3:27 median and Castle 10:29 median. This is **not** a map-pass
  result alone: unit/building/age data and `skirmish_world.gd` were being edited
  concurrently (COMBAT-TACTICS AoE2 balance pass, `skirmish_world.gd` mtime 00:26). Treat
  the numbers as a noisy snapshot.
- AoE2's 800-gold/tile mines are large buffers. Wars of Zurna deliberately does not match them:
  a Wars of Zurna home gold node (1,500–1,800 gold, single node) is spent faster than AoE2's
  three-node home gold spread, so spending decisions bite earlier. If playtests show gold
  starvation before the first contested fight, raise `GOLD_HOME_AMOUNT` rather than adding
  nodes (node-count and stock-bound invariants are tested).

---

## 7. HUD / interface zone conventions

| Zone | AoE2 DE (S6, S7) | Wars of Zurna (observed in captures + `docs/HUD.md`) | Decision |
|---|---|---|---|
| Persistent resource readout | Top-left resource bar: resources, population, idle villagers, current age | **Stockpile card** on the left edge above the minimap: Wood / Stone / Gold / Food / Pop; separate idle-workers chip below it | Same information, mirrored to the left column instead of a top strip. Keeps the 3D horizon clear. |
| Menu / meta | Top bar with civilization, objectives, chat, diplomacy, settings, main menu | Objective strip top-centre; chat + Menu buttons top-right | Wars of Zurna keeps the top horizon open; meta buttons are compact top-right. |
| Contextual actions | Command menu bottom-left, changes with the selected unit/building; unit stats bottom-centre | Bottom band anchored to the minimap: BuildBar (centred, 470 px, 6-column grid for 26 buildables, appears when own Workers are selected), TrainPanel (252 px, right, single constructed building), WorkerPanel (316 px, right) | Same "contextual command card adjacent to the minimap" logic; panel position follows the minimap (left side in Wars of Zurna). |
| Selection info | Selected unit/building stats bottom-centre (health, attack, armour, range) | SelectionPanel above the minimap on the left (multi-select chips, upgrade button) | Wars of Zurna puts selection info on the left above the minimap instead of bottom-centre. |
| Minimap | Bottom-right, with signal, filter, hide panels, mode buttons; idle-villager + signal buttons next to it | Bottom-left, 216 px tall with 20 px margins; minimap filter/mode buttons around it | **Mirrored** left vs right. No change requested by the map pass. |
| HUD toggle | Hide panels button / hotkey in DE | `H` / `F10` toggles HUD; hidden-hint chip `HUD hidden — H / F10 to show` | Wars of Zurna keeps an explicit hint chip. |

The map pass changes no HUD code. The only relevant HUD fact for map work: the minimap
draws the generated layout (rivers/lakes/forests/resources) so map preview metadata and
minimap readability are linked (`MapPreviewModel` in §8 of the layout doc).

---

## 8. What Wars of Zurna deliberately does differently

1. **Original art only** — procedural low-poly primitives, vertex colours and shaders;
   golden-hour lighting; no AoE2 sprites, textures, sounds, UI art or isometric rendering.
2. **Compressed economy and match length** — 8–15 min matches; home gold 1,500–1,800
   (single node) vs AoE2 12,000–12,800 (3 nodes); home stone 950–1,250 (single node) vs
   3,150; sheep 4 vs 8; boar 1 vs 2; berry bush stock 320–380 vs 125–150; trees 130–210 wood
   vs 100/125.
3. **No relic node kind** — contested finite gold/stone clusters replace relics as the
   centre-map objective in the resource layout.
4. **Biome as gameplay data** — meadow/forest/desert/swamp drive tree counts, clump shapes,
   zone radius scale and water-biased scatter; oasis forces desert.
5. **Modular archetypes with water geometry** — mainland (lake + corner river + wide fords),
   ponds (2–4 ponds + optional creek), island (one island in an ocean ring, land-connected),
   sea (one island per spawn + central islet, naval-only crossing), oasis (desert + 2–3 ponds).
   Six more archetypes (`arabia`, `black_forest`, `marsh`, `highlands`, `river_crossing`,
   `archipelago`) are deferred to a follow-up.
6. **Hero action and forward settlements** — every player has a hero and builds a forward
   settlement (Town Center + Campfire support post) rather than AoE2's pre-placed starting
   Town Center with 3 villagers and a scout; walls are free-form drag lines, towers stay
   larger than 1×1 for readability.
7. **3D perspective RTS camera** — visibility and silhouette constraints replace AoE2's
   fixed isometric sprite readability; trees are sized at AoE2 tile scale (3.6–4.4 m tall,
   1.8–2.6 m canopy, one tree per 1×1 = 1.1 m tile) instead of the earlier superseded
   8–9 m giants.
8. **Landed vs still planned (as of 02:05)**: the AoE2-style tile grid has landed
   (`BuildGrid`, 1.1 m tiles, `data/buildings/*.tres` normalized, trees **and wood stacks**
   on the same 1×1 tile lattice, `WOOD_STACK_FIT_EXTENT = 1.06 m` model fit), together with
   square/OBB footprint collision helpers and gate building data (COMBAT-TACTICS,
   00:41–01:05). Also landed late: fish shoals in every lake/pond/ocean (budget 6/10/13/17/18
   for duel/four/six/eight/huge, fishing boats catch them), `playable_bounds == ground_size`
   with the flush black `MapEdgeVoid` (no hidden rim), single-node gold/stone (1,500–1,800 /
   950–1,250 home) and 1×1-tile wood stacks. Still pending: wall-gate world state-machine
   docs, mountains/hills placed by the map generator (MAP-MOUNTAINS), the 6 extra archetypes,
   and one open MAP-VERIFY fairness assertion on island six (see layout doc §13).

---

## 9. Open questions / source discrepancies

- **Home gold tiles**: current S2 wiki says 1× **7-tile** gold + 2× 4-tile (5,600 + 6,400 =
  12,000); S5 (2021) and older versions say **8-tile** (6,400 + 6,400 = 12,800). Both are
  recorded here; Wars of Zurna targets the order of magnitude, not the tile count.
- **Per-node food amounts**: S3 pages list boar 300, deer 150, berry bush 150; the S2 Arabia
  table lists boar 340, deer 140, forage bush 125. Values differ by page revision/version;
  both quoted.
- **Tree sizing**: the earlier ratio bands (S10: 3.1–4.1× soldier height, 8–9 m models) are
  withdrawn. The corrected reference is 1×1 tile occupancy per tree with tile-scale height
  and canopy (§3, S11–S13); the tile-scale guard bands live in
  `tests/unit/test_resource_scarcity.gd`, and the older `test_content_models.gd` ratio
  assertions were updated by the same pass.
- **AoE2 costs** (wood/food/gold) are mostly multi-line infobox templates and were not
  extracted exhaustively; this document deliberately quotes only footprints, build times,
  HP, research times and resource stocks that were verified verbatim.
- **6 additional archetypes** are not researched here yet (deferred); this reference may be
  extended when they are scheduled.

