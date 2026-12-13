#!/usr/bin/env python3
"""Local APPVentas print bridge for Linux desktops using CUPS."""

from __future__ import annotations

import json
import logging
import os
import subprocess
import tempfile
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Optional

VERSION = "1.0.0"
PORT = 17432
MAX_PDF_BYTES = 700 * 1024
ALLOWED_ORIGINS = {
    "https://appdeventas-a25dc.web.app",
    "https://appdeventas-a25dc.firebaseapp.com",
    "http://localhost:5000",
    "http://localhost:7357",
}
LOG = logging.getLogger("appventas_print_bridge")


def device_id() -> str:
    config_dir = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    id_file = config_dir / "appventas-print-bridge" / "device-id"
    try:
        id_file.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        value = id_file.read_text(encoding="ascii").strip()
        uuid.UUID(hex=value)
        return value
    except (OSError, ValueError):
        value = uuid.uuid4().hex
        id_file.write_text(value, encoding="ascii")
        id_file.chmod(0o600)
        return value


class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt: str, *args: object) -> None:
        LOG.info("%s - %s", self.address_string(), fmt % args)

    def _reply(
        self,
        status: int,
        payload: Optional[dict] = None,
        origin: Optional[str] = None,
    ) -> None:
        body = (
            json.dumps(payload, separators=(",", ":")).encode("utf-8")
            if payload is not None
            else b""
        )
        self.send_response(status)
        self.send_header("Connection", "close")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("X-Content-Type-Options", "nosniff")
        if payload is not None:
            self.send_header("Content-Type", "application/json; charset=utf-8")
        if origin:
            self.send_header("Access-Control-Allow-Origin", origin)
            self.send_header("Access-Control-Allow-Methods", "POST, GET, OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type")
            self.send_header("Access-Control-Allow-Private-Network", "true")
            self.send_header("Vary", "Origin")
        self.end_headers()
        self.close_connection = True
        if body:
            self.wfile.write(body)

    def _allowed_origin(self) -> Optional[str]:
        origin = self.headers.get("Origin")
        if origin is None:
            return ""
        return origin if origin in ALLOWED_ORIGINS else None

    def do_OPTIONS(self) -> None:  # noqa: N802 - stdlib handler API
        origin = self._allowed_origin()
        if origin is None:
            self._reply(403, {"error": "origin_not_allowed"})
            return
        self._reply(204, None, origin or None)

    def do_GET(self) -> None:  # noqa: N802 - stdlib handler API
        if self.path != "/status":
            self._reply(404, {"error": "not_found"})
            return
        origin = self._allowed_origin()
        if origin is None:
            self._reply(403, {"error": "origin_not_allowed"})
            return
        self._reply(
            200,
            {
                "ready": True,
                "version": VERSION,
                "deviceId": device_id(),
                "platform": "linux",
            },
            origin or None,
        )

    def do_POST(self) -> None:  # noqa: N802 - stdlib handler API
        if self.path != "/print":
            self._reply(404, {"error": "not_found"})
            return
        origin = self._allowed_origin()
        if origin is None:
            self._reply(403, {"error": "origin_not_allowed"})
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            length = 0
        if length < 5 or length > MAX_PDF_BYTES:
            self._reply(413, {"error": "invalid_size"}, origin or None)
            return

        pdf = self.rfile.read(length)
        if len(pdf) != length or not pdf.startswith(b"%PDF-"):
            self._reply(400, {"error": "invalid_pdf"}, origin or None)
            return

        try:
            queued = print_pdf(pdf)
        except FileNotFoundError:
            self._reply(503, {"error": "cups_client_missing", "code": 10}, origin or None)
            return
        except subprocess.TimeoutExpired:
            self._reply(503, {"error": "print_timeout", "code": 11}, origin or None)
            return
        except RuntimeError:
            self._reply(503, {"error": "no_default_printer", "code": 12}, origin or None)
            return
        except Exception:
            LOG.exception("No se pudo enviar el recibo a CUPS")
            self._reply(503, {"error": "print_failed", "code": 13}, origin or None)
            return

        self._reply(202, {"accepted": True, "job": queued}, origin or None)


def print_pdf(data: bytes) -> str:
    """Queue the PDF through CUPS' configured default destination."""
    fd, filename = tempfile.mkstemp(prefix="appventas-recibo-", suffix=".pdf")
    try:
        with os.fdopen(fd, "wb") as pdf_file:
            pdf_file.write(data)
        result = subprocess.run(
            ["lp", filename],
            check=False,
            capture_output=True,
            text=True,
            timeout=30,
        )
        if result.returncode != 0:
            detail = f"{result.stdout}\n{result.stderr}".lower()
            if "no default destination" in detail or "no default printer" in detail:
                raise RuntimeError("no_default_printer")
            raise OSError(f"lp exit code {result.returncode}")
        return result.stdout.strip()[-120:]
    finally:
        try:
            os.unlink(filename)
        except FileNotFoundError:
            pass


def main() -> None:
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s %(message)s",
    )
    try:
        server = Server(("127.0.0.1", PORT), Handler)
    except OSError:
        LOG.exception("No se pudo iniciar el conector local en el puerto %s", PORT)
        raise
    LOG.info("APPVentas Print Bridge Linux v%s escuchando en 127.0.0.1:%s", VERSION, PORT)
    try:
        server.serve_forever(poll_interval=0.5)
    finally:
        server.server_close()


if __name__ == "__main__":
    main()

