#!/usr/bin/env bash
set -euo pipefail

# Run ONCE after reviewing and making your initial commit on the `iso` branch:
#   bash scripts/create-env-branches.sh
#
# Creates the org-standard environment promotion branches:
#   iso -> qcp -> uat -> pdt -> prd
# Each branch updates `values-default.yaml` baseline values (env name, profile, log level, replicas, risk posture).

if ! git rev-parse --verify HEAD >/dev/null 2>&1; then
  echo "ERROR: No commits yet. Review changes and create the initial commit on 'iso' first."
  exit 1
fi

apply_env() {
  local env="$1" profile="$2" log_level="$3" replicas="$4" risk_policy="$5" sm="$6"
  git checkout -B "$env" iso
  sed -i.bak -E "s|(AEGIS_ENV: \")[^\"]+(\")|\1${env}\2|" values-default.yaml
  sed -i.bak -E "s|(QUARKUS_PROFILE: \")[^\"]+(\")|\1${profile}\2|" values-default.yaml
  sed -i.bak -E "s|(QUARKUS_LOG_LEVEL: \")[^\"]+(\")|\1${log_level}\2|" values-default.yaml
  sed -i.bak -E "s|(AEGIS_RISK_FAILURE_POLICY: \")[^\"]+(\")|\1${risk_policy}\2|" values-default.yaml
  sed -i.bak -E "s|(replicas: )[0-9]+|\1${replicas}|g" values-default.yaml
  sed -i.bak -E "s|(minReplicas: )[0-9]+|\1${replicas}|g" values-default.yaml
  rm -f values-default.yaml.bak
  # Update serviceMonitor enabled reliably with awk
  awk -v sm="$sm" '
    $1 == "serviceMonitor:" { in_sm = 1; print; next }
    in_sm && $1 == "enabled:" { print "    enabled: " sm; in_sm = 0; next }
    { print }
  ' values-default.yaml > values-default.yaml.tmp
  mv values-default.yaml.tmp values-default.yaml
  git add values-default.yaml
  git commit -m "chore(${env}): configure ${env} branch baseline values"
}

apply_env qcp "prod"      "INFO" 1 "SOFT_REVIEW" false
apply_env uat "prod,mtls" "INFO" 2 "SOFT_REVIEW" true
apply_env pdt "prod,mtls" "INFO" 2 "FAIL_CLOSED" true
apply_env prd "prod,mtls" "WARN" 3 "FAIL_CLOSED" true

git checkout iso
echo "Created branches: iso, qcp, uat, pdt, prd"
