from cloud.native_threat import analyze_native_threat
from typing import Any
import time

REGISTERS = {f"R{i}": 0 for i in range(16)}
REGISTERS.update({"RAX": 0, "RBX": 0, "RCX": 0, "RDX": 0})
MEMORY = {}
MAX_ADDRESS = 65535


def cpu(op="ADD", a=10, b=5):
    op = str(op).upper()
    a, b = int(a), int(b)
    if op == "ADD": result = a + b
    elif op == "SUB": result = a - b
    elif op == "MUL": result = a * b
    elif op == "AND": result = a & b
    elif op == "OR": result = a | b
    elif op == "XOR": result = a ^ b
    elif op == "SHL": result = a << max(0, min(b, 63))
    elif op == "SHR": result = a >> max(0, min(b, 63))
    elif op == "CMP": result = a - b
    else: raise ValueError("Unsupported CPU instruction")

    result &= (1 << 64) - 1
    return {
        "architecture": "x86-64",
        "instruction": op,
        "input": {"A": a, "B": b},
        "result": result,
        "registers": {"RAX": result},
        "flags": {
            "ZF": int(result == 0),
            "SF": int(bool(result & (1 << 63))),
            "CF": int((a + b) > (1 << 64) - 1) if op == "ADD" else 0
        }
    }


def memory(action="write", address=0, value=42):
    address, value = int(address), int(value)
    if not 0 <= address <= MAX_ADDRESS:
        raise ValueError("Address out of range (0-65535)")
    if action == "write":
        MEMORY[address] = value & 255
        result = MEMORY[address]
    elif action == "read":
        result = MEMORY.get(address, 0)
    else:
        raise ValueError("Action must be read or write")
    return {
        "action": action, "address": address, "value": result,
        "memory_cells_used": len(MEMORY), "capacity": MAX_ADDRESS + 1
    }


def logic(operation="AND", a=1, b=1):
    operation = str(operation).upper()
    a, b = int(bool(a)), int(bool(b))
    ops = {
        "AND": a & b, "OR": a | b, "XOR": a ^ b,
        "NAND": 1 - (a & b), "NOR": 1 - (a | b),
        "NOT": 1 - a, "XNOR": 1 - (a ^ b)
    }
    if operation not in ops:
        raise ValueError("Unsupported logic gate")
    return {"gate": operation, "A": a, "B": b, "output": ops[operation]}


def pipeline(instructions=None):
    instructions = instructions or ["ADD", "SUB", "AND", "OR"]
    if not isinstance(instructions, list) or len(instructions) > 32:
        raise ValueError("Maximum 32 pipeline instructions")
    rows = []
    for i, instruction in enumerate(instructions):
        rows.append({
            "instruction": str(instruction)[:20],
            "IF": i + 1, "ID": i + 2, "EX": i + 3,
            "MEM": i + 4, "WB": i + 5
        })
    return {
        "stages": ["IF", "ID", "EX", "MEM", "WB"],
        "instructions": rows,
        "instruction_count": len(rows),
        "cycles": len(rows) + 4,
        "model": "5-stage educational pipeline"
    }


def gpu(values=None):
    values = values if values is not None else list(range(1, 17))
    if not isinstance(values, list) or len(values) > 1024:
        raise ValueError("Maximum 1024 values")
    nums = [float(x) for x in values]
    return {
        "engine": "AEGIS cloud parallel compute simulator",
        "items": len(nums),
        "squares": [x * x for x in nums],
        "sum": sum(nums),
        "average": sum(nums) / len(nums) if nums else 0,
        "hardware": "Software simulation; not a physical GPU"
    }



def extract_live_url_features(raw_url):
    """Extract URL features and distinguish complete from incomplete RDAP data."""
    import ipaddress
    import json
    import time
    import urllib.request
    import urllib.error
    from urllib.parse import urlsplit
    from datetime import datetime, timezone

    if not isinstance(raw_url, str) or len(raw_url) > 2048:
        return {"status": "INVALID_URL", "feature_mask": None}

    try:
        parsed = urlsplit(raw_url.strip())
        if parsed.scheme.lower() not in ("http", "https"):
            raise ValueError("Only HTTP and HTTPS URLs are accepted")
        if not parsed.hostname or parsed.username or parsed.password:
            raise ValueError("Invalid URL host or credentials")

        host = parsed.hostname.encode("idna").decode("ascii").lower().rstrip(".")
        try:
            ipaddress.ip_address(host)
            is_ip = True
        except ValueError:
            is_ip = False

        shorteners = {
            "bit.ly", "tinyurl.com", "t.co", "goo.gl", "ow.ly",
            "is.gd", "buff.ly", "cutt.ly", "shorturl.at",
            "rebrand.ly", "lnkd.in"
        }

        shortener = any(
            host == item or host.endswith("." + item)
            for item in shorteners
        )

        after_scheme = raw_url.strip().split("://", 1)[1]
        labels = host.split(".")
        features = {
            "having_ip_address": is_ip,
            "shortining_service": shortener,
            "having_at_symbol": "@" in raw_url,
            "double_slash_redirecting": "//" in after_scheme,
            "prefix_suffix": any("-" in label for label in labels[:-1]),
            "having_sub_domain": len(labels) > 2
        }

        mask = 0
        bit_names = [
            "having_ip_address",
            "shortining_service",
            "having_at_symbol",
            "double_slash_redirecting",
            "prefix_suffix",
            "having_sub_domain"
        ]

        for bit, name in enumerate(bit_names):
            if features[name]:
                mask |= 1 << bit

        if is_ip:
            return {
                "status": "PARTIAL",
                "feature_mask": mask,
                "features": features,
                "registration_feature": "UNKNOWN",
                "classification_quality": "PROVISIONAL",
                "message": "IP address has no domain RDAP registration period."
            }

        request_url = "https://rdap.org/domain/" + host
        rdap = None
        rdap_error = None

        for attempt in range(3):
            try:
                req = urllib.request.Request(
                    request_url,
                    headers={
                        "Accept": "application/rdap+json",
                        "User-Agent": "AEGIS-Threat-Intelligence/1.0"
                    }
                )
                with urllib.request.urlopen(req, timeout=8) as response:
                    body = response.read(1024 * 1024)
                rdap = json.loads(body.decode("utf-8"))
                break
            except urllib.error.HTTPError as exc:
                rdap_error = "RDAP HTTP " + str(exc.code)
                if exc.code == 429 or 500 <= exc.code <= 599:
                    time.sleep(attempt + 1)
                    continue
                break
            except Exception as exc:
                rdap_error = str(exc)[:200]
                time.sleep(attempt + 1)

        registration = None
        expiration = None

        if isinstance(rdap, dict):
            for event in rdap.get("events", []):
                action = str(event.get("eventAction", "")).lower()
                value = event.get("eventDate")
                if not value:
                    continue
                try:
                    dt = datetime.fromisoformat(value.replace("Z", "+00:00"))
                    if dt.tzinfo is None:
                        dt = dt.replace(tzinfo=timezone.utc)
                except (TypeError, ValueError):
                    continue

                if action in ("registration", "registered"):
                    registration = dt
                elif action in ("expiration", "expire"):
                    expiration = dt

        if registration is not None and expiration is not None:
            registration_days = (expiration - registration).total_seconds() / 86400
            if registration_days <= 0:
                registration_known = False
            else:
                registration_known = True
                short_registration = registration_days <= 365
                features["domain_registration_length_short"] = short_registration
                if short_registration:
                    mask |= 1 << 6

            if registration_known:
                return {
                    "status": "EXTRACTED",
                    "feature_mask": mask,
                    "features": features,
                    "registration_period_days": round(registration_days, 1),
                    "registration_feature": "KNOWN",
                    "classification_quality": "COMPLETE",
                    "feature_mapping": "UCI phishing feature mapping; bit 7 reserved"
                }

        return {
            "status": "PARTIAL",
            "feature_mask": mask,
            "features": features,
            "registration_feature": "UNKNOWN",
            "classification_quality": "PROVISIONAL",
            "rdap_error": rdap_error or "RDAP registration and expiration dates unavailable",
            "message": "Bit 6 was not inferred; NASM result is provisional."
        }

    except Exception as exc:
        return {
            "status": "FEATURE_EXTRACTION_FAILED",
            "feature_mask": None,
            "error": str(exc)[:250]
        }


def explainable_ai(payload):
    """
    NASM statistical threat engine is the decision source.
    Evidence scoring is retained only as an explanation aid.
    """
    if not isinstance(payload, dict):
        raise ValueError("payload must be a JSON object")

    data = dict(payload)

    for container_key in ("data", "input", "features", "indicators", "evidence"):
        container = payload.get(container_key, {})
        if isinstance(container, dict):
            data.update(container)

    def normalize_bool(value):
        if isinstance(value, str):
            value = value.strip().lower()
            if value in ("true", "1", "yes", "on"):
                return True
            if value in ("false", "0", "no", "off", ""):
                return False
        return bool(value)

    for key in (
        "credential_request", "suspicious_url", "urgency",
        "malware_detected", "phishing_keyword", "unknown_sender",
        "unusual_port", "abnormal_frequency", "unauthorized_access",
        "network_anomaly", "known_benign"
    ):
        if key in data:
            data[key] = normalize_bool(data[key])

    score = 0
    findings = []

    def add(condition, points, code, explanation):
        nonlocal score
        if condition:
            score += points
            findings.append({
                "indicator": code,
                "points": points,
                "reason": explanation
            })

    add(bool(data.get("credential_request")), 25,
        "CREDENTIAL_REQUEST",
        "The content requests credentials or authentication information.")

    add(bool(data.get("suspicious_url")), 25,
        "SUSPICIOUS_URL",
        "A suspicious URL indicator was supplied.")

    add(bool(data.get("urgency")), 10,
        "URGENCY_LANGUAGE",
        "Urgency or pressure language was detected.")

    add(bool(data.get("malware_detected")), 40,
        "MALWARE_INDICATOR",
        "A malware indicator was reported by the input evidence.")

    add(bool(data.get("phishing_keyword")), 20,
        "PHISHING_LANGUAGE",
        "A phishing-related language indicator was supplied.")

    add(bool(data.get("unknown_sender")), 10,
        "UNKNOWN_SENDER",
        "The sender is marked as unknown.")

    try:
        failed_logins = int(data.get("failed_logins", 0))
    except (TypeError, ValueError):
        raise ValueError("failed_logins must be an integer")

    if failed_logins < 0:
        raise ValueError("failed_logins cannot be negative")

    add(failed_logins >= 5, 15,
        "REPEATED_LOGIN_FAILURES",
        f"{failed_logins} failed login attempts were reported.")

    add(bool(data.get("unusual_port")), 15,
        "UNUSUAL_PORT",
        "An unusual network port indicator was supplied.")

    evidence_score = min(100, score)

    # UCI model accepts only its own seven URL features.
    feature_extraction = None
    url_value = data.get("url")

    if isinstance(url_value, str) and url_value.strip():
        feature_extraction = extract_live_url_features(url_value)

        if feature_extraction.get("status") == "EXTRACTED":
            native_model = analyze_native_threat(
                feature_extraction.get("feature_mask")
            )
        else:
            native_model = analyze_native_threat(None)
    else:
        native_model = analyze_native_threat(None)

    if feature_extraction is not None:
        native_model["feature_extraction"] = feature_extraction
        native_model["classification_quality"] = feature_extraction.get(
            "classification_quality", "UNKNOWN"
        )
    native_status = native_model.get("status")
    native_decision = (
        native_model.get("decision")
        if native_status == "EXECUTED"
        else "UNKNOWN"
    )
    model_decision = native_decision

    probability_bp = native_model.get(
        "malicious_probability_basis_points"
    )

    if native_decision == "MALICIOUS":
        level = "HIGH"
        recommendation = (
            "The NASM statistical model classified this record as malicious. "
            "Investigate the indicators and contain affected activity."
        )
    elif native_decision == "BENIGN":
        level = "LOW"
        recommendation = (
            "The NASM statistical model classified this record as benign. "
            "Continue monitoring."
        )
    else:
        level = "UNKNOWN"
        recommendation = (
            "The NASM model could not make a supported classification. "
            "Provide a valid feature mask and ensure both classes have "
            "training records before relying on a model decision."
        )

    source_known_phishing = (
        str(data.get("source", "")).upper() == "OPENPHISH"
        and str(data.get("source_verdict", "")).upper() == "KNOWN_PHISHING"
    )

    model_risk_score = (
        round(int(probability_bp) / 100)
        if probability_bp is not None
        and native_decision in ("BENIGN", "MALICIOUS")
        else None
    )

    if source_known_phishing:
        recommendation = (
            "OpenPhish identifies this URL as a known phishing indicator. "
            "Block access and investigate related activity. The NASM model "
            "decision is retained separately."
        )

    model_type = (
        "NASM x86-64 Naive Bayes log-space statistical model"
        if native_status == "EXECUTED"
        else "NASM statistical model unavailable or insufficient"
    )

    mux_route = _aegis_mux_route_metadata("NETWORK_PACKET")

    return {
        "mux_route": mux_route,
        "analysis_source": "NETWORK_PACKET",
        "engine": "AEGIS Explainable Threat Analysis Engine",
        "model_type": model_type,
        "statistical_model": native_model,
        "classification_quality": (
            feature_extraction.get("classification_quality", "UNKNOWN")
            if feature_extraction is not None
            else native_model.get("classification_quality", "UNKNOWN")
        ),
        "decision": "KNOWN_PHISHING" if source_known_phishing else native_decision,
        "model_decision": model_decision,
        "source_verdict": "KNOWN_PHISHING" if source_known_phishing else data.get("source_verdict"),
        "risk_level": "HIGH" if source_known_phishing else level,
        "risk_score": 100 if source_known_phishing else model_risk_score,
        "model_risk_score": model_risk_score,
        "evidence_score": evidence_score,
        "evidence_score_note": (
            "Explanatory indicator score only; not the NASM model probability."
        ),
        "evidence_count": len(findings),
        "findings": findings,
        "explanation": (
            "OpenPhish lists this URL as a known phishing indicator. "
            "This source verdict is separate from the NASM model output."
            if source_known_phishing
            else (
                "The classification comes from the NASM statistical engine. "
                "The listed evidence indicators are supplementary explanations."
                if native_decision != "UNKNOWN"
                else
                "The NASM engine did not produce a supported classification. "
                "Evidence indicators are shown separately and are not substituted "
                "for a statistical model decision."
            )
        ),
        "recommendation": recommendation
    }


def assembly(source="MOV RAX, 10\nADD RAX, 5"):
    source = str(source).upper()
    allowed = {"MOV", "ADD", "SUB", "INC", "DEC", "AND", "OR", "XOR", "CMP"}
    lines = [x.strip() for x in source.splitlines() if x.strip()]
    if len(lines) > 32:
        raise ValueError("Maximum 32 assembly instructions")

    registers = {"RAX": 0, "RBX": 0, "RCX": 0, "RDX": 0}
    trace = []

    for line in lines:
        parts = line.replace(",", " ").split()
        op = parts[0]
        if op not in allowed:
            raise ValueError("Instruction not allowed: " + op)

        if op in ("INC", "DEC") and len(parts) == 2:
            reg = parts[1]
            if reg not in registers:
                raise ValueError("Unsupported register")
            registers[reg] += 1 if op == "INC" else -1

        elif len(parts) == 3 and parts[1] in registers:
            reg = parts[1]
            try:
                value = int(parts[2], 0)
            except ValueError:
                if parts[2] not in registers:
                    raise ValueError("Invalid operand")
                value = registers[parts[2]]

            if op == "MOV": registers[reg] = value
            elif op == "ADD": registers[reg] += value
            elif op == "SUB": registers[reg] -= value
            elif op == "AND": registers[reg] &= value
            elif op == "OR": registers[reg] |= value
            elif op == "XOR": registers[reg] ^= value
            elif op == "CMP": pass
        else:
            raise ValueError("Invalid instruction format: " + line)

        trace.append({"instruction": line, "registers": dict(registers)})

    return {
        "engine": "AEGIS bounded x86-64 instruction simulator",
        "instruction_count": len(trace),
        "trace": trace,
        "registers": registers,
        "note": "Safe instruction simulator; not native NASM execution."
    }


def run_lab(name, payload):
    name = name.lower().replace("-", "_").replace(" ", "_")

    if name in ("cpu", "cpu_architecture"):
        return cpu(payload.get("instruction", "ADD"),
                   payload.get("a", 10), payload.get("b", 5))

    if name in ("memory", "memory_hierarchy"):
        return memory(payload.get("action", "write"),
                      payload.get("address", 0), payload.get("value", 42))

    if name in ("digital_logic", "logic"):
        return logic(payload.get("operation", "AND"),
                     payload.get("a", 1), payload.get("b", 1))

    if name in ("pipeline", "pipeline_bus", "bus"):
        return pipeline(payload.get("instructions"))

    if name in ("gpu", "gpu_compute"):
        return gpu(payload.get("values"))

    if name in ("nasm", "assembly", "nasm_assembly"):
        return assembly(payload.get("source", ""))

    if name in ("explainable_ai", "explainable", "xai"):
        result = explainable_ai(payload)
        result["lab"] = "explainable_ai"
        return result

    if name in ("self_test", "system_self_test"):
        xai = explainable_ai({
            "evidence": {"credential_request": True, "suspicious_url": True}
        })
        checks = {
            "cpu": cpu()["result"] == 15,
            "memory": memory("write", 65535, 123)["value"] == 123,
            "logic": logic("XOR", 1, 1)["output"] == 0,
            "pipeline": pipeline()["cycles"] == 8,
            "gpu": gpu([2, 3])["sum"] == 5,
            "explainable_ai": xai["evidence_score"] == 50 and xai["risk_level"] == "UNKNOWN",
            "assembly": assembly("MOV RAX, 10\nADD RAX, 5")["registers"]["RAX"] == 15
        }
        return {
            "checks": checks,
            "passed": sum(checks.values()),
            "total": len(checks),
            "status": "PASS" if all(checks.values()) else "FAIL"
        }

    if name in ("benchmark", "benchmark_lab"):
        start = time.perf_counter()
        result = sum(i * i for i in range(100000))
        return {
            "iterations": 100000,
            "result": result,
            "elapsed_ms": round((time.perf_counter() - start) * 1000, 3)
        }

    if name in ("ocr", "ocr_intelligence"):
        raise ValueError("OCR requires an uploaded image. Use /api/ocr/analyze.")

    raise ValueError("Unknown laboratory")


def _aegis_mux_route_metadata(source):
    """Route lab analysis through the native NASM x86-64 MUX."""
    from ai_engine.threat_engine_bridge import ThreatEngineBridge

    engine = ThreatEngineBridge()
    return engine.select_analysis_path(source)

