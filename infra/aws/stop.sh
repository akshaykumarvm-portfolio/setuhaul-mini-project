#!/usr/bin/env bash
# Pause (resources kept, compute stopped): ECS task -> 0, EC2 stopped. The database lives on the EC2 disk,
# so it is kept too. While stopped you pay only for the 30 GB disk (~$2.40/month).
# To delete everything instead (~$0): bash infra/aws/teardown.sh --yes
set -euo pipefail
source "$(dirname "$0")/env.sh"
log "Scale service to 0"
aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --desired-count 0 >/dev/null || true
IID=$(aws ec2 describe-instances --filters Name=tag:Name,Values="$P-ecs" Name=instance-state-name,Values=running,pending \
      --query 'Reservations[0].Instances[0].InstanceId' --output text)
if [ "$IID" != "None" ]; then log "Stop EC2 $IID"; aws ec2 stop-instances --instance-ids "$IID" >/dev/null; fi
echo "Stopped. While stopped you pay only for the EC2 disk (~\$2.40/month)."
