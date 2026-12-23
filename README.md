# sample-greennode-agent-never-sees-key

Let an AI agent **use** a Model-as-a-Service API key without ever **seeing** it, using only community tools:

- **Agent Router** (formerly Envoy AI Gateway) injects the key from a Kubernetes Secret (`BackendSecurityPolicy`).
- **Envoy Gateway** `SecurityPolicy` checks the agent's short-lived Kubernetes ServiceAccount token (JWT) and allows only listed paths.
- **Envoy access log** records who called what (`sub` claim), never the token.

## The idea in one picture

![AI Agent: use the key, never see the key. Room card, not master key; proxy injects credentials; short-lived tokens; one identity per agent; hidden key is not safe actions](docs/idea-cheatsheet.png)

## How this lab does it

![Before and after: the agent holds a 10-minute token, the gateway holds the real key](docs/fig-a-before-after.png)

## Run

Needs Docker, kind, kubectl, helm.

```bash
bash 01-install.sh                     # kind cluster, gateways, mock MaaS
kubectl apply -f maas-key.yaml         # the key lives only here
bash 03-security-policy.sh             # JWT check + path allowlist
kubectl apply -f access-log.yaml -f agent.yaml
bash 04-test.sh                        # the checks below
```

![Request flow and the checks](docs/fig-b-request-flow.png)

| # | Check | Expected |
|---|---|---|
| 1 | Agent calls the model through the gateway | 200 |
| 2 | Agent pod has no key (env, files) | 0 matches |
| 3 | Agent token sent straight to MaaS | 401 (needs a real MaaS; the mock does not check keys) |
| 4 | Path not on the allowlist | 403 (a path with no route at all: 404) |
| 5 | Missing or expired token / token for another audience | 401 / 403 |
| 6 | Access log | shows `sub`, never the token |

Versions: Agent Router v1.3.0, Envoy Gateway v1.10.1, Kubernetes v1.35.8 (kind v0.33.0), helm v4.3.3.

On kind the Gateway stays `Programmed=False` (no LoadBalancer address). That is expected; traffic inside the cluster works.

## Status

Run end to end on 2026-12-22 (Ubuntu 24.04 VM, 4 vCPU / 8 GB, about 25 minutes including the 12-minute wait). All six checks pass, check 3 against a real MaaS. Answers to the earlier open points:

- A `x-agent-sub` header sent by the agent does not reach the log: with a valid token the log shows the real `sub`; without a token the log shows `null`.
- The access log sees the header added by the JWT filter (`"agent":"system:serviceaccount:agents:agent-1"`).
- The API server does not serve JWKS anonymously (403), so the policy loads it into a ConfigMap (`localJWKS`).

Issues and PRs welcome.

## Not running on Kubernetes?

Same idea, different room card: the real key stays in the gateway, the agent holds something short-lived, scoped or revocable.

![Where the short-lived credential comes from in each environment](docs/fig-c-not-on-k8s.png)

## Production notes

Store and rotate the key in OpenBao/Vault and sync it with External Secrets Operator. Keep the allowlist small and require human approval for write/delete actions: a hidden key does not make actions safe.

## License

MIT
