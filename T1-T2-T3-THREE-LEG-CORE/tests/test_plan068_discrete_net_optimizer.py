import unittest
from fractions import Fraction

from verification.plan068_discrete_net_optimizer import (
    optimize_for_lot, optimize_grid, verify,
)


class Plan068DiscreteOptimizerTests(unittest.TestCase):
    def test_exact_sweep(self):
        self.assertEqual(verify(), 1627)

    def test_equal_cost_exact_case(self):
        result = optimize_for_lot(Fraction(5, 2), Fraction(1, 20), Fraction(1, 20))
        self.assertEqual(result["ideal_small"], Fraction(49, 50))
        self.assertEqual(result["best"]["small"], Fraction(49, 50))
        self.assertEqual(result["best"]["share_error"], 0)

    def test_asymmetric_cost_formula(self):
        result = optimize_for_lot(Fraction(2), Fraction(1, 10), Fraction(1, 5))
        self.assertEqual(result["ideal_small"], Fraction(79, 100))
        if result["best"] is not None:
            self.assertTrue(result["best"]["feasible"])

    def test_no_feasible_configuration(self):
        result = optimize_for_lot(Fraction(1), Fraction(99, 100), Fraction(0))
        self.assertIsNone(result["best"])

    def test_grid_size_and_equal_main_lots(self):
        rows = optimize_grid(Fraction(0), Fraction(0))
        self.assertEqual(len(rows), 401)
        for result in rows:
            if result["best"] is not None:
                self.assertEqual(result["best"]["old_main"],
                                 result["best"]["new_main"])

    def test_reject_invalid_costs(self):
        with self.assertRaises(ValueError):
            optimize_for_lot(Fraction(1), Fraction(-1), Fraction(0))


if __name__ == "__main__":
    unittest.main()
