
from ai_engine.vision_engine import AegisVisionEngine

engine = AegisVisionEngine()

test_cases = {
    "Normal C++ ödevi": """
        class Doctor {
        public:
            int salary;
            void calculateSalary();
        };
    """,

    "Şüpheli PowerShell": """
        powershell.exe -EncodedCommand
        Invoke-Expression DownloadString
    """,

    "Base64 komut çözme": """
        FromBase64String
        Invoke-Expression
    """,

    "Şüpheli uzaktan erişim": """
        mshta.exe https://example.com/file
    """
}

for name, content in test_cases.items():

    result = engine.analyze_code_content(content)

    print("\nTEST:", name)
    print("Commands:", result["suspicious_commands"])
    print("Obfuscation:", result["obfuscation_indicators"])
    print(
        "Credential indicators:",
        result["credential_harvesting_indicators"]
    )
