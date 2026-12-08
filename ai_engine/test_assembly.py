
from ai_engine.assembly_bridge import get_assembly_risk

tests = [
    (500, 100, 0, 0),
    (1600, 1500, 15, 1),
    (1500, 500, 0, 1),
]

for packet_size, packet_rate, failed, unusual in tests:
    risk = get_assembly_risk(
        packet_size, packet_rate, failed, unusual
    )
    print(f"Assembly Risk Score: {risk}/100")
