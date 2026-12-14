{{- /*
imagePullSecret
backingservicesRegistrySecret
deploymentName
tlssecretsnippet
backingservices.gke.backendConfig
podAffinity
tolerations
are copied from backingservices/templates/_supplemental.tpl because helm lint requires
charts to render standalone. See: https://github.com/helm/helm/issues/11260 for more details.
*/}}

{{- define "imagePullSecret" }}
{{- printf "{\"auths\": {\"%s\": {\"auth\": \"%s\"}}}" .Values.docker.registry.url (printf "%s:%s" .Values.docker.registry.username .Values.docker.registry.password | b64enc) | b64enc }}
{{- end }}

{{- define "backingservicesRegistrySecret" }}
{{- $depName := printf "%s" (include "deploymentName" (dict "root" .root "defaultname" .defaultname )) -}}
{{- $depName -}}-registry-secret
{{- end }}

{{- define "deploymentName" }}{{ $deploymentNamePrefix := .defaultname }}{{ if (.root.deployment) }}{{ if (.root.deployment.name) }}{{ $deploymentNamePrefix = .root.deployment.name }}{{ end }}{{ end }}{{ if (.root.name) }}{{ $deploymentNamePrefix = .root.name }}{{ end }}{{ $deploymentNamePrefix }}{{- end }}

{{- define "tlssecretsnippet" -}}
tls:
- hosts:
  - {{ include "domainName" (dict "node" .node) }}
  secretName: {{ .node.ingress.tls.secretName }}
{{- end -}}

{{- define "domainName" }}
  {{- if .node.ingress -}}
  {{- if .node.ingress.domain -}}
    {{ .node.ingress.domain }}
  {{- end -}}
  {{- else if .node.service.domain -}}
    {{ .node.service.domain }}
  {{- end -}}
{{- end }}

{{- define "podAffinity" }}
{{- if .affinity }}
affinity:
{{- toYaml .affinity | nindent 2 }}
{{- end }}
{{ end }}

{{- define "tolerations" }}
{{- if .tolerations }}
tolerations:
{{- toYaml .tolerations | nindent 2 }}
{{- end }}
{{ end }}

{{/*
Validates and returns the OAuth public key URL when auth is enabled.
Fails render if authEnabled is true but oauthPublicKeyURL is not set.
*/}}
{{- define "autopilot.oauthPublicKeyUrl" -}}
{{- if .Values.authEnabled }}
    {{- if .Values.oauthPublicKeyURL }}
    {{- .Values.oauthPublicKeyURL | quote }}
    {{- else }}
    {{- fail "A valid entry is required for oauthPublicKeyURL when authEnabled is true. Set oauthPublicKeyURL to the IdP public key endpoint so the Autopilot service can validate incoming tokens from Pega Infinity." | quote }}
    {{- end }}
{{- end }}
{{- end }}

{{/*
Autopilot secret name - uses pre-existing secret or auto-generated one
*/}}
{{- define "autopilot.credentialsSecretName" -}}
{{- if .Values.providerCredentialsSecret -}}
{{- .Values.providerCredentialsSecret -}}
{{- else -}}
{{- $depName := include "deploymentName" (dict "root" .Values "defaultname" "autopilot") -}}
{{- printf "%s-provider-credentials" $depName -}}
{{- end -}}
{{- end -}}

{{/*
Check if any inline credentials are provided
*/}}
{{- define "autopilot.hasInlineCredentials" -}}
{{- if or .Values.azure.endpoint .Values.azure.apiKey .Values.aws.accessKeyId .Values.vertex.credentials -}}
true
{{- else if .Values.customOpenAI.providers -}}
{{- range .Values.customOpenAI.providers -}}
{{- if .apiKey -}}
true
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Check if any models config is provided (inline, existing configmap, or use default bundled file)
*/}}
{{- define "autopilot.hasCustomModels" -}}
{{- if and .Values.customModels (or .Values.customModels.existingConfigMap .Values.customModels.inline) -}}
true
{{- else if .Values.deployModelsConfigMap -}}
true
{{- end -}}
{{- end -}}

{{/*
Check if we need to create a ConfigMap (inline or default file, but NOT existing configmap)
*/}}
{{- define "autopilot.hasModelsConfig" -}}
{{- if and .Values.customModels .Values.customModels.inline -}}
true
{{- else if .Values.deployModelsConfigMap -}}
true
{{- end -}}
{{- end -}}

{{/*
Resolve the models ConfigMap name
*/}}
{{- define "autopilot.modelsConfigMapName" -}}
{{- if and .Values.customModels .Values.customModels.existingConfigMap -}}
{{- .Values.customModels.existingConfigMap -}}
{{- else -}}
{{- $depName := include "deploymentName" (dict "root" .Values "defaultname" "autopilot") -}}
{{- printf "%s-models" $depName -}}
{{- end -}}
{{- end -}}

{{/*
Check if any custom OpenAI providers are configured.
Returns "true" when the providers list is non-empty.
*/}}
{{- define "autopilot.hasCustomOpenAI" -}}
{{- if .Values.customOpenAI.providers -}}
true
{{- end -}}
{{- end -}}

{{/*
Resolve the Secret name that holds custom OpenAI API keys.
Uses customOpenAI.existingSecret when set; otherwise falls back to the
shared provider-credentials Secret (same Secret as Azure/AWS/Vertex keys).
*/}}
{{- define "autopilot.customOpenAISecretName" -}}
{{- if .Values.customOpenAI.existingSecret -}}
{{- .Values.customOpenAI.existingSecret -}}
{{- else -}}
{{- include "autopilot.credentialsSecretName" . -}}
{{- end -}}
{{- end -}}

{{/*
Convert a custom OpenAI creator alias to the upper-snake-case env var suffix.
e.g.  "openrouter"    → "OPENROUTER"
      "my-llm-server" → "MY_LLM_SERVER"
      "together.ai"   → "TOGETHER_AI"
Usage: {{ include "autopilot.creatorEnvSuffix" "openrouter" }}
*/}}
{{- define "autopilot.creatorEnvSuffix" -}}
{{- . | upper | replace "-" "_" | replace "." "_" -}}
{{- end -}}

{{/*
Infinity Rules MCP: host name of infinityRulesMcp.auth.mcpBaseUrl, used for the Ingress rule and TLS host.
*/}}
{{- define "infinityRulesMcp.publicHost" -}}
{{- (urlParse (toString .Values.infinityRulesMcp.auth.mcpBaseUrl)).hostname | lower -}}
{{- end -}}

{{/*
Infinity Rules MCP: environment variables added in bearer mode (infinityRulesMcp.auth.enabled), after the
variables shared with trusted-header mode. Callers present Pega access tokens, which MCP passes to Pega.
*/}}
{{- define "infinityRulesMcp.bearerEnv" -}}
{{- $mcp := .Values.infinityRulesMcp -}}
{{- $auth := $mcp.auth -}}
{{- /* Autopilot calls MCP with Pega tokens issued to this client, so they are always accepted. */ -}}
{{- $autopilotClientId := "26383066777993846573" -}}
- name: PEGA_INBOUND_AUTH
  value: "bearer"
- name: PEGA_TOKEN_MODE
  value: "passthrough"
- name: MCP_PUBLIC_URL
  value: {{ trimSuffix "/" (toString $auth.mcpBaseUrl) | quote }}
- name: PEGA_ALLOWED_HOSTS
  value: {{ join "," $mcp.allowedHosts | quote }}
- name: SERVER_MAX_HTTP_REQUEST_HEADER_SIZE
  value: "16KB"
- name: PEGA_TOKEN_AUDIENCES
  value: {{ prepend (default (list) $auth.audiences) $autopilotClientId | uniq | join "," | quote }}
{{- with $mcp.trustStore }}
{{- if .secretName }}
{{- $options := printf "-Djavax.net.ssl.trustStore=/opt/mcp/truststore/%s" .key }}
{{- if .passwordKey }}
{{- /* Kubernetes expands $(MCP_TRUSTSTORE_PASSWORD) because the variable is declared before JDK_JAVA_OPTIONS. */}}
{{- $options = print $options " -Djavax.net.ssl.trustStorePassword=$(MCP_TRUSTSTORE_PASSWORD)" }}
- name: MCP_TRUSTSTORE_PASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ .secretName | quote }}
      key: {{ .passwordKey | quote }}
{{- end }}
- name: JDK_JAVA_OPTIONS
  value: {{ $options | quote }}
{{- end }}
{{- end }}
{{- range $mcp.extraEnv }}
- name: {{ .name | quote }}
  {{- if not (kindIs "invalid" .value) }}
  value: {{ toString .value | quote }}
  {{- end }}
{{- end }}
{{- end -}}

{{/*
Infinity Rules MCP: fails rendering on unsafe or inconsistent values.
Called from the MCP Deployment, which renders only when enabled and infinityRulesMcp.enabled are true.
*/}}
{{- define "infinityRulesMcp.validate" -}}
{{- $mcp := .Values.infinityRulesMcp -}}
{{- $auth := $mcp.auth -}}
{{- $prefix := "infinity-rules-mcp: " -}}
{{- $hostPattern := `^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*$` -}}

{{- if and $mcp.ingress.enabled (not $auth.enabled) -}}
{{- fail (print $prefix "infinityRulesMcp.ingress requires infinityRulesMcp.auth.enabled; trusted-header mode must not be exposed") -}}
{{- end -}}

{{- if $auth.enabled -}}

{{- $image := toString .Values.docker.infinityRulesMcp.image -}}
{{- if or (not (trim $image)) (hasPrefix "YOUR_" $image) -}}
{{- fail (print $prefix "docker.infinityRulesMcp.image is required") -}}
{{- end -}}

{{- if or (not $mcp.allowedHosts) (not (kindIs "slice" $mcp.allowedHosts)) -}}
{{- fail (print $prefix "infinityRulesMcp.allowedHosts must list bare host names") -}}
{{- end -}}
{{- range $mcp.allowedHosts -}}
{{- if not (regexMatch $hostPattern (trimPrefix "*." (toString .))) -}}
{{- fail (print $prefix "infinityRulesMcp.allowedHosts must list bare host names") -}}
{{- end -}}
{{- end -}}

{{- if not (regexMatch `^https://(\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?)(:[0-9]{1,5})?/?$` (toString $auth.mcpBaseUrl)) -}}
{{- fail (print $prefix "infinityRulesMcp.auth.mcpBaseUrl must be an https URL without a path") -}}
{{- end -}}

{{- if $mcp.ingress.enabled -}}
{{- $publicHost := include "infinityRulesMcp.publicHost" . -}}
{{- if or (not (regexMatch $hostPattern $publicHost)) (regexMatch `^[0-9.]+$` $publicHost) -}}
{{- fail (print $prefix "infinityRulesMcp.auth.mcpBaseUrl must use a DNS name when ingress is enabled") -}}
{{- end -}}
{{- end -}}

{{- /* Also rejects unquoted numeric IDs, which YAML turns into imprecise floating-point numbers. */ -}}
{{- $audiences := $auth.audiences -}}
{{- if and $audiences (not (kindIs "slice" $audiences)) -}}
{{- fail (print $prefix "infinityRulesMcp.auth.audiences must be a list") -}}
{{- end -}}
{{- range $audiences -}}
{{- if kindIs "float64" . -}}
{{- fail (print $prefix "infinityRulesMcp.auth.audiences must be quoted strings, for example \"26383066777993846573\"") -}}
{{- end -}}
{{- if or (kindIs "invalid" .) (not (regexMatch `^[^,\s]+$` (toString .))) -}}
{{- fail (print $prefix "infinityRulesMcp.auth.audiences must not contain commas or whitespace") -}}
{{- end -}}
{{- end -}}

{{- $trustStore := $mcp.trustStore -}}
{{- if or (and $trustStore.passwordKey (not $trustStore.secretName)) (and $trustStore.secretName (not $trustStore.key)) -}}
{{- fail (print $prefix "infinityRulesMcp.trustStore is invalid") -}}
{{- end -}}

{{- /* Names are compared as Spring maps them to properties, so pega.inbound-auth matches PEGA_INBOUND_AUTH. */ -}}
{{- $managed := list "SERVER_PORT" "PEGA_SKILLS_PATH" "HTTP_PROXY_HOST" "HTTP_PROXY_PORT" "HTTP_PROXY_USERNAME" "HTTP_PROXY_PASSWORD" "NO_PROXY" "POD_NAMESPACE" "POD_NAME" "PEGA_INBOUND_AUTH" "PEGA_TOKEN_MODE" "MCP_PUBLIC_URL" "PEGA_ALLOWED_HOSTS" "SERVER_MAX_HTTP_REQUEST_HEADER_SIZE" "MCP_TRUSTSTORE_PASSWORD" "JDK_JAVA_OPTIONS" "PEGA_TOKEN_AUDIENCES" "PEGA_BASE_URL" "PEGA_ALLOW_INSECURE_HTTP" "PEGA_HTTP_TRUST_ALL_TLS" "SPRING_PROFILES_ACTIVE" "JAVA_TOOL_OPTIONS" "SPRING_APPLICATION_JSON" -}}
{{- if and $mcp.extraEnv (not (kindIs "slice" $mcp.extraEnv)) -}}
{{- fail (print $prefix "infinityRulesMcp.extraEnv must be a list of name and value entries") -}}
{{- end -}}
{{- range $mcp.extraEnv -}}
{{- if not (and (kindIs "map" .) .name) -}}
{{- fail (print $prefix "infinityRulesMcp.extraEnv must be a list of name and value entries") -}}
{{- end -}}
{{- if has (toString .name | upper | replace "." "_" | replace "-" "_") $managed -}}
{{- fail (printf "%sinfinityRulesMcp.extraEnv %s is managed by the chart" $prefix .name) -}}
{{- end -}}
{{- end -}}

{{- end -}}
{{- end -}}
