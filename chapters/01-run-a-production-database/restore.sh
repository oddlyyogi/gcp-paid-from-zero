#!/bin/sh
echo "BEGIN;"
echo "CREATE TEMP TABLE saved (LIKE orders);"
echo "COPY saved FROM STDIN;"
cat orders.tsv
printf '%s\n' '\.'
echo "INSERT INTO orders SELECT * FROM saved"
echo "ON CONFLICT (id) DO NOTHING;"
echo "COMMIT;"
