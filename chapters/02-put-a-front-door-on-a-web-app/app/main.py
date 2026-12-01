"""A tiny shop: product list, cacheable images,
a health check and a CPU-heavy page. Standard library only."""
import hashlib
import json
import os
import signal
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse
VERSION = os.environ.get("VERSION", "1")
PRODUCTS = [{"id": 1, "name": "Lamp"}, {"id": 2, "name": "Chair"},
            {"id": 3, "name": "Desk"}]
IMAGE_MB = int(os.environ.get("IMAGE_MB", "8"))
CHUNK = hashlib.sha256(b"shop").digest() * 32768  # 1 MiB

def burn(n):
    x = b"x"
    for _ in range(min(n, 400000)):
        x = hashlib.sha256(x).digest()
    return x.hex()[:8]

class Shop(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def reply(self, code, body, kind="application/json",
              cache="no-store"):
        data = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", cache)
        self.end_headers()
        self.wfile.write(data)
    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/health":
            return self.reply(200, "ok", "text/plain")
        if url.path == "/":
            text = f"shop version {VERSION}\n"
            return self.reply(200, text, "text/plain")
        if url.path == "/api/products":
            return self.reply(200, json.dumps(PRODUCTS))
        if url.path == "/api/work":
            n = parse_qs(url.query).get("n", ["20000"])[0]
            if not n.isdigit():
                return self.reply(400, json.dumps(
                    {"error": "n must be a number"}))
            return self.reply(200, json.dumps({"digest": burn(int(n))}))
        if url.path.startswith("/static/"):
            return self.image()
        return self.reply(404, json.dumps({"error": "not found"}))
    def image(self):
        self.send_response(200)
        self.send_header("Content-Type", "image/jpeg")
        self.send_header("Content-Length", str(IMAGE_MB * 1048576))
        self.send_header("Cache-Control", "public, max-age=3600")
        self.end_headers()
        for _ in range(IMAGE_MB):
            self.wfile.write(CHUNK)

    def log_message(self, *args):
        pass

if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *a: sys.exit(0))
    port = int(os.environ.get("PORT", "8080"))
    ThreadingHTTPServer(("", port), Shop).serve_forever()
