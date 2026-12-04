import unittest
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import parameter_cells
from verification.plan059_symbolic_robustness import (
    DEFAULT_DOMAIN, affine_value, compile_symbolic_constraint_system,
    control_point_summary, verify,
)


class TestPLAN059SymbolicRobustness(unittest.TestCase):
    def test_control_point_compiles_all_three_criteria(self):
        result = control_point_summary()
        self.assertEqual(result["status"], "OK")
        self.assertEqual(
            result["criteria"]["gross"]["baseline_winners"], [(35, 33)]
        )
        self.assertEqual(
            result["criteria"]["net"]["baseline_winners"],
            [(35, 33), (36, 34), (37, 35),
             (38, 36), (39, 37), (40, 38)],
        )

    def test_exact_affine_q_blocker(self):
        cells = parameter_cells(*DEFAULT_DOMAIN)
        result = compile_symbolic_constraint_system("0.029", "0.94", cells)
        blocker = next(
            x for x in result["criteria"]["gross"]["blocker_affine_disjunctions"]
            if x["cell"] == (34, 32)
        )
        self.assertEqual(blocker["choices"][0]["affine"], (-1, 0, F(1, 34)))
        self.assertTrue(blocker["choices"][0]["strict"])
        self.assertEqual(
            affine_value(blocker["choices"][0]["affine"], ".029", ".94"),
            F(7, 17000),
        )

    def test_exact_blocker_and_choice_census(self):
        result = control_point_summary()
        self.assertEqual(
            [(result["criteria"][k]["blocker_count"],
              result["criteria"][k]["choice_count"])
             for k in ("gross", "net", "ratio")],
            [(5, 8), (26, 40), (26, 40)],
        )

    def test_verifier(self):
        self.assertEqual(verify(), 8)


if __name__ == "__main__":
    unittest.main()
