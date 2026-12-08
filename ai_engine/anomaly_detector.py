
import numpy as np

from sklearn.ensemble import IsolationForest


class AnomalyDetector:
    """
    AEGIS AI - Network Anomaly Detection Engine

    Isolation Forest tabanlı anomali tespiti.

    Özellikler:
    - Paket boyutu analizi
    - Paket hızı analizi
    - Başarısız bağlantı göstergesi
    - Şüpheli port göstergesi
    - Tekrarlanabilir sentetik eğitim verisi
    - Assembly analizinden bağımsız AI değerlendirmesi

    Önemli:
    Model sentetik normal trafik verisiyle eğitilir.
    Gerçek ağ verileriyle doğrulanmış bir üretim modeli değildir.
    """

    FEATURE_NAMES = [
        "packet_size",
        "packet_rate",
        "failed_connections",
        "unusual_port",
    ]

    def __init__(self):

        self.model = IsolationForest(
            n_estimators=150,
            contamination=0.08,
            random_state=42,
            n_jobs=-1,
        )

        self.is_trained = False
        self.training_samples = 0

        self.train()

    # ---------------------------------------------------------
    # TRAINING DATA
    # ---------------------------------------------------------

    @staticmethod
    def generate_training_data():

        """
        Sentetik normal ağ trafiği üretir.

        Bu veri gerçek kurumsal ağ trafiği değildir.
        Modelin başlangıç eğitim ve demo amacıyla kullanılır.
        """

        rng = np.random.default_rng(42)

        sample_count = 3000

        packet_size = rng.normal(
            loc=600,
            scale=150,
            size=sample_count
        )

        packet_rate = rng.normal(
            loc=250,
            scale=80,
            size=sample_count
        )

        failed_connections = rng.poisson(
            lam=1,
            size=sample_count
        )

        unusual_port = rng.choice(
            [0, 1],
            size=sample_count,
            p=[0.97, 0.03]
        )

        packet_size = np.clip(
            packet_size,
            40,
            1500
        )

        packet_rate = np.clip(
            packet_rate,
            1,
            1000
        )

        failed_connections = np.clip(
            failed_connections,
            0,
            10
        )

        data = np.column_stack((
            packet_size,
            packet_rate,
            failed_connections,
            unusual_port
        ))

        return data.astype(np.float64)

    # ---------------------------------------------------------
    # MODEL TRAINING
    # ---------------------------------------------------------

    def train(self):

        training_data = self.generate_training_data()

        self.model.fit(training_data)

        self.training_samples = len(training_data)

        self.is_trained = True

        return {
            "status": "TRAINED",
            "algorithm": "Isolation Forest",
            "training_samples": self.training_samples,
            "features": self.FEATURE_NAMES.copy(),
        }

    # ---------------------------------------------------------
    # INPUT VALIDATION
    # ---------------------------------------------------------

    @staticmethod
    def _safe_number(value, name):

        try:

            number = float(value)

        except (TypeError, ValueError, OverflowError) as error:

            raise ValueError(
                f"{name} must be numeric."
            ) from error

        if not np.isfinite(number):
            raise ValueError(
                f"{name} must be finite."
            )

        if number < 0:
            raise ValueError(
                f"{name} cannot be negative."
            )

        return number

    def _prepare_features(
        self,
        packet_size,
        packet_rate,
        failed_connections,
        unusual_port
    ):

        values = [
            self._safe_number(
                packet_size,
                "packet_size"
            ),

            self._safe_number(
                packet_rate,
                "packet_rate"
            ),

            self._safe_number(
                failed_connections,
                "failed_connections"
            ),

            self._safe_number(
                unusual_port,
                "unusual_port"
            ),
        ]

        values[3] = float(values[3] > 0)

        return np.asarray(
            [values],
            dtype=np.float64
        )

    # ---------------------------------------------------------
    # FEATURE EXTRACTION
    # ---------------------------------------------------------

    def _read_input(
        self,
        packet_size,
        packet_rate,
        failed_connections,
        unusual_port
    ):

        if isinstance(packet_size, dict):

            features = packet_size

            return (
                features.get("packet_size", 0),
                features.get("packet_rate", 0),
                features.get("failed_connections", 0),
                features.get("unusual_port", 0),
            )

        if isinstance(packet_size, (list, tuple, np.ndarray)):

            values = list(packet_size)

            if len(values) != 4:
                raise ValueError(
                    "AI input must contain exactly four features."
                )

            return tuple(values)

        if (
            packet_rate is None
            or failed_connections is None
            or unusual_port is None
        ):

            raise ValueError(
                "All four network features are required."
            )

        return (
            packet_size,
            packet_rate,
            failed_connections,
            unusual_port,
        )

    # ---------------------------------------------------------
    # ANOMALY ANALYSIS
    # ---------------------------------------------------------

    def analyze(
        self,
        packet_size,
        packet_rate=None,
        failed_connections=None,
        unusual_port=None
    ):

        """
        Ağ trafiğini analiz eder.

        Kullanım şekilleri:

        analyze({
            "packet_size": 1600,
            "packet_rate": 1500,
            "failed_connections": 15,
            "unusual_port": 1
        })

        veya:

        analyze(1600, 1500, 15, 1)
        """

        if not self.is_trained:
            self.train()

        values = self._read_input(
            packet_size,
            packet_rate,
            failed_connections,
            unusual_port
        )

        traffic = self._prepare_features(*values)

        prediction = int(
            self.model.predict(traffic)[0]
        )

        score = float(
            self.model.decision_function(traffic)[0]
        )

        is_anomaly = prediction == -1

        status = (
            "ANOMALY"
            if is_anomaly
            else "NORMAL"
        )

        explanations = []

        size = traffic[0][0]
        rate = traffic[0][1]
        failed = traffic[0][2]
        unusual = traffic[0][3]

        if size > 1400:
            explanations.append(
                "Large packet size indicator"
            )

        if rate > 1000:
            explanations.append(
                "High packet rate indicator"
            )

        if failed > 10:
            explanations.append(
                "High failed connection indicator"
            )

        if unusual:
            explanations.append(
                "Unusual port indicator"
            )

        if is_anomaly and not explanations:
            explanations.append(
                "The traffic pattern differs from the learned baseline."
            )

        if not is_anomaly:
            explanations.append(
                "The traffic pattern is within the model's learned baseline."
            )

        return {
            "available": True,

            "status": status,

            "is_anomaly": is_anomaly,

            "prediction": prediction,

            "anomaly_score": round(score, 4),

            "algorithm": "Isolation Forest",

            "engine": "AI Anomaly Detection",

            "explanation": explanations,

            "features": {
                "packet_size": int(size),
                "packet_rate": int(rate),
                "failed_connections": int(failed),
                "unusual_port": int(unusual),
            },

            "training_samples": self.training_samples,

            "training_source": "SYNTHETIC_BASELINE",
        }

    # ---------------------------------------------------------
    # COMPATIBILITY METHODS
    # ---------------------------------------------------------

    def detect(self, *args, **kwargs):
        return self.analyze(*args, **kwargs)

    def predict_anomaly(self, *args, **kwargs):
        return self.analyze(*args, **kwargs)

    def predict(self, *args, **kwargs):
        return self.analyze(*args, **kwargs)

    # ---------------------------------------------------------
    # MODEL STATUS
    # ---------------------------------------------------------

    def get_status(self):

        return {
            "available": self.is_trained,

            "algorithm": "Isolation Forest",

            "training_samples": self.training_samples,

            "features": self.FEATURE_NAMES.copy(),

            "training_source": "SYNTHETIC_BASELINE",
        }


# =========================================================
# MAIN
# =========================================================

if __name__ == "__main__":

    detector = AnomalyDetector()

    print("=" * 65)
    print("       AEGIS AI - ANOMALY DETECTION ENGINE")
    print("=" * 65)

    print("\nMODEL STATUS")
    print(detector.get_status())

    print("\nNORMAL TRAFFIC TEST")

    normal_result = detector.analyze(
        600,
        250,
        1,
        0
    )

    print(normal_result)

    print("\nSUSPICIOUS TRAFFIC TEST")

    suspicious_result = detector.analyze(
        1600,
        1500,
        15,
        1
    )

    print(suspicious_result)

    print("\nDICTIONARY INPUT TEST")

    dictionary_result = detector.analyze({
        "packet_size": 1600,
        "packet_rate": 1500,
        "failed_connections": 15,
        "unusual_port": 1,
    })

    print(dictionary_result)

    print("\n" + "=" * 65)
