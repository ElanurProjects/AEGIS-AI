
from datetime import datetime
from collections import deque


class AssemblyPipelineMonitor:

    def __init__(self, max_history=300):

        self.history = deque(maxlen=max_history)

        self.stages = [
            "INPUT",
            "REGISTER_LOAD",
            "FEATURE_EXTRACTION",
            "LOGICAL_ALU",
            "CONTROL_UNIT",
            "OUTPUT"
        ]

        self.total_processed = 0

    def record_pipeline(self, input_data, result):

        self.total_processed += 1

        record = {
            "id": self.total_processed,
            "timestamp": datetime.now().isoformat(
                timespec="milliseconds"
            ),
            "architecture": "CISC x86-64",
            "stages": [
                {
                    "name": stage,
                    "status": "COMPLETED"
                }
                for stage in self.stages
            ],
            "input": input_data,
            "result": result,
            "status": "COMPLETED"
        }

        self.history.append(record)

        return record

    def get_latest(self):
        return self.history[-1] if self.history else None

    def get_history(self):
        return list(reversed(self.history))

    def get_status(self):

        return {
            "architecture": "CISC x86-64",
            "total_processed": self.total_processed,
            "pipeline_stages": len(self.stages),
            "last_execution": self.get_latest()
        }
