import unittest
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import parameter_cells
from verification.plan052_robustness_margins import (
    cell_slacks, optimizer_axis_margin, robustness_report, verify,
)


class TestPLAN052RobustnessMargins(unittest.TestCase):
    def setUp(self):
        self.cells = parameter_cells(
            "0.025", "0.031", "0.90", "0.96",
            "1.38", "2.82", "47",
        )

    def test_exact_verifier(self):
        self.assertGreater(verify(), 0)

    def test_cell_coordinate_slacks(self):
        cell = next(c for c in self.cells if (c["n"], c["d"]) == (40, 38))
        result = cell_slacks("0.03", "0.95", cell)
        self.assertEqual(result["q_down"], F("0.005"))
        self.assertEqual(result["q_up"], 0)
        self.assertEqual(result["p_down_infimum"], F("0.025"))
        self.assertEqual(result["p_up"], 0)

    def test_optimizer_margins_separate_axes(self):
        for criterion in ("gross", "net", "ratio"):
            q = optimizer_axis_margin("0.03", "0.95", self.cells, criterion, "q")
            p = optimizer_axis_margin("0.03", "0.95", self.cells, criterion, "p")
            self.assertEqual(q["baseline_winners"], [(40, 38)])
            self.assertEqual(p["baseline_winners"], [(40, 38)])
            self.assertEqual(q["up_infimum"], 0)
            self.assertEqual(p["up_infimum"], 0)

    def test_no_baseline_solution(self):
        result = optimizer_axis_margin("0.031", "0.95", self.cells, "gross", "q")
        self.assertEqual(result["status"], "NO_BASELINE_SOLUTION")

    def test_report_contains_both_coordinate_axes(self):
        report = robustness_report("0.03", "0.95", self.cells)
        self.assertEqual(set(report["optimizer_margins"]["gross"]), {"q", "p"})


if __name__ == "__main__":
    unittest.main()
