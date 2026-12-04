import unittest
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import parameter_cells
from verification.plan055_four_radius_robustness import RADII
from verification.plan057_pareto_frontier_analysis import (
    DEFAULT_DOMAIN, analyze_point, sample_grid_analysis, verify,
)


class TestPLAN057ParetoFrontierAnalysis(unittest.TestCase):
    def setUp(self):
        self.cells = parameter_cells(*DEFAULT_DOMAIN)

    def test_exact_control_counts_and_joint_frontier(self):
        result = analyze_point("0.029", "0.94", self.cells)
        self.assertEqual(result["active_cell_count"], 6)
        self.assertEqual(
            {k: result["criteria"][k]["blocker_count"]
             for k in ("gross", "net", "ratio")},
            {"gross": 5, "net": 26, "ratio": 26},
        )
        self.assertEqual(
            {k: result["criteria"][k]["branch_count"]
             for k in ("gross", "net", "ratio")},
            {"gross": 1, "net": 1, "ratio": 1},
        )
        self.assertEqual(result["joint"]["branch_count"], 1)

    def test_exact_joint_caps_at_control(self):
        result = analyze_point("0.029", "0.94", self.cells)
        caps = result["joint"]["branches"][0]["caps"]
        expected = {
            "q_down": (F(3, 7000), False),
            "q_up": (F(7, 17000), True),
            "p_down": (F(2, 175), True),
            "p_up": (F(1, 350), False),
        }
        self.assertEqual(
            {k: (caps[k]["upper_bound"], caps[k]["strict"]) for k in RADII},
            expected,
        )

    def test_boundary_has_zero_upper_radii_not_empty_frontier(self):
        result = analyze_point("0.03", "0.95", self.cells)
        self.assertEqual(result["joint"]["branch_count"], 1)
        caps = result["joint"]["branches"][0]["caps"]
        self.assertEqual(caps["q_up"]["upper_bound"], 0)
        self.assertEqual(caps["p_up"]["upper_bound"], 0)
        self.assertGreater(caps["q_down"]["upper_bound"], 0)
        self.assertGreater(caps["p_down"]["upper_bound"], 0)

    def test_tradeoff_requires_two_incomparable_branches(self):
        result = analyze_point("0.025", "0.95", self.cells)
        self.assertEqual(result["joint"]["branch_count"], 2)
        a, b = result["joint"]["branches"]
        # The two branches trade q_up against p_down.
        self.assertNotEqual(
            a["caps"]["q_up"]["upper_bound"],
            b["caps"]["q_up"]["upper_bound"],
        )
        self.assertNotEqual(
            a["caps"]["p_down"]["upper_bound"],
            b["caps"]["p_down"]["upper_bound"],
        )

    def test_sample_grid_is_exact_and_stable(self):
        rows = sample_grid_analysis()
        self.assertEqual(len(rows), 8)
        self.assertEqual(rows[2]["q"], F(29, 1000))
        self.assertEqual(rows[2]["joint_branches"], 1)

    def test_verifier(self):
        self.assertEqual(verify(), 12)


if __name__ == "__main__":
    unittest.main()
