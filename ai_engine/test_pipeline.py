from ai_engine.assembly_bridge import run_assembly_pipeline

scenarios = [
    ("Normal Trafik", 500, 100, 0, 0),
    ("Şüpheli Trafik", 1600, 100, 0, 0),
    ("Yüksek Riskli Saldırı", 1600, 1500, 15, 1)
]

labels = {
    0: "NORMAL",
    1: "WARNING",
    2: "CRITICAL"
}

print("AEGIS AI - ASSEMBLY TEST")
print("------------------------")

for name, size, rate, failed, port in scenarios:
    result = run_assembly_pipeline(size, rate, failed, port)

    print("\nSenaryo:", name)
    print("Register Mask:", bin(result["feature_mask"]))
    print("Control Unit:", labels[result["decision"]])
