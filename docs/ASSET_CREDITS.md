# Asset Credits and License Register — Wars of Zurna

This file records third-party assets and their licenses. Intake rules come from `AGENTS.md` §13.

## Current status

**External CC0 audio assets were imported on 2026-12-28** to replace the harsh
procedural SFX beeps and synthetic music with curated free recordings. All
imported audio is **CC0 1.0 Universal** (Kenney packs and OpenGameArt CC0
uploads; no attribution legally required, credits recorded below and local
license files kept under `assets/audio/licenses/`). Third-party models,
textures, materials, animations, fonts and addons remain absent: all geometry
and materials are still procedural/primitive placeholders authored in-project.
The committed `assets/` tree holds self-authored SVG cursor/launcher icons plus
the imported WAV/OGG audio under `assets/audio/{sfx,music,ambience}/`.
Procedural model count remains **126** (`test_content_models.gd` asserts 126
keys/display names/signatures; `content_gallery.gd` shows 126 exhibits in 5
sections across 10 rows). `AudioCueService`, `MusicDirector` and
`AmbienceDirector` load the sampled assets at runtime, enforce loop flags
(music/ambience loops enabled, stings/cues non-looping), and keep the
deterministic in-memory synthesis code as fallback when a sampled asset is
missing or `AudioCueCatalog.set_sampled_assets_enabled(false)` is used.

### Imported third-party audio (CC0 1.0)

| Asset/package | Creator | Source URL | Download date | License | Files imported | Project modifications |
|---|---|---|---|---|---|---|
| RPG Audio | Kenney (Kenney Vleugels) | https://kenney.nl/assets/rpg-audio | 2026-12-28 | CC0 1.0 (`assets/audio/licenses/kenney_rpg_audio_LICENSE.txt`) | SFX excerpts from `handleCoins`, `handleCoins2`, `bookFlip1`, `bookOpen`, `beltHandle1`, `doorClose_2` | Trimmed/faded, 22050 Hz mono 16-bit PCM WAV, peak normalized 0.74 |
| Interface Sounds | Kenney | https://kenney.nl/assets/interface-sounds | 2026-12-28 | CC0 1.0 (`assets/audio/licenses/kenney_interface_sounds_LICENSE.txt`) | SFX excerpts from `click_001/002`, `confirmation_001/002/004`, `select_002/004`, `pluck_001`, `glass_001/002`, `switch_003`, `back_002`, `bong_001`, `open_001/003/004`, `maximize_001/002`, `minimize_002`, `tick_001/002`, `error_004` | Trimmed/faded, 22050 Hz mono 16-bit PCM WAV, peak normalized 0.74 |
| Impact Sounds | Kenney | https://kenney.nl/assets/impact-sounds | 2026-12-28 | CC0 1.0 (`assets/audio/licenses/kenney_impact_sounds_LICENSE.txt`) | SFX excerpts from `impactMetal_light_000`, `impactSoft_heavy_000`, `impactPlank_medium_000`, `impactMining_000`, `impactBell_heavy_000`, `impactWood_heavy_001/002` | Trimmed/faded, 22050 Hz mono 16-bit PCM WAV, peak normalized 0.74 |
| Music Jingles (Pizzicato) | Kenney | https://kenney.nl/assets/music-jingles | 2026-12-28 | CC0 1.0 (`assets/audio/licenses/kenney_music_jingles_LICENSE.txt`) | `jingles_PIZZI01`, `jingles_PIZZI03`, `jingles_PIZZI07` excerpts used for research/age-up/hero-level/research stings | Trimmed/faded, WAV/OGG Vorbis re-encode |
| Medieval: Market Day (loop) | Bobjt | https://opengameart.org/content/medieval-market-day | 2026-12-28 | CC0 1.0 (`assets/audio/licenses/OGA_CC0_SOURCES.md`) | `assets/audio/music/menu_theme.ogg` | 64 s loop with 1.2 s seam crossfade, OGG Vorbis q4 |
| Medieval: Exploration | -Ryu- | https://opengameart.org/content/medieval-exploration | 2026-12-28 | CC0 1.0 | `assets/audio/music/match_calm.ogg` | 40 s loop with 1.5 s seam crossfade, OGG Vorbis q4 |
| Medieval: Battle | SuperGamersGames | https://opengameart.org/content/medieval-battle | 2026-12-28 | CC0 1.0 | `assets/audio/music/match_combat.ogg` | 40 s loop with 1.5 s seam crossfade, OGG Vorbis q4 |
| Medieval: Victory | RandomMind | https://opengameart.org/content/medieval-victory-theme | 2026-12-28 | CC0 1.0 | `assets/audio/music/victory_sting.ogg` | 4.2 s excerpt, 0.45 s fade-out, OGG Vorbis q4 |
| Medieval: Defeat Theme | RandomMind | https://opengameart.org/content/medieval-defeat-theme | 2026-12-28 | CC0 1.0 | `assets/audio/music/defeat_sting.ogg` | 4.6 s excerpt, 0.5 s fade-out, OGG Vorbis q4 |
| Medieval: Rejoicing (loop) | Bobjt | https://opengameart.org/content/medieval-rejoicing | 2026-12-28 | CC0 1.0 | `assets/audio/music/age_up_sting.ogg` | 3.4 s excerpt, 0.4 s fade-out, OGG Vorbis q4 |
| Park Ambiences (birds / river) | Thimras | https://opengameart.org/content/park-ambiences | 2026-12-28 | CC0 1.0 | `assets/audio/ambience/wind_birds.ogg`, `water.ogg` | 16 s / 12 s loops with seam crossfade, OGG Vorbis q3 |
| Fireplace Sound Loop | PagDev | https://opengameart.org/content/fireplace-sound-loop | 2026-12-28 | CC0 1.0 | `assets/audio/ambience/fire.ogg` | 10 s loop with 0.8 s seam crossfade, OGG Vorbis q3 |
| Fire (short crackle excerpt) | AntumDeluge | https://opengameart.org/content/fire-crackling | 2026-12-28 | CC0 1.0 | `assets/audio/sfx/campfire_crackle.wav` | 0.14 s excerpt, 22050 Hz mono 16-bit PCM, normalized |

Note: `https://pixabay.com/sound-effects/search/medieval/` was suggested by the
user as a reference source, but automated access returned HTTP 403 (Cloudflare
challenge) and its Content License was not verifiable from this environment; no
Pixabay assets were imported. The CC0 Kenney/OpenGameArt assets above provide
verified legal provenance instead.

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
| Audio cues / music / ambience | `assets/audio/`, `scripts/presentation/audio/` | Imported CC0 sampled WAV/OGG assets (see table above); deterministic in-memory synthesis kept as fallback | External CC0 1.0 (attribution not required; licenses kept in `assets/audio/licenses/`) + project-authored fallback |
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
