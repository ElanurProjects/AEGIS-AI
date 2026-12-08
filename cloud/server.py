
import asyncio
import hmac
import os
from collections import deque
from datetime import datetime, timezone
from pathlib import Path

from fastapi import FastAPI, Header, HTTPException, Request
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

@app.get("/api/labs")
async def list_labs():
    return {"labs":[
        "cpu","nasm","memory","pipeline","digital_logic",
        "gpu_compute","benchmark","system_self_test"
    ]}

@app.post("/api/labs/{lab_name}/run")
async def execute_lab(lab_name: str, request: Request):
    try:
        payload = await request.json()
        if not isinstance(payload, dict):
            raise ValueError("JSON object required")
        result = run_lab(lab_name, payload)
        return {"success":True,"laboratory":lab_name,"result":result}
    except ValueError as exc:
        raise HTTPException(400, str(exc))
    except Exception:
        raise HTTPException(500, "Laboratory execution failed")

@app.get("/labs")
async def cloud_laboratories():
    labs_file = BASE_DIR / "labs.html"
    if not labs_file.exists():
        raise HTTPException(404, "Laboratories page not found")
    return FileResponse(labs_file)

@app.get("/labs")
async def cloud_laboratories():
    labs_file = BASE_DIR / "labs.html"
    if not labs_file.exists():
        raise HTTPException(404, "Laboratories page not found")
    return FileResponse(labs_file)
