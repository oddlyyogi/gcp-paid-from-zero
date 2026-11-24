import glob, importlib.util, json, os, threading, unittest, urllib.request, urllib.error
from http.server import ThreadingHTTPServer
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def mod(p):
    s = importlib.util.spec_from_file_location(os.path.basename(p)[:-3], os.path.join(ROOT, p)); m = importlib.util.module_from_spec(s); s.loader.exec_module(m); return m
app, load, bq = mod("app/main.py"), mod("load/load.py"), mod("bigquery/capped.py")
app.IMAGE_MB = 2
class T(unittest.TestCase):
    @classmethod
    def setUpClass(c):
        c.srv = ThreadingHTTPServer(("127.0.0.1", 0), app.Shop); threading.Thread(target=c.srv.serve_forever, daemon=True).start(); c.u = f"http://127.0.0.1:{c.srv.server_port}"
    @classmethod
    def tearDownClass(c): c.srv.shutdown(); c.srv.server_close()
    def get(s, p):
        try: r = urllib.request.urlopen(s.u + p); return r.status, r.read(), r.headers
        except urllib.error.HTTPError as e:
            with e: return e.code, e.read(), e.headers
    def test_pages(s):
        s.assertEqual(s.get("/healthz")[0], 200); s.assertEqual(len(json.loads(s.get("/api/products")[1])), 3); s.assertEqual(s.get("/nope")[0], 404); s.assertEqual(s.get("/api/work?n=x")[0], 400)
    def test_cache(s):
        c, b, h = s.get("/static/a.jpg"); s.assertEqual(len(b), 2 << 20); s.assertIn("public", h["Cache-Control"]); s.assertEqual(s.get("/")[2]["Cache-Control"], "no-store")
    def test_request_cap(s): s.assertEqual(load.run(s.u + "/", 1, 25, 20)["requests"], 25)
    def test_byte_cap(s):
        r = load.run(s.u + "/static/a.jpg", 10 / 1024, 10000, 30, 2); s.assertLess(r["gib"], 11 / 1024); s.assertGreaterEqual(r["gib"], 9.9 / 1024)
    def test_time_cap(s):
        import time; t = time.monotonic(); load.run(s.u + "/", 1, 2_000_000, 2); s.assertLess(time.monotonic() - t, 6)
    def test_other_host_and_limits(s):
        for a in (("https://example.com/", 1, 1, 1), (s.u, 500, 1, 1), (s.u, 1, 1, 0)):
            with s.assertRaises(SystemExit): load.run(*a)
    def test_bq_caps(s):
        s.assertEqual(bq.decide(5, 10, 100, 0), ""); s.assertIn("cap", bq.decide(11, 10, 100, 0)); s.assertIn("total", bq.decide(5, 10, 100, 96))
if __name__ == "__main__": unittest.main()
