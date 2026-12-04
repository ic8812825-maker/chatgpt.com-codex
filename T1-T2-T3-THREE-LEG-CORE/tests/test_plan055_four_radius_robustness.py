import unittest
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import parameter_cells
from verification.plan055_four_radius_robustness import (
    four_radius_constraint_system, joint_four_radius_constraint_system, verify,
)


class TestPLAN055FourRadiusRobustness(unittest.TestCase):
    def setUp(self):
        self.cells = parameter_cells(
            "0.025", "0.031", "0.90", "0.96",
            "1.38", "2.82", "47",
        )

    def test_exact_verifier(self):
        self.assertEqual(verify(), 12)

    def test_four_winner_caps(self):
        result = four_radius_constraint_system("0.029", "0.94", self.cells, "gross")
        caps = result["winner_containment_caps"]
        self.assertEqual(caps["q_down"]["upper_bound"], F("0.004"))
        self.assertEqual(caps["q_up"]["upper_bound"], F("0.001"))
        self.assertEqual(caps["p_down"]["upper_bound"], F("0.015"))
        self.assertEqual(caps["p_up"]["upper_bound"], F("0.01"))

    def test_strict_q_blocker(self):
        result = four_radius_constraint_system("0.029", "0.94", self.cells, "gross")
        blocker = next(x for x in result["blocker_disjunctions"] if x["cell"] == (34, 32))
        self.assertEqual(blocker["at_least_one"], [{
            "radius": "q_up", "upper_bound": F(7, 17000), "strict": True,
            "separation": "box_right_before_closed_q_cell",
        }])

    def test_joint_criteria(self):
        result = joint_four_radius_constraint_system("0.029", "0.94", self.cells)
        self.assertEqual(result["status"], "OK")
        self.assertEqual(result["criteria"], ["gross", "net", "ratio"])


if __name__ == "__main__":
    unittest.main()
