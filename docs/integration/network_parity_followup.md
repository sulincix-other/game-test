# Network parity follow-up — repair/upgrade/production details, relic pickups, hero cooldowns

Status: **implemented and verified** (2026-12-28). Follows
`docs/integration/network_parity.md` and
`docs/integration/repair_cancel_lifecycle.md`. Server authority, strict fog
secrecy and compact-frame limits are preserved: every new value is extracted
per viewer from authoritative `SkirmishWorld` state; enemy viewers receive only
public/default fields and hidden relic pickups never enter a viewer state, wire
frame or string table.

## 1. Wire details (`0xA7` entity section, `u8` mask bits 5..7)

Existing `0xA7` detail mask bit names/bytes stay unchanged; the remaining three
bits of the detail mask are now used (building-only, own/allied interior):

```text
bit5 upgrade  (32):  u8 flags(=1), u8 target_string_index, u8 progress_byte(0..100)
bit6 repair   (64):  u8 flags(=1), u16 remaining_hp_q (0.25 HP), u8 crew_count(1..64)
bit7 prodqueue(128): u8 count(1..5),
                     per entry: u8 unit_string_index, u8 flags(bit0 is_drill),
                       u8 cost_mask(bits0..5), varint amount per set cost bit
                     cost kind order: wood, stone, gold, food, iron, mana
```

- New client entity fields (defaults for legacy/detail-free frames):
  `upgrading`, `upgrade_target_id`, `upgrade_progress` (0.01 quantum),
  `repairing`, `repair_remaining_hp` (0.25 HP quantum), `repair_worker_count`,
  `production_queue` (`[{unit_id, is_drill, cost}]`, bounded 5 entries matching
  `SkirmishProductionService.MAX_QUEUE_LENGTH`).
- `cost` carries the exact server-paid cost snapshot from
  `get_production_cancel_preview(id, index)` (drill discounts and nation/worker
  cost modifiers included), so cancel previews/refunds match local rules.
- `queue_count`/`queue_unit_id`/`queue_progress` remain for legacy compatibility;
  exact entries are emitted only for own/allied completed buildings with a
  non-empty queue, upgrading buildings, or actively repaired buildings.
- Repair crew count is derived from live owner workers on `TASK_REPAIR`
  targeting the building (no new world API; capped at 64).
- String table: upgrade target id + exact production unit ids collected from
  extended entity details. `MAX_STRINGS` raised 64 -> 128 (u8 length bounds
  unchanged; existing <=64 frames keep byte-identical tables).

## 2. Hero skill cooldown summary (player meta, own viewer only)

Player meta `research_flags` accepts bit2 (`4`): `u8 count(1..8)`, per entry
`u8 ability_string_index`, `u16 cooldown_ds` (0.1 s quantum, 1..65535, strictly
ascending unique ability ids). Only entries with `cooldown_remaining > 0` are
sent, and only for the viewer's own player slot; other players/anonymous
viewers default to `[]`. On the next player-meta record for that player the
decoder resets the list to `[]` before applying bit2, so cooldown expiry clears
the client state in a delta.

Client player fields: `hero_skill_cooldowns` (`[{ability_id,
cooldown_remaining}]`, canonical sorted by ability id). `NetworkHudWorld.
get_hero_skills` fills `cooldown_remaining`, `ready` (remaining <= 0) and
`reason` (`on_cooldown` when active), driving the shared HUD Hero-tab badges
(`13s`), disabled/dim state and `On cooldown — Ns` text.

## 3. Relic pickup replication (`0xA8` trailing section, fog-filtered)

Optional extended trailing section (after `0xA7` details if present):

```text
marker 0xA8
u8 count (0..16; 0 allowed only in deltas to clear)
per record (strictly ascending entity_id):
  varint entity_id, u8 relic_id_string_index, u8 flags,
  u16 xq+bias, u16 yq+bias, u16 zq+bias   (0.05 m quantum, +/-1024 m)
flags: bit0 dropped, bits1..4 dropped_by_player_id (0..8); reserved bits zero;
       non-dropped records must carry dropped_by 0.
```

- Server (`SkirmishInterest.collect_relic_records`): active neutral pickups from
  `SkirmishWorld.get_relic_pickups()`, sorted by entity id, filtered per viewer
  with `world.is_position_explored_to(viewer_slot, position)` when fog is on
  (same explored-or-visible rule as local minimap relic blips); fog off or
  spectator `viewer_slot <= 0` sees all. Hidden pickups are absent from state,
  encoded payload and string table.
- Wire delta rules: section emitted only when the normalized list differs from
  the base state (keyframes only when non-empty); delta with empty list writes
  marker + count 0 and clears. Pickup/death reuses existing reliable
  `relic_picked_up` / `relic_dropped` events (unchanged).
- Client mirror/room state: `SkirmishRoomClient` caches `relic_pickups` in
  `_relic_cache` (history + base state + materialized snapshot);
  `NetworkMatchMirror` validates through
  `SkirmishSnapshot.sanitize_relic_pickups` (strict exact keys, finite/bounded
  coordinates, unique sorted ids/relics, bool dropped, dropped_by coherence) and
  exposes `get_relic_pickups` / `get_relic_pickup` / `get_relic_pickup_count`.
  Malformed lists sanitize to `[]`; legacy snapshots without the key clear stale
  pickups.
- Client presentation: `NetworkHudWorld.get_relic_pickups()` returns local-world
  shaped records (`entity_id`, `relic_id`, `relic_name`, `relic_summary`,
  `acquisition`, `position`, `x`, `z`, `dropped`, `dropped_by_player_id`), with
  names/summaries resolved from content definitions by validated id.
  `NetworkHudWorld` owns/attaches a `RelicPickupVisualLayer` child synced on each
  mirror update (`get_relic_visual_layer`, forwarded by
  `NetworkSkirmishMatch.get_relic_visual_layer()`), so 3D beacons/rings follow
  pickups and disappear when picked. `is_position_explored_to/visible_to`
  override treats exact replicated pickup positions as known so the shared
  `MinimapRelicBlips` and beacon layer do not hide server-approved pickups under
  fog. No shared minimap/HUD/relic-layer files were edited.

## 4. Network HUD adapter updates

- `NetworkHudEntity`: real `is_upgrading/get_upgrade_progress/
  get_upgrade_target_id`, `is_repairing/get_repair_remaining_hp/
  get_repair_worker_count`, `get_production_queue/get_production_queue_entries`.
- `NetworkHudWorldRules.can_upgrade_building_to` rejects `already_upgrading` and
  `repair_in_progress` with matching error text (local parity).
- `NetworkHudWorld.get_production_queue_entries` returns exact replicated
  entries when present, else the old synthesized summary fallback;
  `get_production_cancel_preview` resolves the exact entry (unit id, drill flag,
  stored paid cost) with legacy fallback to front-unit definition cost.
- `NetworkHudWorld.get_upgrade_cancel_preview` now sees replicated upgrading
  state/target; `get_repair_info` returns `repairing`, `remaining_hp`,
  `worker_count`, `reason=repair_in_progress` while a crew works;
  `is_building_being_repaired` / `get_repair_remaining_hp` match local world API.
- `NetworkHudPresenter._building_status_text` shows `Repairing — N HP left`
  (matching local match) instead of `Damaged` while repairing;
  `_sync_upgrade_option` passes replicated upgrading/progress/target so the
  shared HUD renders the active upgrade tile and `cancel_upgrade` tile with
  refund tooltip. Train-panel queue text/badges use exact entries.
- Client intents unchanged (audited allowlist still 38 actions; client never
  sends refunds/outcomes).

## 5. Strict parsing / fuzz / canonical validation

- `SkirmishWireDecode`: rejects unknown detail mask bits/type mismatch (building
  fields on units), inactive/zero upgrade or repair flags, invalid upgrade
  progress/target index, zero crew/remaining HP, empty/overlong production
  count, cost mask bits >=6, zero/oversized cost varints, duplicate/unsorted
  relic ids, reserved relic flag bits, non-dropped dropped_by, empty keyframe
  relic section, zero cooldown skills, reserved player-meta flag bits, duplicate
  or unsorted skill ids (`bad_details`, `bad_relics`, `bad_player_meta`,
  `trailing_bytes`).
- `SkirmishSnapshot.sanitize_relic_pickups`: exact key set, no unknown/missing
  keys, finite/bounded coordinates, strict int/bool/id types, canonical
  quantized output, duplicate/unsorted rejection; non-array/oversized ->
  `[]`.
- Per-viewer secrecy: enemy entities keep only public fields (no upgrade/repair/
  production keys in state; wire defaults zero/false/[]), enemy viewers never
  receive another player's `hero_skill_cooldowns`, hidden relic pickups are
  absent from state/wire/string table.

## 6. Byte budget (measured)

Existing budget test (`test_skirmish_net_sync`, worlds without heroes/queues)
remains byte-identical: 2p **524 B / 232 B**, 4p **592 B / 236 B**, 8p **716 B /
236 B**, 8p huge **712 B / 240 B**, 112-entity keyframe **1168 B / 3 chunks**,
small delta **204 B** (all frames <=1064 B, RPC <=1200/1400 B).

New worst-case synthetic state (every player has a hero cooldown, every building
upgrading + repairing + 2 production entries with paid costs, 6 visible relic
pickups; `FOLLOWUP_BUDGET` print from `test_network_parity_followup.gd`):

| Scenario | Keyframe RPC max | Key chunks | Delta RPC max | Delta chunks |
|---|---|---|---|---|
| 2p × 4 entities + new sections | **680 B** | 1 | **388 B** | 1 |
| 8p × 14 = 112 entities + new sections | **1168 B** | 3 | **388 B** | 1 |

Every chunk frame <= `MAX_FRAME_BYTES = 1064` (24 header + <=1040 payload);
RPC envelopes remain <=1200 B (2p) / <=1400 B (8p). No threshold changes.

## 7. Tests / validation (targeted, exact results)

| Suite | Result |
|---|---|
| `tests/integration/test_network_parity_followup.gd` (4 tests, new) | **PASS 4/4** — wire round-trip/delta/clear + malformed detail/relic/skill corpus + snapshot relic sanitizer; real world extraction (owner gets upgrading/repair/crew/paid queue/own cooldown/relics, ally-gated enemy public-only state+wire); fog relic hide/reveal/pickup/drop + no hidden relic string in wire; 2p/112-entity new-section budget. |
| `tests/integration/test_network_hud_parity.gd` (3 tests) | **PASS 3/3** — new test covers cancel_upgrade tile/intent/refund preview, `Repairing — 180 HP left` status + crew count + repair tile, exact mixed queue text + cancel tooltip/refund/index, legacy queue fallback, hero cooldown badge/state/clear, replicated relic beacons + minimap blips under fog 2→1→0. |
| `tests/integration/test_network_parity.gd` (4) | **PASS 4/4** (existing detail/interest/alert coverage unchanged). |
| `tests/integration/test_skirmish_net_sync.gd` (14) | **PASS 14/14**, budget prints above unchanged. |
| `tests/integration/test_network_loss_resync.gd` (3) | **PASS 3/3**. |
| `tests/unit/test_security_fuzz.gd` (8), `test_command_codec_fuzz.gd` (5) | **PASS 8/8, 5/5**. |
| `tests/unit/test_network_match_mirror.gd` (9) | **PASS 9/9** (new sanitized relic mirror test). |
| `tests/integration/test_network_skirmish_match.gd` (5), `test_shared_hud_parity.gd` (1), `test_repair_cancel_hud.gd` (3) | **PASS 5/5, 1/1, 3/3**. |
| `tests/integration/test_multiplayer_8seat_soak.gd` (4) | **PASS 4/4**. |
| `tools/run_content_validation.gd` | **PASSED** — 216 resources, 0 errors, 0 warnings. |
| `tests/unit/test_code_hygiene.gd` | **3/4 PASS** (run last). `test_script_size_budget` fails only on concurrent-agent file `scripts/presentation/menus/game_setup.gd` (reported 1027 lines, >1000, owned by AI workstream, untouched by this task); all files touched/added here are <=997 lines (new `skirmish_wire_relics.gd` 160, `test_network_parity_followup.gd` 674). Filtered rerun confirmed only that external file remains. |

## 8. Known limits / follow-up

- Construction-site cancel refund preview still uses the current definition
  cost on network (placed-cost snapshot is not replicated; server refund remains
  authoritative exact).
- Hero skill non-cooldown blocked reasons (no hero/dead/no targets) are derived
  from cooldown > 0 vs ready only; current HUD has no mana display and hero
  skills carry no mana cost, so mana is not replicated in snapshot.
- Field internals (`get_field_state`: remaining food/renew timer) remain
  unreplicated; Field card falls back to authored capacity.
- New detail mask u8 is now fully allocated (bits 0..7); future interior fields
  need a new optional marker section.
- Full relic list is re-sent when any visible pickup changes (bounded <=16;
  typically <=6), not per-pickup upsert/removal; wire carries only validated
  `relic_id` (display name/summary resolved client-side from content data).
- Legacy snapshots without detail keys/defaults show fallback queue previews
  until the next keyframe; no separate ENet 2-client E2E/screenshot was added
  for the new visuals (scene/fake-bridge harness + real world extraction tests
  cover state, beacons and minimap blips).
