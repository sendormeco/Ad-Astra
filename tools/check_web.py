"""Launch the exported game on loopback and capture the Chrome WebGL canvas."""
import base64
import functools
import http.server
import json
from pathlib import Path
import subprocess
import threading
import time
import urllib.request

driver_url = "http://127.0.0.1:9515"
options = {
    "browserName": "chrome",
    "goog:chromeOptions": {
        "args": ["--headless=new", "--window-size=520,1100", "--enable-unsafe-swiftshader",
                 "--use-angle=swiftshader", "--disable-dev-shm-usage", "--no-first-run"]
    },
}


def request(path, data=None, method=None):
    body = json.dumps(data).encode() if data is not None else None
    req = urllib.request.Request(driver_url + path, body, {"Content-Type": "application/json"}, method=method)
    with urllib.request.urlopen(req, timeout=30) as response:
        return json.load(response)["value"]


def check(port):
    for attempt in range(50):
        try:
            if request("/status")["ready"]:
                break
        except OSError:
            time.sleep(0.1)
    session = request("/session", {"capabilities": {"alwaysMatch": options}})
    base = "/session/" + session["sessionId"]
    try:
        request(base + "/url", {"url": f"http://127.0.0.1:{port}/"})
        for attempt in range(120):
            if request(base + "/execute/sync", {"script":
                    "return !!document.querySelector('canvas') && !document.getElementById('status')",
                    "args": []}):
                break
            time.sleep(0.25)
        else:
            raise RuntimeError("The web export did not finish loading")
        time.sleep(4)
        shot = base64.b64decode(request(base + "/screenshot"))
        Path("build/screens/10_Web.png").write_bytes(shot)
        logs = request(base + "/se/log", {"type": "browser"})
        if any("SCRIPT ERROR" in line["message"] or "SHADER ERROR" in line["message"] for line in logs):
            raise RuntimeError("Godot reported errors in the browser")
        print("Web export started in Chrome")
    finally:
        request(base, method="DELETE")


if __name__ == "__main__":
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory="build/web")
    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        with subprocess.Popen(["chromedriver", "--port=9515"]) as driver:
            try:
                check(server.server_port)
            finally:
                driver.terminate()
                server.shutdown()
