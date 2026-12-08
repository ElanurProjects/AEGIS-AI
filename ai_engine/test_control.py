
from ai_engine.assembly_bridge import get_control_decision

tests = [0, 1, 3, 7, 15]

for mask in tests:
    decision = get_control_decision(mask)

    if decision == 0:
        status = "NORMAL"
    elif decision == 1:
        status = "WARNING"
    else:
        status = "CRITICAL"

    print(f"Mask: {mask:04b} | Decision: {status}")
