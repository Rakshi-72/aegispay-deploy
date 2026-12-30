#!/usr/bin/env bash
set -euo pipefail

SOURCE_REF="${1:-}"
SERVICE="${2:-all}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="${TARGET_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"

if [[ -z "$SOURCE_REF" ]]; then
  echo "Usage: $0 <source-ref> [all|payment|ledger|risk|notification]" >&2
  exit 1
fi

case "$SERVICE" in
  all)
    SERVICES="$(awk '
      /^  services:/ { in_services = 1; next }
      in_services && /^  [^ ]/ { in_services = 0 }
      in_services && /^    [a-z0-9-]+:$/ { gsub(/[ :]/, ""); print }
    ' < <(git -C "$REPO_ROOT" show "${SOURCE_REF}:values-default.yaml"))"
    ;;
  payment|ledger|risk|notification) SERVICES="$SERVICE" ;;
  *)
    echo "Unknown service selector: $SERVICE" >&2
    exit 1
    ;;
esac

if [[ -z "$SERVICES" ]]; then
  echo "No services found in ${SOURCE_REF}:values-default.yaml" >&2
  exit 1
fi

for key in $SERVICES; do
  tag="$(git -C "$REPO_ROOT" show "${SOURCE_REF}:values-default.yaml" | awk -v key="    ${key}:" '
    in_service && /^    [A-Za-z0-9_-]+:[[:space:]]*(#.*)?$/ { in_service = 0 }
    $0 == key { in_service = 1; service_count++ }
    in_service && $1 == "imageTag:" {
      tag_count++
      value = $2
      gsub(/^["\047]|["\047]$/, "", value)
      print value
      in_service = 0
    }
    END { if (service_count != 1 || tag_count != 1) exit 1 }
  ')"

  if [[ -z "$tag" || ! "$tag" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]]; then
    echo "Missing or invalid imageTag for '$key' in ${SOURCE_REF}." >&2
    exit 1
  fi

  TARGET_ROOT="$REPO_ROOT" bash "$SCRIPT_DIR/bump-service-version.sh" "$key" "$tag"
done
