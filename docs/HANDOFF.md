# AGENTS.md Devir Teslim — Sonraki Ajan İçin Görev Listesi (Rev 88)

**Son commit:** Rev 87 cleanup/fix wave (this commit; 1.2.2 release metadata unchanged; no new tag/release unless user asks).
**Skorcard:** Rev 88 — snapshot **96.6 / 100**, weighted **96.56** (40 kategori; 40-row table `docs/PROJECT_SCORECARD.md` "Score at Rev 87").
**Çalışma ağacı:** Temiz (untracked `*.uid` editor sidecar'ları hariç; stage etme). Rev 88: optimization audit — fake/unintegrated `UnitRenderingOptimizer`/`LODSystem`/`BehaviorTreeLOD`/`InterestManagement`/`CommandBuffer` and fabricated perf/visual docs removed; kept optimization helpers fixed (SpatialPartition, PathfindingOptimizer, UnitBatchingService, DeltaCompression signed quantization/batch cap, HierarchicalPathfinding blocked-sector A*, PathfindingCollisionAvoidance clear, KinematicMovementSystem arrival snap, OcclusionCulling segment-AABB); full suite 48 suites/523 tests/10,230 assertions; validator 220 `.tres` 0/0; hygiene 4/4; editor import exit 0.
**Ortam:** Godot `/home/a/test/Godot_v4.8-stable_linux.x86_64`; `gh` CLI yok; git remote `origin master` (SSH). Kullanıcı Türkçe konuşur, genelde commit + push ve tam 40 satırlık skorcard tablosu bekler; gereksiz soru sorma.

> Önce `AGENTS.md` §0.2 hızlı çalışma protokolünü oku. Testlerde yalnızca hedefli suite/`TEST_FILTER` çalıştır; hata veren metodu tek başına tekrar dene; en sonda validator + hijyen çalıştır. Görsel performans işlerinde **strict kural:** 3D model ve uzuv/poz animasyonları korunacak — 2D/billboard/static-impostor veya animasyon kapatma yasak.

## P0 — Rev 87 cleanup doğrulaması (tamamlandı)

- [x] Full `tests/run_tests.gd`: 48 suites / 538 tests / 0 failed / 10,255 assertions PASS (ek map-JSON validation testi sonrası hedefli suite 18/18 PASS).
- [x] Content validator: PASS 220 `.tres` 0 error/0 warning (49 buildings, 69 units, 9 registries/176 entries).
- [x] Code hygiene: 4/4 PASS; editor class-cache import exit 0; `git diff --check` clean.
- [x] `docs/PROJECT_SCORECARD.md` (Rev 87 + 40-row table), `docs/NEXT_TODO.md`, `docs/integration/LEAD_CHECKLIST.md`, `docs/CODEBASE_MAP.md` senkron edildi.

## P1 — Release / tag (kullanıcı isterse)

- v1.2.2 release metadata `9c5b30f` üzerinde hosted-verified (release/CI/Pages). Rev 85 commit'i push edilince `release.yml` sadece `project.godot` version değişiminde veya tag push'unda tetiklenir; yeni release/tag ancak kullanıcı açıkça isterse yapılmalı. Mevcut v1.2.2 asset'leri Rev 85 öncesi build'dir.
- `gh` yok; release durumu public API ile doğrulanır:
  `curl -s https://api.github.com/repos/sulincix-other/game-test/actions/runs?per_page=5`
  `curl -s https://api.github.com/repos/sulincix-other/game-test/releases/latest`

## P2 — Skorcard en zayıf kategorileri (öncelik sırası, Rev 87)

1. **#10 Stances, morale & auto-combat behavior — 95 (w2, Rev 86 cleanup):** defend/retreat/hold derinliği, formasyon/taktik modifier'ları, stance okunabilirlik/manual morale denetimi. (Castle auto-fire + AI backoff/guarded castle landed.)
2. **#7 Unit roster & counter balance — 92 (w3):** balance freshness gate, archetype bazlı roster kanıtı, pure-elimination politika kararı; Castle 57 land unit eğitiyor; AI güçlendi ama seed101 P2 540 s'de eleniyor.
3. **#8 Damage, armor, abilities & combat rules — 92 (w3):** morale AI awareness, weather/event modifier'ları, ability/status denetimi; mounted +25% vulnerability/ranged +30% landed.
4. **#17 Objectives, match flow, victory, results & rematch — 92 (w3):** start countdown, live lobby rematch dönüşü, tam network result parity; starting resources multiplier landed.
5. **#28 Multiplayer E2E, soak & compatibility — 93 (w1):** browser room-join E2E, 3-surface live match, physical ARM64 cihaz, hosted CI network run, gerçek WAN soak.
6. **#5 Repair/cancel/refunds — 94 (w2):** source-override upgrade parity + multi-building owning-building repair/cancel landed; manual gate control, unit repair, placement cancel preview parity.
7. **#27 Security — 94 (w2), #35 Audio — 94 (w2):** auth/TLS/IP limitleri, moderation/audit persistence, uzun soak; insan ses dinleme passı, network completion audio parity, ambiyans çeşitliliği.
8. **#9 / #15 / #16 / #24 / #25 / #26 — 95:** server formation-preference replication / worker queued-order / formation combat modifiers; AI all-archetype/tech doğrulaması + seed101 P2 elemesi + AI duvar/kule upgrade planlama eksiği; live lobby rematch, WAN soak, token transport; lobby click-count/screen-reader E2E; wss rehberi/WS 8-seat soak/ops exporter.

## P3 — Görsel / UX / içerik cilası (96–99)

- **#11 Hero (96):** mounted mesh swap, aimed ground-skill polish, hero audio cues (hero-cam kompakt HUD + ölçek/animasyon landed).
- **#12 Hero RPG (96):** multi-relic network ownership, AI progression policy, inspect hero yoğunluğu.
- **#13 Siege/fortifications (96):** manual kapı kontrolü, unit repair, wall/gate/garrison UX derinliği, AI duvar kanıtı (serbest duvar/kapı çifti/wall↔tower snap/upgrade ekonomi landed).
- **#19 Map reachability (96):** route 25-sample tail noise, sea/island AI crossing playability (wall passage/construction blockers/forest blobs landed).
- **#36 Accessibility (96):** ekran okuyucu/virtual keyboard, fiziksel mobil metin girişi, 1280 min-text/contrast denetimi (starting resources/UI tema/ölçek anchor landed).
- **#1/#6/#21/#22/#33/#38 — 97:** kalan worker QoL/farm reseed/balık geri bildirimi; multi-ship UX/AI deniz lojistiği; hosted CI fuzz/auth ops/bridge hardening; adaptive interest/field internal state/protocol soak; multiplayer onboarding/help coverage; 2 grandfathered facade (world 6,290 WIP vs 5,685 Rev83 / hud 1,162 vs 1,150) + TECHNICAL_DESIGN exact-count refresh.
- **#4/#14/#30/#34 — 98:** Grand Castle tier görsel ayrımı (aynı mesh/banner, tier_level=1), network preview residual; naval balance loop/AI sea full; mounted mesh swap/2-client visual; fiziksel touch gesture/haptics/in-match gamepad.
- **#3/#18/#20/#23/#29/#31/#32/#37/#39/#40 — 99:** kalan iyileştirmeler ve dış engeller (aşağıda).

## P4 — Dış / operasyonel engeller

- Android owner release keystore secrets / fiziksel ARM64 cihaz / Play Store AAB (mevcut APK debug-signed).
- Windows interaktif runtime testi (hosted headless smoke geçmişti; Linux'ta doğrulanamaz).
- TLS/WSS reverse proxy, gerçek WAN 8-seat insan soak, güvenlik denetimi.
- macOS/consoles/storefront kapsam dışı; imza/notarization/installer/auto-updater yok.
- İnsan ses dinleme, tam erişilebilirlik denetimi, hardware-GPU Web/mobile profiling, X11 60 FPS strict-3D hedefi (llvmpipe ~5.6 FPS, çözülmedi).

## P5 — Bilinen sınırlar / tuzaklar (Rev 85)

- **Test ağacı:** 48 suite / 523 test / 10,230 assertion (Rev 88 final full run; `tests/run_tests.gd` PASS). Yeni test küçük saf mantık unit suite olarak `tests/unit/` altına; validator/Content data'yı kontrol eder. `docs/TESTING.md` güncel.
- **Grand Castle:** `building.castle` ile aynı `model_key` ve `tier_level=1` → aynı 293-mesh model ve tier-1 banner; HUD adı/altın ikon/inspect/stat farkı var. `NationRegistry.validate_registry` çağrılmıyor; ileride bağlanırsa shared building'in nation-unique unit listelemesi kuralına kapsam gerekir.
- **Network placement ghost:** advisory; rotated bounds/water/mountain/slope örnekler, overlap/cost/prerequisites server-final. Hint string'leri `network_match_hud_glue.gd` + `network_hud_presenter.gd` içinde güncel (standalone `--check-only --script` glue'da `LoadingScreen` autoload çözümü dependency'de hata basıyor, exit 0; full proje parent-validated).
- **AI:** seed101 P2 540 s'de eleniyor; AI duvar kurmuyor, tower-upgrade/Castle upgrade planlamıyor. Balance 5/5 PASS hâlâ AI `request_resign` concession'a dayanıyor (pure elimination değil).
- **Facades:** sadece 2 grandfathered script >1000 satır (world 6,290 WIP / hud 1,162); hygiene 1000-line budget diğer tüm script'ler için geçerli. `docs/CODEBASE_MAP.md` rev85 ile üretildi, `--check` temiz; `docs/TECHNICAL_DESIGN.md` exact-count refresh borcu.
- **Deneyimlenen hata düzeltmeleri:** eski test notları `docs/integration/` arşivinde; aktif suite `docs/TESTING.md`.
- **Yanıt kuralı:** her final raporunda tam 40 satırlık skorcard tablosu + `docs/PROJECT_SCORECARD.md` Rev artırımı + `NEXT_TODO.md` + `LEAD_CHECKLIST.md` güncelle; validator + hijyen en sonda; commit explicit path + push master (alt ajanlar commit/push etmez). Rev 88: 40 satır, weighted **96.56**, snapshot **96.6**.

## Hızlı komut özeti

```bash
# import / class cache (yeni class_name sonrası bir kez)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --editor --quit
# hedefli test
SUITES="res://tests/unit/test_x.gd" timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
# tek hatalı metot
SUITES="res://tests/unit/test_x.gd" TEST_FILTER="test_method" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
# validator + hijyen (en sonda)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd
SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
# fast gate
bash tools/run_fast_checks.sh
# codebase map
python3 tools/generate_codebase_map.py --date 2026-12-29 --revision a3f9a90-rev85
python3 tools/generate_codebase_map.py --check
# commit + push (explicit paths)
git add path1 path2 && git diff --cached --check && git commit -m "..." && git push origin master
```
