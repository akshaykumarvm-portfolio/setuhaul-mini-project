#!/usr/bin/env bash
# Open a private tunnel to the Postgres container on the booking service's EC2 instance (AWS Systems Manager
# port forwarding). Port 5432 stays closed in the security group: no public endpoint, no SSH key. Needs the Session Manager plugin:
# https://s3.amazonaws.com/session-manager-downloads/plugin/latest/windows/SessionManagerPluginSetup.exe
#
#   bash infra/aws/db_tunnel.sh            # keep this window open; Ctrl+C closes the tunnel
#   then connect any Postgres client to localhost:15432 (details printed below)
set -euo pipefail
source "$(dirname "$0")/env.sh"
LOCAL_PORT="${LOCAL_PORT:-15432}"
# a terminal opened before the plugin was installed won't have it on PATH yet
[ -d "/c/Program Files/Amazon/SessionManagerPlugin/bin" ] && export PATH="/c/Program Files/Amazon/SessionManagerPlugin/bin:$PATH"
command -v session-manager-plugin >/dev/null || { echo "Session Manager plugin not found: install it, then open a new terminal"; exit 1; }

IID=$(aws ec2 describe-instances --filters Name=tag:Name,Values="$P-ecs" Name=instance-state-name,Values=running \
      --query 'Reservations[0].Instances[0].InstanceId' --output text)
[ "$IID" != "None" ] || { echo "EC2 instance is not running: bash infra/aws/start.sh first"; exit 1; }

cat <<EOF

  Tunnel: 127.0.0.1:$LOCAL_PORT  ->  $IID  ->  postgres container :5432   (use 127.0.0.1, not "localhost": the tunnel is IPv4-only)
  Database: setuhaul    User: postgres    SSL: off
  Password: MSYS_NO_PATHCONV=1 aws ssm get-parameter --name /$P/DB_PASSWORD --with-decryption --query Parameter.Value --output text

  psql (in the setuhaul conda env):
    psql "host=127.0.0.1 port=$LOCAL_PORT dbname=setuhaul user=postgres"
  GUI (DBeaver / pgAdmin / VS Code): host 127.0.0.1, port $LOCAL_PORT, same user and password, SSL off.

EOF
aws ssm start-session --target "$IID" --document-name AWS-StartPortForwardingSession \
  --parameters "{\"portNumber\":[\"5432\"],\"localPortNumber\":[\"$LOCAL_PORT\"]}"
