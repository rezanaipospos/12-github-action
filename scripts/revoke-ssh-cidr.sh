#!/usr/bin/env bash
# Cabut aturan ingress SSH (tcp/22) dari Security Group lab.
# Contoh: ./scripts/revoke-ssh-cidr.sh sg-0123abcd 1.2.3.4/32
set -euo pipefail

SG_ID="${1:-}"
CIDR="${2:-}"
REGION="${AWS_REGION:-ap-southeast-3}"

if [[ -z "$SG_ID" || -z "$CIDR" ]]; then
  echo "Usage: $0 <security-group-id> <cidr>" >&2
  exit 1
fi

aws ec2 revoke-security-group-ingress \
  --region "$REGION" \
  --group-id "$SG_ID" \
  --ip-permissions "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=${CIDR}}]"

echo "[OK] SSH ${CIDR} dicabut dari ${SG_ID} (${REGION})."
