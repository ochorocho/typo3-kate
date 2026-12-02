{{/* Labels of a service: call with (dict "ctx" . "name" "solr") */}}
{{- define "services.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .ctx.Chart.Name .ctx.Chart.Version | replace "+" "_" }}
app.kubernetes.io/managed-by: {{ .ctx.Release.Service }}
app.kubernetes.io/part-of: typo3-kate
{{ include "services.selectorLabels" . }}
{{- end -}}

{{- define "services.selectorLabels" -}}
app.kubernetes.io/name: {{ .name }}
app.kubernetes.io/instance: {{ .ctx.Release.Name }}
{{- end -}}

{{/* Keycloak: public URL without a trailing slash */}}
{{- define "services.keycloakUrl" -}}
{{- printf "https://%s" (required "keycloak.domain is required, e.g. auth.example.com" .Values.keycloak.domain) -}}
{{- end -}}
