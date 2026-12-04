import unittest
from fractions import Fraction

from verification.plan067_net_cost_conditions import (
    equal_cost_small_for_net_30_70, net_metrics, verify,
)


class Plan067NetCostTests(unittest.TestCase):
    def test_exact_parameterized_sweep(self):
        self.assertEqual(verify(), 13 * 81 + 2)

    def test_equal_cost_moves_net_share_below_30_percent(self):
        result = net_metrics(Fraction(2), Fraction(4, 5),
                             Fraction(1, 50), Fraction(1, 50))
        self.assertLess(result["return_share"], Fraction(3, 10))
        self.assertEqual(result["continuation_advantage"], Fraction(8, 5))

    def test_asymmetric_costs_can_preserve_net_30_70(self):
        lot = Fraction(3)
        small = Fraction(6, 5)
        cost_return = Fraction(3, 100)
        cost_continuation = Fraction(7, 100)
        result = net_metrics(lot, small, cost_return, cost_continuation)
        self.assertEqual(7 * cost_return, 3 * cost_continuation)
        self.assertEqual(result["return_share"], Fraction(3, 10))

    def test_adjusted_small_lot_for_equal_costs(self):
        lot = Fraction(5, 2)
        cost = Fraction(1, 20)
        small = equal_cost_small_for_net_30_70(lot, cost)
        self.assertEqual(small, Fraction(49, 50))
        result = net_metrics(lot, small, cost, cost)
        self.assertEqual(result["return_share"], Fraction(3, 10))
        self.assertEqual(result["continuation_share"], Fraction(7, 10))

    def test_positive_branch_conditions(self):
        result = net_metrics(Fraction(1), Fraction(2, 5),
                             Fraction(1, 10), Fraction(1, 10))
        self.assertGreater(result["net_return"], 0)
        self.assertGreater(result["net_continuation"], 0)

    def test_rejects_invalid_inputs(self):
        with self.assertRaises(ValueError):
            net_metrics(Fraction(1), Fraction(1), Fraction(0), Fraction(0))
        with self.assertRaises(ValueError):
            net_metrics(Fraction(1), Fraction(1, 2), Fraction(-1), Fraction(0))
        with self.assertRaises(ValueError):
            equal_cost_small_for_net_30_70(Fraction(1), Fraction(1))


if __name__ == "__main__":
    unittest.main()
