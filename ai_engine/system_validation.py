
from ai_engine.assembly_bridge import (
    run_assembly_pipeline,
    run_visual_assembly
)


class SystemValidator:

    def __init__(self):
        self.results = []

    def validate_network_scenarios(self):

        scenarios = [
            {
                "name": "NORMAL TRAFFIC",
                "input": (500, 100, 0, 0),
                "expected": "NORMAL"
            },
            {
                "name": "SUSPICIOUS PACKET SIZE",
                "input": (1600, 100, 0, 0),
                "expected": "WARNING"
            },
            {
                "name": "HIGH NETWORK RATE",
                "input": (500, 1500, 0, 0),
                "expected": "WARNING"
            },
            {
                "name": "MULTIPLE ATTACK INDICATORS",
                "input": (1600, 1500, 15, 1),
                "expected": "CRITICAL"
            }
        ]

        decisions = {
            0: "NORMAL",
            1: "WARNING",
            2: "CRITICAL"
        }

        self.results = []

        for scenario in scenarios:

            result = run_assembly_pipeline(
                *scenario["input"]
            )

            actual = decisions.get(
                result["decision"],
                "UNKNOWN"
            )

            self.results.append({
                "scenario": scenario["name"],
                "expected": scenario["expected"],
                "actual": actual,
                "passed": actual == scenario["expected"],
                "feature_mask": result["feature_mask"]
            })

        return self.results

    def validate_visual_scenarios(self):

        scenarios = [
            ("NO INDICATORS", (0, 0, 0, 0), "NORMAL"),
            ("PHISHING", (1, 0, 0, 0), "WARNING"),
            ("MULTIPLE INDICATORS", (1, 1, 1, 0), "CRITICAL"),
            ("ALL INDICATORS", (1, 1, 1, 1), "CRITICAL")
        ]

        results = []

        for name, inputs, expected in scenarios:

            result = run_visual_assembly(*inputs)

            actual = result["decision_name"]

            results.append({
                "scenario": name,
                "expected": expected,
                "actual": actual,
                "passed": actual == expected,
                "feature_mask": result["feature_mask"]
            })

        self.results.extend(results)

        return results

    def get_summary(self):

        total = len(self.results)
        passed = sum(
            1 for result in self.results
            if result["passed"]
        )

        return {
            "total": total,
            "passed": passed,
            "failed": total - passed,
            "success_rate": (
                round(passed / total * 100, 2)
                if total else 0
            ),
            "status": (
                "READY" if total and passed == total
                else "CHECK REQUIRED"
            )
        }

