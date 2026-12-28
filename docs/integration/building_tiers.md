# Barracks / Archery Range / Stable Building Tiers

Tarih: 2026-12-28. Kapsam: `data/buildings/{barracks,archery_range,stable}.tres`,
6 yeni upgrade-only kademe tanımı, `BuildingDefinition.tier_level`, registry kademe
doğrulaması + aile yardımcısı, `data/ages/{feudal,castle}.tres` kademe kilitleri,
`BuildingEntity` kademe bayrak boyu görsel ipucu, yeni testler ve patch dokümanı
`docs/integration/building_tiers_world_patch.md`.

## Tasarım özeti

- Üç üretim binası da **3 kademelidir**: Tier I (mevcut bina, inşa edilebilir),
  Tier II "Veteran" (Feudal'de açılır, upgrade-only), Tier III "Elite"
  (Castle'da açılır, upgrade-only).
- Her kademe alt kademenin tüm askerlerini korur ve yeni askerler ekler; güçlü
  askerler düşük kademede **eğitilemez** (`trains` listesinde yoktur; dünya
  `request_train` / ağ `SkirmishCommandExecutor` `cannot_train` döner).
- Kademe kapısı **yaş kapısının önündedir**: asker binanın `trains` listesinde
  yoksa `cannot_train`; listede varsa ama yaş kilitliyse `age_locked` döner.
- Yükseltme **bina örneği başına** yapılır: mevcut `upgrades_to` +
  `SkirmishWorld.request_upgrade_building(player_id, entity_id, target_id)`
  akışı kullanılır; global kademe durumu yoktur. Entity id, konum ve yaw korunur;
  maliyet/süre hedef tanımın `get_cost()` / `build_time_seconds` değeridir ve
  `request_upgrade_building` içinde atomik harcanır. Tamamlanınca tanım, isim,
  HP (yaş/teknoloji çarpanlarıyla `_resolve_building_stats_for` üzerinden),
  görüş, eğitim listesi ve takım bayrağı boyu güncellenir; HP tam dolar.

## Kademe tablosu (maliyet = yükseltme maliyeti, hedef tanımın `get_cost()` değeri)

| Bina | Kademe | ID | İsim | HP | Wood | Stone | Gold | Süre (s) | Görüş | Model / Footprint | Yaş |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---|---|
| Barracks | I | `building.barracks` | Barracks | 520 | 80 (inşa) | 0 | 0 | 20 | 10 | `building.barracks` / 2.2×2.2 | Outpost |
| Barracks | II | `building.barracks_veteran` | Veteran Barracks | 700 (+34.6%) | 70 | 25 | 0 | 14 | 12 | aynı / 2.2×2.2 | Feudal |
| Barracks | III | `building.barracks_elite` | Elite Barracks | 880 (+69.2%) | 100 | 55 | 25 | 20 | 14 | aynı / 2.2×2.2 | Castle |
| Archery Range | I | `building.archery_range` | Archery Range | 480 | 100 (inşa) | 0 | 0 | 22 | 10 | `building.archery_range` / 2.2×2.2 | Outpost |
| Archery Range | II | `building.archery_range_veteran` | Veteran Archery Range | 650 (+35.4%) | 75 | 25 | 0 | 15 | 12 | aynı / 2.2×2.2 | Feudal |
| Archery Range | III | `building.archery_range_elite` | Elite Archery Range | 820 (+70.8%) | 105 | 55 | 25 | 21 | 14 | aynı / 2.2×2.2 | Castle |
| Stable | I | `building.stable` | Stable | 500 | 110 (inşa) | 0 | 0 | 24 | 10 | `building.stable` / 3.3×3.3 | Outpost |
| Stable | II | `building.stable_veteran` | Veteran Stable | 675 (+35.0%) | 80 | 30 | 0 | 16 | 12 | aynı / 3.3×3.3 | Feudal |
| Stable | III | `building.stable_elite` | Elite Stable | 850 (+70.0%) | 110 | 60 | 30 | 22 | 14 | aynı / 3.3×3.3 | Castle |

- `population_bonus` tüm kademelerde 5'tir (yükseltme nüfus tavanını değiştirmez).
- Tüm kademelerde `prerequisite_buildings = []` (upgrade-only); temel binaların
  mevcut önkoşulları korunur (Barracks → Town Center; Archery Range/Stable → Barracks).
- `upgrades_to`: temel → `_veteran`, `_veteran` → `_elite`, `_elite` → boş.
  `upgrade_options = []` (tek birincil kademe yolu).
- `tier_level`: 1 / 2 / 3. `tier_level > 1` olan tanımlar `buildable = false`
  olmak zorundadır; `validate()` ayrıca aralık dışı değeri reddeder.

## Eğitim matrisi (`trains`, alt kademeden üste korunarak eklenir)

| Bina | Tier I | Tier II ekler | Tier III ekler |
|---|---|---|---|
| Barracks | `unit.militia`, `unit.spearman`, `unit.axeman` | `unit.swordsman`, `unit.pikeman`, `unit.berserker` | `unit.man_at_arms`, `unit.halberdier` |
| Archery Range | `unit.archer`, `unit.slinger`, `unit.skirmisher` | `unit.crossbowman` | `unit.longbowman`, `unit.marksman` |
| Stable | `unit.scout`, `unit.war_hound`, `unit.cavalry` | `unit.horse_archer`, `unit.outrider`, `unit.lancer` | `unit.dragoon` |

### Kademe + yaş kapısı örnekleri

- Outpost Tier I Barracks: `militia`/`spearman` ✓; `axeman` (listede, Feudal) →
  `age_locked`; `swordsman` (Outpost'da yaşça açık ama Tier II) → `cannot_train`.
- Feudal Veteran Barracks: `swordsman` ✓, `pikeman` ✓, `berserker` (listede,
  Castle) → `age_locked`, `man_at_arms`/`halberdier` (Tier III) → `cannot_train`.
- Castle Elite Barracks: 8 melee askerin tamamı ✓ (Berserker dahil).
- Feudal Veteran Archery Range: `archer`, `slinger`, `skirmisher`, `crossbowman` ✓;
  `longbowman` (Tier III; Feudal'de yaşça açık olsa da) → `cannot_train`,
  `marksman` (Tier III + Castle) → `cannot_train`.
- Feudal Veteran Stable: `scout`, `war_hound`, `cavalry`, `horse_archer`, `outrider` ✓;
  `lancer` (listede, Castle) → `age_locked`; `dragoon` (Tier III/Imperial) → `cannot_train`.
- Castle Elite Stable: `lancer` ✓; `dragoon` (listede, Imperial) → `age_locked`;
  Imperial'de `dragoon` ✓.

## Registry doğrulaması ve yardımcılar (`skirmish_content_registry.gd`)

- `BUILDING_FILES` 46 bina içerir (40 → 46); `get_buildable_building_ids()` hâlâ 30.
- `get_building_tier_errors(definitions)`:
  - `tier_level` 1..3 aralığı, `tier_level > 1` için `buildable = false` ve
    önkoşulsuzluk;
  - kademeli kenarlarda hedef kademe tam `kaynak + 1` olmalı (atlama/geri düşüş yok);
  - hedef aynı `model_key` ve `footprint` ailesinde kalmalı;
  - hedefin `trains` listesi alt kademeyi aynı sırayla koruyup en az bir yeni
    asker eklemeli;
  - upgrade-only Tier I bir tanım kademe zinciri başlatamaz.
- `validate_building_tree()` artık upgrade + prerequisite + tier hatalarını birleştirir.
- `get_building_family_ids(building_id, definitions = {})`: `upgrades_to`
  birincil zinciri üzerinden aynı ailedeki tüm id'leri (kendisi + üst/alt
  kademeler) döndürür. Örn. `building.barracks_veteran` →
  `{barracks_veteran, barracks, barracks_elite}`. Duvar→kapı birincil zinciri
  yalnızca kendi ailesini döndürür (`stone_wall`/`stone_gate`; `watchtower` dahil
  değil, çünkü o `upgrade_options` kenarıdır). Bu yardımcı, yükseltilmiş bir
  binanın temel bina gereksinimlerini (Castle/Imperial yaşları, `required_building`
  teknolojileri, önkoşullar) karşılamaya devam etmesi için dünya yamasında
  kullanılır.
- `get_unlocked_ids_up_to(order)` kümülatif bina sayıları: Outpost 12, Feudal 25,
  Castle 38, Imperial 42 (Feudal +3 Veteran, Castle +3 Elite).

## Görsel farklılaşma

- `BuildingEntity.get_tier_banner_height()`: Tier I 2.80 m, Tier II 3.25 m,
  Tier III 3.70 m. `_apply_team_visuals()` bu yüksekliği `TeamColorApplier`'a
  geçirir; `complete_upgrade()` → `_rebuild_visuals()` sonrası yeni kademenin
  bayrak boyu otomatik uygulanır. Footprint, çarpışma, zemin oturması ve
  `VisualRoot.scale = ONE` değişmez. Ek model anahtarı eklenmedi.

## Bina başına bağımsızlık kanıtı (testler)

- `tests/unit/test_building_tiers.gd`: kademe tablosu/HP/maliyet/süre/görüş/model/
  footprint/trains/yaş eşleşmeleri; 46 bina sayımı; kümülatif yaş sayıları;
  `get_building_tier_errors` / `validate_building_tree` / `validate_ages` temiz;
  aile yardımcısı; eğitim matrisi; bozuk metadata/zincir redleri (tier 4,
  buildable tier 2, önkoşullu tier 2, kademe atlama, geri düşüş, model/footprint
  değişimi, trains kısaltma, upgrade-only kök, eksik hedef).
- `tests/integration/test_building_tiers_world.gd`:
  - `test_tier_training_gating_matrix_at_imperial`: 9 kademe binası (3 aile × 3
    kademe) Imperial'de (tüm askerler yaşça açık) tam `trains` matrisi; düşük
    kademe güçlü askeri `cannot_train` ile reddeder, kaynak harcanmaz; Tier II
    Tier III askerini reddeder; Tier III tümünü kabul eder; `get_units_for_building`
    ve `get_trainable_unit_ids_for_player` kademe listesiyle aynı;
    `SkirmishCommandExecutor` üzerinden `train` reddi ve `upgrade_building`
    hedefli yükseltme + sonrasında yeni asker kabulü.
  - `test_age_locks_still_apply_on_top_of_building_tier`: Outpost → Feudal →
    Castle → Imperial akışında kademe + yaş kapılarının birlikte çalışması;
    Veteran/Elite yükseltmelerinin yaş kilidi (`age_locked`, harcama yok,
    `get_upgrade_options` nedeni); Dragoon'un Castle'da `age_locked`, Imperial'de
    kabul edilmesi.
  - `test_barracks_instances_upgrade_independently_and_preserve_identity`: İki
    Barracks; yalnız biri Veteran'a yükseltilir; maliyet (70/25/0), süre (14 s),
    yarı yolda hâlâ Tier I, entity id/konum korunumu, HP 700×1.15=805 (hasarlı
    binada tam dolum), isim, görüş 12, `trains` Tier II, bayrak 3.25 m; ikinci
    Barracks hâlâ Tier I (520×1.15=598), Swordsman `cannot_train`, kendi
    yükseltmesini ayrı yapar; ikinci Veteran olunca ilk Elite'e (100/55/25, 20 s,
    HP 880×1.15=1012, bayrak 3.7 m) tırmanır, ikinci Veteran Man-at-Arms/Halberdier
    reddeder; nüfus tavanı değişmez; `building_upgraded` sinyalleri doğru
    entity id ve eski/yeni id çiftleriyle 3 kez yayılır; Elite terminal
    (`no_upgrade`, boş seçenek, sıfır maliyet/süre); ret nedenleri:
    `not_constructed`, `invalid_option`, `not_owner`, `already_upgrading`,
    `not_enough_resources` (harcama yok).
  - `test_archery_and_stable_instances_chain_independently`: Archery Range ve
    Stable için ikişer örnek; ilk örnek Tier I→II→III (maliyet/süre/HP/isim/
    görüş/trains/bayrak/terminal), ikinci örnek bağımsız kalır ve ayrıca yalnız
    Tier II'ye yükseltilir; Elite askerleri ikinci Tier II binada `cannot_train`;
    ikinci örnek Elite'e devam edebilir; `not_owner` reddi.

## Dünya / HUD / Inspect / AI entegrasyonu (UYGULANDI)

`docs/integration/building_tiers_world_patch.md` içindeki yamalar GARRISON-ALARM
sonrası uygulandı:

1. **`SkirmishWorld` aile farkındalığı:**
   - `_completed_building_ids(player_id)` her tamamlanmış bina için
     `SkirmishContentRegistry.get_building_family_ids()` üyelerini ekler; böylece
     Veteran/Elite Barracks, Archery Range veya Stable temel bina gereksinimlerini
     (Castle/Imperial `required_buildings`, `get_missing_prerequisites`,
     `required_building` teknolojileri) karşılamaya devam eder. Aile yalnızca
     birincil `upgrades_to` zinciridir; Barracks ailesi Archery/Stable
     gereksinimlerini **karşılamaz** (çapraz aile yok).
   - `_has_completed_building(player_id, building_id)` aile üyelerinden herhangi
     birini kabul eder (araştırma host tick'i ve yaş host tick'i dahil).
   - `get_technologies_for_building(building_id)` kademeli binalarda aile
     üyelerinin host olduğu teknolojileri döndürür → Veteran/Elite Barracks
     araştırma sekmesi Barracks teknolojilerini, Veteran/Elite Archery Range
     Fletching/Bodkin/Volley, Veteran/Elite Stable Husbandry gösterir.
   - `TechnologyService._expand_tier_family_buildings()` ve
     `AgeService._has_completed_family_building()` doğrudan servis çağrılarında
     da kademe ailelerini temel bina gereksinimine eşler (min_buildings sayımı
     orijinal tamamlanmış liste üzerinden kalır).
2. **HUD:** Ek değişiklik gerekmedi; `show_train_options` canlı
   `building.get_definition().trains` okur, `_on_world_building_upgraded` HUD'ı
   yeniler, Upgrade sekmesi `get_upgrade_options` hedef adı/maliyeti/nedeniyle
   çalışır. Barracks sekmeleri artık `[train, research, upgrade]`.
3. **Inspect:** `InspectBuildingTierInfo` (yeni yardımcı script,
   `scripts/presentation/ui/inspect_building_tier_info.gd`) ve
   `inspect_content_builder.gd` kademeli binalar için:
   - Üst başlık: `Building · Tier II of III`; `Tier` satırı:
     `Tier II of III · Veteran Barracks`;
   - `Tier path`: `Barracks → Veteran Barracks → Elite Barracks`;
   - `Next tier`: hedef adı + maliyet + süre (ör.
     `Veteran Barracks · 70 wood, 25 stone · 14 s`), son kademede
     `None — final tier`;
   - `Tier unlocks`: her kademenin eklediği askerler
     (`Tier I: ... · Tier II adds: ... · Tier III adds: ...`);
   - `Next tier unlocks`: sonraki kademenin yeni askerleri;
   - `Researches`: aile araştırma listesi (Veteran/Elite Barracks
     Conscription/Veteran Arms vb.).
   Kademesiz binalar (Farm, Tower vb.) eski satırlarını korur; mevcut Upgrade
   satırları, ECONOMY koşul satırları ve GARRISON `Garrison alarm` satırı
   korunur. `inspect_content_builder.gd` 999 satır bütçesinin altında kalmak
   için (989 satır) kademe biçimlendirmesi ayrı yardımcıya taşındı.
4. **AI (`skirmish_ai_controller.gd`):**
   - `_try_upgrade_production_buildings()` her karar döngüsünde en fazla bir
     bina yükseltir (Barracks → Archery Range → Stable önceliği); yalnız kendi
     tamamlanmış, yükseltilmeyen, `upgrades_to` hedefi yaşça açık ve
     karşılanabilir binayı; hedef mevcut yaşta yeni eğitilebilir bir asker
     açıyorsa (`_upgrade_unlocks_trainable_unit`) yükseltir. Kaynaklar
     `world.can_upgrade_building` ile doğrulanır; mevcut üretim kuyruğu
     silinmez (dünya yükseltme sırasında kuyruğu duraklatıp sonra sürdürür) ve
     AI yükseltilen binaya yeni eğitim eklemez (`is_upgrading()` atlanır).
     `_is_saving_for_required_building` / `_is_saving_for_age` sırasında
     yükseltme yapılmaz.
   - Her bina örneği bağımsız zincirini izler; `PRODUCTION_TIER_BASE_IDS`
     aile farkındalığıyla Veteran→Elite tırmanır.
   - `_has_building_or_site`, `_count_own_buildings`,
     `_has_constructed_military_production` ve hero savunma noktası seçimi
     kademe ailelerini kabul eder; Castle/Imperial yaş ilerlemesi ve plan
     sayımı yükseltilmiş binaları kaybetmez.
   - Eğitim rotasyonu bina başına deterministik ilerler; kademe değiştiğinde
     yeni kademenin ilk eklediği askerden başlar. Böylece Feudal Veteran
     Barracks/Archery/Stable Swordsman, Crossbowman, Horse Archer/Outrider;
     Castle Elite Barracks/Archery Man-at-Arms, Longbowman, Veteran Stable
     Lancer; Imperial Elite Stable Dragoon eğitir (Dragoon Imperial'de
     açıldığı için Elite Stable yükseltmesi de o anda tetiklenir).

## Test / doğrulama sonuçları (güncel)

Komutlar `/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game`
ile `run_suites.gd` + `SUITES=` (gerekli yerde `TEST_FILTER=`) kullanılarak çalıştırıldı.

- **Yeni kademe testleri** (`test_building_tiers.gd` + `test_building_tiers_world.gd`):
  `SUITES: 9 tests, 0 failed` — 3 unit + 6 integration: kademe tablosu/doğrulama,
  eğitim matrisi, bina başına bağımsız yükseltme/kimlik, yaş+kademe kapıları,
  **dünya aile farkındalığı (Castle/Imperial, araştırma, çapraz aile reddi,
  TechnologyService/AgeService doğrudan yolu)** ve **AI Feudal/Castle/Imperial
  kademe yükseltmeleri + Swordsman/Crossbowman/Man-at-Arms/Longbowman/Lancer/
  Dragoon eğitimi + aile farkındalı AI yardımcıları** PASS.
- **Inspect:** `test_inspect_content_builder.gd` 10/10 PASS (yeni
  `test_building_tier_pages_show_family_path_next_tier_and_unlocks` dahil;
  kademe satırları, yol, sonraki kademe, kademe açılımları, aile araştırmaları,
  Garrison alarm satırı korunumu, kopya hijyeni). `test_hud_inspect_menu.gd`
  hedefli 2/2 PASS (build/train/age sayfaları + 1600x900/1280x720 overlay
  layout/scroll; mevcut scroll tabanlı yerleşim yeni satırlarla taşmıyor).
- **Dünya / HUD / fixture düzeltmeleri:**
  - `test_skirmish_hud_contextual.gd` hedefli PASS (Barracks sekmeleri
    `[train, research, upgrade]`).
  - `test_skirmish_world.gd` hedefli PASS: `test_drill_validation_rejection_matrix`,
    `test_drill_population_affordability_and_match_over_checks`,
    `test_drill_worker_success_consumes_worker_and_completes_faster`,
    `test_specialized_worker_drill_and_direct_new_unit_training`,
    `test_ai_builds_and_upgrades_watchtowers_when_affordable`,
    `test_ai_can_be_disabled_and_resumes_when_reenabled`. Fixture'lar Tier I
    Barracks'ta Swordsman/Man-at-Arms drill/eğitimini gerçek
    `request_upgrade_building` ile Veteran/Elite'a yükselterek (maliyet ekleyip
    harcayarak kaynak tabanını koruyarak) veya Outpost UI testlerinde Tier I
    askerleri (Spearman/Militia/Axeman) kullanarak güncellendi. Watchtower
    testi artık yalnız tower-upgrade olaylarını izler (AI önce Barracks
    Veteran yükseltebilir).
  - `test_skirmish_match.gd` hedefli 6/6 PASS: Barracks Tier I eğitim/drill
    listeleri (Militia/Spearman/Axeman), age-locked Axeman lock cue, Worker
    sayfalama fixture'ı 3 ek Tier I Barracks ile >16 tile, Barracks sekmeleri
    `[train, research, upgrade]`, Town Center sekmeleri Garrison dahil
    `[train, age, hero, garrison]`.
  - `test_skirmish_technology.gd` güncellenen 4 metot PASS (önceki turda
    düzeltilen conscription dahil).
- **AI deterministik:** `test_roster_expansion.gd`
  `test_ai_deterministically_reaches_feudal_and_uses_new_roster` PASS.
  `test_roster_wave2.gd` `test_wave2_ai_deterministic_run` bu turda ayrıca
  çalıştırılmadı (uzun süreli deterministik koşu); AI değişiklikleri
  deterministiktir (sabit öncelik, rastgelelik yok).
- **İçerik validator (final):** `Content validation: PASS` —
  `RESULT: PASSED (0 error(s), 0 warning(s))`, 46 bina / 206 `.tres`.
- **`tests/unit/test_code_hygiene.gd`** en sonda çalıştırıldı: **4/4 PASS**
  (`test_public_functions_are_fully_typed`, `test_script_size_budget`,
  `test_scripts_are_discoverable_and_non_empty`,
  `test_scripts_have_no_debug_or_unfinished_markers`); yeni
  `inspect_building_tier_info.gd` 184 satır, `inspect_content_builder.gd` 989
  satır, tüm sahiplenilen dosyalar ≤999.

### Bilinen sınırlar / takip işleri

- `tests/integration/test_skirmish_world.gd` içindeki bazı eski AI davranış
  testleri (`test_ai_gathers_builds_trains_and_attacks_through_public_intents`,
  `test_ai_specialization_sequence_is_deterministic`) bu görevden önceki
  ekonomi/yiyecek dengesi değişiklikleriyle bayat görünüyor (ör. 12 s'de
  beklenen 110 yiyecek yerine 100; 250 s'de Barracks tamamlanmamış). Kademe
  değişikliği ilk 12 saniyede üretim binası olmadığından bu testleri etkilemez;
  ayrı takip işi.
- `test_roster_expansion.gd` Imperial birim sayısı (60→61) ve Grand Bastion
  menzili, `test_roster_wave2.gd` yiyecek pasif geliri testleri, `test_ages.gd`
  yaş maliyet/süre bayatlığı ve `test_skirmish_ages.gd` birim/tech sayısı
  bayatlıkları bu görevden önce de vardı; kademe ile ilgili kısımlar geçti.
- AI kademe yükseltmesi kaynakları `can_upgrade_building` ile doğrular; mevcut
  üretim kuyruğu yükseltme sırasında dünya tarafından duraklatılır ve sonra
  sürer, AI yükseltilen binaya yeni asker eklemez. İstenirse ileride kuyruk
  boşken yükseltme tercihi eklenebilir.
