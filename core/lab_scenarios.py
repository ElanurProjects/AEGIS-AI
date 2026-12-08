from datetime import datetime


class AegisLabScenarios:
    """
    AEGIS AI - Controlled Cybersecurity Laboratory

    Kontrollü test senaryoları üretir.
    Gerçek ağa paket göndermez.
    Olayları doğrudan AEGIS analiz hattına aktarır.

    Amaç:
    - Normal trafik analizi
    - Paket boyutu anomalisi
    - Paket hızı anomalisi
    - Başarısız bağlantı anomalisi
    - Çoklu özellik anomalisi
    - Assembly feature mask ve control unit analizi
    """

    SCENARIOS = [

        {
            "name": "NORMAL_TRAFFIC",
            "description": "Normal HTTPS web trafiği",
            "expected_feature_mask": 0,
            "expected_decision": "NORMAL",

            "packet": {
                "src_ip": "192.168.1.10",
                "dst_ip": "142.250.185.14",
                "source_ip": "192.168.1.10",
                "destination_ip": "142.250.185.14",

                "protocol": "TCP",
                "src_port": 51000,
                "dst_port": 443,
                "source_port": 51000,
                "destination_port": 443,

                "packet_size": 650,
                "packet_rate": 25,
                "failed_connections": 0,
                "unusual_port": 0,

                "analysis_source": "LAB",
            },
        },

        {
            "name": "LARGE_PACKET",
            "description": "Olağandışı büyüklükte paket",
            "expected_feature_mask": 1,
            "expected_decision": "WARNING",

            "packet": {
                "src_ip": "192.168.1.20",
                "dst_ip": "192.168.1.1",
                "source_ip": "192.168.1.20",
                "destination_ip": "192.168.1.1",

                "protocol": "TCP",
                "src_port": 52000,
                "dst_port": 443,
                "source_port": 52000,
                "destination_port": 443,

                "packet_size": 1600,
                "packet_rate": 25,
                "failed_connections": 0,
                "unusual_port": 0,

                "analysis_source": "LAB",
            },
        },

        {
            "name": "HIGH_PACKET_RATE",
            "description": "Yüksek paket hızı anomalisi",
            "expected_feature_mask": 2,
            "expected_decision": "WARNING",

            "packet": {
                "src_ip": "192.168.1.30",
                "dst_ip": "192.168.1.1",
                "source_ip": "192.168.1.30",
                "destination_ip": "192.168.1.1",

                "protocol": "UDP",
                "src_port": 53000,
                "dst_port": 53,
                "source_port": 53000,
                "destination_port": 53,

                "packet_size": 900,
                "packet_rate": 1500,
                "failed_connections": 0,
                "unusual_port": 0,

                "analysis_source": "LAB",
            },
        },

        {
            "name": "FAILED_CONNECTIONS",
            "description": "Çok sayıda başarısız bağlantı",
            "expected_feature_mask": 4,
            "expected_decision": "WARNING",

            "packet": {
                "src_ip": "192.168.1.40",
                "dst_ip": "192.168.1.1",
                "source_ip": "192.168.1.40",
                "destination_ip": "192.168.1.1",

                "protocol": "TCP",
                "src_port": 54000,
                "dst_port": 22,
                "source_port": 54000,
                "destination_port": 22,

                "packet_size": 700,
                "packet_rate": 80,
                "failed_connections": 15,
                "unusual_port": 0,

                "analysis_source": "LAB",
            },
        },

        {
            "name": "MULTI_FEATURE_ANOMALY",
            "description": "Birden fazla risk göstergesinin birleşimi",
            "expected_feature_mask": 15,
            "expected_decision": "CRITICAL",

            "packet": {
                "src_ip": "192.168.1.50",
                "dst_ip": "192.168.1.1",
                "source_ip": "192.168.1.50",
                "destination_ip": "192.168.1.1",

                "protocol": "TCP",
                "src_port": 55000,
                "dst_port": 4444,
                "source_port": 55000,
                "destination_port": 4444,

                "packet_size": 1800,
                "packet_rate": 1600,
                "failed_connections": 18,
                "unusual_port": 1,

                "analysis_source": "LAB",
            },
        },
    ]

    # ---------------------------------------------------------
    # ALL SCENARIOS
    # ---------------------------------------------------------

    @staticmethod
    def get_scenarios():

        return [
            {
                "name": scenario["name"],
                "description": scenario["description"],
                "expected_feature_mask": (
                    scenario["expected_feature_mask"]
                ),
                "expected_decision": (
                    scenario["expected_decision"]
                ),
                "packet": dict(scenario["packet"]),
            }
            for scenario in AegisLabScenarios.SCENARIOS
        ]

    # ---------------------------------------------------------
    # SCENARIO BY NAME
    # ---------------------------------------------------------

    @staticmethod
    def get_scenario(name):

        for scenario in AegisLabScenarios.SCENARIOS:

            if scenario["name"] == name:

                packet = dict(scenario["packet"])

                packet["timestamp"] = (
                    datetime.now().isoformat(
                        timespec="seconds"
                    )
                )

                packet["analysis_source"] = "LAB"

                packet["scenario_name"] = (
                    scenario["name"]
                )

                packet["scenario_description"] = (
                    scenario["description"]
                )

                packet["expected_feature_mask"] = (
                    scenario["expected_feature_mask"]
                )

                packet["expected_decision"] = (
                    scenario["expected_decision"]
                )

                return packet

        raise ValueError(
            f"Senaryo bulunamadı: {name}"
        )

    # ---------------------------------------------------------
    # SCENARIO COUNT
    # ---------------------------------------------------------

    @staticmethod
    def get_scenario_count():

        return len(AegisLabScenarios.SCENARIOS)

    # ---------------------------------------------------------
    # SCENARIO NAMES
    # ---------------------------------------------------------

    @staticmethod
    def get_scenario_names():

        return [
            scenario["name"]
            for scenario in AegisLabScenarios.SCENARIOS
        ]