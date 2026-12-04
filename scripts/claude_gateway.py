"""Loopback Messages API fixture for the installed Claude CLI."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import threading

class Messages(BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def log_request(self,*args): self.server.hits += 1
    def do_POST(self):
        j = json.loads(self.rfile.read(int(self.headers.get("Content-Length",0))))
        key = self.headers.get("Authorization","").removeprefix("Bearer ") or self.headers.get("x-api-key")
        if key != self.server.expected or self.server.reject:
            self.send_response(403);self.end_headers()
            self.wfile.write(b'{"type":"error","error":{"type":"permission_error","message":"model access denied"}}')
            return
        self.send_response(200)
        message=dict(id="msg_p0",type="message",role="assistant",model=j.get("model","test"),
                     content=[],stop_reason=None,stop_sequence=None,usage=dict(input_tokens=1,output_tokens=1))
        if "/count_tokens" in self.path:
            self.end_headers();self.wfile.write(b'{"input_tokens":1}');return
        if not j.get("stream"):
            self.end_headers();message.update(content=[dict(type="text",text="OK")],stop_reason="end_turn")
            self.wfile.write(json.dumps(message).encode());return
        self.send_header("Content-Type","text/event-stream");self.end_headers()
        for event in [dict(type="message_start",message=message),dict(type="content_block_start",index=0,content_block=dict(type="text",text="")),
                      dict(type="content_block_delta",index=0,delta=dict(type="text_delta",text="OK")),dict(type="content_block_stop",index=0),
                      dict(type="message_delta",delta=dict(stop_reason="end_turn",stop_sequence=None),usage=dict(output_tokens=1)),dict(type="message_stop")]:
            self.wfile.write(f"event: {event['type']}\ndata: {json.dumps(event)}\n\n".encode())

def endpoint(key):
    server=ThreadingHTTPServer(("127.0.0.1",0),Messages)
    server.expected=key;server.hits=0;server.reject=False
    threading.Thread(target=server.serve_forever,daemon=True).start()
    return server, f"http://127.0.0.1:{server.server_port}"
