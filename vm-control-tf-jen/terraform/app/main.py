"""지정된 VM 한 대를 조회·시작·종료하는 웹 서버. Python 표준 라이브러리만 사용한다.

로그인과 접근 제어는 앞단의 IAP가 맡는다. Cloud Run은 IAP 서비스 에이전트의
호출만 받으므로, 여기서 읽는 사용자 이메일 헤더는 IAP가 넣은 값이다.
"""

import json
import os
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PROJECT_ID = os.environ["PROJECT_ID"]
VM_ZONE = os.environ["VM_ZONE"]
VM_NAME = os.environ["VM_NAME"]
COMPUTE_API = os.environ.get("COMPUTE_API", "https://compute.googleapis.com")
METADATA_API = os.environ.get("METADATA_API", "http://metadata.google.internal")

INSTANCE_URL = (
    f"{COMPUTE_API}/compute/v1/projects/{PROJECT_ID}/zones/{VM_ZONE}/instances/{VM_NAME}"
)
TOKEN_URL = (
    f"{METADATA_API}/computeMetadata/v1/instance/service-accounts/default/token"
)
INDEX_HTML = (Path(__file__).parent / "index.html").read_bytes()

# 동작별로 허용되는 현재 상태
ACTIONS = {"start": "TERMINATED", "stop": "RUNNING"}


def access_token():
    req = urllib.request.Request(TOKEN_URL, headers={"Metadata-Flavor": "Google"})
    with urllib.request.urlopen(req, timeout=5) as res:
        return json.load(res)["access_token"]


def compute(method, suffix=""):
    req = urllib.request.Request(
        INSTANCE_URL + suffix,
        method=method,
        data=b"" if method == "POST" else None,
        headers={"Authorization": f"Bearer {access_token()}"},
    )
    with urllib.request.urlopen(req, timeout=20) as res:
        return json.load(res)


def vm_status():
    vm = compute("GET")
    nics = vm.get("networkInterfaces", [])
    return {
        "name": vm["name"],
        "zone": VM_ZONE,
        "status": vm["status"],
        "machineType": vm["machineType"].rsplit("/", 1)[-1],
        "internalIp": nics[0].get("networkIP") if nics else None,
        "lastStart": vm.get("lastStartTimestamp"),
        "lastStop": vm.get("lastStopTimestamp"),
    }


def log(severity, message, **fields):
    print(
        json.dumps({"severity": severity, "message": message, **fields}, ensure_ascii=False),
        flush=True,
    )


class Handler(BaseHTTPRequestHandler):
    def user(self):
        # 형식: accounts.google.com:user@example.com
        return self.headers.get("X-Goog-Authenticated-User-Email", "").rpartition(":")[2]

    def reply(self, code, body, content_type="application/json; charset=utf-8"):
        if not isinstance(body, bytes):
            body = json.dumps(body, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header(
            "Content-Security-Policy",
            "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; "
            "connect-src 'self'; frame-ancestors 'none'; base-uri 'none'",
        )
        self.end_headers()
        self.wfile.write(body)

    def call(self, func):
        """Compute API 오류를 화면에 보여줄 수 있는 응답으로 바꾼다."""
        try:
            self.reply(*func())
        except urllib.error.HTTPError as e:
            detail = e.read().decode(errors="replace")[:1000]
            log("ERROR", "Google API error", status=e.code, detail=detail, user=self.user())
            self.reply(502, {"error": f"Google API 오류 (HTTP {e.code}). Cloud Run 로그를 확인하세요."})
        except (OSError, KeyError, ValueError) as e:
            log("ERROR", "Request failed", detail=repr(e), user=self.user())
            self.reply(502, {"error": "VM 정보를 처리하지 못했습니다. 잠시 후 다시 시도하세요."})

    def do_GET(self):
        if not self.user():
            return self.reply(403, {"error": "IAP 로그인이 필요합니다."})
        path = self.path.partition("?")[0]
        if path == "/":
            return self.reply(200, INDEX_HTML, "text/html; charset=utf-8")
        if path == "/api/status":
            return self.call(lambda: (200, {**vm_status(), "user": self.user()}))
        self.reply(404, {"error": "없는 경로입니다."})

    def do_POST(self):
        if not self.user():
            return self.reply(403, {"error": "IAP 로그인이 필요합니다."})
        # 다른 사이트의 폼은 이 헤더를 붙일 수 없다 (CSRF 방지).
        if self.headers.get("X-VM-Control") != "1":
            return self.reply(403, {"error": "허용되지 않은 요청입니다."})
        action = self.path.removeprefix("/api/")
        if action not in ACTIONS or not self.path.startswith("/api/"):
            return self.reply(404, {"error": "없는 경로입니다."})
        self.call(lambda: self.change(action))

    def change(self, action):
        status = compute("GET")["status"]
        if status != ACTIONS[action]:
            return 409, {"error": f"현재 상태({status})에서는 실행할 수 없습니다."}
        operation = compute("POST", f"/{action}")
        log("NOTICE", f"VM {action} requested", vm=VM_NAME, user=self.user(),
            operation=operation.get("name"))
        return 202, {"accepted": action}

    def log_message(self, *args):
        pass  # 요청 로그는 Cloud Run이 남긴다


if __name__ == "__main__":
    port = int(os.environ.get("PORT", "8080"))
    ThreadingHTTPServer(("", port), Handler).serve_forever()
