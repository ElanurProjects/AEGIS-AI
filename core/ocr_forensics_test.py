
from pathlib import Path

from core.ocr_evidence_store import OCREvidenceStore
from core.ocr_report_generator import OCRReportGenerator
from ai_engine.ocr_batch_analyzer import OCRBatchAnalyzer


def main():
    print("AEGIS OCR FORENSICS TEST")
    print("=" * 45)

    evidence = OCREvidenceStore()
    reports = OCRReportGenerator()

    test_file = Path("reports/ocr_test_sample.txt")
    test_file.parent.mkdir(parents=True, exist_ok=True)
    test_file.write_text("AEGIS OCR EVIDENCE TEST", encoding="utf-8")

    record = evidence.register(test_file)
    print("Evidence SHA256:", record["sha256"])

    verification = evidence.verify(test_file)
    print("Evidence verification:", verification)

    sample_analysis = {
        "image": "sample.png",
        "extracted_text": "AEGIS OCR test",
        "ocr_confidence": 95.5,
        "threat_analysis": {
            "risk_score": 0,
            "risk_level": "LOW",
            "findings": []
        }
    }

    report = reports.generate(sample_analysis)
    print("Report:", report)

    batch = OCRBatchAnalyzer()
    print("Batch analyzer ready:", batch.SUPPORTED_FORMATS)

    print("\nFORENSICS TEST COMPLETED")


if __name__ == "__main__":
    main()
