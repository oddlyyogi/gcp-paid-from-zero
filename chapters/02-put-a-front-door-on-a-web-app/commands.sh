#!/bin/bash
# Commands of this chapter, one by one. These create PAID resources: set a budget first and delete everything after.
: "${PROJECT_ID:?set PROJECT_ID first}"
gcloud run deploy shop --source=../app --region=us-central1 --ingress=internal-and-cloud-load-balancing --allow-unauthenticated --max-instances=3 --project=$PROJECT_ID
gcloud compute addresses create shop-ip --global --project=$PROJECT_ID
gcloud compute network-endpoint-groups create shop-neg --region=us-central1 --network-endpoint-type=serverless --cloud-run-service=shop --project=$PROJECT_ID
gcloud compute backend-services create shop-be --global --load-balancing-scheme=EXTERNAL_MANAGED --project=$PROJECT_ID
gcloud compute backend-services add-backend shop-be --global --network-endpoint-group=shop-neg --network-endpoint-group-region=us-central1 --project=$PROJECT_ID
gcloud compute url-maps create shop-map --default-service=shop-be --global --project=$PROJECT_ID
gcloud compute url-maps import shop-redirect --source=redirect.yaml --global --quiet --project=$PROJECT_ID
gcloud endpoints services deploy openapi.yaml --project=$PROJECT_ID
gcloud compute ssl-certificates create shop-cert --domains=api.endpoints.$PROJECT_ID.cloud.goog --global --project=$PROJECT_ID
gcloud compute target-https-proxies create shop-https --url-map=shop-map --ssl-certificates=shop-cert --global --project=$PROJECT_ID
gcloud compute target-http-proxies create shop-http --url-map=shop-redirect --global --project=$PROJECT_ID
gcloud compute forwarding-rules create shop-443 --global --load-balancing-scheme=EXTERNAL_MANAGED --address=shop-ip --target-https-proxy=shop-https --ports=443 --project=$PROJECT_ID
gcloud compute forwarding-rules create shop-80 --global --load-balancing-scheme=EXTERNAL_MANAGED --address=shop-ip --target-http-proxy=shop-http --ports=80 --project=$PROJECT_ID
gcloud compute backend-services update shop-be --global --enable-cdn --cache-mode=CACHE_ALL_STATIC --default-ttl=3600 --max-ttl=86400 --client-ttl=3600 --project=$PROJECT_ID
gcloud compute url-maps invalidate-cdn-cache shop-map --path=/static/\* --global --project=$PROJECT_ID
gcloud compute security-policies create shop-armor --type=CLOUD_ARMOR --project=$PROJECT_ID
gcloud compute security-policies rules create 1000 --security-policy=shop-armor --expression=evaluatePreconfiguredWaf\(\'sqli-v33-stable\'\) --action=deny-403 --project=$PROJECT_ID
gcloud compute security-policies rules create 1100 --security-policy=shop-armor --expression=evaluatePreconfiguredWaf\(\'xss-v33-stable\'\) --action=deny-403 --project=$PROJECT_ID
gcloud compute security-policies rules create 2000 --security-policy=shop-armor --src-ip-ranges=\* --action=throttle --rate-limit-threshold-count=100 --rate-limit-threshold-interval-sec=60 --conform-action=allow --exceed-action=deny-429 --enforce-on-key=IP --project=$PROJECT_ID
gcloud compute backend-services update shop-be --global --security-policy=shop-armor --project=$PROJECT_ID
gcloud compute instances create load --zone=us-central1-a --machine-type=e2-standard-2 --image-family=debian-12 --image-project=debian-cloud --boot-disk-size=10GB --max-run-duration=6h --instance-termination-action=DELETE --project=$PROJECT_ID
