"""Loopback-only protocol fixtures, deliberately not inference backends."""
import base64
import hashlib
import io
import json
import struct
import threading
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

lock = threading.Lock()


class Backend(BaseHTTPRequestHandler):
    def reply(self, body, content_type="application/json", status=200):
        if not isinstance(body, bytes):
            body = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def record(self, body=b""):
        with lock, open("/run/mock-ai/requests.jsonl", "a") as output:
            output.write(json.dumps({
                "port": self.server.server_port,
                "path": self.path,
                "authorization": self.headers.get("Authorization"),
                "body": body.decode(),
            }) + "\n")
        assert not self.headers.get("Authorization"), "gateway leaked a client/upstream token"

    def do_GET(self):
        self.record()
        if self.server.server_port == 11439:
            self.realtime()
            return
        assert self.server.server_port == 11438
        assert self.path.startswith("/v1/artifacts/")
        self.reply(b"test-image", "image/png")

    def frame(self, message):
        """Sends a text frame (unmasked, as a server does)."""
        payload = json.dumps(message).encode()
        header = bytes([0x81, len(payload)]) if len(payload) < 126 else (
            bytes([0x81, 126]) + struct.pack("!H", len(payload)))
        self.wfile.write(header + payload)
        self.wfile.flush()

    def receive(self):
        """Reads a client frame (masked); its opcode and payload."""
        first, second = self.rfile.read(2)
        length = second & 0x7F
        if length == 126:
            length = struct.unpack("!H", self.rfile.read(2))[0]
        elif length == 127:
            length = struct.unpack("!Q", self.rfile.read(8))[0]
        mask = self.rfile.read(4)
        payload = bytes(b ^ mask[i % 4] for i, b in enumerate(self.rfile.read(length)))
        return first & 0x0F, payload

    def realtime(self):
        """A Realtime transcription session: session.created, then session.updated echoing
        the client's session, until the client closes."""
        assert self.path == "/v1/realtime?model=nemotron-labs-unified-asr-0.6b", self.path
        assert self.headers["Upgrade"].lower() == "websocket"
        accept = base64.b64encode(hashlib.sha1(
            (self.headers["Sec-WebSocket-Key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()
        ).digest()).decode()
        self.send_response(101)
        self.send_header("Upgrade", "websocket")
        self.send_header("Connection", "Upgrade")
        self.send_header("Sec-WebSocket-Accept", accept)
        if "realtime" in (self.headers.get("Sec-WebSocket-Protocol") or ""):
            self.send_header("Sec-WebSocket-Protocol", "realtime")
        self.end_headers()
        self.frame({"type": "session.created", "session": {"type": "transcription"}})
        while True:
            opcode, payload = self.receive()
            if opcode == 0x8:
                self.wfile.write(bytes([0x88, 0]))
                self.wfile.flush()
                break
            if opcode == 0x1:
                event = json.loads(payload)
                assert event["type"] == "session.update", event
                self.frame({"type": "session.updated", "session": event["session"]})
        self.close_connection = True

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", "0")))
        self.record(body)
        port = self.server.server_port
        if port == 11434:
            assert self.path == "/v1/chat/completions", self.path
            request = json.loads(body)
            assert request["model"] == "orcarouter-qwen38-27b"
            base = {"id": "chatcmpl-test", "created": 1, "model": request["model"]}
            usage = {"prompt_tokens": 7, "completion_tokens": 5, "total_tokens": 12}
            if request.get("stream"):
                self.send_response(200)
                self.send_header("Content-Type", "text/event-stream")
                self.end_headers()
                for choices, extra in [
                    ([{"index": 0, "delta": {"role": "assistant", "content": "Hello"},
                       "finish_reason": None}], {}),
                    ([{"index": 0, "delta": {}, "finish_reason": "stop"}], {}),
                    ([], {"usage": usage}),
                ]:
                    chunk = {**base, "object": "chat.completion.chunk", "choices": choices, **extra}
                    self.wfile.write(("data: " + json.dumps(chunk) + "\n\n").encode())
                    self.wfile.flush()
                self.wfile.write(b"data: [DONE]\n\n")
            else:
                self.reply({**base, "object": "chat.completion", "usage": usage, "choices": [
                    {"index": 0, "message": {"role": "assistant", "content": "Hello"},
                     "finish_reason": "stop"}
                ]})
        elif port == 11435:
            assert self.path == "/v1/audio/speech", self.path
            request = json.loads(body)
            assert request["model"] == "omnivoice-tts"
            assert request["input"] == "Hello"
            assert request["voice"] == "alloy"
            assert request["language"] == "en"  # Preserve OmniVoice's extensions.
            audio = io.BytesIO()
            with wave.open(audio, "wb") as output:
                output.setnchannels(1)
                output.setsampwidth(2)
                output.setframerate(24000)
                output.writeframes(b"\x00\x00" * 240)
            self.reply(audio.getvalue(), "audio/wav")
        elif port == 11439:
            assert self.path == "/v1/audio/transcriptions", self.path
            assert self.headers["Content-Type"].startswith("multipart/form-data")
            assert b"fixture-audio" in body and b"nemotron-labs-unified-asr-0.6b" in body
            self.reply({"text": "Hallo"})
        else:
            assert port == 11438
            if self.path == "/v1/parse/async_check":
                assert b"task_id=test-task" in body
                self.reply({"data": {"status": "success"}})
            else:
                assert self.path in ["/v1/parse/sync", "/v1/parse/async"]
                assert self.headers["Content-Type"].startswith("multipart/form-data")
                assert b"fixture-document" in body
                self.reply({"data": {"task_id": "test-task", "image": "/v1/artifacts/job/image.png"}})


for port in [11434, 11435, 11438, 11439]:
    server = ThreadingHTTPServer(("127.0.0.1", port), Backend)
    threading.Thread(target=server.serve_forever, daemon=True).start()
threading.Event().wait()
