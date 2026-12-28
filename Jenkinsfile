// Declarative Jenkins pipeline for aegispay-deploy (GitOps Helm umbrella chart).
// Validates raw YAML syntax, Helm chart lint, and rendered namespace manifests prior to merge.

pipeline {
  agent any

  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '20'))
    timeout(time: 10, unit: 'MINUTES')
  }

  stages {
    stage('Checkout') {
      steps {
        checkout scm
      }
    }

    stage('YAML Syntax Check') {
      steps {
        sh '''
python3 - <<'PY'
import os, sys, yaml
skip_dirs = {".git", "node_modules", "templates"}
errors = []
checked = 0
for root, dirs, files in os.walk("."):
    dirs[:] = [d for d in dirs if d not in skip_dirs]
    for fname in sorted(files):
        if fname.endswith((".yml", ".yaml")):
            path = os.path.join(root, fname)
            checked += 1
            try:
                with open(path, "r", encoding="utf-8") as fh:
                    list(yaml.safe_load_all(fh))
            except yaml.YAMLError as exc:
                errors.append(f"{path}: {exc}")
print(f"Checked {checked} YAML file(s).")
if errors:
    print("\\n".join(errors))
    sys.exit(1)
PY
'''
      }
    }

    stage('Helm Lint & Render') {
      steps {
        sh '''
          helm lint charts/aegispay-chart
          helm lint .
          helm template aegispay . -f values-default.yaml -f namespaces/aegispay-core.yaml > /dev/null
          helm template aegispay . -f values-default.yaml -f namespaces/aegispay-pci.yaml > /dev/null
        '''
      }
    }
  }

  post {
    failure {
      echo 'Helm/YAML validation failed — do not merge until manifests render cleanly.'
    }
  }
}
