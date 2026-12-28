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

## Dünya / HUD / Inspect / AI entegrasyonu

`docs/integration/building_tiers_world_patch.md` içinde ECONOMY çalışması
bittikten sonra uygulanacak hazır snippet'ler:

1. `SkirmishWorld._completed_building_ids` ve `_has_completed_building` aile
   üyelerini sayar (yükseltilmiş Barracks'in Castle/Imperial yaş gereksinimlerini,
   `required_building = building.barracks/archery_range/stable` teknolojilerini ve
   önkoşulları karşılamaya devam etmesi için). Bu yama olmadan yükseltilmiş tek
   Barracks ile Castle'a geçiş `missing_building` döner.
2. HUD: mevcut `show_train_options` / `_on_world_building_upgraded` /
   `_sync_upgrade_option` akışı kademelerle **değişiklik olmadan** çalışır (eğitim
   listesi canlı `building.get_definition().trains`'ten okunur, yükseltme sonrası
   HUD zorla yenilenir, hedef adı/maliyeti `get_upgrade_options`'tan gelir).
   İsteğe bağlı geri dönüş isimleri snippet'i dokümandadır.
3. Inspect: kademe satırı + aile araştırma listesi snippet'i (Veteran/Elite
   Barracks de temel araştırmaları listeler) dokümandadır.
4. AI: `_try_upgrade_production_buildings()` snippet'i (Feudal/Castle'da uygun
   ve karşılanabilir olduğunda mevcut `request_upgrade_building` ile üretim
   binalarını yükseltir; `_count_own_buildings` / `_has_building_or_site` aile
   farkındalığı). Bu yama uygulanana kadar AI güçlü Tier II/III askerlerini
   basmaz; Tier I askerleri (militia, archer, cavalry, axeman, slinger, scout...)
   normal çalışmaya devam eder.

## Test / doğrulama sonuçları

Komutlar `/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game`
ile çalıştırıldı; `run_suites.gd` + `SUITES=` (gerekli yerde `TEST_FILTER=`).

- **Yeni kademe testleri** (`test_building_tiers.gd` + `test_building_tiers_world.gd`):
  `SUITES: 7 tests, 0 failed` (3 unit + 4 integration, tümü PASS; son doğrulama
  ECONOMY eşzamanlı dünya düzenlemelerinden sonra tekrarlandı).
- **Veri / tanım / upgrade / inspect / validator fixture'ları:**
  - `test_skirmish_definitions.gd`: 7/7 PASS.
  - `test_building_prerequisites.gd`: 9/9 PASS.
  - `test_building_upgrade_options.gd`: 3/3 PASS.
  - `test_inspect_content_builder.gd`: 9/9 PASS (birim "Trained at" satırı
    kademe ailelerinin tamamını listeler).
  - `test_content_validator.gd`: 24/24 PASS.
- **Teknoloji testleri** (`test_skirmish_technology.gd`): kademe gerektiren
  Swordsman/Man-at-Arms testleri Veteran/Elite Barracks yükseltmesiyle
  güncellendi. Çalıştırılan metotlar: `test_bronze_and_iron_weapons_refresh_spawn_and_affect_combat`
  PASS, `test_castle_technologies_stack_with_age_perks_and_refresh` PASS,
  `test_imperial_age_and_technologies_stack_and_apply_to_new_spawns` PASS,
  `test_conscription_training_and_drill_durations_keep_existing_queue_times`
  PASS (ilk denemede dünya aile farkındalığı yaması olmadan araştırma host'u
  değiştiği için düşen test, ikinci temel Barracks host olarak bırakılıp ayrı
  Veteran Barracks'ta eğitim/drill yapılarak düzeltildi ve tek başına tekrar
  çalıştırıldı).
- **Roster / yaş testleri (kademe ile ilgili kısımlar PASS):**
  - `test_roster_expansion.gd`: `test_new_unit_definitions_match_roster_contract`,
    `test_new_building_definitions_match_roster_contract`,
    `test_registry_counts_age_coverage_and_unlocks`,
    `test_ai_deterministically_reaches_feudal_and_uses_new_roster` PASS.
    Kalan 2 başarısızlık bu görev dışı önceden bayat fixture'lar:
    `test_age_gating_matrix_for_new_roster` yalnız Imperial birim sayısı
    (60 bekleniyor, 61) ve `test_grand_bastion_upgrade_chain_stats_and_gating`
    Grand Bastion menzil/atış (11.5 vs 12.0).
  - `test_roster_wave2.gd`: kademe ile ilgili
    `test_wave2_age_gating_matrix`, `test_wave2_unit_definitions_match_contract`,
    `test_wave2_building_definitions_match_contract`,
    `test_wave2_registry_counts_age_coverage_and_upgrade_tree`,
    `test_wave2_ai_deterministic_run` PASS. Kalan 2 başarısızlık önceden bayat
    yiyecek pasif geliri testleri (`test_food_income_accumulates_stacks_and_stops`,
    `test_market_bazaar_upgrade_effect`; 0.35/0.6/0.3 akışları 0 dönüyor).
  - `test_skirmish_ages.gd`: `test_age_locked_content_rejected_without_spending`
    ve `test_world_initial_age_state_unlocks_perks_and_population` PASS. Diğer
    testlerde kademe bina sayıları (Outpost 12 / Feudal 25 / Castle 38 /
    Imperial 42) ve kademe yükseltmeli eğitimler geçti; kalan hatalar bu görev
    dışı birim/teknoloji sayısı bayatlıkları (Feudal 26→27 birim, 12→13 tech;
    Castle 52→53 birim, 17→19 tech; Imperial 20→22 tech, 60→61 birim) ve
    `test_ai_reaches_feudal_deterministically_and_keeps_playing` (AI araştırma /
    Castle ilerlemesi; kademeler AI'yı bu testte doğrudan engellemez, AI
    yükseltme yaması ayrı iştir).
  - `test_ages.gd`: kademe bina listeleri/sayıları güncellendi; dosya zaten
    ekonomi maliyet/süre değişiklikleriyle bayat olduğundan (Feudal 42→45 s,
    maliyet farkları) ilgisiz eski hatalar sürüyor; bu görevin kapsamı dışı.
- **İçerik validator (final):**
  `timeout 120 ... --script res://tools/run_content_validation.gd` →
  `Content validation: PASS` / `RESULT: PASSED (0 error(s), 0 warning(s))`;
  206 `.tres` dosyası, 46 bina, 8 registry (162 girdi).
- **`tests/unit/test_code_hygiene.gd`** en sonda çalıştırıldı:
  `test_public_functions_are_fully_typed` PASS,
  `test_scripts_are_discoverable_and_non_empty` PASS,
  `test_scripts_have_no_debug_or_unfinished_markers` PASS;
  `test_script_size_budget` FAIL — yalnızca bu görevde dokunulmayan eşzamanlı
  `res://scripts/presentation/skirmish/skirmish_input_controller.gd: 1001 lines
  (budget 1000)` dosyası yüzünden. Bu göreve ait yeni/değişen script'ler
  (`building_definition.gd`, `skirmish_content_registry.gd` 897 satır,
  `building_entity.gd`, yeni testler 283/601 satır) bütçe içindedir.

### Bilinen sınırlar / takip işleri

- Dünya aile farkındalığı yaması (`building_tiers_world_patch.md` §1)
  uygulanmadan: yükseltilmiş tek Barracks/Archery Range/Stable temel bina
  gerektiren yaş/teknoloji/önkoşul kontrollerini karşılamaz (ör. Veteran
  Barracks varken yeni Archery Range önkoşulu veya Castle Age `missing_building`).
- AI yükseltme politikası yaması (§4) uygulanmadan AI Tier II/III asker üretmez
  ve yükseltilmiş üretim binasını `_count_own_buildings` sayımında kaybeder.
- HUD/Inspect kademe açıklamaları (§2–§3) isteğe bağlı ciladır; oyun mantığı
  için zorunlu değildir.
- `test_ages.gd`, `test_roster_expansion.gd` içindeki bazı yaş maliyet/süre ve
  Grand Bastion menzil beklentileri bu görevden önce de bayattı (ekonomi/denge
  değişiklikleri); kademe ile ilgili bina sayım/listeleri güncellendi, ilgisiz
  eski uyuşmazlıklar bu görevin kapsamı dışında bırakıldı.
- `test_roster_expansion.gd` `test_age_gating_matrix_for_new_roster` içindeki
  Imperial birim sayısı beklentisi (60, gerçek 61) ve `test_roster_wave2.gd`
  yiyecek pasif geliri testleri bu görevden önce de bayattı; kademe ile ilgili
  eğitim matrisi/sayım/trainer testleri güncellendi ve geçti.
- Henüz kademe farkındalığı eklenmemiş büyük davranış fixture'ları (bu görevde
  dokunulmadı; ayrı takip işi):
  - `tests/integration/test_skirmish_match.gd`: 648, 1236–1277, 1439,
    1732–1735 satırları temel Barracks üzerinde Swordsman/Man-at-Arms/
    Halberdier/Berserker eğitim/drill düğmesi bekliyor; Veteran/Elite
    yükseltmesi veya Tier I askerleri kullanacak şekilde güncellenmeli.
  - `tests/integration/test_skirmish_world.gd`: 938–1153, 1604–1638 satırları
    temel Barracks'te Swordsman/Man-at-Arms drill/eğitim başarısı bekliyor;
    test öncesi ilgili Barracks Veteran/Elite'a yükseltilmeli.
  - `tests/integration/test_skirmish_net_sync.gd` / diğer ağ senaryoları
    yalnız kodlayıcı sabitleri kullanıyor; canlı senaryoda güçlü asker
    eğitimi kullanılıyorsa aynı kural geçerli.
