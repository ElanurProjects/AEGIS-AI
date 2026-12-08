
from ai_engine.ocr_sensitive_data import OCRSensitiveDataDetector
from core.ocr_case_manager import OCRCaseManager


def main():
    print("AEGIS OCR ADVANCED TEST")
    print("=" * 45)

    detector = OCRSensitiveDataDetector()

    sample = """
    Contact: security@example.com
    Server: 192.168.1.25
    API_KEY=ABCD123456789XYZ
    """

    result = detector.detect(sample)

    print("\nSENSITIVE DATA:")
    for finding in result["findings"]:
        print(finding["category"], finding["count"])

    print("\nREDACTED TEXT:")
    print(detector.redact(sample))

    manager = OCRCaseManager()

    test_analysis = {
        "image": "test_image.png",
        "threat_analysis": {
            "risk_score": 60,
            "risk_level": "HIGH",
            "findings": result["findings"]
        }
    }

    case = manager.create_case(test_analysis)

    print("\nCASE CREATED:")
    print(case["case_id"])
    print("Statistics:", manager.statistics())

    print("\nTEST COMPLETED")


if __name__ == "__main__":
    main()
