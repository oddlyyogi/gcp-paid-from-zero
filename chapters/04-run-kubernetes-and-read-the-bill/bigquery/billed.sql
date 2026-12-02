SELECT creation_time, statement_type,
  ROUND(total_bytes_processed / POW(2, 40), 4) AS processed_tib,
  ROUND(total_bytes_billed / POW(2, 40), 4) AS billed_tib
FROM `region-us`.INFORMATION_SCHEMA.JOBS_BY_USER
WHERE creation_time > TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 HOUR)
  AND total_bytes_billed > 0
