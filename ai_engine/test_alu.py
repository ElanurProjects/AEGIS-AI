
from ai_engine.assembly_bridge import execute_alu

a = 12
b = 10

print("AND:", execute_alu(a, b, 0))
print("OR:", execute_alu(a, b, 1))
print("XOR:", execute_alu(a, b, 2))
print("NOT:", execute_alu(a, b, 3))
