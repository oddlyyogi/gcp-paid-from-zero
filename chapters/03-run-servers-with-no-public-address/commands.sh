#!/bin/bash
# Commands of this chapter, one by one. These create PAID resources: set a budget first and delete everything after.
: "${PROJECT_ID:?set PROJECT_ID first}"
gcloud compute instances create private-vm --zone=us-central1-a --machine-type=e2-medium --subnet=app-subnet --no-address --image-family=debian-12 --image-project=debian-cloud --boot-disk-size=10GB --project=$PROJECT_ID
gcloud compute routers create app-router --network=app-net --region=us-central1 --project=$PROJECT_ID
gcloud compute routers nats create app-nat --router=app-router --region=us-central1 --auto-allocate-nat-external-ips --nat-all-subnet-ip-ranges --project=$PROJECT_ID
gcloud compute instance-templates create web-tmpl --machine-type=e2-small --network-interface=subnet=app-subnet\,no-address --region=us-central1 --image-family=debian-12 --image-project=debian-cloud --boot-disk-size=10GB --metadata-from-file=startup-script=web.sh --project=$PROJECT_ID
gcloud compute health-checks create http web-hc --port=80 --request-path=/ --region=us-central1 --project=$PROJECT_ID
gcloud compute firewall-rules create allow-hc --network=app-net --allow=tcp:80 --source-ranges=130.211.0.0/22\,35.191.0.0/16\,10.10.0.0/24 --project=$PROJECT_ID
gcloud compute instance-groups managed create web-mig --region=us-central1 --size=2 --template=web-tmpl --health-check=web-hc --initial-delay=120 --project=$PROJECT_ID
gcloud compute instance-groups managed set-autoscaling web-mig --region=us-central1 --min-num-replicas=2 --max-num-replicas=3 --target-cpu-utilization=0.6 --cool-down-period=60 --project=$PROJECT_ID
gcloud compute backend-services create web-be --region=us-central1 --load-balancing-scheme=INTERNAL --protocol=TCP --health-checks=web-hc --health-checks-region=us-central1 --project=$PROJECT_ID
gcloud compute backend-services add-backend web-be --region=us-central1 --instance-group=web-mig --instance-group-region=us-central1 --balancing-mode=CONNECTION --project=$PROJECT_ID
gcloud compute forwarding-rules create web-ilb --region=us-central1 --load-balancing-scheme=INTERNAL --network=app-net --subnet=app-subnet --ip-protocol=TCP --ports=80 --backend-service=web-be --project=$PROJECT_ID
gcloud compute instances delete VM_NAME --zone=ZONE --quiet --project=$PROJECT_ID
