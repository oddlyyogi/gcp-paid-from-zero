#!/bin/bash
# Commands of this chapter, one by one. They create PAID resources: set a budget first and delete everything after.
: "${PROJECT_ID:?set PROJECT_ID first}"
gcloud services enable container.googleapis.com compute.googleapis.com artifactregistry.googleapis.com cloudbuild.googleapis.com bigquery.googleapis.com
gcloud compute networks create app-net --subnet-mode=custom
gcloud compute networks subnets create app-subnet --network=app-net --region=us-central1 --range=10.10.0.0/24 --enable-private-ip-google-access
gcloud container clusters create shop --region=us-central1 --num-nodes=1 --machine-type=e2-standard-2 --disk-type=pd-standard --disk-size=30 --enable-ip-alias --network=app-net --subnetwork=app-subnet --workload-pool=$PROJECT_ID.svc.id.goog
gcloud compute instances list --format="table(name,zone.basename(),status)"
gke-gcloud-auth-plugin --version
gcloud components install gke-gcloud-auth-plugin --quiet
gcloud container clusters get-credentials shop --region=us-central1
kubectl get nodes -L topology.kubernetes.io/zone
gcloud artifacts repositories create shop --repository-format=docker --location=us-central1
IMAGE=us-central1-docker.pkg.dev/$PROJECT_ID/shop/shop
gcloud builds submit app --tag="$IMAGE:1"
sed "s|image: IMAGE|image: $IMAGE:1|" k8s/shop.yaml | kubectl apply -f -
kubectl rollout status deployment/shop --timeout=180s
kubectl get pods -l app=shop -o wide
kubectl wait --for=jsonpath='{.status.loadBalancer.ingress[0].ip}' service/shop --timeout=300s
SHOP_IP=$(kubectl get service shop -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
curl -s --retry 10 --retry-connrefused -m 5 "http://$SHOP_IP/"
kubectl delete pod "$(kubectl get pods -l app=shop -o jsonpath='{.items[0].metadata.name}')" --wait=false
kubectl get pods -l app=shop
kubectl scale deployment shop --replicas=5
kubectl rollout status deployment/shop --timeout=120s && kubectl get pods -l app=shop
kubectl scale deployment shop --replicas=3
(for i in $(seq 1 300); do curl -s -o /dev/null -m 3 -w "%{http_code}\n" "http://$SHOP_IP/"; sleep 0.3; done) > codes.txt &
sed "s|image: IMAGE|image: $IMAGE:1|" k8s/shop.yaml | kubectl apply -f -
kubectl rollout status deployment/shop --timeout=180s
curl -s -m 5 "http://$SHOP_IP/"
wait; sort codes.txt | uniq -c
kubectl set env deployment/shop VERSION=3 PORT=9090
kubectl rollout status deployment/shop --timeout=60s
kubectl get pods -l app=shop
curl -s -m 5 "http://$SHOP_IP/"
kubectl describe pods -l app=shop | grep -i "readiness probe failed" | tail -n 2
kubectl rollout history deployment/shop
kubectl rollout undo deployment/shop
kubectl rollout status deployment/shop --timeout=120s
curl -s -m 5 "http://$SHOP_IP/"
sed "s|image: IMAGE|image: $IMAGE:1|" k8s/shop.yaml | kubectl apply -f -
kubectl run load --image="$IMAGE:1" --restart=Never -- sh -c 'while true; do python -c "import urllib.request as u; u.urlopen(\"http://shop/api/work?n=400000\").read()"; done'
sleep 180; kubectl get hpa shop
kubectl delete pod load --now
gcloud container clusters update shop --region=us-central1 --enable-autoscaling --node-pool=default-pool --total-min-nodes=3 --total-max-nodes=4
sed "s|image: IMAGE|image: $IMAGE:1|" k8s/shop.yaml | kubectl apply -f -
sleep 60; kubectl get pods -l app=shop --field-selector=status.phase=Pending
sleep 240; kubectl get nodes
sed "s|image: IMAGE|image: $IMAGE:1|" k8s/shop.yaml | kubectl apply -f -
python3 bigquery/capped.py "$PROJECT_ID" bigquery/careless.sql --cap-tib 0.6 --total-tib 2
bq show bigquery-public-data:wikipedia.pageviews_2024
python3 bigquery/capped.py "$PROJECT_ID" bigquery/careful.sql --cap-tib 0.6 --total-tib 2 --run
python3 bigquery/capped.py "$PROJECT_ID" bigquery/careless.sql --cap-tib 1.7 --total-tib 2 --run
python3 bigquery/capped.py "$PROJECT_ID" bigquery/careless.sql --cap-tib 1.7 --total-tib 2 --run
bq query --use_legacy_sql=false < bigquery/billed.sql
kubectl delete -f k8s/shop.yaml --timeout=300s
gcloud container clusters delete shop --region=us-central1 --quiet
for k in instances disks forwarding-rules addresses; do echo "== $k"; gcloud compute $k list --format="value(name)"; done
gcloud artifacts repositories delete shop --location=us-central1 --quiet
gcloud projects delete "$PROJECT_ID" --quiet
gcloud projects describe "$PROJECT_ID" --format="value(lifecycleState)"
