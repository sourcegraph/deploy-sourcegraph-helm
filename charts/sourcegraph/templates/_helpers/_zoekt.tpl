{{/*
Render the image reference for a Zoekt indexer or searcher image.
Usage: include "sourcegraph.zoekt.image" (list . .Values.zoektSearcher.image)
The tag defaults to the chart appVersion when the image sets no defaultTag.
*/}}
{{- define "sourcegraph.zoekt.image" -}}
{{- $top := index . 0 -}}
{{- $image := index . 1 -}}
{{- $repository := default $top.Values.sourcegraph.image.repository $image.repository -}}
{{- $defaultTag := tpl (toString (default "{{ .Chart.AppVersion }}" $image.defaultTag)) $top -}}
{{- if $top.Values.sourcegraph.image.useGlobalTagAsDefault }}{{ $defaultTag = (tpl $top.Values.sourcegraph.image.defaultTag $top) }}{{ end -}}
{{- $repository }}/{{ $image.name }}:{{ default $defaultTag $image.tag }}
{{- end }}

{{/*
Render empty INDEXED_SEARCH_SERVERS and INDEXED_SEARCH_INDEXER for the frontend when the
indexed-search StatefulSet is not rendered. Without them the frontend falls back to discovering
the indexed-search StatefulSet, which no longer exists. Settings in frontend.env take precedence.
*/}}
{{- define "sourcegraph.indexedSearch.disabledEnv" -}}
{{- if not .Values.indexedSearch.enabled -}}
{{- range $name := list "INDEXED_SEARCH_SERVERS" "INDEXED_SEARCH_INDEXER" }}
{{- if not (hasKey $.Values.frontend.env $name) }}
- name: {{ $name }}
  value: ""
{{- end }}
{{- end }}
{{- end -}}
{{- end }}
