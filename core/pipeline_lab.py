
from copy import deepcopy
from collections import defaultdict, deque


class PipelineLab:
    """
    AEGIS AI - CPU PIPELINE SIMULATOR

    IF -> ID -> EX -> MEM -> WB

    Five-stage pipeline, RAW hazards, forwarding,
    stalls, bubbles, branch prediction, flush,
    CPU execution history integration and CPI analysis.
    """

    STAGES = ("IF", "ID", "EX", "MEM", "WB")

    BRANCHES = {
        "JMP", "JE", "JZ", "JNE", "JNZ",
        "JC", "JB", "JNC", "JAE",
        "JS", "JNS", "JO", "JNO",
        "JL", "JGE", "CALL", "RET"
    }

    NO_DESTINATION = {
        "CMP", "TEST", "JMP", "JE", "JZ", "JNE", "JNZ",
        "JC", "JB", "JNC", "JAE", "JS", "JNS", "JO",
        "JNO", "JL", "JGE", "NOP", "HLT", "STORE",
        "PUSH", "RET", "CALL"
    }

    def __init__(self, forwarding=True, branch_prediction=True):
        self.forwarding = bool(forwarding)
        self.branch_prediction = bool(branch_prediction)
        self.reset()

    # ==================================================
    # RESET
    # ==================================================

    def reset(self):
        self.cycles = 0
        self.instructions_fetched = 0
        self.instructions_completed = 0

        self.stalls = 0
        self.data_hazards = 0
        self.control_hazards = 0
        self.forwarding_count = 0

        self.branch_predictions = 0
        self.branch_mispredictions = 0
        self.pipeline_flushes = 0

        self.pipeline = {
            stage: None for stage in self.STAGES
        }

        self.history = []
        self._counted_hazards = set()
        self._execution_history = defaultdict(deque)

        self.cpu_execution_linked = False

    # ==================================================
    # NORMALIZATION
    # ==================================================

    @staticmethod
    def _normalize(instruction):

        if isinstance(instruction, dict):
            result = deepcopy(instruction)

        elif isinstance(instruction, (tuple, list)):
            if not instruction:
                raise ValueError("Empty instruction.")

            result = {
                "opcode": str(instruction[0]).upper(),
                "operands": list(instruction[1:])
            }

        elif isinstance(instruction, str):
            line = instruction.strip()

            if not line:
                raise ValueError("Empty instruction.")

            if line.endswith(":"):
                result = {
                    "opcode": "LABEL",
                    "operands": [line[:-1]]
                }
            else:
                parts = line.replace(",", " ").split()

                result = {
                    "opcode": parts[0].upper(),
                    "operands": parts[1:]
                }

        else:
            raise TypeError("Unsupported instruction format.")

        result["opcode"] = str(
            result.get("opcode", "NOP")
        ).upper()

        operands = result.get("operands", [])

        if isinstance(operands, (tuple, list)):
            result["operands"] = list(operands)
        else:
            result["operands"] = [operands]

        result.setdefault("destination", None)
        result.setdefault("sources", [])

        return result

    # ==================================================
    # REGISTER NORMALIZATION
    # ==================================================

    @staticmethod
    def _register(value):

        if not isinstance(value, str):
            return None

        value = value.strip().upper()

        aliases = {
            "RAX", "RBX", "RCX", "RDX",
            "RSI", "RDI", "RBP", "RSP", "RIP",
            "EAX", "EBX", "ECX", "EDX",
            "ESI", "EDI", "EBP", "ESP",
            "AX", "BX", "CX", "DX",
            "AL", "AH", "BL", "BH",
            "CL", "CH", "DL", "DH"
        }

        if value in aliases:
            return value

        if value.startswith("R") and value[1:].isdigit():
            return value

        return None

    # ==================================================
    # DEPENDENCIES
    # ==================================================

    def _dependencies(self, instruction):

        opcode = instruction["opcode"]
        operands = instruction["operands"]

        destination = instruction.get("destination")
        sources = instruction.get("sources", [])

        if destination is None and operands:
            if opcode not in self.NO_DESTINATION:
                destination = operands[0]

        if not sources:

            if opcode in {"CMP", "TEST", "STORE"}:
                sources = operands

            elif opcode == "PUSH":
                sources = operands[:1]

            elif opcode in {"LOAD", "MOV", "LEA"}:
                sources = operands[1:]

            elif opcode in self.BRANCHES:
                sources = []

            elif opcode not in {"NOP", "HLT", "RET"}:
                sources = operands[1:]

        destination = self._register(destination)

        normalized_sources = []

        for value in sources:
            register = self._register(value)

            if register is not None:
                normalized_sources.append(register)

        return destination, normalized_sources

    # ==================================================
    # HAZARD DETECTION
    # ==================================================

    def detect_data_hazard(self, instruction, producer):

        instruction = self._normalize(instruction)
        producer = self._normalize(producer)

        _, sources = self._dependencies(instruction)
        destination, _ = self._dependencies(producer)

        return (
            destination is not None
            and destination in sources
        )

    def detect_hazards(self, instruction, previous):

        instruction = self._normalize(instruction)
        hazards = []

        for producer in previous:

            producer = self._normalize(producer)

            if self.detect_data_hazard(instruction, producer):

                destination, _ = self._dependencies(
                    producer
                )

                hazards.append({
                    "type": "RAW",
                    "register": destination,
                    "producer": producer["opcode"],
                    "consumer": instruction["opcode"]
                })

        return hazards

    def _count_hazards_once(self, consumer, hazards):

        if consumer is None:
            return

        for hazard in hazards:

            key = (
                consumer.get("pc"),
                hazard.get("producer_pc"),
                hazard["register"]
            )

            if key not in self._counted_hazards:
                self._counted_hazards.add(key)
                self.data_hazards += 1

    # ==================================================
    # FORWARDING
    # ==================================================

    def resolve_forwarding(self, instruction, previous):

        if not self.forwarding:
            return []

        instruction = self._normalize(instruction)
        _, sources = self._dependencies(instruction)

        forwarded = []
        resolved = set()

        for producer in previous:

            producer = self._normalize(producer)
            destination, _ = self._dependencies(producer)

            if (
                destination
                and destination in sources
                and destination not in resolved
            ):
                forwarded.append({
                    "register": destination,
                    "from": producer["opcode"],
                    "to": instruction["opcode"]
                })

                resolved.add(destination)

        return forwarded

    # ==================================================
    # BRANCH PREDICTION
    # ==================================================

    def predict_branch(self, instruction):

        instruction = self._normalize(instruction)
        opcode = instruction["opcode"]

        if opcode not in self.BRANCHES:
            return None

        if not self.branch_prediction:
            return {
                "prediction": "NOT_PREDICTED",
                "taken": None
            }

        predicted = opcode in {"JMP", "CALL", "RET"}

        self.branch_predictions += 1

        return {
            "prediction": (
                "TAKEN" if predicted else "NOT_TAKEN"
            ),
            "taken": predicted
        }

    # ==================================================
    # BRANCH TARGET
    # ==================================================

    @staticmethod
    def _branch_target(instruction):

        target = instruction.get("actual_target")

        if target is None:
            target = instruction.get("target")

        if target is None:
            operands = instruction.get("operands", [])

            if operands:
                target = operands[-1]

        try:
            return int(target)
        except (TypeError, ValueError):
            return None

    @staticmethod
    def _actual_branch_result(instruction):

        opcode = instruction["opcode"]

        if opcode in {"JMP", "CALL", "RET"}:
            return True

        if "actual_taken" in instruction:
            return bool(instruction["actual_taken"])

        if "taken" in instruction:
            return bool(instruction["taken"])

        return False

    # ==================================================
    # BRANCH RESOLUTION
    # ==================================================

    def resolve_branch(self, prediction, actual_taken):

        self.control_hazards += 1

        if prediction is None:
            return None

        predicted = prediction["taken"]

        if predicted is None:
            return {
                "mispredicted": bool(actual_taken),
                "prediction_enabled": False,
                "actual": bool(actual_taken)
            }

        mispredicted = predicted != bool(actual_taken)

        if mispredicted:
            self.branch_mispredictions += 1

        return {
            "mispredicted": mispredicted,
            "predicted": predicted,
            "actual": bool(actual_taken)
        }

    # ==================================================
    # PIPELINE HELPERS
    # ==================================================

    @staticmethod
    def _is_load(instruction):

        return (
            instruction is not None
            and instruction.get("opcode") in {"LOAD", "POP"}
        )

    def _producer_hazards(self, consumer):

        if consumer is None:
            return []

        hazards = []
        _, sources = self._dependencies(consumer)

        for stage in ("EX", "MEM", "WB"):

            producer = self.pipeline[stage]

            if producer is None:
                continue

            destination, _ = self._dependencies(producer)

            if destination and destination in sources:

                hazards.append({
                    "type": "RAW",
                    "stage": stage,
                    "register": destination,
                    "producer": producer["opcode"],
                    "producer_pc": producer.get("pc"),
                    "consumer": consumer["opcode"]
                })

        return hazards

    def _must_stall(self, consumer):

        if consumer is None:
            return False, []

        hazards = self._producer_hazards(consumer)

        if not hazards:
            return False, []

        if not self.forwarding:

            blocking = [
                item for item in hazards
                if item["stage"] in {"EX", "MEM"}
            ]

            return bool(blocking), blocking

        load_use = [
            item for item in hazards
            if (
                item["stage"] == "EX"
                and self._is_load(self.pipeline["EX"])
            )
        ]

        return bool(load_use), load_use

    def _forwarding_events(self, consumer):

        if not self.forwarding or consumer is None:
            return []

        _, sources = self._dependencies(consumer)

        events = []
        resolved = set()

        for stage in ("EX", "MEM", "WB"):

            producer = self.pipeline[stage]

            if producer is None:
                continue

            destination, _ = self._dependencies(producer)

            if (
                destination
                and destination in sources
                and destination not in resolved
            ):

                events.append({
                    "type": "FORWARDING",
                    "register": destination,
                    "from_stage": stage,
                    "from": producer["opcode"],
                    "to": consumer["opcode"],
                    "consumer_pc": consumer.get("pc"),
                    "producer_pc": producer.get("pc")
                })

                resolved.add(destination)

        return events

    # ==================================================
    # CPU EXECUTION HISTORY
    # ==================================================

    def _load_execution_history(self, execution_history):

        self._execution_history.clear()

        if execution_history is None:
            self.cpu_execution_linked = False
            return

        self.cpu_execution_linked = True

        for record in execution_history:

            if not isinstance(record, dict):
                continue

            pc = record.get("pc")

            if pc is None:
                continue

            self._execution_history[int(pc)].append(
                deepcopy(record)
            )

    def _attach_cpu_result(self, instruction):

        pc = instruction.get("pc")

        if instruction["opcode"] not in self.BRANCHES:
            return instruction

        records = self._execution_history.get(pc)

        if not records:
            return instruction

        record = records.popleft()
        result = record.get("result")

        if not isinstance(result, dict):
            return instruction

        instruction["actual_taken"] = bool(
            result.get("taken", False)
        )

        instruction["actual_target"] = result.get("target")

        return instruction

    # ==================================================
    # PROGRAM FETCH
    # ==================================================

    @staticmethod
    def _next_valid_pc(instructions, pc):

        while pc < len(instructions):

            if instructions[pc]["opcode"] != "LABEL":
                return pc

            pc += 1

        return pc

    def _fetch_instruction(self, instructions, pc):

        pc = self._next_valid_pc(instructions, pc)

        if pc >= len(instructions):
            return None, pc

        instruction = deepcopy(instructions[pc])
        instruction["pc"] = pc

        self._attach_cpu_result(instruction)

        prediction = self.predict_branch(instruction)
        instruction["branch_prediction"] = prediction

        return instruction, pc

    # ==================================================
    # HISTORY
    # ==================================================

    def _record_cycle(self, stages, events):

        self.cycles += 1

        record = {
            "cycle": self.cycles,
            "stages": {
                stage: deepcopy(stages.get(stage))
                for stage in self.STAGES
            },
            "events": deepcopy(events)
        }

        self.history.append(record)

        return record

    def _public_pipeline(self):

        return {
            stage: deepcopy(self.pipeline[stage])
            for stage in self.STAGES
        }

    # ==================================================
    # MANUAL CYCLE
    # ==================================================

    def run_cycle(self, instruction=None):

        events = []

        if instruction is not None:
            instruction = self._normalize(instruction)

        completed = self.pipeline["WB"]

        if completed is not None:
            self.instructions_completed += 1

        self.pipeline = {
            "IF": instruction,
            "ID": self.pipeline["IF"],
            "EX": self.pipeline["ID"],
            "MEM": self.pipeline["EX"],
            "WB": self.pipeline["MEM"]
        }

        record = self._record_cycle(
            self.pipeline,
            events
        )

        return {
            "cycle": self.cycles,
            "pipeline": self._public_pipeline(),
            "completed": completed,
            "events": events,
            "record": record
        }

    # ==================================================
    # FULL PIPELINE EXECUTION
    # ==================================================

    def run(self, program, execution_history=None):

        self.reset()

        if not isinstance(program, (list, tuple)):
            raise TypeError(
                "Program must be a list or tuple."
            )

        instructions = [
            self._normalize(item)
            for item in program
        ]

        self._load_execution_history(execution_history)

        pc = self._next_valid_pc(instructions, 0)

        max_cycles = max(
            100,
            len(instructions) * 30 + 50
        )

        while (
            pc < len(instructions)
            or any(self.pipeline.values())
        ):

            if self.cycles >= max_cycles:
                raise RuntimeError(
                    "Pipeline execution limit exceeded."
                )

            current = self.pipeline
            events = []

            # WRITEBACK

            completed = current["WB"]

            if completed is not None:

                self.instructions_completed += 1

                events.append({
                    "type": "INSTRUCTION_COMPLETED",
                    "opcode": completed["opcode"],
                    "pc": completed.get("pc")
                })

            # BRANCH RESOLUTION

            branch = current["EX"]
            branch_redirect = None
            flush = False

            if (
                branch is not None
                and branch["opcode"] in self.BRANCHES
            ):

                actual_taken = self._actual_branch_result(
                    branch
                )

                resolution = self.resolve_branch(
                    branch.get("branch_prediction"),
                    actual_taken
                )

                if resolution is not None:

                    events.append({
                        "type": "BRANCH_RESOLUTION",
                        "opcode": branch["opcode"],
                        "pc": branch.get("pc"),
                        **resolution
                    })

                    if resolution["mispredicted"]:

                        flush = True
                        self.pipeline_flushes += 1

                        target = self._branch_target(branch)

                        if actual_taken and target is not None:
                            branch_redirect = target
                        else:
                            branch_redirect = branch["pc"] + 1

                        events.append({
                            "type": "PIPELINE_FLUSH",
                            "redirect_pc": branch_redirect
                        })

                if (
                    actual_taken
                    and branch["opcode"] in {
                        "JMP", "CALL", "RET"
                    }
                ):
                    branch_redirect = self._branch_target(
                        branch
                    )

            # DATA HAZARDS

            consumer = current["ID"]

            all_hazards = self._producer_hazards(
                consumer
            )

            self._count_hazards_once(
                consumer,
                all_hazards
            )

            must_stall, blocking = self._must_stall(
                consumer
            )

            # PIPELINE FLUSH

            if flush:

                next_pipeline = {
                    "IF": None,
                    "ID": None,
                    "EX": None,
                    "MEM": current["EX"],
                    "WB": current["MEM"]
                }

                pc = self._next_valid_pc(
                    instructions,
                    branch_redirect
                )

            # DATA STALL

            elif must_stall:

                self.stalls += 1

                events.append({
                    "type": "DATA_HAZARD_STALL",
                    "hazards": blocking
                })

                next_pipeline = {
                    "IF": current["IF"],
                    "ID": current["ID"],
                    "EX": None,
                    "MEM": current["EX"],
                    "WB": current["MEM"]
                }

            # NORMAL ADVANCE

            else:

                forwarding_events = self._forwarding_events(
                    consumer
                )

                self.forwarding_count += len(
                    forwarding_events
                )

                events.extend(forwarding_events)

                next_pipeline = {
                    "IF": None,
                    "ID": current["IF"],
                    "EX": current["ID"],
                    "MEM": current["EX"],
                    "WB": current["MEM"]
                }

                fetched, fetched_pc = self._fetch_instruction(
                    instructions,
                    pc
                )

                if fetched is not None:

                    next_pipeline["IF"] = fetched

                    events.append({
                        "type": "INSTRUCTION_FETCHED",
                        "opcode": fetched["opcode"],
                        "pc": fetched_pc
                    })

                    self.instructions_fetched += 1

                    prediction = fetched.get(
                        "branch_prediction"
                    )

                    if (
                        prediction is not None
                        and prediction.get("taken") is True
                    ):

                        target = self._branch_target(fetched)

                        if target is not None:
                            pc = self._next_valid_pc(
                                instructions,
                                target
                            )
                        else:
                            pc = fetched_pc + 1

                    else:
                        pc = fetched_pc + 1

            self.pipeline = next_pipeline

            self._record_cycle(
                self.pipeline,
                events
            )

        return self.status()

    # ==================================================
    # PERFORMANCE
    # ==================================================

    def status(self):

        ideal_cycles = (
            self.instructions_completed + len(self.STAGES) - 1
            if self.instructions_completed else 0
        )

        cpi = (
            self.cycles / self.instructions_completed
            if self.instructions_completed else 0
        )

        return {
            "unit": "AEGIS PIPELINE LAB",
            "stages": list(self.STAGES),
            "forwarding_enabled": self.forwarding,
            "branch_prediction_enabled": self.branch_prediction,
            "cpu_execution_linked": self.cpu_execution_linked,
            "cycles": self.cycles,
            "instructions_fetched": self.instructions_fetched,
            "instructions_completed": self.instructions_completed,
            "ideal_cycles": ideal_cycles,
            "CPI": round(cpi, 3),
            "stalls": self.stalls,
            "data_hazards": self.data_hazards,
            "control_hazards": self.control_hazards,
            "forwarding_count": self.forwarding_count,
            "branch_predictions": self.branch_predictions,
            "branch_mispredictions": self.branch_mispredictions,
            "pipeline_flushes": self.pipeline_flushes
        }

    # ==================================================
    # HISTORY
    # ==================================================

    def get_history(self):
        return deepcopy(self.history)


if __name__ == "__main__":

    lab = PipelineLab(
        forwarding=True,
        branch_prediction=True
    )

    program = [
        ("MOV", "RAX", 10),
        ("ADD", "RBX", "RAX", "RCX"),
        ("LOAD", "RDX", "RBX"),
        ("ADD", "RSI", "RDX", "RAX"),
        ("CMP", "RSI", "RAX"),
        {
            "opcode": "JE",
            "operands": [7],
            "actual_taken": True,
            "target": 7
        },
        ("MOV", "RDI", 999),
        ("MOV", "R8", 100),
        ("HLT",)
    ]

    result = lab.run(program)

    print("\nAEGIS PIPELINE SIMULATION")
    print("-" * 50)

    for key, value in result.items():
        print(f"{key}: {value}")

    print("\nCYCLE HISTORY")
    print("-" * 50)

    for cycle in lab.get_history():

        print(
            f"CYCLE {cycle['cycle']}: "
            f"{cycle['stages']}"
        )

        for event in cycle["events"]:
            print("   ", event)
