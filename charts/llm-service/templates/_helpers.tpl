{{/* Pod settings and model container shared by stable and canary.
     Call with a dict: root, storageUri, args, image */}}
{{- define "llm.predictor" -}}
{{- $v := .root.Values -}}
timeout: {{ $v.timeoutSeconds }}
{{- with $v.priorityClassName }}
priorityClassName: {{ . }}
{{- end }}
{{- with $v.nodeSelector }}
nodeSelector: {{ toYaml . | nindent 2 }}
{{- end }}
{{- if gt (int $v.gpu.count) 0 }}
tolerations:
  - {key: nvidia.com/gpu, operator: Exists, effect: NoSchedule}
  - {key: kubernetes.azure.com/scalesetpriority, value: spot, effect: NoSchedule}   # AKS spot nodes
{{- end }}
model:
  name: kserve-container
  modelFormat: {name: vLLM}
  runtime: {{ $v.runtime }}
  {{- with .storageUri }}
  storageUri: {{ . }}
  {{- end }}
  {{- with .image }}
  image: {{ . }}
  {{- end }}
  args:
    {{- if eq $v.runtime "vllm-sim" }}
    - --model={{ $v.servedModelName }}
    {{- else }}
    - --served-model-name={{ $v.servedModelName }}
    {{- if $v.tracing }}
    - --otlp-traces-endpoint=grpc://otel-collector.observability.svc.cluster.local:4317
    {{- end }}
    {{- end }}
    {{- range .args }}
    - {{ . | quote }}
    {{- end }}
  {{- if or $v.apiKeySecret $v.env }}
  env:
    {{- with $v.apiKeySecret }}
    - name: VLLM_API_KEY
      valueFrom: {secretKeyRef: {name: {{ . }}, key: VLLM_API_KEY}}
    {{- end }}
    {{- with $v.env }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
  {{- end }}
  resources:
    requests:
      {{- toYaml $v.resources.requests | nindent 6 }}
      {{- if gt (int $v.gpu.count) 0 }}
      {{ $v.gpu.resource }}: {{ $v.gpu.count | quote }}
      {{- end }}
    limits:
      {{- toYaml $v.resources.limits | nindent 6 }}
      {{- if gt (int $v.gpu.count) 0 }}
      {{ $v.gpu.resource }}: {{ $v.gpu.count | quote }}
      {{- end }}
{{- end }}
