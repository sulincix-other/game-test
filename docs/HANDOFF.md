# AGENTS.md Devir Teslim — Sonraki Ajan İçin Görev Listesi (Rev 89, 1.3.0)

**Son commit:** 1.3.0 release commit (this commit; version bump triggers hosted `release.yml` v1.3.0 + Pages auto-release; v1.2.2 prior stable).
**Skorcard:** Rev 89 — snapshot **96.6 / 100**, weighted **96.56** (40 kategori; 40-row table `docs/PROJECT_SCORECARD.md` "Score at Rev 89").
**Çalışma ağacı:** 1.3.0 release commit + untracked `*.uid` editor sidecar'ları (stage etme). Ayrıntılı release notları `docs/RELEASE_NOTES_1.3.0.md`.
**Ortam:** Godot `/home/a/test/Godot_v4.8-stable_linux.x86_64`; `gh` CLI yok; git remote `origin master` (SSH). Kullanıcı Türkçe konuşur, commit + push ve tam 40 satırlık skorcard tablosu bekler; release sonrası optimizasyona devam ister.

> Önce `AGENTS.md` §0.2 hızlı çalışma protokolünü oku. Testlerde yalnızca hedefli suite/`TEST_FILTER` çalıştır; en sonda validator + hijyen çalıştır. Görsel performans işlerinde **strict kural:** 3D modeller ve uzuv/poz animasyonları korunacak — 2D/billboard/static-impostor veya animasyon kapatma yasak.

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
3. **P1 — Hosted release doğrulaması:** push sonrası public API ile `release.yml` + `pages.yml` runlarını kontrol et; asset isim/boyut/run ID'lerini `docs/integration/github_release_pages.md` ve `RELEASE_CHECKLIST.md`'ye follow-up docs commit ile yaz (project.godot değiştirme, yeni tag tetikleme).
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
