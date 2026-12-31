# Wars of Zurna 1.5.7 — Release Notes

**Release date:** 2026-12-31 · **Version:** `1.5.7` (SemVer patch, build label `release`, menu stamp `RELEASE  ·  v1.5.7`) · **Engine:** Godot 4.8 stable (`4.8.stable.official.6b1d9928d`).

Wars of Zurna is a competitive hybrid **RTS + hero action** game built with typed GDScript and low-poly medieval-fantasy procedural 3D art/audio. 1.5.7 is a **visual-fix and optional-cost removal patch** on top of 1.5.6 packaging the Rev 119 wave (`9ff896d`): same Skirmish-only modes, content, rules, saves/settings and network protocol; no breaking changes. Server authority, deterministic `RoutePlanner`, 5 AI profiles/`AiRuntimeConfig` time-slicing, fixed manual graphics quality, camera-distance 28/44/56 m animation LOD (2/3/4 cadence), full 3D models/limb animations and human fog/HUD behavior remain intact; dynamic graphics quality reduction remains removed; no `NavigationAgent3D/RVO`.

## What is new in 1.5.7

### Removed expensive optional visual

- Deleted `BehindBuildingMarkerLayer` (986 L), `BehindBuildingMarkerMath` (99 L) and `NetworkBehindBuildingMarkerBridge` (77 L) plus local/network match wiring, pause/modal hide hooks, benchmark node probes and the marker test. The per-pass building-prism occlusion test, per-unit unprojection and CanvasLayer ghost-silhouette painting (~5–7 ms historical node-profile cost in large battles) are gone. Selection, health bars, fog, HUD and 3D visuals remain.

### Fixed visuals

- **Construction sites:** `BuildingConstructionVisual._build_stage` now assigns recursive `owner` before `PackedScene.pack()`, so second and later sites of a building type instantiate complete stage geometry instead of an empty root (two-site probe: stage0 22 meshes each; regression covers stages 0/1/2).
- **Sheep carcasses:** `UnitMultiMeshBatch` local-fast path always composes `base_xf * rel` (root-identity carcass no longer stranded at world origin); nested animated pivot chains (HandAnchor under ArmLeft/ArmRight, Ear under NeckPivot) use exact global transform fallback.
- **Character limbs/body:** removed the `root_only` MultiMesh fast path that skipped limb-domain uploads for steady-idle units while the root moved/breathed/rotated (arms/legs stayed behind when idle units were pushed/rotated). All domains update on the existing LOD cadence.
- **Cached unit templates:** `HandAttachmentRig.store_template_paths` snapshots rig metadata with relative node paths and `restore_from_template` rebinds anchors/attachments on every cloned template; `UnitModelBatcher` strips node-reference metadata during packing and restores it. Prevents stale/freed anchor/attachment references across spawns/matches (also removes 108 SCRIPT ERRORs from multi-match suites) and cross-unit weapon/tool visibility bleed.

## Verification

- New `tests/unit/test_visual_batch_regressions.gd` **5 tests PASS** (repeat construction stage templates, carcass local-fast world transform, nested pivot domain tracking, cached template rig rebinding per instance, idle unit limb attachment after entity move).
- Full suite at release tree: **92 suites / 733 tests / 733 passed / 0 failed / 24,041 assertions PASS** (`tests/run_tests.gd`, `/tmp/opencode/rev119_full_suite.log`, 0 SCRIPT ERROR).
- Content validator: **227 `.tres`, 9 registry maps / 182 entries, 0 errors / 0 warnings**. Code hygiene: **4/4 PASS**. Editor class-cache import exit 0; `git diff --check` clean; `CODEBASE_MAP` `9ff896d-rev120` (`--check` clean).
- Rendered probes inspected: `/tmp/opencode/visual_fix_probe.png` (two scaffolded construction sites, live sheep + visible carcass at correct positions, aligned militia limbs/gear), `/tmp/opencode/unit_closeup.png`, `/tmp/opencode/match_closeup.png`.
- 1000v1000 X11 60 FPS target remains open (~39.7–39.9 ms / ~25–26 FPS latest clean Rev 112 runs; X11 8p/1000v1000 benchmarks not rerun in Rev 119). **Hosted release verified:** `release.yml` run **52999741818** completed **success** (all 4 jobs incl. advisory Windows client runtime smoke — first green hosted run), `v1.5.7` published latest 2026-12-31T16:31:48Z target `0b5f64e` with 8 assets; CI **52999741714** success; Pages **52999741866** success; deploy **52999887172** success. Full record in `docs/integration/github_release_pages.md` and `docs/RELEASE_CHECKLIST.md`.

## Builds and assets

The GitHub Release for `v1.5.7` publishes fresh builds from the version-bump push via `.github/workflows/release.yml`:

- **Linux x86_64 client:** `WarsOfZurna.x86_64` (embedded PCK)
- **Linux x86_64 dedicated server:** `WarsOfZurnaServer.x86_64` (WebSocket TCP 7000 default, optional ENet)
- **Windows x86_64 client:** `WarsOfZurna.exe` (unsigned portable; advisory Windows runtime smoke)
- **WebGL/Web bundle:** `WarsOfZurna-web.zip` (single-threaded WebGL 2; GitHub Pages `https://sulincix-other.github.io/game-test/`)
- **Android APK:** `WarsOfZurna-debug.apk` (or owner-signed when keystore secrets are configured), arm64-v8a + x86_64, version 1.5.7 / code 15
- **Integrity manifests:** `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` (records `version: 1.5.7`)

**Hosted result:** `release.yml` run **52999741818** success (all 4 jobs, including advisory Windows client runtime smoke); assets: x86_64 88,196,056 B, server 88,196,120 B, exe 116,912,856 B, web zip 20,494,694 B, debug APK 66,427,629 B, SHA256SUMS 440 B, RELEASE_ASSETS_SHA256SUMS 432 B, BUILD_INFO 788 B.

## Known limitations

Authoritative list: [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md). Highlights: 60 FPS target still open; render/swap and world-tick residuals; unsigned portable desktop binaries + debug Android APK; LAN/self-hosted trust model; no resource exchange for zero-gold island AIs; AI threat/plan scans still run every 2 s per AI; Windows runtime smoke advisory/unverified.
