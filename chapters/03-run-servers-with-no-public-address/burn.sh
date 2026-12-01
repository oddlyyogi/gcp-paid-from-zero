#!/bin/bash
LIST="gcloud compute instance-groups managed list-instances web-mig"
FMT="csv[no-heading](instance.basename(),instance.scope(zones).segment(0))"
LOAD="for i in 1 2; do nohup timeout 480 yes >/dev/null 2>&1 & done"
for row in $($LIST --region=us-central1 --format="$FMT"); do
  gcloud compute ssh "${row%,*}" --zone="${row#*,}" --tunnel-through-iap \
    --strict-host-key-checking=no --quiet --command="$LOAD"
done
