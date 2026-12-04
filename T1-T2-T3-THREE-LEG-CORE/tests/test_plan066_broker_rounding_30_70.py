import unittest
from fractions import Fraction

from verification.plan066_broker_rounding_30_70 import (
    audit_row, nearest_small_lot_cents, verify,
)


class Plan066BrokerRoundingTests(unittest.TestCase):
    def test_all_401_rows(self):
        self.assertEqual(verify(), 401)

    def test_exact_30_70_at_lot_1(self):
        row = audit_row(100)
        self.assertEqual(row["small"], Fraction(2, 5))
        self.assertEqual(row["return_share"], Fraction(3, 10))
        self.assertEqual(row["continuation_share"], Fraction(7, 10))

    def test_worst_absolute_deviation(self):
        row = audit_row(101)
        self.assertEqual(row["small"], Fraction(2, 5))
        self.assertEqual(row["return_share"], Fraction(61, 202))
        self.assertEqual(row["return_share"] - Fraction(3, 10), Fraction(1, 505))

    def test_lower_side_extreme(self):
        row = audit_row(104)
        self.assertEqual(row["small"], Fraction(21, 50))
        self.assertEqual(Fraction(3, 10) - row["return_share"], Fraction(1, 520))

    def test_rounding_formula(self):
        for n in range(100, 501):
            self.assertEqual(nearest_small_lot_cents(n), (4 * n + 5) // 10)

    def test_equal_main_lots_and_positive_results(self):
        for n in range(100, 501):
            row = audit_row(n)
            self.assertEqual(row["main"], Fraction(n, 100))
            self.assertGreater(row["return_pnl_over_KA"], 0)
            self.assertGreater(row["continuation_pnl_over_KA"], 0)

    def test_invalid_inputs(self):
        with self.assertRaises(ValueError):
            nearest_small_lot_cents(0)
        with self.assertRaises(ValueError):
            audit_row(99)
        with self.assertRaises(ValueError):
            audit_row(501)


if __name__ == "__main__":
    unittest.main()
