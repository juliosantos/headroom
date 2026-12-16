"""Serve a Headroom export behind a private reverse proxy on macOS."""

import argparse
import json
import os
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import subprocess
import threading
import time


class Dashboard(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("X-Headroom-Refresh", "1")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def do_POST(self):
        if self.path != "/refresh":
            return self.send_error(404)
        # A cross-origin browser request cannot set this header without a CORS preflight.
        if self.headers.get("X-Headroom-Refresh") != "1":
            return self.send_error(403)
        with self.server.lock:
            if time.monotonic() < self.server.next_refresh:
                return self.send_error(429)
            self.server.next_refresh = time.monotonic() + 30

        started = time.time()
        try:
            subprocess.run(
                ["/usr/bin/notifyutil", "-p", f"user.uid.{os.getuid()}.com.strml.headroom.refresh"],
                check=True, timeout=2,
            )
        except (OSError, subprocess.SubprocessError):
            return self.send_error(503)

        # Credit-only writes reuse the previous quota timestamp. Wait for a new collection.
        deadline = time.monotonic() + 22
        while time.monotonic() < deadline:
            time.sleep(0.25)
            try:
                snapshot = Path("usage.json").read_bytes()
                if json.loads(snapshot)["generatedAt"] <= started:
                    continue
            except (OSError, ValueError, KeyError):
                continue
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(snapshot)))
            self.end_headers()
            self.wfile.write(snapshot)
            return
        self.send_error(504)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--port", type=int, default=51646)
    args = parser.parse_args()
    os.chdir(args.directory)
    with ThreadingHTTPServer(("127.0.0.1", args.port), Dashboard) as server:
        server.lock = threading.Lock()
        server.next_refresh = 0
        server.serve_forever()
