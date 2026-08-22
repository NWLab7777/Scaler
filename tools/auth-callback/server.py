#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse


ROOT = Path(__file__).resolve().parent


def read_required_environment() -> tuple[str, str]:
    project_url = os.environ.get("SCALER_SUPABASE_URL", "").rstrip("/")
    publishable_key = os.environ.get("SCALER_SUPABASE_PUBLISHABLE_KEY", "")
    parsed_url = urlparse(project_url)
    if parsed_url.scheme != "https" or not parsed_url.netloc:
        raise SystemExit("SCALER_SUPABASE_URL must be an https URL")
    if not publishable_key.startswith("sb_publishable_"):
        raise SystemExit("SCALER_SUPABASE_PUBLISHABLE_KEY must be a publishable key")
    return project_url, publishable_key


def make_handler(project_url: str, publishable_key: str) -> type[BaseHTTPRequestHandler]:
    config_script = (
        "window.__SCALER_AUTH_CONFIG__ = Object.freeze("
        + json.dumps(
            {"projectUrl": project_url, "publishableKey": publishable_key},
            separators=(",", ":"),
        )
        + ");\n"
    ).encode("utf-8")
    static_files = {
        "/": ("text/html; charset=utf-8", (ROOT / "index.html").read_bytes()),
        "/app.js": ("text/javascript; charset=utf-8", (ROOT / "app.js").read_bytes()),
        "/config.js": ("text/javascript; charset=utf-8", config_script),
        "/healthz": ("application/json; charset=utf-8", b'{"status":"ok"}\n'),
    }
    connect_origin = f"{urlparse(project_url).scheme}://{urlparse(project_url).netloc}"

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self) -> None:  # noqa: N802
            path = urlparse(self.path).path
            response = static_files.get(path)
            if response is None:
                self.send_error(404)
                return
            content_type, body = response
            self.send_response(200)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store, max-age=0")
            self.send_header("Pragma", "no-cache")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header(
                "Content-Security-Policy",
                "default-src 'self'; "
                f"connect-src {connect_origin}; "
                "script-src 'self'; style-src 'self' 'unsafe-inline'; "
                "img-src 'none'; base-uri 'none'; frame-ancestors 'none'; "
                "form-action 'none'",
            )
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, _format: str, *_args: object) -> None:
            return

    return Handler


def main() -> None:
    parser = argparse.ArgumentParser(description="Serve the Scaler local Auth recovery callback")
    parser.add_argument("--port", type=int, default=3000)
    args = parser.parse_args()
    if not 1024 <= args.port <= 65535:
        raise SystemExit("port must be between 1024 and 65535")

    project_url, publishable_key = read_required_environment()
    server = ThreadingHTTPServer(
        ("127.0.0.1", args.port), make_handler(project_url, publishable_key)
    )
    print(f"Scaler Auth callback ready at http://127.0.0.1:{args.port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
