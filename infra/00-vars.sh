#!/usr/bin/env bash
# Shared settings + small helpers. Sourced by the other scripts.
# Run everything from AWS CloudShell, signed in as an admin IAM user (never root).

export AWS_REGION="${AWS_REGION:-us-east-1}"
export AWS_DEFAULT_REGION="$AWS_REGION"
export AWS_PAGER=""
export PROJECT="ride"
export AZ="${AZ:-${AWS_REGION}a}"

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
export ACCOUNT_ID
export REGISTRY="$ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com"

# Fixed private addresses so the tiers can find each other without DNS.
export JUMP_IP="10.0.1.10"
export CLIENT_IP="10.0.1.20"
export SERVER_IP="10.0.2.10"
export DB_IP="10.0.2.20"

# The four team roles -> IAM users. Change the names here if you like.
export USER_FRONTEND="${USER_FRONTEND:-ride-frontend-omar}"
export USER_BACKEND="${USER_BACKEND:-ride-backend-adel}"
export USER_DBA="${USER_DBA:-ride-dba-juvany}"
export USER_PLATFORM="${USER_PLATFORM:-ride-platform-mark}"

say() { printf '\n== %s\n' "$*"; }

# tags <resource-type> <name>  -> value for --tag-specifications
tags() { echo "ResourceType=$1,Tags=[{Key=Name,Value=$2},{Key=Project,Value=$PROJECT}]"; }

vpc_id() {
  aws ec2 describe-vpcs --filters "Name=tag:Name,Values=ride-vpc" \
    --query 'Vpcs[0].VpcId' --output text
}
subnet_id() { # subnet_id <name>
  aws ec2 describe-subnets --filters "Name=tag:Name,Values=$1" \
    --query 'Subnets[0].SubnetId' --output text
}
sg_id() { # sg_id <group-name>
  aws ec2 describe-security-groups \
    --filters "Name=group-name,Values=$1" "Name=vpc-id,Values=$(vpc_id)" \
    --query 'SecurityGroups[0].GroupId' --output text
}
instance_id() { # instance_id <tier>
  aws ec2 describe-instances \
    --filters "Name=tag:Project,Values=$PROJECT" "Name=tag:Tier,Values=$1" \
              "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[0].Instances[0].InstanceId' --output text
}
