# AGENTS.md Devir Teslim — Sonraki Ajan İçin Görev Listesi (Rev 91, event-driven optimization)

**Son commit:** 1.3.0 release `bab7e75` (hosted doğrulandı) + Rev 90/91 post-release optimization wave'leri (no version bump).
**Skorcard:** Rev 91 — snapshot **96.6 / 100**, weighted **96.56** (40 kategori; 40-row table `docs/PROJECT_SCORECARD.md` "Score at Rev 91").
**Çalışma ağacı:** Rev 90 optimization commit + untracked `*.uid` editor sidecar'lar (stage etme). Release notları `docs/RELEASE_NOTES_1.3.0.md`; performans raporu `docs/performance/post_1_3_0_optimization.md`.
**Ortam:** Godot `/home/a/test/Godot_v4.8-stable_linux.x86_64`; `gh` CLI yok; git remote `origin master` (SSH). Kullanıcı Türkçe konuşur, commit + push ve tam 40 satırlık skorcard tablosu bekler; release sonrası optimizasyona devam ister.

> Önce `AGENTS.md` §0.2 hızlı çalışma protokolünü oku. Testlerde yalnızca hedefli suite/`TEST_FILTER` çalıştır; en sonda validator + hijyen çalıştır. Görsel performans işlerinde **strict kural:** 3D modeller ve uzuv/poz animasyonları korunacak — 2D/billboard/static-impostor veya animasyon kapatma yasak.

## Rev 91 — event-driven presentation + render submission + 4000-unit simulation (tamamlandı)

- **Event-driven:** `PresentationSignalHub` + healthbar/minimap/pick/hud event bridge'leri; dünya/seçim sinyalleriyle anında güncelleme, bar/minimap/fog/contact shadow/ambient/burning/relic/audio/HUD insights için idle/pause `set_process(false)` ve one-shot timer fallback. Fog 10 s probe overlay 101→10 / presenter 51→11; hover cache TTL taraması 50→1. `SkirmishHud._process` alerts için hâlâ per-frame.
- **Render submission:** `AccessibilityModeWatcher` 2.576 per-entity `_process` → processing nodes **30**; `StaticModelBatcher` collapsed vertex-color surfaces (resource 485→92); `AnimatedResourceBatcher` fish/sheep/deer/boar/carcass MultiMesh pivot-preserving; MultiMesh dirty-group uploads; culling frustum cache; shadow casters **1,543→109**; 1000v1000 draw calls **1,301→539**, nodes 30,393, mesh instances 2,822.
- **Rendered X11:** 1000v1000 **162.6 ms / 6.41 FPS** (p50 153.4, p95 226.0; render CPU 2.13; world_advance 36.7 avg/29.0 p50); 500v500 **108.5 ms / 10.00 FPS** (draws 475.9, process_ms 136.4, render CPU 1.69); screenshots `/tmp/opencode/bench_500v500_opt3.png`, `/tmp/opencode/bench_1000v1000_opt3.png` inspected.
- **Simulation/AI:** 2000-unit headless **29.38→19.59–20.63 ms avg** (p95 28.17), 4000-unit **66.60→40.82 ms** (p95 64.25); spacing alternating cadence >=256, 2 m auto-attack ring scan, direct attack/visibility fast paths, event-driven resource revision lists, livestock spacing queries, AI coarse-grid threat clustering; periodic AI spikes ~64–94 ms remain.
- **Validation:** full suite **55 suites / 569 tests / 11,372 assertions PASS**; validator 220 `.tres` 0/0; hygiene 4/4; editor class-cache import exit 0; `git diff --check` clean. `test_presentation_event_driven.gd` 12 tests; env optimization test 6.
- **Kalan:** 60 FPS hâlâ yok; animation ~20–22 ms, multimesh ~8–10 ms, world_advance ~20 ms, AI periyodik spike 64–94 ms, health spike, 4000-unit 40.8 ms >33.3 ms, canvas/submission, worst-hardware software renderer doğrulaması, bekleyen ditch worker/enemy healthbar/AI site hold.

## Rev 90 — post-1.3.0 1000v1000/low-end optimization (tamamlandı)

- **Rendered X11:** 500v500 144.6→**102.2 ms (11.04 FPS)**; 1000v1000 (2000 units) 267.7→**176.3 ms (5.80 FPS)**; draw calls 1301, primitives 2.25M, world_advance 46.6 avg/40.5 p50; 2000v2000 diagnostic baseline 477 ms/2.1 FPS retained. **60 FPS hâlâ açık.**
- **Simülasyon:** headless 2000-unit world.advance 33.56→26.07 ms avg (p95 32.99), 4000-unit 121→70.8 ms (388 ms attack-route spike giderildi); 999-line navigation; spacing contiguous cells, 0.5 m tri-state land-clear cache, dense auto-attack cells, direct chase + blocked-only A*.
- **3D/HUD/efekt:** animation 27.2→19.8 ms @2000, multimesh 11.1→8.1 ms, contact shadow 21.7→3.0 ms, culling 20.2→6.4 ms, cursor/picking 18.3→1.5 ms, health 4.3 ms, VFX 4.8 ms, minimap refresh 17.1→10.5 ms; full 3D/limb animasyon korunuyor.
- **Low-end:** `HardwareCapabilityDetector` (Web/mobile/software/weak GPU/≤2 core/<4GiB), Low preset 0.6 render scale/1024 atlas/no shadows/MSAA/glow/fog, `AdaptiveQualityGovernor` level 1–2 (nonessential presentation only; >45 FPS'te geri yükselir; manuel seçim kazanır), hover pick cache (100 ms), camera/quality caches.
- **Validation:** full suite **54 suites / 556 tests / 11,223 assertions PASS**; validator 220 `.tres` 0/0; hygiene 4/4; editor import exit 0; `git diff --check` clean. Yeni testler `test_graphics_settings_low_end.gd` (9) + `test_input_picking_performance.gd` (6).
- **Not:** post-release optimization commit'i version bump etmez; hosted v1.3.0 (`bab7e75`) yayında. Kalan işler: 60 FPS hedefi, 4000+ ölçekleme, AI 2 s spike, render submission/primitive batching, worst-hardware software renderer doğrulaması, bekleyen ditch worker/enemy healthbar/AI site hold işleri.

## 1.3.0 wave (tamamlandı, release commit)

- **500v500 GUI benchmark:** `tools/bench_500v500_x11.gd` (2×500 3D ünite, X11 RX 7900 XT, 1280×720): baseline 3.41 FPS / 301.9 ms / 4,171 draws / 25 lights → 1.3.0 **7.43 FPS / 144.6 ms** (p50 134.3, p95 269.6), **701.5 draws**, 1 light, `render_cpu_ms` 2.1; screenshot `/tmp/opencode/bench_500v500_release.png` inspected.
- **Simülasyon:** spatial-grid spacing/auto-attack/visibility/tower/livestock, terrain/land caches, typed damage/aura caches, AI KD-tree; 1000-unit `world.advance` **37.25→15.65 ms avg** (p50 15.60, p95 21.60; one-time 2 s AI spike ~50–73 ms), 100v100 10.35→6.09 ms.
- **3D sunum/HUD:** MultiMesh packed buffer + merged domains (1008 units 29,271→10,710 instances, 271→96 groups), idle breathing 20 Hz stagger / active full-rate, healthbars p50 1.13 ms, VFX 2.38 ms, animation ~16.9 ms, minimap static bake + blip MultiMesh; HUD subtree 2,566→271 draws, command menu 199→135, thumbnail SubViewport lights removed (25→1). Strict 3D/anim korundu.
- **Çevre:** çimen/çiçek/çakıl/mantar/kök/clutter kaldırıldı (`grass_total=rock_total=0`), `EnvironmentResourceBatcher`, birleşik biyom/bulut/dağ yüzeyleri, fire light cap 6; headless nodes 30,199→5,923, mesh instances 25,005→3,034, shadow casters 14,832→1,543.
- **Harita tutarlılığı:** `assets/maps/maps_library.json` içindeki 5 sahte legacy kayıt (`black_forest`, `nomad`, `arena`, `migration`, `michi`) silindi; 16→11 geçerli kütüphane kaydı (10 archetype + authored Test Valley); data/assets JSON + isim/biyom senkronu, gerçek JSON round-trip, NationSelect registry-driven, preview biome 10 archetype; `test_map_menu_consistency`.
- **Seçim halkaları:** birim/kahraman altındaki `TeamBaseDisc` kaldırıldı; yalnızca seçilenlerde selection ring; `SkirmishSelectionIndicator.create` varsayılan gizli; binaların takım işareti korunuyor.
- **Minimap cadence:** `interval = max(300 ms, 0.5 ms × unit_count)` (1000→500 ms, 2000→1000 ms), min 300 ms; `test_minimap_refresh_cadence`.
- **Ditch/bridge worktree:** `footprint_has_land` (tamamen su içinde değilse kurulabilir), PATCH_SKIP_IDS ditch/bridge, su rengi/offset, network natural-feature + su doluluk durumu; worker demolition/enemy healthbar combat-only/AI site hold henüz yapılmadı.
- **Release:** 1.3.0 version bump (`project.godot`, Windows 1.3.0.0, Android code 6/name 1.3.0, menü stamp, `BuildInfo`), `docs/RELEASE_NOTES_1.3.0.md`, README/RELEASE/ARTIFACTS/CHECKLIST/KNOWN_LIMITATIONS/CHANGELOG/scorecard Rev89/NEXT_TODO/LEAD_CHECKLIST/CODEBASE_MAP senkron; push `master` → hosted `release.yml` v1.3.0 + Pages.
- **Doğrulama:** full `tests/run_tests.gd` **52 suites / 541 tests / 541 passed / 0 failed / 11,078 assertions PASS**; validator PASS 220 `.tres` 0/0; hygiene 4/4; editor class-cache import exit 0; `git diff --check` temiz; CODEBASE_MAP `--check` temiz.

## Sıradaki işler (P0 → P4)

1. **P0 — 1000v1000+ ve en kötü donanım optimizasyonu (kullanıcı devam etmemi istedi):** `tools/bench_1000v1000_x11.gd` (veya parametreli harness) ile 2000 ünite baseline ölç; O(n²)/per-unit işleri uzamsal grid/toplu güncelleme ile ölçekle; animasyon (~17 ms), contact shadows, environment render submission/pick, AI ilk karar spike'ı, HUD/minimap/VFX bütçelerini düşür; düşük donanım otomatik düşük kalite profili ekle. **500v500 bile henüz 7.43 FPS / 60 FPS hedefi açık.** Strict 3D/anim kuralı korunacak.
2. **P1 — Bekleyen oyun/UX işleri:** tamamlanan köprü/hendekleri işçiyle kaldırma, düşman can barlarını sadece savaşta gösterme, AI bölge ele geçirdikten sonra orada kalıp savunma/saldırı (eve ping-pong yok). Ditch/bridge yeni davranışları için test ekle.
3. **P1 — Hosted release doğrulaması (TAMAM):** `v1.3.0` hosted release/CI/Pages + advisory Windows smoke success; run ID'leri/asset boyutları `docs/integration/github_release_pages.md` ve `RELEASE_CHECKLIST.md`'ye işlendi (follow-up docs commit).
4. **P2 — Skorcard zayıf kategorileri:** #7 roster/balance freshness, #8 combat/weather wiring, #17 match flow, #28 real multiplayer soak, #5 manual gate/unit repair, #27 security ops, #35 audio listening, #9/#15/#16 AI/command depth.
5. **P3/P4 — Dış engeller:** Android signing/physical device, Windows interactive runtime, WAN/TLS soak, human audio, hardware-GPU Web/mobile profiling. Grandfathered 2 facade (world 6,364 / HUD 1,177).

## Hızlı komutlar

```bash
# import / class cache
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --editor --quit
# hedefli test
SUITES="res://tests/unit/test_x.gd" timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
# tam suite
timeout 900 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_tests.gd
# 500v500 GUI bench (X11)
DISPLAY=:2 BENCH_WARMUP=10 BENCH_FRAMES=60 BENCH_SHOT_PATH=/tmp/opencode/bench_500v500.png timeout 600 /home/a/test/Godot_v4.8-stable_linux.x86_64 --path . --resolution 1280x720 --script res://tools/bench_500v500_x11.gd
# validator + hijyen (en sonda)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd
SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
# codebase map
python3 tools/generate_codebase_map.py --date 2026-12-29 --revision 1d403ae-rev89
python3 tools/generate_codebase_map.py --check
# release durumu (gh yok)
curl -s https://api.github.com/repos/sulincix-other/game-test/actions/runs?per_page=5
curl -s https://api.github.com/repos/sulincix-other/game-test/releases/latest
```
