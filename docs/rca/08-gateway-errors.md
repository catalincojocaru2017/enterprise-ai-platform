# 08 Gateway errors: 404, 503, 504 or cut answers

**What it means.** The gateway's access log has a response flag that names the reason. Read it before you look at the model.

## Collect evidence first

```bash
kubectl -n ai-gateway logs deploy/ai-gateway-istio --tail=50
kubectl -n llm get httproute -o yaml | grep -A12 "parents:"
kubectl -n llm get httproute -o jsonpath='{range .items[*].spec.rules[*]}{.timeouts}{.backendRefs}{"\n"}{end}'
kubectl -n llm get inferenceservice,endpointslices
# From the gateway namespace, because the NetworkPolicy blocks everyone else:
kubectl -n ai-gateway run probe --rm -it --restart=Never --image=docker.io/library/busybox:1.37.0 -- wget -qO- http://chat-predictor.llm/health
```

## Match the evidence

| Evidence | Cause | Fix |
|---|---|---|
| 404 with `NR` | No route for this host name | Compare the Host header with `<name>-<namespace>.<domain>`. The namespace needs the label `ai-platform/tenant=true` |
| 503 with `UH` | No ready pod | Playbook 01 or 04 |
| 503 with `UF` | The gateway cannot connect to the pod | Check the NetworkPolicy: does it allow the `ai-gateway` namespace? |
| 504 with `UT`, or a stream that stops after a round number of seconds | Route timeout. KServe's default is 60 seconds | Raise `timeoutSeconds`, and check load balancers in front |
| `DC` | The client left first | Client timeout too short, often because of a slow first token: playbook 02 |
| 401 from vLLM | Wrong or old API key | Playbook 06 |
| 400, `maximum context length` | The prompt is too long | Client limit, or `--max-model-len` |
| Certificate errors | The client does not trust the CA, or the certificate expired | `kubectl -n ai-gateway get certificate` |

**Fixed when:** the error ratio is under 0.5% for an hour, and a five-minute streamed answer finishes.

**Prevent it:** test one long streamed answer after every gateway or KServe change. Short tests never find the 60-second limit.
