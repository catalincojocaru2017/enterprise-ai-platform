#!/usr/bin/env python3
"""Load generator for OpenAI-compatible servers. Standard library only.

Streams chat completions and reports what users feel: time to first token (TTFT),
inter-token latency (ITL), end-to-end time, plus total tokens per second.

  python3 tools/loadgen.py --url http://localhost:8080 --model demo-chat -c 8 -n 64
  python3 tools/loadgen.py ... --host chat-llm.ai.lab.internal     # through the gateway

Tokens are counted as streamed content chunks unless the server sends a usage block.
"""
import argparse
import http.client
import json
import os
import ssl
import threading
import time
from urllib.parse import urlsplit


def percentile(values, q):
    """Nearest-rank percentile: always a value that really occurred."""
    if not values:
        return None
    s = sorted(values)
    return s[max(0, min(len(s) - 1, -(-len(s) * q // 100) - 1))]


def one_request(url, model, prompt, max_tokens, host=None, key=None, timeout=300, insecure=False):
    u = urlsplit(url)
    if u.scheme == "https":
        ctx = ssl._create_unverified_context() if insecure else ssl.create_default_context()
        conn = http.client.HTTPSConnection(u.hostname, u.port or 443, timeout=timeout, context=ctx)
    else:
        conn = http.client.HTTPConnection(u.hostname, u.port or 80, timeout=timeout)
    headers = {"Content-Type": "application/json", "Host": host or u.netloc}
    if key:
        headers["Authorization"] = "Bearer " + key
    body = json.dumps({"model": model, "stream": True, "max_tokens": max_tokens,
                       "stream_options": {"include_usage": True},
                       "messages": [{"role": "user", "content": prompt}]})
    r = {"ok": False, "status": None, "ttft": None, "gaps": [], "tokens": 0}
    start = last = time.perf_counter()
    done = False
    try:
        conn.request("POST", u.path.rstrip("/") + "/v1/chat/completions", body, headers)
        resp = conn.getresponse()
        r["status"] = resp.status
        if resp.status != 200:
            r["error"] = resp.read(300).decode("utf-8", "replace")
            return r
        usage = None
        for raw in resp:
            line = raw.strip()
            if not line.startswith(b"data:"):
                continue
            data = line[5:].strip()
            if data == b"[DONE]":
                done = True
                break
            event = json.loads(data)
            usage = event.get("usage") or usage
            choices = event.get("choices") or []
            if choices and (choices[0].get("delta") or {}).get("content"):
                now = time.perf_counter()
                if r["ttft"] is None:
                    r["ttft"] = now - start
                else:
                    r["gaps"].append(now - last)
                last = now
                r["tokens"] += 1
        if usage and usage.get("completion_tokens"):
            r["tokens"] = usage["completion_tokens"]
        r["ok"] = done
        if not done:
            r["error"] = "stream ended before [DONE]: look for a timeout on the way"
    except (OSError, http.client.HTTPException, ValueError) as e:
        r["error"] = f"{type(e).__name__}: {e}"
    finally:
        r["e2e"] = time.perf_counter() - start
        conn.close()
    return r


def run(url, model, concurrency, total, prompt, max_tokens, **kw):
    results, lock, counter = [], threading.Lock(), iter(range(total))

    def worker():
        while True:
            with lock:
                if next(counter, None) is None:
                    return
            r = one_request(url, model, prompt, max_tokens, **kw)
            with lock:
                results.append(r)

    start = time.perf_counter()
    threads = [threading.Thread(target=worker, daemon=True) for _ in range(min(concurrency, total))]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    wall = time.perf_counter() - start
    good = [r for r in results if r["ok"]]
    gaps = [g for r in good for g in r["gaps"]]

    def ms(values):
        return {f"p{q}": round(percentile(values, q) * 1000, 1) if values else None for q in (50, 95, 99)}

    errors = {}
    for r in results:
        if not r["ok"]:
            k = f"{r['status'] or 'no response'}: {(r.get('error') or '')[:120]}"
            errors[k] = errors.get(k, 0) + 1
    return {"concurrency": concurrency, "requests": total, "ok": len(good), "errors": errors,
            "wall_seconds": round(wall, 2), "requests_per_second": round(len(good) / wall, 2),
            "output_tokens_per_second": round(sum(r["tokens"] for r in good) / wall, 1),
            "ttft_ms": ms([r["ttft"] for r in good if r["ttft"] is not None]),
            "itl_ms": ms(gaps), "e2e_ms": ms([r["e2e"] for r in good])}


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--url", required=True)
    p.add_argument("--model", required=True)
    p.add_argument("-c", "--concurrency", default="1", help="one value, or a sweep such as 1,4,16")
    p.add_argument("-n", "--requests", type=int, default=20, help="requests per concurrency level")
    p.add_argument("--max-tokens", type=int, default=64)
    p.add_argument("--prompt", default="Explain what a Kubernetes operator does.")
    p.add_argument("--prompt-words", type=int, default=0, help="pad the prompt to about this many words")
    p.add_argument("--host", help="Host header, for testing through a port-forwarded gateway")
    p.add_argument("--timeout", type=float, default=300)
    p.add_argument("--insecure", action="store_true", help="accept a lab certificate")
    a = p.parse_args(argv)
    prompt = a.prompt + " word" * max(0, a.prompt_words - len(a.prompt.split()))
    failed = False
    for c in [int(x) for x in a.concurrency.split(",")]:
        r = run(a.url, a.model, c, a.requests, prompt, a.max_tokens, host=a.host,
                key=os.environ.get("VLLM_API_KEY"), timeout=a.timeout, insecure=a.insecure)
        print(json.dumps(r), flush=True)
        failed |= r["ok"] < r["requests"]
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
