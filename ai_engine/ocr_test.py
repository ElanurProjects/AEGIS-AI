
from ai_engine.ocr_intelligence import AegisOCRIntelligence


def main():
    print("=" * 55)
    print("AEGIS OCR INTELLIGENCE TEST")
    print("=" * 55)

    system = AegisOCRIntelligence()

    print("\nENGINE STATUS:")
    print(system.get_status())

    sample_text = """
    WARNING: Your account has been suspended.
    Verify your password immediately.
    Visit http://192.168.1.50/login
    """

    print("\nSAMPLE TEXT ANALYSIS:")

    result = system.analyze_text(sample_text)

    print("Risk score:", result["risk_score"])
    print("Risk level:", result["risk_level"])

    print("\nFINDINGS:")

    for finding in result["findings"]:
        print("-", finding["category"])
        print("  Indicators:", finding["indicators"])

    print("\nOCR IMAGE TEST")
    image_path = input(
        "Test image path (Enter to skip): "
    ).strip().strip('"')

    if image_path:
        try:
            result = system.analyze_image(image_path)

            print("\nEXTRACTED TEXT:")
            print(result["extracted_text"])

            print("\nTHREAT ANALYSIS:")
            print(result["threat_analysis"])

        except Exception as error:
            print("OCR TEST ERROR:", error)

    print("\nTEST COMPLETED.")


if __name__ == "__main__":
    main()
