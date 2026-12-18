from pathlib import Path
from fastapi import APIRouter
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from cloud.native_optimization_bridge import analyze

router = APIRouter()
_PAGE = Path(__file__).resolve().parent / "optimization_lab.html"

class OptimizationRequest(BaseModel):
    values: list[int] = Field(min_length=1, max_length=100000)
    energy_budget: int = Field(default=0, ge=0, le=18446744073709551615)

@router.get("/api/optimization/status")
def optimization_status():
    return {
        "available": True,
        "engine": "NASM x86-64 ELF64",
        "paths": ["LOW_LATENCY", "BALANCED", "THROUGHPUT"],
    }

@router.post("/api/optimization/analyze")
def optimization_analyze(request: OptimizationRequest):
    return analyze(request.values, request.energy_budget)

@router.get("/optimization-lab")
def optimization_lab():
    return FileResponse(_PAGE)
