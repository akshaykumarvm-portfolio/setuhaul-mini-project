#!/usr/bin/env bash
# Rebuild the whole SetuHaul stack from nothing (after teardown.sh), in the right order. ~30-40 minutes.
#
#   bash infra/aws/up.sh                       # from the repo root, in Git Bash, after `aws login`
#   BUDGET_EMAIL=you@example.com bash ...      # only needed if the budget was deleted too
#
# Needs: .env with REDIS_URL, OPEN_ROUTER_API_KEY, LANGSMITH_API_KEY (copied to SSM); Node for the web build.
# Database: Postgres container next to the booking service on the EC2 instance; it is seeded
# from the snapshot in S3 on first start. Each step is safe to re-run if something fails part-way.
set -euo pipefail
D="$(dirname "$0")"
source "$D/env.sh"
step() { printf '\n######## %s\n' "$*"; }

step "1/8 Foundation: budget, data bucket, security group"
bash "$D/10_foundation.sh"

step "2/8 Secrets, ECR, CodeBuild; build the booking image"
bash "$D/20_build.sh"
B=$(cat "$TMPD/last_build_id")
while S=$(aws codebuild batch-get-builds --ids "$B" --query 'builds[0].buildStatus' --output text); [ "$S" = "IN_PROGRESS" ]; do
  sleep 20; printf '.'
done
echo " build $S"; [ "$S" = "SUCCEEDED" ] || { echo "booking image build failed: see log group /$P/codebuild"; exit 1; }

step "3/8 ECS + EC2 + Postgres (first pass, before sign-in exists)"
bash "$D/30_ecs.sh"

step "4/8 Cognito users"
bash "$D/40_cognito.sh"

step "5/8 Web bucket + CloudFront"
bash "$D/60_web.sh"

step "6/8 Agent on AgentCore"
bash "$D/50_agentcore.sh"

step "7/8 ECS again, now with Cognito + AgentCore"
bash "$D/30_ecs.sh"

step "8/8 Build and publish the web app"
bash "$D/70_web_deploy.sh"

source "$TMPD/web.env"
cat <<EOF

All up.  App: https://$WEB_DOMAIN   (CloudFront can take ~5 more minutes to finish deploying)
Demo sign-ins: $TMPD/demo_users.txt
Pause compute:  bash infra/aws/stop.sh      Delete everything:  bash infra/aws/teardown.sh --yes
EOF
