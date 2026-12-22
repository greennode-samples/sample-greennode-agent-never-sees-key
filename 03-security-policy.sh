#!/usr/bin/env bash
# Step 3: JWT check (Kubernetes ServiceAccount tokens) + path allowlist
set -euo pipefail
ISSUER=$(kubectl get --raw /.well-known/openid-configuration | sed -E 's/.*"issuer":"([^"]+)".*/\1/')
kubectl get --raw /openid/v1/jwks > jwks.json
kubectl create configmap k8s-jwks -n default --from-file=jwks=jwks.json

cat <<EOF | kubectl apply -f -
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: SecurityPolicy
metadata: {name: agent-auth, namespace: default}
spec:
  targetRefs:
    - {group: gateway.networking.k8s.io, kind: Gateway, name: envoy-ai-gateway-basic}
  jwt:
    providers:
      - name: k8s
        issuer: "$ISSUER"
        audiences: ["maas-gateway"]
        localJWKS:
          type: ValueRef
          valueRef: {group: "", kind: ConfigMap, name: k8s-jwks}
        claimToHeaders:
          - {header: x-agent-sub, claim: sub}
  authorization:
    defaultAction: Deny
    rules:
      - name: agent-1-chat
        action: Allow
        principal:
          jwt: {provider: k8s, claims: [{name: sub, values: ["system:serviceaccount:agents:agent-1"]}]}
        operation:
          methods: ["POST"]
          path: {type: Exact, value: /v1/chat/completions}
      - name: agent-1-models
        action: Allow
        principal:
          jwt: {provider: k8s, claims: [{name: sub, values: ["system:serviceaccount:agents:agent-1"]}]}
        operation:
          methods: ["GET"]
          path: {type: Exact, value: /v1/models}
EOF
