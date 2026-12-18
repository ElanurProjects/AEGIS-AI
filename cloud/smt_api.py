from pathlib import Path
from fastapi import APIRouter, HTTPException
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field
from .native_smt_bridge import NativeSMT
import time

router = APIRouter()
_engine = None

def engine():
    global _engine
    if _engine is None:
        _engine = NativeSMT()
    return _engine

class SMTRequest(BaseModel):
    tasks: list[int] = Field(min_length=1, max_length=100000)

@router.get("/api/smt/status")
def smt_status():
    try:
        engine()
        return {"available": True, "engine": "NASM x86-64 ELF64", "smt": "two-lane workload scheduler"}
    except Exception as exc:
        return {"available": False, "error": str(exc)}

@router.post("/api/smt/analyze")
def smt_analyze(payload: SMTRequest):
    try:
        return engine().run(payload.tasks)
    except (ValueError, RuntimeError) as exc:
        raise HTTPException(status_code=400, detail=str(exc))
    except Exception as exc:
        raise HTTPException(status_code=503, detail=str(exc))

@router.post("/api/smt/benchmark")
def smt_benchmark(payload: SMTRequest):
    try:
        start = time.perf_counter_ns()
        serial = sum(payload.tasks)
        serial_ns = time.perf_counter_ns() - start
        start = time.perf_counter_ns()
        result = engine().run(payload.tasks)
        scheduled_ns = time.perf_counter_ns() - start
        if result["total_work"] != serial:
            raise RuntimeError("workload mismatch")
        return {
            "serial_work": serial,
            "serial_ns": serial_ns,
            "smt_schedule_ns": scheduled_ns,
            "lane0_load": result["lane0_load"],
            "lane1_load": result["lane1_load"],
            "task_count": result["task_count"],
            "note": "Two-lane scheduling simulation; not proof of hardware SMT execution."
        }
    except Exception as exc:
        raise HTTPException(status_code=400, detail=str(exc))

@router.get("/smt-lab", response_class=HTMLResponse)
def smt_lab():
    return Path(__file__).with_name("smt_lab.html").read_text(encoding="utf-8")
