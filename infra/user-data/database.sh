#!/bin/bash
# First-boot script for the database instance: PostgreSQL 16 in Docker.
# The password is read from SSM Parameter Store (instance role), never from Git.
set -euo pipefail
exec > >(tee /var/log/ride-bootstrap.log) 2>&1
umask 077

for i in $(seq 1 12); do
  dnf install -y docker && break
  echo "dnf not ready yet (attempt $i), retrying in 10 s"
  sleep 10
done
systemctl enable --now docker
usermod -aG docker ec2-user
mkdir -p /opt/ride

TOKEN=$(curl -sS -X PUT http://169.254.169.254/latest/api/token \
  -H 'X-aws-ec2-metadata-token-ttl-seconds: 300')
REGION=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/placement/region)

PASSWORD=""
for i in $(seq 1 12); do
  PASSWORD=$(aws ssm get-parameter --region "$REGION" --name /ride/db/password \
    --with-decryption --query Parameter.Value --output text 2>/dev/null || true)
  [ -n "$PASSWORD" ] && break
  echo "parameter not readable yet (attempt $i), retrying in 10 s"
  sleep 10
done
[ -n "$PASSWORD" ] || { echo "could not read /ride/db/password"; exit 1; }

printf 'POSTGRES_USER=ride\nPOSTGRES_DB=ride\nPOSTGRES_PASSWORD=%s\n' "$PASSWORD" > /opt/ride/db.env

docker run -d --name ride-db --restart unless-stopped \
  -p 5432:5432 --env-file /opt/ride/db.env \
  -v ride-pgdata:/var/lib/postgresql/data \
  --health-cmd 'pg_isready -U ride -d ride' --health-interval 10s --health-retries 5 \
  --log-driver awslogs --log-opt "awslogs-region=$REGION" \
  --log-opt awslogs-group=/ride/db --log-opt awslogs-stream=postgres \
  postgres:16-alpine
echo "bootstrap done"
