export PGCONNECT_TIMEOUT=2
END=$(( $(date +%s) + 420 ))
while [ $(date +%s) -lt $END ]; do
  timeout 5 psql -qc "INSERT INTO probe DEFAULT VALUES" \
    </dev/null >/dev/null 2>&1 && echo ok || echo FAIL
  sleep 1
done
