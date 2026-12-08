
import json

from pathlib import Path
from datetime import datetime, timezone


class OCRReportGenerator:

    def __init__(self, output_directory="reports/ocr"):
        self.output_directory = Path(output_directory)
        self.output_directory.mkdir(parents=True, exist_ok=True)

    def generate(self, analysis, filename=None):
        threat = analysis.get("threat_analysis", analysis)

        report = {
            "report_type": "AEGIS OCR SECURITY REPORT",
            "generated_at": datetime.now(timezone.utc).isoformat(),
            "image": analysis.get("image"),
            "ocr_confidence": analysis.get("ocr_confidence"),
            "extracted_text": analysis.get("extracted_text", ""),
            "risk_score": threat.get("risk_score", 0),
            "risk_level": threat.get("risk_level", "UNKNOWN"),
            "findings": threat.get("findings", [])
        }

        if not filename:
            filename = datetime.now(timezone.utc).strftime(
                "ocr_report_%Y%m%d_%H%M%S"
            )

        json_path = self.output_directory / f"{filename}.json"
        text_path = self.output_directory / f"{filename}.txt"

        with json_path.open("w", encoding="utf-8") as file:
            json.dump(report, file, ensure_ascii=False, indent=4)

        with text_path.open("w", encoding="utf-8") as file:
            file.write(report["report_type"] + "\n")
            file.write("=" * 55 + "\n")
            file.write(f"Generated: {report['generated_at']}\n")
            file.write(f"Image: {report['image']}\n")
            file.write(f"Risk: {report['risk_level']}\n")
            file.write(f"Score: {report['risk_score']}/100\n\n")
            file.write("EXTRACTED TEXT\n")
            file.write("-" * 55 + "\n")
            file.write(report["extracted_text"] + "\n\n")
            file.write("FINDINGS\n")
            file.write("-" * 55 + "\n")

            for finding in report["findings"]:
                file.write(
                    f"{finding.get('category')}: "
                    f"{finding.get('indicators')}\n"
                )

        return {
            "success": True,
            "json_path": str(json_path),
            "text_path": str(text_path)
        }
