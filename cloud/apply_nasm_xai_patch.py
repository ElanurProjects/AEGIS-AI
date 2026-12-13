from pathlib import Path

root = Path(r"C:\Users\Honor\PycharmProjects\PythonProject1")
lab_path = root / "cloud" / "lab_engine.py"
server_path = root / "cloud" / "server.py"

lab = lab_path.read_text(encoding="utf-8")

start = lab.index("def explainable_ai(payload):")
end = lab.index("\n\ndef assembly(", start)

new_function = '''def explainable_ai(payload):
    """
    NASM statistical threat engine is the decision source.
    Evidence scoring is retained only as an explanation aid.
    """
    evidence = payload.get("evidence", {})
    if not isinstance(evidence, dict):
        raise ValueError("evidence must be a JSON object")

    data = dict(payload)
    data.update(evidence)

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

    native_model = analyze_native_threat(data.get("feature_mask"))
    native_status = native_model.get("status")
    native_decision = (
        native_model.get("decision")
        if native_status == "EXECUTED"
        else "UNKNOWN"
    )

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

    model_type = (
        "NASM x86-64 Naive Bayes log-space statistical model"
        if native_status == "EXECUTED"
        else "NASM statistical model unavailable or insufficient"
    )

    return {
        "engine": "AEGIS Explainable Threat Analysis Engine",
        "model_type": model_type,
        "statistical_model": native_model,
        "decision": native_decision,
        "risk_level": level,
        "risk_score": (
            round(int(probability_bp) / 100)
            if probability_bp is not None
            and native_decision in ("BENIGN", "MALICIOUS")
            else None
        ),
        "evidence_score": evidence_score,
        "evidence_score_note": (
            "Explanatory indicator score only; not the NASM model probability."
        ),
        "evidence_count": len(findings),
        "findings": findings,
        "explanation": (
            "The classification comes from the NASM statistical engine. "
            "The listed evidence indicators are supplementary explanations."
            if native_decision != "UNKNOWN"
            else
            "The NASM engine did not produce a supported classification. "
            "Evidence indicators are shown separately and are not substituted "
            "for a statistical model decision."
        ),
        "recommendation": recommendation
    }
'''

lab = lab[:start] + new_function + lab[end:]

old_check = '"explainable_ai": xai["risk_score"] == 50,'
new_check = (
    '"explainable_ai": '
    'xai["evidence_score"] == 50 and xai["risk_level"] == "UNKNOWN",'
)

if old_check not in lab:
    raise SystemExit("Expected self-test assertion not found; lab file unchanged.")

lab = lab.replace(old_check, new_check, 1)
lab_path.write_text(lab, encoding="utf-8")

server = server_path.read_text(encoding="utf-8")

if '"/api/threat-intelligence/training-record"' in server:
    raise SystemExit("Training endpoint already exists; refusing duplicate insertion.")

anchor = '@app.get("/api/labs")'
if anchor not in server:
    raise SystemExit("Lab API insertion point not found; server file unchanged.")

route = '''@app.post("/api/threat-intelligence/training-record")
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


'''

server = server.replace(anchor, route + anchor, 1)
server_path.write_text(server, encoding="utf-8")

print("PATCH_APPLIED")
print("NASM-backed Explainable AI:", "updated")
print("Token-protected training endpoint:", "added")
print("Self-test expectation:", "updated")
