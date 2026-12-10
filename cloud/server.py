
import asyncio
import hmac
import os
import tempfile
from collections import deque
from datetime import datetime, timezone
from pathlib import Path

from fastapi import FastAPI, Header, HTTPException, Request, UploadFile, File, Form
from fastapi.responses import FileResponse, StreamingResponse
from pydantic import BaseModel, Field

BASE_DIR = Path(__file__).resolve().parent
DASHBOARD_FILE = BASE_DIR / "dashboard.html"

TOKEN = os.getenv("AEGIS_INGEST_TOKEN", "")
MAX_EVENTS = 500

app = FastAPI(
    title="AEGIS AI Secure Event API",
    version="1.0.0",
)

events = deque(maxlen=MAX_EVENTS)
event_condition = asyncio.Condition()


class SafeEvent(BaseModel):
    timestamp: str = Field(max_length=64)
    event_type: str = Field(min_length=1, max_length=100)
    severity: str = Field(default="UNKNOWN", max_length=20)
    source: str = Field(default="UNKNOWN", max_length=30)
    decision: str = Field(default="", max_length=30)
    risk_score: int | None = Field(default=None, ge=0, le=100)


@app.get("/")
async def dashboard():
    if not DASHBOARD_FILE.exists():
        raise HTTPException(404, "Dashboard file not found")
    return FileResponse(DASHBOARD_FILE)


@app.get("/api/health")
async def health():
    return {
        "service": "AEGIS AI",
        "status": "ONLINE",
        "event_count": len(events),
        "time": datetime.now(timezone.utc).isoformat(),
    }


@app.post("/api/ingest")
async def ingest(
    event: SafeEvent,
    x_aegis_token: str = Header(default=""),
):
    if not TOKEN:
        raise HTTPException(503, "Server token is not configured")

    if not hmac.compare_digest(x_aegis_token, TOKEN):
        raise HTTPException(401, "Invalid authentication token")

    record = event.model_dump()
    events.append(record)

    async with event_condition:
        event_condition.notify_all()

    return {"accepted": True}


@app.get("/api/events")
async def get_events(limit: int = 100):
    limit = max(1, min(limit, 200))
    return list(events)[-limit:]


@app.get("/api/stream")
async def stream(request: Request):
    async def generate():
        cursor = len(events)

        while not await request.is_disconnected():
            async with event_condition:
                try:
                    await asyncio.wait_for(
                        event_condition.wait(),
                        timeout=15,
                    )
                except asyncio.TimeoutError:
                    pass

            if await request.is_disconnected():
                break

            current = list(events)
            if len(current) > cursor:
                for item in current[cursor:]:
                    import json
                    yield f"data: {json.dumps(item)}\n\n"

            cursor = len(current)
            yield ": keep-alive\n\n"

    return StreamingResponse(
        generate(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "X-Accel-Buffering": "no",
        },
    )

# AEGIS CLOUD LAB API
from cloud.lab_engine import run_lab

@app.post("/api/threat-intelligence/training-record")
async def submit_threat_training_record(
    request: Request,
    x_aegis_token: str = Header(default="", alias="X-AEGIS-Token")
):
    if not TOKEN:
        raise HTTPException(503, "AEGIS_INGEST_TOKEN is not configured")

    if not hmac.compare_digest(x_aegis_token, TOKEN):
        raise HTTPException(401, "Invalid or missing AEGIS token")

    try:
        payload = await request.json()
        if not isinstance(payload, dict):
            raise ValueError("JSON object required")

        required = ("feature_mask", "label")
        if any(key not in payload for key in required):
            raise ValueError("feature_mask and label are required")

        from cloud.native_threat import add_training_record

        result = add_training_record(
            feature_mask=payload["feature_mask"],
            label=payload["label"],
            source=payload.get("source", 1),
            split=payload.get("split", 0)
        )

        if not result.get("accepted"):
            raise HTTPException(422, "NASM dataset rejected the record")

        return {
            "success": True,
            "engine": "AEGIS NASM x86-64 Statistical Threat Engine",
            "dataset": result
        }

    except HTTPException:
        raise
    except (ValueError, TypeError) as exc:
        raise HTTPException(400, str(exc))
    except RuntimeError as exc:
        raise HTTPException(503, str(exc))
    except Exception:
        raise HTTPException(500, "NASM training record submission failed")


@app.get("/api/labs")
async def list_labs():
    return {"labs":[
        "cpu","nasm","memory","pipeline","digital_logic",
        "gpu_compute","benchmark","system_self_test","ocr","explainable_ai"
    ]}

@app.post("/api/labs/{lab_name}/run")
async def execute_lab(lab_name: str, request: Request):
    try:
        payload = await request.json()
        if not isinstance(payload, dict):
            raise ValueError("JSON object required")

        result = run_lab(lab_name, payload)

        normalized = lab_name.lower().replace("-", "_")
        risk_score = result.get("risk_score") if isinstance(result, dict) else None
        decision = result.get("risk_level", "COMPLETED") if isinstance(result, dict) else "COMPLETED"
        severity = decision if decision in {"LOW", "MEDIUM", "HIGH", "CRITICAL"} else "NORMAL"

        record = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "event_type": "LAB_EXECUTION",
            "severity": severity,
            "source": normalized.upper()[:30],
            "decision": decision,
            "risk_score": risk_score if isinstance(risk_score, int) and 0 <= risk_score <= 100 else 0
        }
        events.append(record)

        async with event_condition:
            event_condition.notify_all()

        return {"success": True, "laboratory": lab_name, "result": result}

    except ValueError as exc:
        raise HTTPException(400, str(exc))
    except Exception:
        raise HTTPException(500, "Laboratory execution failed")


@app.post("/api/ocr/analyze")
async def analyze_ocr_image(
    file: UploadFile = File(...),
    language: str = Form(default="eng+tur"),
):
    allowed_types = {"image/png", "image/jpeg", "image/webp"}
    if file.content_type not in allowed_types:
        raise HTTPException(415, "Only PNG, JPG and WEBP images are supported.")

    if language not in {"eng", "tur", "eng+tur"}:
        raise HTTPException(400, "Unsupported OCR language selection.")

    content = await file.read(8 * 1024 * 1024 + 1)
    if not content:
        raise HTTPException(400, "Uploaded image is empty.")
    if len(content) > 8 * 1024 * 1024:
        raise HTTPException(413, "Maximum image size is 8 MB.")

    suffix = ".png" if file.content_type == "image/png" else (
        ".webp" if file.content_type == "image/webp" else ".jpg"
    )

    temp_path = None
    try:
        from core.ocr_security_service import OCRSecurityService

        with tempfile.NamedTemporaryFile(delete=False, suffix=suffix) as temp:
            temp.write(content)
            temp_path = temp.name

        service = OCRSecurityService()
        result = service.analyze_image(temp_path, language=language)

        threat = result.get("threat_analysis", {})
        score = int(threat.get("risk_score", 0))
        level = str(threat.get("risk_level", "UNKNOWN"))

        record = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "event_type": "OCR_IMAGE_ANALYSIS",
            "severity": level,
            "source": "OCR_INTELLIGENCE",
            "decision": level,
            "risk_score": max(0, min(100, score)),
        }
        events.append(record)

        async with event_condition:
            event_condition.notify_all()

        result.pop("image", None)
        result["uploaded_filename"] = Path(file.filename or "image").name

        return {
            "success": True,
            "laboratory": "OCR_INTELLIGENCE",
            "result": result,
        }

    except HTTPException:
        raise
    except FileNotFoundError as exc:
        raise HTTPException(503, "Tesseract OCR is not installed or its language data is missing.") from exc
    except Exception as exc:
        message = str(exc)
        if "tesseract" in message.lower() or "language" in message.lower():
            raise HTTPException(503, "OCR engine is unavailable. Check Tesseract and language packs.") from exc
        raise HTTPException(400, "Image could not be analyzed. Check that it is a valid image.") from exc
    finally:
        if temp_path:
            try:
                Path(temp_path).unlink(missing_ok=True)
            except OSError:
                pass


@app.get("/labs")
async def cloud_laboratories():
    labs_file = BASE_DIR / "labs.html"
    if not labs_file.exists():
        raise HTTPException(404, "Laboratories page not found")
    return FileResponse(labs_file)

