# Release, Export & Packaging

This document covers producing and smoke-testing Bannerfall release builds. Current version: **0.1.0** (`prototype`), engine **Godot 4.8 stable** (verified with `4.8.stable.official.6b1d9928d`).

## 1. Requirements

- Godot **4.8 stable** binary (`GODOT_BIN`, default `/home/a/test/Godot_v4.8-stable_linux.x86_64`).
- Export templates matching the engine version exactly. Godot resolves templates from `$XDG_DATA_HOME/godot/export_templates/<major>.<minor>.<status>/` (default `~/.local/share/godot/export_templates/4.8.stable/`). Templates for another version (for example `4.1.3.stable`) cannot export 4.8 projects.
- `bash`, `coreutils` (`stat`, `du`, `timeout`, `unzip`, `curl`) and `python3` (optional, used only to pick a free TCP port for the smoke test).
- Release builds write to `build/` (git-ignored). Exported binaries and templates are never committed.

## 2. Version and build stamp

`BuildInfo` (`scripts/infrastructure/build_info.gd`) is the single read-only source for version metadata:

| Field | Source | Example |
|---|---|---|
| Version | `ProjectSettings` `application/config/version` (`project.godot` `config/version`) | `0.1.0` |
| Build label | `bannerfall/build_label` setting when present, else constant `BUILD_LABEL` | `prototype` |
| Engine | `Engine.get_version_info().string` | `4.8.stable.official.6b1d9928d` |
| Commit | `BANNERFALL_BUILD_COMMIT` env var, else `git rev-parse --short HEAD` when `.git` is next to the project, else `dev` | `bba811c` / `dev` |

- The main menu top-bar `VersionLabel` is refreshed from `BuildInfo.menu_version_text()` (`PROTOTYPE  ·  v0.1.0`).
- `BuildInfo.summary()` renders `Bannerfall v0.1.0 (prototype) | Godot <engine> | commit <commit>` for logs and smoke output.
- `tools/export_*.sh` and `tools/release_smoke.sh` export `BANNERFALL_BUILD_COMMIT` (from git when available). Exported binaries do not contain `.git`, so they report `dev` at runtime unless `BANNERFALL_BUILD_COMMIT` is set in the environment.
- When bumping the version, update `project.godot` `config/version`, the Windows preset versions, `tests/unit/test_release_config.gd` (`EXPECTED_VERSION`) and this document.

## 3. Export presets (`export_presets.cfg`)

| Preset | Platform | Output | Notes |
|---|---|---|---|
| `Linux Client` | `Linux` (x86_64) | `build/Bannerfall.x86_64` | Single file, embedded PCK, runnable, main scene `res://scenes/menus/main_menu.tscn` |
| `Windows Client` | `Windows Desktop` (x86_64) | `build/Bannerfall.exe` | Single file, embedded PCK, `application/modify_resources=false` |
| `Linux Dedicated Server` | `Linux` (x86_64) | `build/BannerfallServer.x86_64` | Single file, embedded PCK, `dedicated_server=true`, `custom_features="dedicated_server"` |

Common preset settings:

- `export_filter="all_resources"`, `script_export_mode=2` (compressed binary tokens), PCK encryption off, no custom templates (`custom_template/debug=""`, `custom_template/release=""`).
- `exclude_filter="tests/*,docs/*,tools/*,source_archives/*,*.md,AGENTS.md,export_presets.cfg"`: test, doc, tool and markdown files are not shipped. `data/`, `scenes/`, `scripts/`, `assets/`, `project.godot` and the compiled `project.binary` are kept.
- `application/run/main_scene` is **not** an export option in Godot 4.8, so all presets keep `res://scenes/menus/main_menu.tscn` as the project main scene. The dedicated server binary carries the `dedicated_server` feature tag; `MainMenu.apply_launch_args()` checks `BuildInfo.is_dedicated_server_build()` first and immediately routes to `res://scenes/server/dedicated_server.tscn`, so the server binary needs no `--dedicated-server` flag and its user arguments go straight to `DedicatedServerConfig`.

## 4. Installing matching export templates

Official archive (Godot builds repository, 4.8-stable release, verified reachable on 2026-12-28, ~1.35 GB):

```bash
curl -fL -o /tmp/Godot_v4.8-stable_export_templates.tpz \
  "https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz"
DEST="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/4.8.stable"
mkdir -p "$DEST"
unzip -j -o /tmp/Godot_v4.8-stable_export_templates.tpz \
  'templates/version.txt' 'templates/icudt_godot.dat' \
  'templates/linux_release.x86_64' 'templates/linux_debug.x86_64' \
  'templates/windows_release_x86_64.exe' 'templates/windows_debug_x86_64.exe' \
  'templates/windows_release_x86_64_console.exe' 'templates/windows_debug_x86_64_console.exe' \
  -d "$DEST"
chmod +x "$DEST/linux_release.x86_64" "$DEST/linux_debug.x86_64"
cat "$DEST/version.txt"   # must print: 4.8.stable
```

- The archive is extracted only into the user's template directory, never into the repository.
- The Godot builds release page did not publish a separate `SHA256-SUMS.txt` asset for 4.8-stable at the time of writing; verify you downloaded from `github.com/godotengine/godot-builds` and check `version.txt` after extraction.
- Export scripts check for the required template files before invoking Godot. If they are missing, the scripts print the expected directory, the missing files, any mismatched installed template directories and these install steps, then exit with code **3**.
- The dedicated server preset uses the same Linux x86_64 template as the Linux client.

## 5. Export commands

```bash
# Export every preset (imports once, ~20 s)
tools/export_all.sh

# Export one target (linux | windows | server)
tools/export_linux.sh
tools/export_windows.sh
tools/export_dedicated_server.sh
tools/export_all.sh server

# Overrides
GODOT_BIN=/path/to/Godot_v4.8-stable_linux.x86_64 tools/export_all.sh
PROJECT_DIR=/path/to/checkout tools/export_linux.sh
```

Each script:

1. Resolves the project root from its own location, reads the project version and short git commit.
2. Validates `GODOT_BIN` and the matching template directory.
3. Runs `godot --headless --path . --import` once (skipped for child scripts via `BF_SKIP_IMPORT=1`), logging to `build/logs/import.log`.
4. Runs `godot --headless --path . --export-release "<preset>" "<output>"`, logging to `build/logs/export_<target>.log`.
5. Fails (exit 1) if the artifact is missing/empty or the export log contains engine/script errors, then prints artifact sizes (`du -h` + exact bytes).

Exit codes: `0` success, `1` export failure, `2` tool/configuration error, `3` matching export templates missing.

## 6. Launching exported builds

```bash
# Linux client: main menu
./build/Bannerfall.x86_64

# Linux client: skirmish vs AI directly (user args go after --)
./build/Bannerfall.x86_64 -- --skirmish --nation=aurelith --enemy-nation=ironvale

# Headless client checks (menu and skirmish boot, then quit)
./build/Bannerfall.x86_64 --headless --quit-after 45
./build/Bannerfall.x86_64 --headless --quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale

# Exported dedicated server (boots dedicated_server.tscn directly; user args after --)
./build/BannerfallServer.x86_64 --headless -- --port=7000 --max-rooms=16 --ready-file=/tmp/bannerfall_ready --verbose
```

Dedicated server user arguments (parsed by `DedicatedServerConfig`): `--port=N`, `--max-rooms=M`, `--max-players=K`, `--server-name=NAME`, `--ready-file=PATH` (atomically writes `ready port=<p> max_rooms=<n>` after bind), `--reconnect-timeout=SECONDS`, `--verbose`. If binding fails the server exits with code 1. See `docs/DEDICATED_SERVER.md` for protocol details.

Windows artifact: `build/Bannerfall.exe` is a Windows x86_64 GUI executable with an embedded PCK. Run it on Windows 10/11 x86_64; user arguments use the same `--` convention. It cannot be executed on the Linux build host.

## 7. Release smoke test

```bash
tools/release_smoke.sh
```

With matching templates installed, the script:

1. Imports the project and exports `build/Bannerfall.x86_64` and `build/BannerfallServer.x86_64` (export once per run; set `SMOKE_REBUILD=0` to reuse existing binaries).
2. Boots the exported client headless in the main menu (`--quit-after 45`) and in a skirmish (`--quit-after 180 -- --skirmish --nation=aurelith --enemy-nation=ironvale`).
3. Starts the exported dedicated server headless with a free port (or `SMOKE_PORT`), waits up to 15 s for `--ready-file`, verifies the `ready port=<p>` content and the `listening port=<p>` log line, checks the process is alive, then stops it.
4. Fails if any process exits non-zero or logs `SCRIPT ERROR`, `ERROR:`, `Parse Error`, `Compile Error` or `Failed to load`.
5. Prints per-check `[PASS]`/`[FAIL]` lines, artifact sizes and the log directory `build/logs/`.

Without matching templates, the same script prints the template installation help, runs a fallback flow (headless import, `--export-pack "Linux Client" build/Bannerfall.pck`, PCK boot through the Godot editor binary via `--main-pack` for menu + skirmish, and the project dedicated server scene from `res://scenes/server/dedicated_server.tscn`), reports the fallback result and exits **3** so callers can distinguish "partial verification only" from a passing packaged smoke. `Windows Client` is exported by `tools/export_windows.sh` but never executed by the Linux smoke test.

## 8. Clean checkout checklist

```bash
/home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --import
tools/export_all.sh
tools/release_smoke.sh
SUITES="res://tests/unit/test_release_config.gd,res://tests/unit/test_main_menu.gd" \
  /home/a/test/Godot_v4.8-stable_linux.x86_64 --headless --path . --script res://tests/run_suites.gd
```

## 9. Cross-platform notes

- **Linux x86_64 client/server:** exported, booted headless and smoke-tested on the Linux build host.
- **Windows x86_64 client:** exported with the official template. Runtime behavior on Windows is unverified here. `application/modify_resources=false` keeps CLI exports deterministic without `rcedit`, so the executable icon and version resources are not embedded even though `application/product_name`/`file_description`/version options are present. To embed them, install `rcedit`, point Godot's `rcedit` editor setting at it, set `application/modify_resources=true` in the `Windows Client` preset options, and re-export.
- **macOS:** no preset; would need the macOS template plus signing/notarization setup, which is out of scope for the current milestone.
- No installer, auto-updater, crash reporter or code signing is configured for any platform.

## 10. Known limitations

- Export templates must match the engine version exactly; a mismatched template directory produces exit code 3 with instructions.
- Exported builds report commit `dev` unless `BANNERFALL_BUILD_COMMIT` is set at runtime.
- The menu exit in headless mode logs `WARNING: 2 ObjectDB instances were leaked at exit`; this is pre-existing and not treated as a smoke failure (warnings are counted and printed).
- At the time of writing, the exported dedicated server loads `scripts/networking/dedicated/duel_room_simulation.gd` and `scripts/networking/skirmish/skirmish_room_simulation.gd` with `free()` calls that Godot 4.8 rejects at export-precompile time (`Function "free()" not found in base self`). The server still binds and passes the ready-file check, but the smoke test reports those log errors until the calls are changed to `queue_free()`. See `docs/integration/release_export.md`.
- No packaged skirmish multiplayer (RTS network) build exists yet; the exported server hosts dedicated 1v1 duel and skirmish room protocols as described in `docs/DEDICATED_SERVER.md`.
