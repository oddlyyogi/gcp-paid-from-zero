#!/bin/bash
# Commands of this chapter, one by one. They create PAID resources: set a budget first and delete everything after.
: "${PROJECT_ID:?set PROJECT_ID first}"
gcloud config set project "$PROJECT_ID"
gcloud services enable compute.googleapis.com sqladmin.googleapis.com servicenetworking.googleapis.com iap.googleapis.com
gcloud compute networks create db-net --subnet-mode=custom
gcloud compute networks subnets create db-subnet --network=db-net --region=us-central1 --range=10.10.0.0/24 --enable-private-ip-google-access
gcloud compute addresses create sql-range --global --purpose=VPC_PEERING --prefix-length=16 --network=db-net
gcloud services vpc-peerings connect --service=servicenetworking.googleapis.com --ranges=sql-range --network=db-net
gcloud compute firewall-rules create allow-iap-ssh --network=db-net --allow=tcp:22 --source-ranges=35.235.240.0/20
gcloud compute instances create sql-client --zone=us-central1-a --machine-type=e2-medium --subnet=db-subnet --no-address --image-family=cos-stable --image-project=cos-cloud --boot-disk-size=10GB
gcloud compute ssh sql-client --zone=us-central1-a --tunnel-through-iap --quiet --command="curl -sS -m 5 https://example.com"
gcloud compute ssh sql-client --zone=us-central1-a --tunnel-through-iap --quiet --command="docker pull --quiet mirror.gcr.io/library/postgres:17"
gcloud sql instances create orders-db --database-version=POSTGRES_17 --edition=ENTERPRISE --tier=db-custom-4-15360 --region=us-central1 --availability-type=REGIONAL --network=db-net --no-assign-ip --storage-type=SSD --storage-size=100GB --no-storage-auto-increase --enable-point-in-time-recovery --backup-start-time=03:00 --database-flags=cloudsql.iam_authentication=on --no-deletion-protection
gcloud sql instances describe orders-db --format="yaml(state, settings.availabilityType, ipAddresses[].type, gceZone, secondaryGceZone)"
gcloud sql databases create shop --instance=orders-db
(umask 077; openssl rand -hex 16 > ~/.shop-pw)
gcloud sql users create app --instance=orders-db --password="$(cat ~/.shop-pw)"
chmod +x db.sh
./db.sh orders-db psql -v ON_ERROR_STOP=1 < sql/schema.sql
echo "SELECT count(*), sum(total) FROM orders;" | ./db.sh orders-db psql
ME=$(gcloud config get account 2>/dev/null | tr 'A-Z' 'a-z')
gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="user:$ME" --role=roles/cloudsql.instanceUser --condition=None --format=none
gcloud sql users create "$ME" --instance=orders-db --type=cloud_iam_user
gcloud sql users list --instance=orders-db --format="table(type, instance)"
echo "SELECT count(*) FROM orders;" | DB_USER="$ME" ./db.sh orders-db psql
echo "GRANT SELECT ON orders TO \"$ME\";" | ./db.sh orders-db psql
echo "SELECT count(*) FROM orders;" | DB_USER="$ME" ./db.sh orders-db psql
echo "DELETE FROM orders;" | DB_USER="$ME" ./db.sh orders-db psql
gcloud sql backups create --instance=orders-db
gcloud sql backups list --instance=orders-db
gcloud sql instances describe orders-db --format="yaml(settings.backupConfiguration.startTime, settings.backupConfiguration.pointInTimeRecoveryEnabled, settings.backupConfiguration.transactionLogRetentionDays)"
./db.sh orders-db psql -At < now.sql > before.txt; cat before.txt
sleep 30
echo "DELETE FROM orders WHERE total > 1;" | ./db.sh orders-db psql
echo "INSERT INTO orders (customer, total) VALUES ('after the mistake', 42.00);" | ./db.sh orders-db psql
echo "SELECT count(*) FROM orders;" | ./db.sh orders-db psql
until [[ "$(gcloud sql instances get-latest-recovery-time orders-db --format="value(latestRecoveryTime)")" > "$(cat before.txt)" ]]; do sleep 30; done; echo ready
gcloud sql instances clone orders-db orders-pitr --point-in-time="$(cat before.txt)"
gcloud sql instances list --format="table(name, settings.availabilityType, ipAddresses[].type.list())"
echo "SELECT count(*), sum(total) FROM orders;" | ./db.sh orders-db psql
echo "SELECT count(*), sum(total) FROM orders;" | ./db.sh orders-pitr psql
echo "COPY orders TO STDOUT;" | ./db.sh orders-pitr psql > orders.tsv; wc -l orders.tsv
sh restore.sh | ./db.sh orders-db psql -v ON_ERROR_STOP=1
echo "SELECT count(*), count(*) FILTER (WHERE customer = 'after the mistake') AS new_orders FROM orders;" | ./db.sh orders-db psql
gcloud sql instances delete orders-pitr --quiet
echo "CREATE TABLE probe (ts timestamptz DEFAULT clock_timestamp());" | ./db.sh orders-db psql
./db.sh orders-db sh -s < probe.sh > probe.log & sleep 20; gcloud sql instances failover orders-db --quiet; wait
sort probe.log | uniq -c
./db.sh orders-db psql < outage.sql
gcloud sql instances describe orders-db --format="yaml(gceZone, secondaryGceZone)"
gcloud sql instances create orders-replica --master-instance-name=orders-db --region=us-central1 --tier=db-custom-4-15360 --availability-type=ZONAL
echo "INSERT INTO orders (customer, total) VALUES ('replica test', 10.00);" | ./db.sh orders-db psql
echo "SELECT count(*) FROM orders WHERE customer = 'replica test';" | ./db.sh orders-replica psql
echo "SELECT now() - pg_last_xact_replay_timestamp() AS lag, pg_is_in_recovery();" | ./db.sh orders-replica psql
echo "INSERT INTO orders (customer, total) VALUES ('wrong place', 1.00);" | ./db.sh orders-replica psql
gcloud sql instances promote-replica orders-replica --quiet
echo "SELECT pg_is_in_recovery();" | ./db.sh orders-replica psql
echo "INSERT INTO orders (customer, total) VALUES ('promoted', 1.00);" | ./db.sh orders-replica psql
echo "SELECT count(*) FROM orders;" | ./db.sh orders-replica psql
echo "SELECT count(*) FROM orders;" | ./db.sh orders-db psql
gcloud sql instances delete orders-replica --quiet
gcloud sql instances delete orders-db --quiet
gcloud compute instances delete sql-client --zone=us-central1-a --quiet
rm ~/.shop-pw
gcloud sql instances list
gcloud sql backups list --instance=-
gcloud compute instances list
