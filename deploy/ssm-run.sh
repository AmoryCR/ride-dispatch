#!/usr/bin/env bash
# Ships a local script to the EC2 instance of one tier and runs it there with
# SSM Run Command, then prints its output. Used by CI and by admins.
#
#   deploy/ssm-run.sh <tier> <local-script> [args...]
#   deploy/ssm-run.sh client scripts/smoke.sh http://127.0.0.1
set -euo pipefail

TIER="${1:?tier (client|server|database|jump)}"
SCRIPT="${2:?local script}"
shift 2
REGION="${AWS_REGION:-us-east-1}"

IID=$(aws ec2 describe-instances --region "$REGION" \
  --filters "Name=tag:Project,Values=ride" "Name=tag:Tier,Values=$TIER" \
            "Name=instance-state-name,Values=running" \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)
if [ -z "$IID" ] || [ "$IID" = "None" ]; then
  echo "No running instance with tags Project=ride, Tier=$TIER" >&2
  exit 1
fi

B64=$(base64 < "$SCRIPT" | tr -d '\n')
ARGS=""
for a in "$@"; do ARGS="$ARGS $(printf '%q' "$a")"; done
REMOTE="/tmp/ride-$(basename "$SCRIPT")"
COMMAND="echo $B64 | base64 -d > $REMOTE && bash $REMOTE$ARGS"
PARAMS=$(jq -n --arg c "$COMMAND" '{commands: [$c], executionTimeout: ["900"]}')

CMD=$(aws ssm send-command --region "$REGION" \
  --instance-ids "$IID" \
  --document-name AWS-RunShellScript \
  --comment "ride: $(basename "$SCRIPT") on $TIER" \
  --parameters "$PARAMS" \
  --query Command.CommandId --output text)
echo ">> $(basename "$SCRIPT") on $TIER ($IID), command $CMD"

STATUS=Pending
for _ in $(seq 1 180); do
  sleep 5
  STATUS=$(aws ssm get-command-invocation --region "$REGION" --command-id "$CMD" \
    --instance-id "$IID" --query Status --output text 2>/dev/null || echo Pending)
  case "$STATUS" in
    Pending|InProgress|Delayed) ;;
    *) break ;;
  esac
done

aws ssm get-command-invocation --region "$REGION" --command-id "$CMD" --instance-id "$IID" \
  --query StandardOutputContent --output text || true
ERR=$(aws ssm get-command-invocation --region "$REGION" --command-id "$CMD" --instance-id "$IID" \
  --query StandardErrorContent --output text 2>/dev/null || true)
[ -n "$ERR" ] && [ "$ERR" != "None" ] && printf '%s\n' "--- stderr ---" "$ERR"

echo "<< status: $STATUS"
[ "$STATUS" = "Success" ]
