# Resource icon redesign (wood / stone / gold / food)

## Problem
The four core resource glyphs (used at 18–20 px in the HUD Stockpile column, 14 px in detail costs, 10–12 px in command-menu cost strips and larger in tooltips/inspect) were muted brown/grey/yellow blobs that were hard to tell apart from a distance.

## New glyph design (`SkirmishHudIcons._draw_resource` / `_draw_food_resource`, 48×48 → scaled)

| Resource | Hue | Unmistakable silhouette |
|---|---|---|
| Wood | warm orange/amber + fresh green | crossed bright-orange logs with large pale cut-end rings and a green leaf sprout |
| Stone | cool blue-grey / ice highlight | angular faceted boulder cluster with bright top facet + dark slate side plane + small side rock |
| Gold | saturated yellow-gold + white shine | two overlapping bright coins, thick gold rim and large white-gold star sparkle |
| Food | saturated red + cream bone + green herb | bold diagonal roast drumstick with double-knobbed cream bone, meat highlights/shadow and leaf |

- HUD Stockpile/ResourceColumn icons enlarged **18 → 20 px** in `scenes/ui/skirmish_hud.tscn` (all five column icons incl. Population for alignment; layout at 1600×900 and 1280×720 re-verified).
- `_finish_icon()` still applies the 1 px dark silhouette outline + bottom shade for contrast on slate tiles.
- No API changes: `SkirmishHudIcons.get_icon(&"resource.wood"|"stone"|"gold"|"food")` keys unchanged; command-menu cost strip, detail costs, tooltips, inspect, network HUD and tutorial share the same textures.

## Verification
- Preview sheet (64/48/32/24/18/14 px on dark HUD panels): `/tmp/opencode/icon_preview/resource_icons.png` — four distinct hues/shapes readable down to 14 px.
- Real HUD crop after change: `/tmp/opencode/icon_preview/hud_resource_crop.png` (Stockpile) and `hud_plant_tab_crop.png` (cost strip drumstick at 10 px).
- `test_skirmish_hud_icons.gd` **7/7 PASS** (deterministic/cached/distinct keys).
- `test_skirmish_hud_resource_panel.gd` **7/7 PASS** including 1600×900 + 1280×720 resource column layout/tooltips.
- `test_release_config.gd` 14 tests (one doc needle fixed and rerun alone) PASS; docs sync updated.
