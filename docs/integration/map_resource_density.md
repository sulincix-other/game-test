# AoE2 Arabia Resource Density & Map Fill Wave (Rev 73)

Map-domain wave implementing Age of Empires II: Arabia-inspired starting
resource density, mine clusters, wild woodlands and full-field dressing.

## Per-player starting resources (MapBiomeProfile)

| Resource | Contract |
|---|---|
| Sheep | 8/player: 4 close square cluster (auto-claimed inside 9 m) + 2 distant pairs; 100 food each |
| Boar | 2/player; 340 food each |
| Berries | 1 six-bush hex patch/player; 120–130 food/bush (regrows) |
| Deer | 1 three-deer herd/player; 140 food each |
| Home gold | 3-node pile; 700–900 gold/node (2100–2700 total) |
| Home stone | 2-node pile; 550–700 stone/node (1100–1400 total) |
| Contested mines | 2-node gold (500–700/node) + 2-node stone (320–450/node) clusters on sublinear mid-map ring |
| Wood stacks | 2 compact 1×1 starter stacks/player; 80–110 wood each |
| Trees | All standing trees are harvestable; 95–135 wood by species |
| Fish | Shoals 300 food; spacing 4.5 m with farthest-point spread; home+shared+contested budget |

## Map fill

- Mirrored neutral wild woodland zone pairs (`MapGenerator`) and wild grove
  pairs (`MapTreeLayout.place_wild_groves`) fill outer/mid land maps with
  choppable 1×1-tile trees deterministically; ocean archetypes keep compact
  island layouts.
- `MapMountainLayout` extra hill pairs per preset (duel 2, four 3, six 4,
  eight 5, huge 7); backdrop hill swell threshold aligned to 1.6 m.
- `ValleyBiomeDressing`/`ValleyDressing` scale counts and scatter footprint to
  the full expanded playable area (no central-only dressing patch).
- `test_valley.tres` authored map carries two extra wild forest zones.

## Verification

Targeted map/resource/scarcity/generation/preview/multiplayer/seeded suites
run on the wave; stale `test_resource_variety` soldier-drill expectation now
asserts worker-only `cannot_train` rejection and `test_harvest_world` verifies
one chopper per tree then shared log-pile gathering; each rerun PASS.
