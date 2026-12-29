# Screenshot & Visual Gallery Evaluation — Dec 29, 2026

## Current Status

**Version:** 1.2.2 (Release)  
**Last gallery update:** v1.2.2 (8 screenshots)  
**Visual direction:** Low-poly medieval fantasy, procedural models/audio, no third-party assets

---

## Screenshot Inventory

### Present in Gallery (8 images)

| Filename | Title | Coverage | Quality | Notes |
|----------|-------|----------|---------|-------|
| `hero_camera_hud.webp` | Hero Camera + HUD | Hero mode, army, relic pickup | ✅ Excellent | Third-person view, full UI, combat readiness |
| `main_menu.webp` | Main Menu | Mode selection | ⚠️ Outdated | Shows v1.0.0, needs v1.2.2 stamp refresh |
| `battle_economy.webp` | Economy & Terrain | Resource gathering, farm, mill | ✅ Excellent | Clear economic state, tooltips, worker panel |
| `command_army.webp` | Army Orders | Group commands, formation, queue | ✅ Excellent | Attack-move tutorial, formation wedge, order clarity |
| `hero_relics.webp` | Hero Relics | Relic pickup, skills, progression | ✅ Excellent | Stat panel, skill icons, aura indicator |
| `map_select.webp` | Map Selection | 10 archetype choices, preview | ✅ Excellent | Grid layout, terrain preview, biome tags |
| `multiplayer_lobby.webp` | Multiplayer Room | 8-slot lobby, host controls | ✅ Excellent | Roster, team sync, settings, chat panel |
| `inspect_hero.webp` | Hero Progression | Full hero sheet, XP, abilities | ✅ Excellent | Detailed stats, unlock progression, relics |

**Coverage:** 8 key workflows present  
**Quality average:** Excellent (7/8 current, 1 outdated)

---

## Missing from Gallery

### High Priority (Core Gameplay)

1. **Settings & Graphics Menu**
   - Graphics quality slider (Low / Medium / High)
   - Control rebinding interface
   - Accessibility options (UI scale, tooltips, colorblind modes)
   - Audio volume controls
   - **Why:** Essential for user onboarding and feature discoverability

2. **Game Results Screen**
   - End-of-match victory/defeat overlay
   - Score summary, stats, replay offer
   - Leaderboard snippet if applicable
   - **Why:** Closing moment of gameplay loop; important for UX feedback

3. **WebGL / Web Browser Mode**
   - Menu rendered in browser
   - Skirmish gameplay in WebGL viewport
   - Performance/quality note
   - **Why:** Cross-platform/accessibility story; shipped but not shown

### Medium Priority (Player Experience)

4. **Mobile/Touch UI**
   - Touch-mapped controls on-screen
   - Pinch zoom, two-finger camera pan
   - Long-press context menu
   - **Why:** Android APK and Web mobile documented; visual proof missing

5. **Tutorial/Hint System**
   - Onboarding tooltip display
   - Codex/Help overlay (`F1`)
   - Hint bar at bottom of screen
   - **Why:** Learnability; in-game but not shown in README

6. **Hero Mode Selection**
   - Third-person camera toggle (`T`)
   - Deathmatch/hero-centric game mode (future)
   - Mode UI and transition
   - **Why:** Differentiator feature; exists but under-represented

### Nice-to-Have (Polish)

7. **Nation/Hero Selection**
   - 4 nations, 7 heroes, spawn bonuses screen
   - Skill preview cards
   - **Why:** Character/faction identity story

8. **Age Progression UI**
   - Research tree, age advancement, tech unlocks
   - **Why:** Strategic meta-game presentation

9. **Territory Capture**
   - Contested objective, capture progress
   - Score breakdown
   - **Why:** Core wincon mechanic

---

## Evaluation Summary

### Strengths
- ✅ **Coherent visual language:** low-poly, readable, strong team colors
- ✅ **UX flow clear:** selection → commands → economy → heroes shown
- ✅ **Asset quality high:** procedurally generated, consistent style
- ✅ **Platform diversity:** desktop RTS view covered; Web/mobile story incomplete
- ✅ **Menu hierarchy obvious:** from main menu through lobby to in-game

### Weaknesses
- ❌ **v1.0.0 stamp on main menu:** v1.2.2 version bump not reflected
- ❌ **WebGL/Web not shown:** claimed as shipping feature but no browser screenshot
- ❌ **Mobile UI missing:** Android APK exists, touch UI undocumented
- ❌ **End-of-match absent:** gameplay loop not closed visually
- ❌ **Settings menu not shown:** feature exists, not featured in gallery

### Impact on Discoverability
- **Players see:** RTS core loop (select, build, command) is solid
- **Players miss:** Cross-platform Web/mobile capability
- **Players miss:** Customization (graphics, controls, accessibility)
- **Players miss:** Strategic meta (research, ages, capture-to-win)

---

## Recommended Refresh Plan

### Phase 1: Critical (Before next release)
1. **Update main menu screenshot** to v1.2.2 stamp
   - Re-shoot current `main_menu.webp` with version label
   - Est. effort: 15 min (automated screenshot capture)

2. **Add Settings menu screenshot**
   - Graphics quality, control rebinding, accessibility
   - Insert into 2×2 grid or new row
   - Est. effort: 20 min

3. **Add Game Over / Results screen**
   - Victory overlay + stats
   - Closure of gameplay loop
   - Est. effort: 25 min

### Phase 2: Important (v1.3+ release)
4. **WebGL in-game screenshot**
   - Browser tab, gameplay viewport, chat
   - Proof of cross-platform claim
   - Est. effort: 30 min + CI screenshot automation

5. **Mobile/Touch UI mockup**
   - Touch-overlay buttons, pinch gesture visual
   - Emulator or annotated screenshot
   - Est. effort: 40 min

6. **Hero mode (third-person)**
   - Camera over-shoulder, WASD hint, skill bar
   - Differentiator from RTS view
   - Est. effort: 25 min

### Phase 3: Enhancement (v1.4+, if time)
7. Nations/Heroes character selection sheet
8. Age progression tree screenshot
9. Territory capture in progress
10. Stat comparison (unit matchups, counter chart)

---

## Technical Notes

### Screenshot Capture Best Practices
- **Display:** Use DISPLAY=:99 xvfb for headless CI
- **Resolution:** 1920×1080 (current standard)
- **Format:** WebP (excellent lossy, smaller file)
- **Automation:** Godot CLI + headless render-to-texture or xwd + PIL
- **CI integration:** `tools/capture_readme_screenshots.sh` (future)

### File Locations
- **Stored:** `docs/images/readme/` (8 current)
- **Referenced:** `README.md` lines 18–34 (table)
- **License:** Procedural content, self-authored; no third-party model/texture credits needed

### Version Stamping
- Main menu shows: `RELEASE  ·  v1.2.2` (verify before commit)
- Release notes: `docs/RELEASE_NOTES_1.2.2.md` (current)
- Build info: `scripts/infrastructure/build_info.gd` (dynamic string)

---

## Action Items (This Checklist)

- [ ] **Priority 1a:** Recapture main_menu.webp with v1.2.2 visible
  - Cmd: `DISPLAY=:99 godot --path . --windowed --screenshot-on-ready=main_menu_v1_2_2.webp`
  - Expected: Version stamp updated
  
- [ ] **Priority 1b:** Add Settings menu screenshot
  - Open Settings overlay → Graphics/Controls tabs
  - Save as `docs/images/readme/settings_menu.webp`
  - Update README table row 2 (or new row 3)

- [ ] **Priority 1c:** Add Results screen screenshot
  - Finish a skirmish match (victory/defeat)
  - Capture end-of-match overlay
  - Save as `docs/images/readme/game_over_results.webp`
  - Append to gallery

- [ ] **Priority 2:** WebGL screenshot
  - Export Web build
  - Open in Chromium/Firefox
  - Capture in-game menu + match viewport
  - `docs/images/readme/webgl_browser.webp`

- [ ] **Docs:** Update this evaluation after each refresh
  - Redate header, mark items complete
  - Link new screenshots to associated features
  - Measure visual coverage % increase

---

## Conclusion

The current gallery (v1.2.2) is **visually strong and coherent** but **incomplete for a cross-platform product**. The main RTS loop and hero mechanics are well-represented; Web/mobile, settings, and endgame closure are under-documented.

**Recommended priority:** Update main menu (v1.2.2 stamp) + add Settings + add Results screen **before next PR** to close the most glaring gaps. WebGL and mobile UI can follow in the next release cycle.

**Est. total effort for Phase 1:** 60 minutes (1 hour) if scripted; 2 hours if manual.

