# AGENTS.md Devir Teslim — Sonraki Ajan İçin Görev Listesi (Rev 85)

**Son commit:** `a3f9a90` (origin/master ile senkron, push edildi; üzerinde **commit edilmemiş Rev 85 feature wave** çalışma ağacı var — parent commit/push yapacak, DOCS-RV85 sadece docs + 2 hint string güncelledi, stage/commit/push yapmadı)
**Skorcard:** Rev 85 — snapshot **96.4 / 100**, ağırlıklı **96.36** (40 kategori; Rev 83 95.79 + 21 kategori artışı; `docs/PROJECT_SCORECARD.md` "Score at Rev 85")
**Çalışma ağacı:** HEAD `a3f9a90` + Rev 85 WIP (binlerce değişiklik + yeni dosyalar + `*.uid` untracked; explicit path ile stage et, `.uid` stage etme, `git add -A` yapma). Rev 85: serbest yerleşim (grid yok, hold-RMB+drag/wheel rotasyon, duvar/kapı/kule auto-snap), serbest duvar/köprü/hendek/construction blocker/wall passage/worker chain fix, 2.2 m duvarlar + 4.4×2.2 kapı çifti upgrade + wall↔tower snap + wooden gate kaldırıldı + ditch, `BuildingUpgradeRules` kaynak bazlı upgrade ekonomi parity, başlangıç kaynak çarpanı 0x–500x (default 1x), `ModelScalePolicy` ölçek denetimi + health bar/UnitSelectionRadiusRules, Town Center/Resource Camp renkleri, hero-cam kompakt HUD (alt RTS bandı gizli, sol alt kart + sağ alt skill dock, exact restore), çoklu bina seçimi + birleşik HUD tabları/aksiyon yönlendirme, AI güç dalgası, organik orman blobları, prosedürel zemin/prop/ışık/VFX/UI tema/animasyon, 10.8k dinamik HUD ikon prewarm (404 PNG kaldırıldı), Castle/Grand Castle.
**Ortam:** Godot `/home/a/test/Godot_v4.8-stable_linux.x86_64`; `gh` CLI yok; git remote `origin master` (SSH). Kullanıcı Türkçe konuşur, genelde commit + push ve tam 40 satırlık skorcard tablosu bekler; gereksiz soru sorma.

> Önce `AGENTS.md` §0.2 hızlı çalışma protokolünü oku. Testlerde yalnızca hedefli suite/`TEST_FILTER` çalıştır; hata veren metodu tek başına tekrar dene; en sonda validator + hijyen çalıştır. Görsel performans işlerinde **strict kural:** 3D model ve uzuv/poz animasyonları korunacak — 2D/billboard/static-impostor veya animasyon kapatma yasak (Rev 82 dersi).

## P0 — Rev 85 wave commit/push (parent)

- [ ] Parent: Rev 85 çalışma ağacını explicit path'lerle inceleyip commit + `git push origin master`. `.uid` untracked dosyaları stage etme. `git diff --cached --check` temiz olmalı.
- [ ] Rev 85 parent validation (yetkili, tekrar koşma; sadece kayıt): editor class-cache refresh exit 0; validator PASS **220 `.tres` 0 errors/0 warnings** (49 buildings, 69 units, 9 registries/176 entries, 17 info); full `tests/run_tests.gd` PASS **20 suites / 127 tests / 0 failed / 8,173 assertions**; `bash tools/run_fast_checks.sh` PASS 4/4 (24 s); targeted hygiene 4/4; `git diff --check` clean; X11 `skirmish_match` smoke PASS (`X11_MATCH_SHOT ... err=0 size=1280x720 units_p1=4 world=true`; sadece XIM/V-Sync uyarıları); free-build snap capture PASS (`tower side ok=true snapped=true yaw=-1.571`; house yaw 0.620 no grid); Web export exit 0 wasm 32,012,415 B / pck 11,193,316 B (önceki 13,229,964 → -2,036,648 B / -15.4%; zip 19,690,855 vs 21,572,159; total 41.54 MiB); WebGL Chrome127 SwiftShader 1600×900 default Low menu 3,808.8 ms/10.14 FPS/0 errors, skirmish load 18,851.6 ms wall/18,300.6 ms probe/4.07 FPS (21 frames)/warmup 12 batches 0 dropped/0 errors (yalnız yazılım SwiftShader, hardware GPU iddiası yok).
- [ ] Commit sonrası `docs/CODEBASE_MAP.md --check` temiz kalsın (`python3 tools/generate_codebase_map.py --check`); yeni yapısal değişiklikte `--date YYYY-MM-DD --revision <rev>` ile yenile.

## P1 — Release / tag (kullanıcı isterse)

- v1.2.2 release metadata `9c5b30f` üzerinde hosted-verified (release/CI/Pages). Rev 85 commit'i push edilince `release.yml` sadece `project.godot` version değişiminde veya tag push'unda tetiklenir; yeni release/tag ancak kullanıcı açıkça isterse yapılmalı. Mevcut v1.2.2 asset'leri Rev 85 öncesi build'dir.
- `gh` yok; release durumu public API ile doğrulanır:
  `curl -s https://api.github.com/repos/sulincix-other/game-test/actions/runs?per_page=5`
  `curl -s https://api.github.com/repos/sulincix-other/game-test/releases/latest`

## P2 — Skorcard en zayıf kategorileri (öncelik sırası, Rev 85)

1. **#10 Stances, morale & auto-combat behavior — 91 (w2):** defend/retreat/hold derinliği, formasyon/taktik modifier'ları, stance okunabilirlik/manual morale denetimi. (Castle auto-fire + AI backoff/guarded castle landed.)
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

- **Test ağacı:** 20 saf mantık unit suite / 127 test / 8,173 assertion (entegrasyon/scene/E2E yok). Yeni test küçük saf mantık unit suite olarak `tests/unit/` altına; validator/Content data'yı kontrol eder. `docs/TESTING.md` güncel.
- **Grand Castle:** `building.castle` ile aynı `model_key` ve `tier_level=1` → aynı 293-mesh model ve tier-1 banner; HUD adı/altın ikon/inspect/stat farkı var. `NationRegistry.validate_registry` çağrılmıyor; ileride bağlanırsa shared building'in nation-unique unit listelemesi kuralına kapsam gerekir.
- **Network placement ghost:** advisory; rotated bounds/water/mountain/slope örnekler, overlap/cost/prerequisites server-final. Hint string'leri `network_match_hud_glue.gd` + `network_hud_presenter.gd` içinde güncel (standalone `--check-only --script` glue'da `LoadingScreen` autoload çözümü dependency'de hata basıyor, exit 0; full proje parent-validated).
- **AI:** seed101 P2 540 s'de eleniyor; AI duvar kurmuyor, tower-upgrade/Castle upgrade planlamıyor. Balance 5/5 PASS hâlâ AI `request_resign` concession'a dayanıyor (pure elimination değil).
- **Facades:** sadece 2 grandfathered script >1000 satır (world 6,290 WIP / hud 1,162); hygiene 1000-line budget diğer tüm script'ler için geçerli. `docs/CODEBASE_MAP.md` rev85 ile üretildi, `--check` temiz; `docs/TECHNICAL_DESIGN.md` exact-count refresh borcu.
- **Deneyimlenen hata düzeltmeleri:** eski test notları `docs/integration/` arşivinde; aktif suite `docs/TESTING.md`.
- **Yanıt kuralı:** her final raporunda tam 40 satırlık skorcard tablosu + `docs/PROJECT_SCORECARD.md` Rev artırımı + `NEXT_TODO.md` + `LEAD_CHECKLIST.md` güncelle; validator + hijyen en sonda; commit explicit path + push master (alt ajanlar commit/push etmez). Rev 85: 40 satır, weighted **96.36**, snapshot **96.4**.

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
