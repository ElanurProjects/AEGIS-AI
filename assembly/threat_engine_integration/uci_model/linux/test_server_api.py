import sys
from pathlib import Path

root = Path("/mnt/c/Users/Honor/PycharmProjects/PythonProject1")
sys.path.insert(0, str(root))

from fastapi.testclient import TestClient
from cloud.server import app

with TestClient(app) as client:
    status = client.get("/api/uci-phishing/status")
    print("[STATUS]", status.status_code, status.json())
    assert status.status_code == 200
    assert status.json()["available"] is True

    valid = client.post(
        "/api/uci-phishing/analyze",
        json={"features": [0] * 30}
    )
    print("[VALID]", valid.status_code, valid.json())
    assert valid.status_code == 200
    assert valid.json()["result"]["prediction"] in (0, 1)

    short = client.post(
        "/api/uci-phishing/analyze",
        json={"features": [0] * 29}
    )
    assert short.status_code == 422

    invalid = client.post(
        "/api/uci-phishing/analyze",
        json={"features": [0] * 29 + [3]}
    )
    assert invalid.status_code == 422

    old_health = client.get("/api/health")
    assert old_health.status_code == 200

    print("[PASS] STATUS API")
    print("[PASS] ANALYZE API")
    print("[PASS] INVALID LENGTH REJECTED")
    print("[PASS] INVALID VALUE REJECTED")
    print("[PASS] EXISTING HEALTH API")
    print("[PASS] TASK 27 API TESTS")
