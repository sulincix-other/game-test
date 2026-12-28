# Map Archetypes (modular map generation types)

> **Superseded structure note (2026-12-28):** the 5 hardcoded
> `scripts/domain/maps/archetypes/*.gd` scripts described below were migrated
> to data-driven `MapArchetypeConfig` resources under
> `data/maps/archetypes/*.tres` (10 map types total: mainland, ponds, island,
> sea, oasis, highlands, riverlands, twin_lakes, badlands, marshlands). See
> [`map_archetypes_config.md`](map_archetypes_config.md) for the current
> contract, schema and "add a map via `.tres`" workflow; the preview shape and
> legacy 5 metadata/output rules below still apply.

Status: domain/generation + tests + overview renders complete. UI (`SETUP`),
water/ground rendering (`ATMOSPHERE`) and match wiring (`skirmish_match.gd`,
lead) consume the contract below.

## 1. Contract

- `scripts/domain/maps/map_archetype.gd` — `class_name MapArchetype extends
  RefCounted` base:
  - `get_id() -> StringName`, `get_display_name() -> String`,
    `get_description() -> String`, `get_tags() -> PackedStringArray`
    (Turkish labels ok), `get_preview() -> Dictionary`,
    `generate(seed, size_id, player_count, base) -> MapDefinition`.
  - Preview dictionary: `{kind: StringName, land: Array[{center: Vector2 in
    [-1,1], radius: float}], water: Array[{center, radius}], river:
    PackedVector2Array, accent: Color}` (centers normalised to the preview
    half-size, radii as fractions of the half-size).
- `scripts/domain/maps/map_archetype_registry.gd` — `MapArchetypeRegistry`:
  - `DEFAULT_ID = &"mainland"`.
  - `get_ids() -> Array[StringName]` ordered:
    `[&"mainland", &"ponds", &"island", &"sea", &"oasis"]`.
  - `get_archetype(id)`, `normalize(id)` (empty/unknown -> `mainland`),
    `get_label(id)`, `get_description(id)`, `get_tags(id)`, `get_preview(id)`.
  - Instances are cached; scripts are loaded lazily from
    `ARCHETYPE_SCRIPT_PATHS`.
- Concrete archetypes in `scripts/domain/maps/archetypes/`:
  - `mainland_archetype.gd` — default open-field valley (delegates to
    `MapGenerator.generate_mainland`; byte-for-byte identical output to the
    pre-archetype generator, `test_valley.tres` stays valid mainland).
  - `ponds_archetype.gd` — open plain, 2–4 ponds outside the central plain,
    optional corner creek + 2 wide fords (non-duel presets), edge forests,
    one low ridge pair, fully land-connected.
  - `island_archetype.gd` — one large island (`radius = min(half) * 0.74`)
    inside an ocean ring, spawns on a ring inside the island
    (`0.52 * island_radius`), coastal forest band per spawn, best-effort low
    ridge pair, fully land-connected. Fish sit in the ocean ring.
  - `sea_archetype.gd` — ocean archipelago: one island per spawn
    (`radius = clamp(ring * 0.36, 11.3, 18.5)`, clamped by bounds and a
    >= 3.2 m channel to neighbours) plus a central islet when room allows.
    Spawns sit on distinct islands; **crossing is naval-only** (ships built
    at a Dock; no land path between islands).
  - `oasis_archetype.gd` — desert reskin/variant (cheap proof of
    extensibility): `biome = desert`, 2–3 oasis ponds, no river, edge scrub
    forests, land-connected.
- `MapDefinition` new fields (all backward-compatible defaults):
  - `map_type_id: StringName = &"mainland"`.
  - `extra_water_centers: PackedVector2Array`, `extra_water_radii:
    PackedFloat32Array` (ponds / oasis).
  - `land_centers: PackedVector2Array`, `land_radii: PackedFloat32Array`
    (ocean islands; when non-empty, everything outside the island discs is
    ocean flooded to `water_level`, seabed below it).
  - `land_elevation: float = 0.35` (island plateau top at
    `water_level + land_elevation`; spawn pads stay at y = 0).
  - Helpers: `has_ponds()`, `has_ocean()`, `is_mainland_type()`,
    `has_water()` (now includes ponds/ocean), `get_water_bodies()` (entries
    `{kind: &"lake"|&"pond"|&"ocean", center, radius[, islands]}`, ocean
    entry has `radius = 0` and `islands` count), `get_land_bodies()`
    (`{center, radius}` per island).
  - `validate()` rejects unknown `map_type_id`, mismatched parallel arrays,
    > 12 ponds, > 16 islands, non-finite/out-of-bounds centers and
    non-positive radii/elevation.
- `MapGenerator.generate_for_match(seed, size_id, player_count = 0, base =
  null, map_type_id = &"")` — resolves via the registry (`""`/unknown ->
  `mainland`) and calls `archetype.generate(...)`.
  `MapGenerator.generate_mainland(...)` holds the original generator body.
  Archetype layouts are built in `scripts/domain/maps/map_archetype_builder.gd`
  and share the preset footprint, resource multiplier and layout rules in
  `MultiplayerMapBuilder` (resource layout seed is salted with the archetype
  id for non-mainland maps; total counts are unchanged, fish total =
  `max(3, ceil(3 * multiplier))`).
- `TerrainShape` extensions (pure math, no scene dependency):
  - `pond_edge_radius`, `pond_distance`, `is_pond`, `land_edge_radius`,
    `ocean_distance` (positive in open ocean, negative inland),
    `is_ocean`, `is_land`, `lake_signed_distance`.
  - `water_distance` = signed distance to nearest still water (lake, ponds,
    ocean; river ignored), `is_water` includes lake/pond/ocean/river,
    `is_naval_water` = lake/pond/ocean, `water_surface_y` returns
    `water_level` whenever `has_water()` (else 0.0), `nearest_water_point`
    returns the shoreline of the nearest lake, pond or island coast.
  - Heights: island plateau (`water_level + land_elevation + base * 0.55`,
    clamped >= `water_level + 0.08`) blending over a 6 m beach shoulder;
    ocean seabed `water_level - water_depth` via smoothstep out to 16 m;
    pond basins blend to `water_level - water_depth` with a 7 m shoulder.
    Mainland/river/lake/ford formulas are unchanged when the new fields are
    empty.
- `MultiplayerMapValidator` branches by archetype:
  - `mainland`: existing strict rules (lake outside plain, corner river with
    2–4 fords, 1 low ridge pair, edge-biased compact forests, open-field
    rules, layout cluster checks, land connectivity).
  - `ponds` / `oasis`: no main lake, 2–4 ponds within radius 2.6–4.4 m,
    outside the central plain, clear of spawns, spaced apart; optional creek
    validated edge-to-edge with 2–4 fords on the centerline, clear of
    spawns/ponds; 0–1 ridge pairs; edge-biased forests; land connectivity.
  - `island` / `sea`: ocean required, no main lake, islands inside
    `playable_bounds` with an ocean rim, inter-island ocean separation,
    playable corners ocean, ocean area fraction >= 0.12 (island) / >= 0.30
    (sea); island: exactly one land disc with the central plain on land;
    sea: >= 1 island per spawn, each spawn on its own island; forests compact
    and on islands, one within 20 m of every spawn; ridges optional; **no
    land-connectivity requirement for sea** (naval-only crossing).
  - All archetypes still pass resource layout validation: land nodes on dry
    land inside `playable_bounds`, fish only in navigable still water
    (`is_naval_water`, never the river), spacing/amount/cluster rules.

## 2. Adding a new archetype

1. Create `scripts/domain/maps/archetypes/<id>_archetype.gd`
   (`extends MapArchetype`) implementing the getters + preview + `generate`
   (delegate to a builder helper if the layout needs custom geometry).
2. Add `&"<id>": "res://scripts/domain/maps/archetypes/<id>_archetype.gd"` to
   `MapArchetypeRegistry.ARCHETYPE_SCRIPT_PATHS` and append `&"<id>"` to
   `ORDERED_IDS` (last = lowest priority in pickers).
3. Add any archetype-specific validation branch in
   `MultiplayerMapValidator` and a preview/render style consumer if needed.
4. Add tests in `tests/integration/test_map_archetypes.gd` (add the id to
   `ARCHETYPES`) — the preset sweep, determinism, land/water and shore query
   tests run automatically for every registered id.

No scene, UI or networking file needs to change: the selection screen reads
`MapArchetypeRegistry.get_ids()` and preview data, and `skirmish_match.gd`
only needs to forward `map_type_id`.

## 3. Screenshots (rendered overviews)

Open-field mainland presets (seed 317) in `/tmp/opencode/open_maps/`:
`open_duel.png`, `open_four.png`, `open_six.png`, `open_eight.png`,
`open_huge.png` (plus suite logs in the same folder).

Archetype overviews in `/tmp/opencode/map_types/`:
- Four-player (seed 317): `mainland_four.png`, `ponds_four.png`,
  `island_four.png`, `sea_four.png`, `oasis_four.png`.
- Extra views: `island_duel.png`, `sea_duel.png`, `ponds_duel.png`,
  `oasis_duel.png`, `sea_huge.png`, `island_eight.png`.

Rendered through `skirmish_match.tscn` + `TestValleyMap.rebuild_for_definition`
with world/HUD hidden (harness `/tmp/opencode/map_type_shots.gd`,
`DISPLAY=:2`).

## 4. Per-archetype layout summary

| Archetype | Land | Water | Connectivity | Fish | Notes |
|---|---|---|---|---|---|
| mainland | full rect | lake + corner river + 2–4 fords | land + fords | lake | unchanged default, passes open-field metrics |
| ponds | full rect | 2–4 ponds + optional corner creek + 2 fords | land + fords | ponds | central plain 100% open |
| island | 1 disc `0.74*min(half)` | ocean ring | land (island) | ocean | coastal forest band, spawn banners inside coast |
| sea | 1 island per spawn (+ central islet) | ocean channels | **naval only** | ocean | ships/Dock needed; no land lane |
| oasis | full rect | 2–3 oasis ponds | land | ponds | `biome = desert`, no river |

## 5. Lead / other-agent hand-off

- **skirmish_match.gd (lead):** currently calls
  `MapGenerator.generate_for_match(match_seed, match_size_id, 2,
  _map.definition)` — it does not forward the archetype yet and always
  passes `2` players. Wire it as
  `MapGenerator.generate_for_match(seed, match_plan["size_id"],
  roster_player_count, _map.definition, match_plan["map_type_id"])` (and
  `MatchSetupState.resolve_match_plan` already returns `map_type_id`;
  `MatchSetupState.configure(..., p_map_type)` stores it). For sea maps the
  AI needs naval transport/ship logic to leave its island (current AI builds
  a Dock and ships only when water is nearby; cross-island land expansion is
  not implemented) — treat sea as human/naval or document the AI limit in
  the lobby until naval AI exists.
- **SETUP (done by their pass):** `MatchSetupState` / `MapTypeCatalog` /
  game-setup + map-select cards already enumerate
  `MapArchetypeRegistry` and `test_map_select.gd` passes.
- **ATMOSPHERE (done by their pass):** `ValleyWater` / `ValleyGround`
  already render the ocean plane, island foam, pond surfaces and desert
  ground from `land_centers/radii`, `extra_water_*`, `map_type_id`
  (`test_water_visuals.gd` ocean/pond tests pass).
- **BOUNDS:** `TestValleyMap.playable_bounds` stays inside `ground_size`;
  for ocean maps the playable rectangle is ocean outside islands, so the
  surrounding void rim is still black/unshaded and ocean visuals cover the
  full ground plane.
- **MapSizePreset API/IDs** are unchanged; `perf` note: archetype generation
  costs ~50–220 ms per map headless (sea/island faster, ponds/oasis slower).

## 6. Known limitations

- Sea archetype has no land bridge (intentional naval-only design); land
  units cannot reach another player's island. Island and ponds/oasis remain
  fully land-connected.
- `MapOpenness.min_spawn_lane_width` is 0 for sea (disconnected islands);
  open-field thresholds apply to mainland (and `central_plain_open_fraction`
  > 0.995 for ponds/oasis/island).
- `test_forests.gd` (unowned) still expects old forest zone radii 5.0–8.0
  and 10+ decorative trees per zone — the open-field generator now uses
  compact 3.9–4.8 m zones; needs the forest owner to re-baseline.
- `test_wall_line_building.gd` / `test_wall_line_match.gd` currently fail at
  setup in the shared tree because `force_age_advance` returns
  `{ok:false, reason:&"advancing"}` / wall tool mode is unavailable
  (external age/HUD state, unrelated to map bounds).
- `test_multiplayer_world.gd::test_per_player_ai_economies_and_nation_resolution`
  fails externally because `data/buildings/campfire.tres` currently has
  `trains = []` and no starting town center is spawned yet; the test now
  picks whichever owned building trains `unit.worker` (`_worker_trainer`).
