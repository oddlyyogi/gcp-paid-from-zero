#!/bin/bash
# Commands of this chapter, one by one. These create PAID resources: set a budget first and delete everything after.
: "${PROJECT_ID:?set PROJECT_ID first}"
gcloud container clusters create shop --region=us-central1 --num-nodes=1 --machine-type=e2-standard-2 --disk-type=pd-standard --disk-size=30 --enable-ip-alias --network=app-net --subnetwork=app-subnet --no-enable-basic-auth --workload-pool=$PROJECT_ID.svc.id.goog --project=$PROJECT_ID
gcloud container clusters get-credentials shop --region=us-central1 --project=$PROJECT_ID
gcloud container clusters update shop --region=us-central1 --enable-autoscaling --node-pool=default-pool --total-min-nodes=3 --total-max-nodes=4 --project=$PROJECT_ID
gcloud container clusters delete shop --region=us-central1 --quiet --project=$PROJECT_ID
