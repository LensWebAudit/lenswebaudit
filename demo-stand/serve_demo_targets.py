#!/usr/bin/env python3
"""Minimal local targets for the LensWebAudit defense demo stand."""

from __future__ import annotations

import argparse
import html
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse


class DemoStandHandler(BaseHTTPRequestHandler):
    server_version = "LensWebAuditDemo/1.0"

    def log_message(self, format: str, *args: object) -> None:
        # Keep the terminal focused on requests that matter during the demo.
        print("[%s] %s" % (self.server.stand.upper(), format % args))

    def do_HEAD(self) -> None:  # noqa: N802
        self.handle_request(send_body=False)

    def do_GET(self) -> None:  # noqa: N802
        self.handle_request(send_body=True)

    def do_OPTIONS(self) -> None:  # noqa: N802
        if self.server.stand == "b":
            self.send_response(200)
            self._apply_headers("text/plain; charset=utf-8")
            self.send_header("Allow", "GET, HEAD, OPTIONS, TRACE")
            self.end_headers()
            self.wfile.write(b"GET, HEAD, OPTIONS, TRACE") if self.command != "HEAD" else None
            return
        self.send_error(405, "Method Not Allowed")

    def do_TRACE(self) -> None:  # noqa: N802
        if self.server.stand != "b":
            self.send_error(405, "Method Not Allowed")
            return
        self.send_response(200)
        self._apply_headers("message/http")
        self.end_headers()
        body = f"TRACE {self.path} {self.request_version}\r\nHost: {self.headers.get('Host', '')}\r\n\r\n"
        self.wfile.write(body.encode("utf-8"))

    def handle_request(self, send_body: bool) -> None:
        if self.server.stand == "a":
            self._handle_stand_a(send_body)
            return
        if self.server.stand == "b":
            self._handle_stand_b(send_body)
            return
        self._handle_stand_c(send_body)

    def _apply_headers(self, content_type: str) -> None:
        self.send_header("Content-Type", content_type)
        if self.server.stand == "a":
            self.send_header("Set-Cookie", "sessionid=demo-session; Path=/")
            return
        if self.server.stand == "c":
            self.send_header("Content-Security-Policy", "default-src 'self'; frame-ancestors 'none'")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("Permissions-Policy", "geolocation=(), microphone=(), camera=()")

    def _write_text(self, status: int, body: str, send_body: bool, content_type: str = "text/html; charset=utf-8") -> None:
        encoded = body.encode("utf-8")
        self.send_response(status)
        self._apply_headers(content_type)
        self.send_header("Content-Length", str(len(encoded)))
        self.end_headers()
        if send_body:
            self.wfile.write(encoded)

    def _write_json(self, status: int, payload: dict[str, object], send_body: bool) -> None:
        body = json.dumps(payload, ensure_ascii=False, indent=2)
        self._write_text(status, body, send_body, "application/json; charset=utf-8")

    def _handle_stand_a(self, send_body: bool) -> None:
        parsed = urlparse(self.path)
        path = parsed.path
        if path == "/":
            self._write_text(
                200,
                """
                <html><head><title>Stand A</title></head>
                <body>
                  <h1>LensWebAudit Demo Stand A</h1>
                  <p>HTTP-only target with deliberate exposure and weak headers.</p>
                  <ul>
                    <li><a href="/files/">Directory listing</a></li>
                    <li><a href="/backup/db.sql">Sensitive backup</a></li>
                    <li><a href="/swagger-ui/">Swagger UI</a></li>
                  </ul>
                </body></html>
                """.strip(),
                send_body,
            )
            return
        if path == "/files/" or path == "/files":
            self._write_text(
                200,
                """
                <html><head><title>Index of /files/</title></head>
                <body>
                  <h1>Index of /files/</h1>
                  <pre>
<a href="/files/public.txt">public.txt</a>
<a href="/backup/db.sql">db.sql</a>
                  </pre>
                </body></html>
                """.strip(),
                send_body,
            )
            return
        if path == "/files/public.txt":
            self._write_text(200, "demo-public-file\n", send_body, "text/plain; charset=utf-8")
            return
        if path == "/backup/db.sql":
            self._write_text(
                200,
                "-- demo backup\nCREATE TABLE users(id INT, email TEXT, password TEXT);\n",
                send_body,
                "text/plain; charset=utf-8",
            )
            return
        if path == "/swagger-ui/" or path == "/swagger-ui":
            self._write_text(
                200,
                """
                <html><body>
                  <h1>Swagger UI</h1>
                  <p>Demo endpoint listing is intentionally exposed.</p>
                </body></html>
                """.strip(),
                send_body,
            )
            return
        self.send_error(404, "Not Found")

    def _handle_stand_b(self, send_body: bool) -> None:
        parsed = urlparse(self.path)
        path = parsed.path
        query = parse_qs(parsed.query)
        if path == "/":
            self._write_text(
                200,
                """
                <html><head><title>Stand B</title></head>
                <body>
                  <h1>LensWebAudit Demo Stand B</h1>
                  <p>Form and API heavy target for active checks.</p>
                  <form action="/echo" method="get">
                    <label>Search <input type="text" name="q" value=""></label>
                    <button type="submit">Submit</button>
                  </form>
                  <form action="/redirect" method="get">
                    <label>Return URL <input type="url" name="next" value="https://example.org"></label>
                    <button type="submit">Go</button>
                  </form>
                  <ul>
                    <li><a href="/swagger-ui/">Swagger UI</a></li>
                    <li><a href="/api/openapi.json">OpenAPI</a></li>
                    <li><a href="/download?file=..%2F..%2Fetc%2Fpasswd">Download file</a></li>
                  </ul>
                </body></html>
                """.strip(),
                send_body,
            )
            return
        if path == "/echo":
            reflected = query.get("q", [""])[0]
            self._write_text(
                200,
                f"<html><body><h1>Search result</h1><p>You searched for: {reflected}</p></body></html>",
                send_body,
            )
            return
        if path == "/redirect":
            destination = query.get("next", ["https://example.org"])[0]
            self.send_response(302)
            self._apply_headers("text/plain; charset=utf-8")
            self.send_header("Location", destination)
            self.end_headers()
            if send_body:
                self.wfile.write(f"Redirecting to {destination}".encode("utf-8"))
            return
        if path == "/download":
            requested = query.get("file", [""])[0]
            if "../" in requested:
                self._write_text(
                    200,
                    "root:x:0:0:root:/root:/bin/sh\nwww-data:x:33:33:www-data:/var/www:/usr/sbin/nologin\n",
                    send_body,
                    "text/plain; charset=utf-8",
                )
                return
            self._write_text(200, "report.csv\n", send_body, "text/plain; charset=utf-8")
            return
        if path == "/swagger-ui/" or path == "/swagger-ui":
            self._write_text(200, "<html><body><h1>Swagger UI</h1></body></html>", send_body)
            return
        if path == "/api/openapi.json":
            self._write_json(
                200,
                {
                    "openapi": "3.0.0",
                    "info": {"title": "Lens Demo API", "version": "1.0.0"},
                    "paths": {"/echo": {"get": {}}, "/redirect": {"get": {}}, "/download": {"get": {}}},
                },
                send_body,
            )
            return
        self.send_error(404, "Not Found")

    def _handle_stand_c(self, send_body: bool) -> None:
        parsed = urlparse(self.path)
        path = parsed.path
        if path == "/":
            self._write_text(
                200,
                """
                <html><head><title>Stand C</title></head>
                <body>
                  <h1>LensWebAudit Demo Stand C</h1>
                  <p>Control target with intentionally low issue density.</p>
                  <a href="/about">About</a>
                </body></html>
                """.strip(),
                send_body,
            )
            return
        if path == "/about":
            self._write_text(
                200,
                """
                <html><body>
                  <h1>About</h1>
                  <p>This target is expected to be mostly clean except for plain HTTP.</p>
                </body></html>
                """.strip(),
                send_body,
            )
            return
        self.send_error(404, "Not Found")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Serve a local LensWebAudit demo stand.")
    parser.add_argument("--stand", choices=["a", "b", "c"], required=True, help="Stand identifier")
    parser.add_argument("--host", default="127.0.0.1", help="Host interface to bind")
    parser.add_argument("--port", type=int, required=True, help="Port to listen on")
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    server = ThreadingHTTPServer((args.host, args.port), DemoStandHandler)
    server.stand = args.stand  # type: ignore[attr-defined]
    print(f"Serving LensWebAudit demo stand {args.stand.upper()} on http://{args.host}:{args.port}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping demo stand.")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
