#!/usr/bin/env bash
set -euo pipefail

SERVICE_KEY="${1:-}"
NEW_VERSION="${2:-}"

if [[ -z "$SERVICE_KEY" || -z "$NEW_VERSION" ]]; then
  echo "Usage: $0 <payment|ledger|risk|notification> <image-tag>" >&2
  exit 1
fi

if [[ ! "$NEW_VERSION" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]]; then
  echo "Invalid image tag: '$NEW_VERSION'" >&2
  exit 1
fi

case "$SERVICE_KEY" in
  payment)      SVC_NAME="aegispay-payment-edsa-svc" ;;
  ledger)       SVC_NAME="aegispay-ledger-edsa-svc" ;;
  risk)         SVC_NAME="aegispay-risk-soa-svc" ;;
  notification) SVC_NAME="aegispay-notification-eda-svc" ;;
  *)
    echo "Unknown service key: $SERVICE_KEY (expected: payment|ledger|risk|notification)" >&2
    exit 1
    ;;
esac

REPO_ROOT="${TARGET_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
VALUES_FILE="$REPO_ROOT/values-default.yaml"
CHART_FILE="$REPO_ROOT/Chart.yaml"
VALUES_TMP="$VALUES_FILE.tmp"
CHART_TMP="$CHART_FILE.tmp"
ANNOTATION="aegispay.io/${SVC_NAME#aegispay-}"

cleanup() { rm -f "$VALUES_TMP" "$CHART_TMP"; }
trap cleanup EXIT

if ! awk -v key="    ${SERVICE_KEY}:" -v tag="$NEW_VERSION" '
  in_service && /^    [A-Za-z0-9_-]+:[[:space:]]*(#.*)?$/ { in_service = 0 }
  $0 == key { in_service = 1; service_count++ }
  in_service && $1 == "imageTag:" {
    tag_count++
    if (tag_count == 1 && sub(/imageTag:[[:space:]]*("[^"]*"|\047[^\047]*\047|[^[:space:]#]+)/,
                              "imageTag: \"" tag "\"")) found = 1
    in_service = 0
  }
  { print }
  END { exit (service_count == 1 && tag_count == 1 && found) ? 0 : 1 }
' "$VALUES_FILE" > "$VALUES_TMP"; then
  echo "Expected exactly one imageTag in service block '$SERVICE_KEY'." >&2
  exit 1
fi

if [[ "$(grep -F -c "  $ANNOTATION: \"" "$CHART_FILE" || true)" != "1" ]]; then
  echo "Expected exactly one Chart.yaml annotation for '$ANNOTATION'." >&2
  exit 1
fi
sed -E "s|(  aegispay\\.io/${SVC_NAME#aegispay-}: \")[^\"]+(\")|\\1${NEW_VERSION}\\2|"   "$CHART_FILE" > "$CHART_TMP"
if [[ "$(grep -F -c "  $ANNOTATION: \"$NEW_VERSION\"" "$CHART_TMP" || true)" != "1" ]]; then
  echo "Failed to update Chart.yaml annotation for '$ANNOTATION'." >&2
  exit 1
fi

mv "$VALUES_TMP" "$VALUES_FILE"
mv "$CHART_TMP" "$CHART_FILE"
trap - EXIT
echo "Updated $SVC_NAME -> $NEW_VERSION in Chart.yaml and values-default.yaml"
