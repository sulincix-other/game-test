# Building Visual Review — All 34 Buildings (merged)

Merged lead review for the building visual redesign pass
(`docs/BUILDING_VISUAL_PASS_CONTRACT.md`). Every building model was rendered
through the shared harness `res://scenes/bootstrap/building_review.tscn`
(1600×900: three-quarter `az 35°` + `--view=front`) and scored **from the PNG
only** on the 5 × 2-point rubric (silhouette/readability, shape/proportion,
palette/value, iconic detail/function, team identity/polish). All 34 buildings
reached **10/10** after iteration.

Per-group evidence and detailed score tables:

- `docs/BUILDING_VISUAL_REVIEW_CORE.md` — 14 Core buildings
- `docs/BUILDING_VISUAL_REVIEW_FRONTIER.md` — 7 Frontier + 8 Wave-2 buildings
- `docs/BUILDING_VISUAL_REVIEW_NATION.md` — 4 nation-unique buildings

## Final score summary (34/34 = 10/10)

| Group | Buildings | Score |
|---|---|---|
| Core (14) | campfire, resource_camp, barracks, archery_range, stable, workshop, watchtower, guard_tower, ballista_tower, blacksmith, healing_shrine, wooden_wall, stone_wall, reinforced_wall | 10/10 each |
| Frontier (7) | market, tavern, siege_foundry, command_post, university, grand_bastion, dock | 10/10 each |
| Wave-2 (8) | farm, mill, hunting_lodge, grand_armory, monastery, bazaar, great_wall, shipyard | 10/10 each |
| Nation (4) | dawnspire_sanctum (Aurelith), forgehold (Ironvale), wardengrove_lodge (Thornwood), caravanserai (Dunescar) | 10/10 each |
| Field (1) | field (worker-tended crop field, `field_structure_factory.gd`, 141 meshes) | 10/10 |

Initial → final highlights (Frontier/Wave-2): Market 7→10, Tavern 6→10, Siege
Foundry 5.5→10, Command Post 7→10, University 6.5→10, Grand Bastion 7.5→10,
Dock 6→10, Farm 7→10, Mill 7→10, Hunting Lodge 5→10, Grand Armory 7.5→10,
Monastery 7→10, Bazaar 6→10, Great Wall 6.5→10, Shipyard 5→10. Core initials
were 6.5–8.0 and Nation initials 7.5–8.0 (see per-group docs).

## Evidence

- Finals: `/tmp/opencode/building_review/final/<short>.png` and
  `<short>_front.png` (68 images, 34 buildings; `field*.png` re-captured by lead
  from the current harness at 19:37).
- Contact sheet (all 34, 6 columns, labelled): 
  `/tmp/opencode/building_review/contact_sheet_34.png` (generated with
  `python3 /tmp/opencode/make_building_contact_sheet.py <final_dir> <out.png>`;
  inspected by lead — consistent palette, distinct silhouettes, team_blue
  accents on every model).
- Before/iteration shots: `/tmp/opencode/building_review/{before,iter}/`.

## Automated contract

`tests/unit/test_content_models.gd` enforces per-model mesh budget (≤145),
footprint overhang ≤ +0.25 m, height bands, required named nodes/materials and
recolor checks; run it together with `test_code_hygiene.gd` after any model
edit. Final status is recorded in `docs/integration/LEAD_CHECKLIST.md`.

## Known limitations

- The harness three-quarter camera auto-frames by bounding sphere, so the
  nearest bottom-front corner of the largest models (dock, great wall,
  shipyard) touches/clips the frame edge; grounding and symmetry were verified
  on `--view=front` captures and by measured bounds.
- Bright flame/pale materials bloom toward cream in direct sunlight (shared
  palette style).
- Field stubble/replanting states remain driven by `field_structure_factory.gd`
  runtime helpers (`apply_field_visual`), unchanged by this pass.
