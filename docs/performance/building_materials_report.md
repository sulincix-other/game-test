# Building Materials — Natural Medieval Palette Report

**Agent:** BUILDING-MATERIALS (subagent, no commit/push)
**Revision:** HEAD `a3f9a90` + concurrent WIP worktree (others editing maps/forest, world/bridge, animation, lighting, props)
**Scope / files owned and changed:**
- `scripts/presentation/content/building_material_palette.gd` (new) — building-only muted medieval material remap, cached `StandardMaterial3D` per palette id, `apply_to_model(root)` post-process.
- `scripts/presentation/content/placeholder_model_factory.gd` (minimal hook) — `build_structure_model()` now funnels its return through `_finish_structure_model(key, model)`, which applies `BuildingMaterialPalette.apply_to_model(model)` only when the key starts with `building.`. Unknown-key warning path, resource keys, bespoke bridge and field paths are preserved.
- `docs/performance/building_materials_report.md` (this report).

No character/unit models, hand rig, animation, world/bridge scripts, environment, HUD, effects, maps, data, tests, tools, `placeholder_palette.gd`, `structure_model_factory.gd` or existing docs were modified. Temporary probes/screenshots live outside the repo in `/tmp/opencode/building_materials/`.

---

## 1. Problem audit (before)

Building factories author 93 palette ids from `PlaceholderPalette` (plus `prop_builder.gd` recipes). Under the golden-hour match lighting (warm sun `(1, 0.82, 0.62)` at 1.36, ACES exposure 0.99, saturation 1.15) several families read as extreme / toy-like:

- **Roofs:** `roof_slate` (`#4f5d6b`) rendered saturated navy-violet (town center, barracks, forgehold, university, tavern); `roof_red` (`#9c4a3c`) rendered coral/vermilion (house, mill, farm, market); `roof_teal` (`#3a636b`) rendered bright blue-teal (caravanserai dome, bazaar, dock); `roof_green` (`#4c6b4a`) rendered vivid leaf green (wardengrove lodge).
- **Whites / near-whites:** `ivory` (`#f3ead4`, V 0.95), `cloth_white` (`#efeae0`, V 0.94), `target_cream`, `plaster`, `stone_light`, `steel_light` clipped to white highlights in warm sun (Dawnspire, monastery walls, market awning stripes, farm braces, chimney caps).
- **Muted-royal accents:** `royal_purple` (`#60417f`), `teal`/`deep_teal` (`#2f7377`/`#1f4f58`), `crimson` (`#9e3038`), `cloth_red`, `cloth_wine`, `target_red`, `berry_red` read saturated/regency (monastery stained glass, bazaar, caravanserai awnings/doors, farm barn, market canopy, dock shutters).
- **Metals:** `gold` (`#d8b45a`), `gold_bright` (`#f0cb62`, emission 0.12), `gold_dark` (`#a9852f`, S 0.72), `bronze` (`#b5793a`, S 0.68), `gold_ore`/`gold_ore_bright` (`#ffe07a`, emission 0.6) rendered bright lemon-gold trims everywhere (341 + 238 usages).
- **Emissives / neon feel:** `window_glow` (`#ffc656`, emission 1.5), `flame_yellow` (`#ffd35a`, emission 2.4), `flame_orange` (`#ff8a2a`, 1.8), `ember_glow` (`#ff6a2a`, 1.7), `sun_orange` (`#f39a2c`, emission 1.3), `holy_glow`, `heal_glow` (`#8ff0a0`), and (in the remap table for future-proofing) `rune_glow` (`#6fe2ff`) clipped to white/neon blobs.
- **Wood / thatch:** `wood*`, `plank*`, `thatch`, `hay`, `log_end` were visibly orange-saturated under the warm sun; `soot` (`#2b2b2e`) cool near-black.

## 2. Remap design

`BuildingMaterialPalette` layers a building-only remap over `PlaceholderPalette` without mutating the shared palette:

1. **Rule set:** 91 palette ids remapped into muted earth-tone families — weathered timber/plank, limewash plaster, pale limestone `ivory`, undyed linen/hemp canvas, matte thatch/hay, warm grey stone, weathered slate/clay/moss/verdigris roofs, faded brick/burgundy/plum/patina cloth and paint, aged brass/bronze/ochre trims, tarnished steel, dark wrought iron, warm candle-amber windows/embers/hearth flames and soft herbal/candle glows.
2. **Color bounds (after):** non-emissive building albedos: max saturation 0.57 (`amber`), max value 0.83 (`ivory`), min value 0.21 (`soot`); saturation dropped most on `deep_teal` (−0.31 S), `teal` (−0.26 S), `roof_teal` (−0.24 S), `sun_orange` (−0.29 S), `gold_dark` (−0.25 S), `royal_purple` (−0.23 S), `heal_glow` (−0.25 S); values dropped on all whites (`ivory` 0.95→0.83, `cloth_white` 0.94→0.82, `hay` 0.87→0.72, `gold_bright` 0.94→0.73).
3. **Material tuning (`StandardMaterial3D`):**
   - Matte materials (wood, stone, plaster, thatch, cloth, leather, foliage): metallic 0.0, roughness 0.86–1.0, `metallic_specular = 0.26`.
   - Restrained metals: `gold` 0.40/0.56, `gold_bright` 0.42/0.50, `gold_dark` 0.38/0.60, `bronze` 0.42/0.58, `steel*` 0.38–0.48 metallic / 0.47–0.58 roughness, `iron_dark` 0.28/0.68, `metallic_specular = 0.42`; `gold_bright` emission removed, `gold_ore_bright` emission 0.6→0.06.
   - Emissives stay readable but warm candle-amber/ember, not neon: `window_glow` emission 1.5→0.92 with warm `#ffc77e`; `window_glow_soft` 0.8→0.5; `flame_yellow` 2.4→1.25 with `#f7cc84`; `flame_orange` 1.8→1.0; `flame_red` 1.3→0.78; `ember_red` 1.4→0.78; `ember_glow` 1.7→0.88; `sun_orange` 1.3→0.7; `holy_glow` 1.5→0.75; `heal_glow` 1.6→0.68 (soft herbal candle `#d9dca2`); `rune_glow` neon cyan `#6fe2ff` → warm candle gold `#dabf87`, emission 1.4→0.75 (entry included although buildings currently do not reference it).
   - Extra explicit emission colors on all emissive entries keep glow hues warm instead of “albedo lerped to white”.
4. **Identity preserved through muted earth families:**
   - Town Center / House / Barracks / Tavern: dark slate/grey roofs, warm limewash/timber framing, weathered clay porch roofs.
   - Farm / Mill / Market: faded oxblood-brick barn, weathered terracotta roof, muted thatch/straw/sacks, faded brick-and-linen awning.
   - Monastery / Dawnspire: warm limestone/alabaster instead of pure white, aged brass trims, candle-warm windows/flames, muted plum stained glass.
   - Forgehold: charcoal slate, dark iron, warm ember/forge glow (no neon orange/white blowout).
   - Caravanserai / Bazaar: sandstone/sand walls, verdigris-grey dome/awnings, aged brass, faded crimson accents.
   - Wardengrove Lodge: muted moss/leaf-sage roof tiles, warm log cabin timber, bone totem; Dock: weathered verdigris gable, warm plank pier, muted fish/rope props.
   - Great Wall / Gate: warm sandstone-grey stone instead of cool white-grey; team banners/accents unchanged.

### Remap rules summary

| Source family | Rule | Examples |
|---|---|---|
| `roof_teal`/`roof_green`/`roof_plum`/`roof_red`/`roof_rust`/`roof_slate` | desaturate 0.08–0.24, darken ~0.04–0.11, shift blue roofs toward grey/verdigris slate | `roof_slate #4f5d6b→#474b4e`, `roof_teal #3a636b→#465750`, `roof_red #9c4a3c→#7b4a3e` |
| `royal_purple`, `teal`, `deep_teal`, `crimson`, `cloth_red`, `cloth_wine`, `target_red`, `berry_red` | fade toward brick/plum/patina, cap S ≈ 0.55 | `deep_teal #1f4f58→#2d4543`, `royal_purple #60417f→#58465f`, `crimson #9e3038→#773a38` |
| `gold*`, `bronze`, `amber`, `gold_ore*` | aged brass/ochre/bronze; lower metallic/raise roughness; drop bright emission | `gold #d8b45a→#a98c55`, `gold_bright #f0cb62→#bb9d62` |
| `ivory`, `plaster*`, `cloth_cream`, `cloth_white`, `bone`, `target_cream`, `sand*`, `canvas*`, `stone_light`, `steel_light`, `log_end` | warm and lower value (cap V ≤ 0.83 non-emissive), keep distinct warm hues/values | `ivory #f3ead4→#d4c8ae`, `plaster #ddd0b4→#c6b594`, `cloth_white #efeae0→#cfc8b8` |
| `wood*`, `plank*`, `bark`, `leather*`, `rope`, `thatch`, `hay` | desaturate orange/ochre, darken slightly, roughen | `wood #7a5636→#69513b`, `thatch #c2a052→#99845a` |
| `iron_dark`, `steel*`, `soot`, `smoke`, `rock*`, `stone*` | warm dark iron/soot, avoid blue-black/near-white, tarnished steel | `iron_dark #3a4046→#3b3a38`, `soot #2b2b2e→#35322e`, `steel_light #c6ced4→#a8aaa3` |
| `window_glow*`, `flame_*`, `ember_*`, `holy_glow`, `heal_glow`, `sun_orange`, `rune_glow` | warm candle/ember hues, lower emission energy 0.03–1.25, explicit warm emission colors | `window_glow #ffc656/1.5→#e0ac60/0.92`, `flame_yellow #ffd35a/2.4→#e3b873/1.25` |
| `team_blue*` | **untouched**: returned as the shared `placeholder_team_blue*` materials so `TeamColorApplier`, `UnitMultiMeshBatch` and `StaticModelBatcher.canonical_material_key` keep working unchanged | `placeholder_team_blue` `#3f7fbf`, dark `#2b5a8a`, light `#6fa6d6` |

### Full color table (91 remapped ids)

| Category | Palette id | Before albedo / M / R / emission | Building albedo / M / R / emission | ΔS | ΔV |
|---|---|---|---|---:|---:|
| Timber, plank, rope and leather | `wood` | #7a5636 M0.00/R0.95 | #69513b M0.00/R0.94 | -0.12 | -0.07 |
| Timber, plank, rope and leather | `wood_dark` | #523621 M0.00/R0.95 | #473528 M0.00/R0.95 | -0.16 | -0.04 |
| Timber, plank, rope and leather | `wood_light` | #a67e52 M0.00/R0.95 | #8c7056 M0.00/R0.92 | -0.12 | -0.10 |
| Timber, plank, rope and leather | `plank` | #8d6a45 M0.00/R0.95 | #786048 M0.00/R0.93 | -0.11 | -0.08 |
| Timber, plank, rope and leather | `plank_light` | #b38a5a M0.00/R0.90 | #957c60 M0.00/R0.90 | -0.14 | -0.12 |
| Timber, plank, rope and leather | `bark` | #6b4a30 M0.00/R0.95 | #5c4735 M0.00/R0.96 | -0.13 | -0.06 |
| Timber, plank, rope and leather | `log_end` | #d4b27c M0.00/R0.90 | #b59c78 M0.00/R0.90 | -0.08 | -0.12 |
| Timber, plank, rope and leather | `rope` | #c2a878 M0.00/R0.95 | #a59271 M0.00/R0.95 | -0.07 | -0.11 |
| Timber, plank, rope and leather | `leather` | #7a5436 M0.00/R0.90 | #6d533c M0.00/R0.90 | -0.11 | -0.05 |
| Timber, plank, rope and leather | `leather_dark` | #463122 M0.00/R0.90 | #403227 M0.00/R0.92 | -0.12 | -0.02 |
| Timber, plank, rope and leather | `cloth_brown` | #8a6a48 M0.00/R0.95 | #78624b M0.00/R0.95 | -0.10 | -0.07 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `thatch` | #c2a052 M0.00/R0.95 | #99845a M0.00/R0.96 | -0.17 | -0.16 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `hay` | #dfbe68 M0.00/R0.95 | #b39a60 M0.00/R0.95 | -0.07 | -0.17 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `canvas` | #d8c9a3 M0.00/R0.95 | #b9a886 M0.00/R0.96 | +0.03 | -0.12 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `canvas_dark` | #a89872 M0.00/R0.95 | #93846a M0.00/R0.96 | -0.04 | -0.08 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `plaster` | #ddd0b4 M0.00/R0.95 | #c6b594 M0.00/R0.95 | +0.07 | -0.09 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `plaster_dark` | #b9aa8b M0.00/R0.95 | #a3937a M0.00/R0.95 | +0.00 | -0.09 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `ivory` | #f3ead4 M0.00/R0.90 | #d4c8ae M0.00/R0.92 | +0.05 | -0.12 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `cloth_cream` | #e6dcc3 M0.00/R0.95 | #c9bda3 M0.00/R0.96 | +0.04 | -0.11 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `cloth_white` | #efeae0 M0.00/R0.95 | #cfc8b8 M0.00/R0.96 | +0.05 | -0.13 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `bone` | #e4dcc4 M0.00/R0.85 | #bdb29c M0.00/R0.90 | +0.03 | -0.15 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `target_cream` | #efe2c4 M0.00/R0.90 | #cbbd9f M0.00/R0.95 | +0.04 | -0.14 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `sand` | #d0bd92 M0.00/R0.95 | #b5a381 M0.00/R0.96 | -0.01 | -0.11 |
| Thatch, hemp canvas, limewash plaster and undyed linen | `sand_dark` | #a68e5e M0.00/R0.95 | #948266 M0.00/R0.96 | -0.12 | -0.07 |
| Stone, rock, soot, smoke and basin water | `stone` | #8d8a82 M0.00/R0.95 | #807b73 M0.00/R0.96 | +0.02 | -0.05 |
| Stone, rock, soot, smoke and basin water | `stone_light` | #b3afa2 M0.00/R0.95 | #a39b8c M0.00/R0.96 | +0.05 | -0.06 |
| Stone, rock, soot, smoke and basin water | `stone_dark` | #5e5b55 M0.00/R0.95 | #524e48 M0.00/R0.96 | +0.03 | -0.05 |
| Stone, rock, soot, smoke and basin water | `rock` | #7d7c77 M0.00/R0.95 | #75726c M0.00/R0.96 | +0.03 | -0.03 |
| Stone, rock, soot, smoke and basin water | `rock_dark` | #5a5a57 M0.00/R0.95 | #53504c M0.00/R0.96 | +0.05 | -0.03 |
| Stone, rock, soot, smoke and basin water | `rock_light` | #9c9a91 M0.00/R0.95 | #8e8b83 M0.00/R0.96 | +0.01 | -0.05 |
| Stone, rock, soot, smoke and basin water | `soot` | #2b2b2e M0.00/R0.95 | #35322e M0.00/R0.97 | +0.07 | +0.03 |
| Stone, rock, soot, smoke and basin water | `smoke` | #b9b9bd M0.00/R1.00 | #a4a5a1 M0.00/R1.00 | +0.00 | -0.09 |
| Stone, rock, soot, smoke and basin water | `water_blue` | #4f8fa8 M0.00/R0.35 | #4e7684 M0.00/R0.45 | -0.12 | -0.14 |
| Stone, rock, soot, smoke and basin water | `water_light` | #8fc7d8 M0.00/R0.35 | #86a7ad M0.00/R0.45 | -0.11 | -0.17 |
| Stone, rock, soot, smoke and basin water | `water_foam` | #e2f2f6 M0.00/R0.50 em 0.15 | #c6d0cb M0.00/R0.60 em 0.05 #d9dfd8 | -0.03 | -0.15 |
| Weathered roofs (clay, slate, moss, plum, verdigris) | `roof_red` | #9c4a3c M0.00/R0.90 | #7b4a3e M0.00/R0.92 | -0.12 | -0.13 |
| Weathered roofs (clay, slate, moss, plum, verdigris) | `roof_slate` | #4f5d6b M0.00/R0.90 | #474b4e M0.00/R0.92 | -0.17 | -0.11 |
| Weathered roofs (clay, slate, moss, plum, verdigris) | `roof_green` | #4c6b4a M0.00/R0.90 | #495644 M0.00/R0.93 | -0.10 | -0.08 |
| Weathered roofs (clay, slate, moss, plum, verdigris) | `roof_rust` | #90583a M0.00/R0.85 | #725342 M0.00/R0.92 | -0.18 | -0.12 |
| Weathered roofs (clay, slate, moss, plum, verdigris) | `roof_plum` | #654153 M0.00/R0.85 | #55444a M0.00/R0.90 | -0.16 | -0.06 |
| Weathered roofs (clay, slate, moss, plum, verdigris) | `roof_teal` | #3a636b M0.00/R0.85 | #465750 M0.00/R0.92 | -0.26 | -0.08 |
| Faded cloth, banners, stained glass and painted accents | `crimson` | #9e3038 M0.00/R0.88 | #773a38 M0.00/R0.90 | -0.17 | -0.15 |
| Faded cloth, banners, stained glass and painted accents | `cloth_red` | #a8453c M0.00/R0.90 | #7f463d M0.00/R0.90 | -0.12 | -0.16 |
| Faded cloth, banners, stained glass and painted accents | `cloth_wine` | #74303f M0.00/R0.88 | #5e363b M0.00/R0.90 | -0.16 | -0.09 |
| Faded cloth, banners, stained glass and painted accents | `cloth_navy` | #2d3d59 M0.00/R0.90 | #34404d M0.00/R0.94 | -0.17 | -0.05 |
| Faded cloth, banners, stained glass and painted accents | `royal_purple` | #60417f M0.00/R0.85 | #58465f M0.00/R0.88 | -0.23 | -0.13 |
| Faded cloth, banners, stained glass and painted accents | `teal` | #2f7377 M0.00/R0.85 | #3f5a57 M0.00/R0.90 | -0.31 | -0.11 |
| Faded cloth, banners, stained glass and painted accents | `deep_teal` | #1f4f58 M0.00/R0.88 | #2d4543 M0.00/R0.92 | -0.30 | -0.07 |
| Faded cloth, banners, stained glass and painted accents | `target_red` | #b8403a M0.00/R0.90 | #8e463f M0.00/R0.90 | -0.13 | -0.16 |
| Faded cloth, banners, stained glass and painted accents | `berry_red` | #b3263c M0.00/R0.60 em 0.05 | #8e3c44 M0.00/R0.72 em 0.03 #a25058 | -0.21 | -0.15 |
| Faded cloth, banners, stained glass and painted accents | `leaf_cloak` | #5d7f3d M0.00/R0.92 | #5b6d46 M0.00/R0.94 | -0.16 | -0.07 |
| Faded cloth, banners, stained glass and painted accents | `heal_green` | #58a865 M0.00/R0.85 | #678a6a M0.00/R0.86 | -0.22 | -0.12 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `gold` | #d8b45a M0.55/R0.40 | #a98c55 M0.40/R0.56 | -0.09 | -0.18 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `gold_dark` | #a9852f M0.50/R0.45 | #876f42 M0.38/R0.60 | -0.21 | -0.13 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `gold_bright` | #f0cb62 M0.60/R0.30 em 0.12 | #bb9d62 M0.42/R0.50 | -0.12 | -0.21 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `bronze` | #b5793a M0.55/R0.42 | #92754d M0.42/R0.58 | -0.21 | -0.14 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `amber` | #d9922f M0.30/R0.55 | #a88248 M0.22/R0.60 | -0.21 | -0.19 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `steel` | #9aa5ad M0.60/R0.40 | #8b8e88 M0.48/R0.48 | -0.07 | -0.12 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `steel_light` | #c6ced4 M0.65/R0.32 | #a8aaa3 M0.48/R0.47 | -0.02 | -0.16 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `steel_dark` | #69747c M0.55/R0.45 | #62645f M0.42/R0.56 | -0.10 | -0.09 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `steel_blued` | #5c7089 M0.65/R0.35 | #58636c M0.48/R0.52 | -0.14 | -0.11 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `steel_black` | #30363d M0.50/R0.45 | #34373a M0.38/R0.58 | -0.11 | -0.01 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `iron_dark` | #3a4046 M0.45/R0.50 | #3b3a38 M0.28/R0.68 | -0.12 | -0.04 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `iron_light` | #8c959c M0.55/R0.40 | #828480 M0.40/R0.56 | -0.07 | -0.09 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `gold_ore` | #e8b93f M0.45/R0.45 em 0.25 | #af9453 M0.38/R0.58 | -0.20 | -0.22 |
| Aged metals: brass/ochre trim, bronze, tarnished steel, wrought iron | `gold_ore_bright` | #ffe07a M0.50/R0.35 em 0.6 | #c1a767 M0.42/R0.52 em 0.06 #ecd094 | -0.06 | -0.24 |
| Candle-warm windows, embers and hearth flames (readable, not neon) | `window_glow` | #ffc656 M0.00/R0.60 em 1.5 | #e0ac60 M0.00/R0.62 em 0.92 #ffc77e | -0.09 | -0.12 |
| Candle-warm windows, embers and hearth flames (readable, not neon) | `window_glow_soft` | #e8a24a M0.00/R0.70 em 0.8 | #cf9c5e M0.00/R0.72 em 0.5 #edbc78 | -0.14 | -0.10 |
| Candle-warm windows, embers and hearth flames (readable, not neon) | `ember_red` | #e0502e M0.00/R0.60 em 1.4 | #bc583b M0.00/R0.62 em 0.78 #dc7446 | -0.11 | -0.14 |
| Candle-warm windows, embers and hearth flames (readable, not neon) | `ember_glow` | #ff6a2a M0.00/R0.55 em 1.7 | #d27645 M0.00/R0.58 em 0.88 #ea8550 | -0.16 | -0.18 |
| Candle-warm windows, embers and hearth flames (readable, not neon) | `flame_red` | #e2502a M0.00/R0.70 em 1.3 | #c2633f M0.00/R0.70 em 0.78 #dc7446 | -0.14 | -0.13 |
| Candle-warm windows, embers and hearth flames (readable, not neon) | `flame_orange` | #ff8a2a M0.00/R0.70 em 1.8 | #d98c50 M0.00/R0.70 em 1 #ee994f | -0.20 | -0.15 |
| Candle-warm windows, embers and hearth flames (readable, not neon) | `flame_yellow` | #ffd35a M0.00/R0.70 em 2.4 | #e3b873 M0.00/R0.70 em 1.25 #f7cc84 | -0.15 | -0.11 |
| Candle-warm windows, embers and hearth flames (readable, not neon) | `holy_glow` | #ffe9a0 M0.20/R0.35 em 1.5 | #dfc793 M0.08/R0.42 em 0.75 #f6d398 | -0.03 | -0.13 |
| Candle-warm windows, embers and hearth flames (readable, not neon) | `heal_glow` | #8ff0a0 M0.00/R0.60 em 1.6 | #bccb9f M0.00/R0.62 em 0.68 #d9dca2 | -0.19 | -0.15 |
| Candle-warm windows, embers and hearth flames (readable, not neon) | `sun_orange` | #f39a2c M0.00/R0.60 em 1.3 | #c98c52 M0.00/R0.62 em 0.7 #e8aa62 | -0.23 | -0.16 |
| Candle-warm windows, embers and hearth flames (readable, not neon) | `rune_glow` | #6fe2ff M0.00/R0.50 em 1.4 | #dabf87 M0.00/R0.55 em 0.75 #eed092 | -0.18 | -0.15 |
| Foliage, moss and diorama animals/pond fish | `leaf_green` | #4d7a45 M0.00/R0.95 | #4c6544 M0.00/R0.95 | -0.11 | -0.08 |
| Foliage, moss and diorama animals/pond fish | `leaf_dark` | #355a36 M0.00/R0.95 | #384c37 M0.00/R0.95 | -0.13 | -0.05 |
| Foliage, moss and diorama animals/pond fish | `forest_green` | #4f7a3e M0.00/R0.90 | #4b6340 M0.00/R0.92 | -0.14 | -0.09 |
| Foliage, moss and diorama animals/pond fish | `forest_dark` | #33592c M0.00/R0.90 | #364a33 M0.00/R0.94 | -0.19 | -0.06 |
| Foliage, moss and diorama animals/pond fish | `forest_light` | #6f9a4a M0.00/R0.90 | #647c4e M0.00/R0.92 | -0.15 | -0.12 |
| Foliage, moss and diorama animals/pond fish | `moss` | #5f7c45 M0.00/R0.95 | #586a47 M0.00/R0.96 | -0.11 | -0.07 |
| Foliage, moss and diorama animals/pond fish | `fish_blue` | #5d8fa8 M0.35/R0.35 | #557786 M0.30/R0.42 | -0.08 | -0.13 |
| Foliage, moss and diorama animals/pond fish | `deer_coat` | #a9764a M0.00/R0.90 | #8c6e56 M0.00/R0.92 | -0.18 | -0.11 |
| Foliage, moss and diorama animals/pond fish | `boar_dark` | #4c3d32 M0.00/R0.95 | #443a32 M0.00/R0.96 | -0.08 | -0.03 |
| Foliage, moss and diorama animals/pond fish | `horse_bay` | #8a5732 M0.00/R0.90 | #75563d M0.00/R0.92 | -0.16 | -0.08 |
| Foliage, moss and diorama animals/pond fish | `horse_dark` | #4f3828 M0.00/R0.90 | #46372c M0.00/R0.92 | -0.12 | -0.04 |
| Foliage, moss and diorama animals/pond fish | `fur` | #8b745b M0.00/R0.95 | #7d6a58 M0.00/R0.95 | -0.05 | -0.05 |
| Foliage, moss and diorama animals/pond fish | `fur_dark` | #5e5043 M0.00/R0.95 | #54483d M0.00/R0.95 | -0.01 | -0.04 |
| Foliage, moss and diorama animals/pond fish | `hair_dark` | #2f2a2e M0.00/R0.90 | #352f2c M0.00/R0.90 | +0.06 | +0.02 |

`M` = metallic, `R` = roughness, `em` = emission energy (`#hex` = explicit emission color). Team accents `team_blue*` are intentionally absent (unchanged). `ember_red`/`ember_glow`/`rune_glow`/`heal_glow`/`holy_glow`/`sun_orange`/`window*`/`flame*` are the only emissive entries.

## 3. Integration path

- **Single hook:** `PlaceholderModelFactory.build_structure_model()` → `_finish_structure_model(key, model)` → `BuildingMaterialPalette.apply_to_model(model)` for `building.*` keys only. Covers every caller that goes through the facade: local match (`building_entity.gd`), network views (`network_entity_view.gd`), build/fog ghosts (`skirmish_build_placer.gd`, `network_build_ghost.gd`, `fog_building_ghost.gd`), HUD dynamic thumbnails (`building_thumbnail_cache.gd`, `icon_thumbnail_cache.gd`), content gallery, `BuildingReview`, and `PropBuilder`-decorated models (`town_center`, `house`, `farm`, `mill`). Resource nodes (`resource.*`) and all character/unit/hero models never enter the remap.
- **Material swap:** `apply_to_model` walks `MeshInstance3D` nodes once at build time, reads `material_override.resource_name` (`placeholder_<id>`), skips team ids and unknown names, and assigns the cached `building_<id>` `StandardMaterial3D`. Guarded by root meta `building_materials_applied` (idempotent); skips `model_exclude` subtrees; non-`StandardMaterial3D` overrides (ghost materials, shaders) pass through.
- **Caching / merging:** one shared material per remapped id (`building_<id>` resource name, 86 cached after building all 41 keys). No per-frame work; no new nodes/meshes; material names are deterministic, so `StaticModelBatcher` produces identical buckets (`StaticBatch_building_*`) and cache hits across building instances, and team-tint canonical keys remain `placeholder_team_blue*`.
- **Team colors:** `TeamColorApplier` detects `placeholder_team_blue*` on remapped models unchanged (verified: Town Center 18/18 team meshes recolored for red team with exact dark/light variants, banner + base disc + gate marker present; blue vs red screenshots inspected).
- **Other consumers checked:** `PropBuilder` bakes prop material ids before the hook, then its prop `MeshInstance3D` overrides are remapped with the rest of the building; `BuildingAmbientKit`/`BuildingAmbientAnimator` depend on node names/positions, which are untouched; `BuildingGrounding`/`BuildingThumbnailCache` bounds use meshes only.

## 4. Validation

Environment for X11 captures: `DISPLAY=:99 XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority`, Godot `4.8.stable`, llvmpipe OpenGL 4.6, 1280x720. Probe `/tmp/opencode/building_materials/capture_buildings.gd` instantiates the exact `Environment_valley` / `Sun` values from `scenes/match/skirmish_match.tscn` (golden-hour sky, ACES, glow, fog, saturation 1.15, sun `-27/-50`, color `(1,0.82,0.62)`, energy 1.36) on a muted ground plane and frames models via `PlaceholderModelFactory.build_structure_model` (same path as `BuildingReview`/gallery).

| Check | Command | Result |
|---|---|---|
| Class cache refresh | `timeout 120 Godot --headless --path . --editor --quit` | completed (exit 0) |
| Parse check (new file) | `Godot --headless --path . --check-only --script res://scripts/presentation/content/building_material_palette.gd` | pass, no errors |
| Parse check (hook) | `Godot --headless --path . --check-only --script res://scripts/presentation/content/placeholder_model_factory.gd` | pass, no errors |
| Remap verification probe | `Godot --headless --path . --script /tmp/opencode/building_materials/probe_verify.gd` | **failures=0** — 41 building keys all remapped (min 33 / total 4765 overrides), 86 cached materials, 333 team meshes untouched; red team recolor 18/18 with 0 mismatched tints + banner; 13 non-building keys (units/heroes/resources) have 0 remapped materials and no meta; shared `placeholder_wood`/`placeholder_team_blue` unmutated; props remapped (`farm` 7, `mill` 10, `town_center` 9, `house` 4 building mats, 0 placeholder left); `StaticModelBatcher.merge_model` on remapped Market: 100→24 meshes, 21 building + 3 team materials, second model cache hit=1/build=1 |
| Content validation | `timeout 120 Godot --headless --path . --script res://tools/run_content_validation.gd` | **FAILED (pre-existing, unrelated WIP):** 1 error `[unknown_model_key] res://data/buildings/ditch.tres: model_key 'building.ditch' is unknown to PlaceholderModelFactory` (free-wall/bridge WIP data, outside this task's ownership); 0 warnings |
| Code hygiene | `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 Godot --headless --path . --script res://tests/run_suites.gd` | **3/4 pass**; only failure is `test_script_size_budget` for `res://scripts/application/services/world/skirmish_world_navigation.gd: 1119 lines (budget 1000)` (concurrent WORLD WIP, untouched). My files pass typing, marker and size checks (new file 252 lines) |
| Whitespace | `git diff --check` | pass (exit 0) |
| Full suite / export | — | not run (out of scope per task) |

### Screenshot evidence (inspected with read tool)

Before/after pairs under identical golden-hour lighting (`/tmp/opencode/building_materials/`):

- `before/before_<key>.png`, `after/after_<key>.png`, and side-by-side crops `cmp2_<key>.png` for: `town_center`, `house`, `farm`, `mill`, `barracks`, `market`, `dock`, `monastery`, `great_wall`, `great_gate`, `forgehold`, `dawnspire_sanctum`, `caravanserai`, `bazaar`, `tavern`, `wardengrove_lodge`, plus earlier crops for `university`, `grand_bastion`.
- Props-equipped models (PropBuilder): `town_center`, `house`, `farm`, `mill` (same before/after files).
- Group harmony: `after/after_lineup.png` (town center, house, farm, mill, barracks, market), `after/after_nations_lineup.png` (monastery, forgehold, dawnspire, caravanserai, wardengrove).
- Team color compatibility: `after/teamblue_<key>.png` / `after/teamred_<key>.png` and `cmp_team_town_center.png`, `cmp_team_market.png`, `cmp_team_dawnspire_sanctum.png`, `cmp_team_great_gate.png` (blue/red tinted shutters, doors, banners, roundels, base disc, gate marker).
- Central-crop pixel audit (16 buildings, PIL): fraction of vivid pixels (HSV S > 0.60 and V > 0.35) fell from **9.1% → 7.0%** on average; largest drops: monastery 7.9→2.5%, forgehold 7.5→2.0%, wardengrove 11.7→4.6%, bazaar 10.6→7.8%, dock 11.4→8.2%, barracks 17.9→13.0%.

**Honest visual assessment:** The remap visibly removes the navy/violet roofs, neon flames, lemon-gold trims and glaring whites; buildings now sit in a coherent weathered wood/stone/plaster/thatch/slate/aged-brass palette while each nation/building keeps a distinct silhouette and color story (red barn/farm, ivory+brass Dawnspire, charcoal+ember Forgehold, verdigris+sandstone Caravanserai, mossy Wardengrove). Team-blue accents intentionally remain saturated and pop clearly in both blue and red checks; since they are team identity they were not muted. Under the very warm `saturation 1.15` golden-hour grade, sunlit terracotta/wood/brass still read fairly bright (e.g. house/farm roofs, barracks timber gable, Dawnspire sunlit alabaster) — reduced and natural, not neon, but not drab. Very small trims (0.05 m) remain legible because aged brass is still lighter than slate/timber.

## 5. Known limitations / risks

- `BuildingAmbientKit.decorate` (called after model build in `building_entity.gd`) and `BuildingDamageVisual` still create their runtime decor meshes with the shared `PlaceholderPalette` materials (`smoke`, `flame_*`, `crimson` pennants, `gold_bright` finials, debris). They are intentionally left untouched (outside ownership), so those small runtime props keep the slightly brighter original palette; flames/lamps stay readily readable.
- Direct `WoodenBridgeModel.build()` callers (`building_entity.gd` for `definition.is_bridge`, `building_thumbnail_cache.gd`, `icon_thumbnail_cache.gd`, `network_entity_view.gd`) bypass `PlaceholderModelFactory`; they keep the original wood/rope palette, while the facade/gallery/review path remaps the bridge. Difference is minor (wood/rope tones only); a follow-up could route those callers through the facade or apply the helper inside `wooden_bridge_model.gd`.
- `ember_red`, `ember_glow`, `rune_glow`, `heal_glow`, `holy_glow`, `sun_orange`, window/flame ids are remapped only when used inside building models; unit/character/resource/world uses of the same palette ids remain on the shared palette (out of scope, preserved by design).
- No unit tests were added under `tests/` (outside ownership); verification relied on the temporary headless probe and X11 screenshots. `tools/run_content_validation.gd` currently fails on another agent's `building.ditch` WIP and `test_code_hygiene.gd` size budget fails on another agent's `skirmish_world_navigation.gd`; both should be green once that WIP lands.
