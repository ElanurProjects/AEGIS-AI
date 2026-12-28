
from threading import RLock
from datetime import datetime
import traceback


class AegisController:
    """
    AEGIS AI - MASTER CONTROLLER

    CPU, NASM Assembly, Digital Logic, Pipeline, Memory,
    Stack, Heap, Bus, Interrupts, I/O, GPU and Security Lab.
    """

    def __init__(self):
        self.lock = RLock()
        self.events = []
        self.initialized = False
        self.components = {}

        from core.human_approval import HumanApprovalGate
        self.human_approval = HumanApprovalGate()

        from core.security_logger import SecurityLogger
        self.logger = SecurityLogger()

        self._initialize()

    # ==================================================
    # LIVE CONSOLE
    # ==================================================

    def _console(self, module, event, severity="NORMAL", details=None):
        details = details or {}

        if not isinstance(details, dict):
            details = {"message": str(details)}

        details.setdefault("module", module)
        details.setdefault("analysis_source", "LAB")

        try:
            self.logger.log_event(
                event_type=event,
                severity=severity,
                details=details
            )
        except Exception as exc:
            print(f"[AEGIS LOGGER ERROR] {exc}", flush=True)

    # ==================================================
    # INITIALIZATION
    # ==================================================

    def _initialize(self):
        self._console("SYSTEM", "SYSTEM_INITIALIZATION_STARTED")

        try:
            from core.cpu_lab import CPULab
            from core.digital_logic_lab import DigitalLogicLab
            from core.pipeline_lab import PipelineLab
            from core.memory_lab import MemoryLab
            from core.stack_lab import StackLab
            from core.heap_lab import HeapLab
            from core.bus_model import BusModel
            from core.interrupt_controller import InterruptController
            from core.io_controller import IOController
            from core.lab_runtime import LabRuntime
            from core.gpu_compute_lab import GPUComputeLab
            from core.security_lab import SecurityLab

            self._console("MEMORY", "MODULE_INITIALIZING")
            self.components["memory"] = MemoryLab()

            self._console("DIGITAL_LOGIC", "MODULE_INITIALIZING")
            self.components["digital_logic"] = DigitalLogicLab(64)

            self._console("PIPELINE", "MODULE_INITIALIZING")
            self.components["pipeline"] = PipelineLab()

            self._console("BUS", "MODULE_INITIALIZING")
            self.components["bus"] = BusModel()

            self._console("INTERRUPTS", "MODULE_INITIALIZING")
            self.components["interrupts"] = InterruptController()

            self._console("IO", "MODULE_INITIALIZING")
            self.components["io"] = IOController(
                bus=self.components["bus"],
                interrupt_controller=self.components["interrupts"]
            )

            self._console("GPU_COMPUTE", "MODULE_INITIALIZING")
            self.components["gpu_compute"] = GPUComputeLab()

            self._console("CPU", "MODULE_INITIALIZING")
            self.components["cpu"] = CPULab(
                memory=self.components["memory"],
                digital_logic=self.components["digital_logic"]
            )

            # CPU ve controller ayni StackLab nesnesini kullanir.
            self._console("STACK", "MODULE_INITIALIZING")
            cpu_stack = getattr(self.components["cpu"], "stack", None)

            if cpu_stack is None:
                cpu_stack = StackLab(
                    memory=self.components["memory"],
                    stack_start=0x100000,
                    stack_floor=0x80000
                )
                self.components["cpu"].stack = cpu_stack

            self.components["stack"] = cpu_stack

            self._console(
                "STACK",
                "STACK_CONNECTED_TO_CPU",
                details={
                    "shared_memory": True,
                    "shared_stack_instance": True,
                    "RSP": cpu_stack.sp,
                    "RBP": cpu_stack.bp,
                    "stack_start": cpu_stack.stack_start,
                    "stack_floor": cpu_stack.stack_floor
                }
            )

            self._console("HEAP", "MODULE_INITIALIZING")
            self.components["heap"] = HeapLab(
                memory=self.components["memory"],
                heap_start=0x10000,
                heap_limit=0x80000
            )

            self._console(
                "HEAP",
                "HEAP_CONNECTED_TO_MEMORY",
                details={
                    "shared_memory": True,
                    "heap_start": 0x10000,
                    "heap_limit": 0x80000
                }
            )

            # Runtime: controller importu LabRuntime icinden yapilmaz.
            self._console("RUNTIME", "MODULE_INITIALIZING")
            self.components["runtime"] = LabRuntime()

            self.components["runtime"].set_logger(
                self.logger,
                controller=self
            )

            self._console("RUNTIME", "CENTRAL_LOGGER_CONNECTED")

            # SECURITY LAB
            self._console("SECURITY", "MODULE_INITIALIZING")
            self.components["security"] = SecurityLab(
                logger=self.logger
            )

            self._console(
                "SECURITY",
                "SECURITY_LAB_CONNECTED",
                details={
                    "network_intelligence": True,
                    "packet_analyzer": True,
                    "ocr_service": True,
                    "sha256_integrity": True
                }
            )

            # CENTRAL AI CORE + TRAINED NASM UCI MODEL
            self._console("AI_CORE", "MODULE_INITIALIZING")

            from ai_engine.aegis_ai_core import AegisAICore
            from ai_engine.uci_phishing_bridge import UCIPhishingBridge

            self.components["ai_core"] = AegisAICore()

            uci_model = UCIPhishingBridge()
            training_result = uci_model.train_from_file()
            self.components["uci_phishing"] = uci_model

            from ai_engine.aegis_perception_engine import AegisPerceptionEngine
            self.components["perception"] = AegisPerceptionEngine(
                self.components["security"]
            )
            from ai_engine.aegis_feature_intelligence import AegisFeatureIntelligence
            self.components["feature_intelligence"] = AegisFeatureIntelligence()
            from ai_engine.aegis_reasoning_engine import AegisReasoningEngine
            self.components["reasoning"] = AegisReasoningEngine()
            from ai_engine.aegis_decision_engine import AegisDecisionEngine
            self.components["decision_engine"] = AegisDecisionEngine()

            from ai_engine.aegis_execution_feedback import AegisExecutionFeedback
            self.components["execution_feedback"] = AegisExecutionFeedback()



            self._console(
                "AI_CORE",
                "AI_CORE_CONNECTED_TO_NASM_MODEL",
                details=training_result
            )

            self._register_labs()

            self.initialized = True

            self._event("SYSTEM_INITIALIZED", "SUCCESS")

            self._console(
                "SYSTEM",
                "SYSTEM_INITIALIZED",
                details={
                    "message": "All registered components initialized",
                    "component_count": len(self.components)
                }
            )

        except Exception as exc:
            self._console(
                "SYSTEM",
                "SYSTEM_INITIALIZATION_FAILED",
                "CRITICAL",
                {
                    "error": str(exc),
                    "traceback": traceback.format_exc()
                }
            )
            raise

    # ==================================================
    # LAB REGISTRATION
    # ==================================================

    def _register_labs(self):
        runtime = self.components["runtime"]

        for name in (
            "cpu",
            "memory",
            "stack",
            "heap",
            "digital_logic",
            "pipeline",
            "bus",
            "interrupts",
            "io",
            "gpu_compute",
            "security"
        ):
            runtime.register(name, self.components[name])

            self._console(
                "RUNTIME",
                "LAB_REGISTERED",
                details={"lab": name}
            )

    # ==================================================
    # COMPONENT ACCESS
    # ==================================================

    def get_component(self, name):
        name = str(name).strip().lower()

        if name not in self.components:
            raise KeyError(f"Bile?en bulunamad?: {name}")

        self._console(name.upper(), "COMPONENT_ACCESSED")
        return self.components[name]

    # ==================================================
    # MODULE EXECUTION
    # ==================================================

    def run_module(self, name):
        name = str(name).strip().lower()

        aliases = {
            "gpu": "gpu_compute",
            "cpu_gpu": "gpu_compute",
            "cpu/gpu": "gpu_compute",
            "logic": "digital_logic",
            "digital": "digital_logic",
            "interrupt": "interrupts",
            "input_output": "io",
            "ram": "memory",
            "security_lab": "security",
            "cybersecurity": "security"
        }

        name = aliases.get(name, name)

        if name not in self.components:
            raise KeyError(f"AEGIS mod?l? bulunamad?: {name}")

        if name in ("runtime", "stack", "heap", "security"):
            return self.components[name].status()

        self._console(name.upper(), "MODULE_EXECUTION_REQUESTED")

        if name == "gpu_compute":
            return self.execute_lab("gpu_compute", "run_all")

        return self.execute_lab(name)

    # ==================================================
    # ASSEMBLY EXECUTION
    # ==================================================

    def execute_assembly(self, program, max_steps=10000):
        with self.lock:
            self._console("ASSEMBLY", "ASSEMBLY_EXECUTION_STARTED")

            try:
                result = self.components["cpu"].run_program(
                    program,
                    max_steps=max_steps
                )

                self._event(
                    "ASSEMBLY_EXECUTED",
                    "SUCCESS",
                    {
                        "instructions": result["instruction_count"],
                        "cycles": result["cycles"]
                    }
                )

                self._console(
                    "ASSEMBLY",
                    "ASSEMBLY_EXECUTION_COMPLETED",
                    details={
                        "instructions": result["instruction_count"],
                        "cycles": result["cycles"]
                    }
                )
                return result

            except Exception as exc:
                self._console(
                    "ASSEMBLY",
                    "ASSEMBLY_EXECUTION_FAILED",
                    "CRITICAL",
                    {
                        "error": str(exc),
                        "traceback": traceback.format_exc()
                    }
                )
                raise

    # ==================================================
    # DIGITAL LOGIC
    # ==================================================

    def execute_alu(self, operation, a, b=0):
        self._console(
            "ALU",
            "ALU_OPERATION_STARTED",
            details={
                "operation": operation,
                "input_a": a,
                "input_b": b
            }
        )

        result = self.components["digital_logic"].alu(
            operation, a, b
        )

        self._console(
            "ALU",
            "ALU_OPERATION_COMPLETED",
            details={"result": str(result)}
        )
        return result

    def execute_mux(self, inputs, select):
        result = self.components["digital_logic"].mux(inputs, select)

        self._console(
            "MUX",
            "MUX_OPERATION_COMPLETED",
            details={"select": select, "result": str(result)}
        )
        return result

    def execute_decoder(self, value, bits=3):
        result = self.components["digital_logic"].decoder(value, bits)

        self._console(
            "DECODER",
            "DECODER_OPERATION_COMPLETED",
            details={
                "input": value,
                "bits": bits,
                "result": str(result)
            }
        )
        return result

    def execute_encoder(self, inputs, priority=False):
        logic = self.components["digital_logic"]

        result = (
            logic.priority_encoder(inputs)
            if priority else logic.encoder(inputs)
        )

        self._console(
            "ENCODER",
            "ENCODER_OPERATION_COMPLETED",
            details={"priority": priority, "result": str(result)}
        )
        return result

    def execute_zero_detector(self, value):
        result = self.components["digital_logic"].zero_detector(value)

        self._console(
            "ZERO_DETECTOR",
            "ZERO_DETECTION_COMPLETED",
            details={"input": value, "result": str(result)}
        )
        return result

    # ==================================================
    # MEMORY
    # ==================================================

    def memory_read(self, address, size=8):
        self._console(
            "MEMORY",
            "MEMORY_READ_STARTED",
            details={"address": hex(address), "size": size}
        )

        value = self.components["memory"].read_int(address, size)

        self.components["bus"].transfer(
            "RAM", "CPU", address, "READ", value
        )

        self._console(
            "MEMORY",
            "MEMORY_READ_COMPLETED",
            details={"address": hex(address), "value": str(value)}
        )
        return value

    def memory_write(self, address, value, size=8):
        self._console(
            "MEMORY",
            "MEMORY_WRITE_STARTED",
            details={
                "address": hex(address),
                "value": str(value),
                "size": size
            }
        )

        self.components["memory"].write_int(address, value, size)

        self.components["bus"].transfer(
            "CPU", "RAM", address, "WRITE", value
        )

        self._console(
            "MEMORY",
            "MEMORY_WRITE_COMPLETED",
            details={"address": hex(address), "value": str(value)}
        )
        return True

    def memory_status(self):
        result = self.components["memory"].statistics()
        self._console("MEMORY", "MEMORY_STATUS_REQUESTED")
        return result

    # ==================================================
    # STACK
    # ==================================================

    def stack_push(self, value):
        with self.lock:
            stack = self.components["stack"]

            self._console(
                "STACK",
                "STACK_PUSH_STARTED",
                details={"value": str(value), "RSP": stack.sp}
            )

            try:
                address = stack.push(value)

                self._console(
                    "STACK",
                    "STACK_PUSH_COMPLETED",
                    details={
                        "value": str(value),
                        "address": hex(address),
                        "RSP": stack.sp,
                        "RBP": stack.bp
                    }
                )
                return address

            except Exception as exc:
                self._console(
                    "STACK",
                    "STACK_PUSH_FAILED",
                    "WARNING",
                    {"error": str(exc)}
                )
                raise

    def stack_pop(self):
        with self.lock:
            stack = self.components["stack"]

            self._console(
                "STACK",
                "STACK_POP_STARTED",
                details={"RSP": stack.sp}
            )

            try:
                value = stack.pop()

                self._console(
                    "STACK",
                    "STACK_POP_COMPLETED",
                    details={
                        "value": str(value),
                        "RSP": stack.sp,
                        "RBP": stack.bp
                    }
                )
                return value

            except Exception as exc:
                self._console(
                    "STACK",
                    "STACK_POP_FAILED",
                    "WARNING",
                    {"error": str(exc)}
                )
                raise

    def stack_status(self):
        result = self.components["stack"].status()
        self._console("STACK", "STACK_STATUS_REQUESTED")
        return result

    def stack_reset(self):
        with self.lock:
            self.components["stack"].reset()
            result = self.components["stack"].status()

            self._console(
                "STACK",
                "STACK_RESET_COMPLETED",
                details={
                    "RSP": result["RSP"],
                    "RBP": result["RBP"]
                }
            )
            return result

    # ==================================================
    # HEAP
    # ==================================================

    def heap_allocate(self, size, tag=None):
        with self.lock:
            heap = self.components["heap"]

            self._console(
                "HEAP",
                "HEAP_ALLOCATION_STARTED",
                details={"size": size, "tag": tag}
            )

            try:
                address = heap.allocate(size, tag=tag)

                self._console(
                    "HEAP",
                    "HEAP_ALLOCATION_COMPLETED",
                    details={
                        "address": hex(address),
                        "size": size,
                        "tag": tag
                    }
                )
                return address

            except Exception as exc:
                self._console(
                    "HEAP",
                    "HEAP_ALLOCATION_FAILED",
                    "WARNING",
                    {"size": size, "error": str(exc)}
                )
                raise

    def heap_free(self, address):
        with self.lock:
            try:
                result = self.components["heap"].free(address)

                self._console(
                    "HEAP",
                    "HEAP_FREE_COMPLETED",
                    details={"address": hex(int(address))}
                )
                return result

            except Exception as exc:
                self._console(
                    "HEAP",
                    "HEAP_FREE_FAILED",
                    "WARNING",
                    {"address": str(address), "error": str(exc)}
                )
                raise

    def heap_write(self, address, data):
        with self.lock:
            result = self.components["heap"].write(address, data)

            self._console(
                "HEAP",
                "HEAP_WRITE_COMPLETED",
                details={
                    "address": hex(int(address)),
                    "size": len(data) if not isinstance(data, int) else 1
                }
            )
            return result

    def heap_read(self, address, size):
        with self.lock:
            result = self.components["heap"].read(address, size)

            self._console(
                "HEAP",
                "HEAP_READ_COMPLETED",
                details={
                    "address": hex(int(address)),
                    "size": size
                }
            )
            return result

    def heap_write_int(self, address, value, size=8):
        with self.lock:
            result = self.components["heap"].write_int(
                address, value, size
            )

            self._console(
                "HEAP",
                "HEAP_WRITE_INT_COMPLETED",
                details={
                    "address": hex(int(address)),
                    "value": str(value),
                    "size": size
                }
            )
            return result

    def heap_read_int(self, address, size=8):
        with self.lock:
            result = self.components["heap"].read_int(address, size)

            self._console(
                "HEAP",
                "HEAP_READ_INT_COMPLETED",
                details={
                    "address": hex(int(address)),
                    "value": result,
                    "size": size
                }
            )
            return result

    def heap_status(self):
        result = self.components["heap"].status()
        self._console("HEAP", "HEAP_STATUS_REQUESTED")
        return result

    # ==================================================
    # MEMORY LAYOUT
    # ==================================================

    def memory_layout(self):
        memory = self.components["memory"]
        stack = self.components["stack"]
        heap = self.components["heap"]

        result = {
            "ram": {
                "start": 0,
                "end": memory.ram_size,
                "size": memory.ram_size
            },
            "heap": {
                "start": heap.heap_start,
                "end": heap.heap_limit,
                "size": heap.heap_limit - heap.heap_start
            },
            "stack": {
                "start": stack.stack_floor,
                "end": stack.stack_start,
                "size": stack.stack_start - stack.stack_floor,
                "RSP": stack.sp,
                "RBP": stack.bp
            },
            "shared_memory": (
                self.components["cpu"].memory is memory
                and stack.memory is memory
                and heap.memory is memory
            ),
            "regions_overlap": heap.heap_limit > stack.stack_floor
        }

        self._console(
            "MEMORY",
            "MEMORY_LAYOUT_REQUESTED",
            details={
                "shared_memory": result["shared_memory"],
                "regions_overlap": result["regions_overlap"]
            }
        )
        return result

    # ==================================================
    # PIPELINE
    # ==================================================

    def execute_pipeline(self, program):
        with self.lock:
            self._console("PIPELINE", "PIPELINE_EXECUTION_STARTED")

            try:
                cpu = self.components["cpu"]
                pipeline = self.components["pipeline"]

                self._console(
                    "PIPELINE",
                    "CPU_EXECUTION_FOR_PIPELINE_STARTED"
                )

                cpu_result = cpu.run_program(program)
                cpu_history = cpu.get_history()

                self._console(
                    "PIPELINE",
                    "CPU_EXECUTION_HISTORY_CAPTURED",
                    details={
                        "instructions": len(cpu_history),
                        "cycles": cpu_result.get("cycles", 0)
                    }
                )

                result = pipeline.run(
                    program,
                    execution_history=cpu_history
                )

                result["cpu_execution"] = {
                    "instructions": cpu_result.get("instruction_count", 0),
                    "cycles": cpu_result.get("cycles", 0),
                    "halted": cpu_result.get("halted", False)
                }

                self._event("PIPELINE_EXECUTED", "SUCCESS", result)

                self._console(
                    "PIPELINE",
                    "PIPELINE_EXECUTION_COMPLETED",
                    details={
                        "cpu_execution_linked": result.get(
                            "cpu_execution_linked"
                        ),
                        "cycles": result.get("cycles"),
                        "instructions": result.get(
                            "instructions_completed"
                        ),
                        "CPI": result.get("CPI"),
                        "data_hazards": result.get("data_hazards"),
                        "control_hazards": result.get("control_hazards"),
                        "forwarding": result.get("forwarding_count"),
                        "stalls": result.get("stalls"),
                        "flushes": result.get("pipeline_flushes")
                    }
                )
                return result

            except Exception as exc:
                self._console(
                    "PIPELINE",
                    "PIPELINE_EXECUTION_FAILED",
                    "CRITICAL",
                    {
                        "error": str(exc),
                        "traceback": traceback.format_exc()
                    }
                )
                raise

    # ==================================================
    # INTERRUPTS
    # ==================================================

    def request_interrupt(self, vector, priority=1, source="SYSTEM"):
        result = self.components["interrupts"].request_interrupt(
            vector, priority, source
        )

        self._console(
            "INTERRUPTS",
            "INTERRUPT_REQUESTED",
            details={
                "vector": vector,
                "priority": priority,
                "source": source
            }
        )
        return result

    def process_interrupt(self):
        result = self.components["interrupts"].handle_next()

        self._event(
            "INTERRUPT_PROCESSED",
            "SUCCESS" if result.get("handled") else "INFO",
            result
        )

        self._console(
            "INTERRUPTS",
            "INTERRUPT_PROCESSED",
            details={"result": str(result)}
        )
        return result

    # ==================================================
    # I/O
    # ==================================================

    def register_io_device(
        self, name, device_type, start_port, end_port=None
    ):
        from core.io_controller import IODevice

        device = IODevice(name, device_type)

        result = self.components["io"].register_device(
            device, start_port, end_port
        )

        self._console(
            "IO",
            "IO_DEVICE_REGISTERED",
            details={
                "name": name,
                "type": device_type,
                "start_port": start_port,
                "end_port": end_port
            }
        )
        return result

    def io_input(self, port):
        result = self.components["io"].input(port)

        self._console(
            "IO",
            "IO_INPUT_COMPLETED",
            details={"port": port, "value": str(result)}
        )
        return result

    def io_output(self, port, value):
        result = self.components["io"].output(port, value)

        self._console(
            "IO",
            "IO_OUTPUT_COMPLETED",
            details={"port": port, "value": str(value)}
        )
        return result

    def io_receive_interrupt(self, port, value):
        result = self.components["io"].interrupt_input(port, value)

        self._console(
            "IO",
            "IO_INTERRUPT_RECEIVED",
            details={"port": port, "value": str(value)}
        )
        return result

    # ==================================================
    # RUNTIME
    # ==================================================

    def execute_lab(self, name, method=None, *args, **kwargs):
        self._console(
            "RUNTIME",
            "LAB_EXECUTION_STARTED",
            details={"lab": name, "method": method}
        )

        try:
            result = self.components["runtime"].execute(
                name, method, *args, **kwargs
            )

            self._console(
                "RUNTIME",
                "LAB_EXECUTION_COMPLETED",
                details={"lab": name}
            )
            return result

        except Exception as exc:
            self._console(
                "RUNTIME",
                "LAB_EXECUTION_FAILED",
                "CRITICAL",
                {"lab": name, "error": str(exc)}
            )
            raise

    # ==================================================
    # CENTRAL AI ANALYSIS
    # ==================================================

    def ai_analyze_uci_features(self, objective, features):
        """
        AI Core selects the UCI phishing path and executes
        the trained NASM model using an explicit 30-feature vector.
        """
        with self.lock:
            core = self.components["ai_core"]
            model = self.components["uci_phishing"]

            plan = core.create_plan(
                input_type="url",
                objective=objective,
                available_models=["UCI_PHISHING"]
            )

            prediction = model.predict(features)

            result = {
                **plan,
                "model_prediction": prediction,
                "status": "EXECUTED",
                "requires_review": True
            }

            core.last_decision = result

            self._console(
                "AI_CORE",
                "AI_ANALYSIS_EXECUTED",
                details={
                    "selected_model": plan["decision"]["selected_model"],
                    "processing_path": plan["decision"]["processing_path"],
                    "prediction": prediction["decision"],
                    "engine": prediction["engine"]
                }
            )

            return result

    # ==================================================
    def perceive_input(self, input_type, data, language="eng+tur"):
        """Route input through the unified perception layer."""
        with self.lock:
            return self.components["perception"].perceive(
                input_type=input_type,
                data=data,
                language=language
            )

    # SECURITY LAB
    # ==================================================

    def analyze_features(self, input_type, data, language="eng+tur"):
        """Perceive input and extract structured features."""
        with self.lock:
            perception = self.components["perception"].perceive(
                input_type=input_type,
                data=data,
                language=language
            )
            result = self.components["feature_intelligence"].analyze({
                "input_type": input_type,
                "data": perception
            })
            result["perception_status"] = perception.get("status", "UNKNOWN")
            return result


    def ai_route_and_execute(self, input_type, data, language="eng+tur"):
        """Extract lightweight indicators, let AI choose, then execute one MUX path."""
        import re
        import ipaddress
        from urllib.parse import urlparse

        aliases = {
            "website": "url", "web": "url",
            "document": "image", "screenshot": "image",
            "traffic": "network_packet", "network": "network_packet",
            "packet": "network_packet",
        }
        kind = aliases.get(str(input_type).strip().lower(),
                           str(input_type).strip().lower())

        if kind not in {"url", "text", "network_packet", "image"}:
            raise ValueError("Unsupported input type: " + kind)
        if data is None or data == "":
            raise ValueError("Input cannot be empty.")

        # Optional explicit UCI vector: never fabricate training features from URL heuristics.
        uci_features = data.get("uci_features") if kind == "url" and isinstance(data, dict) else None
        if uci_features is not None:
            data = data.get("url", "")
            if not isinstance(data, str) or not data:
                raise ValueError("URL is required with uci_features.")
            if not isinstance(uci_features, (list, tuple)) or len(uci_features) != 30:
                raise ValueError("Exactly 30 UCI features are required.")

        # 1. Preliminary feature extraction: NO security engine is called here.
        groups = {}

        if kind == "url":
            value = str(data).strip()
            parsed = urlparse(value if "://" in value else "http://" + value)
            host = parsed.hostname or ""
            try:
                ipaddress.ip_address(host)
                is_ip = True
            except ValueError:
                is_ip = False

            groups["url"] = {
                "url_length": len(value),
                "uses_https": parsed.scheme.lower() == "https",
                "hostname": host,
                "hostname_is_ip": is_ip,
                "punycode_domain": "xn--" in host.lower(),
                "hyphen_count": host.count("-"),
                "subdomain_count": max(0, len(host.split(".")) - 2),
                "contains_at_symbol": "@" in value,
                "has_query": bool(parsed.query),
                "path_depth": len([x for x in parsed.path.split("/") if x]),
                "heuristic_findings": [],
                "perception_suspicious": False,
            }

        elif kind == "text":
            value = str(data)
            lower = value.lower()
            groups["text"] = {
                "character_count": len(value),
                "word_count": len(value.split()),
                "url_count": len(re.findall(r"https?://\S+", value, re.I)),
                "detected_urls": re.findall(r"https?://\S+", value, re.I),
                "credential_language_matches": [
                    x for x in ("password", "login", "credential", "sifre", "parola")
                    if x in lower
                ],
                "urgency_language_matches": [
                    x for x in ("urgent", "immediately", "act now", "acil", "hemen")
                    if x in lower
                ],
                "malware_language_matches": [
                    x for x in ("ransomware", "malware", "trojan")
                    if x in lower
                ],
                "engine_findings": [],
            }

        elif kind == "network_packet":
            if not isinstance(data, dict):
                raise TypeError("Network packet input must be a dictionary.")
            groups["network_packet"] = {
                "assembly_input_features": {
                    key: data.get(key, 0)
                    for key in (
                        "packet_size", "packet_rate",
                        "failed_connections", "unusual_port"
                    )
                }
            }

        else:
            groups["image"] = {
                "ocr_text_available": False,
                "ocr_character_count": 0,
                "detected_urls": [],
                "suspicious_urls": [],
            }

        preliminary = {
            "input_type": kind,
            "feature_groups": groups,
            "feature_count": sum(len(v) for v in groups.values()),
        }

        # 2. AI reasons and selects a path before any specialized engine runs.
        preliminary_reasoning = self.components["reasoning"].analyze(preliminary)
        decision = self.components["decision_engine"].decide(
            preliminary_reasoning
        )

        paths = [
            "URL_SECURITY_ANALYSIS",
            "TEXT_THREAT_ANALYSIS",
            "NETWORK_THREAT_ANALYSIS",
            "IMAGE_CONTENT_ANALYSIS",
            "GENERAL_ANALYSIS",
        ]

        selected_path = decision["selected_analysis_path"]
        if selected_path not in paths:
            raise ValueError("AI selected an unsupported MUX path.")

        # 3. MUX selects exactly one path.
        select = paths.index(selected_path)
        mux_output = self.execute_mux(paths, select)

        # 4. Invoke the selected analysis engine exactly once.
        if mux_output == "URL_SECURITY_ANALYSIS":
            execution = self.components["perception"].perceive(
                "url", data, language
            )
            perception = execution

        elif mux_output == "TEXT_THREAT_ANALYSIS":
            engine_result = self.components["security"].analyze_text(str(data))
            perception = {
                "input_type": "text",
                "extracted": {"text": str(data)},
                "engine_result": engine_result,
                "status": "PERCEPTION_COMPLETED",
            }
            execution = engine_result

        elif mux_output == "NETWORK_THREAT_ANALYSIS":
            engine_result = self.components["security"].analyze_packet(dict(data))
            perception = {
                "input_type": "network_packet",
                "extracted": {
                    "features": engine_result.get("features", {}),
                    "feature_explanations": engine_result.get(
                        "feature_explanations", {}
                    ),
                    "assembly_feature_mask": engine_result.get(
                        "assembly_feature_mask"
                    ),
                },
                "engine_result": engine_result,
                "status": "PERCEPTION_COMPLETED",
            }
            execution = engine_result

        elif mux_output == "IMAGE_CONTENT_ANALYSIS":
            execution = self.components["perception"].perceive(
                "image", data, language
            )
            perception = execution

        else:
            execution = {
                "status": "ADDITIONAL_ANALYSIS_REQUIRED",
                "message": "No specialized engine selected.",
            }
            perception = {
                "input_type": kind,
                "extracted": {},
                "engine_result": {},
            }

        # Optional trained NASM UCI execution, only for an explicit real feature vector.
        uci_result = None
        if kind == "url" and uci_features is not None:
            uci_result = self.components["uci_phishing"].predict(uci_features)
            execution = {
                "url_analysis": execution,
                "uci_model_prediction": uci_result,
                "uci_feature_source": "EXPLICIT_30_FEATURE_VECTOR",
            }
            perception["uci_model_prediction"] = uci_result

        # AEGIS_OPENPHISH_FINAL_VALIDATION
        # Check the analyzed URL against the live OpenPhish community feed.
        url_reputation = None
        if kind == "url":
            import urllib.request

            checked_url = str(data).strip()
            try:
                request = urllib.request.Request(
                    "https://openphish.com/feed.txt",
                    headers={"User-Agent": "AEGIS-Threat-Intelligence/1.0"}
                )
                with urllib.request.urlopen(request, timeout=8) as response:
                    feed = response.read(1024 * 1024).decode(
                        "utf-8", errors="replace"
                    )
                normalize_url = lambda value: value.strip().rstrip("/").casefold()
                listed_urls = {
                    normalize_url(line)
                    for line in feed.splitlines()
                    if line.strip().startswith(("http://", "https://"))
                }
                matched = normalize_url(checked_url) in listed_urls
                url_reputation = {
                    "source": "OpenPhish Community Feed",
                    "status": "MATCH" if matched else "NOT_LISTED",
                    "matched": matched,
                    "checked_url": checked_url,
                    "feed_entries_checked": len(listed_urls),
                    "meaning": (
                        "URL is listed as a known phishing indicator."
                        if matched else
                        "URL was not found in this feed; this does not prove it is safe."
                    )
                }
            except Exception as exc:
                url_reputation = {
                    "source": "OpenPhish Community Feed",
                    "status": "FEED_UNAVAILABLE",
                    "matched": None,
                    "checked_url": checked_url,
                    "error": type(exc).__name__ + ": " + str(exc)[:180],
                    "meaning": "Reputation could not be verified because the feed was unavailable."
                }

        # 5. Analyze the existing engine result without executing it again.
        feature_result = self.components["feature_intelligence"].analyze(
            perception
        )
        final_reasoning = self.components["reasoning"].analyze(feature_result)

        # Final strategy evaluation uses post-execution evidence.
        final_decision = self.components["decision_engine"].decide(
            final_reasoning
        )

        feedback = self.components["execution_feedback"].evaluate(
            execution_result=execution,
            feature_result=feature_result,
            final_reasoning=final_reasoning,
            selected_path=selected_path,
            mux_path=mux_output,
            engine_invocations=1,
        )

        # A security verdict is issued only by the explicitly trained UCI model.
        # Heuristic-only findings require review; they are not proof of phishing.
        if isinstance(uci_result, dict) and uci_result.get("decision") in (
            "PHISHING", "LEGITIMATE"
        ):
            security_verdict = uci_result["decision"]
        elif final_reasoning.get("concerns") or final_reasoning.get("uncertainties"):
            security_verdict = "REVIEW_REQUIRED"
        else:
            security_verdict = "NOT_CLASSIFIED"

        if isinstance(url_reputation, dict):
            if url_reputation.get("matched") is True:
                if isinstance(uci_result, dict) and uci_result.get("decision") == "LEGITIMATE":
                    security_verdict = "REVIEW_REQUIRED"
                    feedback.setdefault("issues", []).append(
                        "OPENPHISH_UCI_MODEL_CONFLICT"
                    )
                else:
                    security_verdict = "KNOWN_PHISHING"
            elif url_reputation.get("status") == "FEED_UNAVAILABLE":
                if security_verdict == "NOT_CLASSIFIED":
                    security_verdict = "REVIEW_REQUIRED"

        # Human approval request; no security action is executed here.
        human_review = None

        if not hasattr(self, "human_approval"):
            from core.human_approval import HumanApprovalGate
            self.human_approval = HumanApprovalGate()

        if security_verdict in ("PHISHING", "KNOWN_PHISHING"):
            proposed_action = "BLOCK"
            risk_level = "HIGH"
        elif security_verdict == "REVIEW_REQUIRED":
            proposed_action = "QUARANTINE"
            risk_level = "REVIEW"
        else:
            proposed_action = None
            risk_level = None

        if proposed_action:
            human_review = self.human_approval.request_approval(
                action=proposed_action,
                target=(
                    data.get("url", "") if kind == "url" and isinstance(data, dict)
                    else data if kind == "url" and isinstance(data, str)
                    else str(data)[:500]
                ),
                reason="AEGIS analysis requires human review.",
                risk_level=risk_level,
                evidence={
                    "security_verdict": security_verdict,
                    "input_type": kind,
                    "uci_model_decision": (
                        uci_result.get("decision")
                        if isinstance(uci_result, dict) else None
                    ),
                    "url_reputation_status": (
                        url_reputation.get("status")
                        if isinstance(url_reputation, dict) else None
                    )
                }
            )
        feedback["security_verdict"] = security_verdict
        final_decision["security_verdict"] = security_verdict

        if isinstance(url_reputation, dict) and url_reputation.get("status") in (
            "MATCH", "NOT_LISTED"
        ):
            final_decision["next_action"] = "URL_REPUTATION_CHECK_COMPLETED"
        elif isinstance(url_reputation, dict) and url_reputation.get("status") == "FEED_UNAVAILABLE":
            final_decision["next_action"] = "RETRY_URL_REPUTATION_CHECK"

        return {
            "status": "MUX_EXECUTION_COMPLETED",
            "url_reputation_check": url_reputation,
            "feedback": feedback,
            "pipeline_order": [
                "AI_CORE_INITIALIZATION",
                "PERCEPTION",
                "FEATURE_INTELLIGENCE",
                "PRELIMINARY_REASONING",
                "AI_DECISION_ENGINE",
                "MUX_ROUTING",
                "SPECIALIZED_ENGINE_EXECUTION",
                "EXECUTION_FEEDBACK",
            ],
            "ai_selected_strategy": decision["selected_strategy"],
            "final_selected_strategy": final_decision["selected_strategy"],
            "ai_selected_path": selected_path,
            "mux_selected_path": mux_output,
            "mux_select_index": select,
            "next_action": final_decision["next_action"],
            "priority": final_decision["priority"],
            "preliminary_reasoning": preliminary_reasoning,
            "execution_result": execution,
            "feature_result": feature_result,
            "final_reasoning": final_reasoning,
            "final_decision": final_decision,
            "human_review": human_review,
            "security_verdict": security_verdict,
            "execution_started": True,
            "engine_invocations": 1,
            "uci_model_prediction": uci_result,
        }

    def ai_decide_input(self, input_type, data, language="eng+tur"):
        """Reason about input and select the next analysis strategy."""
        reasoning = self.reason_about_input(
            input_type=input_type,
            data=data,
            language=language
        )
        decision = self.components["decision_engine"].decide(reasoning)
        decision["reasoning_result"] = reasoning
        return decision

    def reason_about_input(self, input_type, data, language="eng+tur"):
        """Run perception, feature extraction and evidence reasoning."""
        feature_result = self.analyze_features(
            input_type=input_type,
            data=data,
            language=language
        )
        reasoning_result = self.components["reasoning"].analyze(feature_result)
        reasoning_result["feature_result"] = feature_result
        return reasoning_result

    def security_analyze_packet(self, packet):
        with self.lock:
            self._console(
                "SECURITY",
                "NETWORK_PACKET_ANALYSIS_STARTED",
                details={"packet": str(packet)}
            )

            try:
                result = self.components["security"].analyze_packet(
                    packet
                )

                severity = result.get("severity", "LOW")
                log_severity = {
                    "HIGH": "CRITICAL",
                    "MEDIUM": "WARNING",
                    "LOW": "NORMAL"
                }.get(severity, "NORMAL")

                self._console(
                    "SECURITY",
                    "NETWORK_PACKET_ANALYSIS_COMPLETED",
                    log_severity,
                    {
                        "risk_score": result.get("risk_score"),
                        "severity": severity,
                        "source_ip": result.get("source_ip"),
                        "reasons": result.get("reasons", [])
                    }
                )
                return result

            except Exception as exc:
                self._console(
                    "SECURITY",
                    "NETWORK_PACKET_ANALYSIS_FAILED",
                    "CRITICAL",
                    {"error": str(exc)}
                )
                raise

    def security_analyze_image(self, image_path, language="eng+tur"):
        self._console(
            "SECURITY",
            "OCR_IMAGE_ANALYSIS_STARTED",
            details={"image": str(image_path)}
        )

        try:
            result = self.components["security"].analyze_image(
                image_path,
                language=language
            )

            self._console(
                "SECURITY",
                "OCR_IMAGE_ANALYSIS_COMPLETED",
                details={
                    "image": str(image_path),
                    "risk_level": result.get(
                        "threat_analysis", {}
                    ).get("risk_level", "UNKNOWN")
                }
            )
            return result

        except Exception as exc:
            self._console(
                "SECURITY",
                "OCR_IMAGE_ANALYSIS_FAILED",
                "CRITICAL",
                {"error": str(exc), "image": str(image_path)}
            )
            raise

    def security_analyze_text(self, text):
        self._console(
            "SECURITY",
            "OCR_TEXT_ANALYSIS_STARTED"
        )

        try:
            result = self.components["security"].analyze_text(text)

            self._console(
                "SECURITY",
                "OCR_TEXT_ANALYSIS_COMPLETED",
                details={
                    "risk_level": result.get("risk_level", "UNKNOWN"),
                    "risk_score": result.get("risk_score")
                }
            )
            return result

        except Exception as exc:
            self._console(
                "SECURITY",
                "OCR_TEXT_ANALYSIS_FAILED",
                "CRITICAL",
                {"error": str(exc)}
            )
            raise

    def security_create_baseline(self, filepath):
        self._console(
            "SECURITY",
            "SHA256_BASELINE_STARTED",
            details={"file": str(filepath)}
        )

        try:
            result = self.components["security"].create_integrity_baseline(
                filepath
            )

            self._console(
                "SECURITY",
                "SHA256_BASELINE_COMPLETED",
                details=result
            )
            return result

        except Exception as exc:
            self._console(
                "SECURITY",
                "SHA256_BASELINE_FAILED",
                "CRITICAL",
                {"file": str(filepath), "error": str(exc)}
            )
            raise

    def security_verify_integrity(self, filepath):
        self._console(
            "SECURITY",
            "SHA256_VERIFICATION_STARTED",
            details={"file": str(filepath)}
        )

        try:
            result = self.components["security"].verify_integrity(
                filepath
            )

            severity = (
                "NORMAL" if result.get("intact") else "CRITICAL"
            )

            self._console(
                "SECURITY",
                "SHA256_VERIFICATION_COMPLETED",
                severity,
                result
            )
            return result

        except Exception as exc:
            self._console(
                "SECURITY",
                "SHA256_VERIFICATION_FAILED",
                "WARNING",
                {"file": str(filepath), "error": str(exc)}
            )
            raise

    def security_status(self):
        result = self.components["security"].status()

        self._console(
            "SECURITY",
            "SECURITY_STATUS_REQUESTED"
        )
        return result

    # ==================================================
    # CENTRAL EVENTS
    # ==================================================

    def _event(self, name, status, details=None):
        event = {
            "event": name,
            "status": status,
            "details": details,
            "timestamp": datetime.now().isoformat()
        }

        self.events.append(event)

        self._console(
            "CONTROLLER",
            name,
            "NORMAL" if status == "SUCCESS" else "WARNING",
            {
                "status": status,
                "details": str(details)
            }
        )

    def get_events(self):
        return list(self.events)

    # ==================================================
    # SYSTEM STATUS
    # ==================================================

    def system_status(self):
        statuses = {}

        for name, component in self.components.items():
            if hasattr(component, "status"):
                try:
                    statuses[name] = component.status()
                except Exception as exc:
                    statuses[name] = {
                        "status": "ERROR",
                        "error": str(exc)
                    }

        gpu = self.components.get("gpu_compute")

        if gpu is not None and hasattr(gpu, "system_info"):
            try:
                statuses["gpu_compute"] = gpu.system_info()
            except Exception as exc:
                statuses["gpu_compute"] = {
                    "status": "ERROR",
                    "error": str(exc)
                }

        # Shared memory validation
        try:
            memory = self.components["memory"]
            cpu = self.components["cpu"]
            stack = self.components["stack"]
            heap = self.components["heap"]

            shared_memory = (
                cpu.memory is memory
                and stack.memory is memory
                and heap.memory is memory
            )

            statuses["memory_layout"] = self.memory_layout()

            statuses["shared_memory"] = {
                "status": "OK" if shared_memory else "ERROR",
                "shared": shared_memory
            }

        except Exception as exc:
            statuses["shared_memory"] = {
                "status": "ERROR",
                "error": str(exc)
            }

        return {
            "name": "AEGIS AI",
            "version": "5.1",
            "initialized": self.initialized,
            "component_count": len(self.components),
            "components": statuses,
            "event_count": len(self.events)
        }

    # ==================================================
    # HEALTH CHECK
    # ==================================================

    def health_check(self):
        results = {}

        for name, component in self.components.items():
            try:
                if hasattr(component, "status"):
                    component.status()
                elif name == "gpu_compute":
                    component.system_info()

                results[name] = True

            except Exception as exc:
                results[name] = {
                    "healthy": False,
                    "error": str(exc)
                }

                self._console(
                    name.upper(),
                    "HEALTH_CHECK_FAILED",
                    "WARNING",
                    {"error": str(exc)}
                )

        # Shared RAM verification
        try:
            memory = self.components["memory"]

            shared = (
                self.components["cpu"].memory is memory
                and self.components["stack"].memory is memory
                and self.components["heap"].memory is memory
            )

            results["shared_memory"] = shared

            if not shared:
                self._console(
                    "MEMORY",
                    "SHARED_MEMORY_CHECK_FAILED",
                    "CRITICAL"
                )

        except Exception as exc:
            results["shared_memory"] = {
                "healthy": False,
                "error": str(exc)
            }

        # Memory region boundaries
        try:
            layout = self.memory_layout()

            boundaries_valid = (
                layout["heap"]["end"] <= layout["stack"]["start"]
                and layout["heap"]["start"] < layout["heap"]["end"]
                and layout["stack"]["start"] < layout["stack"]["end"]
            )

            results["memory_boundaries"] = boundaries_valid

        except Exception as exc:
            results["memory_boundaries"] = {
                "healthy": False,
                "error": str(exc)
            }

        return {
            "healthy": all(
                value is True for value in results.values()
            ),
            "components": results
        }


# ======================================================
# CENTRAL INSTANCE
# ======================================================

controller = AegisController()


def get_controller():
    return controller


def system_status():
    return controller.system_status()


if __name__ == "__main__":
    import json

    print(
        json.dumps(
            controller.system_status(),
            indent=4,
            ensure_ascii=False,
            default=str
        )
    )
