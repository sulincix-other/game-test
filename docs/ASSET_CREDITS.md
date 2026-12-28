# Asset Credits and License Register — Wars of Zurna

This file records third-party assets and their licenses. Intake rules come from `AGENTS.md` §13.

## Current status

**No external or third-party assets have been imported into this project** (verified for the **Wars of Zurna 1.0.0 release** productization at committed baseline HEAD `b9aa354`, 2026-12-31; unchanged since baseline `f7dad3a`/`5aa0160`). There are no third-party models, textures, materials, animations, audio, fonts, or addons. All geometry and materials are procedural or primitive placeholders authored in-project as GDScript and Godot primitive meshes/materials; the committed `assets/` tree holds only self-authored SVG cursor icons (`assets/ui/cursors/`, 9 icons at `b9aa354`; active uncommitted UI worktree work may add further self-authored cursor SVGs such as embark/land, still project-authored with no external license). No attribution is required for anything currently in the repository. Procedural model count remains **126** (`test_content_models.gd` asserts 126 keys/display names/signatures; `content_gallery.gd` shows 126 exhibits in 5 sections across 10 rows). Legacy 1v1 duel removal in 1.0.0 deletes code/scenes/UI/tests, not third-party assets; no new asset intake is part of the 1.0.0 release commit.

### In-project placeholder assets (not third-party)

| Element | Where | How it is made | Status |
|---|---|---|---|
| Test Valley terrain mesh, colliders, vertex colors, water, biomes | `scripts/entities/test_valley_map.gd`, `scripts/domain/maps/terrain_shape.gd`, `map_generator.gd`, `scripts/presentation/environment/` | Runtime-generated flat-shaded meshes from the pure `TerrainShape` height field + procedural water/biome/sky builders | Project-authored placeholder; no external license |
| Rocks, pines, forests | `scripts/entities/test_valley_map.gd`, `forest_model_factory.gd`, `environment/` | Godot primitive meshes + `StandardMaterial3D` + colliders | Project-authored placeholder |
| Duel hero visuals, selection torus | `scenes/entities/heroes/{knight,vanguard,crimson_knight}.tscn` | Godot primitive meshes/materials (team colors); capsule collision; `NavigationAgent3D` | Project-authored placeholder |
| Skirmish character/unit models + weapon/tool rigs | `scripts/presentation/content/{character_model_factory,roster_character_factory,nation_character_factory,shared_character_factory,hand_attachment_rig,equipment_profiles}.gd`, `scripts/presentation/animation/worker_tool_rig.gd` | Procedural primitive-part characters/equipment driven by data keys | Project-authored placeholder |
| Skirmish building/structure/naval/field models | `scripts/presentation/content/{structure_model_factory,building_core_*,building_frontier_models_*,building_wave2_models_*,frontier_structure_factory,nation_*_visuals,naval_*factory,field_structure_factory,building_visual_kit}.gd` | Procedural primitive structures driven by building IDs/visual kits | Project-authored placeholder |
| Content gallery (24-key catalogue) and review showrooms (building/sheep/chat) | `scripts/presentation/content/{placeholder_model_factory,placeholder_palette,content_gallery,building_review}.gd`, `scenes/bootstrap/{content_gallery,building_review,sheep_review,chat_review}.tscn` | Godot primitive `MeshInstance3D` parts + cached `StandardMaterial3D` palette; `Label3D`/camera/lights; 126 procedural models total across galleries/review scenes | Project-authored placeholder |
| Context-sensitive cursor icons | `assets/ui/cursors/{axe,pickaxe,sword,hammer,flag,not_allowed,basket,sack,hand}.svg` (+ `.import` sidecars) | Hand-authored in-project SVG paths shipped with the repository | Project-authored SVG; no external license |
| Application/launcher icon (`config/icon`, Web icon export, Android launcher icon) | `assets/ui/icon.svg` (+ `.import` sidecar) | Hand-authored in-project SVG (gold shield + "Z" emblem on dark teal) added in the 2026-12-28 Web/Android working-tree wave | Project-authored SVG; no external license |
| Animation & VFX | `scripts/presentation/animation/`, `scripts/presentation/effects/`, `scripts/presentation/fog/` | Procedural transform/pose animation, primitive VFX, burning/rubble/damage visuals, fog overlay shaders | Project-authored placeholder |
| Synthesized audio cues | `scripts/presentation/audio/audio_cue_service.gd` | Deterministic `AudioStreamWAV` synthesis from fixed parameters at runtime | Project-authored; no audio files |
| HUDs, menus, overlays | `scenes/ui/*.tscn`, `scenes/menus/*.tscn`, `scenes/multiplayer/server_browser.tscn`, `scripts/presentation/{hud,skirmish,menus,ui}/` | Godot `Control` nodes, `StyleBoxFlat`, default theme/font, custom `_draw()` | Project-authored placeholder |

All of these are expected to be replaced by consistent low-poly art later without changing gameplay APIs (`AGENTS.md` §13.6).

## Art direction target

Low-poly medieval fantasy: readable silhouettes, clear team identity, saturated but controlled palette, broad terrain color blocks, distinct rooflines, readable units at normal RTS zoom, minimal tiny surface detail, strong selection rings and health bars, consistent scale and lighting. Do not mix unrelated art styles without a deliberate art pass.

## Future asset intake rules

Discovery sources (Kenney, Quaternius, OpenGameArt, itch.io free packs, Poly Haven, ambientCG, Freesound, etc.) are **not** blanket permission. Verify the license of each exact asset before importing.

Before importing an external asset:

1. Identify the exact creator and asset/package name.
2. Find the license attached to that exact asset.
3. Confirm whether commercial use is allowed.
4. Confirm whether modification is allowed.
5. Confirm whether redistribution inside a game is allowed.
6. Confirm attribution requirements and the required attribution text.
7. Confirm whether source/editable files have separate terms.
8. Save a copy of the license text or a stable license reference (keep license files beside the package, e.g. `assets/characters/kenney_pack/LICENSE.txt`).
9. Record the original source URL and download date.
10. Record modifications made by this project.

Do **not** import:

- "Free for personal use" assets into a commercial-intended project without permission.
- Non-commercial (NC) assets if commercial release is possible.
- Assets with unclear or missing licenses, or assets ripped from commercial games.
- Trademarked characters/logos without permission.
- AI-generated or marketplace assets with unclear ownership/terms.
- Paid assets from unauthorized mirrors.

When uncertain, do not use the asset until the license is clarified or a replacement is found (use a consistent primitive placeholder instead).

### Import and hygiene rules

- Keep original downloaded archives outside the runtime asset folder (e.g. a clearly marked `source_archives/` directory excluded from export); import only files actually used.
- Prefer GLB/glTF for 3D assets; verify scale, orientation, origin, skeleton, animation names, materials, and collision.
- Use simplified collision meshes; never use detailed render meshes as dynamic collision by default.
- Wrap imported models in reusable scenes; override materials in the wrapper instead of editing vendor files in-place.
- Do not remove original attribution or license files.
- Every imported asset must get an entry in this file in the same change that imports it.

## Register entry template

Copy this block for each external asset or package:

```text
Asset/package:
Creator:
Source URL:
Download date:
License:
License URL or local license file:
Commercial use allowed:
Modification allowed:
Attribution required:
Required attribution text:
Files imported:
Project modifications:
Notes:
```
