
import os
import tempfile
import unittest

from PIL import Image, ImageDraw

from core.aegis_controller import AegisController
from ai_engine.aegis_execution_feedback import AegisExecutionFeedback


class TestAegisAutonomousPipeline(unittest.TestCase):

    @classmethod
    def setUpClass(cls):
        cls.controller = AegisController()

    def run_pipeline(self, input_type, data):
        result = self.controller.ai_route_and_execute(input_type, data)

        self.assertEqual(result["status"], "MUX_EXECUTION_COMPLETED")
        self.assertEqual(result["ai_selected_path"], result["mux_selected_path"])
        self.assertEqual(result["engine_invocations"], 1)
        self.assertEqual(result["feature_result"]["status"],
                         "FEATURE_EXTRACTION_COMPLETED")
        self.assertEqual(result["final_reasoning"]["reasoning_status"],
                         "REASONING_COMPLETED")
        self.assertEqual(result["feedback"]["status"], "FEEDBACK_COMPLETED")
        self.assertTrue(result["feedback"]["execution_success"])
        self.assertTrue(result["feedback"]["route_consistent"])
        self.assertTrue(result["feedback"]["single_engine_execution"])
        self.assertTrue(result["feedback"]["feature_analysis_completed"])
        self.assertTrue(result["feedback"]["final_reasoning_completed"])
        self.assertFalse(result["feedback"]["retry_authorized"])
        self.assertEqual(result["security_verdict"], "NOT_DECIDED")

        return result

    def test_01_url_pipeline(self):
        result = self.run_pipeline(
            "url", "http://192.168.1.10/login"
        )
        self.assertEqual(result["mux_selected_path"], "URL_SECURITY_ANALYSIS")

    def test_02_text_pipeline(self):
        result = self.run_pipeline(
            "text",
            "Urgent! Verify your password immediately at http://example.com"
        )
        self.assertEqual(result["mux_selected_path"], "TEXT_THREAT_ANALYSIS")

    def test_03_network_pipeline(self):
        result = self.run_pipeline(
            "network_packet",
            {
                "packet_size": 512,
                "packet_rate": 10,
                "failed_connections": 2,
                "unusual_port": 1
            }
        )
        self.assertEqual(result["mux_selected_path"], "NETWORK_THREAT_ANALYSIS")

    def test_04_image_pipeline(self):
        fd, image_path = tempfile.mkstemp(suffix=".png")
        os.close(fd)

        try:
            image = Image.new("RGB", (900, 300), "white")
            draw = ImageDraw.Draw(image)
            draw.text(
                (25, 70),
                "SECURITY ALERT - Verify your password immediately",
                fill="black"
            )
            draw.text(
                (25, 130),
                "Visit https://example.com/login",
                fill="black"
            )
            image.save(image_path)

            result = self.run_pipeline("image", image_path)
            self.assertEqual(
                result["mux_selected_path"],
                "IMAGE_CONTENT_ANALYSIS"
            )
        finally:
            if os.path.exists(image_path):
                os.remove(image_path)


class TestExecutionFeedback(unittest.TestCase):

    def setUp(self):
        self.engine = AegisExecutionFeedback()
        self.base = {
            "execution_result": {"status": "PERCEPTION_COMPLETED"},
            "feature_result": {
                "status": "FEATURE_EXTRACTION_COMPLETED"
            },
            "final_reasoning": {
                "reasoning_status": "REASONING_COMPLETED",
                "uncertainties": [],
                "concerns": []
            },
            "selected_path": "URL_SECURITY_ANALYSIS",
            "mux_path": "URL_SECURITY_ANALYSIS",
            "engine_invocations": 1
        }

    def evaluate(self, **changes):
        args = dict(self.base)
        args.update(changes)
        return self.engine.evaluate(**args)

    def test_05_success(self):
        result = self.evaluate()
        self.assertTrue(result["execution_success"])
        self.assertFalse(result["retry_required"])

    def test_06_engine_failure(self):
        result = self.evaluate(
            execution_result={"status": "EXECUTION_FAILED"}
        )
        self.assertFalse(result["execution_success"])
        self.assertTrue(result["retry_required"])
        self.assertFalse(result["retry_authorized"])

    def test_07_mux_mismatch(self):
        result = self.evaluate(mux_path="TEXT_THREAT_ANALYSIS")
        self.assertFalse(result["route_consistent"])
        self.assertIn("AI_MUX_PATH_MISMATCH", result["issues"])

    def test_08_uncertainty(self):
        result = self.evaluate(
            final_reasoning={
                "reasoning_status": "REASONING_COMPLETED",
                "uncertainties": ["Insufficient evidence"],
                "concerns": []
            }
        )
        self.assertTrue(result["review_required"])
        self.assertFalse(result["retry_required"])

    def test_09_multiple_invocations(self):
        result = self.evaluate(engine_invocations=2)
        self.assertFalse(result["single_engine_execution"])
        self.assertFalse(result["retry_authorized"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
