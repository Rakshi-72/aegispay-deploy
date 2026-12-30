#!/usr/bin/env bash
set -euo pipefail

# Simulates the CI step triggered when a microservice PR merges:
# bumps that MS's version in Chart.yaml annotations AND values-default.yaml imageTag.
#
# Usage:
#   bash scripts/bump-service-version.sh <service-key> <new-version>
#   Example: bash scripts/bump-service-version.sh payment 1.4.0

SERVICE_KEY="${1:-}"
NEW_VERSION="${2:-}"

if [[ -z "$SERVICE_KEY" || -z "$NEW_VERSION" ]]; then
  echo "Usage: $0 <payment|ledger|risk|notification> <version>"
  exit 1
fi

case "$SERVICE_KEY" in
  payment)      SVC_NAME="aegispay-payment-edsa-svc" ;;
  ledger)       SVC_NAME="aegispay-ledger-edsa-svc" ;;
  risk)         SVC_NAME="aegispay-risk-soa-svc" ;;
  notification) SVC_NAME="aegispay-notification-eda-svc" ;;
  *)
    echo "Unknown service key: $SERVICE_KEY (expected: payment|ledger|risk|notification)"
    exit 1
    ;;
esac

# TARGET_ROOT lets the promote workflow run these scripts against another checkout.
REPO_ROOT="${TARGET_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"

# 1. Update that microservice's imageTag block in values-default.yaml.
#    The search stops at the next key, so a missing imageTag never hits another service.
if ! awk -v key="    ${SERVICE_KEY}:" -v tag="$NEW_VERSION" '
  in_svc && (/^    [^ #]/ || /^  [^ #]/ || /^[^ #]/) { in_svc = 0 }
  $0 == key { in_svc = 1 }
  in_svc && $1 == "imageTag:" {
    # Replace the value whether it is double quoted, single quoted or bare.
    if (sub(/imageTag:[ \t]*("[^"]*"|\047[^\047]*\047|[^ \t#]+)/, "imageTag: \"" tag "\"")) found = 1
    in_svc = 0
  }
  { print }
  END { exit found ? 0 : 1 }
' "$REPO_ROOT/values-default.yaml" > "$REPO_ROOT/values-default.yaml.tmp"; then
  rm -f "$REPO_ROOT/values-default.yaml.tmp"
  echo "No imageTag for '${SERVICE_KEY}' in values-default.yaml" >&2
  exit 1
fi
mv "$REPO_ROOT/values-default.yaml.tmp" "$REPO_ROOT/values-default.yaml"

# 2. Update Chart.yaml annotation for release tracking
sed -i.bak -E "s|(aegispay\.io/${SVC_NAME#aegispay-}: \")[^\"]+(\")|\1${NEW_VERSION}\2|" "$REPO_ROOT/Chart.yaml"
rm -f "$REPO_ROOT/Chart.yaml.bak"

echo "Updated ${SVC_NAME} -> ${NEW_VERSION} in Chart.yaml and values-default.yaml"
