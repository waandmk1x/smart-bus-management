"""Máy chủ dashboard: API JSON chỉ-đọc + file tĩnh. Chỉ dùng thư viện chuẩn + pymysql."""
import importlib.util
import json
import os
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse

import pymysql

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("dashboard_queries", os.path.join(HERE, "dashboard-queries.py"))
Q = importlib.util.module_from_spec(spec)
spec.loader.exec_module(Q)

_TYPES = {"html": "text/html", "js": "text/javascript", "css": "text/css"}
STATIC = {"/" + n: (n, _TYPES[n.rsplit(".", 1)[1]] + "; charset=utf-8")
          for n in ("dashboard.js", "dashboard-config.js", "dashboard-map.js", "dashboard-panel.js",
                    "dashboard.css", "dashboard-map.css")}
STATIC["/"] = ("index.html", "text/html; charset=utf-8")

# Nhiều người xem cùng lúc (công khai) vẫn chỉ tốn ~1 truy vấn/giây cho mỗi API, không phải 1 truy vấn/người/2 giây
CACHE_TTL_S = 1.0
_cache = {}


def cached(key, fn):
    now = time.monotonic()
    hit = _cache.get(key)
    if hit and now - hit[0] < CACHE_TTL_S:
        return hit[1]
    body = json.dumps(fn(), separators=(",", ":"), default=str, ensure_ascii=False).encode()
    _cache[key] = (now, body)
    return body


class Handler(BaseHTTPRequestHandler):
    def _send(self, code, body, ctype="application/json; charset=utf-8", cache="no-store"):
        if not isinstance(body, bytes):
            body = json.dumps(body, separators=(",", ":"), default=str, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", cache)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        url = urlparse(self.path)
        if url.path in STATIC:
            name, ctype = STATIC[url.path]
            with open(os.path.join(HERE, name), "rb") as f:
                return self._send(200, f.read(), ctype, "no-cache")
        if not url.path.startswith("/api/"):
            return self._send(404, {"error": "không tìm thấy"})
        try:
            if url.path == "/api/segments":
                body = Q.segments()
                return self._send(200, body, cache="public, max-age=300" if body != b"[]" else "no-store")
            if url.path == "/api/traffic":
                return self._send(200, cached("traffic", Q.traffic))
            if url.path == "/api/buses":
                return self._send(200, cached("buses", Q.buses))
            if url.path == "/api/kpi":
                return self._send(200, cached("kpi", Q.kpi))
            return self._send(404, {"error": "không tìm thấy"})
        except pymysql.Error as e:  # DB lỗi/timeout -> 503, server vẫn sống
            print("DB lỗi:", type(e).__name__, e, file=sys.stderr)
            return self._send(503, {"error": "cơ sở dữ liệu tạm thời không khả dụng"})
        except Exception as e:
            print("Lỗi:", repr(e), file=sys.stderr)
            return self._send(500, {"error": "lỗi máy chủ"})

    def log_message(self, fmt, *args):  # chỉ log lỗi, tránh ồn mỗi 2 s
        if args and str(args[1]).startswith(("4", "5")):
            super().log_message(fmt, *args)


if __name__ == "__main__":
    port = int(os.environ.get("DASH_PORT", "8090"))
    ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()  # trong container; compose chỉ publish 127.0.0.1
