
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

# AEGIS CLOUD UCI DATASET LOADER - SINGLE INSTANCE
_AEGIS_THREAT_DATASET_STATUS = {
    "status": "NOT_LOADED",
    "dataset": "UCI Phishing Websites",
    "dataset_id": "uci-phishing-websites-327",
    "training_records": 0,
    "capacity": 4096,
    "binary_bytes": 0,
    "engine": "AEGIS NASM x86-64 Naive Bayes"
}


@app.on_event("startup")
async def aegis_load_uci_threat_dataset():
    global _AEGIS_THREAT_DATASET_STATUS

    if _AEGIS_THREAT_DATASET_STATUS.get("status") == "LOADED":
        return

    _AEGIS_THREAT_DATASET_STATUS["status"] = "LOADING"
    accepted = 0

    try:
        import platform
        import struct

        if platform.system() != "Linux":
            _AEGIS_THREAT_DATASET_STATUS.update({
                "status": "LINUX_RUNTIME_REQUIRED",
                "training_records": 0,
                "note": "Native NASM cloud dataset requires Linux."
            })
            return

        dataset_path = (
            Path(__file__).resolve().parent
            / "native"
            / "uci_phishing_train.bin"
        )

        if not dataset_path.is_file():
            raise FileNotFoundError(
                "UCI phishing training binary is missing."
            )

        raw = dataset_path.read_bytes()

        if not raw or len(raw) % 16 != 0:
            raise RuntimeError("Invalid UCI training binary size.")

        record_count = len(raw) // 16

        if record_count > 4096:
            raise RuntimeError("NASM dataset capacity exceeded.")

        from cloud.native_threat import add_training_record

        for offset in range(0, len(raw), 16):
            feature_mask, label, source_id, split_id = struct.unpack_from(
                "<QBBB", raw, offset
            )

            if feature_mask > 255:
                raise RuntimeError(
                    f"Invalid feature mask at record {accepted + 1}."
                )

            if label not in (0, 1):
                raise RuntimeError(
                    f"Invalid label at record {accepted + 1}."
                )

            if source_id not in (1, 2, 3, 4) or split_id != 0:
                raise RuntimeError(
                    f"Invalid source/split at record {accepted + 1}."
                )

            result = add_training_record(
                int(feature_mask),
                int(label),
                source=int(source_id),
                split=int(split_id)
            )

            if not isinstance(result, dict) or not result.get("accepted"):
                raise RuntimeError(
                    f"NASM rejected training record {accepted + 1}: {result!r}"
                )

            accepted += 1

        _AEGIS_THREAT_DATASET_STATUS = {
            "status": "LOADED",
            "engine": "AEGIS NASM x86-64 Naive Bayes log-space statistical model",
            "dataset": "UCI Phishing Websites",
            "dataset_id": "uci-phishing-websites-327",
            "training_records": accepted,
            "capacity": 4096,
            "binary_bytes": len(raw)
        }

        print(
            f"AEGIS UCI DATASET LOADED: {accepted} records",
            flush=True
        )

    except Exception as exc:
        _AEGIS_THREAT_DATASET_STATUS = {
            "status": "LOAD_FAILED",
            "engine": "AEGIS NASM x86-64",
            "dataset": "UCI Phishing Websites",
            "dataset_id": "uci-phishing-websites-327",
            "training_records": accepted,
            "capacity": 4096,
            "error": str(exc)[:500]
        }

        print(
            "AEGIS THREAT DATASET LOAD FAILED:",
            repr(exc),
            flush=True
        )


@app.get("/api/threat-intelligence/status")
async def aegis_threat_intelligence_status():
    details = dict(_AEGIS_THREAT_DATASET_STATUS)
    loaded = details.get("status") == "LOADED"

    return {
        "success": loaded,
        "status": "READY" if loaded else details.get("status", "NOT_LOADED"),
        "dataset": details.get("dataset_id"),
        "training_records_loaded": details.get("training_records", 0),
        "engine": details.get("engine", "AEGIS NASM x86-64"),
        "threat_intelligence": details
    }

# END AEGIS CLOUD UCI DATASET LOADER
class AIAnalysisRequest(BaseModel):
    input_type: str = Field(min_length=1, max_length=32)
    data: str | dict
    language: str = Field(default="eng+tur", max_length=20)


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


@app.post("/api/ai/analyze")
async def ai_analyze(payload: AIAnalysisRequest):
    from core.aegis_controller import get_controller

    kind = payload.input_type.strip().lower()
    if kind not in ("url", "text", "network_packet"):
        raise HTTPException(
            400,
            "Desteklenen tipler: url, text, network_packet"
        )

    if kind == "url":
        if isinstance(payload.data, dict):
            url_value = payload.data.get("url")
            uci_features = payload.data.get("uci_features")

            if not isinstance(url_value, str) or not url_value.strip():
                raise HTTPException(400, "UCI analizi i?in ge?erli url alan? gereklidir.")

            if not isinstance(uci_features, list) or len(uci_features) != 30:
                raise HTTPException(400, "UCI analizi i?in tam 30 ?zellik gereklidir.")

            if any(type(value) is not int or value not in (0, 1, 2) for value in uci_features):
                raise HTTPException(400, "UCI ?zellikleri yaln?zca 0, 1 veya 2 olabilir.")

        elif not isinstance(payload.data, str):
            raise HTTPException(400, "URL verisi metin veya UCI ?zelliklerini i?eren JSON olmal?d?r.")

    elif kind == "text" and not isinstance(payload.data, str):
        raise HTTPException(400, "Metin analizi metin veri gerektirir.")

    if kind == "network_packet" and not isinstance(payload.data, dict):
        raise HTTPException(400, "network_packet i?in JSON nesnesi gereklidir.")

    try:
        controller = get_controller()

        if kind == "url":
            url_to_check = (
                payload.data.get("url")
                if isinstance(payload.data, dict)
                else payload.data
            )
            try:
                policy = controller.human_approval.inspect_url(url_to_check)
            except ValueError:
                policy = {"status": "NOT_LISTED"}

            if policy["status"] in ("BLOCKED", "QUARANTINED"):
                return {
                    "success": True,
                    "result": {
                        "status": "AEGIS_POLICY_" + policy["status"],
                        "security_verdict": policy["status"],
                        "url_policy": policy,
                        "analysis_executed": False,
                        "message": "URL AEGIS uygulama politikas?nca i?leme al?nmad?."
                    }
                }

        result = controller.ai_route_and_execute(
            input_type=kind,
            data=payload.data,
            language=payload.language
        )
        return {"success": True, "result": result}

    except ValueError as exc:
        raise HTTPException(400, str(exc))
    except Exception as exc:
        print("AEGIS AI ANALYSIS ERROR:", repr(exc), flush=True)
        raise HTTPException(500, f"AI_ANALYSIS_DEBUG: {type(exc).__name__}: {exc}")



# AEGIS_HUMAN_APPROVAL_API_V1
def _require_approval_token(token: str):
    if not TOKEN:
        raise HTTPException(503, "AEGIS_INGEST_TOKEN is not configured")
    if not token or not hmac.compare_digest(token, TOKEN):
        raise HTTPException(401, "Invalid or missing AEGIS token")



@app.post("/api/human-approval/test-request")
async def human_approval_test_request(
    x_aegis_token: str = Header(default="", alias="X-AEGIS-Token")
):
    _require_approval_token(x_aegis_token)
    from core.aegis_controller import get_controller

    gate = get_controller().human_approval
    record = gate.request_approval(
        action="QUARANTINE",
        target="https://aegis-approval-test.example/",
        reason="Dashboard-created test request. No security action is executed.",
        risk_level="REVIEW",
        evidence={
            "source": "HUMAN_APPROVAL_CENTER",
            "test_request": True,
            "security_action_executed": False
        }
    )
    return {"success": True, "record": record}


@app.get("/api/human-approval/status")
async def human_approval_status(
    x_aegis_token: str = Header(default="", alias="X-AEGIS-Token")
):
    _require_approval_token(x_aegis_token)
    from core.aegis_controller import get_controller

    gate = get_controller().human_approval
    return {
        "success": True,
        "storage": "IN_MEMORY",
        "pending": gate.get_pending(),
        "audit": gate.get_audit_log()[-100:],
    }


@app.post("/api/human-approval/resolve")
async def human_approval_resolve(
    request: Request,
    x_aegis_token: str = Header(default="", alias="X-AEGIS-Token")
):
    _require_approval_token(x_aegis_token)

    try:
        payload = await request.json()
    except Exception:
        raise HTTPException(400, "Valid JSON body required")

    if not isinstance(payload, dict):
        raise HTTPException(400, "JSON object required")

    approval_id = payload.get("approval_id")
    decision = payload.get("decision")
    comment = payload.get("comment", "")

    if not isinstance(approval_id, str) or not approval_id.strip():
        raise HTTPException(400, "approval_id is required")
    if not isinstance(decision, str) or decision.upper() not in {"APPROVE", "REJECT"}:
        raise HTTPException(400, "decision must be APPROVE or REJECT")
    if not isinstance(comment, str) or len(comment) > 500:
        raise HTTPException(400, "comment must be text up to 500 characters")

    from core.aegis_controller import get_controller
    gate = get_controller().human_approval

    try:
        record = gate.resolve(
            approval_id=approval_id,
            decision=decision,
            reviewer="TOKEN_AUTHENTICATED_OPERATOR",
            comment=comment.strip(),
        )
    except KeyError:
        raise HTTPException(404, "Approval request not found")
    except TimeoutError:
        raise HTTPException(410, "Approval request expired")
    except ValueError as exc:
        raise HTTPException(409, str(exc))

    action_result = None
    if record["status"] == "APPROVED":
        action_result = gate.execute_approved_action(approval_id)

    return {
        "success": True,
        "record": record,
        "action_result": action_result,
        "note": "Decision and AEGIS application URL policy action processed."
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
            "risk_score": risk_score if isinstance(risk_score, int) and 0 <= risk_score <= 100 else None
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




# UCI_PHISHING_API_V1
import threading

_UCI_PHISHING_BRIDGE = None
_UCI_PHISHING_LOCK = threading.Lock()


class UCIPhishingRequest(BaseModel):
    features: list[int]


def _get_uci_phishing_bridge():
    global _UCI_PHISHING_BRIDGE

    if _UCI_PHISHING_BRIDGE is None:
        with _UCI_PHISHING_LOCK:
            if _UCI_PHISHING_BRIDGE is None:
                try:
                    from .native_uci_bridge import LinuxUCIPhishingBridge
                except ImportError:
                    from native_uci_bridge import LinuxUCIPhishingBridge

                _UCI_PHISHING_BRIDGE = LinuxUCIPhishingBridge()

    return _UCI_PHISHING_BRIDGE


@app.get("/api/uci-phishing/status")
async def uci_phishing_status():
    bridge = await asyncio.to_thread(_get_uci_phishing_bridge)
    status = bridge.status()
    return {"success": status.get("available", False), **status}


@app.post("/api/uci-phishing/analyze")
async def uci_phishing_analyze(payload: UCIPhishingRequest):
    bridge = await asyncio.to_thread(_get_uci_phishing_bridge)

    if not bridge.ready:
        raise HTTPException(
            503,
            "NASM UCI phishing engine is unavailable."
        )

    try:
        result = await asyncio.to_thread(
            bridge.predict, payload.features
        )
        return {
            "success": True,
            "laboratory": "UCI_30_FEATURE_PHISHING",
            "result": result
        }
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(503, str(exc)) from exc




# LOGIC_ADDER_API_V1
import threading as _logic_threading

_LOGIC_BRIDGE = None
_LOGIC_LOCK = _logic_threading.Lock()


class LogicAdderRequest(BaseModel):
    a: int = Field(..., ge=0, le=1)
    b: int = Field(..., ge=0, le=1)


class FullAdderRequest(LogicAdderRequest):
    carry_in: int = Field(..., ge=0, le=1)


def _get_logic_bridge():
    global _LOGIC_BRIDGE
    if _LOGIC_BRIDGE is None:
        with _LOGIC_LOCK:
            if _LOGIC_BRIDGE is None:
                try:
                    from .native_logic_bridge import LinuxLogicBridge
                except ImportError:
                    from native_logic_bridge import LinuxLogicBridge
                _LOGIC_BRIDGE = LinuxLogicBridge()
    return _LOGIC_BRIDGE


@app.get("/api/logic/status")
async def logic_status():
    try:
        bridge = await asyncio.to_thread(_get_logic_bridge)
        return {"success": True, **bridge.status()}
    except Exception as exc:
        return {"success": False, "available": False, "error": str(exc)}


@app.post("/api/logic/half-adder")
async def logic_half_adder(payload: LogicAdderRequest):
    try:
        bridge = await asyncio.to_thread(_get_logic_bridge)
        result = await asyncio.to_thread(
            bridge.half_adder, payload.a, payload.b
        )
        return {"success": True, "laboratory": "HALF_ADDER", "result": result}
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
    except Exception as exc:
        raise HTTPException(503, str(exc)) from exc


@app.post("/api/logic/full-adder")
async def logic_full_adder(payload: FullAdderRequest):
    try:
        bridge = await asyncio.to_thread(_get_logic_bridge)
        result = await asyncio.to_thread(
            bridge.full_adder, payload.a, payload.b, payload.carry_in
        )
        return {"success": True, "laboratory": "FULL_ADDER", "result": result}
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
    except Exception as exc:
        raise HTTPException(503, str(exc)) from exc




# AEGIS NASM DATABUS API
@app.get("/api/databus/status")
def databus_status():
    try:
        from cloud.native_databus_bridge import NativeDataBus
        NativeDataBus()
        return {"success": True, "available": True, "engine": "NASM x86-64 ELF64"}
    except Exception as exc:
        return {"success": False, "available": False, "error": str(exc)}


@app.post("/api/databus/pack")
def databus_pack(payload: dict):
    try:
        from cloud.native_databus_bridge import NativeDataBus
        bridge = NativeDataBus()
        return {"success": True, "laboratory": "NASM_DATABUS_PACK", "result": bridge.pack(
            payload.get("data"), payload.get("control")
        )}
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
    except Exception as exc:
        raise HTTPException(503, str(exc)) from exc


@app.post("/api/databus/select")
def databus_select(payload: dict):
    try:
        from cloud.native_databus_bridge import NativeDataBus
        bridge = NativeDataBus()
        return {"success": True, "laboratory": "NASM_MUX_DATABUS", "result": bridge.select_bus(
            payload.get("candidates"), payload.get("selector")
        )}
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from exc
    except Exception as exc:
        raise HTTPException(503, str(exc)) from exc

@app.get("/labs")
async def cloud_laboratories():
    labs_file = BASE_DIR / "labs.html"
    if not labs_file.exists():
        raise HTTPException(404, "Laboratories page not found")
    return FileResponse(labs_file)




# AEGIS LIVE THREAT INTELLIGENCE
@app.get("/api/threat-intelligence/live-feed")
async def aegis_live_threat_feed():
    import asyncio
    import urllib.request

    feed_url = "https://openphish.com/feed.txt"

    def fetch_feed():
        request = urllib.request.Request(
            feed_url,
            headers={"User-Agent": "AEGIS-Threat-Intelligence/1.0"}
        )
        with urllib.request.urlopen(request, timeout=12) as response:
            content = response.read(512 * 1024).decode("utf-8", errors="replace")
        return [
            line.strip() for line in content.splitlines()
            if line.strip().startswith(("http://", "https://"))
        ][:5]

    try:
        urls = await asyncio.to_thread(fetch_feed)
    except Exception as exc:
        return {
            "success": False,
            "source": "OpenPhish Community Feed",
            "status": "FEED_UNAVAILABLE",
            "error": str(exc)[:250],
            "analyzed": 0,
            "results": []
        }

    results = []

    for url in urls:
        try:
            analysis = await asyncio.to_thread(
                run_lab, "explainable_ai", {"url": url, "source": "OPENPHISH", "source_verdict": "KNOWN_PHISHING"}
            )
            results.append({
                "url": url,
                "analysis": analysis
            })
        except Exception as exc:
            results.append({
                "url": url,
                "status": "ANALYSIS_ERROR",
                "error": str(exc)[:200]
            })

    return {
        "success": True,
        "source": "OpenPhish Community Feed",
        "engine": "AEGIS NASM x86-64 Statistical Threat Engine",
        "analyzed": len(results),
        "results": results,
        "note": "Live feed snapshot; only the first five feed entries are analyzed."
    }

# AEGIS SMT Optimization Lab
from cloud.smt_api import router as aegis_smt_router
app.include_router(aegis_smt_router)


# AEGIS Metrics Lab
from cloud.metrics_api import router as aegis_metrics_router
app.include_router(aegis_metrics_router)


from cloud.optimization_api import router as aegis_optimization_router
app.include_router(aegis_optimization_router)
