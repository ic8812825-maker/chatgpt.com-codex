import unittest
from fractions import Fraction as F

from verification.plan046_t2_position_scaling import (
    sized_lots, sized_for_retention, pnl_pullback, pnl_continuation, verify
)


class TestPLAN046(unittest.TestCase):
    def test_exact_verifier(self):
        self.assertGreater(verify(), 0)

    def test_original_ratio(self):
        self.assertEqual(
            sized_for_retention("1.00", "0.70"),
            (F(1, 5), F(9, 10), F(3, 10), F(21, 10)),
        )

    def test_95_percent_retention_at_L2(self):
        self.assertEqual(
            sized_for_retention("2.00", "0.95"),
            (F(2, 5), F(23, 10), F(1, 10), F(47, 10)),
        )

    def test_corrected_L_1_20_fixed_c_row(self):
        self.assertEqual(
            sized_lots("1.20", "0.20", F(1, 12)),
            (F(6, 25), F(67, 50), F(1, 10), F(139, 50)),
        )

    def test_four_scenario_formulas(self):
        # The UP/DOWN branches are sign mirrors and share these aggregate values.
        self.assertEqual(pnl_pullback("1", "0.1", "2", "3", "1"), F(57, 10))
        self.assertEqual(pnl_continuation("1", "0.1", "2", "3", "1"), F(63, 10))

    def test_pullback_domain_excludes_T3(self):
        with self.assertRaises(ValueError):
            pnl_pullback("1", "0.1", "2", "1", "2")


if __name__ == "__main__":
    unittest.main()
