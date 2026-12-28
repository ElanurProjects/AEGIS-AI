from pathlib import Path
from fastapi import APIRouter, HTTPException
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from cloud.native_optimization_bridge import analyze, native_available

router = APIRouter()
_PAGE = Path(__file__).resolve().parent / "optimization_lab.html"


class OptimizationRequest(BaseModel):
    values: list[int] = Field(min_length=1, max_length=100000)
    energy_budget: int = Field(default=0, ge=0, le=18446744073709551615)


@router.get("/api/optimization/status")
def optimization_status():
    available = native_available()
    return {
        "available": available,
        "engine": "NASM x86-64 ELF64" if available else None,
        "status": "READY" if available else "NATIVE_ENGINE_UNAVAILABLE_ON_THIS_PLATFORM",
        "paths": ["LOW_LATENCY", "BALANCED", "THROUGHPUT"],
    }


@router.post("/api/optimization/analyze")
def optimization_analyze(request: OptimizationRequest):
    try:
        return analyze(request.values, request.energy_budget)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.get("/optimization-lab")
def optimization_lab():
    return FileResponse(_PAGE)
