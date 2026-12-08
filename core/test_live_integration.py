
from pprint import pprint

from core.aegis_controller import AegisController


def main():

    controller = AegisController()

    # --------------------------------------------------
    # CONTROLLED LAB PACKET
    # --------------------------------------------------

    test_packet = {
        "timestamp": "2026-12-02T19:00:00+03:00",

        "source_ip": "192.168.1.10",

        "destination_ip": "192.168.1.20",

        "protocol": "TCP",

        "packet_size": 1500,

        "packet_rate": 1200,

        "failed_connections": 12,

        "source_port": 51000,

        "destination_port": 443,

        "tcp_flags": "S",

        "ttl": 64,

        "unusual_port": 0,

        "capture_source": "LAB",

        "analysis_source": "LAB"
    }

    print("=" * 70)
    print("       AEGIS AI - ASSEMBLY + AI INTEGRATION")
    print("=" * 70)

    print("\n[1] TEST PACKET")
    pprint(test_packet)

    # --------------------------------------------------
    # ANALYSIS
    # --------------------------------------------------

    print("\n[2] STARTING ANALYSIS")

    report = controller.analyze_packet(
        test_packet
    )

    if not isinstance(report, dict):
        raise RuntimeError(
            "Controller returned an invalid report."
        )

    # --------------------------------------------------
    # PACKET INFORMATION
    # --------------------------------------------------

    packet = report.get(
        "packet",
        test_packet
    )

    print("\n[3] NETWORK INFORMATION")

    print("Source IP:", packet.get("source_ip", "UNKNOWN"))

    print(
        "Destination IP:",
        packet.get("destination_ip", "UNKNOWN")
    )

    print("Protocol:", packet.get("protocol", "UNKNOWN"))

    print(
        "Analysis Source:",
        packet.get(
            "analysis_source",
            report.get("analysis_source", "LAB")
        )
    )

    # --------------------------------------------------
    # FEATURE EXTRACTION
    # --------------------------------------------------

    print("\n[4] FEATURE EXTRACTION")

    pprint(
        report.get(
            "features",
            packet.get("features", {})
        )
    )

    # --------------------------------------------------
    # ASSEMBLY ENGINE
    # --------------------------------------------------

    print("\n[5] CISC x86-64 ASSEMBLY")

    assembly = report.get("assembly", {})

    pprint(assembly)

    if not isinstance(assembly, dict):
        raise RuntimeError(
            "Assembly result is invalid."
        )

    if not assembly.get("available", False):
        raise RuntimeError(
            "Assembly DLL is unavailable. "
            "Real Assembly execution was not confirmed."
        )

    print(
        "Assembly Engine:",
        assembly.get("engine", "UNKNOWN")
    )

    print(
        "Feature Mask:",
        assembly.get("feature_mask", "UNKNOWN")
    )

    print(
        "Assembly Decision:",
        assembly.get("decision", "UNKNOWN")
    )

    print(
        "Assembly Risk:",
        assembly.get("risk_score", "UNKNOWN")
    )

    # --------------------------------------------------
    # AI ENGINE
    # --------------------------------------------------

    print("\n[6] ARTIFICIAL INTELLIGENCE")

    ai_result = report.get("ai", {})

    pprint(ai_result)

    # --------------------------------------------------
    # FINAL DECISION
    # --------------------------------------------------

    print("\n[7] FINAL SECURITY DECISION")

    print(
        "Decision:",
        report.get("decision_name", "UNKNOWN")
    )

    print(
        "Combined Risk:",
        report.get("combined_risk", "UNKNOWN")
    )

    print(
        "Threat:",
        report.get("is_threat", "UNKNOWN")
    )

    # --------------------------------------------------
    # COMPUTER ARCHITECTURE
    # --------------------------------------------------

    print("\n[8] COMPUTER ARCHITECTURE")

    architecture = report.get(
        "architecture",
        {}
    )

    pprint(architecture)

    # --------------------------------------------------
    # SYSTEM STATISTICS
    # --------------------------------------------------

    print("\n[9] SYSTEM STATISTICS")

    pprint(
        controller.get_statistics()
    )

    # --------------------------------------------------
    # COMPLETION
    # --------------------------------------------------

    print("\n" + "=" * 70)
    print("AEGIS AI INTEGRATION TEST FINISHED")
    print("Assembly execution confirmed by report.")
    print("Traffic source: CONTROLLED LAB")
    print("=" * 70)


if __name__ == "__main__":
    main()

