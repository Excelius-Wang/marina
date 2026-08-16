#!/usr/bin/python3
import json
import os
import sys

START_MARKER = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".started")
if os.path.exists(START_MARKER):
    sys.exit(2)
with open(START_MARKER, "w", encoding="utf-8") as marker:
    marker.write("started")

ACCOUNT = {
    "account": {
        "type": "chatgpt",
        "email": "member@example.invalid",
        "planType": "plus",
    },
    "requiresOpenaiAuth": True,
}

RATE_LIMITS = {
    "rateLimits": {"limitId": "legacy"},
    "rateLimitsByLimitId": {
        "codex": {
            "limitId": "codex",
            "primary": {
                "usedPercent": 41,
                "windowDurationMins": 10080,
                "resetsAt": 1787673600,
            },
            "secondary": {
                "usedPercent": 27,
                "windowDurationMins": 300,
                "resetsAt": 1787160600,
            },
            "planType": "plus",
        }
    },
}

for line in sys.stdin:
    if not line.strip():
        continue
    message = json.loads(line)
    method = message.get("method")
    if method == "initialized":
        continue
    if method == "initialize":
        result = {}
    elif method == "account/read":
        result = ACCOUNT
    elif method == "account/rateLimits/read":
        result = RATE_LIMITS
    else:
        print(json.dumps({"id": message.get("id"), "error": {"code": -32601}}), flush=True)
        continue
    print(json.dumps({"id": message.get("id"), "result": result}), flush=True)
