import unittest
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import parameter_cells
from verification.plan056_four_radius_pareto import (
    four_radius_pareto_frontier, joint_four_radius_pareto_frontier,
    pareto_decomposition, _contains_box, verify,
)
from verification.plan055_four_radius_robustness import RADII


class TestPLAN056FourRadiusPareto(unittest.TestCase):
    def setUp(self):
        self.cells = parameter_cells(
            "0.025", "0.031", "0.90", "0.96",
            "1.38", "2.82", "47",
        )

    def test_exact_verifier(self):
        self.assertEqual(verify(), 8)

    def test_gross_frontier_and_strict_blocker(self):
        result = four_radius_pareto_frontier("0.029", "0.94", self.cells, "gross")
        self.assertEqual(result["status"], "OK")
        self.assertGreaterEqual(result["branch_count"], 1)
        for branch in result["branches"]:
            self.assertLessEqual(branch["caps"]["q_up"]["upper_bound"], F(7, 17000))
            self.assertTrue(branch["caps"]["q_up"]["strict"])

    def test_joint_frontier(self):
        result = joint_four_radius_pareto_frontier("0.029", "0.94", self.cells)
        self.assertEqual(result["status"], "OK")
        self.assertGreaterEqual(result["branch_count"], 1)

    def test_endpoint_inclusion_dominance(self):
        closed = {k: {"upper_bound": F(1), "strict": False} for k in RADII}
        opened = {k: {"upper_bound": F(1), "strict": True} for k in RADII}
        self.assertTrue(_contains_box(closed, opened))
        self.assertFalse(_contains_box(opened, closed))

    def test_empty_blocker_disjunction(self):
        result = pareto_decomposition({
            "status": "OK",
            "winner_containment_caps": {
                k: {"upper_bound": F(1), "strict": False} for k in RADII
            },
            "blocker_disjunctions": [{"cell": (9, 8), "at_least_one": []}],
        })
        self.assertEqual(result["status"], "NO_ROBUST_BOX")


if __name__ == "__main__":
    unittest.main()
