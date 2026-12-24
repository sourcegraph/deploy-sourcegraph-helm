{{/*
Expand the name of the chart.
*/}}
{{- define "sourcegraph.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "sourcegraph.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "sourcegraph.labels" -}}
{{ include "sourcegraph.helmLabels" . }}
{{- if .Values.sourcegraph.labels }}
{{ toYaml .Values.sourcegraph.labels }}
{{- end }}
{{- end }}

{{/*
The standard Helm labels, without sourcegraph.labels.
*/}}
{{- define "sourcegraph.helmLabels" -}}
helm.sh/chart: {{ include "sourcegraph.chart" . }}
app.kubernetes.io/name: {{ include "sourcegraph.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
The labels a user set in the maps passed, merged in order so a later map wins,
so each key is rendered once: Kustomize and kubeconform -strict reject a key
rendered twice. Fails on a key the chart sets itself, which the template
renders after these labels. Renders nothing when no label is set.

{{ include "sourcegraph.userLabels" (list .Values.sourcegraph.labels .Values.frontend.labels) }}
*/}}
{{- define "sourcegraph.userLabels" -}}
{{- $labels := dict -}}
{{- range . -}}
{{- range $key, $value := . -}}
{{- $_ := set $labels $key $value -}}
{{- end -}}
{{- end -}}
{{- range $key := list "app" "deploy" "group" "type" "worker-replica" "category" "app.kubernetes.io/component" "helm.sh/chart" "app.kubernetes.io/name" "app.kubernetes.io/instance" "app.kubernetes.io/version" "app.kubernetes.io/managed-by" -}}
{{- if hasKey $labels $key -}}
{{- fail (printf "sourcegraph.labels, sourcegraph.serviceLabels, sourcegraph.podLabels, and <serviceName>.labels, serviceLabels, and podLabels must not set the label %q, which the chart sets itself" $key) -}}
{{- end -}}
{{- end -}}
{{- with $labels }}{{ toYaml . }}{{ end -}}
{{- end }}

{{/*
Labels for a component's objects other than its Services and pods:
sourcegraph.labels, then <serviceName>.labels.

{{ include "sourcegraph.objectLabels" (list . .Values.frontend) }}
*/}}
{{- define "sourcegraph.objectLabels" -}}
{{- include "sourcegraph.userLabels" (list (index . 0).Values.sourcegraph.labels (index . 1).labels) -}}
{{- end }}

{{/*
Labels for a component's Services: sourcegraph.serviceLabels, then
<serviceName>.serviceLabels.

{{ include "sourcegraph.serviceLabels" (list . .Values.frontend) }}
*/}}
{{- define "sourcegraph.serviceLabels" -}}
{{- include "sourcegraph.userLabels" (list (index . 0).Values.sourcegraph.serviceLabels (index . 1).serviceLabels) -}}
{{- end }}

{{/*
Labels for a component's pods: sourcegraph.podLabels, then
<serviceName>.podLabels, without the selector labels, which the template
renders before them. Fails on a pod label that would change a selector label,
so the workload's selector would no longer match its pods, and on a label pod
templates set themselves. Pods do not get app.kubernetes.io/component from the
chart: Sourcegraph Cloud sets it in podLabels, and its monitoring selects on it.

{{ include "sourcegraph.podLabels" (list . .Values.frontend) }}
*/}}
{{- define "sourcegraph.podLabels" -}}
{{- $labels := dict -}}
{{- range (list (index . 0).Values.sourcegraph.podLabels (index . 1).podLabels) -}}
{{- range $key, $value := . -}}
{{- $_ := set $labels $key $value -}}
{{- end -}}
{{- end -}}
{{- range $key := list "app" "deploy" "group" "type" "worker-replica" -}}
{{- if hasKey $labels $key -}}
{{- fail (printf "sourcegraph.podLabels and <serviceName>.podLabels must not set the label %q, which the chart sets itself" $key) -}}
{{- end -}}
{{- end -}}
{{- range $key, $value := include "sourcegraph.selectorLabels" . | fromYaml -}}
{{- if and (hasKey $labels $key) (ne (toString (get $labels $key)) (toString $value)) -}}
{{- fail (printf "sourcegraph.podLabels and <serviceName>.podLabels must not change the selector label %q from %q" $key (toString $value)) -}}
{{- end -}}
{{- $_ := unset $labels $key -}}
{{- end -}}
{{- with $labels }}{{ toYaml . }}{{ end -}}
{{- end }}

{{/*
Selector labels, shared by a component's workload selector, pod labels, and
Service and PodDisruptionBudget selectors, so they cannot drift apart.

Pass the root context and the component's values:

{{ include "sourcegraph.selectorLabels" (list . .Values.frontend) }}
*/}}
{{- define "sourcegraph.selectorLabels" -}}
{{- $top := index . 0 -}}
{{- if not $top.Values.sourcegraph.selectorLabelsOverride -}}
app.kubernetes.io/name: {{ include "sourcegraph.name" $top }}
app.kubernetes.io/instance: {{ $top.Release.Name }}
{{- end }}
{{- with include "sourcegraph.customSelectorLabels" . }}
{{ . }}
{{- end }}
{{- end }}

{{/*
The selector labels set in values: sourcegraph.selectorLabelsOverride, which
replaces the default selector labels on every component, merged with the
component's extraSelectorLabels. Empty by default.

These exist to adopt workloads created outside this chart, whose selectors
are immutable. The chart sets the labels in $chartLabels itself, so
overriding one would stop a selector from matching its pods.
*/}}
{{- define "sourcegraph.customSelectorLabels" -}}
{{- $top := index . 0 -}}
{{- $component := index . 1 -}}
{{- $chartLabels := list "app" "deploy" "group" "type" "worker-replica" -}}
{{- $labels := mergeOverwrite (dict) ($top.Values.sourcegraph.selectorLabelsOverride | default dict) ($component.extraSelectorLabels | default dict) -}}
{{- range $chartLabel := $chartLabels -}}
{{- if hasKey $labels $chartLabel -}}
{{- fail (printf "sourcegraph.selectorLabelsOverride and <serviceName>.extraSelectorLabels must not set the label %q, which the chart sets itself" $chartLabel) -}}
{{- end -}}
{{- end -}}
{{- with $labels -}}
{{ toYaml . }}
{{- end -}}
{{- end }}

{{/*
Create the name of the service account to use

When calling these partial functions,

For top-level services, pass in the top-level values:

{{ include "sourcegraph.serviceAccountName" (list . "frontend") }}

frontend:
  serviceAccount:
    create: false

For nested services, pass in the nested values:

{{ include "sourcegraph.serviceAccountName" (list .Values.openTelemetry "gateway") }}

openTelemetry:
  gateway:
    serviceAccount:
      create: false
*/}}
{{- define "sourcegraph.serviceAccountName" -}}
{{- $top := index . 0 }}
{{- if hasKey $top "Values" -}}
{{- $top = index $top "Values" -}}
{{- end -}}
{{- $service := index . 1 }}
{{- $defaultServiceAccountName := (index $top $service "name") }}
{{- default $defaultServiceAccountName (index $top $service "serviceAccount" "name") }}
{{- end -}}

{{- define "sourcegraph.renderServiceAccountName" -}}
{{- $top := index . 0 }}
{{- if hasKey $top "Values" -}}
{{- $top = index $top "Values" -}}
{{- end -}}
{{- $service := index . 1 }}
{{- if or (index $top $service "serviceAccount" "create") (index $top $service "serviceAccount" "name") }}
serviceAccountName: {{ include "sourcegraph.serviceAccountName" (list $top $service) }}
{{- end -}}
{{- end -}}

{{- define "sourcegraph.serviceAccountAnnotations" -}}
{{- $top := index . 0 }}
{{- if hasKey $top "Values" -}}
{{- $top = index $top "Values" -}}
{{- end -}}
{{- $service := index . 1 }}
{{- with (index $top $service "serviceAccount" "annotations") }}
annotations:
{{- . | toYaml | trim | nindent 2 }}
{{- end }}
{{- end }}

{{/*
Create the docker image reference and allow it to be overridden on a per-service basis
Default tags are toggled between a global and service-specific setting by the
useGlobalTagAsDefault configuration
The image repository defaults to the global sourcegraph.image.repository, but can be
overridden on a per-service basis via the service's image.repository setting
*/}}
{{- define "sourcegraph.image" -}}
{{- $top := index . 0 }}
{{- $service := index . 1 }}
{{- $imageName := (index $top.Values $service "image" "name")}}
{{- $defaultTag := (index $top.Values $service "image" "defaultTag")}}
{{- $defaultTagPrefix := (index $top.Values $service "image" "defaultTagPrefix")}}
{{- $repository := default $top.Values.sourcegraph.image.repository (index $top.Values $service "image" "repository") }}
{{- if $top.Values.sourcegraph.image.useGlobalTagAsDefault }}{{ $defaultTag = (tpl $top.Values.sourcegraph.image.defaultTag $top) }}{{ end }}

{{- $repository }}/{{ $imageName }}:{{ $defaultTagPrefix }}{{ default $defaultTag (index $top.Values $service "image" "tag") }}
{{- end }}

{{- define "sourcegraph.nodeSelector" -}}
{{- $top := index . 0 }}
{{- $service := index . 1 }}
{{- $globalNodeSelector := (index $top.Values "sourcegraph" "nodeSelector") }}
{{- $serviceNodeSelector := (index $top.Values $service "nodeSelector") }}
nodeSelector:
{{- if $serviceNodeSelector }}
{{- $serviceNodeSelector | toYaml | trim | nindent 2 }}
{{- else if $globalNodeSelector }}
{{- $globalNodeSelector | toYaml | trim | nindent 2 }}
{{- end }}
{{- end }}

{{- define "sourcegraph.affinity" -}}
{{- $top := index . 0 }}
{{- $service := index . 1 }}
{{- $globalAffinity := (index $top.Values "sourcegraph" "affinity") }}
{{- $serviceAffinity := (index $top.Values $service "affinity") }}
affinity:
{{- if $serviceAffinity }}
{{- tpl ($serviceAffinity | toYaml) $top | trim | nindent 2 }}
{{- else if $globalAffinity }}
{{- tpl ($globalAffinity | toYaml) $top | trim | nindent 2 }}
{{- end }}
{{- end }}

{{- define "sourcegraph.tolerations" -}}
{{- $top := index . 0 }}
{{- $service := index . 1 }}
{{- $globalTolerations := (index $top.Values "sourcegraph" "tolerations") }}
{{- $serviceTolerations := (index $top.Values $service "tolerations") }}
tolerations:
{{- if $serviceTolerations }}
{{- $serviceTolerations | toYaml | trim | nindent 2 }}
{{- else if $globalTolerations }}
{{- $globalTolerations | toYaml | trim | nindent 2 }}
{{- end }}
{{- end }}

{{/*
Jaeger common labels
*/}}
{{- define "sourcegraph.jaeger.labels" -}}
helm.sh/chart: {{ include "sourcegraph.chart" . }}
{{ include "sourcegraph.jaeger.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Jaeger selector labels
*/}}
{{- define "sourcegraph.jaeger.selectorLabels" -}}
app.kubernetes.io/name: jaeger
{{- end }}

{{- define "sourcegraph.openTelemetryEnv" -}}
{{- if .Values.openTelemetry.enabled -}}
{{- if eq (.Values.openTelemetry.agent.kind | default "DaemonSet") "Deployment" -}}
- name: OTEL_EXPORTER_OTLP_ENDPOINT
  value: http://otel-collector:4317
{{- else -}}
# OTEL_AGENT_HOST must be defined before OTEL_EXPORTER_OTLP_ENDPOINT to substitute the node IP on which the DaemonSet pod instance runs in the latter variable
- name: OTEL_AGENT_HOST
  valueFrom:
    fieldRef:
      fieldPath: status.hostIP
- name: OTEL_EXPORTER_OTLP_ENDPOINT
  value: http://$(OTEL_AGENT_HOST):{{ toYaml .Values.openTelemetry.agent.hostPorts.grpcOtlp }}
{{- end }}
{{- end }}
{{- end }}

{{- define "sourcegraph.databaseAuth" -}}
{{- $top := index . 0 -}}
{{- $service := index . 1 -}}
{{- $prefix := index . 2 -}}
{{- $secretName := (index $top.Values $service "name") -}}
{{- $secretName := printf "%s-auth" $secretName -}}
{{- if (index $top.Values $service "auth" "existingSecret") }}{{- $secretName = (index $top.Values $service "auth" "existingSecret") }}{{- end -}}
- name: {{ printf "%sDATABASE" $prefix }}
  valueFrom:
    secretKeyRef:
      key: database
      name: {{ $secretName }}
- name: {{ printf "%sHOST" $prefix }}
  valueFrom:
    secretKeyRef:
      key: host
      name: {{ $secretName }}
- name: {{ printf "%sPASSWORD" $prefix }}
  valueFrom:
    secretKeyRef:
      key: password
      name: {{ $secretName }}
- name: {{ printf "%sPORT" $prefix }}
  valueFrom:
    secretKeyRef:
      key: port
      name: {{ $secretName }}
- name: {{ printf "%sUSER" $prefix }}
  valueFrom:
    secretKeyRef:
      key: user
      name: {{ $secretName }}
- name: {{ printf "%sSSLMODE" $prefix }}
  valueFrom:
    secretKeyRef:
      key: sslmode
      name: {{ $secretName }}
{{- end }}

{{- define "sourcegraph.dataSource" -}}
{{- $top := index . 0 -}}
{{- $service := index . 1 -}}
{{- $secretName := (index $top.Values $service "name") -}}
{{- $secretName := printf "%s-auth" $secretName -}}
{{- if (index $top.Values $service "auth" "existingSecret") }}{{- $secretName = (index $top.Values $service "auth" "existingSecret") }}{{- end -}}
- name: DATA_SOURCE_DB
  valueFrom:
    secretKeyRef:
      key: database
      name: {{ $secretName }}
- name: DATA_SOURCE_PASS
  valueFrom:
    secretKeyRef:
      key: password
      name: {{ $secretName }}
- name: DATA_SOURCE_PORT
  valueFrom:
    secretKeyRef:
      key: port
      name: {{ $secretName }}
- name: DATA_SOURCE_USER
  valueFrom:
    secretKeyRef:
      key: user
      name: {{ $secretName }}
- name: DATA_SOURCE_URI
  value: "localhost:$(DATA_SOURCE_PORT)/$(DATA_SOURCE_DB)?sslmode=disable"
{{- end }}

{{/*
Set redisCache and redisStore endpoints,
so that customers can configure them any of these ways:

1. Create new Kubernetes secrets, with default values (default, no override config required)

2. Use existing Kubernetes secrets, managed externally, by configuring:
.Values.redisCache.connection.existingSecret: <secret name>
.Values.redisStore.connection.existingSecret: <secret name>

3. Do not create or use Kubernetes secrets, just pass the default values directly as environment variables into the needed pods, by configuring:
.Values.sourcegraph.disableKubernetesSecrets: true

4. Do not create or use Kubernetes secrets, but provide custom values (ex. external Redis) to have this function pass them into the REDIS_CACHE_ENDPOINT and REDIS_STORE_ENDPOINT env vars on frontend, gitserver, searcher, worker, precise-code-intel-worker, and syntactic-code-intel-worker pods, by configuring:
.Values.sourcegraph.disableKubernetesSecrets: true
.Values.redisCache.connection.endpoint: <custom value for REDIS_CACHE_ENDPOINT>
.Values.redisStore.connection.endpoint: <custom value for REDIS_STORE_ENDPOINT>

*/}}
{{- define "sourcegraph.redisConnection" -}}
{{- if .Values.sourcegraph.disableKubernetesSecrets -}}
{{- $cacheEndpoint := dig "connection" "endpoint" "" .Values.redisCache -}}
{{- $storeEndpoint := dig "connection" "endpoint" "" .Values.redisStore -}}
{{- if not (and $cacheEndpoint $storeEndpoint) -}}
{{- fail ".Values.redisCache.connection.endpoint and .Values.redisStore.connection.endpoint must be set when disableKubernetesSecrets is true!" -}}
{{- end -}}
- name: REDIS_CACHE_ENDPOINT
  value: {{ $cacheEndpoint }}
- name: REDIS_STORE_ENDPOINT
  value: {{ $storeEndpoint }}
{{- else -}}
- name: REDIS_CACHE_ENDPOINT
  valueFrom:
    secretKeyRef:
      key: endpoint
      name: {{ default .Values.redisCache.name .Values.redisCache.connection.existingSecret }}
- name: REDIS_STORE_ENDPOINT
  valueFrom:
    secretKeyRef:
      key: endpoint
      name: {{ default .Values.redisStore.name .Values.redisStore.connection.existingSecret }}
{{- end -}}
{{- end -}}

{{- define "sourcegraph.authChecksum" -}}
{{- $checksum := list .Values.codeInsightsDB.auth -}}
{{- $checksum = append $checksum .Values.codeIntelDB.auth -}}
{{- $checksum = append $checksum .Values.pgsql.auth -}}
checksum/auth: {{ toJson $checksum | sha256sum }}
{{- end -}}

{{- define "sourcegraph.redisChecksum" -}}
{{- $checksum := list .Values.redisStore.connection -}}
{{- $checksum := append $checksum .Values.redisCache.connection -}}
checksum/redis: {{ toJson $checksum | sha256sum }}
{{- end -}}

{{/*
Convert a Kubernetes resource quantity (e.g. 7Gi, 1.5G, 500M, 1Ti, 6442450944)
to a whole number of bytes, rounded down. Renders an empty string when the
value is not a recognised quantity, so callers can decide whether to fall back
or fail.
Usage: include "sourcegraph.quantityBytes" .Values.searcher.storageSize
*/}}
{{- define "sourcegraph.quantityBytes" -}}
{{- $quantity := . | toString -}}
{{- $number := regexReplaceAll "^([0-9]+(\\.[0-9]+)?).*$" $quantity "${1}" -}}
{{- $suffix := regexReplaceAll "^[0-9]+(\\.[0-9]+)?" $quantity "" -}}
{{- /* Kubernetes quantity suffixes: binary (1024^n) and decimal (1000^n). */ -}}
{{- $units := dict "" 1.0 "k" 1e3 "M" 1e6 "G" 1e9 "T" 1e12 "P" 1e15 "E" 1e18 "Ki" 1024.0 "Mi" 1048576.0 "Gi" 1073741824.0 "Ti" 1099511627776.0 "Pi" 1125899906842624.0 "Ei" 1152921504606846976.0 -}}
{{- if and (regexMatch "^[0-9]+(\\.[0-9]+)?$" $number) (hasKey $units $suffix) -}}
{{- printf "%d" (int64 (floor (mulf (float64 $number) (index $units $suffix)))) -}}
{{- end -}}
{{- end -}}

{{/*
Resolve the redis `maxmemory` directive for a service.
Usage: include "sourcegraph.redis.maxmemory" (list . "redisCache")

Resolution order:
  1. <service>.config.maxmemory, used verbatim.
  2. floor(<service>.config.maxmemoryRatio * <service>.resources.limits.memory),
     rendered as a plain byte count, unless localDevMode removes the limit.
  3. Empty string, when there is no memory limit or the quantity is not
     recognised. The caller then emits no `maxmemory` and the vendored default
     stands.
*/}}
{{- define "sourcegraph.redis.maxmemory" -}}
{{- $top := index . 0 -}}
{{- $service := index . 1 -}}
{{- $values := index $top.Values $service -}}
{{- $config := $values.config | default dict -}}
{{- if $config.maxmemory -}}
{{- $config.maxmemory -}}
{{- else if not $top.Values.sourcegraph.localDevMode -}}
{{- $limit := include "sourcegraph.quantityBytes" (dig "resources" "limits" "memory" "" $values) -}}
{{- if $limit -}}
{{- $ratio := 0.75 -}}
{{- if hasKey $config "maxmemoryRatio" -}}
{{- $ratio = float64 $config.maxmemoryRatio -}}
{{- end -}}
{{- if not (and (gt $ratio 0.0) (lt $ratio 1.0)) -}}
{{- fail (printf "%s.config.maxmemoryRatio must be greater than 0 and less than 1" $service) -}}
{{- end -}}
{{- $bytes := floor (mulf (float64 $limit) $ratio) -}}
{{- if gt $bytes 0.0 -}}
{{- printf "%d" (int64 $bytes) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Render the effective redis.conf for a service: the vendored file plus the
chart-managed directives.
Usage: include "sourcegraph.redis.conf" (list . "redisCache")

The redis Deployments hash this output for their checksum/redis-config
annotation, so it must depend only on the config, never on release metadata
such as the chart version; otherwise every upgrade restarts redis.
*/}}
{{- define "sourcegraph.redis.conf" -}}
{{- $top := index . 0 -}}
{{- $service := index . 1 -}}
{{- $config := (index $top.Values $service).config -}}
{{- $dir := kebabcase $service -}}
{{- $body := $top.Files.Get (printf "files/%s/redis.conf" $dir) | trimSuffix "\n" -}}
{{- if not $body -}}
{{- fail (printf "no vendored redis.conf found at files/%s/redis.conf for service %s" $dir $service) -}}
{{- end -}}
{{- $overrides := list -}}
{{- with include "sourcegraph.redis.maxmemory" (list $top $service) -}}
{{- $overrides = append $overrides (printf "maxmemory %s" .) -}}
{{- end -}}
{{- with $config.maxmemoryPolicy -}}
{{- $overrides = append $overrides (printf "maxmemory-policy %s" .) -}}
{{- end -}}
{{- with $config.additionalConfig -}}
{{- $overrides = append $overrides (tpl . $top | trim) -}}
{{- end -}}
{{- if $overrides -}}
{{- $body = printf "%s\n\n# Chart-managed directives. Redis applies the last occurrence of a directive.\n%s" $body (join "\n" $overrides) -}}
{{- end -}}
{{- $body -}}
{{- end -}}

{{/*
Fail the render when a service's extra volumes or volume mounts collide with the
chart-managed redis config mount. Without this the collision only surfaces as an
opaque "must be unique" rejection from the API server.
Usage: include "sourcegraph.redis.assertNoConfClash" (list . "redisCache")
*/}}
{{- define "sourcegraph.redis.assertNoConfClash" -}}
{{- $top := index . 0 -}}
{{- $service := index . 1 -}}
{{- $values := index $top.Values $service -}}
{{- range ($values.extraVolumeMounts | default list) -}}
{{- if has .mountPath (list "/etc/redis/redis.conf" "/etc/redis" "/etc/redis/") -}}
{{- fail (printf "%s.extraVolumeMounts must not mount over /etc/redis/redis.conf; the chart now manages that file. Move your custom redis config to %s.config.existingConfig or %s.config.additionalConfig, or set %s.config.enabled=false to preserve your existing mount." $service $service $service $service) -}}
{{- end -}}
{{- end -}}
{{- range (concat ($values.extraVolumes | default list) ($values.extraVolumeMounts | default list)) -}}
{{- if eq (.name | toString) "redis-conf" -}}
{{- fail (printf "%s must not define a volume named 'redis-conf'; the chart reserves that name for the redis config mount." $service) -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Render the chart-managed postgresql.conf for a database service: the vendored
file plus <service>.additionalConfig, rendered through tpl like the ConfigMap.
Empty when <service>.existingConfig is set, because the chart does not manage
that ConfigMap.
Usage: include "sourcegraph.postgres.conf" (list . "pgsql")

The database StatefulSets hash this output for their checksum/<db>-config
annotation, so it must depend only on the config, never on release metadata
such as the chart version; otherwise every upgrade restarts the databases.
*/}}
{{- define "sourcegraph.postgres.conf" -}}
{{- $top := index . 0 -}}
{{- $service := index . 1 -}}
{{- $values := index $top.Values $service -}}
{{- if not $values.existingConfig -}}
{{- $top.Files.Get (printf "files/%s/conf/postgresql.conf" (index (dict "pgsql" "pgsql" "codeIntelDB" "codeintel-db" "codeInsightsDB" "codeinsights-db") $service)) -}}
{{- tpl ($values.additionalConfig | default "") $top }}
{{- end -}}
{{- end -}}
