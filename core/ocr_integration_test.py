
from core.ocr_security_service import OCRSecurityService
from core.security_logger import SecurityLogger


def test_ocr_integration():

    print("AEGIS OCR INTEGRATION TEST")
    print("=" * 45)

    service = OCRSecurityService()

    result = service.analyze_text(
        "Your account is suspended. "
        "Verify your password immediately. "
        "http://192.168.1.50/login"
    )

    assert isinstance(result, dict)

    print("OCR service: OK")
    print("Risk:", result.get("risk_score"))
    print("Level:", result.get("risk_level"))
    print("Findings:", result.get("findings"))

    logger = SecurityLogger(
        "reports/ocr_integration_test_log.json"
    )

    logger.log_event(
        event_type="OCR_INTEGRATION_TEST",
        severity="WARNING",
        details={
            "source": "OCR_INTELLIGENCE",
            "analysis_source": "OCR_INTELLIGENCE",
            **result
        }
    )

    print("Security logger: OK")
    print("OCR integration test: PASSED")


if __name__ == "__main__":
    test_ocr_integration()
