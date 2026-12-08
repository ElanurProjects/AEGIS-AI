
import json
import os
import time
import urllib.error
import urllib.request
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent

LOG_PATH = Path(
    os.getenv(
        "AEGIS_LOG_PATH",
        str(PROJECT_ROOT / "aegis_security_log.json"),
    )
)

API_URL = os.getenv(
    "AEGIS_CLOUD_URL",
    "http://127.0.0.1:8000",
).rstrip("/") + "/api/ingest"

TOKEN = os.getenv("AEGIS_INGEST_TOKEN", "")
POLL_INTERVAL = 1.0


def read_records():
    if not LOG_PATH.exists():
        return []

    try:
        raw = LOG_PATH.read_text(encoding="utf-8-sig")
        data = json.loads(raw)
    except (OSError, json.JSONDecodeError):
        return []

    if isinstance(data, list):
        return [item for item in data if isinstance(item, dict)]

    if isinstance(data, dict):
        for key in ("events", "logs", "records"):
            value = data.get(key)
            if isinstance(value, list):
                return [item for item in value if isinstance(item, dict)]

        if "event_type" in data:
            return [data]

    return []


def record_key(record):
    return (
        str(record.get("timestamp", "")),
        str(record.get("event_type", "")),
        str(record.get("source", "")),
    )


def safe_projection(record):
    details = record.get("details")
    if not isinstance(details, dict):
        details = {}

    risk = details.get("risk_score")
    try:
        risk = int(risk) if risk is not None else None
        if risk is not None and not 0 <= risk <= 100:
            risk = None
    except (TypeError, ValueError):
        risk = None

    return {
        "timestamp": str(record.get("timestamp", ""))[:64],
        "event_type": str(record.get("event_type", "UNKNOWN"))[:100],
        "severity": str(record.get("severity", "UNKNOWN")).upper()[:20],
        "source": str(record.get("source", "UNKNOWN")).upper()[:30],
        "decision": str(details.get("decision", ""))[:30],
        "risk_score": risk,
    }


def send_event(record):
    payload = json.dumps(
        safe_projection(record),
        ensure_ascii=False,
    ).encode("utf-8")

    request = urllib.request.Request(
        API_URL,
        data=payload,
        headers={
            "Content-Type": "application/json",
            "X-AEGIS-Token": TOKEN,
        },
        method="POST",
    )

    with urllib.request.urlopen(request, timeout=8) as response:
        return response.status


def main():
    if not TOKEN:
        raise SystemExit(
            "AEGIS_INGEST_TOKEN is missing. Set the token before starting."
        )

    print("[AEGIS BRIDGE] Starting")
    print(f"[AEGIS BRIDGE] Log: {LOG_PATH}")
    print(f"[AEGIS BRIDGE] API: {API_URL}")
    print("[AEGIS BRIDGE] Raw packet/OCR content will not be transferred.")

    # Establish a baseline: do not upload old historical records.
    seen = {
        record_key(record)
        for record in read_records()
    }

    while True:
        try:
            records = read_records()

            for record in records:
                key = record_key(record)
                if key in seen:
                    continue

                # Mark only after successful delivery, so failures retry.
                try:
                    status = send_event(record)
                    seen.add(key)
                    print(
                        f"[AEGIS BRIDGE] SENT "
                        f"{record.get('event_type', 'UNKNOWN')} "
                        f"| HTTP {status}"
                    )
                except (
                    urllib.error.URLError,
                    TimeoutError,
                    OSError,
                ) as exc:
                    print(f"[AEGIS BRIDGE] SEND FAILED: {exc}")
                    break

            # Bound memory use during long-running sessions.
            if len(seen) > 10000:
                seen = {
                    record_key(record)
                    for record in records
                }

        except KeyboardInterrupt:
            print("\n[AEGIS BRIDGE] Stopped")
            break
        except Exception as exc:
            print(f"[AEGIS BRIDGE] ERROR: {exc}")

        time.sleep(POLL_INTERVAL)


if __name__ == "__main__":
    main()
