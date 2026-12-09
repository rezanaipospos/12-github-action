#!/usr/bin/env bash
# Tambah aturan ingress SSH (tcp/22) ke Security Group lab Swarm dari laptop Anda.
# Contoh: ./scripts/allow-ssh-cidr.sh sg-0123abcd 1.2.3.4/32
set -euo pipefail

SG_ID="${1:-}"
CIDR="${2:-}"
REGION="${AWS_REGION:-ap-southeast-3}"
DESC="${3:-GitHub Actions or lab SSH allowlist}"

if [[ -z "$SG_ID" || -z "$CIDR" ]]; then
  echo "Usage: $0 <security-group-id> <cidr> [description]" >&2
  echo "Contoh: $0 sg-0abc123 203.0.113.10/32 'GHA runner egress'" >&2
  exit 1
fi

aws ec2 authorize-security-group-ingress \
  --region "$REGION" \
  --group-id "$SG_ID" \
  --ip-permissions "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=${CIDR},Description=${DESC}}]"

echo "[OK] SSH ${CIDR} ditambahkan ke ${SG_ID} (${REGION})."
