SELECT ts, ts - lag(ts) OVER (ORDER BY ts) AS gap
FROM probe ORDER BY gap DESC NULLS LAST LIMIT 1;
