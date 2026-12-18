from fastapi import APIRouter, HTTPException
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field
from pathlib import Path
from .native_metrics_bridge import NativeMetrics

router = APIRouter()
_metrics = None

def get_metrics():
    global _metrics
    if _metrics is None:
        _metrics = NativeMetrics()
    return _metrics

class MetricsRequest(BaseModel):
    values: list[int] = Field(min_length=1, max_length=100000)
    energy_nj_per_operation: int = Field(default=2, ge=0, le=1000000)

@router.get("/api/metrics/status")
def metrics_status():
    try:
        get_metrics()
        return {"available": True, "engine": "NASM x86-64 ELF64"}
    except Exception as exc:
        return {"available": False, "error": str(exc)}

@router.post("/api/metrics/analyze")
def metrics_analyze(payload: MetricsRequest):
    try:
        return get_metrics().analyze(
            payload.values, payload.energy_nj_per_operation
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))
    except Exception as exc:
        raise HTTPException(status_code=503, detail=str(exc))

@router.get("/metrics-lab", response_class=HTMLResponse)
def metrics_lab():
    return Path(__file__).with_name("metrics_lab.html").read_text(encoding="utf-8")
