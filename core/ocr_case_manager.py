
import json
import uuid
from pathlib import Path
from datetime import datetime, timezone
from threading import RLock


class OCRCaseManager:

    def __init__(self, storage_path="reports/ocr_cases.json"):
        self.storage_path = Path(storage_path)
        self.storage_path.parent.mkdir(parents=True, exist_ok=True)
        self.lock = RLock()
        self.cases = self._load()

    def _load(self):
        if not self.storage_path.exists():
            return []

        try:
            with self.storage_path.open("r", encoding="utf-8") as file:
                data = json.load(file)

            return data if isinstance(data, list) else []

        except (json.JSONDecodeError, OSError):
            return []

    def _save(self):
        temporary = self.storage_path.with_suffix(".tmp")

        with temporary.open("w", encoding="utf-8") as file:
            json.dump(
                self.cases,
                file,
                ensure_ascii=False,
                indent=4
            )

        temporary.replace(self.storage_path)

    def create_case(self, analysis, source="OCR"):
        threat = analysis.get("threat_analysis", analysis)

        case = {
            "case_id": str(uuid.uuid4()),
            "created_at": datetime.now(timezone.utc).isoformat(),
            "source": source,
            "risk_score": threat.get("risk_score", 0),
            "risk_level": threat.get("risk_level", "UNKNOWN"),
            "findings": threat.get("findings", []),
            "image": analysis.get("image"),
            "status": "OPEN"
        }

        with self.lock:
            self.cases.append(case)
            self._save()

        return dict(case)

    def get_case(self, case_id):
        with self.lock:
            for case in self.cases:
                if case["case_id"] == case_id:
                    return dict(case)

        return None

    def get_all(self, status=None):
        with self.lock:
            result = self.cases

            if status:
                result = [
                    case for case in result
                    if case["status"] == status.upper()
                ]

            return [dict(case) for case in result]

    def update_status(self, case_id, status):
        allowed = {"OPEN", "INVESTIGATING", "RESOLVED", "FALSE_POSITIVE"}

        if status.upper() not in allowed:
            raise ValueError("Geçersiz vaka durumu.")

        with self.lock:
            for case in self.cases:
                if case["case_id"] == case_id:
                    case["status"] = status.upper()
                    self._save()
                    return True

        return False

    def statistics(self):
        with self.lock:
            return {
                "total": len(self.cases),
                "open": sum(c["status"] == "OPEN" for c in self.cases),
                "investigating": sum(
                    c["status"] == "INVESTIGATING" for c in self.cases
                ),
                "resolved": sum(
                    c["status"] == "RESOLVED" for c in self.cases
                ),
                "high_risk": sum(
                    c["risk_level"] == "HIGH" for c in self.cases
                )
            }
