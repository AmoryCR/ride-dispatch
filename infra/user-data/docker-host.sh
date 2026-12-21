#!/bin/bash
# First-boot script for the client and server instances: install Docker only.
# The application containers are delivered later by deploy/remote-deploy.sh.
set -euo pipefail
exec > >(tee /var/log/ride-bootstrap.log) 2>&1

for i in $(seq 1 12); do
  dnf install -y docker && break
  echo "dnf not ready yet (attempt $i), retrying in 10 s"
  sleep 10
done
systemctl enable --now docker
usermod -aG docker ec2-user
mkdir -p /opt/ride
echo "bootstrap done"
