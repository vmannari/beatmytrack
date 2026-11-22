"""Real HTTP round trips through the game's independently owned transport."""
import os
import subprocess
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import pytest


@pytest.mark.godot
def test_transport_ownership_and_cancellation(tmp_path):
    root = Path(__file__).resolve().parents[2]
    binary = os.environ.get("GODOT_BIN", r"C:\apps\Godot 4.7.2\Godot_v4.7.2-stable_win64_console.exe")
    if not Path(binary).is_file():
        pytest.skip("Pinned Godot binary unavailable")

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path.endswith("/slow"):
                time.sleep(0.5)
            body = b'{"value":42}'
            try:
                self.send_response(200)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
                pass

        def log_message(self, *_args):
            pass

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    worker = threading.Thread(target=server.serve_forever, daemon=True)
    worker.start()
    try:
        result = subprocess.run(
            [binary, "--headless", "--path", str(root / "game"),
             "--script", "res://tests/test_architecture_transport.gd"],
            env={**os.environ, "BMT_ARCHITECTURE_URL": f"http://127.0.0.1:{server.server_port}",
                 "APPDATA": str(tmp_path / "appdata"), "LOCALAPPDATA": str(tmp_path / "localappdata")},
            capture_output=True, text=True, timeout=30,
            check=False,
            creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0,
        )
        assert result.returncode == 0, result.stdout + result.stderr
        assert "0 failures" in result.stdout, result.stdout + result.stderr
        assert "SCRIPT ERROR" not in result.stderr, result.stdout + result.stderr
        print(result.stdout)
    finally:
        server.shutdown()
        worker.join(timeout=5)
        server.server_close()
