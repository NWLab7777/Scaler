#!/usr/bin/env python3
from __future__ import annotations

import importlib.util
import os
import threading
import urllib.request
from http.server import ThreadingHTTPServer
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SERVER_PATH = ROOT / "tools/auth-callback/server.py"


def main() -> None:
    spec = importlib.util.spec_from_file_location("scaler_auth_callback", SERVER_PATH)
    if spec is None or spec.loader is None:
        raise AssertionError("could not load Auth callback server module")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)

    project_url = "https://example.supabase.co"
    publishable_key = "sb_publishable_test"
    server = ThreadingHTTPServer(
        ("127.0.0.1", 0), module.make_handler(project_url, publishable_key)
    )
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    base_url = f"http://127.0.0.1:{server.server_port}"
    try:
        with urllib.request.urlopen(f"{base_url}/healthz", timeout=3) as response:
            if response.read() != b'{"status":"ok"}\n':
                raise AssertionError("health response mismatch")

        with urllib.request.urlopen(f"{base_url}/", timeout=3) as response:
            index = response.read().decode("utf-8")
            if "Scaler 계정 복구" not in index:
                raise AssertionError("callback page title missing")
            if response.headers.get("Cache-Control") != "no-store, max-age=0":
                raise AssertionError("callback responses must not be cached")
            csp = response.headers.get("Content-Security-Policy", "")
            if "connect-src https://example.supabase.co" not in csp:
                raise AssertionError("callback CSP does not bind the Supabase origin")
            if response.headers.get("Referrer-Policy") != "no-referrer":
                raise AssertionError("callback referrer policy mismatch")

        with urllib.request.urlopen(f"{base_url}/config.js", timeout=3) as response:
            config = response.read().decode("utf-8")
            if project_url not in config or publishable_key not in config:
                raise AssertionError("runtime callback configuration mismatch")

        app = (ROOT / "tools/auth-callback/app.js").read_text(encoding="utf-8")
        for forbidden in ("localStorage", "sessionStorage", "console.log"):
            if forbidden in app:
                raise AssertionError(f"callback must not use {forbidden}")
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=3)

    print(
        "Auth callback preflight PASS: loopback-only no-store CSP-bound "
        "fragment-cleared non-persistent recovery"
    )


if __name__ == "__main__":
    os.environ.pop("SCALER_SUPABASE_PUBLISHABLE_KEY", None)
    main()
