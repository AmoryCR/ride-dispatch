#!/usr/bin/env bash
# Step 2a - network: VPC, public + private subnet, IGW, NAT gateway, route
# tables and one security group per tier (same layout as Lab 3).
#
#   MY_IP=<your laptop public IP> ./02-network.sh
#   (find it at https://checkip.amazonaws.com - CloudShell's own IP is not yours)
set -euo pipefail
cd "$(dirname "$0")"
source ./00-vars.sh

: "${MY_IP:?Set MY_IP to your laptop public IPv4, e.g. MY_IP=41.33.10.20 ./02-network.sh}"
if ! [[ "$MY_IP" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]; then
  echo "MY_IP must be a plain IPv4 address (no /32)"; exit 1
fi
if [ "$(vpc_id)" != "None" ]; then
  echo "ride-vpc already exists. Run ./99-cleanup.sh first if you want to rebuild."; exit 1
fi

say "VPC and subnets"
VPC=$(aws ec2 create-vpc --cidr-block 10.0.0.0/16 \
  --tag-specifications "$(tags vpc ride-vpc)" --query Vpc.VpcId --output text)
aws ec2 modify-vpc-attribute --vpc-id "$VPC" --enable-dns-support '{"Value":true}'
aws ec2 modify-vpc-attribute --vpc-id "$VPC" --enable-dns-hostnames '{"Value":true}'
PUB=$(aws ec2 create-subnet --vpc-id "$VPC" --cidr-block 10.0.1.0/24 --availability-zone "$AZ" \
  --tag-specifications "$(tags subnet ride-public-a)" --query Subnet.SubnetId --output text)
PRIV=$(aws ec2 create-subnet --vpc-id "$VPC" --cidr-block 10.0.2.0/24 --availability-zone "$AZ" \
  --tag-specifications "$(tags subnet ride-private-a)" --query Subnet.SubnetId --output text)
aws ec2 modify-subnet-attribute --subnet-id "$PUB" --map-public-ip-on-launch
echo "vpc $VPC   public $PUB   private $PRIV"

say "Internet gateway + public route table"
IGW=$(aws ec2 create-internet-gateway \
  --tag-specifications "$(tags internet-gateway ride-igw)" \
  --query InternetGateway.InternetGatewayId --output text)
aws ec2 attach-internet-gateway --internet-gateway-id "$IGW" --vpc-id "$VPC"
PUB_RT=$(aws ec2 create-route-table --vpc-id "$VPC" \
  --tag-specifications "$(tags route-table ride-public-rt)" --query RouteTable.RouteTableId --output text)
aws ec2 create-route --route-table-id "$PUB_RT" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW" >/dev/null
aws ec2 associate-route-table --route-table-id "$PUB_RT" --subnet-id "$PUB" >/dev/null

say "NAT gateway (takes 1-3 minutes) + private route table"
EIP=$(aws ec2 allocate-address --domain vpc \
  --tag-specifications "$(tags elastic-ip ride-nat-eip)" --query AllocationId --output text)
NAT=$(aws ec2 create-nat-gateway --subnet-id "$PUB" --allocation-id "$EIP" \
  --tag-specifications "$(tags natgateway ride-nat)" --query NatGateway.NatGatewayId --output text)
aws ec2 wait nat-gateway-available --nat-gateway-ids "$NAT"
PRIV_RT=$(aws ec2 create-route-table --vpc-id "$VPC" \
  --tag-specifications "$(tags route-table ride-private-rt)" --query RouteTable.RouteTableId --output text)
aws ec2 create-route --route-table-id "$PRIV_RT" --destination-cidr-block 0.0.0.0/0 --nat-gateway-id "$NAT" >/dev/null
aws ec2 associate-route-table --route-table-id "$PRIV_RT" --subnet-id "$PRIV" >/dev/null
echo "nat $NAT"

say "Security groups (one per tier, each only trusts the tier in front of it)"
new_sg() { # new_sg <name> <description>
  aws ec2 create-security-group --group-name "$1" --description "$2" --vpc-id "$VPC" \
    --tag-specifications "$(tags security-group "$1")" --query GroupId --output text
}
allow_cidr() { aws ec2 authorize-security-group-ingress --group-id "$1" --protocol tcp --port "$2" --cidr "$3" >/dev/null; }
allow_sg()   { aws ec2 authorize-security-group-ingress --group-id "$1" --protocol tcp --port "$2" --source-group "$3" >/dev/null; }

JUMP_SG=$(new_sg ride-jump-sg "Jump server - SSH from the admin IP only")
CLIENT_SG=$(new_sg ride-client-sg "Client tier - web via Cloudflare Tunnel, SSH from jump")
SERVER_SG=$(new_sg ride-server-sg "Server tier - API from client tier, SSH from jump")
DB_SG=$(new_sg ride-db-sg "Database tier - Postgres from server and jump only")

allow_cidr "$JUMP_SG"   22   "$MY_IP/32"
allow_cidr "$CLIENT_SG" 80   "$MY_IP/32"      # temporary: removed in Step 4 once the tunnel is up
allow_sg   "$CLIENT_SG" 22   "$JUMP_SG"
allow_sg   "$SERVER_SG" 3000 "$CLIENT_SG"
allow_sg   "$SERVER_SG" 22   "$JUMP_SG"
allow_sg   "$DB_SG"     5432 "$SERVER_SG"
allow_sg   "$DB_SG"     5432 "$JUMP_SG"
allow_sg   "$DB_SG"     22   "$JUMP_SG"

echo "jump $JUMP_SG   client $CLIENT_SG   server $SERVER_SG   db $DB_SG"
say "Network ready. Next: ./03-compute.sh"
