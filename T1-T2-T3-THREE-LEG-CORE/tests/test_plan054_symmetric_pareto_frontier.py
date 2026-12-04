import unittest
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import parameter_cells
from verification.plan054_symmetric_pareto_frontier import (\n    symmetric_pareto_frontier, symmetric_joint_pareto_frontier, verify,\n)


class TestPLAN054SymmetricParetoFrontier(unittest.TestCase):
    def setUp(self):
        self.cells = parameter_cells(
            "0.025", "0.031", "0.90", "0.96", "1.38", "2.82", "47"
        )

    def test_exact_verifier(self):
        self.assertGreater(verify(), 0)

    def test_tradeoff_before_and_at_blocker_touch(self):
        result = symmetric_pareto_frontier("0.0252", "0.917", self.cells, "net")
        self.assertEqual(result["breakpoints"], [F(0), F(1, 3000), F(99, 47000)])
        below = next(s for s in result["strata"]
                     if s["p_interval"] == (F(0), F(1, 3000)))
        at = next(s for s in result["strata"]
                  if s["p_interval"] == (F(1, 3000), F(1, 3000)))
        self.assertEqual(below["envelope"]["q_radius_supremum"], F(1, 5000))
        self.assertTrue(below["envelope"]["q_radius_inclusive"])
        self.assertEqual(at["envelope"]["q_radius_supremum"], F(3, 140000))
        self.assertFalse(at["envelope"]["q_radius_inclusive"])

    def test_existing_control_point_has_strict_q_supremum(self):
        result = symmetric_pareto_frontier("0.029", "0.94", self.cells, "gross")
        first = result["strata"][0]["envelope"]
        self.assertEqual(first["q_radius_supremum"], F(7, 17000))
        self.assertFalse(first["q_radius_inclusive"])

    def test_joint_envelope_intersects_all_three_criteria(self):
        result = symmetric_joint_pareto_frontier("0.0252", "0.917", self.cells)
        self.assertEqual(result["status"], "OK")
        self.assertEqual(result["criteria"], ["gross", "net", "ratio"])
        self.assertTrue(result["strata"])
        self.assertTrue(all(
            s["envelope"]["feasible"] for s in result["strata"]
            if s["p_interval"] == (F(0), F(0))
        ))

    def test_no_baseline_solution(self):
        result = symmetric_pareto_frontier("0.030001", "0.95", self.cells, "gross")
        self.assertEqual(result["status"], "NO_BASELINE_SOLUTION")


if __name__ == "__main__":
    unittest.main()
