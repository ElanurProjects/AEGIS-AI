
from ai_engine.assembly_bridge import (
    get_assembly_risk,
    execute_alu,
    analyze_registers,
    get_control_decision,
    run_assembly_pipeline
)

print("\n========== AEGIS AI SYSTEM TEST ==========\n")

# 1. ALU TESTİ
print("1. ALU TEST")
print("AND:", execute_alu(12, 10, 0))
print("OR :", execute_alu(12, 10, 1))
print("XOR:", execute_alu(12, 10, 2))
print("NOT:", execute_alu(12, 10, 3))

# 2. REGISTER / FEATURE MASK TESTİ
print("\n2. REGISTER TEST")
mask = analyze_registers(1600, 1500, 15, 1)
print("Feature Mask:", bin(mask))
print("Register Input: RCX, RDX, R8, R9")

# 3. CONTROL UNIT TESTİ
print("\n3. CONTROL UNIT TEST")
decision = get_control_decision(mask)

labels = {
    0: "NORMAL",
    1: "WARNING",
    2: "CRITICAL"
}

print("Decision:", labels.get(decision, "UNKNOWN"))

# 4. ASSEMBLY RISK TESTİ
print("\n4. ASSEMBLY RISK TEST")
risk = get_assembly_risk(1600, 1500, 15, 1)
print("Risk Score:", risk, "/ 100")

# 5. INTEGRATED PIPELINE TEST
print("\n5. INTEGRATED PIPELINE TEST")

scenarios = [
    ("Normal Traffic", 500, 100, 0, 0),
    ("Suspicious Traffic", 1600, 100, 0, 0),
    ("High Risk Traffic", 1600, 1500, 15, 1)
]

for name, size, rate, failed, port in scenarios:
    result = run_assembly_pipeline(size, rate, failed, port)

    feature_mask = result["feature_mask"]
    decision = result["decision"]

    print("\nScenario:", name)
    print("Feature Mask:", bin(feature_mask))
    print("Control Decision:", labels.get(decision, "UNKNOWN"))

print("\n========== ALL TESTS COMPLETED ==========")
