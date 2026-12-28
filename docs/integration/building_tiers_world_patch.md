# Building Tiers — World / HUD / Inspect / AI Patch Snippets

**DURUM: UYGULANDI (GARRISON-ALARM sonrası).** Bu dosya, `docs/integration/building_tiers.md`
kapsamındaki kademe sistemi için hazırlanan ve artık uygulanmış entegrasyon
snippet'lerini tarihsel referans olarak içerir. Kademe verisi, `BuildingDefinition.tier_level`, registry
doğrulaması, `get_building_family_ids()`, bina görseli ve testler zaten
uygulanmıştır; bu dosya yalnızca eşzamanlı sahiplenilmiş dosyalara dokunacak
yamaları tarif eder.

---

## 1. `SkirmishWorld` — yükseltilmiş kademe temel bina gereksinimlerini karşılar (ZORUNLU)

Dosya: `scripts/application/services/skirmish_world.gd`

**Sorun:** Yükseltme, binanın tanımını `building.barracks` →
`building.barracks_veteran` → `building.barracks_elite` olarak değiştirir.
`_completed_building_ids()` yalnızca güncel tanım id'sini döndürdüğü için
Veteran/Elite Barracks varken:

- Castle Age `required_buildings = [building.barracks, building.blacksmith]`
  ve Imperial Age `required_buildings = [building.barracks, building.blacksmith,
  building.workshop]` → `missing_building`,
- `required_building = building.barracks` olan teknolojiler (`tech.arms_mastery`,
  `tech.conscription`, `tech.imperial_guard`, `tech.veteran_arms`) →
  `missing_building`,
- `building.archery_range` / `building.stable` önkoşullu yeni binalar →
  `missing_prerequisite`
  döner. Aynı sorun `get_technologies_for_building()`'in seçili Veteran/Elite
  binada araştırma listesini boş göstermesine de yol açar.

### 1a. `_completed_building_ids` ve `_has_completed_building` (satır ~4355)

Mevcut iki fonksiyonu şu gövdelerle değiştirin:

```gdscript
## Ids of the player's alive, constructed buildings plus every primary-tier
## family member (get_building_family_ids), so an upgraded Barracks/Archery
## Range/Stable keeps satisfying base-building requirements.
func _completed_building_ids(player_id: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for building: BuildingEntity in get_buildings(player_id):
		if building.is_constructed() and building.definition != null:
			for family_id: StringName in SkirmishContentRegistry.get_building_family_ids(building.definition.building_id):
				if not ids.has(family_id):
					ids.append(family_id)
	return ids


## True when [param player_id] owns an alive, constructed [param building_id]
## or any tier in its primary upgrade family.
func _has_completed_building(player_id: int, building_id: StringName) -> bool:
	if String(building_id).strip_edges().is_empty():
		return true
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	for building: BuildingEntity in get_buildings(player_id):
		if (
			building.is_constructed()
			and building.definition != null
			and family.has(building.definition.building_id)
		):
			return true
	return false
```

`get_missing_prerequisites`, `can_research`, `request_research`,
`can_advance_age`, `request_advance_age` ve `_age_error_message` aynı
`_completed_building_ids()` fonksiyonunu kullandığı için otomatik düzelir.
`get_building_family_ids` yalnızca birincil `upgrades_to` zincirini izler;
duvar→kule `upgrade_options` dönüşümleri aileye karışmaz.

### 1b. `get_technologies_for_building` (satır ~2441)

```gdscript
func get_technologies_for_building(building_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	if String(building_id).strip_edges().is_empty():
		return result
	var family_ids: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	for tech_id: StringName in get_technology_ids():
		var definition: TechnologyDefinition = get_technology_definition(tech_id)
		if definition != null and family_ids.has(definition.required_building):
			result.append(tech_id)
	result.sort_custom(func(a: StringName, b: StringName) -> bool:
		# ... mevcut sıralama gövdesi aynen kalır ...
		return String(a) < String(b)
	)
	return result
```

**Kademe yükseltme tick'i, maliyet, süre, sahiplik, görünürlük, nüfus ve HP
mantığında başka dünya değişikliği gerekmez:** `request_upgrade_building`,
`can_upgrade_building_to`, `get_upgrade_options`, `_tick_upgrades` ve
`_resolve_building_stats_for` zaten kademe hedef tanımıyla çalışır; hedefin
Feudal/Castle yaş kilidi `data/ages/*.tres` `unlocked_buildings` listelerine
eklenen `*_veteran` / `*_elite` id'leriyle `is_building_unlocked` üzerinden
doğrulanır.

---

## 2. HUD — değişiklik gerekmez (isteğe bağlı geri dönüş isimleri)

Dosya: `scripts/presentation/skirmish/skirmish_hud.gd` / `skirmish_hud_format.gd`

Mevcut akış kademelerle çalışır:

- `show_train_options(building)` eğitim listesini canlı
  `building.get_definition().trains` üzerinden okur → Tier I binada yalnız Tier I
  askerleri listelenir, yükseltme tamamlanınca yeni tanımın tüm askerleri gelir.
- `_on_world_building_upgraded` → `_refresh_hud(true)` →
  `_sync_train_panel(true)` eğitim panelini zorla yeniler.
- `_sync_upgrade_option` / `_fetch_world_upgrade_options` hedef adını, maliyeti,
  süreyi ve nedeni `world.get_upgrade_options(entity_id, player_id)`'den alır;
  "Upgrade → Veteran Barracks (70 wood, 25 stone)" ve `age_locked` /
  `not_enough_resources` / `no_upgrade` metinleri hazır gelir.
- `_building_display_name` önce `get_building_definition(id).display_name`
  değerini okur; bu nedenle "Veteran Barracks" / "Elite Barracks" doğru görünür.

İsteğe bağlı (world tanımı yoksa geri dönüş için)
`scripts/presentation/skirmish/skirmish_hud_format.gd`
`BUILDING_DISPLAY_NAMES` sözlüğüne ekleyin:

```gdscript
	&"building.barracks_veteran": "Veteran Barracks",
	&"building.barracks_elite": "Elite Barracks",
	&"building.archery_range_veteran": "Veteran Archery Range",
	&"building.archery_range_elite": "Elite Archery Range",
	&"building.stable_veteran": "Veteran Stable",
	&"building.stable_elite": "Elite Stable",
```

---

## 3. Inspect — kademe satırı + aile araştırmaları

Dosya: `scripts/presentation/ui/inspect_content_builder.gd`

### 3a. `_building_research_names` (satır ~463)

Veteran/Elite Barracks de temel binanın araştırmalarını listelesin:

```gdscript
static func _building_research_names(building_id: StringName) -> Array[String]:
	var names: Array[String] = []
	var family_ids: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	for tech_id: StringName in SkirmishContentRegistry.get_technology_ids():
		var tech: TechnologyDefinition = SkirmishContentRegistry.get_technology_definition(tech_id)
		if tech != null and family_ids.has(tech.required_building):
			names.append(InspectContentFormat.tech_name(tech_id))
	return names
```

### 3b. `_build_building` construction satırları (satır ~540)

`_row("Age", ...)` satırından hemen önce kademe satırını ekleyin:

```gdscript
	var tier_row_text: String = "Tier %d" % definition.tier_level
	if definition.tier_level > 1:
		tier_row_text += " (upgrade-only)"
	elif not definition.get_upgrade_target_ids().is_empty():
		var next_tier_id: StringName = definition.get_upgrade_target_ids()[0]
		tier_row_text += " (upgrades to %s)" % InspectContentFormat.building_name(next_tier_id)
	build_rows.append(_row("Tier", tier_row_text))
```

Alt başlık isteğe bağlı:

```gdscript
	var subtitle: String = "Building · %s" % ("Buildable" if definition.buildable else "Upgrade only")
	if definition.tier_level > 1:
		subtitle = "Building · Tier %d upgrade" % definition.tier_level
```

Not: `test_inspect_content_builder.gd` şu an birim sayfasındaki "Trained at"
satırının kademe ailelerinin tamamını ("Archery Range, Veteran Archery Range,
Elite Archery Range") listelemesini bekler; bu davranış korunur. Yalnız temel
bina adını göstermek isterseniz `_train_host_names` içinde aile üyelerini
temel id'ye indirgeyip tekilleştirin ve testi buna göre güncelleyin.

---

## 4. AI — üretim binalarını kademelendirme (ECONOMY sonrası önerilir)

Dosya: `scripts/ai/skirmish_ai_controller.gd`

AI eğitim döngüsü `building.definition.trains` listesini canlı okuduğu için
yükseltme sonrası yeni askerleri otomatik görür; ancak kendiliğinden yükseltme
yapmadığından Tier II/III askerlerini (Swordsman, Pikeman, Crossbowman,
Horse Archer, Outrider, Lancer, Man-at-Arms, Longbowman, Marksman, Dragoon...)
basamaz. Aşağıdaki ekleme mevcut `_try_upgrade_economy_buildings` desenini
yeniden kullanır.

### 4a. Sabitler (üstteki sabit bloğuna ekleyin)

```gdscript
## Tiered production buildings the AI upgrades in place when the next tier is
## age-unlocked and affordable (uses existing request_upgrade_building intents).
const PRODUCTION_TIER_BUILDING_IDS: Array[StringName] = [
	&"building.barracks", &"building.archery_range", &"building.stable",
]
```

### 4b. Yeni fonksiyon (`_try_upgrade_economy_buildings` yanına ekleyin)

```gdscript
## Upgrades one constructed production building to its next tier when the
## target is unlocked and affordable. Returns true when an upgrade started.
func _try_upgrade_production_buildings() -> bool:
	for building: BuildingEntity in _world.get_buildings(_player_id):
		if not building.is_alive() or not building.is_constructed():
			continue
		if building.definition == null or building.is_upgrading():
			continue
		if not PRODUCTION_TIER_BUILDING_IDS.has(building.definition.building_id):
			continue
		if building.definition.get_upgrade_target_ids().is_empty():
			continue
		var check: Dictionary = _world.can_upgrade_building(_player_id, building.entity_id)
		if not bool(check.get("ok", false)):
			continue
		var result: Dictionary = _world.request_upgrade_building(_player_id, building.entity_id)
		if bool(result.get("ok", false)):
			return true
	return false
```

### 4c. `_run_economy_step()` kancası (satır ~297–322)

Mevcut blok:

```gdscript
	_try_start_construction()
	var saving_required: bool = _is_saving_for_required_building()
	if not saving_required:
		_try_research()
	# Units/workers keep training while banking for a required building: its
	# internal holding logic stops extra fighters once a small guard exists.
	_try_train_units()
	if not saving_required:
		_try_train_ships()
		_try_fortifications()
		_try_upgrade_economy_buildings()
```

Şu şekilde değiştirin (yükseltme, eğitimden önce ve yalnız zorunlu bina/yaş
birikimi yokken):

```gdscript
	_try_start_construction()
	var saving_required: bool = _is_saving_for_required_building()
	if not saving_required:
		_try_research()
		_try_upgrade_production_buildings()
	# Units/workers keep training while banking for a required building: its
	# internal holding logic stops extra fighters once a small guard exists.
	_try_train_units()
	if not saving_required:
		_try_train_ships()
		_try_fortifications()
		_try_upgrade_economy_buildings()
```

`can_upgrade_building` yaş kilidini, sahipliği, inşaat durumunu, devam eden
yükseltmeyi ve maliyeti doğrular; Feudal'de Veteran, Castle'da Elite hedefleri
`unlocked_buildings` sayesinde açıktır.

### 4d. Aile farkındalığı (yükseltilmiş binayı kaybetmemek için)

`_has_building_or_site` (satır ~444):

```gdscript
func _has_building_or_site(building_id: StringName) -> bool:
	var family: Array[StringName] = SkirmishContentRegistry.get_building_family_ids(building_id)
	for building: BuildingEntity in _world.get_buildings(_player_id):
		if building.definition != null and family.has(building.definition.building_id):
			return true
	return false
```

`_count_own_buildings` (satır ~2713) içindeki `elif` zincirine ekleyin:

```gdscript
		elif SkirmishContentRegistry.get_building_family_ids(building_id).has(current_id):
			count += 1
```

`_has_constructed_military_production` (satır ~2014):

```gdscript
func _has_constructed_military_production() -> bool:
	var production_family: Array[StringName] = (
		SkirmishContentRegistry.get_building_family_ids(&"building.barracks")
		+ SkirmishContentRegistry.get_building_family_ids(&"building.archery_range")
	)
	for building: BuildingEntity in _world.get_buildings(_player_id):
		if not building.is_constructed() or building.definition == null:
			continue
		if production_family.has(building.definition.building_id):
			return true
	return false
```

İsteğe bağlı: `HERO_DEFENSE_POST_BUILDING_IDS` kontrolü (satır ~641) ve
`_try_train_units` içindeki dock/shipyard dışlama dışındaki bina id
karşılaştırmaları için `get_building_family_ids` kullanılabilir; Town
Center/Dock/Monastery gibi kademesiz binalar etkilenmez.

---

## 5. Uygulama sonrası hedefli doğrulama

```bash
SUITES="res://tests/unit/test_building_tiers.gd,res://tests/integration/test_building_tiers_world.gd" \
  timeout 180 /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path /home/a/test/game \
  --script res://tests/run_suites.gd
```

Ek olarak aile farkındalığı yaması için yeni bir test önerisi:
`_spawn_building(PLAYER, &"building.barracks", ...)` oluştur → Veteran'a
yükselt → `world.can_advance_age(PLAYER)` Castle için `building.barracks`
gereksinimini karşılamalı; `world.request_research(PLAYER, &"tech.veteran_arms")`
`missing_building` vermemeli; `world.get_technologies_for_building(&"building.barracks_veteran")`
`tech.conscription` / `tech.veteran_arms` gibi temel araştırmaları içermeli.
