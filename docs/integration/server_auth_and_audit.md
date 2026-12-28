# Dedicated Server Optional Password & Persistent Audit Trail

Status: implemented and verified on the working tree over HEAD `350a4de`
(2026-12-28). This change hardens the LAN/self-hosted dedicated server with an
**optional shared-secret join gate** and an **optional sanitized audit file**.
It does **not** add accounts, per-user identity, TLS/`wss`, or hosted
authentication.

## What changed

| Area | Implementation |
|---|---|
| Server config | `DedicatedServerConfig` adds sanitized/bounded `password` (≤128 printable non-control chars, empty = open LAN), `audit_file` (empty = disabled), `audit_max_bytes`, `audit_max_backups`. Flags: `--password=<value>` / `--password <value>` (env `WARS_OF_ZURNA_SERVER_PASSWORD`), `--audit-file=<path>` (env `WARS_OF_ZURNA_AUDIT_FILE`), `--audit-max-bytes`, `--audit-max-backups`. CLI flags override env. Passwords are never written to ready files, `[dedicated]` verbose lines, logs, audit records, metrics or player-facing errors. |
| Join gate | New pure `DedicatedServerAuth` helper (`scripts/networking/dedicated/dedicated_server_auth.gd`): open mode auto-accepts legacy peers (`STATE_OPEN`), locked mode requires exact password via constant-time `ReconnectPolicy.tokens_equal`, strict payload type/length/control checks, duplicate attempts ignored, malformed attempts counted, 5 attempts / 10 s per-peer sliding window then lock, wrong password locks the peer. |
| Bridge handshake | `DedicatedServerBridge` exposes reliable `submit_authenticate(password)` (client wrapper `request_authenticate`) and authoritative `auth_result(ok, code, message)` (client signal `auth_result_received`). Every lobby/room/chat/match/ack/resume/hello RPC is gated on authentication before signals or registry calls. Unauthenticated players never receive room-list broadcasts. A locked peer is ignored and scheduled for transport disconnect after 500 ms server clock (`DedicatedServer._process_auth_disconnects`). Empty-password servers still accept the default client handshake (`""`) and legacy direct-RPC peers. |
| Client/UI | `DedicatedRoomClient.connect_to_server(..., password = "")` sends auth before hello on fresh connect and reconnect, maps `invalid_password` to `"Incorrect server password."`, fails closed without sending hello and clears the in-memory secret. `DedicatedConnectionState.server_password` carries the secret in memory only across scene hand-offs for reconnect; `reset()`/explicit disconnect clear it (never persisted to disk). `ServerBrowser` adds a masked optional password `LineEdit` (`PasswordInput`, max 128, empty default) and passes it to lobby launches. `SkirmishLobby.prepare_launch`/`start_from_launch` forward it in-memory. |
| Persistent audit | `DedicatedServerOps.record_audit` invokes an optional `audit_sink`; `DedicatedServer` wires it to `DedicatedServerLog.write_audit_entry`, which appends allowlist-redacted `t=<ms> event=<code> seq=... key=value ...` lines to the configured audit file. Reuses `DedicatedServerLog` size rotation/backups/240-byte line cap; drops sensitive keys (`token`, `password`, `auth`, `name`, `chat`, `text`, `message`, ...) before formatting. Auth audit events are `auth_success` / `auth_failed` with `actor`, `reason` (`invalid_password`, `invalid_payload`, `rate_limited`) and never the password. Existing room lifecycle/kick/transfer/drain events flow through the same sink. Invalid paths return false and set `last_error` without crashing. |
| Transport fuzz | `NetworkTransport._is_ipv6_like` hardened for leading/trailing single colons, multiple `::`, over-long groups and compression bounds; `sanitize_address` still rejects control/bidi/scheme/path/injection chars, overlong hosts and out-of-range ports. |

## Verification evidence

Commands run with `/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path .`
unless noted. Only targeted suites were run.

| Check | Result |
|---|---|
| `SUITES="res://tests/unit/test_dedicated_auth.gd,res://tests/integration/test_dedicated_auth_and_audit.gd"` | **7/7 PASS** — config flags/env/precedence/sanitize, bridge auth wiring open/locked/re-evaluation, payload shape/constant-time verify, auth gate open/wrong/malformed/oversize/duplicate/rate-limit/lock, audit append/redaction/rotation/disabled-default/invalid-path, server audit sink + env, password never in audit/metrics/gate/ready file. |
| `SUITES="res://tests/unit/test_server_auth_client_ui.gd,res://tests/unit/test_network_transport.gd"` | **8/8 PASS** — browser masked field default/launch/1280 layout/auth feedback, memory-only password reset, client auth handshake success/failure, transport IPv6/control/overlong/port fuzz. |
| `SUITES="res://tests/unit/test_dedicated_server_config.gd,res://tests/unit/test_dedicated_ops.gd,res://tests/unit/test_dedicated_bridge_protocol.gd"` | **20/20 PASS** (existing config/ops/bridge behavior preserved with password unset). |
| `SUITES="res://tests/unit/test_dedicated_bridge_protocol.gd,res://tests/unit/test_dedicated_moderation_bridge.gd,res://tests/integration/test_dedicated_moderation_ops.gd,res://tests/integration/test_dedicated_reconnect_flow.gd,res://tests/unit/test_security_fuzz.gd"` | **29/29 PASS** (existing moderation/ops/reconnect/security suites). |
| `SUITES="res://tests/unit/test_network_transport.gd,res://tests/integration/test_server_browser_ux_ui.gd,res://tests/integration/test_skirmish_lobby_ui.gd"` | 17/18 PASS first run; only `test_server_browser_skirmish_entries_launch_lobby` failed because `pending_launch` gained an empty `password` key. Fixed (omit key when empty), reran ONLY that method with `TEST_FILTER="test_server_browser_skirmish_entries_launch_lobby"` → **1/1 PASS**. |
| `SKIRMISH_TEST_PORT=47921 SKIRMISH_TEST_LOG_DIR=/tmp/opencode/check_skirmish_logs timeout 180 bash tests/multiplayer/run_skirmish_room_test.sh` | **PASS** — real WebSocket server/client 3-client room + reconnect test with no password configured (alpha 45 / beta 50 / gamma 23 checks, exits 0; shell `MARKER shell result PASS`). |
| Real server process probe (ad-hoc runner, both transports) | Server launched on WS `47931` and ENet `47932` with `--password=right-secret-77`. Wrong password probe: `FAILED error='Incorrect server password.' code=invalid_password` on both transports. Correct password probe: `PASS phase=in_lobby` with `transport=websocket` and `transport=enet`. No password bytes appeared in server logs. |

## Honest residual limits

- **Plaintext shared secret.** `--password` travels inside unencrypted `ws://`
  WebSocket/TCP or ENet UDP packets during the handshake (and on reconnect).
  It is a shared room gate, not user authentication or encryption; use a
  firewall/VPN or a TLS `wss` reverse proxy for untrusted networks.
- **No accounts/per-user identity.** One shared password; no user names,
  roles, password rotation, password hashing at rest (it lives in process
  config memory/CLI/env), or revocation UI. Operators must restart with a new
  flag/env to rotate it.
- **Per-peer brute-force limit only.** Auth attempts are bounded (5/10 s) per
  transport peer id and wrong passwords lock that connection; reconnect gets a
  new peer id, so a determined attacker across reconnects is not globally
  throttled. There is no per-IP/global lockout, CAPTCHA, delay, or persistent
  ban list. Constant-time compare avoids content timing leaks for equal-length
  inputs; length mismatch returns early (length is not treated as secret).
- **Audit file is local append-only.** Single-process line append with size
  rotation (`max_bytes`/`max_backups`), no fsync/durability guarantee, no
  syslog/JSON/shipping/tamper-evident chain, no retention policy, and no
  remote audit API. Path comes only from operator CLI/env; invalid paths fail
  safely (write returns false, `last_error` set) and do not crash. Rotation is
  not safe against multiple processes writing the same file.
- **Not profiled / not run.** WebSocket server load/soak with password/
  audit-file enabled was not profiled; full suite, hosted CI, exports and
  Windows runtime were not rerun in this slice. Real WS/ENet password probes
  used a temporary non-committed script; committed tests cover gate/logic and
  UI in-process plus existing real WS no-password room harness.
