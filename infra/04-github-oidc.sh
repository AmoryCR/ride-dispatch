#!/usr/bin/env bash
# Step 3 - lets GitHub Actions deploy WITHOUT any stored AWS keys.
# Creates the GitHub OIDC identity provider and the role "ride-github-deploy",
# which only the main branch of YOUR repository may assume.
#
#   ./04-github-oidc.sh <github-owner> <repo-name>
set -euo pipefail
cd "$(dirname "$0")"
source ./00-vars.sh

OWNER="${1:?usage: 04-github-oidc.sh <github-owner> <repo-name>}"
REPO="${2:?usage: 04-github-oidc.sh <github-owner> <repo-name>}"
ROLE=ride-github-deploy
PROVIDER_ARN="arn:aws:iam::$ACCOUNT_ID:oidc-provider/token.actions.githubusercontent.com"
OUT="$(mktemp -d)"

say "GitHub OIDC identity provider"
if aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$PROVIDER_ARN" >/dev/null 2>&1; then
  echo "already present"
else
  aws iam create-open-id-connect-provider \
    --url https://token.actions.githubusercontent.com \
    --client-id-list sts.amazonaws.com >/dev/null
  echo "created"
fi

# Newer repositories put numeric IDs in the token subject
# (repo:owner@123/repo@456:ref:...), older ones do not. Trust both spellings.
SUBS="\"repo:$OWNER/$REPO:ref:refs/heads/main\""
OWNER_ID="${GH_OWNER_ID:-}"
REPO_ID="${GH_REPO_ID:-}"
if [ -z "$OWNER_ID" ] || [ -z "$REPO_ID" ]; then
  META=$(curl -fsS "https://api.github.com/repos/$OWNER/$REPO" 2>/dev/null || true)
  OWNER_ID=$(printf '%s' "$META" | jq -r '.owner.id // empty' 2>/dev/null || true)
  REPO_ID=$(printf '%s' "$META" | jq -r '.id // empty' 2>/dev/null || true)
fi
if [ -n "$OWNER_ID" ] && [ -n "$REPO_ID" ]; then
  SUBS="$SUBS, \"repo:$OWNER@$OWNER_ID/$REPO@$REPO_ID:ref:refs/heads/main\""
  echo "repository ids: owner $OWNER_ID, repo $REPO_ID"
else
  echo "!! Could not read the repository IDs (private repo?)."
  echo "   Re-run with: GH_OWNER_ID=<id> GH_REPO_ID=<id> ./04-github-oidc.sh $OWNER $REPO"
  echo "   (gh api repos/$OWNER/$REPO --jq '.owner.id, .id')"
fi

cat > "$OUT/trust.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": { "Federated": "$PROVIDER_ARN" },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": { "token.actions.githubusercontent.com:aud": "sts.amazonaws.com" },
        "StringLike": { "token.actions.githubusercontent.com:sub": [ $SUBS ] }
      }
    }
  ]
}
EOF

say "Deploy role $ROLE"
if aws iam get-role --role-name "$ROLE" >/dev/null 2>&1; then
  aws iam update-assume-role-policy --role-name "$ROLE" --policy-document "file://$OUT/trust.json"
else
  aws iam create-role --role-name "$ROLE" --assume-role-policy-document "file://$OUT/trust.json" \
    --max-session-duration 3600 --tags "Key=Project,Value=$PROJECT" >/dev/null
fi
sed -e "s/__REGION__/$AWS_REGION/g" -e "s/__ACCOUNT_ID__/$ACCOUNT_ID/g" \
  policies/github-deploy.json > "$OUT/deploy.json"
aws iam put-role-policy --role-name "$ROLE" --policy-name ride-deploy --policy-document "file://$OUT/deploy.json"

say "Add these in GitHub -> Settings -> Secrets and variables -> Actions -> Variables"
echo "  AWS_DEPLOY_ROLE_ARN = arn:aws:iam::$ACCOUNT_ID:role/$ROLE"
echo "  AWS_REGION          = $AWS_REGION"
