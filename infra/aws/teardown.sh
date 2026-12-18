#!/usr/bin/env bash
# DELETE every SetuHaul resource in AWS, so nothing bills while the project is idle.
# Rebuild everything later with:  bash infra/aws/up.sh
#
#   bash infra/aws/teardown.sh --yes
#
# Kept on purpose (free): the $20 budget alert. Everything else goes: AgentCore runtime, ECS service/cluster,
# EC2 instance (+ its disk, which holds the Postgres data, and public IP), CloudFront + OAC, both S3 buckets
# (all versions), ECR repos, CodeBuild projects, Cognito pool, log groups, security groups, IAM roles,
# SSM parameters /setuhaul/*. Each step tolerates "already gone", so it is safe to re-run.
set -uo pipefail
source "$(dirname "$0")/env.sh"
[ "${1:-}" = "--yes" ] || { echo "This deletes all SetuHaul AWS resources in $ACCOUNT_ID/$AWS_REGION. Re-run with --yes."; exit 1; }
WEB_BUCKET="$P-web-$ACCOUNT_ID"
q() { "$@" >/dev/null 2>&1; }   # run quietly, ignore "not found"

log "AgentCore runtime"
for RT in $(aws bedrock-agentcore-control list-agent-runtimes --query "agentRuntimes[?starts_with(agentRuntimeName,'${P}_')].agentRuntimeId" --output text 2>/dev/null); do
  echo "  delete $RT"; q aws bedrock-agentcore-control delete-agent-runtime --agent-runtime-id "$RT"
done

log "ECS service + task definitions"
q aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --desired-count 0
q aws ecs delete-service --cluster "$CLUSTER" --service "$SERVICE" --force
q aws ecs wait services-inactive --cluster "$CLUSTER" --services "$SERVICE"
for TD in $(aws ecs list-task-definitions --family-prefix "$SERVICE" --query taskDefinitionArns --output text 2>/dev/null); do
  q aws ecs deregister-task-definition --task-definition "$TD"
done

log "EC2 container instance (root disk and public IP go with it)"
IIDS=$(aws ec2 describe-instances --filters Name=tag:Name,Values="$P-ecs" Name=instance-state-name,Values=pending,running,stopping,stopped \
       --query 'Reservations[].Instances[].InstanceId' --output text)
if [ -n "$IIDS" ]; then
  echo "  terminate $IIDS"; aws ec2 terminate-instances --instance-ids $IIDS >/dev/null
  aws ec2 wait instance-terminated --instance-ids $IIDS
fi
q aws ecs delete-cluster --cluster "$CLUSTER"

log "CloudFront (disable, wait for deploy, delete; ~5-15 min)"
DIST=$(aws cloudfront list-distributions --query "DistributionList.Items[?Comment=='$P'].Id | [0]" --output text 2>/dev/null)
if [ -n "$DIST" ] && [ "$DIST" != "None" ]; then
  aws cloudfront get-distribution-config --id "$DIST" > "$TMPD/dist_teardown.json"
  ENABLED=$(python -c "import json,sys;print(json.load(open(sys.argv[1]))['DistributionConfig']['Enabled'])" "$TMPD/dist_teardown.json")
  if [ "$ENABLED" = "True" ]; then
    python - "$TMPD/dist_teardown.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); cfg = d["DistributionConfig"]; cfg["Enabled"] = False
json.dump(cfg, open(sys.argv[1] + ".cfg", "w")); open(sys.argv[1] + ".etag", "w").write(d["ETag"])
PY
    aws cloudfront update-distribution --id "$DIST" --if-match "$(cat "$TMPD/dist_teardown.json.etag")" \
      --distribution-config "file://$TMPD/dist_teardown.json.cfg" >/dev/null && echo "  disabled $DIST"
  fi
  aws cloudfront wait distribution-deployed --id "$DIST"
  ETAG=$(aws cloudfront get-distribution --id "$DIST" --query ETag --output text)
  aws cloudfront delete-distribution --id "$DIST" --if-match "$ETAG" && echo "  deleted $DIST"
fi
OAC=$(aws cloudfront list-origin-access-controls --query "OriginAccessControlList.Items[?Name=='$P-web-oac'].Id | [0]" --output text 2>/dev/null)
if [ -n "$OAC" ] && [ "$OAC" != "None" ]; then
  ETAG=$(aws cloudfront get-origin-access-control --id "$OAC" --query ETag --output text)
  q aws cloudfront delete-origin-access-control --id "$OAC" --if-match "$ETAG" && echo "  deleted OAC $OAC"
fi

log "S3 buckets (every object version, then the bucket)"
empty_bucket() {
  aws s3api head-bucket --bucket "$1" 2>/dev/null || return 0
  while :; do
    aws s3api list-object-versions --bucket "$1" --max-items 500 --output json \
      --query '{Objects: [Versions[].{Key:Key,VersionId:VersionId}, DeleteMarkers[].{Key:Key,VersionId:VersionId}][]}' > "$TMPD/s3del.json"
    N=$(python -c "import json,sys;print(len(json.load(open(sys.argv[1])).get('Objects') or []))" "$TMPD/s3del.json")
    [ "$N" = "0" ] && break
    aws s3api delete-objects --bucket "$1" --delete "file://$TMPD/s3del.json" >/dev/null
  done
  aws s3api delete-bucket --bucket "$1" && echo "  deleted $1"
}
empty_bucket "$BUCKET"
empty_bucket "$WEB_BUCKET"

log "ECR repositories + CodeBuild projects"
for R in "$P-booking" "$P-agent"; do q aws ecr delete-repository --repository-name "$R" --force && echo "  deleted ecr $R"; done
for B in "$P-build" "$P-agent-build"; do q aws codebuild delete-project --name "$B" && echo "  deleted codebuild $B"; done

log "Cognito user pool"
POOL_ID=$(aws cognito-idp list-user-pools --max-results 60 --query "UserPools[?Name=='$P-users'].Id | [0]" --output text 2>/dev/null)
if [ -n "$POOL_ID" ] && [ "$POOL_ID" != "None" ]; then aws cognito-idp delete-user-pool --user-pool-id "$POOL_ID" && echo "  deleted $POOL_ID"; fi

log "CloudWatch log groups"
for G in $(aws logs describe-log-groups --log-group-name-prefix "/$P/" --query 'logGroups[].logGroupName' --output text) \
         $(aws logs describe-log-groups --log-group-name-prefix "/aws/bedrock-agentcore/runtimes/${P}_" --query 'logGroups[].logGroupName' --output text); do
  q aws logs delete-log-group --log-group-name "$G" && echo "  deleted $G"
done

log "Security groups"
for SGN in "$P-booking-sg"; do
  SG=$(aws ec2 describe-security-groups --filters Name=group-name,Values="$SGN" --query 'SecurityGroups[0].GroupId' --output text)
  [ "$SG" = "None" ] && continue
  for i in 1 2 3 4 5 6; do q aws ec2 delete-security-group --group-id "$SG" && { echo "  deleted $SGN"; break; }; sleep 15; done
done

log "IAM roles"
del_role() {
  aws iam get-role --role-name "$1" >/dev/null 2>&1 || return 0
  for A in $(aws iam list-attached-role-policies --role-name "$1" --query 'AttachedPolicies[].PolicyArn' --output text); do
    q aws iam detach-role-policy --role-name "$1" --policy-arn "$A"; done
  for N in $(aws iam list-role-policies --role-name "$1" --query PolicyNames --output text); do
    q aws iam delete-role-policy --role-name "$1" --policy-name "$N"; done
  for IP in $(aws iam list-instance-profiles-for-role --role-name "$1" --query 'InstanceProfiles[].InstanceProfileName' --output text); do
    q aws iam remove-role-from-instance-profile --instance-profile-name "$IP" --role-name "$1"
    q aws iam delete-instance-profile --instance-profile-name "$IP"; done
  q aws iam delete-role --role-name "$1" && echo "  deleted $1"
}
for R in "$P-agentcore-role" "$P-codebuild-role" "$P-ecs-instance-role" "$P-task-exec-role" "$P-task-role"; do del_role "$R"; done

log "SSM parameters /$P/*"
NAMES=$(aws ssm get-parameters-by-path --path "/$P" --recursive --query 'Parameters[].Name' --output text)
[ -n "$NAMES" ] && aws ssm delete-parameters --names $NAMES --query DeletedParameters --output text

log "Local state that pointed at the deleted resources -> $TMPD/old"
mkdir -p "$TMPD/old"
for F in cognito.env agentcore.env web.env endpoint.txt demo_users.txt last_build_id; do
  [ -f "$TMPD/$F" ] && mv "$TMPD/$F" "$TMPD/old/$F"
done

log "Done. Anything still tagged project=$P:"
aws resourcegroupstaggingapi get-resources --tag-filters Key=project,Values="$P" --query 'ResourceTagMappingList[].ResourceARN' --output text
echo "Kept: budget $P-20usd (free). Rebuild everything with: bash infra/aws/up.sh"
