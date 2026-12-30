import os
import pathlib
import subprocess
import tempfile
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
PROMOTE = ROOT / "scripts" / "promote-image-tags.sh"
SERVICES = ("payment", "ledger", "risk", "notification")
NAMES = {
    "payment": "payment-edsa-svc",
    "ledger": "ledger-edsa-svc",
    "risk": "risk-soa-svc",
    "notification": "notification-eda-svc",
}


class PromotionScriptTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.repo = pathlib.Path(self.temp.name)
        subprocess.run(["git", "init", "-q", str(self.repo)], check=True)
        subprocess.run(["git", "-C", str(self.repo), "config", "user.name", "Promotion tests"], check=True)
        subprocess.run(["git", "-C", str(self.repo), "config", "user.email", "tests@example.invalid"], check=True)
        (self.repo / "values-default.yaml").write_text(
            self.values({name: f"2.0.{i}" for i, name in enumerate(SERVICES)}),
            encoding="utf-8",
        )
        (self.repo / "Chart.yaml").write_text(
            self.chart({name: "1.0.0" for name in SERVICES}), encoding="utf-8"
        )
        subprocess.run(["git", "-C", str(self.repo), "add", "values-default.yaml", "Chart.yaml"], check=True)
        subprocess.run(["git", "-C", str(self.repo), "commit", "-qm", "source image tags"], check=True)
        self.source_ref = subprocess.check_output(
            ["git", "-C", str(self.repo), "rev-parse", "HEAD"], text=True
        ).strip()

    def tearDown(self):
        self.temp.cleanup()

    @staticmethod
    def values(tags, omit=()):
        lines = ["aegispay-chart:", "  services:"]
        for name in SERVICES:
            lines.extend([f"    {name}:", f"      name: aegispay-{NAMES[name]}"])
            if name not in omit:
                lines.append(f"      imageTag: {tags.get(name, '1.0.0')}")
        return "\n".join(lines) + "\n"

    @staticmethod
    def chart(tags):
        lines = ["apiVersion: v2", "annotations:"]
        for name in SERVICES:
            lines.append(f'  aegispay.io/{NAMES[name]}: "{tags[name]}"')
        return "\n".join(lines) + "\n"

    def set_target(self, values=None, chart=None):
        (self.repo / "values-default.yaml").write_text(
            values if values is not None else self.values({name: "1.0.0" for name in SERVICES}),
            encoding="utf-8",
        )
        (self.repo / "Chart.yaml").write_text(
            chart if chart is not None else self.chart({name: "1.0.0" for name in SERVICES}),
            encoding="utf-8",
        )

    def run_promote(self, service="all"):
        return subprocess.run(
            ["bash", str(PROMOTE), self.source_ref, service],
            env={**os.environ, "TARGET_ROOT": str(self.repo)},
            text=True,
            capture_output=True,
        )

    def test_single_service_promotion_does_not_change_other_services(self):
        self.set_target()
        result = self.run_promote("payment")
        self.assertEqual(result.returncode, 0, result.stderr)
        values = (self.repo / "values-default.yaml").read_text(encoding="utf-8")
        chart = (self.repo / "Chart.yaml").read_text(encoding="utf-8")
        self.assertIn('imageTag: "2.0.0"', values)
        self.assertIn('aegispay.io/payment-edsa-svc: "2.0.0"', chart)
        self.assertIn('aegispay.io/ledger-edsa-svc: "1.0.0"', chart)

    def test_all_services_are_promoted(self):
        self.set_target()
        result = self.run_promote("all")
        self.assertEqual(result.returncode, 0, result.stderr)
        values = (self.repo / "values-default.yaml").read_text(encoding="utf-8")
        for index, name in enumerate(SERVICES):
            self.assertIn(f'imageTag: "2.0.{index}"', values)

    def test_single_quoted_source_tag_is_normalized(self):
        source = self.values({name: "2.0.0" for name in SERVICES}).replace(
            "imageTag: 2.0.0", "imageTag: '2.0.0'", 1
        )
        (self.repo / "values-default.yaml").write_text(source, encoding="utf-8")
        subprocess.run(["git", "-C", str(self.repo), "add", "values-default.yaml"], check=True)
        subprocess.run(["git", "-C", str(self.repo), "commit", "-qm", "single quoted source"], check=True)
        self.source_ref = subprocess.check_output(
            ["git", "-C", str(self.repo), "rev-parse", "HEAD"], text=True
        ).strip()
        self.set_target()
        result = self.run_promote("payment")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('imageTag: "2.0.0"', (self.repo / "values-default.yaml").read_text(encoding="utf-8"))

    def test_missing_target_image_tag_fails_without_touching_next_service(self):
        target = self.values({"payment": "1.0.0", "ledger": "1.0.0"}, omit={"payment"})
        original_chart = self.chart({name: "1.0.0" for name in SERVICES})
        self.set_target(values=target, chart=original_chart)
        result = self.run_promote("payment")
        self.assertNotEqual(result.returncode, 0)
        values = (self.repo / "values-default.yaml").read_text(encoding="utf-8")
        self.assertIn(
            "    ledger:\n      name: aegispay-ledger-edsa-svc\n      imageTag: 1.0.0",
            values,
        )
        self.assertEqual((self.repo / "Chart.yaml").read_text(encoding="utf-8"), original_chart)

    def test_promotion_is_idempotent(self):
        self.set_target()
        first = self.run_promote("all")
        self.assertEqual(first.returncode, 0, first.stderr)
        before = (
            (self.repo / "values-default.yaml").read_text(encoding="utf-8"),
            (self.repo / "Chart.yaml").read_text(encoding="utf-8"),
        )
        second = self.run_promote("all")
        self.assertEqual(second.returncode, 0, second.stderr)
        after = (
            (self.repo / "values-default.yaml").read_text(encoding="utf-8"),
            (self.repo / "Chart.yaml").read_text(encoding="utf-8"),
        )
        self.assertEqual(before, after)


if __name__ == "__main__":
    unittest.main()
