
from ai_engine.assembly_bridge import run_visual_assembly

tests = [
    {
        "name": "NORMAL",
        "input": (0, 0, 0, 0)
    },
    {
        "name": "PHISHING",
        "input": (1, 0, 0, 0)
    },
    {
        "name": "MULTIPLE THREATS",
        "input": (1, 1, 1, 0)
    },
    {
        "name": "CRITICAL ATTACK",
        "input": (1, 1, 1, 1)
    }
]

print("\n========== AEGIS ASSEMBLY VALIDATION ==========")

for test in tests:
    result = run_visual_assembly(*test["input"])

    print("\nSCENARIO:", test["name"])
    print("INPUT:", test["input"])
    print("FEATURE MASK:", result["feature_mask"])
    print("ASSEMBLY DECISION:", result["decision_name"])

print("\n========== VALIDATION COMPLETED ==========")
