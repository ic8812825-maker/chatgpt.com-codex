import unittest
from fractions import Fraction as F

from verification.plan069_cost_sensitivity import (
    SCENARIOS, candidate, optimize, verify,
)


class Plan069SensitivityTests(unittest.TestCase):
    def test_full_exact_audit(self):
        self.assertEqual(verify(), 401 * 6 * 8 + 6 + 401 * 9)

    def test_equal_cost_closed_form(self):
        lot = F(3)
        u = F(5, 100)
        result = optimize(lot, u, u)
        self.assertEqual(result["ideal_small"], F(57, 50))
        self.assertEqual(result["best"]["small"], F(57, 50))
        self.assertEqual(result["best"]["return_share"], F(3, 10))

    def test_asymmetric_costs_shift_small_lot_up(self):
        lot = F(2)
        equal = optimize(lot, F(1, 100), F(1, 100))
        asymmetric = optimize(lot, F(1, 100), F(1, 10))
        self.assertGreater(asymmetric["best"]["small"], equal["best"]["small"])

    def test_continuation_advantage_identity(self):
        row = candidate(F(2), F(4, 5), F(1, 100), F(1, 20))
        self.assertEqual(row["continuation_advantage"],
                         2*row["small"] - F(2)*(F(1,20)-F(1,100)))
        self.assertTrue(row["feasible"])

    def test_all_scenarios_have_feasible_results(self):
        for ur, uc in SCENARIOS.values():
            for cents in range(100, 501):
                result = optimize(F(cents, 100), ur, uc)
                self.assertIsNotNone(result["best"])


if __name__ == "__main__":
    unittest.main()
