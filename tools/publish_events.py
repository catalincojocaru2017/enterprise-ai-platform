#!/usr/bin/env python3
"""Make ticket events for the streaming labs, some of them broken on purpose.

  python3 tools/publish_events.py --count 20                                   # print only
  python3 tools/publish_events.py --count 500 --bad 0.05 --topic projects/P/topics/ticket-events
"""
import argparse
import base64
import json
import random
import subprocess
import sys
import urllib.request
from datetime import datetime, timedelta, timezone


def events(count, bad=0.0, duplicate=0.02, seed=None):
    rnd = random.Random(seed)
    now = datetime.now(timezone.utc)
    out = []
    for _ in range(count):
        e = {
            "event_id": f"{rnd.getrandbits(64):016x}",
            "event_type": rnd.choice(["replied", "replied", "solved", "reopened"]),
            "ticket_id": rnd.randint(1, 2000),
            "event_time": (now - timedelta(minutes=rnd.randint(0, 600))).isoformat(),
            "channel": rnd.choice(["email", "chat", "phone"]),
        }
        if rnd.random() < bad:
            key, value = rnd.choice([("event_type", "exploded"), ("ticket_id", "unknown"), ("event_time", "yesterday")])
            e[key] = value
        out.append(e)
        if rnd.random() < duplicate:
            out.append(dict(e))
    return out


def publish(topic, batch, token):
    body = {"messages": [{"data": base64.b64encode(json.dumps(e).encode()).decode()} for e in batch]}
    req = urllib.request.Request(f"https://pubsub.googleapis.com/v1/{topic}:publish", json.dumps(body).encode(),
                                 {"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return len(json.load(r)["messageIds"])


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--count", type=int, default=20)
    p.add_argument("--bad", type=float, default=0.05, help="share of broken events")
    p.add_argument("--seed", type=int)
    p.add_argument("--topic", help="projects/P/topics/T; without it, events are printed")
    a = p.parse_args()
    made = events(a.count, a.bad, seed=a.seed)
    if not a.topic:
        print("\n".join(json.dumps(e) for e in made))
        return
    token = subprocess.run(["gcloud", "auth", "print-access-token"], capture_output=True, text=True, check=True).stdout.strip()
    sent = sum(publish(a.topic, made[i:i + 500], token) for i in range(0, len(made), 500))
    print(f"published {sent} events", file=sys.stderr)


if __name__ == "__main__":
    main()
