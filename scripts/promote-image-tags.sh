#!/usr/bin/env bash
set -euo pipefail

# Copies image tags from the previous environment into the current checkout.
# Only imageTag (values-default.yaml) and the release annotations (Chart.yaml) change,
# so env-specific config on the target branch is never overwritten.
#
# Usage:   bash scripts/promote-image-tags.sh <source-ref> [all|payment|ledger|risk|notification]
# Example: bash scripts/promote-image-tags.sh origin/iso payment

SOURCE_REF="${1:-}"
SERVICE="${2:-all}"

if [[ -z "$SOURCE_REF" ]]; then
  echo "Usage: $0 <source-ref> [all|payment|ledger|risk|notification]" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="${TARGET_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
SOURCE_VALUES="$(git -C "$REPO_ROOT" show "${SOURCE_REF}:values-default.yaml")"

if [[ "$SERVICE" == "all" ]]; then
  SERVICES="$(awk '
    /^  services:/ { in_services = 1; next }
    in_services && /^  [^ ]/ { in_services = 0 }
    in_services && /^    [a-z0-9-]+:$/ { gsub(/[ :]/, ""); print }
  ' <<<"$SOURCE_VALUES")"
else
  SERVICES="$SERVICE"
fi

if [[ -z "$SERVICES" ]]; then
  echo "No services found in ${SOURCE_REF}:values-default.yaml" >&2
  exit 1
fi

for key in $SERVICES; do
  tag="$(awk -v key="    ${key}:" '
    $0 == key { in_svc = 1; next }
    in_svc && /^    [^ ]/ { exit }
    in_svc && $1 == "imageTag:" { gsub(/["\047]/, "", $2); print $2; exit }
  ' <<<"$SOURCE_VALUES")"
  if [[ -z "$tag" ]]; then
    echo "No imageTag for '${key}' in ${SOURCE_REF}" >&2
    exit 1
  fi
  TARGET_ROOT="$REPO_ROOT" bash "$SCRIPT_DIR/bump-service-version.sh" "$key" "$tag"
done
