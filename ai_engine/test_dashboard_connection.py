
from core.dashboard_data import DashboardData


def test_connection():

    dashboard = DashboardData()
    data = dashboard.get_dashboard_data()

    print("\n========== AEGIS DASHBOARD CONNECTION ==========")

    print("Total Events:", data["total"])
    print("Normal:", data["normal"])
    print("Warning:", data["warning"])
    print("Critical:", data["critical"])

    print("\nLatest Security Events:")

    for event in data["latest_events"]:
        print(
            event["time"],
            "|",
            event["status"],
            "|",
            "Feature Mask:",
            event["feature_mask"],
            "| EAX:",
            event["eax"]
        )

    print("\nCONNECTION TEST COMPLETED")


if __name__ == "__main__":
    test_connection()
