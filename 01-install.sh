#!/usr/bin/env bash
# Step 1: kind cluster, Envoy Gateway, Agent Router (ex Envoy AI Gateway), mock MaaS
set -euo pipefail
kind create cluster --name agent-keys --image kindest/node:v1.35.8

helm upgrade -i eg oci://docker.io/envoyproxy/gateway-helm --version v1.10.1 \
  -n envoy-gateway-system --create-namespace \
  -f https://raw.githubusercontent.com/theagentrouter/agent-router/v1.3.0/manifests/envoy-gateway-values.yaml
kubectl wait --timeout=2m -n envoy-gateway-system deployment/envoy-gateway --for=condition=Available

helm upgrade -i aieg-crd oci://docker.io/envoyproxy/ai-gateway-crds-helm --version v1.3.0 \
  -n envoy-ai-gateway-system --create-namespace
helm upgrade -i aieg oci://docker.io/envoyproxy/ai-gateway-helm --version v1.3.0 \
  -n envoy-ai-gateway-system --create-namespace
kubectl wait --timeout=2m -n envoy-ai-gateway-system deployment/ai-gateway-controller --for=condition=Available

# Gateway + mock MaaS (testupstream) from the project's own example
kubectl apply -f https://raw.githubusercontent.com/theagentrouter/agent-router/v1.3.0/examples/basic/basic.yaml
