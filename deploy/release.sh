#!/usr/bin/env bash
# Build -> push to ECR -> deploy server then client -> smoke test inside AWS.
# The same script is used by GitHub Actions (after the tests pass) and for the
# very first manual deploy from AWS CloudShell.
#
#   ./deploy/release.sh [image-tag]
set -euo pipefail
cd "$(dirname "$0")/.."

REGION="${AWS_REGION:-us-east-1}"
export AWS_REGION="$REGION"
TAG="${1:-$(git rev-parse --short HEAD 2>/dev/null || date +%Y%m%d%H%M%S)}"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGISTRY="$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com"

echo "== Release $TAG to $REGISTRY"
aws ecr get-login-password --region "$REGION" |
  docker login --username AWS --password-stdin "$REGISTRY"

for svc in server client; do
  docker build -t "$REGISTRY/ride-$svc:$TAG" -t "$REGISTRY/ride-$svc:latest" "./$svc"
  docker push "$REGISTRY/ride-$svc:$TAG"
  docker push "$REGISTRY/ride-$svc:latest"
done

bash deploy/ssm-run.sh server deploy/remote-deploy.sh server "$REGISTRY" "$TAG" "$REGION"
bash deploy/ssm-run.sh client deploy/remote-deploy.sh client "$REGISTRY" "$TAG" "$REGION"

echo "== Post-deploy smoke test (client -> server -> database, inside the VPC)"
bash deploy/ssm-run.sh client scripts/smoke.sh http://127.0.0.1

echo "== Release $TAG is live"
