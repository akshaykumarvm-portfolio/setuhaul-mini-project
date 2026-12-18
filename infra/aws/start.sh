#!/usr/bin/env bash
# Resume after stop.sh: EC2 -> one task (postgres + booking). Prints the new endpoint (public DNS changes on restart).
# After teardown.sh nothing exists to start: use bash infra/aws/up.sh instead.
set -euo pipefail
source "$(dirname "$0")/env.sh"
IID=$(aws ec2 describe-instances --filters Name=tag:Name,Values="$P-ecs" Name=instance-state-name,Values=stopped,stopping,running,pending \
      --query 'Reservations[0].Instances[0].InstanceId' --output text)
[ "$IID" != "None" ] || { echo "No $P-ecs instance: everything was torn down. Run: bash infra/aws/up.sh"; exit 1; }
log "Start EC2 $IID"
aws ec2 wait instance-stopped --instance-ids "$IID" 2>/dev/null || true
aws ec2 start-instances --instance-ids "$IID" >/dev/null
aws ec2 wait instance-running --instance-ids "$IID"
aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --desired-count 1 >/dev/null
PUB=$(aws ec2 describe-instances --instance-ids "$IID" --query 'Reservations[0].Instances[0].PublicDnsName' --output text)
echo "Booking API: http://$PUB:8000/health  (allow 1-2 minutes for the task to start)" | tee "$TMPD/endpoint.txt"
# The instance's public DNS changes on every start: point CloudFront's /api origin at it again
if [ -f "$TMPD/web.env" ]; then bash "$(dirname "$0")/60_web.sh"; fi
