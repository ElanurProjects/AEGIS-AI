def build_explanation(report):
    """
    Explain Python OCR findings and NASM Assembly indicators.
    Does not invent individual risk contributions or merge scores.
    """

    if not isinstance(report, dict):
        report = {}

    threat = report.get("threat_analysis", report)
    if not isinstance(threat, dict):
        threat = {}

    def as_list(value):
        if value is None:
            return []
        if isinstance(value, (list, tuple)):
            return list(value)
        return [value]

    try:
        risk_score = int(threat.get("risk_score", 0))
    except (TypeError, ValueError):
        risk_score = 0

    risk_score = max(0, min(100, risk_score))
    risk_level = str(threat.get("risk_level", "UNKNOWN")).upper()

    categories = as_list(threat.get("matched_categories", []))
    findings = as_list(threat.get("findings", []))
    urls = as_list(threat.get("detected_urls", []))

    assembly = report.get("assembly", {})
    if not isinstance(assembly, dict):
        assembly = {}

    indicators = assembly.get("input_indicators", {})
    if not isinstance(indicators, dict):
        indicators = {}

    registers = assembly.get("registers", {})
    if not isinstance(registers, dict):
        registers = {}

    input_registers = assembly.get("input_registers", {})
    if not isinstance(input_registers, dict):
        input_registers = {}

    output_registers = assembly.get("output_registers", {})
    if not isinstance(output_registers, dict):
        output_registers = {}

    evidence = []
    for item in categories + findings:
        value = str(item).strip()
        if value and value not in evidence:
            evidence.append(value)

    if urls:
        evidence.append(
            "Detected URL count: " + str(len(urls))
        )

    feature_descriptions = {
        "phishing": "Phishing / credential theft indicator",
        "suspicious_url": "Suspicious URL indicator",
        "qr_risk": "Suspicious QR indicator",
        "metadata_risk": "Suspicious metadata indicator"
    }

    active_indicators = []
    for key, description in feature_descriptions.items():
        if indicators.get(key):
            active_indicators.append(description)

    register_explanations = []
    register_map = [
        ("RCX", "Phishing indicator input"),
        ("RDX", "Suspicious URL indicator input"),
        ("R8", "QR risk indicator input"),
        ("R9", "Metadata risk indicator input"),
        ("RAX", "Assembly packed result"),
        ("R10", "Assembly feature mask")
    ]

    combined_registers = {}
    combined_registers.update(input_registers)
    combined_registers.update(output_registers)
    combined_registers.update(registers)

    for register, description in register_map:
        if register in combined_registers:
            register_explanations.append({
                "register": register,
                "value": combined_registers[register],
                "meaning": description
            })

    assembly_decision = assembly.get(
        "decision_name",
        assembly.get("decision", "UNAVAILABLE")
    )

    if risk_level in ("CRITICAL", "HIGH") or risk_score >= 60:
        recommendation = [
            "Treat the analyzed content as high risk.",
            "Manually verify the source and sender.",
            "Do not open suspicious links or submit credentials.",
            "Isolate the related file or system if malicious activity is confirmed."
        ]
        summary = "High-risk indicators detected by Python OCR analysis."

    elif risk_level == "MEDIUM" or risk_score >= 30:
        recommendation = [
            "Send the content for manual security review.",
            "Verify URLs and requests through an independent trusted channel.",
            "Do not submit sensitive information until verification."
        ]
        summary = "Potentially suspicious indicators require review."

    else:
        recommendation = [
            "No significant threat indicators were identified by the current analysis.",
            "Continue applying normal security precautions."
        ]
        summary = "No significant threat indicators were identified."

    if not assembly.get("executed"):
        assembly_note = "NASM Assembly analysis was unavailable or did not execute."
    elif str(assembly_decision).upper() != risk_level:
        assembly_note = (
            "Python and Assembly decisions are reported separately. "
            "Their rules and thresholds differ; their scores are not merged."
        )
    else:
        assembly_note = (
            "Python and Assembly decisions are shown as independent analysis results."
        )

    return {
        "available": True,
        "summary": summary,
        "python_analysis": {
            "risk_score": risk_score,
            "risk_level": risk_level,
            "categories": [str(x) for x in categories],
            "findings": [str(x) for x in findings],
            "detected_urls": [str(x) for x in urls]
        },
        "evidence": evidence,
        "active_assembly_indicators": active_indicators,
        "assembly_analysis": {
            "executed": bool(assembly.get("executed")),
            "decision": str(assembly_decision),
            "feature_mask": assembly.get("feature_mask"),
            "packed_result": assembly.get("packed_result")
        },
        "register_explanations": register_explanations,
        "decision_reason": (
            "The Python risk score is the analyzer's total heuristic score. "
            "Individual finding weights are not available in this report, "
            "so no per-finding score contributions are fabricated. "
            + assembly_note
        ),
        "recommended_actions": recommendation
    }
