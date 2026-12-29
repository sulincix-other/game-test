# Procedural UI Theme Report — Wood/Leather HUD with Double-Layer Gold/Bronze Rims

Date: 2026-12-29
Agent: Procedural_UI_Theme_Agent (subagent; no commit/push)
Scope: procedurally built (code-only, no new image/font assets) warm wood/leather HUD and panel theme with dark-bronze outer frames, brass/gold inner hairlines, resource badges, hover/pressed transitions and dark 2 px glyph outlines.

## Files changed / added

Modified (owned only):
- `scripts/presentation/ui/wars_of_zurna_theme.gd` — warm palette, bronze-framed panels, double-rim buttons/tabs/toggles/inputs/tooltips, 2 px dark glyph outline for all text controls and type variations, label drop shadows reduced to avoid double outlines.
- `scripts/presentation/skirmish/skirmish_command_menu_styles.gd` — command-menu panel/tiles/tabs/rows/keycaps/icon buttons/sections/pager rebuilt from shared HUD tokens (all existing style keys preserved).
- `scripts/presentation/skirmish/skirmish_command_menu_tiles.gd` — inner gold hairline overlay + motion hooks on grid tiles/list rows, warm keycaps/mini-bars/dim modulation, state-aware inner accent (green for active/researched, gold for normal/selected/hover, dim bronze for disabled).
- `scripts/presentation/skirmish/skirmish_command_menu.gd` — inner gold frame on menu panel, warm text palette/bars, header/pager/focus-button overlays + motion, section header decoration hook.
- `scripts/presentation/skirmish/skirmish_minimap.gd` — panel style delegated to `HudThemeTokens.minimap_panel_box()`, dark-bronze map frame + brass inner line + chrome frame call (file 983 lines, under 1000 budget).
- `scripts/presentation/skirmish/minimap_chrome_layer.gd` — inner rounded brass hairline, warm compass, brighter corner ticks.
- `scripts/presentation/skirmish/skirmish_hud_decor.gd` — warm inner gold hairline/corner ticks over tracked panels, per-card corner radius derived from panel stylebox, min card height 30 so 32–34 px bars/strips are framed.
- `scripts/presentation/skirmish/hud_resource_view.gd` — wraps Wood/Stone/Gold/Food/Population icons in procedural resource badges during column setup (idempotent; icon references/textures unchanged).
- `scripts/presentation/skirmish/hud3_setup.gd` — calls `HudThemeRuntime.apply_skirmish_hud(_host)` after widget setup and updates warm error-toast colors. Concurrent uncommitted HudIcon prewarm/thumbnail changes in `preload_building_thumbnails()` were preserved verbatim.

Added helpers (`scripts/presentation/skirmish/`, all typed, < 300 lines each):
- `hud_theme_tokens.gd` — shared warm palette + StyleBox factories (`framed_panel_box`, `rim_box`, `menu_panel_box`, `minimap_panel_box`, `tile_box`, `tile_inner_accent`, `chip_box`, bar/badge boxes).
- `hud_theme_frame_overlay.gd` — non-interactive child Control drawing the inner rounded brass/gold hairline (optional corner ticks/sheen) over the 2 px dark-bronze outer border.
- `hud_theme_motion.gd` — idempotent hover/pressed scale tween (1.02x hover / 0.98x pressed) around center pivot; skips when `GameSettings.is_reduced_motion()`.
- `hud_theme_badges.gd` — `HudThemeResourceBadge` rounded-square badge (26x26; dark-bronze outer plate + drop shadow, leather well, brass rim) wrapping the existing icon TextureRect in place.
- `hud_theme_runtime.gd` — runtime re-skin for widgets with scene/helper-authored slate styles: idle-worker button, queue strips (+ late-added chip buttons), result panel/stats box/backdrop, toast/hint panels, territory toggle, top-bar motion, lazy onboarding hint pill, and `HudDecor` overlay host.

Report:
- `docs/performance/procedural_ui_theme_report.md` (this file).

Not touched: `scenes/`, loading screen, HUD icon caches/assets, world/simulation/maps/animation/environment/effects/content models, tests/tools, existing docs/configs, unrelated WIP.

## Palette and style formatting

Central palette (`WarsOfZurnaTheme` + `HudThemeTokens`; old constant names kept for callers):

| Token | RGBA | Use |
|---|---|---|
| `WOOD_DEEP` / `WOOD_PANEL_DEEP` | `(0.094, 0.064, 0.043, 0.97)` | deep inset panels, queue strips, minimap body |
| `WOOD` / `WOOD_PANEL` | `(0.129, 0.089, 0.059, 0.97)` | command menu panel, HUD cards/result frame |
| `PANEL` | `(0.145, 0.100, 0.067, 0.96)` | HUD panels / base `PanelContainer` |
| `LEATHER` | `(0.204, 0.145, 0.098, 0.98)` | secondary buttons, idle button, tabs |
| `LEATHER_RAISED` | `(0.251, 0.184, 0.125, 1.0)` | hover surfaces |
| `LEATHER_TILE` / `_HOVER` / `_PRESSED` | `(0.184,0.128,0.086)` / `(0.251,0.180,0.118)` / `(0.310,0.226,0.130)` | grid tile states |
| `LEATHER_TILE_DISABLED` | `(0.118, 0.092, 0.073, 0.95)` | locked/disabled tiles (readable dim) |
| `LEATHER_TILE_ACTIVE` / `_RESEARCHED` | `(0.178,0.208,0.126)` / `(0.143,0.176,0.106)` | active/researched tiles (green border+inner accent kept as colorblind shape/colour cue with lock/badge glyphs) |
| `LEATHER_TILE_SELECTED` | `(0.271, 0.204, 0.114, 1.0)` | selected tile / active production chip |
| `BRONZE_OUTER` / `BRONZE_OUTER_DEEP` | `(0.235, 0.153, 0.075, 1.0)` / `(0.157, 0.098, 0.047, 1.0)` | 2 px outer frame / badge plate, minimap map border |
| `BRASS` / `GOLD_RIM` / `GOLD` / `GOLD_SOFT` / `BRASS_BRIGHT` | `(0.824,0.667,0.376)` / `(0.824,0.667,0.376,0.92)` / `(0.882,0.733,0.424)` / `(0.914,0.784,0.502)` / `(0.969,0.863,0.608)` | inner rims, titles, hover accents |
| `PARCHMENT` / `CREAM` | `(0.961,0.937,0.882)` / `(0.914,0.886,0.816)` | primary text |
| `MUTED` / `DIM` / `TEXT_DISABLED` | `(0.780,0.722,0.616)` / `(0.627,0.576,0.494)` / `(0.627,0.569,0.478,0.94)` | secondary/disabled text (warm neutrals) |
| `OUTLINE` | `(0.043, 0.027, 0.016, 1.0)` | 2 px dark espresso glyph outline |
| `SHADOW` | `(0.020, 0.012, 0.008, 0.52)` | warm drop shadows |

Style recipes:
- **Framed panels** (HUD cards/HudPanel, command menu panel, minimap, result panel, queue strips, onboarding pill): `StyleBoxFlat` with `bg_color` wood/leather, `border_color = BRONZE_OUTER`, `border_width = 2`, rounded corners (5–15 px), warm drop shadow (`shadow_size` 4–14, offset y 2–4), and **zero content margins** on docked HUD bands/menu panel. The inner gold/brass hairline is drawn on top by `HudThemeFrameOverlay` (buttons/tiles/panels) or `SkirmishHudDecor` / `MinimapChromeLayer` (HUD cards/minimap), producing an outer dark-bronze + inner brass/gold double-layer frame.
- **Single-stylebox controls** (buttons, tabs, toggles, option/check controls, inputs, pager chips, keycaps, tooltips, progress tracks): `double_rim_box`/`rim_box` uses a 1 px brass/gold inner border plus an opaque dark-bronze outer ring via `StyleBoxFlat.shadow_size = 1–2`, `shadow_offset = (0,0)`. No extra nodes, no content-margin changes beyond authored pager/button margins.
- **Tiles/list rows**: 2 px dark-bronze (or gold/green state) border + drawn inner gold/green hairline; hover adds warm gold glow (`shadow_color = (0.961,0.800,0.455,0.34)`, `shadow_size = 5`); pressed uses warmer amber fill + bright gold border so parchment labels stay readable; disabled uses dim leather + muted bronze border. Keycaps, mini progress bars and cost strips use warm leather/bronze boxes; layout math/signatures in `apply_tile_visual` and `fill_cost_strip` are untouched.
- **Resource badges**: 26x26 `HudThemeResourceBadge` wraps the existing 20x20 icon TextureRect inside each resource HBox row (index preserved, row separations/min-widths unchanged; badge node names `ColumnWoodBadge`, `ColumnStoneBadge`, `ColumnGoldBadge`, `ColumnFoodBadge`, `ColumnPopulationBadge`). Draws a dark-bronze outer plate with 2 px drop shadow (`radius 8`), a leather inner well (`radius 6`) and a 1 px brass rim; live icon textures/vector glyphs remain driven by `SkirmishHudIcons.get_icon()`.
- **Text readability**: `apply_text_outline` sets `font_outline_color = OUTLINE` and `outline_size = 2` for `Label`, `Button`, `CheckButton`, `CheckBox`, `OptionButton`, `MenuButton`, `LinkButton`, `TabBar`, `TabContainer`, `TextEdit`, `RichTextLabel`, `PopupMenu`, `TooltipLabel`, `ProgressBar`, `ItemList`, `Tree`, `SpinBox`, plus all label and button type variations (`HeroTitleLabel`, `ScreenTitleLabel`, `ResultTitleLabel`, `HudTitleLabel`, `CardTitleLabel`, `HeadingLabel`, `StrongLabel`, `SubtitleLabel`, `KickerLabel`, `MutedLabel`, `PrimaryButton`, `GhostButton`, `ToggleButton`, `TabButton`, `DangerButton`). Title label shadow outlines were reduced from 3–6 px to 1 px offset shadows so outline + shadow do not read as double outlines. Font sizes, `bind_text_size_refresh`, and `apply_scaled_font` scaling are unchanged.
- **Interactions**: `HudThemeMotion.attach()` adds 0.09 s hover scale to 1.02 and 0.05 s press scale to 0.98 with `pivot_offset = size/2` (visual transform only, no container relayout, no layout jitter). Applied once per button via metadata (tiles/list rows/icon buttons/header/pager/idle button/chat/menu/queue buttons/onboarding dismiss). `HudThemeMotion.reset()` restores scale when a reused tile becomes disabled/dim. With reduced motion enabled every transition resolves to `Vector2.ONE`. Hover/pressed colors/borders switch through StyleBox states; focus rings (`focus_styles()`) and existing focus modes are preserved.

## Verification

Environment: Godot `/home/a/test/Godot_v4.8-stable_linux.x86_64`, headless for probes; X11 probe on `DISPLAY=:99` with `XAUTHORITY=/tmp/xvfb-run.uXKWpY/Xauthority` (llvmpipe, Xvfb 1280x1024 screen, window `--resolution 1280x720`; project logical canvas 1600x900 scaled 0.8 to 1280x720).

1. **Owned-script static check** — `--headless --check-only --script res://<file>` for all 14 owned/new scripts: exit 0, 0 errors (`SCRIPT ERROR`/`Parse Error`/`ERROR:` none). Editor class-cache refresh (`--headless --editor --quit`): 0 script errors.
2. **Theme contract probe** (`/tmp/opencode/procedural_ui/theme_contract_probe.gd`):
   - 26 theme types/roles checked for `outline_size == 2` and `font_outline_color == OUTLINE`: all pass.
   - `HudPanel`: bg `(0.145,0.1,0.067,0.96)`, border `(0.235,0.153,0.075,1.0)`, width 2, shadow 10, content margin left 0.0.
   - `GhostButton` / `PrimaryButton` / `TabButton` / `ToggleButton`: inner border width 1 + outer ring shadow 2 (double rim).
   - Command menu panel: border width 2, shadow 8, margins `0/0/0/0`.
   - Motion on real tile button: pressed scale `(0.98, 0.98)`, hover scale `(1.02, 1.02)`, reduced-motion scale `(1.0, 1.0)`, hooks single/meta idempotent; `HudInnerFrame` present on tile, menu panel and idle button.
   - Result: `THEME_CONTRACT failures=0` (exit 0).
3. **Headless HUD layout probe at 1600x900 and 1280x720** (`/tmp/opencode/procedural_ui/hud_layout_probe.gd`, logical viewport forced per size; logs `/tmp/opencode/procedural_ui/layout_probe_final.log`):
   - 1600x900: command menu rect `P(230, 664) S(1350, 216)` (min `1350x216`, exact required band/position); minimap `(20, 664) 200x216`; resource column `(20, 440) 168x176`; idle workers `(20, 622) 168x32`; match strip `(628, 16) 344x32`; top-right bar `(1163, 16) 417x46`.
   - 1280x720: command menu `(230, 484) 1030x216` (fits inside 1280 width); minimap `(20, 484) 200x216`; resource column `(20, 260) 168x176`; idle `(20, 442) 168x32`; match strip `(468, 16) 344x32`; top-right `(843, 16) 417x46`.
   - Badges: all 5 present (26x26) at both sizes; `HudDecor` present; 0 overlaps between menu/minimap/column/idle/match strip/top-right; 0 viewport overflows; 16 build tiles present, sampled tiles fully inside menu with clip; resource name label outline color `(0.043,0.027,0.016,1)` size 2; column panel bg/border/width/shadow warm as expected.
   - Result: `PROBE_RESULT failures=0` (exit 0) at both sizes.
4. **Overlay inheritance probe** (`/tmp/opencode/procedural_ui/overlay_theme_probe.gd`, headless 1600x900):
   - `settings_overlay`: 40 visible labels (0 bad), 58 buttons (58 outlined, 0 bad), 6 extra controls (`OptionButton`/`CheckButton`/`CheckBox`/`LineEdit`/`RichTextLabel`, 0 bad).
   - `help_overlay`: 67 visible labels (0 bad), 11 buttons (11 outlined, 0 bad), 1 extra control (0 bad).
   - `pause_menu`: 3 visible labels (0 bad), 20 buttons (20 outlined, 0 bad), 1 extra control (0 bad).
   - Result: `OVERLAY_PROBE failures=0` (exit 0). Note: settings/help/pause outer panel StyleBoxes are scene-authored slate resources in `scenes/ui/*.tscn` (outside this agent's ownership); their controls/text inherit the warm theme + 2 px outline cleanly, while outer scene panel colors remain as authored.
5. **X11 real skirmish screenshots** (`/tmp/opencode/procedural_ui/hud_theme_x11_probe.gd`, real `scenes/match/skirmish_match.tscn`, window 1280x720, logical menu rect `(230,664) 1350x216`, log `/tmp/opencode/procedural_ui/x11_probe4.log`):
   - `SHOT /tmp/opencode/procedural_ui/hud_01_normal_1280x720.png err=0 size=1280x720` — normal HUD with Worker/Build tab, resources 425/180/95/12, Pop 7/20, idle workers 2.
   - `X11 hover tile=building.campfire ... scale=(1.02, 1.02)`; `SHOT .../hud_02_hover_1280x720.png err=0 size=1280x720` — hovered Campfire tile with brighter leather/gold rim, 1.02 scale, warm tooltip (`Campfire / Cost: 25 wood / ...`), tutorial pill lazily restyled to wood/gold.
   - `X11 pressed tile=building.campfire alive=true scale=(0.98, 0.98)`; `SHOT .../hud_03_pressed_1280x720.png err=0 size=1280x720` — LMB held: tile amber fill, bright gold border, 0.98 scale, menu/resources intact (no layout jitter/clipping/hit-area loss).
   - Inspected screenshots and 3x LANCZOS crops (`crop_resources.png`, `crop_menu_left.png`, `crop_top.png`, `crop_menu.png`) with the read tool.
6. **Final checks** (rerun after last code change):
   - `timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd` → `RESULT: PASSED (0 error(s), 0 warning(s))`, 218 `.tres` loaded.
   - `SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd` → `SUITES: 4 tests, 0 failed` (4/4 PASS).
   - `git diff --check` → clean (exit 0); no trailing whitespace in new helper scripts.
   - Not run: full test suite, export, hardware-GPU profiling, multiplayer visual E2E (out of scope/forbidden).

## Honest visual assessment

Strengths (from X11 1280x720 screenshots + crops):
- HUD reads as a cohesive warm walnut/oiled-leather set: top objective strip, territory panel, chat box, Menu button, resource column, idle-worker button, minimap, command menu, tooltips, and the lazily created Tutorial pill all share the wood/leather fill + dark-bronze outer frame + bright brass/gold inner hairline/corner ticks.
- Resource column badges clearly frame Wood/Stone/Gold/Food/Pop icons with dark plate, leather well and gold rim without shifting columns or wrapping; names and values remain aligned and legible.
- Command menu panel keeps exact 1350x216 at 1600x900 (verified headless and in X11 logical rect) and 1030x216 at 1280 wide; tiles show readable parchment names/costs over leather, locked tiles are dim but legible, active Build header/section and selected/pressed states stand out via gold/amber fills and borders.
- 2 px dark outlines plus 1 px reduced title shadows keep titles/labels crisp on wood, leather, and adjacent bright terrain; no oversized growth observed in layout probes.
- Hover/pressed feedback is visible and smooth (1.02x/0.98x scale + colour/border/glow change) without shifting layout; reduced-motion path verified headless.

Residuals / risks:
- At 1280x720 window (logical 1600x900 scaled 0.8), the 14 px menu status row (`Select a Worker, then choose a building to place.`) sits very tight against the bottom frame; it is still visible/unclipped, but it is a pre-existing layout constraint (unchanged content margins/heights).
- Hover tooltip covers neighboring tiles while open (native tooltip behavior, unchanged).
- Scene-authored outer panel StyleBoxes in `settings_overlay.tscn`, `help_overlay.tscn`, `inspect_overlay` and `ChatPanelStyle` (files outside ownership) keep their original slate background colors; their text/buttons inherit the new outlines and warm control styles, but a future pass on those files/scenes would be needed for 100% wood/leather outer frames there. The chat log panel (opened via Chat) also uses `ChatPanelStyle` slate colors.
- Compact tile cost-strip icons (6–11 px) and detail-cost icons were intentionally not wrapped in badges to preserve exact cost-fit widths/signatures; badges are applied to the resource column (Wood/Stone/Gold/Food/Pop).
- Double-rim controls use the StyleBoxFlat shadow as an opaque 1–2 px dark-bronze outer ring, so those compact buttons do not also carry a soft drop shadow (visual expansion is 1–2 px outside the control rect, layout untouched).
- Tests/visual checks ran on llvmpipe software rendering (Xvfb 1280x1024); no hardware-GPU or high-DPI check was performed.
