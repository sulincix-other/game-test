# ADR 0002: Duel combat, intent-only AI, and listen-server multiplayer

- **Status:** Accepted, **partially superseded (2026-12-27)** — the local 1v1 duel vs AI and the LAN listen-server client entry were removed; see [integration/duel_removal.md](../integration/duel_removal.md)
- **Date:** 2026-12-27
- **Scope:** local 1v1 duel vs AI, HUD duel extension, main menu, first listen-server 1v1 multiplayer slice
- **Related:** `AGENTS.md` §3, §7, §9, §10, §11, §13, §15, §22; `docs/TECHNICAL_DESIGN.md`; `docs/NETWORKING.md`; `docs/GAME_DESIGN.md`; [ADR 0001](0001-local-host-authority-and-procedural-test-map.md)

> **Superseding note (2026-12-27, later same day):** the player-facing local Duel vs Computer (`PrototypeMatch`, `scenes/match/prototype_match.tscn`) and LAN listen-server duel (`NetworkDuel`, `scenes/match/network_duel.tscn`, menu Host/Join fields, `--host`/`--join` flags) were removed, and Online Rooms on the headless dedicated server is the only networked mode. Decisions that **still hold**: centralized `CombatRules`/`CombatService`/`DuelMatchService`, `DuelCommandEndpoint`/`LocalDuelCommandEndpoint`/`NetworkClientCommandEndpoint`, intent-only `DuelAiController` (now used for dedicated-room AI takeover), the `DuelNetworkBridge`/`DuelSnapshot`/`CommandRateLimiter` protocol helpers (reused by dedicated rooms and unit tests), `PrototypeInputController`, `MatchHud` team panels/result overlay, `HeroDefinition` attack fields and procedural gallery. Decisions **superseded**: `PrototypeMatch` and `NetworkDuel` no longer exist; the main menu has no duel/LAN entries and no address/port validation; `NetworkLaunchConfig` is no longer written by `MainMenu`; the listen-server host/guest flow and its no-reconnect session policy are retired in favour of the dedicated server's lobby/reconnect/AI-takeover flow (`docs/DEDICATED_SERVER.md`, `docs/MULTIPLAYER_RECONNECT.md`).

## Context

The M0/M1 foundation (ADR 0001) had one locally controlled Knight and a `HeroCommandService` seam, but no opponent, combat, match result, main menu, or network transport. The next requirement was for Wars of Zurna to be playable both **against the computer** and **in multiplayer**, while preserving server authority, data-driven content, typed/testable code, and the option to move to a dedicated server later.

Constraints and risks:

- Multiplayer must never trust client-supplied outcomes (health, damage, positions, cooldowns, ownership, results).
- The solo mode must be playable without any network peer; the multiplayer mode must share the same gameplay rules rather than fork them.
- A full dedicated-server export/lobby stack is M6+ work; a first multiplayer slice should prove the authority/RPC boundary end-to-end without overbuilding.
- Combat and AI numbers belong in data resources; AI must not cheat by mutating state.
- Existing tests and the overall project must stay runnable, and the menu must not break tests that load scenes directly by path.

## Decision

### 1. Centralized combat in domain/application layers

- **`CombatRules`** (pure domain, `scripts/domain/combat/combat_rules.gd`) owns flat XZ distance, attack-range checks, hostility (`distinct non-zero owner_peer_id`), attack-stat validation, and damage resolution from `HeroDefinition`.
- **`CombatService`** (application `Node`) registers heroes, validates attack intents (`request_attack`), stores per-attacker targets, enforces `attack_interval` cooldowns, issues chase move orders through `HeroCommandService` when out of range, applies `attack_damage` only through `HeroState.apply_damage`, and emits `attack_order_accepted/rejected/resolved/ended`. Death and target validity are checked each tick; attacks end exactly once.
- **`DuelMatchService`** watches both heroes' authoritative `died` signals and emits `match_ended(outcome)` exactly once (`player_won`, `player_lost`, `draw`). Presentation never compares health to decide a winner.
- `HeroDefinition` gained validated `attack_damage`, `attack_range`, `attack_interval` fields; all three duel heroes are `.tres` definitions.

### 2. One intent endpoint abstraction, local and network implementations

- **`DuelCommandEndpoint`** (RefCounted base) defines the only intent API: `request_move(hero, destination)`, `request_stop(hero)`, `request_attack(attacker, target)`, `cancel_attack(hero)`.
- **`LocalDuelCommandEndpoint`** orchestrates `HeroCommandService` and `CombatService` locally: an accepted attack stops previous movement; an accepted move or stop cancels the active attack; rejected requests never interrupt existing orders.
- **`NetworkClientCommandEndpoint`** implements the same interface as a wire proxy: it validates local ownership/session state and sends intent-only RPCs to the host, never applying orders locally.
- `PrototypeInputController` was rewritten to consume the endpoint interface, filter selection to `local_owner_id`, map right-click hostile hero → attack and ground → move, map `X` → stop, and gate all world input with `set_commands_enabled(bool)`. It is shared by local and network matches.
- `PrototypeMatch` and `NetworkDuel` are composition roots only; they wire services, entities, input, HUD, and (for network) transport.

### 3. Local AI is an intent-only controller

- **`DuelAiController`** controls the red Vanguard in the solo duel. It waits `initial_delay_seconds = 0.75`, evaluates on a slow `retarget_interval_seconds = 0.4` tick, and only calls `CombatService.request_attack(ai_hero, opponent)`; chase movement, cooldown, damage, and death are handled by the same services as the player.
- The AI has no access to health/cooldowns/outcomes beyond checking liveness/active target, never mutates state directly, cancels its attack when disabled or when the match ends, and is absent from multiplayer scenes.
- Solo balance is intentionally player-favored: Knight 100 HP / 5.5 m/s / 18 dmg / 1.9 m / 0.9 s vs Vanguard 80 HP / 4.6 m/s / 12 dmg / 1.9 m / 1.1 s. AI timing knobs are exported controller configuration, not unique combat stats.

### 4. Multiplayer uses an ENet listen server with a single RPC bridge

- **Topology for this slice:** host process = authoritative listen server + slot 1 (Knight); one guest = slot 2 (Crimson Knight). `ENetMultiplayerPeer.create_server(port, 1)` / `create_client(address, port)`, default port `7000`. This is a deliberate stepping stone to a dedicated server, not the final topology.
- **Fairness:** new balanced `data/heroes/crimson_knight.tres` + `scenes/entities/heroes/crimson_knight.tscn` with mirrored Knight stats (100 HP, 5.5 m/s, 18 dmg, 1.9 m, 0.9 s); the weaker Vanguard stays solo-only.
- **Single RPC boundary:** all RPCs live on `DuelNetworkBridge` (node `NetworkBridge` under `NetworkDuel`). Client → server RPCs are `submit_move(Vector3)`, `submit_stop()`, `submit_attack(target_slot: int)`; they are `any_peer`, `call_remote`, `reliable`, channel 0. Server → client RPCs are `session_started(int)`, `feedback(String, bool)`, `match_ended(int, Dictionary)` on reliable channel 0 and `state_snapshot(Dictionary)` on `unreliable_ordered` channel 1 at 20 Hz.
- **Authority:** only the host creates `HeroCommandService`, `CombatService`, `DuelMatchService`, and `LocalDuelCommandEndpoint`. Remote intents enter through the bridge, are authenticated by `multiplayer.get_remote_sender_id()` against the single admitted peer (never a payload field), rate-limited by `CommandRateLimiter` (20 requests/s sliding 1 s window), payload-validated (finite bounded destination, target slot 1..2), mapped from the authenticated sender to slot 2, and then passed to the same `LocalDuelCommandEndpoint`; the host services remain the only source of gameplay truth.
- **Guest presentation:** guest hero bodies have physics disabled; the guest validates snapshots with `DuelSnapshot.parse` (exact schema, seq, two slots, finite bounded numbers, health 0..max), ignores stale seqs, interpolates poses (`1 - exp(-12*delta)` position, `lerp_angle` on `VisualRoot.rotation.y`), and mirrors health downward only via `HeroState.apply_damage(current - replicated_health)` so HUD/death signals stay coherent. Snapshots carry no winner; `match_ended(winner_slot, final_snapshot)` is reliable and drives the guest overlay.
- **Session/disconnect policy for the duel:** host waits with a 2 s repeating toast; guest connects with a 6 s timeout; failures show `HOST FAILED` / `CONNECTION FAILED`; guest leaving shows host `OPPONENT LEFT`; host leaving shows guest `DISCONNECTED`; no reconnect, no AI takeover, no fabricated winner on disconnect. `Enter` on any terminal overlay returns to the main menu (or emits `return_to_menu_requested()` when the scene is embedded in tests). `_exit_tree()` closes the peer, disconnects multiplayer signals, resets bridge state, and resets `NetworkLaunchConfig`.
- **Launch intent:** `MainMenu` validates address/port, writes plain boot parameters to static `NetworkLaunchConfig`, and changes scene; `NetworkDuel` consumes and resets them. `MainMenu` becomes `project.godot`'s `main_scene`, with `--host`, `--join`, `--gallery` CLI shortcuts parsed from user args. Tests can set `navigation_enabled = false` to assert navigation signals without replacing the test scene.

### 5. HUD and presentation extension

- `MatchHud` gained a top-right enemy panel, team-accent styling (`set_team_style`), `show_enemy` / `clear_enemy`, and a full-screen modal result overlay (`show_match_result`, `hide_match_result`, `is_result_visible`, `set_result_prompt`) that consumes mouse input while visible. Own/enemy panels stay read-only views of `HeroState`.
- The HUD hint now mentions attacking the enemy hero; the result overlay's Enter prompt is configurable so local duel says "Press Enter to duel again" while network duels say "Press Enter to return to menu".
- `TestValleyMap.get_opposing_spawn_position()` spawns the opponent 5 m past the bounds centre in line with the player spawn (`(4, 3)`) instead of the far corner, keeping the duel compact. Terrain vertex colors are converted from sRGB to linear for the GL Compatibility renderer so the low-poly palette keeps its intended contrast.

### 6. Content gallery remains presentation-only

- `PlaceholderModelFactory`, character/structure factories, a cached `PlaceholderPalette`, and `ContentGallery` provide 24 distinct primitive-only models (4 heroes, 8 units, 9 buildings, 3 resources) with stable keys and a showroom scene. They are legal project-authored placeholders with distinct silhouettes and no gameplay rules; only the duel heroes have `HeroDefinition` resources and runtime scenes. The gallery is reachable via `-- --gallery`, not a main-menu button.

## Consequences and trade-offs

### Positive

- Both required play modes work from one main menu and share the same combat/rules code, data definitions, input controller, and HUD.
- All combat/AI/match logic is testable headlessly at domain/application layers; local and network integration tests exercise real scenes.
- Client intent/authority separation is enforced by transport-level sender authentication and real two-process tests, not just conventions.
- Endpoint abstraction isolates future command types (abilities, build, train) and lets dedicated-server ingress reuse the same service layer.
- Procedural placeholder content gives visual variety for all baseline heroes/units/buildings/resources without licensing debt.

### Negative / trade-offs

- **Listen server is not a trusted referee.** The host is also a player and can cheat; acceptable for LAN/friendly play and tests, not competitive integrity. Dedicated server export remains M6 work.
- **Protocol is duel-specific and narrow.** One remote client, slots 1/2, two heroes, no lobby/reconnect/rematch. Adding economy/army commands will require request IDs, atomic-spend semantics, and broader validation.
- **Guest has no prediction/rollback.** Its own hero is interpolated from 20 Hz snapshots, adding up to ~50 ms visual delay; acceptable for a prototype, revisit for responsiveness.
- **Unreliable snapshots** can drop; convergence relies on the next snapshot. Reliable events carry session start, feedback, and match end.
- **`NetworkDuel` composition root is large** (~950 lines) and runs presentation nodes on the host even when launched headless. It should be split into a server session controller and presentation wiring when dedicated-server work starts.
- **Solo AI is simple:** one tactic (engage and attack) with fixed timing; no dodging, kiting, or abilities yet.
- **Balance is placeholder:** solo is asymmetric by design; multiplayer is mirrored. Neither is tuned for competitive play beyond the duel.
- **No audio/animations/VFX:** feedback is text/overlay/selection-ring only; combat hits are not animated beyond movement/yaw.

## Follow-up / revisit triggers

1. When starting dedicated-server export (M6): extract host orchestration from `NetworkDuel`, make slot 1 optionally remote/non-playing, and keep the `DuelNetworkBridge` RPC paths stable.
2. When adding a second remote client, armies, or economy/construction/production commands: generalize slots/allowlists/rate limits, add request IDs/idempotency, and define reconnect/disconnect handover policy in match rules.
3. If high-latency play becomes a target: add client prediction/reconciliation for the local hero or raise snapshot rate; add latency/packet-loss test tooling.
4. When replacing placeholder art: keep gameplay APIs/data keys unchanged and update `docs/ASSET_CREDITS.md` per intake rules.
5. If `NetworkDuel` or `MatchHud` grows further, split by responsibility (server session controller, client replication view) rather than adding more branches to one script.
