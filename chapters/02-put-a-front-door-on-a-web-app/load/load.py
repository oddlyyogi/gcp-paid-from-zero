"""Load tester that always stops: all three caps are required."""
import argparse
import collections
import ssl
import threading
import time
import urllib.error
import urllib.request
from urllib.parse import urlparse
HARD = {"max_gib": 120, "max_requests": 2_000_000,
        "max_seconds": 4 * 3600}

def allowed(url):
    host = urlparse(url).hostname or ""
    return host == "127.0.0.1" or host.endswith(".cloud.goog")

def run(url, max_gib, max_requests, max_seconds, threads=4,
        insecure=False):
    if not allowed(url):
        raise SystemExit("not our host: 127.0.0.1 or *.cloud.goog")
    caps = {"max_gib": max_gib, "max_requests": max_requests,
            "max_seconds": max_seconds}
    for k, v in caps.items():
        if not 0 < v <= HARD[k]:
            raise SystemExit(f"{k}: above 0, at most {HARD[k]}")
    cap, lock = int(max_gib * 2**30), threading.Lock()
    end = time.monotonic() + max_seconds
    s = {"bytes": 0, "started": 0}
    codes, lat = collections.Counter(), []
    ctx = ssl._create_unverified_context() if insecure else None
    def work():
        while True:
            with lock:
                if (s["started"] >= max_requests or s["bytes"] >= cap
                        or time.monotonic() >= end):
                    return
                s["started"] += 1
            t = time.monotonic()
            try:
                with urllib.request.urlopen(url, timeout=30,
                                            context=ctx) as r:
                    code = r.status
                    while time.monotonic() < end and (b := r.read(65536)):
                        with lock:
                            s["bytes"] += len(b)
                            over = s["bytes"] >= cap
                        if over:
                            break
            except urllib.error.HTTPError as e:
                code = e.code
            except OSError:
                code = "error"
            with lock:
                codes[code] += 1
                lat.append(time.monotonic() - t)
    ts = [threading.Thread(target=work) for _ in range(threads)]
    for t in ts:
        t.start()
    for t in ts:
        t.join()
    lat.sort()

    def p(q):
        i = min(len(lat) - 1, int(len(lat) * q))
        return round(lat[i] * 1000, 1) if lat else None
    return {"requests": s["started"],
            "gib": round(s["bytes"] / 2**30, 4),
            "codes": dict(codes), "p50_ms": p(.5), "p95_ms": p(.95)}

if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("url")
    a.add_argument("--max-gib", type=float, required=True)
    a.add_argument("--max-requests", type=int, required=True)
    a.add_argument("--max-seconds", type=float, required=True)
    a.add_argument("--threads", type=int, default=4)
    v = a.parse_args()
    print(run(v.url, v.max_gib, v.max_requests, v.max_seconds,
              min(v.threads, 64)))
