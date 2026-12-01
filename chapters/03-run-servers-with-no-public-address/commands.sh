#!/bin/bash
# Commands of this chapter, one by one. They create PAID resources: set a budget first and delete everything after.
: "${PROJECT_ID:?set PROJECT_ID first}"
gcloud services enable compute.googleapis.com iap.googleapis.com
gcloud compute networks create app-net --subnet-mode=custom
gcloud compute networks subnets create app-subnet --network=app-net --region=us-central1 --range=10.10.0.0/24 --enable-private-ip-google-access
gcloud compute firewall-rules list --filter="network~app-net"
gcloud compute instances create private-vm --zone=us-central1-a --machine-type=e2-medium --subnet=app-subnet --no-address --image-family=debian-12 --image-project=debian-cloud --boot-disk-size=10GB
gcloud compute instances list --format="table(name,status,networkInterfaces[0].accessConfigs[0].natIP:label=PUBLIC_IP)"
gcloud compute ssh private-vm --zone=us-central1-a --tunnel-through-iap --command="hostname"
gcloud compute firewall-rules create iap-ssh-app --network=app-net --allow=tcp:22 --source-ranges=35.235.240.0/20
gcloud compute ssh private-vm --zone=us-central1-a --tunnel-through-iap --command="hostname"
gcloud compute ssh private-vm --zone=us-central1-a --tunnel-through-iap --command="curl -s -m 10 -o /dev/null -w '%{http_code}\n' https://storage.googleapis.com"
gcloud compute ssh private-vm --zone=us-central1-a --tunnel-through-iap --command="curl -s -m 10 -o /dev/null -w '%{http_code}\n' https://deb.debian.org"
gcloud compute ssh private-vm --zone=us-central1-a --tunnel-through-iap --command="sudo apt-get -o Acquire::http::Timeout=5 -o Acquire::https::Timeout=5 -o Acquire::Retries=0 update -q 2>&1 | tail -3"
gcloud compute routers create app-router --network=app-net --region=us-central1
gcloud compute routers nats create app-nat --router=app-router --region=us-central1 --auto-allocate-nat-external-ips --nat-all-subnet-ip-ranges
gcloud compute ssh private-vm --zone=us-central1-a --tunnel-through-iap --command="curl -s -m 10 -o /dev/null -w '%{http_code}\n' https://deb.debian.org"
gcloud compute ssh private-vm --zone=us-central1-a --tunnel-through-iap --command="sudo apt-get update -q 2>&1 | tail -3"
gcloud compute routers get-status app-router --region=us-central1 --format="value(result.natStatus[0].numVmEndpointsWithNatMappings)"
gcloud compute instance-templates create web-tmpl --machine-type=e2-standard-2 --network-interface=subnet=app-subnet,no-address --region=us-central1 --image-family=debian-12 --image-project=debian-cloud --boot-disk-size=10GB --metadata-from-file=startup-script=web.sh
gcloud compute health-checks create http web-hc --port=80 --request-path=/ --region=us-central1
gcloud compute firewall-rules create allow-hc --network=app-net --allow=tcp:80 --source-ranges=130.211.0.0/22,35.191.0.0/16,10.10.0.0/24
gcloud compute instance-groups managed create web-mig --region=us-central1 --size=2 --template=web-tmpl --health-check="projects/$PROJECT_ID/regions/us-central1/healthChecks/web-hc" --initial-delay=120
gcloud compute instance-groups managed wait-until web-mig --stable --region=us-central1
gcloud compute instance-groups managed list-instances web-mig --region=us-central1
gcloud compute instances list --format="table(name,status,networkInterfaces[0].accessConfigs[0].natIP:label=PUBLIC_IP)"
gcloud compute backend-services create web-be --region=us-central1 --load-balancing-scheme=INTERNAL --protocol=TCP --health-checks=web-hc --health-checks-region=us-central1
gcloud compute backend-services add-backend web-be --region=us-central1 --instance-group=web-mig --instance-group-region=us-central1 --balancing-mode=CONNECTION
gcloud compute forwarding-rules create web-ilb --region=us-central1 --load-balancing-scheme=INTERNAL --network=app-net --subnet=app-subnet --ip-protocol=TCP --ports=80 --backend-service=web-be
ILB=$(gcloud compute forwarding-rules describe web-ilb --region=us-central1 --format="value(IPAddress)")
gcloud compute backend-services get-health web-be --region=us-central1 --format="value(status.healthStatus[].healthState)"
gcloud compute ssh private-vm --zone=us-central1-a --tunnel-through-iap --command="for i in 1 2 3 4 5 6 7 8 9 10; do curl -s http://$ILB/; done | sort | uniq -c"
curl -s -m 10 -o /dev/null -w "%{http_code}\n" "http://$ILB/"
VM=$(gcloud compute instance-groups managed list-instances web-mig --region=us-central1 --limit=1 --format="value(instance.basename())")
ZONE=$(gcloud compute instance-groups managed list-instances web-mig --region=us-central1 --filter="instance~$VM" --format="value(instance.scope(zones).segment(0))")
gcloud compute instances delete "$VM" --zone="$ZONE" --quiet
gcloud compute instance-groups managed wait-until web-mig --stable --region=us-central1
gcloud compute instance-groups managed list-instances web-mig --region=us-central1
VM=$(gcloud compute instance-groups managed list-instances web-mig --region=us-central1 --limit=1 --format="value(instance.basename())")
ZONE=$(gcloud compute instance-groups managed list-instances web-mig --region=us-central1 --filter="instance~$VM" --format="value(instance.scope(zones).segment(0))")
gcloud compute ssh "$VM" --zone="$ZONE" --tunnel-through-iap --command="sudo systemctl stop nginx; systemctl is-active nginx"
gcloud compute instance-groups managed list-instances web-mig --region=us-central1
gcloud compute ssh private-vm --zone=us-central1-a --tunnel-through-iap --command="for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -m 5 http://$ILB/; done | sort | uniq -c"
until [ "$(gcloud compute backend-services get-health web-be --region=us-central1 --format='value(status.healthStatus[].healthState)')" = 'HEALTHY;HEALTHY' ]; do sleep 15; done; echo both healthy
gcloud compute operations list --filter="operationType~compute.instances.repair AND insertTime>-PT1H" --format="table(operationType,status,insertTime.date())"
gcloud compute instance-groups managed set-autoscaling web-mig --region=us-central1 --min-num-replicas=2 --max-num-replicas=3 --target-cpu-utilization=0.6 --cool-down-period=60
bash burn.sh
gcloud compute instance-groups managed describe web-mig --region=us-central1 --format="value(targetSize)"
gcloud compute instance-groups managed list-instances web-mig --region=us-central1
gcloud compute forwarding-rules delete web-ilb --region=us-central1 --quiet
gcloud compute backend-services delete web-be --region=us-central1 --quiet
gcloud compute instance-groups managed delete web-mig --region=us-central1 --quiet
gcloud compute instance-templates delete web-tmpl --quiet && gcloud compute health-checks delete web-hc --region=us-central1 --quiet
gcloud compute routers nats delete app-nat --router=app-router --region=us-central1 --quiet && gcloud compute routers delete app-router --region=us-central1 --quiet
gcloud compute instances delete private-vm --zone=us-central1-a --quiet
gcloud compute firewall-rules delete allow-hc iap-ssh-app --quiet && gcloud compute networks subnets delete app-subnet --region=us-central1 --quiet && gcloud compute networks delete app-net --quiet
gcloud compute instances list && gcloud compute forwarding-rules list && gcloud compute routers list
gcloud compute disks list
