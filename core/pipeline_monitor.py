from datetime import datetime
from collections import deque
from copy import deepcopy


class PipelineMonitor:
    """
    AEGIS AI - Instruction Pipeline Monitor

    FETCH
    DECODE
    REGISTER_LOAD
    ALU_EXECUTION
    CONTROL_DECISION
    WRITE_BACK

    Bu sınıf analiz hattının aşamalarını yazılımsal
    olarak simüle eder; fiziksel CPU pipeline'ını ölçmez.
    """

    STAGES = [
        "FETCH",
        "DECODE",
        "REGISTER_LOAD",
        "ALU_EXECUTION",
        "CONTROL_DECISION",
        "WRITE_BACK"
    ]

    def __init__(self, max_history=300):

        if not isinstance(max_history, int) or max_history < 1:
            raise ValueError(
                "max_history pozitif bir integer olmalıdır."
            )

        self.max_history = max_history
        self.history = deque(maxlen=max_history)

        self.stage_status = {
            stage: "IDLE"
            for stage in self.STAGES
        }

        self.total_cycles = 0
        self.completed_cycles = 0
        self.failed_cycles = 0

        self.last_result = None
        self.last_stage = None

    # -------------------------------------------------
    # PIPELINE EXECUTION
    # -------------------------------------------------

    def start_cycle(self, input_data):

        if not isinstance(input_data, dict):
            raise TypeError(
                "Pipeline input_data dictionary olmalıdır."
            )

        self.total_cycles += 1

        cycle = {
            "cycle": self.total_cycles,

            "timestamp": datetime.now().isoformat(
                timespec="milliseconds"
            ),

            "analysis_type": input_data.get(
                "analysis_type",
                "NETWORK"
            ),

            "input": deepcopy(input_data),

            "stages": [],

            "status": "RUNNING",

            "completed_stage_count": 0,

            "failed_stage": None
        }

        try:

            for stage in self.STAGES:

                self.last_stage = stage

                stage_record = {
                    "name": stage,

                    "status": "ACTIVE",

                    "started_at": datetime.now().isoformat(
                        timespec="milliseconds"
                    )
                }

                self.stage_status[stage] = "ACTIVE"

                # Simulated stage completion.
                stage_record["status"] = "COMPLETED"

                stage_record["completed_at"] = (
                    datetime.now().isoformat(
                        timespec="milliseconds"
                    )
                )

                cycle["stages"].append(stage_record)

                self.stage_status[stage] = "COMPLETED"

                cycle["completed_stage_count"] += 1

            cycle["status"] = "COMPLETED"

            self.completed_cycles += 1

        except Exception as error:

            cycle["status"] = "FAILED"

            cycle["failed_stage"] = self.last_stage

            cycle["error"] = str(error)

            self.failed_cycles += 1

            if self.last_stage:
                self.stage_status[self.last_stage] = "FAILED"

        self.last_result = cycle

        self.history.append(
            deepcopy(cycle)
        )

        return deepcopy(cycle)

    # -------------------------------------------------
    # PIPELINE STATUS
    # -------------------------------------------------

    def get_status(self):

        return {
            "total_cycles": self.total_cycles,

            "completed_cycles": self.completed_cycles,

            "failed_cycles": self.failed_cycles,

            "completion_rate": (
                round(
                    self.completed_cycles
                    / self.total_cycles * 100,
                    2
                )
                if self.total_cycles else 0
            ),

            "stages": dict(self.stage_status),

            "last_stage": self.last_stage,

            "last_result": deepcopy(
                self.last_result
            )
        }

    # -------------------------------------------------
    # PIPELINE HISTORY
    # -------------------------------------------------

    def get_history(self, limit=None):

        records = list(self.history)

        if limit is not None:

            if not isinstance(limit, int) or limit < 0:
                raise ValueError(
                    "History limit negatif olamaz."
                )

            records = records[-limit:] if limit else []

        return list(
            reversed(deepcopy(records))
        )

    # -------------------------------------------------
    # STAGE INFORMATION
    # -------------------------------------------------

    def get_stage_names(self):

        return list(self.STAGES)

    def get_stage_status(self):

        return dict(self.stage_status)

    # -------------------------------------------------
    # RESET
    # -------------------------------------------------

    def reset(self):

        self.history.clear()

        self.total_cycles = 0
        self.completed_cycles = 0
        self.failed_cycles = 0

        self.last_result = None
        self.last_stage = None

        self.stage_status = {
            stage: "IDLE"
            for stage in self.STAGES
        }
