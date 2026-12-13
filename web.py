import os
import socket
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from urllib.request import Request, urlopen


class Web(BaseHTTPRequestHandler):
    def reply(self, status, body, mime="text/plain"):
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path in ("/", "/health"):
            self.reply(200, f"Hello from {socket.gethostname()}\n".encode())
        else:
            self.reply(404, b"unknown route")

    def do_POST(self):
        if self.path != "/tasks":
            return self.reply(404, b"unknown route")
        length = int(self.headers.get("Content-Length", "0"))
        if not 0 < length <= 512:
            return self.reply(400, b"invalid size")
        body = self.rfile.read(length)
        try:
            meta = Request("http://169.254.169.254/computeMetadata/v1/instance/"
                           "service-accounts/default/token", headers={"Metadata-Flavor": "Google"})
            with urlopen(meta, timeout=3) as response:
                token = json.load(response)["access_token"]
            call = Request("https://functions.yandexcloud.net/" + os.environ["FUNCTION_ID"],
                           body, {"Authorization": "Bearer " + token,
                                  "Content-Type": "application/json"})
            with urlopen(call, timeout=23) as response:
                self.reply(response.status, response.read(), "application/json")
        except OSError as error:
            print(str(error))
            self.reply(502, b"function call failed")


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8080), Web).serve_forever()
