#!/bin/sh
NAME=$1
shift
WHO=${DB_USER:-app}
HOST=$(gcloud sql instances describe "$NAME" \
  --format='value(ipAddresses[0].ipAddress)')
IMG=mirror.gcr.io/library/postgres:17
PG="-e PGPASSWORD -e PGHOST=$HOST -e PGUSER=$WHO"
PG="$PG -e PGDATABASE=shop -e PGSSLMODE=require"
REMOTE="read -r PGPASSWORD; export PGPASSWORD"
REMOTE="$REMOTE; docker run --rm -i $PG $IMG $*"
secret() {
  if [ "$WHO" = app ]; then cat ~/.shop-pw
  else gcloud sql generate-login-token; fi
}
{ secret; cat; } | gcloud compute ssh sql-client \
  --zone=us-central1-a --tunnel-through-iap \
  --quiet --command="$REMOTE"
