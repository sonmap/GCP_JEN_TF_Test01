"""가짜 Compute API와 메타데이터 서버로 앱을 검사한다. 실행: python3 -m unittest discover tests"""

import http.client
import json
import os
import subprocess
import sys
import threading
import time
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

MAIN = Path(__file__).parents[1] / "terraform" / "app" / "main.py"
USER = {"X-Goog-Authenticated-User-Email": "accounts.google.com:tester@example.com"}
CONTROL = {**USER, "X-VM-Control": "1"}


class FakeGoogle(BaseHTTPRequestHandler):
    status = "TERMINATED"
    fail = False
    calls = []

    def respond(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if "/computeMetadata/" in self.path:
            return self.respond(200, {"access_token": "test-token"})
        if FakeGoogle.fail:
            return self.respond(403, {"error": "secret detail"})
        self.respond(200, {
            "name": "test-vm", "status": FakeGoogle.status,
            "machineType": "https://x/machineTypes/e2-small",
            "networkInterfaces": [{"networkIP": "10.0.0.2"}],
        })

    def do_POST(self):
        FakeGoogle.calls.append((self.path, self.headers["Authorization"]))
        self.respond(200, {"name": "operation-1"})

    def log_message(self, *args):
        pass


class AppTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.google = ThreadingHTTPServer(("127.0.0.1", 0), FakeGoogle)
        threading.Thread(target=cls.google.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{cls.google.server_port}"
        with ThreadingHTTPServer(("127.0.0.1", 0), FakeGoogle) as probe:
            cls.port = probe.server_port
        cls.app = subprocess.Popen(
            [sys.executable, "-I", "-u", str(MAIN)],
            stdout=subprocess.DEVNULL,
            env={**os.environ, "PORT": str(cls.port), "PROJECT_ID": "p", "VM_ZONE": "z",
                 "VM_NAME": "test-vm", "COMPUTE_API": base, "METADATA_API": base},
        )
        for _ in range(50):
            try:
                conn = http.client.HTTPConnection("127.0.0.1", cls.port)
                conn.connect()
                conn.close()
                return
            except OSError:
                time.sleep(0.1)
        raise RuntimeError("app did not start")

    @classmethod
    def tearDownClass(cls):
        cls.app.terminate()
        cls.app.wait()
        cls.google.shutdown()
        cls.google.server_close()

    def setUp(self):
        FakeGoogle.status, FakeGoogle.fail = "TERMINATED", False
        FakeGoogle.calls.clear()

    def request(self, method, path, headers):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        conn.request(method, path, headers=headers)
        res = conn.getresponse()
        body = res.read().decode()
        conn.close()
        return res.status, body

    def test_anonymous_is_rejected(self):
        self.assertEqual(self.request("GET", "/", {})[0], 403)
        self.assertEqual(self.request("GET", "/api/status", {})[0], 403)
        self.assertEqual(self.request("POST", "/api/start", {"X-VM-Control": "1"})[0], 403)
        self.assertEqual(FakeGoogle.calls, [])

    def test_page_and_status(self):
        self.assertIn("<title>VM 시작·종료</title>", self.request("GET", "/", USER)[1])
        code, body = self.request("GET", "/api/status", USER)
        self.assertEqual(code, 200)
        self.assertEqual(json.loads(body)["user"], "tester@example.com")
        self.assertEqual(json.loads(body)["machineType"], "e2-small")

    def test_start_and_stop(self):
        path = "/compute/v1/projects/p/zones/z/instances/test-vm/"
        self.assertEqual(self.request("POST", "/api/start", CONTROL)[0], 202)
        FakeGoogle.status = "RUNNING"
        self.assertEqual(self.request("POST", "/api/stop", CONTROL)[0], 202)
        self.assertEqual(FakeGoogle.calls, [
            (path + "start", "Bearer test-token"), (path + "stop", "Bearer test-token")])

    def test_wrong_state_and_bad_requests_do_nothing(self):
        self.assertEqual(self.request("POST", "/api/stop", CONTROL)[0], 409)
        self.assertEqual(self.request("POST", "/api/start", USER)[0], 403)
        self.assertEqual(self.request("POST", "/api/delete", CONTROL)[0], 404)
        self.assertEqual(self.request("GET", "/api/start", CONTROL)[0], 404)
        self.assertEqual(FakeGoogle.calls, [])

    def test_google_error_hides_detail(self):
        FakeGoogle.fail = True
        code, body = self.request("GET", "/api/status", USER)
        self.assertEqual(code, 502)
        self.assertNotIn("secret detail", body)


if __name__ == "__main__":
    unittest.main()
