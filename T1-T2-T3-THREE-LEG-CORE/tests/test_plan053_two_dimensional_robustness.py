import unittest
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import parameter_cells
from verification.plan053_two_dimensional_robustness import (
    rectangle_robustness, rectangle_constraint_system,
    symmetric_rectangle_suprema, verify,
)


class TestPLAN053TwoDimensionalRobustness(unittest.TestCase):
    def setUp(self):
        self.cells = parameter_cells(
            "0.025", "0.031", "0.90", "0.96",
            "1.38", "2.82", "47",
        )

    def test_exact_verifier(self):
        self.assertGreater(verify(), 0)

    def test_positive_two_dimensional_box(self):
        for criterion in ("gross", "net", "ratio"):
            result = rectangle_robustness(
                "0.029", "0.94", self.cells, criterion,
                "0.0002", "0.0002", "0.001", "0.001",
            )
            self.assertTrue(result["robust"], result)

    def test_closed_q_touch_activates_blocker(self):
        gap = F(1, 34) - F("0.029")
        result = rectangle_robustness(
            "0.029", "0.94", self.cells, "gross",
            "0", gap, "0.001", "0.001",
        )
        self.assertFalse(result["robust"])
        self.assertIn((34, 32), result["entering_better_or_tied_blockers"])

    def test_constraint_system_includes_disjunctions(self):
        result = rectangle_constraint_system("0.029", "0.94", self.cells, "gross")
        self.assertEqual(result["status"], "OK")
        self.assertTrue(result["blocker_disjunctions"])
        self.assertEqual(result["baseline_winners"], [(35, 33)])

    def test_edge_point_has_zero_centered_radii(self):
        result = symmetric_rectangle_suprema("0.03", "0.95", self.cells, "gross")
        self.assertEqual(
            result["symmetric_q_radius_supremum_from_winner_containment"], 0
        )
        self.assertEqual(
            result["symmetric_p_radius_supremum_from_winner_containment"], 0
        )


if __name__ == "__main__":
    unittest.main()
