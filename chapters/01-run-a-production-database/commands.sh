#!/bin/bash
# Commands of this chapter, one by one. These create PAID resources: set a budget first and delete everything after.
: "${PROJECT_ID:?set PROJECT_ID first}"
gcloud compute networks create app-net --subnet-mode=custom --project=$PROJECT_ID
gcloud compute networks subnets create app-subnet --network=app-net --region=us-central1 --range=10.10.0.0/24 --enable-private-ip-google-access --project=$PROJECT_ID
gcloud compute addresses create sql-range --global --purpose=VPC_PEERING --prefix-length=16 --network=app-net --project=$PROJECT_ID
gcloud services vpc-peerings connect --service=servicenetworking.googleapis.com --ranges=sql-range --network=app-net --project=$PROJECT_ID
gcloud compute firewall-rules create allow-iap-ssh --network=app-net --allow=tcp:22 --source-ranges=35.235.240.0/20 --project=$PROJECT_ID
gcloud compute instances create sql-client --zone=us-central1-a --machine-type=e2-medium --subnet=app-subnet --no-address --image-family=cos-stable --image-project=cos-cloud --boot-disk-size=10GB --project=$PROJECT_ID
gcloud sql instances create orders-db --database-version=POSTGRES_17 --edition=ENTERPRISE --tier=db-custom-4-15360 --region=us-central1 --availability-type=REGIONAL --network=app-net --no-assign-ip --storage-type=SSD --storage-size=100GB --no-storage-auto-increase --enable-point-in-time-recovery --backup-start-time=03:00 --database-flags=cloudsql.iam_authentication=on --no-deletion-protection --project=$PROJECT_ID
gcloud sql backups create --instance=orders-db --project=$PROJECT_ID
gcloud sql backups list --instance=orders-db --project=$PROJECT_ID
gcloud sql instances failover orders-db --quiet --project=$PROJECT_ID
gcloud sql instances create orders-replica --master-instance-name=orders-db --region=us-central1 --tier=db-custom-4-15360 --availability-type=ZONAL --project=$PROJECT_ID
gcloud sql instances promote-replica orders-replica --quiet --project=$PROJECT_ID
gcloud sql instances clone orders-db orders-pitr --point-in-time=TIMESTAMP --project=$PROJECT_ID
gcloud sql instances delete orders-pitr --quiet --project=$PROJECT_ID
gcloud sql instances delete orders-replica --quiet --project=$PROJECT_ID
gcloud sql instances delete orders-db --quiet --project=$PROJECT_ID
gcloud compute instances delete sql-client --zone=us-central1-a --quiet --project=$PROJECT_ID
