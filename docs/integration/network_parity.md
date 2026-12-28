# Networked match parity — shared HUD state, alerts & progression (NET-PARITY)

Status: **implemented and verified** (2026-12-28). Server authority, fog secrecy
and MTU/frame budgets are preserved: all new state is extracted per viewer from
authoritative `SkirmishWorld` values, only own/allied entities receive interior
detail fields, and hostile viewers see the same public entity fields as before.

## 1. HUD / progression parity

| Area | Implementation |
|---|---|
| Hero progression contract | `NetworkHudWorld.get_hero_progression` now matches `SkirmishHeroRpgService.get_hero_progression`: `category="class_ability"`, `is_active_skill=false` on class unlocks, `next_unlock.headline="Next class unlock: ..."`, `class_unlock_entries`, `active_skill_ids`, `active_skill_names`. Shared HUD/inspect wording (`Next class unlock` vs `Active skill bar ... usable from level 1`) is identical local vs network. Also falls back to mirror snapshot state if the room-client progression view is empty. |
| Transport ship card | New entity detail fields `cargo_count` / `cargo_capacity` (authoritative `get_ship_passenger_count` / `get_ship_transport_capacity`, including researched capacity techs). Network presenter appends the same `"Cargo X / Y"` + `"Troop transport"` + `format_ship_transport_instruction` lines as the local match. |
| Building garrison | New building detail fields `garrison_count`, `garrison_capacity`, `garrison_active`, `garrison_danger`, `garrison_calm_remaining` from `get_garrison_state`. `NetworkHudWorldRules.get_garrison_state` feeds the shared HUD: selection status/header (`Operational · Garrison X / Y · Alarm active`), Garrison tab tile (`Call Workers`/`Dismiss Workers`, G keycap, tooltip), status text with calm/danger. Enemy hosts return `{}` (no leak). |
| Building production queue | Existing extended wire summary (`queue_count`/`queue_unit_id`/`queue_progress`) is now sent only to own/allied viewers (public enemy entry is zeroed). Network HUD Train tab text (`Worker 50% ×2`, `Queue 2/5`, progress bar) matches `SkirmishHudFormat.format_short_queue_text`. |
| Building passive income | New detail fields `passive_active`, `passive_effective_rate`, `passive_condition_rate` (0.01/s quantum), `passive_field_count` from the authoritative `get_passive_income_breakdown` row. `NetworkHudWorldRules.get_passive_income_breakdown` synthesizes rows via `NetworkHudPassiveBreakdown`, so `SkirmishInspectLiveFields` live inspect contract (active/effective/condition/field count/summary, non-preview) and resource-tooltip passive lines work in network matches. |
| Rally point | New building detail fields `has_rally`, `rally_x/y/z` (0.05 m quantum) from `has_rally_point` / `get_rally_point`. Network selection status adds the same `"Rally point set — right-click ground to move it"` line; `NetworkHudWorldRules.has_rally_point/get_rally_point` feed HUD/API. |
| Effective HP note | `NetworkHudWorldRules.get_nation_building_hp_multiplier` derives the nation building-HP multiplier from the replicated roster nation, so inspect health note reads `Base ... · nation ... → ...` like local. |
| Research history (mid-join) | Player meta now carries a 32-bit `researched_mask` (current content has 22 techs; bit index follows `SkirmishContentRegistry.get_technology_ids()`). `NetworkHudWorldRules.get_researched_technologies` merges mask bits with reliable `research_completed` events, so Research tab shows already-researched techs after mid-join/reconnect without replaying events. Active research id/progress/remaining were already replicated. |
| Order queue strip | Own units carry `order_queue` (up to 8 compact entries: `{type, formation, target_id}`). Network presenter feeds the shared `OrderQueueStrip` with numbered chips (`1 Move · Wedge`, `2 Attack Worker`, `3 Patrol · Line`, overflow `+N more`, Cancel last, Clear) and routes chip/cancel/clear signals to the existing `cancel_queued_order` / `clear_order_queue` intents. Ally/enemy units never receive another player's own queue. |
| Formation highlight | Highlight uses the local client preference when set, else the majority `preferred_formation` of selected own unit definitions (ties lowest id), matching the server default. Server-side per-unit preference overrides are still not replicated across clients (see limits). |

## 2. Compact wire deltas (`SkirmishWire`)

No new header flag and no envelope version bump. Detail data is an optional
trailing section after player meta / hero RPG, introduced by marker byte
`0xA7`:

```text
0xA7 marker
u16 record_count (<= MAX_ENTITIES 512)
per record:
  varint entity_id
  u8 detail_mask (bits 0..4; 0 allowed only in delta = clear all details)
  bit0 cargo:   u8 count, u8 capacity            (unit only; count <= capacity)
  bit1 garrison: u8 count, u8 capacity, u8 flags(active|danger<<1), u16 calm_ds (<=600)
  bit2 passive: u8 active, u16 effective_cs, u16 condition_cs, u8 field_count
  bit3 order queue: u8 count(<=8), per entry u8 code=(type_idx|formation_idx<<2),
       varint target_id only for attack orders
  bit4 rally:   u16 xq+bias, u16 yq+bias, u16 zq+bias
```

- Frames whose entities have no detail fields write **no marker** (payload stays
  byte-identical to the previous layout); old/extended frames without a marker
  decode with defaults; `legacy_format` never emits details.
- Delta detail records are independent of entity update masks (no mask change):
  unchanged details are omitted; changed details send the complete detail state
  for that entity; a mask-0 delta record clears stale detail fields.
- Strict decoder validation: record count/dup/unknown-entity rejection, type
  mismatch (cargo/queue on buildings, garrison/passive/rally on units), count
  vs capacity, flag bits, inactive-with-rate, calm bounds, rally bounds, order
  code/formation/target bounds, marker/trailing-byte rejection (`bad_details` /
  `trailing_bytes`). `SkirmishWireDetails` keeps the encoder/helpers split out
  of `skirmish_wire.gd`.

Player meta extension: the existing `research_flags` byte now accepts bit1
(`2`) meaning a `u32 researched_mask` follows the optional active-research
block (values 0..3; old 0/1 frames decode mask 0, layout unchanged for zero
masks). Client entries gain `researched_mask` (legacy/default 0).

### Entity detail fields on client entries

`cargo_count`, `cargo_capacity`, `garrison_count`, `garrison_capacity`,
`garrison_active`, `garrison_danger`, `garrison_calm_remaining`,
`passive_active`, `passive_effective_rate`, `passive_condition_rate`,
`passive_field_count`, `has_rally`, `rally_x`, `rally_y`, `rally_z`,
`order_queue`. Defaults are filled for legacy snapshots and detail-free frames.

### Per-viewer gating (`SkirmishInterest`)

- Own units: allied interior (cargo) + own interior (`order_queue`).
- Own/allied buildings: queue summary, garrison, passive, rally details.
- Enemy visible entities: public fields only (zeroed queue summary, no detail
  keys); hidden enemies still absent under fog/interest.
- Spectators (`viewer_slot <= 0`): public entities only.
- `build_state` now shares the same `build_shared_context` + merge path for
  legacy/parallel extraction (state/byte parity test remains exact).

## 3. Under-attack alert network transport (reliable event)

New strict reliable event type `under_attack_alert`:
matching keys exactly `{seq, tick, type, owner, entity_id, def_id, severity, x, y, z}` (10 keys = `EVENT_MAX_KEYS`), `severity` in `{building, unit}`, finite quantized position. Server `SkirmishRoomSimulation` connects `SkirmishWorld.under_attack_alert`, resolves the attacked entity `def_id` and queues the event with new `EVENT_AUDIENCE_SELF` (only `owner == viewer_slot`; never allies or enemies). World already rate-limits alerts per player + 10 m cell with 6 s cooldown (`test_command_layer_world`); client `SkirmishRoomClient` dedupes by monotonic event seq. Network HUD shows the shared `UnderAttackToast` (entity display name, 3 s auto-fade), minimap ping (building red / unit orange, merge/max 8), and `AudioCueService.CUE_UNDER_ATTACK`; no combat-log line.

## 4. Byte budget (measured by `test_skirmish_net_sync` budget method)

`var_to_bytes(["room-1", envelope])`, fog off worst case, single chunk unless noted:

| Scenario | Keyframe RPC max | Delta RPC max | Chunks |
|---|---|---|---|
| 2p duel | **524 B** | **232 B** | 1 |
| 4p four | **592 B** | **236 B** | 1 |
| 8p eight | **716 B** | **236 B** | 1 |
| 8p huge | **712 B** | **240 B** | 1 |
| Synthetic 8p × 14 entities = 112 + site | **1168 B** | **204 B** (small delta) | 3 |

Detail overhead is payload-driven: keyframes pay ~7 B per own/allied host
building (garrison) plus only present optional fields; deltas pay only on
change; order queues/queues/rally are absent at match start. Every chunk stays
within `MAX_FRAME_BYTES = 1064` (header 24 + chunk ≤1040), envelope RPC adds
~36 B (≤ ~1100 B) and all cases remain under the existing 1200/1400 B limits.
No threshold changes were needed.

## 5. Tests (targeted)

| Suite / method | Result |
|---|---|
| `tests/integration/test_network_parity.gd` (4 tests) | PASS — detail keyframe/delta/quantization/research mask/legacy defaults/malformed `bad_details`+`trailing_bytes`; real-world interior gating (owner gets garrison/passive/cargo/queue/rally, enemy wire frame zeroed, completed research mask non-zero); ally shares allied interior but never own order queue; event owner-only delivery/def_id/severity/canonical sanitize + malformed rejections; client alert dedup + malformed event drop. |
| `tests/integration/test_network_hud_parity.gd` (2 tests) | PASS — real shared `SkirmishHud` network scene: TC garrison header/status/tab/tile + Dismiss intent + rally line + queue text vs formatter; ship cargo/instruction status exact local formula; passive inspect/tooltip vs local rules; hero progression dict & HUD lines equal `SkirmishHeroRpgService` (class vs active skill wording, headline); researched mask populates Research state; order queue strip chips/cancel/clear intents + formation default/preference + empty hide; under-attack toast/ping/audio + enemy alert ignored. |
| `tests/integration/test_skirmish_net_sync.gd` (14 tests) | PASS; budget table above. |
| `tests/integration/test_skirmish_interest_shared.gd` (2 tests) | PASS (legacy/shared state + frame byte parity). |
| `tests/integration/test_hero_rpg_network.gd` (3 tests) | PASS (hero RPG wire/budget/HUD adapter). |
| `tests/integration/test_network_skirmish_match.gd` (5) + `test_audio_network_match.gd` (2) | PASS. |
| `tests/unit/test_security_fuzz.gd` (8), `test_network_match_mirror.gd` (8), `test_network_protocol.gd` (8), `test_shared_hud_parity.gd` (1) | PASS. |
| `tools/run_content_validation.gd` | PASSED (0 errors/warnings). |
| `tests/unit/test_code_hygiene.gd` | 4/4 PASS (run last). |

## 6. Known limits / follow-up

- Relic pickup world markers/minimap blips (`get_relic_pickups`) are still
  local-match presentation only; network snapshot has no relic-pickup section
  (fog-filtered per-viewer collection would need a new wire section).
- Hero skill cooldowns/mana and building Field internals (remaining food/renew
  timer) are still not replicated; Field card falls back to authored capacity.
- Production queue replication remains the compact summary (count/current
  unit/progress): mixed-type queues show per-unit badge counts using the current
  item id (queue text/progress/count are exact). A full per-building queue array
  would need string-table additions.
- Per-unit server formation preferences are not replicated; the Orders tab
  highlight follows the local formation choice or definition default (orders
  still carry the authoritative formation and server validates it).
- Mid-join research mask covers the first 32 registry technologies (current
  content: 22); legacy resume snapshots carry defaults until the next compact
  keyframe arrives.
- Passive breakdown synthesis covers building rows from replicated details; unit
  trade, relic and site passive rows are not added to network tooltips.
- No new 2-client ENet E2E or screenshots were produced for this follow-up
  (targeted unit/integration + shared HUD scene tests above used fake bridge).
