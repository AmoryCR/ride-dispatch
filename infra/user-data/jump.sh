#!/bin/bash
# First-boot script for the jump server: only the PostgreSQL client tools.
set -euo pipefail
exec > >(tee /var/log/ride-bootstrap.log) 2>&1

for i in $(seq 1 12); do
  { dnf install -y postgresql16 || dnf install -y postgresql15; } && break
  echo "dnf not ready yet (attempt $i), retrying in 10 s"
  sleep 10
done
echo "bootstrap done"
