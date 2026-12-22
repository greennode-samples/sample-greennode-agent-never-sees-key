#!/usr/bin/env bash
# Step 6: the five checks. Run after: kubectl apply -f maas-key.yaml -f access-log.yaml -f agent.yaml

# --- helpers
GW=http://$(kubectl get svc -n envoy-gateway-system \
  -l gateway.envoyproxy.io/owning-gateway-namespace=default,gateway.envoyproxy.io/owning-gateway-name=envoy-ai-gateway-basic \
  -o jsonpath='{.items[0].metadata.name}').envoy-gateway-system.svc.cluster.local
agent() { kubectl -n agents exec agent-1 -- env GW="$GW" X="${X:-}" sh -c "$1"; }

# --- 1. allowed call -> 200
agent 'curl -s -w " %{http_code}\n" $GW/v1/chat/completions \
  -H "Authorization: Bearer $(cat /var/run/secrets/maas/token)" -H "Content-Type: application/json" \
  -d "{\"model\":\"some-cool-self-hosted-model\",\"messages\":[{\"role\":\"user\",\"content\":\"Hi\"}]}"'

# --- 2. no key inside the agent
agent 'env | grep -ci key; ls /var/run/secrets/maas'      # 0, then only "token"
kubectl logs deploy/envoy-ai-gateway-basic-testupstream | grep -i '"authorization"'

# --- 3. agent token straight to MaaS -> 401 (needs a real MaaS)
# GET /v1/models: a chat call with body "{}" gets 400 (body is validated before the key)
agent 'curl -s -o /dev/null -w "%{http_code}\n" https://<MAAS_HOST>/v1/models \
  -H "Authorization: Bearer $(cat /var/run/secrets/maas/token)"'

# --- 4. path not on the allowlist -> 403
# (a path with no gateway route at all, e.g. DELETE /v1/files/x, gets 404: it never reaches the model either)
agent 'curl -s -o /dev/null -w "%{http_code}\n" $GW/v1/embeddings \
  -H "Authorization: Bearer $(cat /var/run/secrets/maas/token)" -H "Content-Type: application/json" -d "{}"'

# --- 5. missing / expired token -> 401, token for another audience -> 403
agent 'curl -s -o /dev/null -w "%{http_code}\n" $GW/v1/models'                                   # no token: 401
X=$(kubectl create token agent-1 -n agents) \
  agent 'curl -s -o /dev/null -w "%{http_code}\n" $GW/v1/models -H "Authorization: Bearer $X"'   # API-server audience: 403
OLD=$(kubectl create token agent-1 -n agents --audience maas-gateway --duration 10m)
# ...wait 12 minutes (10 min lifetime + Envoy's 60 s clock skew; at 11 min it still gets 200)...
X=$OLD agent 'curl -s -o /dev/null -w "%{http_code}\n" $GW/v1/models -H "Authorization: Bearer $X"'   # expired: 401

# --- 6. access log shows sub, never the token
kubectl logs -n envoy-gateway-system -c envoy \
  -l gateway.envoyproxy.io/owning-gateway-name=envoy-ai-gateway-basic --tail=10
kubectl logs -n envoy-gateway-system -c envoy \
  -l gateway.envoyproxy.io/owning-gateway-name=envoy-ai-gateway-basic | grep -c 'eyJ'   # 0
