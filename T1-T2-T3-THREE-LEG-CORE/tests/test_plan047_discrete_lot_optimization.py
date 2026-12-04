import unittest
from fractions import Fraction as F

from verification.plan047_discrete_lot_optimization import (
    ceil_fraction,
    mode_b_candidates,
    round_buy_units_half_up,
    verify,
)


class TestPLAN047DiscreteLots(unittest.TestCase):
    def test_exact_verifier(self):
        self.assertGreater(verify(), 0)

    def test_half_up_buy_rounding(self):
        self.assertEqual([round_buy_units_half_up(n) for n in (20, 21, 22, 23, 24, 25)], [4, 4, 4, 5, 5, 5])

    def test_q_point_twenty_five_boundary_and_above(self):
        rows = mode_b_candidates("0.25", R_max="47")
        self.assertTrue(rows)
        self.assertEqual(rows[0]["n"], 20)
        self.assertEqual(rows[0]["L"], F(5))
        self.assertEqual(mode_b_candidates("0.26", R_max="100"), [])

    def test_q_point_zero_three_requires_scan_past_first_n(self):
        rows = mode_b_candidates("0.03", R_max="47")
        self.assertEqual(rows[0]["n"], 40)
        self.assertEqual(rows[0]["gross_net"], 47)

    def test_three_caps_are_applied_together(self):
        self.assertTrue(mode_b_candidates("0.03", "1.38", "2.82", "47"))
        self.assertFalse(mode_b_candidates("0.03", "1.37", "2.82", "47"))
        self.assertFalse(mode_b_candidates("0.03", "1.38", "2.81", "47"))

    def test_ratio_floor(self):
        self.assertFalse(mode_b_candidates("0.03", R_max="46"))
        self.assertTrue(mode_b_candidates("0.03", R_max="47"))

    def test_rounding_can_raise_retention_above_target(self):
        row = mode_b_candidates("0.03", R_max="100")[0]
        self.assertEqual(row["retention"], F(33, 34))
        self.assertGreater(row["retention"], F(19, 20))

    def test_sell_interval_and_minimum_sell(self):
        row = mode_b_candidates("0.05", R_max="60")[0]
        self.assertLessEqual(row["k_min"], row["k_max"])
        self.assertEqual(row["sell_choices"], row["k_max"] - row["k_min"] + 1)


if __name__ == "__main__":
    unittest.main()
