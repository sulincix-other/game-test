#!/usr/bin/env python3
"""Regenerate docs/CODEBASE_MAP.md from the live filesystem.

Python 3 standard library only. Deterministic (sorted paths, LF output).
Usage:
  python3 tools/generate_codebase_map.py [--out PATH] [--date YYYY-MM-DD]
      [--revision REV] [--root PATH] [--check]

--check exits non-zero when the output file differs from a fresh scan. If
--date/--revision are omitted with --check, the metadata already in the
output file is reused so only structural drift fails the check.
"""

from __future__ import annotations

import argparse
import datetime as _dt
import os
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

EXCLUDED_DIR_NAMES = {".git", ".godot", "__pycache__"}
EXCLUDED_TOP_DIRS = {"build", "dist", "addons"}
EXCLUDED_SUFFIXES = (".uid", ".import", ".pyc")
EXCLUDED_NAMES = {".DS_Store"}
WRAP_WIDTH = 180
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
CLASS_RE = re.compile(r"^class_name\s+([A-Za-z_]\w*)", re.M)
FUNC_TEST_RE = re.compile(r"^func\s+test_\w*", re.M)
TRES_ID_RE = re.compile(r'^[a-z][a-z0-9_]*_id\s*=\s*(?:&)?"([^"]+)"', re.M)
SCRIPT_CLASS_RE = re.compile(r'script_class="([^"]+)"')
EXT_RES_RE = re.compile(r"^\[ext_resource\s+(.+)\]$")
NODE_RE = re.compile(r"^\[node\s+(.+)\]$")
ATTR_RE = re.compile(r'(\w+)="([^"]*)"')
INSTANCE_RE = re.compile(r'instance=ExtResource\("([^"]+)"\)')
SCRIPT_PROP_RE = re.compile(r'^script\s*=\s*ExtResource\("([^"]+)"\)')


def collect_files(root: Path) -> list[str]:
    files: list[str] = []
    for dirpath, dirnames, filenames in os.walk(root):
        rel_dir = Path(dirpath).relative_to(root)
        kept: list[str] = []
        for name in sorted(dirnames):
            if name in EXCLUDED_DIR_NAMES:
                continue
            if rel_dir == Path(".") and name in EXCLUDED_TOP_DIRS:
                continue
            kept.append(name)
        dirnames[:] = kept
        for name in sorted(filenames):
            if name in EXCLUDED_NAMES or name.endswith(EXCLUDED_SUFFIXES):
                continue
            path = Path(dirpath) / name
            if not path.is_file():
                continue
            files.append(path.relative_to(root).as_posix())
    return sorted(files)


def read_text(root: Path, rel: str) -> str:
    try:
        return (root / rel).read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def line_count(text: str) -> int:
    return len(text.splitlines())


def is_test_suite(rel: str) -> bool:
    parts = rel.split("/")
    return (
        len(parts) >= 3
        and parts[0] == "tests"
        and parts[1] != "framework"
        and parts[-1].startswith("test_")
        and parts[-1].endswith(".gd")
    )


def class_name_of(text: str) -> str:
    match = CLASS_RE.search(text)
    return match.group(1) if match else "—"


def git_revision(root: Path) -> str:
    cmd = ["git", "-C", str(root), "rev-parse", "--short", "HEAD"]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    except OSError:
        return "unknown"
    rev = proc.stdout.strip()
    return rev if proc.returncode == 0 and rev else "unknown"


def wrap_items(items: list[str], first: str = "", cont: str = "", sep: str = " · ") -> list[str]:
    if not items:
        return []
    lines: list[str] = []
    current = first + items[0]
    for item in items[1:]:
        if len(current) + len(sep) + len(item) <= WRAP_WIDTH:
            current += sep + item
        else:
            lines.append(current)
            current = cont + item
    lines.append(current)
    return lines


def packed_lines(items: list[str]) -> list[str]:
    return wrap_items(items, "- ", "  ")


def text_block(items: list[str]) -> list[str]:
    return wrap_items(items)


def md_cell(value: str) -> str:
    return value.replace("|", "\\|").replace("\n", " ")


def parse_scene(text: str) -> dict[str, object]:
    ext: dict[str, tuple[str, str]] = {}
    nodes = 0
    root_name, root_type = "?", "?"
    scripts: set[str] = set()
    instances: set[str] = set()
    in_node = False
    for line in text.splitlines():
        ext_match = EXT_RES_RE.match(line)
        if ext_match:
            attrs = dict(ATTR_RE.findall(ext_match.group(1)))
            if "id" in attrs and "path" in attrs:
                ext[attrs["id"]] = (attrs.get("type", ""), attrs["path"])
            in_node = False
            continue
        node_match = NODE_RE.match(line)
        if node_match:
            attrs = dict(ATTR_RE.findall(node_match.group(1)))
            in_node = True
            if nodes == 0:
                root_name, root_type = attrs.get("name", "?"), attrs.get("type", "?")
            nodes += 1
            inst = INSTANCE_RE.search(node_match.group(1))
            if inst and inst.group(1) in ext:
                instances.add(ext[inst.group(1)][1].removeprefix("res://"))
            continue
        if line.startswith("["):
            in_node = False
            continue
        if in_node:
            script = SCRIPT_PROP_RE.match(line)
            if script and script.group(1) in ext:
                path = ext[script.group(1)][1].removeprefix("res://").removeprefix("scripts/")
                scripts.add(path)
    return {"nodes": nodes, "root": f"`{root_name}` [{root_type}]",
            "scripts": sorted(scripts), "instances": sorted(instances)}


def render_summary(files: list[str], root: Path) -> list[str]:
    rows: dict[str, Counter[str]] = defaultdict(Counter)
    totals = Counter()
    for rel in files:
        top = rel.split("/", 1)[0] if "/" in rel else "(root)"
        ext = Path(rel).suffix
        c = rows[top]
        c["files"] += 1
        totals["files"] += 1
        if ext in (".gd", ".tscn", ".tres"):
            key = ext[1:]
            c[key] += 1
            totals[key] += 1
        if ext == ".gd":
            lines = line_count(read_text(root, rel))
            c["gd_lines"] += lines
            totals["gd_lines"] += lines
        if is_test_suite(rel):
            c["tests"] += 1
            totals["tests"] += 1
    out = [
        "## 1. Repository totals by top-level folder",
        "",
        "> Files exclude `.git/`, `.godot/`, `build/`, `dist/`, `addons/` and generated `*.uid` / `*.import` sidecars. "
        "`Tests` counts `tests/**/test_*.gd` suite scripts.",
        "",
        "| Folder | Files | `.gd` | `.tscn` | `.tres` | Tests | `.gd` lines |",
        "|---|---:|---:|---:|---:|---:|---:|",
    ]
    ordered = sorted(k for k in rows if k != "(root)")
    if "(root)" in rows:
        ordered.insert(0, "(root)")
    for top in ordered:
        c = rows[top]
        label = f"`{top}/`" if top != "(root)" else "`(root files)`"
        out.append(
            f"| {label} | {c['files']:,} | {c['gd']:,} | {c['tscn']:,} | "
            f"{c['tres']:,} | {c['tests']:,} | {c['gd_lines']:,} |"
        )
    out.append(
        f"| **Total** | {totals['files']:,} | {totals['gd']:,} | {totals['tscn']:,} | "
        f"{totals['tres']:,} | {totals['tests']:,} | {totals['gd_lines']:,} |"
    )
    return out


def render_scenes(files: list[str], root: Path) -> tuple[list[str], int]:
    scenes = [f for f in files if f.endswith(".tscn")]
    out = ["## 2. Scenes (`.tscn`) inventory", ""]
    if not scenes:
        out.append("No `.tscn` files found.")
        return out, 0
    out += [
        "| Scene | Nodes | Root | Attached scripts | Instanced scenes |",
        "|---|---:|---|---|---|",
    ]
    for rel in scenes:
        info = parse_scene(read_text(root, rel))
        scripts = ", ".join(f"`{s}`" for s in info["scripts"]) if info["scripts"] else "—"
        instances = ", ".join(f"`{s}`" for s in info["instances"]) if info["instances"] else "—"
        out.append(
            f"| `{rel}` | {info['nodes']} | {md_cell(info['root'])} | "
            f"{md_cell(scripts)} | {md_cell(instances)} |"
        )
    return out, len(scenes)


def render_scripts(files: list[str], root: Path) -> tuple[list[str], int, int, int]:
    script_files = [f for f in files if f.startswith("scripts/") and f.endswith(".gd")]
    layers: dict[str, list[tuple[str, int, str]]] = defaultdict(list)
    total_lines = with_class = 0
    for rel in script_files:
        text = read_text(root, rel)
        lines, cls = line_count(text), class_name_of(text)
        total_lines += lines
        with_class += int(cls != "—")
        parts = rel.split("/")
        layer = parts[1] if len(parts) > 2 else "(root)"
        layers[layer].append((rel, lines, cls))
    out = [
        "## 3. Scripts by layer (line counts, `class_name`)", "",
        f"> {len(script_files):,} scripts in `scripts/`, {total_lines:,} lines, "
        f"{with_class:,} with `class_name` (`—` = none). "
        "Paths are relative to each layer directory and sorted by feature folder.", "",
    ]
    if not script_files:
        out.append("No scripts found.")
        return out, 0, 0, 0
    for layer in sorted(layers, key=lambda k: (k == "(root)", k)):
        entries = sorted(layers[layer], key=lambda e: e[0])
        layer_lines = sum(e[1] for e in entries)
        label = "scripts/" if layer == "(root)" else f"scripts/{layer}/"
        out.append(f"### `{label}` — {len(entries):,} scripts, {layer_lines:,} lines")
        items = []
        for rel, lines, cls in entries:
            short = rel[len(label):]
            items.append(f"`{short}` {lines}L `{cls}`" if cls != "—" else f"`{short}` {lines}L —")
        out += packed_lines(items)
        out.append("")
    if out[-1] == "":
        out.pop()
    return out, len(script_files), total_lines, with_class


def resource_id(text: str) -> str:
    match = TRES_ID_RE.search(text)
    return match.group(1) if match else "—"


def render_resources(files: list[str], root: Path) -> tuple[list[str], int]:
    tres_files = [f for f in files if f.endswith(".tres")]
    groups: dict[str, list[tuple[str, str, str]]] = defaultdict(list)
    for rel in tres_files:
        text = read_text(root, rel)
        cls_match = SCRIPT_CLASS_RE.search(text)
        cls = cls_match.group(1) if cls_match else "Resource"
        folder = str(Path(rel).parent).replace("\\", "/")
        groups[folder].append((rel, cls, resource_id(text)))
    out = [
        "## 4. Data resources (`.tres`)", "",
        f"> {len(tres_files):,} resources in {len(groups):,} folders. "
        "Entry format: `file.tres` (`id`); headings show `script_class`.", "",
    ]
    if not tres_files:
        out.append("No `.tres` resources found.")
        return out, 0
    for folder in sorted(groups):
        entries = sorted(groups[folder], key=lambda e: e[0])
        class_counts = Counter(e[1] for e in entries)
        if len(class_counts) == 1:
            cls_label = next(iter(class_counts))
        else:
            cls_label = ", ".join(f"{k}: {v}" for k, v in sorted(class_counts.items()))
        out.append(f"### `{folder}/` — {len(entries):,} resources, {cls_label}")
        items = []
        for rel, cls, rid in entries:
            name = rel.rsplit("/", 1)[-1]
            items.append(f"`{name}` (`{rid}`)" if len(class_counts) == 1
                         else f"`{name}` (`{rid}`, {cls})")
        out += packed_lines(items)
        out.append("")
    if out[-1] == "":
        out.pop()
    return out, len(tres_files)


def render_tests(files: list[str], root: Path) -> tuple[list[str], int, int]:
    test_files = [f for f in files if f.startswith("tests/") and f.endswith(".gd")]
    suites = [f for f in test_files if is_test_suite(f)]
    support = [f for f in test_files if f not in suites]
    texts = {f: read_text(root, f) for f in test_files}
    suite_lines = sum(line_count(texts[f]) for f in suites)
    unit_count = sum(1 for f in suites if f.startswith("tests/unit/"))
    integration_count = sum(1 for f in suites if f.startswith("tests/integration/"))
    total_cases = sum(len(FUNC_TEST_RE.findall(texts[f])) for f in suites)
    out = [
        "## 5. Tests inventory (`tests/**`)", "",
        f"> {len(suites):,} test suites ({unit_count} unit, {integration_count} integration, "
        f"{len(suites) - unit_count - integration_count} other), {suite_lines:,} lines, "
        f"{total_cases} `func test_*` cases; plus {len(support)} framework/runner scripts.", "",
    ]
    if not suites and not support:
        out.append("No test files found.")
        return out, 0, 0
    out += ["### Test suites", ""]
    for rel in sorted(suites):
        out.append(f"- `{rel}` — {line_count(texts[rel])} L, "
                   f"{len(FUNC_TEST_RE.findall(texts[rel]))} tests")
    out.append("")
    if support:
        out += ["### Framework and runners", ""]
        for rel in sorted(support):
            out.append(f"- `{rel}` — {line_count(texts[rel])} L")
        out.append("")
    return out, len(suites), len(test_files)


def render_tools(files: list[str], root: Path) -> tuple[list[str], int]:
    tool_files = [f for f in files if f.startswith("tools/")]
    counts = Counter(Path(f).suffix for f in tool_files)
    ext_summary = ", ".join(f"{v} `{k}`" for k, v in sorted(counts.items()))
    out = ["## 6. Tools inventory (`tools/**`)", "",
           f"> {len(tool_files):,} files ({ext_summary}).", ""]
    if not tool_files:
        out.append("No tool files found.")
        return out, 0
    items = []
    for rel in sorted(tool_files):
        text = read_text(root, rel)
        cls = class_name_of(text) if rel.endswith(".gd") else "—"
        suffix = f", `{cls}`" if cls != "—" else ""
        items.append(f"`{rel}` — {line_count(text)} L{suffix}")
    out += packed_lines(items)
    return out, len(tool_files)


def render_docs(files: list[str], root: Path) -> tuple[list[str], int]:
    doc_files = [f for f in files if f.startswith("docs/")]
    groups: dict[str, list[str]] = defaultdict(list)
    for rel in doc_files:
        groups[str(Path(rel).parent).replace("\\", "/")].append(rel)
    out = [
        "## 7. Docs inventory (`docs/**`)",
        "",
        f"> {len(doc_files):,} files in {len(groups):,} folders.",
        "",
    ]
    if not doc_files:
        out.append("No docs found.")
        return out, 0
    out += ["| Folder | Files | Extensions |", "|---|---:|---|"]
    for folder in sorted(groups):
        ext_counts = Counter(Path(f).suffix or "(none)" for f in groups[folder])
        ext_label = ", ".join(f"`{k}` {v}" for k, v in sorted(ext_counts.items()))
        out.append(f"| `{folder}/` | {len(groups[folder]):,} | {ext_label} |")
    out.append("")
    for folder in sorted(groups):
        names = sorted(f[len(folder) + 1:] for f in groups[folder])
        out.append(f"### `{folder}/` ({len(names)} files)")
        out.append("")
        out.append("```text")
        out += text_block(names)
        out.append("```")
        out.append("")
    if out[-1] == "":
        out.pop()
    return out, len(doc_files)


def extract_metadata(text: str) -> tuple[str | None, str | None]:
    date_match = re.search(r"^> Generated: (\S+)", text, re.M)
    rev_match = re.search(r"^> Revision: `([^`]+)`", text, re.M)
    if rev_match is None:
        rev_match = re.search(r"^> Generated: [^\n]*\| Revision: `([^`]+)`", text, re.M)
    return (date_match.group(1) if date_match else None,
            rev_match.group(1) if rev_match else None)


def generate(root: Path, date_str: str, revision: str) -> str:
    files = collect_files(root)
    summary = render_summary(files, root)
    scenes, scene_count = render_scenes(files, root)
    scripts, script_count, script_lines, with_class = render_scripts(files, root)
    resources, tres_count = render_resources(files, root)
    tests, suite_count, test_gd_count = render_tests(files, root)
    tools, tool_count = render_tools(files, root)
    docs, doc_count = render_docs(files, root)
    total_gd = sum(1 for f in files if f.endswith(".gd"))
    lines = [
        "# Wars of Zurna — Codebase Map (variables, scripts, scenes, data)",
        "",
        "> Auto-generated from the live filesystem by `tools/generate_codebase_map.py`; "
        "do not edit by hand. Regenerate after structural changes.",
        f"> Generated: {date_str} | Revision: `{revision}` | Scope: live tree scan "
        f"({total_gd:,} `.gd`, {scene_count:,} `.tscn`, {tres_count:,} `.tres`).",
        f"> Structural inventory only; runtime wiring, rules and limitations live in "
        "`docs/TECHNICAL_DESIGN.md`, `docs/GAME_DESIGN.md`, `docs/integration/*.md` and `docs/KNOWN_LIMITATIONS.md`.",
        "> Reproducible refresh: `python3 tools/generate_codebase_map.py --date YYYY-MM-DD --revision REV`; "
        "verify with `--check`.",
        "",
    ]
    for section in (summary, scenes, scripts, resources, tests, tools, docs):
        lines.extend(section)
        lines.append("")
    lines.append(
        f"<!-- summary: {script_count} scripts/{script_lines} lines/{with_class} class_names; "
        f"{scene_count} scenes; {tres_count} resources; {suite_count} suites/{test_gd_count} test .gd; "
        f"{tool_count} tool files; {doc_count} docs -->"
    )
    return "\n".join(lines) + "\n"


def parse_args(argv: list[str]) -> argparse.Namespace:
    default_root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description="Regenerate docs/CODEBASE_MAP.md from the live tree.")
    parser.add_argument("--out", default=None, help="output path (default: <root>/docs/CODEBASE_MAP.md)")
    parser.add_argument("--root", default=str(default_root), help="repository root (default: tool's repo)")
    parser.add_argument("--date", default=None, help="ISO date YYYY-MM-DD for the Generated line")
    parser.add_argument("--revision", default=None, help="revision label (default: git short HEAD)")
    parser.add_argument("--check", action="store_true", help="exit 1 if --out differs from a fresh scan")
    args = parser.parse_args(argv)
    if args.date is not None and not DATE_RE.match(args.date):
        parser.error("--date must match YYYY-MM-DD")
    if args.revision is not None and ("\n" in args.revision or "\r" in args.revision):
        parser.error("--revision must be a single line")
    return args


def main(argv: list[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    root = Path(args.root).resolve()
    out_path = Path(args.out) if args.out else root / "docs" / "CODEBASE_MAP.md"
    today = _dt.datetime.now(_dt.timezone.utc).date().isoformat()
    date_str = args.date or today
    revision = args.revision or git_revision(root)

    if args.check:
        if not out_path.exists():
            print(f"missing output: {out_path}", file=sys.stderr)
            return 1
        try:
            existing = out_path.read_bytes().decode("utf-8")
        except (OSError, UnicodeDecodeError) as exc:
            print(f"cannot read {out_path}: {exc}", file=sys.stderr)
            return 1
        if args.date is None or args.revision is None:
            old_date, old_rev = extract_metadata(existing)
            if args.date is None and old_date and DATE_RE.match(old_date):
                date_str = old_date
            if args.revision is None and old_rev:
                revision = old_rev
        expected = generate(root, date_str, revision)
        if existing != expected:
            print(f"out of date: {out_path} (regenerate with tools/generate_codebase_map.py)", file=sys.stderr)
            return 1
        print(f"up to date: {out_path}")
        return 0

    text = generate(root, date_str, revision)
    try:
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_bytes(text.encode("utf-8"))
    except OSError as exc:
        print(f"cannot write {out_path}: {exc}", file=sys.stderr)
        return 1
    print(f"wrote {out_path} ({len(text.splitlines())} lines, {len(text)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
