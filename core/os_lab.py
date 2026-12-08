
from collections import deque
from threading import Lock, Semaphore


class Process:
    def __init__(self, pid, burst, priority=1, arrival=0):
        self.pid = pid
        self.burst = burst
        self.remaining = burst
        self.priority = priority
        self.arrival = arrival
        self.waiting = 0
        self.turnaround = 0


class Scheduler:

    @staticmethod
    def run(processes, algorithm="FCFS", quantum=2):
        jobs = [
            Process(**p) for p in processes
        ]

        if not jobs:
            return {"error": "No processes"}

        algorithm = algorithm.upper()
        time = 0
        completed = []
        timeline = []

        if algorithm in ("FCFS", "SJF", "PRIORITY"):
            if algorithm == "FCFS":
                jobs.sort(key=lambda p: (p.arrival, p.pid))
            elif algorithm == "SJF":
                jobs.sort(key=lambda p: (p.burst, p.arrival))
            else:
                jobs.sort(key=lambda p: (p.priority, p.arrival))

            for p in jobs:
                if time < p.arrival:
                    time = p.arrival

                start = time
                time += p.burst
                p.waiting = start - p.arrival
                p.turnaround = time - p.arrival

                timeline.append({
                    "pid": p.pid,
                    "start": start,
                    "finish": time
                })

                completed.append(p)

        elif algorithm == "ROUND_ROBIN":
            if quantum < 1:
                raise ValueError("Quantum must be positive")

            jobs.sort(key=lambda p: (p.arrival, p.pid))
            ready = deque()
            pending = deque(jobs)
            active = None

            while pending or ready or active:
                while pending and pending[0].arrival <= time:
                    ready.append(pending.popleft())

                if active is None:
                    if not ready:
                        time = pending[0].arrival
                        continue
                    active = ready.popleft()

                start = time
                duration = min(quantum, active.remaining)
                active.remaining -= duration
                time += duration

                timeline.append({
                    "pid": active.pid,
                    "start": start,
                    "finish": time
                })

                while pending and pending[0].arrival <= time:
                    ready.append(pending.popleft())

                if active.remaining == 0:
                    active.turnaround = time - active.arrival
                    active.waiting = active.turnaround - active.burst
                    completed.append(active)
                    active = None
                else:
                    ready.append(active)
                    active = None

        else:
            raise ValueError("Unknown scheduling algorithm")

        return {
            "algorithm": algorithm,
            "timeline": timeline,
            "processes": [
                {
                    "pid": p.pid,
                    "waiting": p.waiting,
                    "turnaround": p.turnaround
                }
                for p in sorted(completed, key=lambda x: x.pid)
            ],
            "average_waiting": sum(p.waiting for p in completed) / len(completed),
            "average_turnaround": sum(p.turnaround for p in completed) / len(completed)
        }


class SynchronizationLab:

    def __init__(self):
        self.mutex = Lock()
        self.semaphore = Semaphore(2)

    def mutex_test(self):
        with self.mutex:
            return {"mutex": "LOCKED", "result": "CRITICAL_SECTION_ACCESSED"}

    def semaphore_test(self):
        with self.semaphore:
            return {"semaphore": "ACQUIRED", "capacity": 2}


class DeadlockLab:

    @staticmethod
    def detect(wait_graph):
        visited = set()
        active = set()

        def dfs(node):
            visited.add(node)
            active.add(node)

            for neighbor in wait_graph.get(node, []):
                if neighbor not in visited:
                    if dfs(neighbor):
                        return True
                elif neighbor in active:
                    return True

            active.remove(node)
            return False

        for node in wait_graph:
            if node not in visited:
                if dfs(node):
                    return {
                        "deadlock": True,
                        "reason": "Circular wait detected"
                    }

        return {
            "deadlock": False,
            "reason": "No circular wait detected"
        }


class OSLab:

    def __init__(self):
        self.sync = SynchronizationLab()
        self.deadlock = DeadlockLab()

    def status(self):
        return {
            "module": "AEGIS OS LAB",
            "features": [
                "FCFS",
                "SJF",
                "PRIORITY",
                "ROUND_ROBIN",
                "MUTEX",
                "SEMAPHORE",
                "DEADLOCK_DETECTION"
            ]
        }


if __name__ == "__main__":
    import json

    processes = [
        {"pid": 1, "burst": 7, "priority": 2, "arrival": 0},
        {"pid": 2, "burst": 4, "priority": 1, "arrival": 1},
        {"pid": 3, "burst": 3, "priority": 3, "arrival": 2}
    ]

    results = {
        "FCFS": Scheduler.run(processes, "FCFS"),
        "SJF": Scheduler.run(processes, "SJF"),
        "PRIORITY": Scheduler.run(processes, "PRIORITY"),
        "ROUND_ROBIN": Scheduler.run(processes, "ROUND_ROBIN", quantum=2),
        "DEADLOCK": DeadlockLab.detect({
            "P1": ["P2"],
            "P2": ["P3"],
            "P3": ["P1"]
        }),
        "MUTEX": SynchronizationLab().mutex_test(),
        "SEMAPHORE": SynchronizationLab().semaphore_test()
    }

    print(json.dumps(results, indent=2))
