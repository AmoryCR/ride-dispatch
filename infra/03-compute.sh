#!/usr/bin/env bash
# Step 2b - compute: key pair, ECR repos, log groups, the database password in
# Parameter Store, and the four EC2 instances (jump, client, server, database).
set -euo pipefail
cd "$(dirname "$0")"
source ./00-vars.sh

[ "$(vpc_id)" != "None" ] || { echo "Run ./02-network.sh first."; exit 1; }
PUB=$(subnet_id ride-public-a)
PRIV=$(subnet_id ride-private-a)

say "SSH key pair"
if aws ec2 describe-key-pairs --key-names ride-key >/dev/null 2>&1; then
  echo "ride-key already exists"
else
  aws ec2 create-key-pair --key-name ride-key --key-type rsa --key-format pem \
    --query KeyMaterial --output text > "$HOME/ride-key.pem"
  chmod 400 "$HOME/ride-key.pem"
  echo "saved ~/ride-key.pem  (CloudShell: Actions -> Download file -> /home/cloudshell-user/ride-key.pem)"
fi

say "ECR repositories"
for repo in ride-client ride-server; do
  aws ecr describe-repositories --repository-names "$repo" >/dev/null 2>&1 ||
    aws ecr create-repository --repository-name "$repo" \
      --image-scanning-configuration scanOnPush=true --tags "Key=Project,Value=$PROJECT" >/dev/null
  echo "$REGISTRY/$repo"
done

say "CloudWatch log groups (7-day retention)"
for group in /ride/client /ride/server /ride/db; do
  aws logs create-log-group --log-group-name "$group" --tags "Project=$PROJECT" 2>/dev/null || true
  aws logs put-retention-policy --log-group-name "$group" --retention-in-days 7
  echo "$group"
done

say "Database password -> SSM Parameter Store (SecureString, never printed)"
if aws ssm get-parameter --name /ride/db/password >/dev/null 2>&1; then
  echo "/ride/db/password already exists"
else
  aws ssm put-parameter --name /ride/db/password --type SecureString \
    --value "$(openssl rand -hex 20)" --tags "Key=Project,Value=$PROJECT" >/dev/null
  echo "/ride/db/password created"
fi

say "EC2 instances"
AMI="resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
launch() { # launch <name> <tier> <subnet> <sg-name> <role> <private-ip> <user-data-file>
  local existing
  existing=$(instance_id "$2")
  if [ "$existing" != "None" ]; then echo "$1 already exists ($existing)"; return; fi
  aws ec2 run-instances --image-id "$AMI" --instance-type t3.micro --key-name ride-key \
    --subnet-id "$3" --security-group-ids "$(sg_id "$4")" --private-ip-address "$6" \
    --iam-instance-profile "Name=$5" --user-data "file://user-data/$7" \
    --metadata-options "HttpTokens=required,HttpEndpoint=enabled,HttpPutResponseHopLimit=1" \
    --tag-specifications \
      "ResourceType=instance,Tags=[{Key=Name,Value=$1},{Key=Project,Value=$PROJECT},{Key=Tier,Value=$2}]" \
      "ResourceType=volume,Tags=[{Key=Name,Value=$1},{Key=Project,Value=$PROJECT}]" \
    --query 'Instances[0].InstanceId' --output text
}

launch ride-db     database "$PRIV" ride-db-sg     ride-db-role     "$DB_IP"     database.sh
launch ride-server server   "$PRIV" ride-server-sg ride-server-role "$SERVER_IP" docker-host.sh
launch ride-client client   "$PUB"  ride-client-sg ride-client-role "$CLIENT_IP" docker-host.sh
launch ride-jump   jump     "$PUB"  ride-jump-sg   ride-jump-role   "$JUMP_IP"   jump.sh

say "Waiting for the instances to pass their status checks (2-4 minutes)"
IDS=$(aws ec2 describe-instances --filters "Name=tag:Project,Values=$PROJECT" \
  "Name=instance-state-name,Values=pending,running" \
  --query 'Reservations[].Instances[].InstanceId' --output text)
# shellcheck disable=SC2086
aws ec2 wait instance-status-ok --instance-ids $IDS

aws ec2 describe-instances --filters "Name=tag:Project,Values=$PROJECT" \
  "Name=instance-state-name,Values=running" \
  --query 'Reservations[].Instances[].[Tags[?Key==`Name`]|[0].Value,InstanceId,PrivateIpAddress,PublicIpAddress]' \
  --output table

say "Compute ready. Next: (cd .. && ./deploy/release.sh) for the first deploy"
