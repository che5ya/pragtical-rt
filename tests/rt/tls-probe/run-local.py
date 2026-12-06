#!/usr/bin/env python3
"""Run the headless editor against HTTPS fixtures bound to loopback."""

from contextlib import ExitStack
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import ssl
import subprocess
import sys
import tempfile
import threading


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/ok":
            body = b"trusted TLS"
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        locations = {
            "/same-origin": "/ok",
            "/other-origin": self.server.other_url + "/ok",
            "/downgrade": "http://127.0.0.1:9/ok",
        }
        if self.path in locations:
            self.send_response(302)
            self.send_header("Location", locations[self.path])
            self.end_headers()
        else:
            self.send_error(404)


def serve(stack, directory, name, san):
    cert = directory / f"{name}.pem"
    key = directory / f"{name}-key.pem"
    subprocess.run(
        ["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "3",
         "-subj", f"/CN={name}", "-addext", f"subjectAltName={san}",
         "-keyout", str(key), "-out", str(cert)],
        check=True, capture_output=True,
    )
    server = stack.enter_context(ThreadingHTTPServer(("127.0.0.1", 0), Handler))
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version = ssl.TLSVersion.TLSv1_2
    context.load_cert_chain(cert, key)
    server.socket = context.wrap_socket(server.socket, server_side=True)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    stack.callback(thread.join)
    stack.callback(server.shutdown)
    return cert, server, f"https://127.0.0.1:{server.server_port}"


def main():
    editor = Path(sys.argv[1]).resolve(strict=True)
    suite = Path(__file__).resolve().with_name("local.lua")
    with tempfile.TemporaryDirectory(prefix="pragtical-tls-") as directory, ExitStack() as stack:
        directory = Path(directory)
        trusted, primary, trusted_url = serve(stack, directory, "trusted", "IP:127.0.0.1")
        wrong, _, wrong_url = serve(stack, directory, "wrong-host", "DNS:other.test")
        _, _, untrusted_url = serve(stack, directory, "untrusted", "IP:127.0.0.1")
        primary.other_url = wrong_url
        bundle = directory / "trusted.pem"
        bundle.write_bytes(trusted.read_bytes() + wrong.read_bytes())
        env = dict(os.environ, SDL_VIDEO_DRIVER="dummy", SDL_AUDIO_DRIVER="dummy",
                   PRAGTICAL_CA_BUNDLE=str(bundle), RT_TLS_TRUSTED=trusted_url,
                   RT_TLS_WRONG_HOST=wrong_url, RT_TLS_UNTRUSTED=untrusted_url)
        return subprocess.run(
            ["tini", "-s", "--", str(editor), "test", str(suite)],
            cwd=directory, env=env, timeout=30,
        ).returncode


if __name__ == "__main__":
    raise SystemExit(main())
