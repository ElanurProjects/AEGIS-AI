
from dataclasses import dataclass, field
from typing import Callable
import re


# ==========================================
# ZERO-SHOT / ONE-SHOT / FEW-SHOT
# ==========================================

class LearningMethods:

    LABELS = {
        "security": ["attack", "malware", "virus", "threat", "intrusion"],
        "performance": ["slow", "speed", "benchmark", "latency", "performance"],
        "architecture": ["cpu", "register", "cache", "pipeline", "processor"],
        "ai": ["agent", "model", "training", "neural", "transformer"]
    }

    @classmethod
    def zero_shot(cls, text):
        """Örnek vermeden anahtar kelime tabanlı sınıflandırma."""
        return cls._classify(text)

    @classmethod
    def one_shot(cls, text, example):
        """Her sınıf için bir örnekle basit benzerlik sınıflandırması."""
        return cls._classify(text, [example])

    @classmethod
    def few_shot(cls, text, examples):
        """Verilen örneklerle basit benzerlik sınıflandırması."""
        return cls._classify(text, examples)

    @classmethod
    def _classify(cls, text, examples=None):
        words = set(re.findall(r"\w+", text.lower()))
        scores = {}

        for label, keywords in cls.LABELS.items():
            score = sum(word in words for word in keywords)

            if examples:
                for example in examples:
                    if example.get("label") == label:
                        example_words = set(
                            re.findall(r"\w+", example.get("text", "").lower())
                        )
                        score += len(words & example_words)

            scores[label] = score

        best = max(scores, key=scores.get)

        return {
            "prediction": best if scores[best] > 0 else "unknown",
            "scores": scores,
            "method": "example_based" if examples else "zero_shot_demo"
        }


# ==========================================
# FINE-TUNING / RAG CONCEPT DEMO
# ==========================================

class ModelAdaptationLab:

    @staticmethod
    def compare():
        return {
            "zero_shot": {
                "method": "Model receives instructions without examples.",
                "changes_weights": False
            },
            "few_shot": {
                "method": "Examples are included in the prompt.",
                "changes_weights": False
            },
            "fine_tuning": {
                "method": "Pretrained model is trained further on a dataset.",
                "changes_weights": True
            },
            "RAG": {
                "method": "Relevant external documents are retrieved at inference time.",
                "changes_weights": False
            }
        }

    @staticmethod
    def fine_tuning_demo(training_data):
        """Gerçek model eğitimi değil, eğitim verisi doğrulama demosu."""
        if not training_data:
            return {
                "success": False,
                "message": "Eğitim verisi bulunamadı."
            }

        valid = [
            item for item in training_data
            if "text" in item and "label" in item
        ]

        return {
            "success": len(valid) > 0,
            "training_samples": len(valid),
            "labels": sorted(set(item["label"] for item in valid)),
            "status": "DATASET_READY",
            "note": "Bu demo model ağırlıklarını değiştirmez."
        }


# ==========================================
# ENCODER / DECODER ARCHITECTURES
# ==========================================

class NeuralArchitectureLab:

    @staticmethod
    def compare():
        return {
            "encoder_only": {
                "example": "BERT",
                "purpose": "Input representation and understanding",
                "attention": "Bidirectional"
            },
            "decoder_only": {
                "example": "GPT",
                "purpose": "Autoregressive text generation",
                "attention": "Causal"
            },
            "encoder_decoder": {
                "example": "T5",
                "purpose": "Input-to-output transformation",
                "attention": "Encoder bidirectional, decoder causal"
            }
        }

    @staticmethod
    def explain_attention():
        return {
            "query": "What the token is looking for",
            "key": "What each token offers",
            "value": "Information passed forward",
            "attention": "Weighted combination of value vectors"
        }


# ==========================================
# AI AGENT SYSTEM
# ==========================================

@dataclass
class Agent:
    name: str
    role: str
    action: Callable
    memory: list = field(default_factory=list)

    def run(self, task):
        result = self.action(task)
        self.memory.append({
            "task": task,
            "result": result
        })
        return result


class MultiAgentSystem:

    def __init__(self):
        self.agents = {
            "security": Agent(
                "Security Agent",
                "Threat analysis",
                self.security_task
            ),
            "architecture": Agent(
                "Architecture Agent",
                "Computer architecture analysis",
                self.architecture_task
            ),
            "performance": Agent(
                "Performance Agent",
                "Performance analysis",
                self.performance_task
            )
        }

    @staticmethod
    def security_task(task):
        return {
            "agent": "Security Agent",
            "task": task,
            "result": "Security analysis task received."
        }

    @staticmethod
    def architecture_task(task):
        return {
            "agent": "Architecture Agent",
            "task": task,
            "result": "Architecture analysis task received."
        }

    @staticmethod
    def performance_task(task):
        return {
            "agent": "Performance Agent",
            "task": task,
            "result": "Performance analysis task received."
        }

    def dispatch(self, agent_name, task):
        if agent_name not in self.agents:
            return {
                "success": False,
                "error": "Agent not found."
            }

        return {
            "success": True,
            "result": self.agents[agent_name].run(task)
        }

    def run_all(self, task):
        return {
            name: agent.run(task)
            for name, agent in self.agents.items()
        }

    def status(self):
        return {
            name: {
                "role": agent.role,
                "tasks_completed": len(agent.memory)
            }
            for name, agent in self.agents.items()
        }


# ==========================================
# CENTRAL AI INTELLIGENCE LAB
# ==========================================

class AIIntelligenceLab:

    def __init__(self):
        self.learning = LearningMethods()
        self.adaptation = ModelAdaptationLab()
        self.neural = NeuralArchitectureLab()
        self.multi_agent = MultiAgentSystem()

    def run_demo(self):
        task = "CPU cache performance and processor latency"

        return {
            "zero_shot": self.learning.zero_shot(task),
            "few_shot": self.learning.few_shot(
                task,
                [
                    {
                        "text": "CPU register and cache architecture",
                        "label": "architecture"
                    },
                    {
                        "text": "network intrusion and malware",
                        "label": "security"
                    }
                ]
            ),
            "neural_architectures": self.neural.compare(),
            "attention": self.neural.explain_attention(),
            "agents": self.multi_agent.run_all(task),
            "agent_status": self.multi_agent.status(),
            "adaptation_methods": self.adaptation.compare()
        }


if __name__ == "__main__":
    import json

    lab = AIIntelligenceLab()

    print("AEGIS AI INTELLIGENCE LAB")
    print("=" * 55)

    print(json.dumps(
        lab.run_demo(),
        indent=4,
        ensure_ascii=False
    ))
