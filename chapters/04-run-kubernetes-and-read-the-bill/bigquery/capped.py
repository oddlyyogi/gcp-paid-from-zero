"""Run one BigQuery query under a byte cap. Dry run first, then a billed cap, then a total cap kept in a ledger file.

python3 capped.py PROJECT query.sql --cap-tib 0.6 --total-tib 11 [--run]
"""
import argparse
import json
import os
import subprocess
import sys

TIB = 2**40
LEDGER = os.environ.get("BQ_LEDGER", "bq-ledger.json")


def bq(project, sql, *flags):
    cmd = ["bq", "--quiet", "--headless", f"--project_id={project}", "--format=json", "query", "--use_legacy_sql=false", "--nouse_cache", *flags, sql]
    r = subprocess.run(cmd, capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode:
        raise SystemExit("bq failed: " + (r.stdout + r.stderr)[-300:])
    return r.stdout


def spent():
    return sum(json.load(open(LEDGER))) if os.path.exists(LEDGER) else 0


def decide(dry, cap, total, used):
    if dry > cap:
        return f"refused: {dry / TIB:.3f} TiB is over the cap of {cap / TIB:.3f} TiB"
    if used + dry > total:
        return f"refused: the total would pass {total / TIB:.3f} TiB"
    return ""


def main():
    a = argparse.ArgumentParser()
    a.add_argument("project"); a.add_argument("sql")
    a.add_argument("--cap-tib", type=float, required=True); a.add_argument("--total-tib", type=float, required=True)
    a.add_argument("--run", action="store_true")
    v = a.parse_args()
    sql, cap, total = open(v.sql).read(), int(v.cap_tib * TIB), int(v.total_tib * TIB)
    dry = int(json.loads(bq(v.project, sql, "--dry_run"))["statistics"]["totalBytesProcessed"])
    print(f"dry run: {dry / TIB:.4f} TiB, about ${dry / TIB * 6.25:.2f} at list price")
    why = decide(dry, cap, total, spent())
    if why:
        sys.exit(why)
    if not v.run:
        return print("dry run only, nothing billed")
    rows = json.load(open(LEDGER)) if os.path.exists(LEDGER) else []
    json.dump(rows + [dry], open(LEDGER, "w"))  # written before the query, so a crash still counts it
    print(bq(v.project, sql, f"--maximum_bytes_billed={cap}")[:1500])


if __name__ == "__main__":
    main()
