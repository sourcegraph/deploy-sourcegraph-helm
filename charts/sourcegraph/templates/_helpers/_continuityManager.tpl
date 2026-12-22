{{/*
Fails the render on continuityManager values that cannot work together.
*/}}
{{- define "sourcegraph.continuityManager.validate" -}}
{{- $cm := .Values.continuityManager -}}
{{- if and (or $cm.adopt.gitserver $cm.adopt.zoektSearcher) (not $cm.enabled) -}}
{{- fail "continuityManager.adopt requires continuityManager.enabled: without the manager, nothing would run the adopted pods" -}}
{{- end -}}
{{- if and (or $cm.adopt.gitserver $cm.adopt.zoektSearcher) (not $cm.membersDiscovery) -}}
{{- fail "continuityManager.adopt requires continuityManager.membersDiscovery: the frontend finds adopted members only through the manager's member lists" -}}
{{- end -}}
{{- end -}}

{{/*
Frontend environment that discovers gitserver and zoekt-searcher members from the
manager's <service>-members ConfigMaps. A value set in frontend.env wins.
*/}}
{{- define "sourcegraph.continuityManager.frontendEnv" -}}
{{- $cm := .Values.continuityManager -}}
{{- if and $cm.enabled $cm.membersDiscovery -}}
{{- if not (hasKey .Values.frontend.env "SRC_GIT_SERVERS") }}
- name: SRC_GIT_SERVERS
  value: k8s+rpc://gitserver:3178?kind=members
{{- end }}
{{- if and .Values.zoektSearcher.enabled (not (hasKey .Values.frontend.env "SRC_ZOEKT_SEARCHERS")) }}
- name: SRC_ZOEKT_SEARCHERS
  value: k8s+rpc://zoekt-searcher:6070?kind=members
{{- end }}
{{- end -}}
{{- end -}}
