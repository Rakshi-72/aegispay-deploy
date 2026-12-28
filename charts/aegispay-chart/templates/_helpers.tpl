{{- define "aegispay.labels" -}}
app.kubernetes.io/part-of: aegispay
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{- end -}}
