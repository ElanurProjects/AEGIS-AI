
from ai_engine.vision_engine import AegisVisionEngine

engine = AegisVisionEngine()

tests = {
    "NORMAL": """
        Welcome to Visual Studio Code.
        Open Folder and Start Coding.
    """,

    "POWERSHELL ATTACK": """
        powershell.exe -EncodedCommand
        Invoke-Expression DownloadString
    """,

    "BASE64 OBFUSCATION": """
        FromBase64String
        Invoke-Expression
    """,

    "REMOTE EXECUTION": """
        mshta.exe https://example.com/payload
    """,

    "CREDENTIAL HARVESTING": """
        Sign in to your account.
        Enter your password to verify account.
    """
}

print("\n========== AEGIS ATTACK TESTS ==========\n")

for name, content in tests.items():

    text_result = engine.analyze_text(content)
    code_result = engine.analyze_code_content(content)

    urls = engine.extract_urls(content)

    url_results = []

    for url in urls:
        result = engine.inspect_url(url)

        if result:
            url_results.append(result)

    score, decision, evidence = engine.calculate_risk(
        text_result,
        url_results,
        code_result
    )

    assembly = engine.analyze_with_assembly(
        text_result,
        url_results,
        code_result
    )

    print("=" * 45)
    print("TEST:", name)
    print("RISK:", score)
    print("PYTHON:", decision)
    print("ASSEMBLY:", assembly["decision_name"])
    print("COMMANDS:", code_result["suspicious_commands"])
    print("OBFUSCATION:", code_result["obfuscation_indicators"])
    print("CREDENTIALS:", code_result["credential_harvesting_indicators"])

print("\n========== TESTS COMPLETED ==========")
