#!/bin/bash
# Commands of this chapter, one by one. They create PAID resources: set a budget first and delete everything after.
: "${PROJECT_ID:?set PROJECT_ID first}"
gcloud services enable run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com compute.googleapis.com servicemanagement.googleapis.com
gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')-compute@developer.gserviceaccount.com" --role=roles/run.builder --format=none
gcloud run deploy shop --source=app --region=us-central1 --ingress=internal-and-cloud-load-balancing --allow-unauthenticated --max-instances=3 --quiet
curl -s -o /dev/null -w "%{http_code}\n" "$(gcloud run services describe shop --region=us-central1 --format='value(status.url)')"
gcloud compute addresses create shop-ip --global
gcloud compute network-endpoint-groups create shop-neg --region=us-central1 --network-endpoint-type=serverless --cloud-run-service=shop
gcloud compute backend-services create shop-be --global --load-balancing-scheme=EXTERNAL_MANAGED
gcloud compute backend-services add-backend shop-be --global --network-endpoint-group=shop-neg --network-endpoint-group-region=us-central1
gcloud compute url-maps create shop-map --default-service=shop-be --global
gcloud compute url-maps import shop-redirect --source=edge/redirect.yaml --global --quiet
LB_IP=$(gcloud compute addresses describe shop-ip --global --format="value(address)")
sed -e "s/PROJECT_ID/$PROJECT_ID/" -e "s/LB_IP/$LB_IP/" edge/openapi.yaml.tpl > openapi.yaml
gcloud endpoints services deploy openapi.yaml
NAME="api.endpoints.$PROJECT_ID.cloud.goog"
gcloud compute ssl-certificates create shop-cert --domains="$NAME" --global
gcloud compute target-https-proxies create shop-https --url-map=shop-map --ssl-certificates=shop-cert --global
gcloud compute target-http-proxies create shop-http --url-map=shop-redirect --global
gcloud compute forwarding-rules create shop-443 --global --load-balancing-scheme=EXTERNAL_MANAGED --address=shop-ip --target-https-proxy=shop-https --ports=443
gcloud compute forwarding-rules create shop-80 --global --load-balancing-scheme=EXTERNAL_MANAGED --address=shop-ip --target-http-proxy=shop-http --ports=80
gcloud compute ssl-certificates describe shop-cert --global --format="value(managed.status)"
until [ "$(gcloud compute ssl-certificates describe shop-cert --global --format='value(managed.status)')" = ACTIVE ]; do sleep 30; done; echo ACTIVE
until curl -s -o /dev/null "https://$NAME/"; do sleep 20; done; echo ready
curl -s --retry 5 --retry-all-errors "https://$NAME/"
curl -s --retry 5 --retry-all-errors "https://$NAME/api/products"; echo
curl -s -D - -o /dev/null "http://$NAME/" | grep -i -E "^(http|cache-control|age|location)"
curl -s --retry 5 --retry-all-errors -o /dev/null -w "%{http_code} %{size_download} %{time_total}\n" "https://$NAME/static/lamp.jpg"
gcloud compute backend-services update shop-be --global --enable-cdn --cache-mode=CACHE_ALL_STATIC --default-ttl=3600 --max-ttl=86400 --client-ttl=3600
until curl -s -D - -o /dev/null "https://$NAME/static/lamp.jpg" | grep -qi "^age:"; do sleep 15; done; echo cached
for i in 1 2 3 4; do curl -s -D - -o /dev/null "https://$NAME/static/lamp.jpg" | grep -i -E "^(http|cache-control|age|location)"; sleep 3; done
curl -s -o /dev/null -w "%{http_code} %{size_download} %{time_total}\n" "https://$NAME/static/lamp.jpg"
curl -s -D - -o /dev/null "https://$NAME/api/products" | grep -i -E "^(http|cache-control|age|location)"
gcloud compute url-maps invalidate-cdn-cache shop-map --path='/static/*' --global
curl -s -D - -o /dev/null "https://$NAME/static/lamp.jpg" | grep -i -E "^(http|cache-control|age|location)"
curl -s -o /dev/null -w "%{http_code}\n" -G --data-urlencode "id=1' OR '1'='1" "https://$NAME/api/products"
gcloud compute security-policies create shop-armor --type=CLOUD_ARMOR
gcloud compute security-policies rules create 1000 --security-policy=shop-armor --expression="evaluatePreconfiguredWaf('sqli-v33-stable')" --action=deny-403
gcloud compute security-policies rules create 1100 --security-policy=shop-armor --expression="evaluatePreconfiguredWaf('xss-v33-stable')" --action=deny-403
gcloud compute security-policies rules create 2000 --security-policy=shop-armor --src-ip-ranges='*' --action=throttle --rate-limit-threshold-count=100 --rate-limit-threshold-interval-sec=60 --conform-action=allow --exceed-action=deny-429 --enforce-on-key=IP
gcloud compute backend-services update shop-be --global --security-policy=shop-armor
until [ "$(curl -s -o /dev/null -w "%{http_code}\n" -G --data-urlencode "id=1' OR '1'='1" "https://$NAME/api/products")" != 200 ] && [ "$(curl -s -o /dev/null -w "%{http_code}\n" -G --data-urlencode "q=<script>alert(1)</script>" "https://$NAME/api/products")" != 200 ]; do sleep 20; done; echo changed
curl -s -o /dev/null -w "%{http_code}\n" -G --data-urlencode "id=1' OR '1'='1" "https://$NAME/api/products"
curl -s -o /dev/null -w "%{http_code}\n" -G --data-urlencode "q=<script>alert(1)</script>" "https://$NAME/api/products"
curl -s -o /dev/null -w "%{http_code}\n" "https://$NAME/api/products"
gcloud compute instances create load --zone=us-central1-a --machine-type=e2-standard-2 --image-family=debian-12 --image-project=debian-cloud --boot-disk-size=10GB --max-run-duration=6h --instance-termination-action=DELETE
gcloud compute scp load/load.py load:load.py --zone=us-central1-a --quiet
gcloud compute ssh load --zone=us-central1-a --quiet --command="python3 load.py https://$NAME/api/products --max-gib 1 --max-requests 300 --max-seconds 50 --threads 4"
gcloud compute ssh load --zone=us-central1-a --quiet --command="python3 load.py https://$NAME/static/lamp.jpg --max-gib 100 --max-requests 50000 --max-seconds 3600 --threads 8"
gcloud compute instances delete load --zone=us-central1-a --quiet
gcloud compute forwarding-rules delete shop-443 shop-80 --global --quiet
gcloud compute target-https-proxies delete shop-https --global --quiet && gcloud compute target-http-proxies delete shop-http --global --quiet
gcloud compute ssl-certificates delete shop-cert --global --quiet && gcloud compute url-maps delete shop-map shop-redirect --global --quiet
gcloud compute backend-services delete shop-be --global --quiet && gcloud compute network-endpoint-groups delete shop-neg --region=us-central1 --quiet && gcloud compute security-policies delete shop-armor --quiet
gcloud compute addresses delete shop-ip --global --quiet
gcloud endpoints services delete "$NAME" --quiet
gcloud run services delete shop --region=us-central1 --quiet && gcloud artifacts repositories delete cloud-run-source-deploy --location=us-central1 --quiet
gcloud compute forwarding-rules list; gcloud compute addresses list; gcloud compute security-policies list; gcloud compute instances list; gcloud run services list
