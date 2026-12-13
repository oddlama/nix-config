"""Opens a Realtime transcription session through nginx and the gateway, updates it, and
prints the HTTP status and the events, as JSON.

    realtime-client.py MODEL KEY
"""
import json
import sys

from websockets.exceptions import InvalidStatus
from websockets.sync.client import connect

model, key = sys.argv[1], sys.argv[2]
url = f"ws://ai.example.test/v1/realtime?model={model}"
try:
    with connect(url, additional_headers={"Authorization": f"Bearer {key}"},
                 subprotocols=["realtime"], open_timeout=20) as ws:
        created = json.loads(ws.recv(timeout=20))
        ws.send(json.dumps({"type": "session.update", "session": {
            "type": "transcription",
            "audio": {"input": {"transcription": {"model": model, "language": "de"}}},
        }}))
        updated = json.loads(ws.recv(timeout=20))
        print(json.dumps({"status": 101, "events": [created["type"], updated["type"]],
                          "session": updated["session"]}))
except InvalidStatus as e:
    print(json.dumps({"status": e.response.status_code}))
