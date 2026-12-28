# Game Design — Bannerfall

This document records the **current rules, content, controls, and balance assumptions** of the prototype and the approved design baseline. `AGENTS.md` §1 remains the project-wide source of truth; when a deliberate design decision changes, update both `AGENTS.md` and this file.

> **Status (truth reset 2026-12-28, baseline commit `26a8a8f` / HEAD `f7dad3a`):** active **v0.1.0 prototype**. Local **Skirmish vs AI** is playable end-to-end on generated maps (4 nations, 4 ages, 68 units, 40 buildings incl. 4 gates, 3 capture sites, unlimited matches, nation heroes with third-person hero mode/skills/paid recall). The main menu also offers **Multiplayer**, which opens the online server browser → 8-slot lobby → dedicated-server **networked skirmish match** (2–8 seats, teams, AI seats, shared `SkirmishHud`). Removed 2026-12-27: local Duel vs Computer, LAN listen-server duel, old Online Rooms card (`docs/integration/duel_removal.md`, `docs/integration/skirmish_only_mode.md`); legacy 1v1 dedicated duel rooms remain as internal server/browser tooling and tests. **Not yet implemented:** live hero XP/level progression and relic pickup/equip/effects (8 relics are data/domain only), wired attack-move/Shift order queue/patrol/formations, and some QoL/balance items. Only what is listed under "Implemented today" exists; "Design baseline" and items marked pending are targets, not claims. See `docs/KNOWN_LIMITATIONS.md` and `docs/PROJECT_SCORECARD.md` (28 categories, 79.6/100 baseline).

## Design pillars

1. **Hero action** — each player directly commands one hero with RTS point-and-click movement and targeted abilities (third-person hero mode included).
2. **Hybrid RTS** — players command groups with high-level orders instead of constant micro.
3. **Field construction** — players start from a minimal Town Center foothold and build forward camps and structures during the match.
4. **Resource economy** — workers gather wood, stone, gold and food from contested locations.
5. **Territory control** — three strategic capture sites grant score and resource income.
6. **Counter-based combat** — soft counters between unit roles matter without making any unit useless.

Readability, meaningful decisions over clicks, comeback potential, short feedback loops, and fair server-validated competition guide all rules.

## Implemented today

### Game modes

| Mode | Entry / scene | Players | Forces | Result |
|---|---|---|---|---|
| Skirmish vs AI (local) | Main menu **Skirmish vs AI** → `scenes/menus/nation_select.tscn` (+ `scenes/menus/game_setup.tscn`, `scenes/menus/map_select.tscn`) → `scenes/match/skirmish_match.tscn` | 1 human + 1 AI | Chosen nation vs enemy nation on a generated map; each side starts with a Town Center, 2 Workers, 1 Militia and its nation hero | Rich result overlay; victory = enemy Town Center destroyed, or first team to strictly reach the territory score target (tie → sudden death). No time limit. Pause, surrender, rematch, return to menu. |
| Multiplayer (online skirmish rooms) | Main menu **Multiplayer** → `scenes/multiplayer/server_browser.tscn` → `scenes/menus/skirmish_lobby.tscn` → `scenes/match/network_skirmish_match.tscn` | 2–8 seats (humans + AI commanders; host + joiners on a dedicated server) | Host-configured nations, teams, map size/type/seed, starting age, fog, heroes, territory score target | Same rules and the **same `SkirmishHud`** as local skirmish; server-authoritative; reconnect/resume + AI takeover; forfeit; shared result/rematch flow |
| Legacy dedicated duel rooms (internal tooling) | Dedicated server/browser compatibility path (`scenes/match/dedicated_duel.tscn`) | 2 remote players (no local mode) | Knight vs Crimson Knight (stat-identical mirrors) | 1v1 KO/draw with lobby, ready-up, rematch, reconnect/AI takeover, chat; kept for protocol compatibility and tests |

The **main menu** (`scenes/menus/main_menu.tscn`) is the project's main scene. Its single card offers **Skirmish vs AI** (gold CTA) and **Multiplayer** (opens the online server browser), plus Help Codex, Settings and Quit in the top bar; CLI-only `--gallery` opens the content gallery. The top bar shows the `BuildInfo` version stamp (`PROTOTYPE  ·  v0.1.0`). Invalid CLI flags show an inline error; `--port` is accepted only with `--dedicated-server`; `--host`/`--join` are rejected.

### Setup (Nation Select + Game Setup)

- **Nations** (`NationRegistry`, `data/nations/*.tres`): Aurelith Compact, Ironvale, Dunescar, Thornwood — each with strengths/weaknesses, a unique building (Forgehold, Dawnspire Sanctum, Wardengrove Lodge, Caravanserai), two unique units, a unique nation hero and starting bonuses. The player may pick Random for own/enemy nation.
- **Game Setup** (`scenes/menus/game_setup.tscn`) holds all pre-match rules and map choices; Nation Select shows a read-only setup bar/summary and a Game Setup button:
  - **Map type** (`scenes/menus/map_select.tscn`): 5 archetypes — Mainland, Ponds, Island, Sea, Oasis.
  - **Map size** (`MapSizePreset`): five presets from 2 Players up to Huge; exact dimensions/island layouts come from `MapSizePreset` (being expanded with larger maps/islands in the Wave A map update — see `docs/integration/map_island_expansion.md`).
  - **Seed**: random or fixed whole number (1..2147483647); stable across rematch restart.
  - **Match rules**: Fog of War, Map starts explored, Auto-attack, Starting Age (Outpost/Feudal/Castle/Imperial).
- Setup values are persisted in `GameSettings`/`MatchSetupState` and **snapshotted when a match starts**; the in-match Settings overlay only covers display/camera/audio/interface and cannot change match rules mid-battle.
- Direct `--skirmish --nation=<id> --enemy-nation=<id>` bypasses the menus with defaults.

### Skirmish rules

- **Start:** each side begins with a **Town Center** (completed; 1600 HP, +15 pop, trains Workers, hosts age advances, accepts wood/stone/gold/food, hosts paid hero recall, and is the primary victory building), **2 Workers**, **1 Militia** and its **nation hero**. The **Campfire** is an Outpost support post (requires Town Center; heal aura + vision; no pop, drop-off or training). Starting resources depend on nation bonuses.
- **Economy:** server-owned resources **wood, stone, gold, food** plus extended **iron/mana** where content consumes them. Workers gather from 1×1-tile trees/wood stacks, single high-value gold/stone nodes, berries, sheep, deer, boar and fish (fishing boats deliver fish to a Dock); farms/fields and Mills generate passive food; Trader at own Market/Bazaar converts half of wood/stone/food to gold with +15% bonus (gold 1:1). Workers carry resources, deliver to valid drop-offs (Town Center is the universal starter drop-off; Resource Camp accepts wood/stone/gold only), construct, repair in data/scenario hooks where supported, and specialize.
- **Worker specializations:** 7 one-time paid profiles (Farmer, Miner, Builder, Lumberjack, Fisherman, Trader, Scholar) with explicit advantages and drawbacks, validated and charged atomically by `SkirmishWorkerService`; expected HUD drill/specialize actions and AI usage are wired. See `docs/integration/worker_specializations.md`.
- **Construction & production:** 40 data-driven building definitions (including Wooden/Stone/Reinforced/Great Gates). Placement uses a 1.1 m tile grid, whole-tile footprints, OBB collision with unit push-out, ghost preview and `SkirmishBuildPlacer`; the server validates ownership, cost, age, building prerequisites (a prerequisite counts only when owned, alive and completed), bounds, terrain/slope/water, overlap, shore/dock rules and deducts atomically. Ordered Wooden Wall placement supports single walls and drag-defined lines (`WallLinePlanner`), with rotated walls/gates and a timed gate state machine. Buildings progress through staged construction visuals, have multi-option upgrades, host unit production (with queues and rally points), worker drill/specialization and building-hosted research/age advances. House raises population cap. **Pending:** cancel construction/production with atomic refund, repair, builder assignment UI polish, manual gate controls.
- **Technology & ages:** 4 ages (Outpost → Feudal → Castle → Imperial) with escalating costs/times at a completed Town Center, and 20 technologies with prerequisites, hosts and bonuses (`AgeService`, `TechnologyService`, `SkirmishTechBonuses`). Setup can start in a later age.
- **Army & combat:** 68 unit definitions across infantry/ranged/cavalry/siege/naval/support roles with armor/damage types, tags, a data-driven damage matrix and soft counters (`CounterRules`, `DamageMatrix`), opt-in morale/rout, siege-only stone walls with breach thresholds, towers, naval/water units, priest conversion, healing, amphibious landing/transport API, stances (aggressive/defensive/hold; cycle with `V`), auto-retaliation, combat log, optional Fog of War and Auto-attack (snapshotted at start).
- **Heroes:** each player has a **nation hero** (4 nation heroes in skirmish; 7 hero definitions total including `hero.knight`, `hero.crimson_knight`, `hero.vanguard` used by legacy duels/gallery/content validation).
  - **Hero mode** (`T`): third-person action camera on the hero (WASD relative to camera, mouse look, Shift sprint, wheel zoom, LMB strike / ranged shot, RMB hold to aim with ballistic arrows and amber reticle/range clamp; `T` or Esc returns to RTS view). Simulation remains server-authoritative.
  - **Hero skills** (hero mode keys 1–4): `Warhorse` (mount/dismount, animated warhorse), `Mend Allies`, `Call Retinue`, and the nation skill (Dawn Benediction / Iron Oath / Sandstorm / Hawkeye Volley). 7 hero-skill abilities total in the 16-ability catalogue.
  - **Death:** no free automatic respawn; a fallen hero waits for a paid recall at a completed Town Center (`request_recall_hero`, cost from `HeroDefinition`), with HUD/feedback prompts.
  - **Not live yet:** XP/levels, ability trees, relic pickups/equip/effects and hero RPG HUD/network fields. `data/relics/*.tres` (8 relics), `HeroProgression`, `HeroAbilityTree`, `RelicInventory` and `HeroRpgService` exist as data/domain/isolated service code only; 8 relics show in content/inspect gallery data but do not spawn or modify matches.
- **Territory & victory (unlimited matches):**
  - **No time limit / no countdown / no match clock.** `match_time_limit_seconds` is always coerced to `0.0` (unlimited sentinel); elapsed time is tracked for duration/statistics and shown as `Elapsed mm:ss` + `No time limit`. Legacy positive limits are accepted and coerced to unlimited (`docs/integration/unlimited_matches.md`).
  - **Three capture sites** (`data/territory/*.tres`): Crossroads (5.0 m, 8 s, hold policy, 1.5 score/s, 15 gold/10 s), River Ford (4.5 m, 9 s, decay policy, 1.0 score/s, 15 food/10 s), Old Watch (4.5 m, 10 s, hold policy, 1.0 score/s, 20 wood/10 s). Living land units (workers/heroes included; naval excluded) capture by team; hostile teams contest; owned sites pay score per second and resources per interval to every living team member.
  - **Victory precedence (server-decided):** (1) Town Center destruction / last-team-standing elimination wins first (`town_center_destroyed`); (2) otherwise the first living team with the strictly highest score at/above `score_target` (default 600) wins (`score_target`); (3) if the top score is tied at/above the target, sudden death begins and the first completed site capture or strict score lead wins (`sudden_death`). Normal local skirmish merges non-persisted territory defaults (enabled, score target 600) and `heroes_enabled=true`; the lobby exposes a score-target selector (no match-clock option).
- **Surrender, result & rematch:** Pause menu offers Surrender with confirmation (`request_resign`); the rich result overlay shows outcome (`VICTORY`/`DEFEAT`/`DRAW`), reason matrix (Town Center, territory score target, sudden death, elimination, resign, disconnect, legacy time-limit parse only), metadata, stats (Duration from authoritative elapsed; Territory score; Sites held; Resources gathered via `get_match_resources_gathered`; Units trained/lost; Buildings built/lost; Heroes recalled; rows without live data show `—`), Rematch (`Enter`) and Return to Menu (`Esc`).
- **AI:** intent-only `SkirmishAiController` submits the same gather/build/train/research/age/attack requests as a player; `StrategicPlanner`, `ThreatAssessor` and `CounterProduction` helpers; hero defensive opening; nation-aware Worker costs. **5 AI profile definitions exist** (`aggressive_rusher`, `economic_boomer`, `turtle_defender`, `naval_dominator`, `magic_arcane`), but there is no profile/difficulty selector in setup yet (planner defaults to `ai_profile.aggressive_rusher`) and AI counter-composition/capture-site contest are simplified.
- **Maps, weather & events:** `MapGenerator` builds deterministic seeded maps for 5 archetypes × five map-size presets (2 players up to Huge; exact dimensions come from `MapSizePreset` and were being rescaled/expanded with larger islands in the Wave A map update — see `docs/integration/map_island_expansion.md`); playable bounds equal terrain ground (black void edge); mirrored snow-capped mountains + walkable hills with clearance rules; resource layouts, fish shoals, forests; `map.test_valley` is the authored direct-scene fallback. 9 weather/season definitions (4 seasons + 5 weather) and 5 map events are driven through `WorldSimService`/pure modules (partially presentation-wired; see integration notes).
- **HUD & UI:** one `SkirmishHud` (`scenes/ui/skirmish_hud.tscn`) used by local skirmish **and** networked skirmish: resource column, minimap with terrain/objective markers, command menu with 3D thumbnails, selection/hero cards, contextual health bars, territory panel, combat log, feedback toast, production/research/age/upgrade/hero-skill/recall controls, ChatPanel (online modes), shared PauseMenu, SettingsOverlay, HelpOverlay (`F1`, 8 sections + search, live InputMap labels), full-screen InspectOverlay (right-click any tile/card), and rich MatchResultPanel. First-match hint cards are stored in `user://onboarding.cfg` and honor reduced motion.

### Networked skirmish (Multiplayer)

- **Flow:** Main menu **Multiplayer** → Server Browser (server address/port + display name, room list, Create Skirmish Room / Create Room / Join) → Skirmish Lobby (8-slot roster, host controls: Map size, Teams, Map type, Seed, Starting Age, rules incl. Fog of War, Heroes, Territory + Score target; local Nation/Team, Ready, Start Match, Leave Room, embedded 5-line room chat) → `scenes/match/network_skirmish_match.tscn`.
- **Authority:** the dedicated server's `SkirmishRoomSimulation` owns the hidden `SkirmishWorld`; clients are presentation-only mirrors that send validated command intents (28-action allowlist, monotonic request IDs, 20/s per-seat limit) and render fog-filtered snapshots. No local prediction of outcomes; no client-authored resources/health/ownership/results.
- **Reconnect/AI takeover:** transport drop pauses the match and holds the seat for a default 60 s token-resume grace (5–300 s configurable); grace expiry converts the seat to server AI; explicit leave forfeits; remaining humans receive a final snapshot/result. See `docs/integration/network_match.md`, `docs/integration/skirmish_rooms.md`, `docs/integration/network_sync.md`, `docs/NETWORKING.md`.
- **Known parity gaps:** snapshots omit hero skill cooldown/mana and full queue/rally/field state; no local prediction or fog shader; map prewarm can hitch the lobby (~3 s); 3+ human / 8-seat human soak not yet run.

### Chat (lobby and online matches)

- **Channels:** `ALL` (everyone in the room) and `TEAM` (same-team peers; dimmed/unavailable when the local player has no ally, e.g. 1v1). System lines are server-authored only. Leading `/t ` `/team ` `/takim ` `/takım ` and `/a ` `/all ` `/g ` `/genel ` prefixes override the active channel.
- **Server authority:** clients send channel + raw text (≤ 256 chars); server rate-limits (3 messages / 3 s sliding window + 0.35 s minimum gap), sanitizes, truncates to 160 chars, validates channel/team/empty, stores up to 60 entries per room, filters team messages per recipient, and never exposes chat in room state/summaries or includes reconnect tokens. History survives rematch and is sent on join/resume.
- **UI:** lobby embeds a 5-line `ChatPanel` card; networked skirmish uses the shared HUD's single `ChatPanel`/compact chat box (`Enter` open/send, `Tab` ALL↔TEAM, `Esc` close; input disabled while paused/reconnecting/AI-taken-over/result). Offline local Skirmish has no chat panel (no remote players); AI never reads or answers chat. See `docs/TEAM_AND_GLOBAL_CHAT.md`.

### Legacy dedicated duel rules (internal tooling/tests only)

- Rooms seat slot 1 **Knight** and slot 2 **Crimson Knight** (identical: 100 HP, 5.5 m/s, 18 damage, 1.9 m range, 0.9 s interval). Server `DuelRoomSimulation` runs `HeroCommandService`/`CombatService`/`DuelMatchService`; clients send intent-only RPCs and render 20 Hz snapshots with interpolation and downward-only health mirroring. Lobby → ready-up → match → result → rematch or leave; transport drop pauses with the same 60 s token-resume/AI-takeover policy (`DuelAiController` submits attack intents only). `hero.vanguard` data/scene remains for tests/content validation (local Duel vs Computer was removed).

### Current controls

All **40 bindings** live in `project.godot` as InputMap actions and are rebindable in Settings → Controls (defaults shown; modifiers/contexts noted).

| Action | Input | InputMap action | Status |
|---|---|---|---|
| Pan / drag / zoom / rotate camera | `WASD`/arrows/edge, middle drag, wheel, `Q`/`E` | `camera_pan_*`, `camera_drag`, `camera_zoom_*`, `camera_rotate_*` | Implemented |
| Focus selection | Space or `F` | `focus_selection` | Implemented |
| Select / box select / Shift add | LMB, drag, Shift | `select`, `add_to_selection` | Implemented |
| Context command (move/attack/gather/help build/rally/deliver) | RMB | `command` | Implemented |
| Force gather / carry sheep (modifier) | Ctrl + RMB | `force_gather`, `carry_sheep` | Implemented (Ctrl+RMB live sheep carries; plain RMB slaughters) |
| Stop | `X` | `stop` | Implemented |
| Attack-move | `R` | `attack_move` | Mapped only — rules module ready, wiring pending |
| Queue order | Shift + command | `queue_order` | Mapped only — queue module ready, wiring pending |
| Control groups 1–5 | `1`–`5` (RTS view) | `group_1`–`group_5` | Implemented (network match too) |
| Select idle worker / all army | `.` / Ctrl+A or `F2` | `select_idle_worker`, `select_all_army` | Implemented |
| Build menu / cancel-pause | `B` / `Esc` | `toggle_build_menu`, `cancel_action` | Implemented |
| Cycle stance | `V` | `cycle_stance` | Implemented |
| Toggle HUD | `H` or `F10` | `toggle_hud` | Implemented |
| Toggle hero mode | `T` (Esc also exits) | `toggle_hero_mode` | Implemented |
| Hero move / sprint / aim / strike | `WASD`, Shift, RMB hold, LMB | `camera_pan_*`, `hero_sprint`, `hero_ranged_aim`, `hero_attack` | Implemented |
| Hero skills 1–4 | `1`–`4` (hero mode) | `hero_skill_mount`, `hero_skill_mend`, `hero_skill_retinue`, `hero_skill_nation` | Implemented (Warhorse/Mend/Retinue/nation skill) |
| Combat log | `L` | `toggle_combat_log` | Implemented |
| Help Codex | `F1` | `toggle_help` | Implemented (pauses while open) |
| Restart / rematch | `Enter` on overlay | `restart_match` | Implemented |
| Chat | `Enter` open/send, `Tab` ALL↔TEAM, `Esc` close; `/t ` `/a ` prefixes | `ChatPanel` (no InputMap action) | Lobby + networked skirmish; hidden on pause/reconnect/result |

### Current content

**197 data resources** under `data/` (validated by `tools/content_validator.gd`): **68 units**, **40 buildings** (including 4 gates), **20 technologies**, **4 ages**, **16 abilities** (7 hero skills + 9 shared), **8 relics** (data/domain only), **7 worker specializations**, **4 nations**, **7 hero definitions**, **5 AI profiles**, **9 weather/seasons** (4 seasons + 5 weather), **5 map events**, **3 capture sites**, **1 authored map**; runtime map generation adds **5 archetypes × 5 sizes**. Presentation adds **125 procedural models** across galleries/review scenes.

| Content | Count / IDs | Notes |
|---|---|---|
| Nations | 4: `aurelith`, `ironvale`, `dunescar`, `thornwood` | Unique building + two unique units + nation hero + starting traits each |
| Ages | 4: Outpost, Feudal, Castle, Imperial | Hosted at a completed Town Center; escalating costs/times; starting-age setup option |
| Technologies | 20 | Prerequisites, building hosts, bonuses (economy/military/utility) |
| Units | 68 | Infantry, ranged, cavalry, siege, naval, support; armor/damage types + tags; AoE2-inspired costs/stats |
| Buildings | 40 incl. 4 gates | Town Center root; Campfire support; Resource Camp, House, Barracks, Archery Range, Stable, Blacksmith, Workshop, Watchtower line, Healing Shrine, Monastery, Market/Bazaar, Dock/Shipyard, Farm/Mill, Field, Hunting Lodge, Tavern, University, walls/gates (Wooden/Stone/Reinforced/Great + 4 gates), nation uniques (Forgehold, Dawnspire Sanctum, Wardengrove Lodge, Caravanserai), command/armory/siege foundry structures |
| Abilities | 16 = 7 hero skills + 9 shared | Hero: Warhorse, Mend Allies, Call Retinue, Dawn Benediction, Iron Oath, Sandstorm, Hawkeye Volley; shared: Healing Aura, Rally Cry, Poison Cloud, Incendiary Volley, Frost Field, Shield Wall, Campfire Warmth, Command Aura, Siege Sunder |
| Relics | 8 definitions | Aegis Shard, Ancient Crown, Blood Chalice, Iron Seal, Mana Crystal, Storm Feather, Sunstone, Wolf Totem — **not live in matches** |
| Worker specs | 7 | Farmer, Miner, Builder, Lumberjack, Fisherman, Trader, Scholar |
| Heroes | 7 definitions | 4 nation heroes (Dawnmarshal, Warden, Sandblade, Huntmaster) + Knight, Crimson Knight, Vanguard (duel/tests/gallery) |
| AI profiles | 5 definitions | Aggressive Rusher, Economic Boomer, Turtle Defender, Naval Dominator, Arcane (magic); planner default Aggressive Rusher, no UI selector |
| Maps | 5 archetypes × 5 sizes + authored `map.test_valley` | Mainland, Ponds, Island, Sea, Oasis; 2/4/6/8/Huge |
| Weather / events / sites | 9 / 5 / 3 | 4 seasons + 5 weather; 5 map events; Crossroads, River Ford, Old Watch |

Building prerequisites, roles and costs are defined in `data/buildings/*.tres` and enforced by the server (`missing_prerequisite`), UI dimming and AI plan; validator checks the prerequisite graph (`docs/BUILDING_ROLES_AND_PREREQUISITES.md`). All visuals are procedural Godot primitives/materials built in-project (`scripts/presentation/content/`, `docs/ASSET_CREDITS.md`): Model factories build characters, structures, gates, naval, fields, wildlife, props; the original **24-key** `PlaceholderModelFactory` gallery remains for heroes/units/buildings/resources, and review scenes (`building_review`, `sheep_review`, `chat_review`) inspect the expanded catalogue. Gameplay never depends on a specific model.

## Design baseline vs current status

The targets below come from `AGENTS.md` §1.2 and remain the long-term direction; the status column reflects the truth reset (2026-12-28, baseline `f7dad3a`).

| Area | Baseline target | Status |
|---|---|---|
| Camera / selection | RTS camera, click/box select, Shift add | Implemented (60 m zoom ceiling, edge/drag pan, Q/E rotate, focus, control groups, idle/all-army) |
| Local construction & economy | Place buildings, workers gather/build, production | Implemented; cancel/refund/repair gaps remain |
| Permanent base | None; forward settlements | Implemented (Town Center start; Campfire support post) |
| Army orders | Move, attack, attack-move, defend, follow, retreat, hold | Partial: move/attack/stop/stances live; attack-move/Shift queue/patrol/formations pending; follow/retreat/hold data only |
| Skirmish hero | Hero in skirmish with abilities/respawn | Implemented: nation hero, hero mode, 4 skills (7 hero skills total), paid TC recall; no free respawn; RPG/relics pending |
| Match length / modes | 8–15 min; 2v2/FFA; 2–4 players first | Unlimited timed-free matches; local 1v1 vs AI + online 2–8 seat skirmish rooms with teams; competitive balance not playtest-tuned |
| Territory & victory | Capture sites, score, timer, highest score wins | Implemented with **unlimited matches** (no timer win): 3 sites, score target + sudden death + Town Center destruction |
| Match flow | Countdown, resign, rematch, result stats | Resign, rich result stats, local rematch, online rematch readiness, reconnect/AI takeover; no start countdown |
| Content | Baseline 4 heroes, 8 units, 9 buildings | Expanded to 68 units / 40 buildings / 4 nations / 4 ages / 20 techs / 16 abilities / 8 relic defs / 9 weather / 5 events / 7 heroes / 3 sites / 5 map archetypes |
| Hero RPG | — (new rubric category) | Not live: XP/levels/relics pending (data + isolated rules only) |
| Visuals | Low-poly medieval fantasy, readable silhouettes | Procedural primitives/materials (125 models, terrain/water/mountains/VFX/audio synthesis); no external art |
| Scale target | Test 6–8 players before 12+ | 8-slot lobby/server rooms exist; 8-seat human soak and performance budget fixes not verified |

### Planned / pending systems

- **Hero RPG (Wave A):** server-authoritative XP/level curve from kills/objectives, level unlocks/stat bonuses; 8 relics with pickup/acquisition, carry/equip limits, live effects, death drop, HUD/inspect display and network replication; `HeroRpgService` wired into `SkirmishWorld`; AI hero progression policy. (Tracked in `docs/NEXT_TODO.md` #7.)
- **Command layer:** attack-move with acquire/leash/resume, Shift order queue with visible cancellable queue strip, patrol, formations (line/column/wedge/loose), under-attack alerts/pings; network intents where supported.
- **Economy/construction:** cancel construction/production with atomic refund-once, repair, depleted-node auto-retarget + idle worker notification, builder assignment/progress UI, manual gate controls, trade/farm/fish UI clarity.
- **AI:** difficulty/profile selection persisted in setup, counter-composition production, defense/retreat/repair/cancel, fields/farms, capture-site contest, sea/island crossing policy.
- **Balance:** rerun balance loop after COMBAT/mountains/unlimited changes; fix Castle timing/match-end issues (last report 4/5); niche/upgrade parity audit.
- **Network:** snapshot hero cooldown/mana, mid-join research, full queue/rally/field state, local prediction/fog shader, lobby prewarm hitch removal, 3+/8-seat soak, expanded command allowlist, protocol fuzz/soak, threat model.
- **UI/accessibility/onboarding/audio:** live result values (remove `—` where data is authoritative), contrast/text-size audit, colorblind palette/team shapes on world entities/selection/validity overlays, controller/gamepad navigation, guided tutorial/first-match objectives, waveform/loop-seam/clipping checks, positional audio, notification matrix.
- **Platform/release:** Windows runtime smoke on a Windows host/CI runner, code signing/notarization, installer/packaging decision, CI artifacts (see `docs/RELEASE.md`, `docs/RELEASE_CHECKLIST.md`).

## Balance assumptions

- All unit, building, technology, age, ability, relic, worker-spec, nation, hero, AI-profile, weather, event and capture-site tuning lives in data resources under `data/` (custom `Resource` definitions validated on load and by `tools/content_validator.gd`), never in duplicated script constants. AI timing knobs are controller configuration.
- Current numbers are **prototype tuning**, not competitive balance:
  - Latest completed balance loop predates the COMBAT mega-slice, mirrored mountains and unlimited-match change; its report (`docs/BALANCE_REPORT.md`, `docs/BALANCE_LOOP.md`) records 0 composite unit-cost outliers and an earlier AI pacing curve, with Castle timing/match-end issues still open (4/5). Treat those figures as historical until re-run.
  - Worker costs use nation wood/food mixes only (Aurelith 15w+35f, Dunescar 50f, Ironvale 35w+15f, Thornwood 50w); farm 0.35/s, mill 0.6/s; Trader converts half of wood/stone/food to gold +15%, gold 1:1.
  - Legacy duel rooms are intentionally symmetric (Knight vs Crimson Knight, identical stats). Vanguard values remain in data for tests/content validation only.
  - Territory score target defaults to 600 (lobby-selectable; local skirmish uses the non-persisted default). Matches have no time limit.
- Target competitive match length (8–15 minutes, tuned around 12) is still a design goal for planned competitive balance passes; actual unlimited-match length depends on AI profile, map and skill.
- Content definitions use stable IDs (`hero.knight`, `map.test_valley`, `unit.*`, `building.*`, `tech.*`, `age.*`, `site.*`, ...); display names are never identifiers.

## Scope boundaries

The prototype spans a complete local skirmish-vs-AI loop, online dedicated-server skirmish rooms (2–8 seats) with the shared HUD, legacy 1v1 duel rooms/chat tooling, and Linux client/server export + smoke. It does **not** yet include live hero RPG/relics, attack-move/Shift queue/patrol/formations, cancel/refund/repair, AI difficulty selection, automated CI workflow, Windows runtime verification, macOS/console builds, installer/signing, or production-grade multiplayer security/operations. Priorities and acceptance criteria are tracked in [`docs/PROJECT_SCORECARD.md`](PROJECT_SCORECARD.md) (28 categories), [`docs/NEXT_TODO.md`](NEXT_TODO.md) and [`docs/KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md).
