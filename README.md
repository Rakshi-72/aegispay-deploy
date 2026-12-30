# aegispay-deploy (GitOps Umbrella Deployment Repo)

Central deployment & configuration repository for all AegisPay microservices using **branch-per-environment GitOps** (`iso` → `qcp` → `uat` → `pdt` → `prd`) with **layered Helm values**.

## Branch Promotion Flow
```text
MS PR merged ──► CI runs scripts/bump-service-version.sh on `iso`
             ──► Argo CD ("Deployment Manager") syncs `iso`
             ──► Promote via PR: iso → qcp → uat → pdt → prd
```

## Promoting an Environment
Run **Actions → promote** from the `iso` branch and pick the target environment and service. The workflow reads its version-controlled scripts from `origin/iso`, while it edits only the selected target environment's values. There is one promotion branch and PR per target; subsequent service promotions update that same PR rather than creating competing PRs.

The PR copies image tags from the previous environment (`iso` → `qcp` → `uat` → `pdt` → `prd`) and leaves the target's environment-specific configuration untouched.

One-time setup: push the environment branches (`git push origin qcp uat pdt prd`), protect each branch with PR-required rules, and enable **Settings → Actions → General → Allow GitHub Actions to create and approve pull requests**.

## Configuration Layering Precedence (Lowest → Highest)
1. [charts/aegispay-chart/values.yaml](file:///D:/coding/aegispay-deploy/charts/aegispay-chart/values.yaml) — chart structural baseline
2. [values-default.yaml](file:///D:/coding/aegispay-deploy/values-default.yaml) — **global env (`global.env`)** + **per-MS config & `imageTag`**
3. `namespaces/<namespace>.yaml` — **namespace-level overrides** ([aegispay-core.yaml](file:///D:/coding/aegispay-deploy/namespaces/aegispay-core.yaml), [aegispay-pci.yaml](file:///D:/coding/aegispay-deploy/namespaces/aegispay-pci.yaml))

> **Secrets rule:** Never commit plaintext secrets here — inject them at runtime via External Secrets Operator / Vault / Sealed Secrets.

## Local Validation Commands
```bash
helm lint charts/aegispay-chart
helm lint .
helm template aegispay . -f values-default.yaml -f namespaces/aegispay-core.yaml
helm template aegispay . -f values-default.yaml -f namespaces/aegispay-pci.yaml

# Simulate an MS PR merge bumping payment version on the current branch:
bash scripts/bump-service-version.sh payment 1.0.1

# After reviewing and creating the initial commit on `iso`, generate all 5 env branches:
bash scripts/create-env-branches.sh
```

## Notes
- Open-source equivalent of an internal "Deployment Manager": [argocd/application-set.yaml](file:///D:/coding/aegispay-deploy/argocd/application-set.yaml) (matrix generator over the 5 branches × 2 namespaces).
- Trade-off to remember for interviews: **branch-per-env** makes per-branch RBAC easy (`prd` restricted to SREs), whereas **folder-per-env on `main`** avoids long-lived branch drift and simplifies `uat` vs `prd` diffs.
