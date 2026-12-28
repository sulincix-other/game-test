# AGENTS.md Devir Teslim — Sonraki Ajan İçin Görev Listesi (Rev 73)

**Son commit:** `0f2f166` (origin/master ile senkron, push edildi)
**Sonraki commit hedefi:** Rev 74+
**Skorcard:** Rev 73 — snapshot **95.5 / 100**, ağırlıklı **95.57** (`docs/PROJECT_SCORECARD.md`)
**Çalışma ağacı:** Tracked dosyalar temiz; sadece izlenmeyen `*.uid` dosyaları var (stage etme).
**Ortam:** Godot `/home/a/test/Godot_v4.8-stable_linux.x86_64`; `gh` CLI yok; git remote `origin master` (SSH). Kullanıcı Türkçe konuşur, genelde commit + push ve tam 40 satırlık skorcard tablosu bekler; gereksiz soru sorma.

> Önce `AGENTS.md` §0.2 hızlı çalışma protokolünü oku. Testlerde yalnızca hedefli suite/`TEST_FILTER` çalıştır; hata veren metodu tek başına tekrar dene; en sonda validator + hijyen çalıştır.

## P0 — Release / tag yenileme (kullanıcı açıkça isterse)

Son kullanıcı isteği "sadece gite yolla" olduğu için `v1.0.0` tag/release güncellemesi **tetiklenmedi**. Mevcut durum:
- GitHub release `v1.0.0` hâlâ eski tag hedefi `36221db` üzerinde (assets eski).
- Yeni master commit'leri `0f2f166` dahil release'e girmedi.
- `release.yml` tag push `v*` olayında Linux client/server, Windows exe, Web zip, Android debug APK, `SHA256SUMS`, `RELEASE_ASSETS_SHA256SUMS`, `BUILD_INFO.txt` üretir; mevcut release'i `gh release upload --clobber` + `gh release edit --latest` ile günceller ve Linux paketli smoke çalıştırır.
- Yerel makinede `gh` yok; release tetiklemek için:
  `git tag -f v1.0.0 HEAD && git push -f origin v1.0.0`
  (Kullanıcı onayı/isteği olmadan force-tag yapma.)
- Tetiklendikten sonra public API ile doğrula:
  `curl -s https://api.github.com/repos/sulincix-other/game-test/actions/runs?per_page=5`
  `curl -s https://api.github.com/repos/sulincix-other/game-test/releases/latest`
  Release asset'lerinin `BUILD_INFO.txt` commit'ini yeni HEAD ile karşılaştır; workflow başarısızsa logu incele, dokümanlara gerçek sonucu yaz (`docs/integration/github_release_pages.md`, `docs/KNOWN_LIMITATIONS.md`, `LEAD_CHECKLIST.md`, scorecard #40).

## P1 — Harita dalgası uzun suite doğrulaması

`0f2f166` ile giren AoE2 Arabia kaynak yoğunluğu dalgası için önceki uzun taramalar 300s timeout'ta tamamlanamadan kesildi. Bunları **ayrı ayrı** (veya arka planda 600–1200s timeout ile) çalıştır, hata veren metodu `TEST_FILTER` ile tekrar dene:

- `tests/unit/test_resource_scarcity.gd` (12 test; map başına kaynak/kümeler/balık)
- `tests/unit/test_map_generation.gd` (çok sayıda seed sweep — uzun)
- `tests/unit/test_multiplayer_map_generation.gd` (çok sayıda preset sweep — uzun)
- `tests/unit/test_map_domain.gd`, `test_map_count_expansion.gd`, `test_map_island_expansion.gd`, `test_tree_chopping.gd`, `test_forests.gd`, `test_backdrop_edge.gd`
- `tests/integration/test_map_preview_metadata.gd`, `test_multiplayer_map_runtime.gd`, `test_seeded_maps.gd`, `test_map_navigation.gd`, `test_resource_variety.gd`, `test_harvest_world.gd`
- `tests/unit/test_environment_visuals.gd`, `test_aoe2_environment.gd`

Bu turda doğrulananlar: `test_release_config` 14/14 PASS; `test_resource_variety::test_food_inventory_signals_train_shortfall_and_drill_discount` PASS; `test_harvest_world::test_parallel_workers_share_one_carcass_and_one_log_pile_without_double_yield` PASS; `test_backdrop_edge::test_hills_rise_smoothly_into_horizon_skirt` PASS (1.6m eşiği); validator PASS; hygiene 4/4 PASS. Diğer uzun suite'lerin tam yeşil olduğunu iddia etme; çalıştırıp doğrula. `test_skirmish_match.gd` Rev 72'de 8 hata veren metodu tek tek düzeltildi; tam suite'i bir kez yeşil kanıt için çalıştırabilirsin (çok uzun değilse).

## P2 — Skorcard en zayıf kategorileri (öncelik sırası)

1. **#38 Architecture, modularity & code quality — 88 (w2):** `skirmish_world.gd`, `skirmish_hud.gd`, `skirmish_match.gd` büyük facade'lar; sorumluluk bazlı yardımcı dosyalara böl (mevcut `*_rules.gd`/`*_sync.gd`/`*_format.gd` desenini kullan), davranışı değiştirmeden taşı; ilgili testleri hedefli çalıştır; `docs/CODEBASE_MAP.md` güncelle.
2. **#10 Stances, morale & auto-combat behavior — 90 (w2):** defend/retreat/hold davranış derinliği, formasyon/taktik modifier'ları, stance okunabilirlik denetimi; server-authoritative kurallar + testler.
3. **#7 Unit roster & counter balance — 92 (w3):** balance freshness gate, archetype bazlı roster kanıtı, pure-elimination politika kararı; balance loop sonuçlarını gerçek çalıştırma ile raporla.
4. **#8 Damage, armor, abilities & combat rules — 92 (w3):** mounted hero +25% vulnerability / ranged +30% landed; morale AI awareness, weather/event modifier'ları, ability/status denetimi.
5. **#17 Objectives, match flow, victory, results & rematch — 92 (w3):** start countdown, live lobby rematch dönüşü, tam network result parity; testlerle kanıtla.
6. **#15 AI economy & age progression — 93 (w3):** AI base spacing 2.2m landed; all-archetype/tech/AI economy doğrulaması, pure-elimination finish. (AI işleri uzun sürebilir; hedefli test/benchmark kullan.)
7. **#5 Repair/cancel/refunds — 93 (w2):** queue strip cancel/clear parity, prerequisite refresh, manual gate control/unit repair residual.
8. **#27 Security — 93 (w2), #28 Multiplayer E2E — 93 (w1):** auth/TLS/IP limitleri, moderation/audit persistence, browser room-join E2E, physical ARM64 cihaz testi, gerçek WAN soak (dış bağımlılıklar; sahte tamamlama yapma).

## P3 — Görsel / UX / içerik cilası (orta öncelik)

- **#13 Siege/fortifications (94):** manuel kapı kontrolü, unit repair, wall/gate/garrison UX derinliği.
- **#14 Naval (97) / #6 Transport (97):** naval balance loop kapsamı, AI deniz lojistiği, çoklu gemi mixed fleet UX.
- **#30 VFX/anim (98):** mounted mesh swap, aimed ground-skill polish, hero ses ipuçları.
- **#20 World (99):** weather/event gameplay+VFX bağlantısı, prop yoğunluk cilası.
- **#31 HUD (99):** hero modunda RTS panelleri, 1280/min-text/contrast son denetimi, yoğun relic blips.
- **#1 Worker economy (97):** kalan worker QoL, farm auto-reseed, balık yield/regrow geri bildirimi.
- **#2 Trade/livestock (96):** farm auto-reseed, overlapping aura stili, livestock pen polish.
- **#4 Production/queue (97):** tıklanabilir production queue strip, RTS zoom'da tier görsel ayrımı, network preview residual.
- **#33 Onboarding (96):** multiplayer onboarding/progressive tips, help copy count resync.
- **#36 Accessibility (94), #35 Audio (94), #32 Menus/Inspect (98):** ekran okuyucu/virtual keyboard, insan ses dinleme passı, manuel klavye/gamepad overlay E2E.

## P4 — Dış / operasyonel engeller (yalnızca gerçekten erişilebilirse)

- Android owner release keystore secrets / fiziksel ARM64 cihaz testi / Play Store AAB yayını (mevcut APK debug-signed test artifact).
- Windows interaktif runtime testi (hosted headless smoke geçmişti; Linux'ta doğrulanamaz).
- TLS/WSS reverse proxy, gerçek WAN 8-seat insan soak, güvenlik denetimi.
- macOS/consoles/storefront kapsam dışı; imza/notarization/installer/auto-updater yok.
- İnsan ses dinleme ve tam erişilebilirlik denetimi.

## P5 — Bilinen test/doc borçları ve tuzaklar

- **Untracked `.uid` dosyaları:** stage etme; yeni script/resource eklerken `.gd`/`.tres` açıkça stage et.
- **Harita suite'leri çok yavaş:** `test_map_generation` / `test_multiplayer_map_generation` / `test_resource_scarcity` tek komutta 300s'de bitmeyebilir; ayrı/arka plan + uzun timeout kullan. Çıktıyı döngüde poll etme; tamamlanınca tek oku.
- **One-worker-per-tree:** `request_gather` ağaçta sadece en yakın/atanmış işçiyi seçer; diğerleri reddedilir; kütük yığını/leş paylaşılabilir. Test yazarken buna dikkat.
- **Worker-only drill:** asker/mercenary/gemi hedefleri `cannot_train`; HUD'da asker drill tile'ı yok; Worker sekmeleri `Build + Worker + Plant`; uzmanlaşmış işçide boş Worker bölümü gizlenir.
- **CommandMenu band:** panel stylebox content margin 0 (aksi hâlde 1px border menüyü 2px taşırır); 1600×900'de menü 1350×216, x=230..1580, top=664.
- **Balık:** `SUBMERGE_DEPTH=0.56`; resource + network visual root'a uygulanır; tam döngüde su yüzeyinin altında kalmalı; Fish testleri 7/7 hedefli.
- **Hero sky:** `HeroViewSceneProfile` golden-hour sky + 24–46m fog; `MapEdgeVoid` hide/restore.
- **Deneyimlenen hata düzeltmeleri:** `test_backdrop_edge` eşiği 1.6; `test_skirmish_match` Rev 72'de güncellendi; `test_forests` cleanup beklentisi; map wave testleri `0f2f166` içinde.
- **Yanıt kuralı:** her final raporunda tam 40 satırlık skorcard tablosu + `docs/PROJECT_SCORECARD.md` Rev artırımı + `NEXT_TODO.md` + `LEAD_CHECKLIST.md` güncelle; validator + hijyen en sonda; commit explicit path + push master (alt ajanlar commit/push etmez).

## Hızlı komut özeti

```bash
# hedefli test
SUITES="res://tests/unit/test_x.gd" timeout 240 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
# tek hatalı metot
SUITES="res://tests/unit/test_x.gd" TEST_FILTER="test_method" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
# class cache (yeni class_name sonrası bir kez)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --editor --quit
# validator + hijyen (en sonda)
timeout 120 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tools/run_content_validation.gd
SUITES="res://tests/unit/test_code_hygiene.gd" timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
# commit + push (explicit paths)
git add path1 path2 && git diff --cached --check && git commit -m "..." && git push origin master
```
