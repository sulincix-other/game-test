#!/usr/bin/env python3
"""Repeatable WebGL benchmark harness for Wars of Zurna (Python stdlib only).

Serves a Godot web export directory over localhost, launches a
Chromium-family browser headless (SwiftShader WebGL2 by default), attaches over
a minimal stdlib CDP WebSocket client, captures console/log/network events,
measures boot phases and requestAnimationFrame FPS, and writes screenshots +
a JSON report.

Usage:
  python3 tools/webgl_bench.py --label baseline \\
      --out /tmp/opencode/webgl_bench/baseline
  python3 tools/webgl_bench.py --dir build/web --fps-seconds 5 \\
      --width 1600 --height 900

No third-party Python packages are required. Exit code is non-zero when a
blocking JS/WASM/WebGL/script error, page failure, or load timeout is seen.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import http.server
import json
import os
import secrets
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any, Callable

MIME_TYPES = {
    ".html": "text/html; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".wasm": "application/wasm",
    ".pck": "application/octet-stream",
    ".png": "image/png",
    ".json": "application/json",
    ".css": "text/css; charset=utf-8",
    ".ico": "image/x-icon",
}

CHROMIUM_CANDIDATES = [
    os.environ.get("WEBGL_BENCH_CHROMIUM", ""),
    "/usr/bin/ungoogled-chromium",
    "/home/a/Downloads/ungoogled-chromium_110.0.5481.177-1.1_linux/chrome",
    "/app/chromium/chrome",
    shutil.which("chromium") or "",
    shutil.which("chromium-browser") or "",
    shutil.which("google-chrome") or "",
]

BENCH_INIT_JS = r"""
(() => {
  const bench = {
    t0: performance.now(),
    errors: [],
    consoleErrors: [],
    frames: 0,
    rafIntervals: [],
    longTasks: [],
    lastFrame: 0,
    rafRunning: true,
    glInfo: null,
    contextLost: false,
  };
  window.__zurnaBench = bench;
  window.addEventListener('error', (ev) => {
    bench.errors.push({
      kind: 'error',
      message: String(ev.message || ev.error || 'unknown'),
      source: ev.filename || '',
      line: ev.lineno || 0,
      time: performance.now(),
    });
  }, true);
  window.addEventListener('unhandledrejection', (ev) => {
    bench.errors.push({
      kind: 'unhandledrejection',
      message: String((ev.reason && ev.reason.stack) || ev.reason || 'unknown'),
      time: performance.now(),
    });
  });
  document.addEventListener('webglcontextlost', (ev) => {
    bench.contextLost = true;
    bench.errors.push({
      kind: 'webglcontextlost',
      message: 'WebGL context lost',
      time: performance.now(),
    });
  }, true);
  const origGetContext = HTMLCanvasElement.prototype.getContext;
  HTMLCanvasElement.prototype.getContext = function(type, attrs) {
    const ctx = origGetContext.call(this, type, attrs);
    if (ctx && String(type).indexOf('webgl') === 0 && !bench.glInfo) {
      try {
        const dbg = ctx.getExtension('WEBGL_debug_renderer_info');
        bench.glInfo = {
          version: ctx.getParameter(ctx.VERSION),
          shadingLanguageVersion: ctx.getParameter(ctx.SHADING_LANGUAGE_VERSION),
          vendor: dbg ? ctx.getParameter(dbg.UNMASKED_VENDOR_WEBGL) : ctx.getParameter(ctx.VENDOR),
          renderer: dbg ? ctx.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : ctx.getParameter(ctx.RENDERER),
          maxTextureSize: ctx.getParameter(ctx.MAX_TEXTURE_SIZE),
          contextAttributes: attrs || null,
        };
      } catch (err) {
        bench.glInfo = { error: String(err) };
      }
    }
    return ctx;
  };
  try {
    new PerformanceObserver((list) => {
      for (const entry of list.getEntries()) {
        bench.longTasks.push({
          start: entry.startTime,
          duration: entry.duration,
          name: entry.name,
        });
      }
    }).observe({ entryTypes: ['longtask'] });
  } catch (err) {}
  function rafLoop(ts) {
    if (!bench.rafRunning) return;
    if (bench.lastFrame > 0) {
      const gap = ts - bench.lastFrame;
      bench.rafIntervals.push(gap);
      if (bench.rafIntervals.length > 6000) bench.rafIntervals.shift();
      bench.frames += 1;
    }
    bench.lastFrame = ts;
    requestAnimationFrame(rafLoop);
  }
  requestAnimationFrame(rafLoop);
})();
"""

RESOURCE_AND_NAV_JS = r"""
(() => {
  const nav = performance.getEntriesByType('navigation')[0];
  const resources = performance.getEntriesByType('resource').map((entry) => ({
    name: entry.name,
    initiatorType: entry.initiatorType,
    startTime: entry.startTime,
    responseStart: entry.responseStart,
    responseEnd: entry.responseEnd,
    duration: entry.duration,
    transferSize: entry.transferSize,
    encodedBodySize: entry.encodedBodySize,
    decodedBodySize: entry.decodedBodySize,
  }));
  const statusEl = document.getElementById('status');
  return {
    timeOrigin: performance.timeOrigin,
    now: performance.now(),
    navigation: nav ? {
      domContentLoadedEventEnd: nav.domContentLoadedEventEnd,
      loadEventEnd: nav.loadEventEnd,
      responseStart: nav.responseStart,
      responseEnd: nav.responseEnd,
      transferSize: nav.transferSize,
      encodedBodySize: nav.encodedBodySize,
    } : null,
    statusPresent: !!statusEl,
    canvas: (() => {
      const c = document.getElementById('canvas');
      if (!c) return null;
      const r = c.getBoundingClientRect();
      return { width: c.width, height: c.height, clientWidth: r.width, clientHeight: r.height };
    })(),
    resources,
  };
})()
"""

FPS_JS_TEMPLATE = r"""
(async () => {
  const durationMs = __DURATION_MS__;
  const bench = window.__zurnaBench || { rafIntervals: [], longTasks: [] };
  const gaps = [];
  const startLong = (bench.longTasks || []).length;
  let firstTs = 0;
  let lastTs = 0;
  let frames = 0;
  await new Promise((resolve) => {
    const start = performance.now();
    function tick(ts) {
      if (firstTs === 0) {
        firstTs = ts;
      } else {
        gaps.push(ts - lastTs);
      }
      lastTs = ts;
      frames += 1;
      if (performance.now() - start >= durationMs) {
        resolve();
        return;
      }
      requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
  });
  const span = Math.max(lastTs - firstTs, 0.001);
  const sorted = gaps.slice().sort((a, b) => a - b);
  const percentile = (p) => sorted.length ? sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * p))] : 0;
  const avg = gaps.length ? gaps.reduce((a, b) => a + b, 0) / gaps.length : 0;
  const longTasks = (bench.longTasks || []).slice(startLong);
  return {
    frames,
    durationMs: span,
    fps: gaps.length ? (gaps.length * 1000.0) / span : 0,
    avgFrameMs: avg,
    p95FrameMs: percentile(0.95),
    p99FrameMs: percentile(0.99),
    maxFrameMs: sorted.length ? sorted[sorted.length - 1] : 0,
    framesOver33ms: gaps.filter((g) => g > 33.34).length,
    framesOver50ms: gaps.filter((g) => g > 50.0).length,
    longTaskCount: longTasks.length,
    longTaskTotalMs: longTasks.reduce((a, b) => a + b.duration, 0),
  };
})()
"""


class QuietHandler(http.server.SimpleHTTPRequestHandler):
    """Static file handler with WebGL-friendly headers and correct MIME types."""

    def log_message(self, fmt: str, *args: Any) -> None:
        return

    def guess_type(self, path: str) -> str:
        suffix = Path(path).suffix.lower()
        if suffix in MIME_TYPES:
            return MIME_TYPES[suffix]
        return super().guess_type(path)

    def end_headers(self) -> None:
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cross-Origin-Resource-Policy", "cross-origin")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


def free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.bind(("127.0.0.1", 0))
        return int(sock.getsockname()[1])


class StaticServer:
    def __init__(self, directory: Path) -> None:
        self.directory = directory
        self.port = free_port()
        handler = lambda *args, **kwargs: QuietHandler(  # noqa: E731
            *args, directory=str(directory), **kwargs
        )
        self.httpd = http.server.ThreadingHTTPServer(("127.0.0.1", self.port), handler)
        self.thread = threading.Thread(target=self.httpd.serve_forever, daemon=True)

    def start(self) -> str:
        self.thread.start()
        return f"http://127.0.0.1:{self.port}/"

    def stop(self) -> None:
        try:
            self.httpd.shutdown()
            self.httpd.server_close()
        except Exception:
            pass


class WebSocketError(RuntimeError):
    pass


class MinimalWebSocket:
    """Tiny RFC 6455 text-frame client for local CDP (no third-party deps)."""

    def __init__(self, url: str, timeout: float = 30.0) -> None:
        parsed = urllib.parse.urlparse(url)
        if parsed.scheme != "ws":
            raise WebSocketError(f"unsupported websocket scheme: {parsed.scheme}")
        host = parsed.hostname or "127.0.0.1"
        port = parsed.port or 80
        path = parsed.path or "/"
        if parsed.query:
            path += "?" + parsed.query
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self.sock.settimeout(timeout)
        self._buf = bytearray()
        key = base64.b64encode(secrets.token_bytes(16)).decode("ascii")
        request = (
            f"GET {path} HTTP/1.1\r\n"
            f"Host: {host}:{port}\r\n"
            "Upgrade: websocket\r\n"
            "Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\n"
            "Sec-WebSocket-Version: 13\r\n\r\n"
        )
        self.sock.sendall(request.encode("ascii"))
        response = bytearray()
        while b"\r\n\r\n" not in response:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise WebSocketError("websocket handshake closed")
            response.extend(chunk)
        head, _, rest = bytes(response).partition(b"\r\n\r\n")
        if b" 101 " not in head.split(b"\r\n", 1)[0]:
            raise WebSocketError(f"websocket handshake failed: {head[:200]!r}")
        self._buf.extend(rest)

    def _send_frame(self, opcode: int, payload: bytes) -> None:
        mask = secrets.token_bytes(4)
        length = len(payload)
        header = bytearray([0x80 | opcode])
        if length < 126:
            header.append(0x80 | length)
        elif length < 65536:
            header.append(0x80 | 126)
            header.extend(struct.pack("!H", length))
        else:
            header.append(0x80 | 127)
            header.extend(struct.pack("!Q", length))
        header.extend(mask)
        masked = bytes(payload[i] ^ mask[i % 4] for i in range(length))
        self.sock.sendall(bytes(header) + masked)

    def send_text(self, text: str) -> None:
        self._send_frame(0x1, text.encode("utf-8"))

    def _read_exact(self, count: int) -> bytes:
        while len(self._buf) < count:
            chunk = self.sock.recv(max(4096, count - len(self._buf)))
            if not chunk:
                raise WebSocketError("websocket closed while reading")
            self._buf.extend(chunk)
        data = bytes(self._buf[:count])
        del self._buf[:count]
        return data

    def recv_text(self, timeout: float) -> str:
        self.sock.settimeout(timeout)
        fragments: list[bytes] = []
        while True:
            header = self._read_exact(2)
            fin = (header[0] & 0x80) != 0
            opcode = header[0] & 0x0F
            masked = (header[1] & 0x80) != 0
            length = header[1] & 0x7F
            if length == 126:
                length = struct.unpack("!H", self._read_exact(2))[0]
            elif length == 127:
                length = struct.unpack("!Q", self._read_exact(8))[0]
            mask = self._read_exact(4) if masked else b""
            payload = self._read_exact(length)
            if masked:
                payload = bytes(payload[i] ^ mask[i % 4] for i in range(length))
            if opcode == 0x8:
                raise WebSocketError("websocket closed by peer")
            if opcode == 0x9:
                self._send_frame(0xA, payload)
                continue
            if opcode == 0xA:
                continue
            if opcode in (0x1, 0x2, 0x0):
                fragments.append(payload)
                if fin:
                    return b"".join(fragments).decode("utf-8", errors="replace")

    def close(self) -> None:
        try:
            self._send_frame(0x8, b"")
        except Exception:
            pass
        try:
            self.sock.close()
        except Exception:
            pass


class CDPClient:
    def __init__(self, ws_url: str, on_event: Callable[[str, dict[str, Any]], None]) -> None:
        self.ws = MinimalWebSocket(ws_url)
        self.on_event = on_event
        self._next_id = 1
        self._pending: dict[int, dict[str, Any]] = {}
        self._closed = False

    def _pump_one(self, timeout: float) -> None:
        raw = self.ws.recv_text(timeout)
        message = json.loads(raw)
        if "id" in message:
            self._pending[int(message["id"])] = message
            return
        method = message.get("method", "")
        params = message.get("params", {})
        if method:
            self.on_event(method, params)

    def send(self, method: str, params: dict[str, Any] | None = None, timeout: float = 30.0) -> dict[str, Any]:
        msg_id = self._next_id
        self._next_id += 1
        self.ws.send_text(json.dumps({"id": msg_id, "method": method, "params": params or {}}))
        deadline = time.monotonic() + timeout
        while msg_id not in self._pending:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError(f"CDP timeout waiting for {method}")
            try:
                self._pump_one(min(remaining, 0.5))
            except socket.timeout:
                continue
        response = self._pending.pop(msg_id)
        if "error" in response:
            raise RuntimeError(f"CDP {method} failed: {response['error']}")
        return response.get("result", {})

    def pump(self, timeout: float = 0.05) -> None:
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            remaining = deadline - time.monotonic()
            try:
                self._pump_one(max(0.001, min(remaining, 0.2)))
            except socket.timeout:
                return

    def evaluate(self, expression: str, await_promise: bool = False, timeout: float = 30.0) -> Any:
        result = self.send(
            "Runtime.evaluate",
            {
                "expression": expression,
                "returnByValue": True,
                "awaitPromise": await_promise,
                "userGesture": True,
            },
            timeout=timeout,
        )
        if "exceptionDetails" in result:
            raise RuntimeError(f"JS evaluate exception: {result['exceptionDetails']}")
        remote = result.get("result", {})
        if remote.get("subtype") == "error":
            raise RuntimeError(f"JS evaluate error: {remote.get('description', remote)}")
        return remote.get("value")

    def close(self) -> None:
        self.ws.close()


def decode_png_rgb(data: bytes) -> tuple[int, int, bytes]:
    """Decode an 8-bit non-interlaced RGB/RGBA PNG to packed RGB bytes (stdlib)."""
    import zlib

    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    pos = 8
    width = height = color_type = bit_depth = 0
    idat = bytearray()
    while pos < len(data):
        length = struct.unpack("!I", data[pos:pos + 4])[0]
        chunk_type = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if chunk_type == b"IHDR":
            width, height, bit_depth, color_type, _comp, _filt, interlace = struct.unpack("!IIBBBBB", chunk)
            if bit_depth != 8 or interlace != 0 or color_type not in (2, 6):
                raise ValueError(f"unsupported PNG format depth={bit_depth} type={color_type}")
        elif chunk_type == b"IDAT":
            idat.extend(chunk)
        elif chunk_type == b"IEND":
            break
    channels = 3 if color_type == 2 else 4
    raw = zlib.decompress(bytes(idat))
    stride = width * channels
    out = bytearray(width * height * 3)
    prev = bytearray(stride)
    raw_pos = 0
    out_pos = 0
    for _y in range(height):
        filt = raw[raw_pos]
        raw_pos += 1
        line = bytearray(raw[raw_pos:raw_pos + stride])
        raw_pos += stride
        if filt == 1:
            for i in range(channels, stride):
                line[i] = (line[i] + line[i - channels]) & 255
        elif filt == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 255
        elif filt == 3:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                line[i] = (line[i] + ((left + prev[i]) >> 1)) & 255
        elif filt == 4:
            for i in range(stride):
                a = line[i - channels] if i >= channels else 0
                b = prev[i]
                c = prev[i - channels] if i >= channels else 0
                p = a + b - c
                pa = abs(p - a)
                pb = abs(p - b)
                pc = abs(p - c)
                pred = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pred) & 255
        if channels == 3:
            out[out_pos:out_pos + width * 3] = line
            out_pos += width * 3
        else:
            for x in range(width):
                src = x * 4
                out[out_pos] = line[src]
                out[out_pos + 1] = line[src + 1]
                out[out_pos + 2] = line[src + 2]
                out_pos += 3
        prev = line
    return width, height, bytes(out)


def thumbnail_features(rgb: bytes) -> dict[str, float]:
    total = max(1, len(rgb) // 3)
    warm = 0
    bright = 0
    nonblack = 0
    for index in range(0, len(rgb), 3):
        r = rgb[index]
        g = rgb[index + 1]
        b = rgb[index + 2]
        luma = (r * 299 + g * 587 + b * 114) // 1000
        if luma >= 24:
            nonblack += 1
        if luma >= 120:
            bright += 1
        if r >= 135 and g >= 90 and (r - b) >= 35 and g * 10 >= r * 6:
            warm += 1
    return {
        "warm_ratio": warm / total,
        "bright_ratio": bright / total,
        "nonblack_ratio": nonblack / total,
        "mean_abs": sum(rgb) / max(1, len(rgb)),
    }


def capture_thumbnail(client: CDPClient, width: int, height: int, scale: float = 0.0625) -> tuple[bytes, dict[str, float]]:
    result = client.send(
        "Page.captureScreenshot",
        {
            "format": "png",
            "fromSurface": True,
            "clip": {"x": 0, "y": 0, "width": width, "height": height, "scale": scale},
        },
        timeout=60.0,
    )
    png = base64.b64decode(result["data"])
    _w, _h, rgb = decode_png_rgb(png)
    return png, thumbnail_features(rgb)


def http_json(url: str, method: str = "GET", timeout: float = 10.0) -> Any:
    request = urllib.request.Request(url, method=method)
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return json.loads(response.read().decode("utf-8"))


def resolve_chromium(explicit: str | None) -> str:
    candidates = [explicit or ""] + CHROMIUM_CANDIDATES
    for candidate in candidates:
        if candidate and Path(candidate).exists():
            return candidate
    raise SystemExit("No Chromium-family browser found; pass --chromium /path/to/chrome")


def dir_payload_sizes(directory: Path) -> dict[str, Any]:
    files: dict[str, int] = {}
    total = 0
    for path in sorted(directory.iterdir()):
        if path.is_file():
            size = path.stat().st_size
            files[path.name] = size
            total += size
    zip_path = directory.parent / "WarsOfZurna-web.zip"
    result: dict[str, Any] = {"files": files, "total_bytes": total}
    if zip_path.is_file():
        result["zip_bytes"] = zip_path.stat().st_size
    for key in ("index.wasm", "index.pck", "index.js", "index.html"):
        if key in files:
            result[key.replace(".", "_") + "_bytes"] = files[key]
    return result


def fmt_bytes(value: int | float) -> str:
    size = float(value)
    for unit in ("B", "KiB", "MiB", "GiB"):
        if size < 1024.0 or unit == "GiB":
            return f"{size:.2f} {unit}"
        size /= 1024.0
    return f"{size:.2f} GiB"


class BenchSession:
    def __init__(self, args: argparse.Namespace, out_dir: Path) -> None:
        self.args = args
        self.out_dir = out_dir
        self.console: list[dict[str, Any]] = []
        self.exceptions: list[dict[str, Any]] = []
        self.log_entries: list[dict[str, Any]] = []
        self.network: dict[str, dict[str, Any]] = {}
        self.network_failures: list[dict[str, Any]] = []
        self.crashed = False
        self.t_nav = 0.0

    def on_event(self, method: str, params: dict[str, Any]) -> None:
        if method == "Runtime.consoleAPICalled":
            parts: list[str] = []
            for arg in params.get("args", []):
                if "value" in arg:
                    parts.append(str(arg["value"]))
                elif "description" in arg:
                    parts.append(str(arg["description"]))
                else:
                    parts.append(str(arg.get("type", "")))
            self.console.append({
                "type": params.get("type", ""),
                "text": " ".join(parts),
                "ts": params.get("timestamp"),
                "wall": time.monotonic() - self.t_nav,
            })
        elif method == "Runtime.exceptionThrown":
            details = params.get("exceptionDetails", {})
            exc = details.get("exception", {}) or {}
            self.exceptions.append({
                "text": details.get("text", ""),
                "description": exc.get("description", ""),
                "url": details.get("url", ""),
                "line": details.get("lineNumber", 0),
                "column": details.get("columnNumber", 0),
            })
        elif method == "Log.entryAdded":
            entry = params.get("entry", {})
            self.log_entries.append({
                "level": entry.get("level", ""),
                "source": entry.get("source", ""),
                "text": entry.get("text", ""),
                "url": entry.get("url", ""),
            })
        elif method == "Network.requestWillBeSent":
            request_id = params.get("requestId", "")
            req = params.get("request", {})
            self.network[request_id] = {
                "url": req.get("url", ""),
                "method": req.get("method", ""),
                "start_wall": time.monotonic() - self.t_nav,
            }
        elif method == "Network.responseReceived":
            request_id = params.get("requestId", "")
            response = params.get("response", {})
            entry = self.network.setdefault(request_id, {})
            entry.update({
                "url": response.get("url", entry.get("url", "")),
                "status": response.get("status"),
                "statusText": response.get("statusText", ""),
                "mimeType": response.get("mimeType", ""),
                "protocol": response.get("protocol", ""),
                "fromDiskCache": response.get("fromDiskCache", False),
                "fromServiceWorker": response.get("fromServiceWorker", False),
                "encodedDataLength": response.get("encodedDataLength", 0),
                "response_wall": time.monotonic() - self.t_nav,
            })
        elif method == "Network.loadingFinished":
            request_id = params.get("requestId", "")
            entry = self.network.setdefault(request_id, {})
            entry["finished_wall"] = time.monotonic() - self.t_nav
            entry["transfer_bytes"] = params.get("encodedDataLength", 0)
        elif method == "Network.loadingFailed":
            self.network_failures.append({
                "requestId": params.get("requestId", ""),
                "errorText": params.get("errorText", ""),
                "canceled": params.get("canceled", False),
                "type": params.get("type", ""),
            })
        elif method in ("Inspector.targetCrashed", "Page.javascriptDialogOpening"):
            self.crashed = True

    def sleep_pump(self, client: CDPClient, seconds: float) -> None:
        deadline = time.monotonic() + seconds
        while time.monotonic() < deadline:
            client.pump(min(0.1, max(0.001, deadline - time.monotonic())))

    def take_screenshot(self, client: CDPClient) -> bytes:
        result = client.send("Page.captureScreenshot", {"format": "png", "fromSurface": True}, timeout=90.0)
        return base64.b64decode(result["data"])


def build_browser_command(
    chromium: str, port: int, user_data_dir: Path, width: int, height: int, args: argparse.Namespace
) -> list[str]:
    cmd = [
        chromium,
        "--headless=new",
        "--no-sandbox",
        "--disable-gpu-sandbox",
        "--disable-dev-shm-usage",
        "--hide-scrollbars",
        "--mute-audio",
        "--autoplay-policy=no-user-gesture-required",
        "--disable-background-timer-throttling",
        "--disable-renderer-backgrounding",
        "--disable-backgrounding-occluded-windows",
        "--no-first-run",
        "--no-default-browser-check",
        f"--remote-debugging-port={port}",
        f"--user-data-dir={user_data_dir}",
        f"--window-size={width},{height}",
        "--force-device-scale-factor=1",
    ]
    if args.use_gl:
        cmd.append(f"--use-gl={args.use_gl}")
    if args.use_angle:
        cmd.append(f"--use-angle={args.use_angle}")
    if args.enable_unsafe_swiftshader:
        cmd.append("--enable-unsafe-swiftshader")
    if args.extra_flag:
        cmd.extend(args.extra_flag)
    cmd.append("about:blank")
    return cmd


def wait_for_debug_endpoint(port: int, timeout: float) -> dict[str, Any]:
    deadline = time.monotonic() + timeout
    url = f"http://127.0.0.1:{port}/json/version"
    last_error: Exception | None = None
    while time.monotonic() < deadline:
        try:
            return http_json(url, timeout=2.0)
        except Exception as exc:  # noqa: BLE001
            last_error = exc
            time.sleep(0.1)
    raise TimeoutError(f"Chromium remote debugging endpoint not ready: {last_error}")


def open_page_target(port: int, timeout: float) -> dict[str, Any]:
    deadline = time.monotonic() + timeout
    last_error: Exception | None = None
    while time.monotonic() < deadline:
        try:
            return http_json(f"http://127.0.0.1:{port}/json/new?about:blank", method="PUT", timeout=3.0)
        except Exception as exc:  # noqa: BLE001
            last_error = exc
            time.sleep(0.1)
    raise TimeoutError(f"Could not create Chromium page target: {last_error}")


def run_bench(args: argparse.Namespace) -> int:
    web_dir = Path(args.dir).resolve()
    if not (web_dir / "index.html").is_file():
        raise SystemExit(f"Web export not found at {web_dir}/index.html")
    out_dir = Path(args.out).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    chromium = resolve_chromium(args.chromium)
    server = StaticServer(web_dir)
    base_url = server.start()
    user_data_dir = Path(tempfile.mkdtemp(prefix="zurna-webgl-bench-", dir="/tmp/opencode" if Path("/tmp/opencode").is_dir() else None))
    port = free_port()
    cmd = build_browser_command(chromium, port, user_data_dir, args.width, args.height, args)
    browser_log_path = out_dir / "browser.log"
    browser_log = open(browser_log_path, "wb")
    browser = subprocess.Popen(cmd, stdout=browser_log, stderr=subprocess.STDOUT)
    result: dict[str, Any] = {
        "label": args.label,
        "timestamp": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
        "url": base_url,
        "browser_binary": chromium,
        "browser_command": cmd,
        "viewport": {"width": args.width, "height": args.height},
        "scenario": args.scenario,
        "payload": dir_payload_sizes(web_dir),
    }
    exit_code = 0
    client: CDPClient | None = None
    try:
        version = wait_for_debug_endpoint(port, 20.0)
        result["browser_version"] = version.get("Browser", "")
        result["user_agent"] = version.get("User-Agent", "")
        target = open_page_target(port, 10.0)
        client = CDPClient(target["webSocketDebuggerUrl"], lambda method, params: session.on_event(method, params))
        session = BenchSession(args, out_dir)
        for domain in ("Page", "Runtime", "Log", "Network", "Performance"):
            client.send(f"{domain}.enable")
        client.send("Page.addScriptToEvaluateOnNewDocument", {"source": BENCH_INIT_JS})
        client.send(
            "Emulation.setDeviceMetricsOverride",
            {
                "width": args.width,
                "height": args.height,
                "deviceScaleFactor": 1,
                "mobile": False,
            },
        )
        session.t_nav = time.monotonic()
        client.send("Page.navigate", {"url": base_url})

        # Boot phase: poll status overlay / progress / JS errors without screenshots.
        boot_start = time.monotonic()
        status_hidden_ms: float | None = None
        last_progress: list[float] = []
        poll_js = (
            "JSON.stringify({t:performance.now(),status:!!document.getElementById('status'),"
            "progress:(()=>{const p=document.getElementById('status-progress');return p?[p.value,p.max]:null;})(),"
            "canvas:!!document.getElementById('canvas'),"
            "gl:(window.__zurnaBench&&window.__zurnaBench.glInfo)?window.__zurnaBench.glInfo.renderer:null,"
            "errors:window.__zurnaBench?window.__zurnaBench.errors.length:0})"
        )
        while time.monotonic() - boot_start < args.boot_timeout:
            if browser.poll() is not None:
                result["browser_exited_early"] = browser.returncode
                break
            raw = client.evaluate(poll_js)
            info = json.loads(raw) if raw else {}
            progress = info.get("progress")
            if progress and progress[0] and progress[1] and progress[1] > 0:
                ratio = float(progress[0]) / float(progress[1])
                if not last_progress or ratio - last_progress[-1] >= 0.05 or ratio >= 0.999:
                    last_progress.append(ratio)
            if info.get("errors", 0) > 0 and status_hidden_ms is None:
                break
            if not info.get("status"):
                status_hidden_ms = float(info.get("t", 0.0))
                result["status_hidden_wall_ms"] = round((time.monotonic() - session.t_nav) * 1000.0, 1)
                break
            session.sleep_pump(client, 0.06)
        result["status_hidden_perf_ms"] = status_hidden_ms
        result["progress_samples"] = [round(value, 3) for value in last_progress]
        result["boot_poll_wall_ms"] = round((time.monotonic() - session.t_nav) * 1000.0, 1)

        # Menu paint detection: downscaled screenshot poll. The Godot boot splash
        # is dark/blue while the menu has substantial warm gold UI chrome; frames
        # are classified by warm-pixel ratio to avoid expensive full decodes.
        menu_ready_wall_ms: float | None = None
        menu_ready_perf_ms: float | None = None
        menu_png: bytes | None = None
        shot_times: list[dict[str, Any]] = []
        last_thumb_png: bytes | None = None
        if status_hidden_ms is not None:
            detect_start = time.monotonic()
            while time.monotonic() - detect_start < args.menu_timeout:
                if browser.poll() is not None:
                    result["browser_exited_early"] = browser.returncode
                    break
                thumb_png, features = capture_thumbnail(client, args.width, args.height)
                elapsed_ms = round((time.monotonic() - session.t_nav) * 1000.0, 1)
                last_thumb_png = thumb_png
                entry = {
                    "wall_ms": elapsed_ms,
                    "warm_ratio": round(features["warm_ratio"], 4),
                    "bright_ratio": round(features["bright_ratio"], 4),
                    "nonblack_ratio": round(features["nonblack_ratio"], 4),
                    "sha1": hashlib.sha1(thumb_png).hexdigest()[:12],
                }
                shot_times.append(entry)
                if (
                    features["nonblack_ratio"] >= 0.25
                    and features["warm_ratio"] >= args.ready_warm_ratio
                ):
                    menu_png = session.take_screenshot(client)
                    perf = json.loads(client.evaluate(poll_js) or "{}")
                    menu_ready_perf_ms = float(perf.get("t", 0.0))
                    menu_ready_wall_ms = elapsed_ms
                    result["menu_thumb_features"] = {
                        key: (round(value, 4) if isinstance(value, float) else value)
                        for key, value in features.items()
                    }
                    break
                session.sleep_pump(client, args.menu_poll_interval)
        if last_thumb_png is not None and menu_png is None:
            (out_dir / "boot_pre_menu_thumb.png").write_bytes(last_thumb_png)
        if menu_png is None and status_hidden_ms is not None:
            menu_png = session.take_screenshot(client)
            perf = json.loads(client.evaluate(poll_js) or "{}")
            menu_ready_perf_ms = float(perf.get("t", 0.0))
            menu_ready_wall_ms = round((time.monotonic() - session.t_nav) * 1000.0, 1)
            result["menu_detection_timeout"] = True
        result["menu_ready_wall_ms"] = menu_ready_wall_ms
        result["menu_ready_perf_ms"] = menu_ready_perf_ms
        result["post_status_shots"] = shot_times[:20]

        if menu_png is not None and status_hidden_ms is not None:
            (out_dir / "menu.png").write_bytes(menu_png)

            def click_at(x: float, y: float) -> None:
                for event_type in ("mousePressed", "mouseReleased"):
                    client.send("Input.dispatchMouseEvent", {
                        "type": event_type,
                        "x": x,
                        "y": y,
                        "button": "left",
                        "clickCount": 1,
                    })

            sx = args.width / 1600.0
            sy = args.height / 900.0
            if args.quality_choice != "default":
                session.sleep_pump(client, 0.4)
                click_at(1374.0 * sx, 42.0 * sy)  # Settings button
                session.sleep_pump(client, 0.8)
                click_at(670.0 * sx, 335.0 * sy)  # Graphics quality dropdown
                session.sleep_pump(client, 0.5)
                option_y = {"low": 368.0, "medium": 392.0, "high": 415.0}[args.quality_choice]
                click_at(620.0 * sx, option_y * sy)
                session.sleep_pump(client, 0.7)
                click_at(1271.0 * sx, 786.0 * sy)  # Done
                session.sleep_pump(client, 0.5)
                result["quality_choice_requested"] = args.quality_choice
                (out_dir / "after_quality_choice.png").write_bytes(session.take_screenshot(client))

            if args.scenario == "skirmish":
                session.sleep_pump(client, args.settle_seconds)
                click_at(800.0 * sx, 655.0 * sy)
                session.sleep_pump(client, 1.4)
                result["nation_select_ready"] = True
                has_probe = bool(client.evaluate("typeof window.__zurnaProbe === 'object' && window.__zurnaProbe !== null"))
                probe_before_raw = client.evaluate("JSON.stringify(window.__zurnaProbe||null)") if has_probe else ""
                probe_before = json.loads(probe_before_raw) if probe_before_raw else {}
                start_wall = time.monotonic()
                click_at(1477.0 * sx, 855.0 * sy)
                timeline: list[dict[str, Any]] = []
                skirmish_ready_wall_ms: float | None = None
                skirmish_png: bytes | None = None
                probe_poll_js = (
                    "JSON.stringify({start:(window.__zurnaProbe&&window.__zurnaProbe.loadingStartAtMs)||0,"
                    "finish:(window.__zurnaProbe&&window.__zurnaProbe.loadingFinishAtMs)||0,"
                    "stage:(window.__zurnaProbe&&window.__zurnaProbe.stageText)||'',"
                    "progress:(window.__zurnaProbe&&window.__zurnaProbe.stageProgress)||-1,"
                    "at:(window.__zurnaProbe&&window.__zurnaProbe.updatedAtMs)||0})"
                )
                while time.monotonic() - start_wall < args.skirmish_timeout:
                    if browser.poll() is not None:
                        result["browser_exited_early"] = browser.returncode
                        break
                    elapsed_ms = round((time.monotonic() - start_wall) * 1000.0, 1)
                    if has_probe:
                        probe_raw = client.evaluate(probe_poll_js)
                        info = json.loads(probe_raw) if probe_raw else {}
                        timeline.append({
                            "wall_ms": elapsed_ms,
                            "probe_start_ms": info.get("start", 0),
                            "probe_finish_ms": info.get("finish", 0),
                            "probe_stage": info.get("stage", ""),
                            "probe_progress": info.get("progress", -1),
                        })
                        finish_ms = float(info.get("finish", 0.0))
                        start_ms = float(info.get("start", 0.0))
                        prev_finish = float(probe_before.get("loadingFinishAtMs", 0.0))
                        if finish_ms > 0.0 and start_ms > 0.0 and finish_ms >= start_ms and finish_ms != prev_finish:
                            skirmish_ready_wall_ms = elapsed_ms
                            skirmish_png = session.take_screenshot(client)
                            result["skirmish_ready_perf_ms"] = finish_ms
                            result["skirmish_load_probe_ms"] = round(finish_ms - start_ms, 1)
                            result["skirmish_detect_mode"] = "probe"
                            break
                        session.sleep_pump(client, args.skirmish_poll)
                        continue
                    thumb_png, features = capture_thumbnail(client, args.width, args.height)
                    timeline.append({
                        "wall_ms": elapsed_ms,
                        "warm_ratio": round(features["warm_ratio"], 4),
                        "bright_ratio": round(features["bright_ratio"], 4),
                        "nonblack_ratio": round(features["nonblack_ratio"], 4),
                        "sha1": hashlib.sha1(thumb_png).hexdigest()[:12],
                    })
                    if (
                        features["nonblack_ratio"] >= args.skirmish_ready_nonblack
                        and features["warm_ratio"] >= args.skirmish_ready_warm
                    ):
                        skirmish_ready_wall_ms = elapsed_ms
                        skirmish_png = session.take_screenshot(client)
                        perf = json.loads(client.evaluate(poll_js) or "{}")
                        result["skirmish_ready_perf_ms"] = float(perf.get("t", 0.0))
                        result["skirmish_thumb_features"] = {
                            key: (round(value, 4) if isinstance(value, float) else value)
                            for key, value in features.items()
                        }
                        result["skirmish_detect_mode"] = "pixels"
                        break
                    session.sleep_pump(client, args.skirmish_poll)
                result["skirmish_load_wall_ms"] = skirmish_ready_wall_ms
                result["skirmish_load_timeline"] = timeline[:200]
                result["skirmish_ready_wall_ms"] = (
                    round((time.monotonic() - session.t_nav) * 1000.0, 1)
                    if skirmish_ready_wall_ms is not None else None
                )
                if skirmish_png is not None:
                    (out_dir / "skirmish_ready.png").write_bytes(skirmish_png)
                else:
                    result["skirmish_ready_timeout"] = True
            if args.settle_seconds > 0.0:
                session.sleep_pump(client, args.settle_seconds)
            # Optional click sequence (x,y pairs) executed through CDP mouse input.
            for click in args.click or []:
                parts = [p for p in click.replace(" ", ",").split(",") if p]
                if len(parts) < 2:
                    continue
                x, y = float(parts[0]), float(parts[1])
                wait_ms = float(parts[2]) if len(parts) >= 3 else 500.0
                click_at(x, y)
                session.sleep_pump(client, wait_ms / 1000.0)
            # FPS measurement.
            fps_js = FPS_JS_TEMPLATE.replace("__DURATION_MS__", str(int(args.fps_seconds * 1000.0)))
            try:
                result["fps"] = client.evaluate(fps_js, await_promise=True, timeout=args.fps_seconds + 120.0)
            except Exception as exc:  # noqa: BLE001
                result["fps_error"] = str(exc)
            perf_metrics = client.send("Performance.getMetrics")
            result["performance_metrics"] = {
                metric["name"]: metric["value"] for metric in perf_metrics.get("metrics", [])
            }
            # Final screenshot after FPS / clicks.
            final_png = session.take_screenshot(client)
            (out_dir / "final.png").write_bytes(final_png)
            result["resource_nav"] = client.evaluate(RESOURCE_AND_NAV_JS) or {}
            bench_state = client.evaluate(
                "JSON.stringify({errors:(window.__zurnaBench&&window.__zurnaBench.errors)||[],"
                "glInfo:(window.__zurnaBench&&window.__zurnaBench.glInfo)||null,"
                "contextLost:!!(window.__zurnaBench&&window.__zurnaBench.contextLost),"
                "longTasks:((window.__zurnaBench&&window.__zurnaBench.longTasks)||[]).length})"
            )
            try:
                result["page_state"] = json.loads(bench_state) if bench_state else {}
            except Exception:  # noqa: BLE001
                result["page_state"] = {"raw": bench_state}
            probe_raw = client.evaluate("JSON.stringify(window.__zurnaProbe||null)")
            if probe_raw:
                try:
                    result["debug_probe"] = json.loads(probe_raw)
                except Exception:  # noqa: BLE001
                    result["debug_probe"] = {"raw": probe_raw}
            # Sample DOM text for debugging menu/skirmish state.
            dom_snapshot = client.evaluate(
                "JSON.stringify({title:document.title,visibleText:(document.body?document.body.innerText:'').slice(0,4000)})"
            )
            try:
                result["dom"] = json.loads(dom_snapshot) if dom_snapshot else {}
            except Exception:  # noqa: BLE001
                result["dom"] = {}
        else:
            result["boot_failed"] = True
            try:
                fail_png = session.take_screenshot(client)
                (out_dir / "boot_failed.png").write_bytes(fail_png)
            except Exception:
                pass
    except Exception as exc:  # noqa: BLE001
        result["harness_error"] = f"{type(exc).__name__}: {exc}"
        exit_code = 2
    finally:
        if client is not None:
            try:
                client.close()
            except Exception:
                pass
        try:
            server.stop()
        except Exception:
            pass
        try:
            browser.terminate()
            browser.wait(timeout=5)
        except Exception:
            try:
                browser.kill()
            except Exception:
                pass
        browser_log.close()
        shutil.rmtree(user_data_dir, ignore_errors=True)

    # Flush event collectors into the result.
    if "session" not in locals():
        session = BenchSession(args, out_dir)
    console = session.console
    all_console_errors = [entry for entry in console if entry.get("type") in ("error", "assert")]
    warn_console = [entry for entry in console if entry.get("type") in ("warning", "warn")]
    # Godot's web printErr sends push_warning() blocks through console.error:
    # a "WARNING:" line followed by continuation lines sharing its timestamp.
    # Group those separately from real JS/WASM/WebGL/script errors.
    error_console: list[dict[str, Any]] = []
    godot_warning_lines: list[dict[str, Any]] = []
    godot_warning_blocks = 0
    index = 0
    while index < len(all_console_errors):
        entry = all_console_errors[index]
        text = str(entry.get("text", ""))
        if text.startswith("WARNING:") or text.startswith("USER WARNING:"):
            godot_warning_blocks += 1
            block_wall = entry.get("wall", 0.0)
            godot_warning_lines.append(entry)
            index += 1
            while index < len(all_console_errors):
                follow = all_console_errors[index]
                follow_text = str(follow.get("text", ""))
                if (
                    abs(float(follow.get("wall", 0.0)) - float(block_wall)) <= 0.25
                    and not follow_text.startswith(("ERROR:", "WARNING:", "USER WARNING:", "SCRIPT ERROR:"))
                ):
                    godot_warning_lines.append(follow)
                    index += 1
                else:
                    break
            continue
        error_console.append(entry)
        index += 1
    error_logs = [entry for entry in session.log_entries if entry.get("level") == "error"]
    result["console"] = console
    result["exceptions"] = session.exceptions
    result["log_entries"] = session.log_entries
    result["network"] = list(session.network.values())
    result["network_failures"] = session.network_failures
    result["godot_console_warnings"] = godot_warning_lines
    result["unclassified_console_errors"] = error_console
    result["error_summary"] = {
        "console_errors": len(error_console),
        "godot_warning_blocks": godot_warning_blocks,
        "godot_warning_lines": len(godot_warning_lines),
        "page_exceptions": len(session.exceptions),
        "log_errors": len(error_logs),
        "network_failures": len(session.network_failures),
        "console_warnings": len(warn_console),
        "page_reported_errors": len(result.get("page_state", {}).get("errors", [])),
        "browser_crashed": session.crashed,
    }
    result["ok"] = (
        exit_code == 0
        and "harness_error" not in result
        and not result.get("boot_failed")
        and len(error_console) == 0
        and len(session.exceptions) == 0
        and len(error_logs) == 0
        and len(session.network_failures) == 0
        and not session.crashed
        and result.get("status_hidden_perf_ms") is not None
        and result.get("menu_ready_perf_ms") is not None
        and not result.get("menu_detection_timeout")
    )
    result_path = out_dir / "result.json"
    result_path.write_text(json.dumps(result, indent=2, sort_keys=True), encoding="utf-8")

    print_summary(result, out_dir)
    if not result["ok"]:
        return 1 if exit_code == 0 else exit_code
    return 0


def print_summary(result: dict[str, Any], out_dir: Path) -> None:
    print(f"[webgl-bench] label={result.get('label')} out={out_dir}")
    print(f"[webgl-bench] browser={result.get('browser_version', '?')} binary={result.get('browser_binary')}")
    payload = result.get("payload", {})
    print(
        "[webgl-bench] payload: "
        f"wasm={fmt_bytes(payload.get('index_wasm_bytes', 0))} "
        f"pck={fmt_bytes(payload.get('index_pck_bytes', 0))} "
        f"js={fmt_bytes(payload.get('index_js_bytes', 0))} "
        f"total={fmt_bytes(payload.get('total_bytes', 0))} "
        f"zip={fmt_bytes(payload.get('zip_bytes', 0))}"
    )
    print(
        "[webgl-bench] boot: "
        f"status_hidden={result.get('status_hidden_perf_ms')} ms(perf) "
        f"menu_ready={result.get('menu_ready_perf_ms')} ms(perf) / {result.get('menu_ready_wall_ms')} ms(wall)"
    )
    if result.get("scenario") == "skirmish" or "skirmish_load_wall_ms" in result:
        probe_ms = result.get("skirmish_load_probe_ms")
        print(
            "[webgl-bench] skirmish: "
            f"load={result.get('skirmish_load_wall_ms')} ms(wall after click) "
            f"probe_load={probe_ms} ms "
            f"ready_total={result.get('skirmish_ready_wall_ms')} ms(wall from nav) "
            f"mode={result.get('skirmish_detect_mode', '?')} "
            f"timeout={result.get('skirmish_ready_timeout', False)}"
        )
    fps = result.get("fps") or {}
    if fps:
        print(
            "[webgl-bench] fps: "
            f"avg={fps.get('fps', 0):.2f} frames={fps.get('frames', 0)} "
            f"avg_ms={fps.get('avgFrameMs', 0):.2f} p95_ms={fps.get('p95FrameMs', 0):.2f} "
            f"max_ms={fps.get('maxFrameMs', 0):.2f} long_tasks={fps.get('longTaskCount', 0)}"
        )
    gl = (result.get("page_state") or {}).get("glInfo") or {}
    if gl:
        print(f"[webgl-bench] gl: {gl.get('version')} | {gl.get('renderer')}")
    probe = result.get("debug_probe") or {}
    if probe:
        print(
            "[webgl-bench] probe: "
            f"quality={probe.get('qualityName', probe.get('quality'))} "
            f"render_scale={probe.get('renderScale')} msaa={probe.get('msaa3d')} "
            f"shadows={probe.get('shadowsEnabled')} "
            f"loading_finish={probe.get('loadingFinishAtMs')} ms(perf) "
            f"warmup={probe.get('loadingWarmup', {})}"
        )
    summary = result.get("error_summary", {})
    print(
        "[webgl-bench] errors: "
        f"console={summary.get('console_errors', 0)} exceptions={summary.get('page_exceptions', 0)} "
        f"log={summary.get('log_errors', 0)} network_failures={summary.get('network_failures', 0)} "
        f"warnings={summary.get('console_warnings', 0)} page={summary.get('page_reported_errors', 0)} "
        f"godot_warning_blocks={summary.get('godot_warning_blocks', 0)}"
    )
    if result.get("harness_error"):
        print(f"[webgl-bench] harness_error: {result['harness_error']}")
    print(f"[webgl-bench] ok={result.get('ok')} result={out_dir / 'result.json'}")
    reported_error_ids = {id(entry) for entry in result.get("unclassified_console_errors", [])}
    for entry in result.get("console", []):
        if entry.get("type") in ("error", "assert") and id(entry) in reported_error_ids:
            print(f"  CONSOLE {entry['type']}: {entry.get('text', '')[:500]}")
    for entry in result.get("godot_console_warnings", [])[:1]:
        print(f"  GODOT WARNING (non-fatal): {entry.get('text', '')[:300]}")
    for exc in result.get("exceptions", []):
        print(f"  EXCEPTION: {exc.get('text', '')} {exc.get('description', '')[:400]}")


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Wars of Zurna WebGL benchmark harness")
    parser.add_argument("--dir", default="build/web", help="Exported web directory")
    parser.add_argument("--out", default="/tmp/opencode/webgl_bench/run", help="Output directory")
    parser.add_argument("--label", default="run", help="Run label stored in result.json")
    parser.add_argument("--chromium", default=None, help="Chromium binary path")
    parser.add_argument("--width", type=int, default=1600)
    parser.add_argument("--height", type=int, default=900)
    parser.add_argument("--fps-seconds", type=float, default=5.0)
    parser.add_argument("--settle-seconds", type=float, default=1.0)
    parser.add_argument("--boot-timeout", type=float, default=180.0)
    parser.add_argument("--menu-timeout", type=float, default=20.0)
    parser.add_argument("--menu-poll-interval", type=float, default=0.1)
    parser.add_argument("--ready-warm-ratio", type=float, default=0.01)
    parser.add_argument("--shot-interval", type=float, default=0.2)
    parser.add_argument("--use-gl", default="angle")
    parser.add_argument("--use-angle", default="swiftshader")
    parser.add_argument("--enable-unsafe-swiftshader", action=argparse.BooleanOptionalAction, default=True)
    parser.add_argument("--extra-flag", action="append", default=[])
    parser.add_argument("--click", action="append", default=[], help="Optional click x,y[,wait_ms] after menu")
    parser.add_argument("--scenario", choices=("menu", "skirmish"), default="menu")
    parser.add_argument(
        "--quality-choice",
        choices=("default", "low", "medium", "high"),
        default="default",
        help="Optionally change Graphics quality in the Settings overlay before measuring",
    )
    parser.add_argument("--skirmish-timeout", type=float, default=150.0)
    parser.add_argument("--skirmish-poll", type=float, default=0.5)
    parser.add_argument("--skirmish-ready-warm", type=float, default=0.08)
    parser.add_argument("--skirmish-ready-nonblack", type=float, default=0.38)
    return parser.parse_args(argv)


if __name__ == "__main__":
    sys.exit(run_bench(parse_args(sys.argv[1:])))
