import unittest
from fractions import Fraction as F

from verification.plan040_discrete_lot_optimization import (
    coefficients, fixed_sum_candidates, fixed_sum_optima, is_multiple, verify,
)


class Plan040DiscreteLotOptimizationTests(unittest.TestCase):
    def setUp(self):
        self.L, self.R = F(9, 10), F(1, 5)

    def test_baseline_coefficients_keep_R_separate_from_S(self):
        c = coefficients(self.L, self.R, F(4, 5), F(1, 5))
        self.assertEqual(c, {
            "D": F(3, 5), "alpha": F(2, 5),
            "beta": F(3, 10), "gamma": F(7, 10),
        })

    def test_step_001_has_two_equal_discrete_optima(self):
        optima = fixed_sum_optima(self.L, self.R, F(1), F(1, 100))
        self.assertEqual(len(optima), 2)
        self.assertEqual(
            {(x["M"], x["S"]) for x in optima},
            {(F(77, 100), F(23, 100)), (F(78, 100), F(22, 100))},
        )
        self.assertTrue(all(x["objective"] == F(17, 50) for x in optima))

    def test_step_0005_reaches_continuous_balance(self):
        optima = fixed_sum_optima(self.L, self.R, F(1), F(1, 200))
        self.assertEqual(len(optima), 1)
        self.assertEqual((optima[0]["M"], optima[0]["S"]),
                         (F(31, 40), F(9, 40)))
        self.assertEqual(optima[0]["objective"], F(7, 20))

    def test_grid_membership(self):
        self.assertFalse(is_multiple(F(31, 40), F(1, 100)))
        self.assertTrue(is_multiple(F(31, 40), F(1, 200)))
        self.assertTrue(is_multiple(F(9, 40), F(1, 200)))

    def test_non_multiple_fixed_sum_rejected(self):
        with self.assertRaises(ValueError):
            fixed_sum_candidates(self.L, self.R, F(1001, 1000), F(1, 100))

    def test_all_candidates_satisfy_upstream_feasibility(self):
        for row in fixed_sum_candidates(self.L, self.R, F(1), F(1, 100)):
            self.assertGreaterEqual(row["alpha"], 0)
            self.assertGreaterEqual(row["beta"], 0)
            self.assertEqual(row["gamma"], F(7, 10))

    def test_exact_verifier(self):
        a, b = verify()
        self.assertEqual(len(a), 2)
        self.assertEqual(len(b), 1)


if __name__ == "__main__":
    unittest.main()
