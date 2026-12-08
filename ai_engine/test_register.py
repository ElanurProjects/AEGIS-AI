
from ai_engine.assembly_bridge import analyze_registers

mask = analyze_registers(1600, 1500, 15, 1)

print("REGISTER FEATURE MASK:", bin(mask))
print("REGISTER VALUE:", mask)

print("Large Packet:", bool(mask & 1))
print("High Packet Rate:", bool(mask & 2))
print("Failed Connections:", bool(mask & 4))
print("Unusual Port:", bool(mask & 8))
