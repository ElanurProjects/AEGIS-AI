from typing import Any

REGISTERS = {f"R{i}": 0 for i in range(16)}
REGISTERS.update({"RAX": 0, "RBX": 0, "RCX": 0, "RDX": 0})
MEMORY = {}
MAX_ADDRESS = 65535

def cpu(op="ADD", a=10, b=5):
    op = op.upper()
    a, b = int(a), int(b)
    if op == "ADD": result = a + b
    elif op == "SUB": result = a - b
    elif op == "MUL": result = a * b
    elif op == "AND": result = a & b
    elif op == "OR": result = a | b
    elif op == "XOR": result = a ^ b
    elif op == "SHL": result = a << max(0, min(b, 63))
    elif op == "SHR": result = a >> max(0, min(b, 63))
    elif op == "CMP": result = a - b
    else: raise ValueError("Unsupported CPU instruction")
    result &= (1 << 64) - 1
    return {"architecture":"x86-64","instruction":op,"input":{"A":a,"B":b},
            "result":result,"registers":{"RAX":result},
            "flags":{"ZF":int(result == 0),"SF":int(bool(result & (1<<63))),
                     "CF":int((a+b) > (1<<64)-1) if op=="ADD" else 0}}

def memory(action="write", address=0, value=42):
    address, value = int(address), int(value)
    if not 0 <= address <= MAX_ADDRESS:
        raise ValueError("Address out of range (0-65535)")
    if action == "write":
        MEMORY[address] = value & 255
        result = MEMORY[address]
    elif action == "read":
        result = MEMORY.get(address, 0)
    else:
        raise ValueError("Action must be read or write")
    return {"action":action,"address":address,"value":result,
            "memory_cells_used":len(MEMORY),"capacity":MAX_ADDRESS+1}

def logic(operation="AND", a=1, b=1):
    operation = operation.upper()
    a, b = int(bool(a)), int(bool(b))
    ops = {"AND":a & b,"OR":a | b,"XOR":a ^ b,
           "NAND":1-(a & b),"NOR":1-(a | b),
           "NOT":1-a,"XNOR":1-(a ^ b)}
    if operation not in ops: raise ValueError("Unsupported logic gate")
    return {"gate":operation,"A":a,"B":b,"output":ops[operation]}

def pipeline(instructions=None):
    instructions = instructions or ["ADD","SUB","AND","OR"]
    if len(instructions) > 32: raise ValueError("Maximum 32 instructions")
    rows=[]
    for i, instruction in enumerate(instructions):
        rows.append({"instruction":str(instruction)[:20],"IF":i+1,
                     "ID":i+2,"EX":i+3,"MEM":i+4,"WB":i+5})
    return {"stages":["IF","ID","EX","MEM","WB"],"instructions":rows,
            "instruction_count":len(rows),"cycles":len(rows)+4,
            "model":"5-stage educational pipeline"}

def gpu(values=None):
    values = values if values is not None else list(range(1,17))
    if len(values)>1024: raise ValueError("Maximum 1024 values")
    nums=[float(x) for x in values]
    return {"engine":"Cloud parallel compute simulator","items":len(nums),
            "squares":[x*x for x in nums],
            "sum":sum(nums),"average":sum(nums)/len(nums) if nums else 0}

def run_lab(name, payload):
    name=name.lower().replace("-","_").replace(" ","_")
    if name in ("cpu","cpu_architecture"):
        return cpu(payload.get("instruction","ADD"),payload.get("a",10),payload.get("b",5))
    if name in ("memory","memory_hierarchy"):
        return memory(payload.get("action","write"),payload.get("address",0),payload.get("value",42))
    if name in ("digital_logic","logic"):
        return logic(payload.get("operation","AND"),payload.get("a",1),payload.get("b",1))
    if name in ("pipeline","pipeline_bus","bus"):
        return pipeline(payload.get("instructions"))
    if name in ("gpu","gpu_compute"):
        return gpu(payload.get("values"))
    if name in ("nasm","assembly","nasm_assembly"):
        source=str(payload.get("source","")).upper()
        allowed={"MOV","ADD","SUB","INC","DEC","AND","OR","XOR","CMP"}
        lines=[x.strip() for x in source.splitlines() if x.strip()]
        if len(lines)>32: raise ValueError("Maximum 32 assembly instructions")
        registers={"RAX":0,"RBX":0,"RCX":0,"RDX":0}
        trace=[]
        for line in lines:
            parts=line.replace(","," ").split()
            op=parts[0]
            if op not in allowed: raise ValueError("Instruction not allowed: "+op)
            if op in ("INC","DEC") and len(parts)==2:
                reg=parts[1]
                if reg not in registers: raise ValueError("Unsupported register")
                registers[reg]+=1 if op=="INC" else -1
            elif len(parts)==3 and parts[1] in registers:
                reg=parts[1]
                try: value=int(parts[2],0)
                except ValueError:
                    if parts[2] not in registers: raise ValueError("Invalid operand")
                    value=registers[parts[2]]
                if op=="MOV": registers[reg]=value
                elif op=="ADD": registers[reg]+=value
                elif op=="SUB": registers[reg]-=value
                elif op=="AND": registers[reg]&=value
                elif op=="OR": registers[reg]|=value
                elif op=="XOR": registers[reg]^=value
                elif op=="CMP": pass
            else: raise ValueError("Invalid instruction format: "+line)
            trace.append({"instruction":line,"registers":dict(registers)})
        return {"engine":"AEGIS bounded x86-64 instruction simulator",
                "instruction_count":len(trace),"trace":trace,"registers":registers,
                "note":"This is a safe instruction simulator, not native NASM execution."}
    if name in ("self_test","system_self_test"):
        checks={"cpu":cpu()["result"]==15,
                "memory":memory("write",65535,123)["value"]==123,
                "logic":logic("XOR",1,1)["output"]==0,
                "pipeline":pipeline()["cycles"]==8,
                "gpu":gpu([2,3])["sum"]==5}
        return {"checks":checks,"passed":sum(checks.values()),"total":len(checks),
                "status":"PASS" if all(checks.values()) else "FAIL"}
    if name in ("benchmark","benchmark_lab"):
        import time
        start=time.perf_counter()
        result=0
        for i in range(100000): result += i*i
        return {"iterations":100000,"result":result,
                "elapsed_ms":round((time.perf_counter()-start)*1000,3)}
    if name in ("ocr","ocr_intelligence","explainable_ai"):
        raise ValueError("OCR requires an uploaded image; Explainable AI requires analysis evidence. These endpoints are not enabled yet.")
    raise ValueError("Unknown laboratory")
